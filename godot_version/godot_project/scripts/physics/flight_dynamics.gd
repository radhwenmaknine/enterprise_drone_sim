class_name FlightDynamics
extends RefCounted
## Professional 6-DOF Newton-Euler Rigid-Body Flight Dynamics & FlightPhysics Facade.
## Coordinate convention (Godot Right-Handed SI): +X Right, +Y Up, -Z Forward.
## Motor layout (top view): 0=FL(CW,+Y reaction), 1=FR(CCW,-Y), 2=RR(CW,+Y), 3=RL(CCW,-Y).

const G := 9.81
const MOTOR_DIR := [1.0, -1.0, 1.0, -1.0]

const FlightPhysicsRes := preload("res://scripts/flight_physics.gd")
const MotorModelRes := preload("res://scripts/physics/motor_model.gd")
const AeroModelRes := preload("res://scripts/physics/aerodynamic_model.gd")

var _phys: FlightPhysicsRes
var motors := MotorModelRes.new()
var aero := AeroModelRes.new()

# Physical properties (SI)
var mass_kg: float = 0.920
var payload_mass_kg: float = 0.0
var total_mass_kg: float = 0.920
var inertia_diag: Vector3 = Vector3(0.130, 0.241, 0.130)
var inertia_tensor: Basis = Basis(Vector3(0.130, 0, 0), Vector3(0, 0.241, 0), Vector3(0, 0, 0.130))
var inertia_inv: Basis = Basis(Vector3(1.0 / 0.130, 0, 0), Vector3(0, 1.0 / 0.241, 0), Vector3(0, 0, 1.0 / 0.130))
var arm_length_m: float = 0.58
var center_of_mass_body: Vector3 = Vector3.ZERO
var payload_com_body: Vector3 = Vector3.ZERO

# Translational state (World frame, SI)
var pos_world: Vector3 = Vector3.ZERO
var vel_world: Vector3 = Vector3.ZERO
var accel_world: Vector3 = Vector3.ZERO

# Rotational state (Quaternion World-from-Body, Body-frame angular velocity, SI)
var quat: Quaternion = Quaternion.IDENTITY
var omega_body: Vector3 = Vector3.ZERO
var alpha_body: Vector3 = Vector3.ZERO

# Separated force & torque accumulators
var force_thrust_body: Vector3 = Vector3.ZERO
var force_gravity_world: Vector3 = Vector3.ZERO
var force_aero_world: Vector3 = Vector3.ZERO
var force_total_world: Vector3 = Vector3.ZERO

var torque_motors_body: Vector3 = Vector3.ZERO
var torque_aero_body: Vector3 = Vector3.ZERO
var torque_total_body: Vector3 = Vector3.ZERO

func bind(phys: FlightPhysicsRes) -> void:
	_phys = phys
	motors.bind(phys)
	aero.bind(phys)

func set_mass_inertia(p_mass_kg: float, p_inertia_diag: Vector3, p_arm_m: float = 0.58, p_com_body: Vector3 = Vector3.ZERO) -> void:
	mass_kg = maxf(0.05, p_mass_kg)
	inertia_diag = Vector3(maxf(1e-5, p_inertia_diag.x), maxf(1e-5, p_inertia_diag.y), maxf(1e-5, p_inertia_diag.z))
	arm_length_m = maxf(0.05, p_arm_m)
	center_of_mass_body = p_com_body
	_recompute_mass_inertia()

func set_mass_inertia_tensor(p_mass_kg: float, p_tensor: Basis, p_arm_m: float = 0.58, p_com_body: Vector3 = Vector3.ZERO) -> void:
	mass_kg = maxf(0.05, p_mass_kg)
	inertia_diag = Vector3(maxf(1e-5, p_tensor.x.x), maxf(1e-5, p_tensor.y.y), maxf(1e-5, p_tensor.z.z))
	inertia_tensor = p_tensor
	inertia_inv = p_tensor.inverse()
	arm_length_m = maxf(0.05, p_arm_m)
	center_of_mass_body = p_com_body
	total_mass_kg = mass_kg + payload_mass_kg

func set_payload(p_payload_kg: float, p_payload_com_body: Vector3 = Vector3(0.0, -0.05, 0.02)) -> void:
	payload_mass_kg = maxf(0.0, p_payload_kg)
	payload_com_body = p_payload_com_body
	_recompute_mass_inertia()

func _recompute_mass_inertia() -> void:
	total_mass_kg = mass_kg + payload_mass_kg
	var eff_i := inertia_diag
	if payload_mass_kg > 0.0:
		var d2 := payload_com_body.length_squared()
		eff_i += Vector3(
			payload_mass_kg * (d2 - payload_com_body.x * payload_com_body.x),
			payload_mass_kg * (d2 - payload_com_body.y * payload_com_body.y),
			payload_mass_kg * (d2 - payload_com_body.z * payload_com_body.z)
		)
	inertia_tensor = Basis(Vector3(eff_i.x, 0, 0), Vector3(0, eff_i.y, 0), Vector3(0, 0, eff_i.z))
	inertia_inv = inertia_tensor.inverse()

func reset_state(p_pos_world: Vector3 = Vector3.ZERO, p_vel_world: Vector3 = Vector3.ZERO, p_quat: Quaternion = Quaternion.IDENTITY, p_omega_body: Vector3 = Vector3.ZERO) -> void:
	pos_world = p_pos_world
	vel_world = p_vel_world
	accel_world = Vector3.ZERO
	quat = p_quat.normalized()
	omega_body = p_omega_body
	alpha_body = Vector3.ZERO
	force_thrust_body = Vector3.ZERO
	force_gravity_world = Vector3(0.0, -mass_kg * G, 0.0)
	force_aero_world = Vector3.ZERO
	force_total_world = force_gravity_world
	torque_motors_body = Vector3.ZERO
	torque_aero_body = Vector3.ZERO
	torque_total_body = Vector3.ZERO

## Compute body-frame wrench (force_body, torque_body) from 4 motor thrusts (N) and reaction torques (N*m).
func compute_motor_wrench(thrusts_n: Array, reaction_torques_nm: Array) -> Dictionary:
	var arm_l := arm_length_m * 0.70710678
	var motor_pos: Array[Vector3] = [
		Vector3(-arm_l, 0.0, -arm_l), # 0: FL
		Vector3( arm_l, 0.0, -arm_l), # 1: FR
		Vector3( arm_l, 0.0,  arm_l), # 2: RR
		Vector3(-arm_l, 0.0,  arm_l), # 3: RL
	]
	var f_body := Vector3.ZERO
	var tau_body := Vector3.ZERO
	var eff_com := (center_of_mass_body * mass_kg + payload_com_body * payload_mass_kg) / maxf(0.05, total_mass_kg)
	for i in range(4):
		var f_i := float(thrusts_n[i]) if i < thrusts_n.size() else 0.0
		var q_i := float(reaction_torques_nm[i]) if i < reaction_torques_nm.size() else 0.0
		f_body.y += f_i
		var r_vec := motor_pos[i] - eff_com
		tau_body += r_vec.cross(Vector3(0.0, f_i, 0.0))
		tau_body.y += MOTOR_DIR[i] * q_i
	return {"force_body": f_body, "torque_body": tau_body}

## Advance 6-DOF Newton-Euler equations by fixed timestep dt (SI units).
## Uses Semi-Implicit Euler for linear & angular velocity and quaternion integration for singularity-free orientation.
func step_6dof(dt: float, thrusts_n: Array, reaction_torques_nm: Array, ext_force_world: Vector3 = Vector3.ZERO, ext_torque_body: Vector3 = Vector3.ZERO, gravity_enabled: bool = true) -> void:
	var safe_dt := clampf(dt, 0.0001, 0.05)

	# 1. Body-frame motor wrench
	var wrench := compute_motor_wrench(thrusts_n, reaction_torques_nm)
	force_thrust_body = wrench["force_body"]
	torque_motors_body = wrench["torque_body"]
	torque_aero_body = ext_torque_body
	torque_total_body = torque_motors_body + torque_aero_body

	# 2. World-frame forces: R(q) * F_body + m * g + F_aero
	var rot_basis := Basis(quat)
	force_gravity_world = Vector3(0.0, -total_mass_kg * G, 0.0) if gravity_enabled else Vector3.ZERO
	force_aero_world = ext_force_world
	force_total_world = (rot_basis * force_thrust_body) + force_gravity_world + force_aero_world

	# 3. Translational Newton equation (Semi-Implicit Euler)
	accel_world = force_total_world / total_mass_kg
	vel_world += accel_world * safe_dt
	pos_world += vel_world * safe_dt

	# 4. Rotational Euler equation in body frame with full 3x3 inertia tensor: I * alpha + omega x (I * omega) = tau_total
	var i_omega := inertia_tensor * omega_body
	var gyro_torque := omega_body.cross(i_omega)
	var net_tau := torque_total_body - gyro_torque
	alpha_body = inertia_inv * net_tau
	omega_body += alpha_body * safe_dt

	# 5. Singularity-free Quaternion Kinematics: dq/dt = 0.5 * q * (0, omega_body)
	var omega_mag := omega_body.length()
	if omega_mag > 1e-9:
		var dq := Quaternion(omega_body / omega_mag, omega_mag * safe_dt)
		quat = (quat * dq).normalized()
	else:
		quat = quat.normalized()

func angular_momentum_body() -> Vector3:
	return inertia_tensor * omega_body

func rotational_kinetic_energy_j() -> float:
	var iw := inertia_tensor * omega_body
	return 0.5 * omega_body.dot(iw)

func sync_to_body(body: RigidBody3D) -> void:
	if body == null:
		return
	body.global_position = pos_world
	body.global_transform = Transform3D(Basis(quat), pos_world)
	body.linear_velocity = vel_world
	body.angular_velocity = Basis(quat) * omega_body

func get_state_dict() -> Dictionary:
	return {
		"pos_world": pos_world,
		"vel_world": vel_world,
		"accel_world": accel_world,
		"quat": quat,
		"omega_body": omega_body,
		"alpha_body": alpha_body,
		"force_total_world": force_total_world,
		"torque_total_body": torque_total_body,
	}

## Existing FlightPhysics facade compatibility
func step(body: RigidBody3D, dt: float, spec: Dictionary, mode: String, sticks: Dictionary, agl: float, elapsed: float, base_wind: float, wind_dir: float, motors_armed: bool, target_vel_override: Vector3 = Vector3(999, 999, 999)) -> void:
	if _phys != null:
		_phys.step_body(body, dt, spec, mode, sticks, agl, elapsed, base_wind, wind_dir, motors_armed, target_vel_override)

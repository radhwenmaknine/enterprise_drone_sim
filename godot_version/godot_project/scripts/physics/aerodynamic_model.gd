class_name AerodynamicModel
extends RefCounted
## Modular UAV Aerodynamic Model (SI units) + FlightPhysics facade compatibility.
## Computes air density (ISA barometric), relative airspeed, linear + quadratic drag,
## angular damping, VRS vertical airflow factor, and integrates WindModel + GroundEffectModel.

const RHO_SL := 1.225 # Sea-level ISA air density (kg/m^3)

const FlightPhysicsRes := preload("res://scripts/flight_physics.gd")
const WindModelRes := preload("res://scripts/physics/wind_model.gd")
const GroundEffectRes := preload("res://scripts/physics/ground_effect.gd")

var _phys: FlightPhysicsRes
var wind := WindModelRes.new()
var ground_effect := GroundEffectRes.new()

# Configurable aerodynamic coefficients (SI)
var drag_linear: Vector3 = Vector3(0.055, 0.08, 0.055) # N / (m/s)
var drag_quad: Vector3 = Vector3(0.014, 0.08, 0.014)   # N / (m/s)^2
var angular_drag_coeff: float = 0.45                   # N*m*s / rad per kg
var drag_scale: float = 1.0

# Computed state (SI)
var air_density_kg_m3: float = RHO_SL
var air_density_ratio: float = 1.0
var rel_air_vel_world: Vector3 = Vector3.ZERO
var rel_air_vel_body: Vector3 = Vector3.ZERO
var drag_force_world: Vector3 = Vector3.ZERO
var aero_torque_body: Vector3 = Vector3.ZERO
var vrs_intensity: float = 0.0
var ige_factor: float = 1.0
var translational_lift_factor: float = 1.0

func bind(phys: FlightPhysicsRes) -> void:
	_phys = phys

func configure(p_drag_lin: Vector3, p_drag_quad: Vector3, p_ang_drag: float = 0.45, p_prop_radius_m: float = 0.31) -> void:
	drag_linear = p_drag_lin
	drag_quad = p_drag_quad
	angular_drag_coeff = maxf(0.0, p_ang_drag)
	ground_effect.configure(p_prop_radius_m)

## Compute ISA-approximated air density (kg/m^3) & ratio vs sea level (15 C = 288.15 K)
func update_atmosphere(alt_asl_m: float, ambient_temp_c: float = 15.0) -> float:
	var h := maxf(0.0, alt_asl_m)
	var temp_k := maxf(216.65, ambient_temp_c + 273.15)
	air_density_ratio = clampf(exp(-h / 8500.0) * (288.15 / temp_k), 0.35, 1.35)
	air_density_kg_m3 = RHO_SL * air_density_ratio
	return air_density_kg_m3

## Compute full aerodynamic wrench (world drag force + body damping torque) without double-counting gravity or thrust.
func compute_aero_wrench(dt: float, elapsed_s: float, pos_world: Vector3, vel_world: Vector3, omega_body: Vector3, mass_kg: float, agl_m: float, ambient_temp_c: float = 15.0) -> Dictionary:
	update_atmosphere(pos_world.y, ambient_temp_c)
	var w_vec := wind.step(dt, elapsed_s, pos_world)
	rel_air_vel_world = vel_world - w_vec
	rel_air_vel_body = rel_air_vel_world

	var h_air := Vector2(rel_air_vel_world.x, rel_air_vel_world.z).length()
	ige_factor = ground_effect.compute_factor(agl_m, h_air)
	# Empirical translational lift approximation (~5-12% thrust efficiency gain in clean forward flight)
	translational_lift_factor = 1.0 + 0.08 * clampf(h_air / 8.0, 0.0, 1.0)

	# Vortex Ring State (VRS) empirical envelope during steep vertical descent at low horizontal airspeed
	if vel_world.y < -1.8 and vel_world.y > -7.2 and h_air < 2.8 and agl_m > 1.5:
		var v_peak := 1.0 - clampf(absf(vel_world.y + 3.8) / 3.0, 0.0, 1.0)
		var h_fade := 1.0 - clampf(h_air / 2.8, 0.0, 1.0)
		vrs_intensity = clampf(v_peak * h_fade, 0.0, 1.0)
	else:
		vrs_intensity = lerpf(vrs_intensity, 0.0, clampf(dt * 4.0, 0.0, 1.0))

	# Linear + quadratic 3-axis drag scaled by air density ratio
	var cd := drag_quad * drag_scale * air_density_ratio
	var cl := drag_linear * drag_scale * air_density_ratio
	drag_force_world = Vector3(
		-rel_air_vel_world.x * absf(rel_air_vel_world.x) * cd.x - rel_air_vel_world.x * cl.x,
		-rel_air_vel_world.y * absf(rel_air_vel_world.y) * cd.y - rel_air_vel_world.y * cl.y,
		-rel_air_vel_world.z * absf(rel_air_vel_world.z) * cd.z - rel_air_vel_world.z * cl.z
	)
	aero_torque_body = -Vector3(
		omega_body.x * angular_drag_coeff,
		omega_body.y * angular_drag_coeff * 0.25,
		omega_body.z * angular_drag_coeff
	) * mass_kg * air_density_ratio

	return {
		"drag_force_world": drag_force_world,
		"aero_torque_body": aero_torque_body,
		"ige_factor": ige_factor,
		"translational_lift_factor": translational_lift_factor,
		"vrs_intensity": vrs_intensity,
		"air_density_kg_m3": air_density_kg_m3,
		"air_density_ratio": air_density_ratio,
		"wind_world": w_vec,
	}

func update_body_relative_wind(body_quat: Quaternion) -> Vector3:
	rel_air_vel_body = Basis(body_quat).inverse() * rel_air_vel_world
	return rel_air_vel_body

# --- FlightPhysics facade compatibility ---
func get_wind_vec() -> Vector3:
	return _phys.wind_vec if _phys != null else wind.get_wind_world()

func get_ige_factor() -> float:
	return _phys.ige_factor if _phys != null else ige_factor

func get_vrs_intensity() -> float:
	return _phys.vrs_intensity if _phys != null else vrs_intensity

func get_air_density_ratio() -> float:
	return _phys.air_density_ratio if _phys != null else air_density_ratio

func get_icing_level() -> float:
	return _phys.icing_level if _phys != null else 0.0

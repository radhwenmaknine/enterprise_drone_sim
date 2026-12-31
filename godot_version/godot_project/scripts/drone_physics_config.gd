class_name DronePhysicsConfig
extends Resource
## Configurable physical calibration parameters for RigidBody3D quadrotor dynamics.
## Values are plausible initial calibration parameters (not factory-measured constants).

@export_group("Mass & Geometry [CALIBRATION]")
@export var mass_kg: float = 0.920
@export var center_of_mass_offset: Vector3 = Vector3.ZERO
@export var arm_length_m: float = 0.58
@export var prop_radius_m: float = 0.31
@export var inertia_diagonal: Vector3 = Vector3(0.130, 0.241, 0.130)

@export_group("Propulsion & Motors [CALIBRATION]")
@export var thrust_coeff_kt: float = 1.85e-5
@export var torque_coeff_kq: float = 4.88e-7
@export var max_omega_rad_s: float = 1250.0
@export var idle_omega_ratio: float = 0.16
@export var tau_motor_up_s: float = 0.030
@export var tau_motor_down_s: float = 0.052
@export var motor_power_limit_w: float = 180.0

@export_group("Aerodynamics & Damping [CALIBRATION]")
@export var drag_linear_coeff: Vector3 = Vector3(0.45, 0.30, 0.45)
@export var drag_quad_coeff: Vector3 = Vector3(0.28, 0.62, 0.28)
@export var angular_drag_coeff: float = 0.45

static func from_spec(spec: Dictionary) -> Resource:
	var cfg: Resource = new()
	var m := float(spec.get("mass_kg", 0.92))
	var arm := float(spec.get("arm_length", 0.58))
	var pr := float(spec.get("prop_radius", 0.31))
	var skids := bool(spec.get("skids", false))
	cfg.mass_kg = m
	cfg.arm_length_m = arm
	cfg.prop_radius_m = pr
	cfg.inertia_diagonal = Vector3(m * arm * arm * 0.42, m * arm * arm * 0.78, m * arm * arm * 0.42)
	cfg.max_omega_rad_s = 900.0 if skids else 1250.0
	var m_max := m + 2.2
	var f_max := (m_max * 9.81 * 2.15) / 4.0
	cfg.thrust_coeff_kt = f_max / (cfg.max_omega_rad_s * cfg.max_omega_rad_s)
	cfg.torque_coeff_kq = cfg.thrust_coeff_kt * pr * 0.35
	cfg.motor_power_limit_w = 480.0 if skids else 180.0
	# Calibrate 3-axis aerodynamic drag per airframe so max tilt achieves DJI horizontal/vertical speeds [CALIBRATION]
	var did := str(spec.get("id", "mavic3t"))
	if did == "m350rtk":
		cfg.drag_quad_coeff = Vector3(0.056, 0.18, 0.056)
		cfg.drag_linear_coeff = Vector3(0.18, 0.15, 0.18)
	elif did == "m30t":
		cfg.drag_quad_coeff = Vector3(0.036, 0.14, 0.036)
		cfg.drag_linear_coeff = Vector3(0.14, 0.12, 0.14)
	else:
		cfg.drag_quad_coeff = Vector3(0.014, 0.08, 0.014)
		cfg.drag_linear_coeff = Vector3(0.055, 0.08, 0.055)
	return cfg

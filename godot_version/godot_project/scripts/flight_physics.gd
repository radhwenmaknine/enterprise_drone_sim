class_name FlightPhysics
extends RefCounted
## 240 Hz Rigid-Body Quadrotor Flight Dynamics & 4-Stage Cascaded PID Controller:
## - Level 0: GPS Position Hold PID (auto-locked when sticks released in Cine/Normal/Sport)
## - Level 1: Velocity -> Desired Attitude PID (progressive braking + wind feedforward)
## - Level 2: Attitude -> Desired Angular Rate PID
## - Level 3: Angular Rate -> Moments PID
## - Conditional Anti-Windup + 1st-order Low-Pass Filter on every Derivative term
## - Stability-Priority X-Quad Mixer (Roll/Pitch always prioritized over Yaw when saturated)
## - X-Quad top-view spin: 0=FL CW (-1), 1=FR CCW (+1), 2=RR CW (-1), 3=RL CCW (+1)
## - Asymmetric motor spin-up/coast-down lag, CSC arming/idle/spindown & broken-prop fault physics

const G := 9.81
const PidRes := preload("res://scripts/pid_profile.gd")
const PhysCfgRes := preload("res://scripts/drone_physics_config.gd")
const SensorsRes := preload("res://scripts/sensors.gd")
const NavCfgRes := preload("res://scripts/nav_hold_config.gd")
const BattCfgRes := preload("res://scripts/battery_config.gd")
const DroneDataRes := preload("res://scripts/drone_data.gd")

# X-Quad motor indices: 0=FL (avant gauche), 1=FR (avant droit), 2=RR (arrière droit), 3=RL (arrière gauche)
# Viewed from ABOVE (+Y looking down): CW = negative rotation.y (-1.0), CCW = positive rotation.y (+1.0)
const VISUAL_SPIN_DIR := [-1.0, 1.0, -1.0, 1.0]
# Reaction yaw torque on body around +Y (opposite of spin direction, Newton's 3rd law)
const MOTOR_DIR := [1.0, -1.0, 1.0, -1.0]

const PID_PATHS := {
	"mavic3": "res://resources/pid/mavic3.tres",
	"mavic3e": "res://resources/pid/mavic3e.tres",
	"mavic3t": "res://resources/pid/mavic3t.tres",
	"m30t": "res://resources/pid/m30t.tres",
	"m350rtk_h20t": "res://resources/pid/m350rtk_h20t.tres",
	"m350rtk_h30t": "res://resources/pid/m350rtk_h30t.tres",
	"m350rtk_l2": "res://resources/pid/m350rtk_l2.tres",
}

var pid_profile: PidRes
var phys_config: Resource
var nav_config: Resource
var batt_config: Resource
var imu_sensors: SensorsRes

# Motor states (0=FL CW, 1=FR CCW, 2=RR CW, 3=RL CCW)
var motor_omega: Array[float] = [0.0, 0.0, 0.0, 0.0]
var motor_cmd: Array[float] = [0.0, 0.0, 0.0, 0.0]
var motor_thrust: Array[float] = [0.0, 0.0, 0.0, 0.0]
var motor_power_w: Array[float] = [0.0, 0.0, 0.0, 0.0]
var motor_health: Array[float] = [1.0, 1.0, 1.0, 1.0]
var motor_rpm: Array[float] = [0.0, 0.0, 0.0, 0.0]
var vibration_amp := 0.0

# Arming / CSC / GPS & Altitude Hold state
var armed := false
var csc_hold_sec := 0.0
var pos_hold_active := false
var alt_hold_active := false
var hold_pos := Vector3.ZERO
var hold_alt := 0.0
var hold_latlon := Vector2(48.856613, 2.352222)
var pos_error_m := 0.0
var alt_error_m := 0.0
var gps_degraded_alert := false
var baro_degraded_alert := false
var effective_mode := "normal"
var mixer_saturation := 0.0
var yaw_reduced := false

# Payload
var payload_kg := 0.0
var payload_name := "None"

# Aerodynamic flags & telemetry
var ige_factor := 1.0
var vrs_intensity := 0.0
var last_accel := Vector3.ZERO
var wind_vec := Vector3.ZERO

# Environmental effects
var icing_level := 0.0
var rain_active := false
var air_density_ratio := 1.0
var drag_scale := 1.0
var thrust_cal_scale := 1.0

# Battery thermal & electrical state
var battery_pct := 100.0
var battery_temp_c := 22.0
var esc_temp_c := 22.0
var motor_temps_c: Array[float] = [22.0, 22.0, 22.0, 22.0]
var ambient_temp_c := 20.0
var current_a := 0.4
var voltage_v := 17.4
var cell_voltage_v := 4.35
var ocv_v := 17.4
var power_w := 6.0
var avg_power_w := 6.0
var energy_used_wh := 0.0
var remaining_mah := 5000.0
var effective_capacity_mah := 5000.0
var remaining_wh := 76.4
var soh_pct := 100.0
var cycle_count := 0
var capacity_temp_factor := 1.0
var batt_alert_level := 1
var thermal_alert_level := 0
var voltage_thrust_scale := 1.0
var motor_mech_power_w: Array[float] = [0.0, 0.0, 0.0, 0.0]
var motor_current_a: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _pol_drop_v := 0.0
var _cycle_depth_used := 0.0

# Cascaded PID integrators & filtered derivative memories
var _int_pos := Vector2.ZERO
var _int_vel := Vector2.ZERO
var _int_alt := 0.0
var _int_alt_pos := 0.0
var _int_rate := Vector3.ZERO
var _prev_err_pos := Vector2.ZERO
var _prev_err_vel := Vector2.ZERO
var _prev_err_alt := 0.0
var _prev_err_alt_pos := 0.0
var _prev_err_att := Vector2.ZERO
var _prev_err_rate := Vector3.ZERO
var _d_pos := Vector2.ZERO
var _d_vel := Vector2.ZERO
var _d_alt := 0.0
var _d_alt_pos := 0.0
var _d_att := Vector2.ZERO
var _d_rate := Vector3.ZERO
var _prev_vel := Vector3.ZERO
var _prev_des_vh := Vector3.ZERO
var _last_flight_mode := ""
var _imu_accum := 0.0
var _ctrl_accum := 0.0
var _sp_pitch := 0.0
var _sp_roll := 0.0
var _sp_yaw_rate := 0.0
var _eff_max_spd := 15.0
var _eff_max_ascent := 6.0
var _eff_max_descent := 6.0
var _eff_max_tilt := 0.5236
var _env_inited := false
var _last_f_req: Array[float] = [0.0, 0.0, 0.0, 0.0]

# Distinct flight mode envelopes (Cine / Normal / Sport / ATTI / Manual / Stabilize / Alt Hold / Pos Hold)
const MODE_GAINS := {
	"cine":      {"kp_v": 1.65, "kp_att": 4.3, "kp_rate": 1.95, "ki_rate": 0.12, "max_tilt_deg": 15.0, "max_spd": 5.0,  "max_v": 3.0, "brake": 1.25},
	"normal":    {"kp_v": 2.45, "kp_att": 6.1, "kp_rate": 2.65, "ki_rate": 0.18, "max_tilt_deg": 30.0, "max_spd": 15.0, "max_v": 6.0, "brake": 1.00},
	"sport":     {"kp_v": 3.45, "kp_att": 8.0, "kp_rate": 3.30, "ki_rate": 0.22, "max_tilt_deg": 40.0, "max_spd": 22.0, "max_v": 8.0, "brake": 1.38},
	"atti":      {"kp_v": 0.00, "kp_att": 5.4, "kp_rate": 2.40, "ki_rate": 0.14, "max_tilt_deg": 35.0, "max_spd": 20.0, "max_v": 7.0, "brake": 0.15},
	"manual":    {"kp_v": 0.00, "kp_att": 0.0, "kp_rate": 2.40, "ki_rate": 0.14, "max_tilt_deg": 45.0, "max_spd": 22.0, "max_v": 8.0, "brake": 0.05},
	"stabilize": {"kp_v": 0.00, "kp_att": 5.4, "kp_rate": 2.40, "ki_rate": 0.14, "max_tilt_deg": 35.0, "max_spd": 20.0, "max_v": 7.0, "brake": 0.15},
	"alt_hold":  {"kp_v": 0.00, "kp_att": 5.6, "kp_rate": 2.50, "ki_rate": 0.15, "max_tilt_deg": 32.0, "max_spd": 16.0, "max_v": 6.0, "brake": 0.25},
	"pos_hold":  {"kp_v": 2.45, "kp_att": 6.1, "kp_rate": 2.65, "ki_rate": 0.18, "max_tilt_deg": 30.0, "max_spd": 15.0, "max_v": 6.0, "brake": 1.00},
}

# Live debug snapshot for F3 PID & Motors panel
var dbg_state := {
	"profile": "mavic3t",
	"mode": "normal",
	"armed": false,
	"pos_hold": false,
	"sp_vel": Vector3.ZERO, "meas_vel": Vector3.ZERO, "err_vel": Vector3.ZERO,
	"sp_att": Vector2.ZERO, "meas_att": Vector2.ZERO, "err_att": Vector2.ZERO,
	"sp_rate": Vector3.ZERO, "meas_rate": Vector3.ZERO, "err_rate": Vector3.ZERO,
	"mixer_sat": 0.0, "yaw_reduced": false, "vib": 0.0,
}

func load_pid_profile(drone_id: String, payload_id: String = "") -> PidRes:
	var key := drone_id
	if drone_id == "m350rtk":
		var pk := payload_id if payload_id != "" else "h30t"
		key = "m350rtk_" + pk
	if not PID_PATHS.has(key):
		key = "mavic3t"
	var res: Resource = load(PID_PATHS[key])
	if res is PidRes:
		pid_profile = res
	else:
		pid_profile = PidRes.new()
	dbg_state["profile"] = pid_profile.profile_id
	return pid_profile

func _ensure_pid() -> PidRes:
	if pid_profile == null:
		pid_profile = PidRes.new()
	return pid_profile

func _ensure_nav() -> NavCfgRes:
	if nav_config == null:
		nav_config = NavCfgRes.new()
	return nav_config as NavCfgRes

func _ensure_batt(spec: Dictionary = {}) -> BattCfgRes:
	if batt_config == null:
		batt_config = BattCfgRes.from_spec(spec)
	return batt_config as BattCfgRes

func reset(spec: Dictionary) -> void:
	motor_omega = [0.0, 0.0, 0.0, 0.0]
	motor_cmd = [0.0, 0.0, 0.0, 0.0]
	motor_thrust = [0.0, 0.0, 0.0, 0.0]
	motor_power_w = [0.0, 0.0, 0.0, 0.0]
	motor_health = [1.0, 1.0, 1.0, 1.0]
	motor_rpm = [0.0, 0.0, 0.0, 0.0]
	phys_config = PhysCfgRes.from_spec(spec)
	vibration_amp = 0.0
	armed = false
	csc_hold_sec = 0.0
	pos_hold_active = false
	alt_hold_active = false
	hold_pos = Vector3.ZERO
	hold_alt = 0.0
	pos_error_m = 0.0
	alt_error_m = 0.0
	gps_degraded_alert = false
	baro_degraded_alert = false
	effective_mode = "normal"
	_last_flight_mode = ""
	_prev_des_vh = Vector3.ZERO
	mixer_saturation = 0.0
	yaw_reduced = false
	_reset_integrators()
	_prev_vel = Vector3.ZERO
	_imu_accum = 0.0
	_ctrl_accum = 0.0
	_sp_pitch = 0.0
	_sp_roll = 0.0
	_sp_yaw_rate = 0.0
	_env_inited = false
	_last_f_req = [0.0, 0.0, 0.0, 0.0]
	if imu_sensors == null:
		imu_sensors = SensorsRes.new()
	imu_sensors.reset_imu(0.0, 0.0, _ensure_pid().imu_gyro_bias_std)
	ige_factor = 1.0
	vrs_intensity = 0.0
	icing_level = 0.0
	air_density_ratio = 1.0
	battery_temp_c = ambient_temp_c + 2.0
	esc_temp_c = ambient_temp_c + 2.0
	motor_temps_c = [ambient_temp_c + 2.0, ambient_temp_c + 2.0, ambient_temp_c + 2.0, ambient_temp_c + 2.0]
	motor_mech_power_w = [0.0, 0.0, 0.0, 0.0]
	motor_current_a = [0.0, 0.0, 0.0, 0.0]
	batt_config = BattCfgRes.from_spec(spec)
	swap_battery(spec, false)
	load_pid_profile(str(spec.get("id", "mavic3t")))

func swap_battery(spec: Dictionary, increment_cycle: bool = true) -> void:
	var bc := _ensure_batt(spec)
	if increment_cycle and bc.aging_enabled and _cycle_depth_used > 0.15:
		bc.cycle_count += 1
		bc.soh_pct = maxf(65.0, bc.soh_pct - bc.aging_per_cycle_pct * _cycle_depth_used)
	soh_pct = bc.soh_pct
	cycle_count = bc.cycle_count
	capacity_temp_factor = 1.0 - clampf((15.0 - battery_temp_c) * 0.015, 0.0, 0.35)
	effective_capacity_mah = bc.capacity_mah * (soh_pct / 100.0) * capacity_temp_factor
	remaining_mah = effective_capacity_mah
	battery_pct = 100.0
	_cycle_depth_used = 0.0
	_pol_drop_v = 0.0
	current_a = 0.4
	cell_voltage_v = bc.full_cell_v
	ocv_v = float(bc.cells) * bc.full_cell_v
	voltage_v = ocv_v
	power_w = voltage_v * current_a
	avg_power_w = float(spec.get("mass_kg", 1.0)) * 9.81 * 12.5 + bc.avionics_power_w
	energy_used_wh = 0.0
	remaining_wh = (remaining_mah / 1000.0) * float(bc.cells) * bc.nominal_cell_v
	batt_alert_level = 1
	thermal_alert_level = 0
	voltage_thrust_scale = 1.0

func _reset_integrators() -> void:
	_int_pos = Vector2.ZERO
	_int_vel = Vector2.ZERO
	_int_alt = 0.0
	_int_alt_pos = 0.0
	_int_rate = Vector3.ZERO
	_prev_err_pos = Vector2.ZERO
	_prev_err_vel = Vector2.ZERO
	_prev_err_alt = 0.0
	_prev_err_alt_pos = 0.0
	_prev_err_att = Vector2.ZERO
	_prev_err_rate = Vector3.ZERO
	_d_pos = Vector2.ZERO
	_d_vel = Vector2.ZERO
	_d_alt = 0.0
	_d_alt_pos = 0.0
	_d_att = Vector2.ZERO
	_d_rate = Vector3.ZERO

func total_mass(spec: Dictionary) -> float:
	var base_m: float = float(phys_config.mass_kg) if phys_config != null else float(spec["mass_kg"])
	return base_m + maxf(0.0, payload_kg)

func inertia_tensor(spec: Dictionary) -> Vector3:
	if phys_config != null:
		var ratio := total_mass(spec) / maxf(0.1, float(phys_config.mass_kg))
		return (phys_config.inertia_diagonal as Vector3) * ratio
	var m := total_mass(spec)
	var l := float(spec["arm_length"])
	return Vector3(m * l * l * 0.42, m * l * l * 0.78, m * l * l * 0.42)

func apply_body_properties(body: RigidBody3D, spec: Dictionary) -> void:
	if body == null:
		return
	if phys_config == null:
		phys_config = PhysCfgRes.from_spec(spec)
	body.mass = total_mass(spec)
	body.inertia = inertia_tensor(spec)
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = phys_config.center_of_mass_offset
	body.linear_damp = 0.0
	body.angular_damp = 0.0

func hover_omega(spec: Dictionary) -> float:
	var m := total_mass(spec)
	var k_t := _thrust_coeff(spec)
	return sqrt((m * G) / maxf(1e-7, 4.0 * k_t))

func _thrust_coeff(spec: Dictionary) -> float:
	if phys_config != null:
		return float(phys_config.thrust_coeff_kt)
	var m_max := float(spec["mass_kg"]) + 2.2
	var max_w := 900.0 if bool(spec["skids"]) else 1250.0
	var f_max := (m_max * G * 2.15) / 4.0
	return f_max / (max_w * max_w)

func _torque_coeff(spec: Dictionary) -> float:
	if phys_config != null:
		return float(phys_config.torque_coeff_kq)
	return _thrust_coeff(spec) * float(spec["prop_radius"]) * 0.085

func compute_wind(elapsed: float, base_wind: float, wind_dir: float, pos: Vector3) -> Vector3:
	var gust := maxf(0.0, sin(elapsed * 0.23)) * 0.35 + 0.20 * sin(elapsed * 0.71) + 0.14 * sin(elapsed * 2.13)
	var spd := maxf(0.0, base_wind * (1.0 + gust))
	var turb_amp := minf(2.2, spd * 0.18)
	var tx := sin(elapsed * 3.1 + pos.x * 0.15) * turb_amp
	var ty := sin(elapsed * 2.4 + pos.z * 0.18) * turb_amp * 0.35
	var tz := cos(elapsed * 2.9 + pos.x * 0.12) * turb_amp
	wind_vec = Vector3(cos(wind_dir) * spd + tx, ty, sin(wind_dir) * spd + tz)
	return wind_vec

## Check DJI Combination Stick Command (CSC): both sticks down-inward OR down-outward held >= 0.6s
func check_csc(sticks: Dictionary, dt: float) -> bool:
	var lx := float(sticks.get("lx", 0.0))
	var ly := float(sticks.get("ly", 0.0))
	var rx := float(sticks.get("rx", 0.0))
	var ry := float(sticks.get("ry", 0.0))
	var inward := (lx > 0.70 and ly < -0.70 and rx < -0.70 and ry < -0.70)
	var outward := (lx < -0.70 and ly < -0.70 and rx > 0.70 and ry < -0.70)
	if inward or outward:
		csc_hold_sec += dt
		if csc_hold_sec >= 0.60:
			csc_hold_sec = 0.0
			return true
	else:
		csc_hold_sec = maxf(0.0, csc_hold_sec - dt * 2.5)
	return false

## Stability-Priority X-Quad Motor Mixer (pure static function — unit-testable!)
## Prioritizes Roll & Pitch stabilization over Yaw when motors saturate [min_f, max_f].
## Motor layout (top view): 0=FL(CW), 1=FR(CCW), 2=RR(CW), 3=RL(CCW)
static func mix_x_quad(base_f: float, pitch_m: float, roll_m: float, yaw_m: float, min_f: float, max_f: float) -> Dictionary:
	# Step 1: Allocate Roll & Pitch (stability first)
	var rp: Array[float] = [
		-pitch_m + roll_m, # 0=FL
		-pitch_m - roll_m, # 1=FR
		 pitch_m - roll_m, # 2=RR
		 pitch_m + roll_m, # 3=RL
	]
	var max_rp: float = maxf(maxf(rp[0], rp[1]), maxf(rp[2], rp[3]))
	var min_rp: float = minf(minf(rp[0], rp[1]), minf(rp[2], rp[3]))
	var span_rp := max_rp - min_rp
	var max_span := maxf(0.001, max_f - min_f)
	var sat := 0.0
	if span_rp > max_span:
		var k_rp := max_span / span_rp
		for i in range(4): rp[i] *= k_rp
		max_rp *= k_rp; min_rp *= k_rp
		sat = 1.0

	# Shift collective base_f only as much as needed to keep Roll/Pitch inside [min_f, max_f]
	var b := base_f
	if b + max_rp > max_f:
		sat = maxf(sat, clampf((b + max_rp - max_f) / maxf(0.1, max_f), 0.0, 1.0))
		b = max_f - max_rp
	if b + min_rp < min_f:
		sat = maxf(sat, clampf((min_f - (b + min_rp)) / maxf(0.1, max_f), 0.0, 1.0))
		b = min_f - min_rp

	# Step 2: Allocate Yaw strictly inside REMAINING headroom (stability has priority!)
	var y_sign: Array[float] = [MOTOR_DIR[0], MOTOR_DIR[1], MOTOR_DIR[2], MOTOR_DIR[3]]
	var y_scale := 1.0
	for i in range(4):
		var c_i := b + rp[i]
		var y_i := y_sign[i] * yaw_m
		if c_i + y_i > max_f and y_i > 1e-6:
			y_scale = minf(y_scale, maxf(0.0, (max_f - c_i) / y_i))
		elif c_i + y_i < min_f and y_i < -1e-6:
			y_scale = minf(y_scale, maxf(0.0, (min_f - c_i) / y_i))
	var yaw_eff := yaw_m * y_scale
	if y_scale < 0.99:
		sat = maxf(sat, 1.0 - y_scale)

	var out: Array[float] = [
		clampf(b + rp[0] + y_sign[0] * yaw_eff, min_f, max_f),
		clampf(b + rp[1] + y_sign[1] * yaw_eff, min_f, max_f),
		clampf(b + rp[2] + y_sign[2] * yaw_eff, min_f, max_f),
		clampf(b + rp[3] + y_sign[3] * yaw_eff, min_f, max_f),
	]
	return {
		"forces": out,
		"saturation": sat,
		"yaw_reduced": y_scale < 0.98,
		"yaw_scale": y_scale,
		"base_shifted": b,
	}

func _lpf_d(prev_d: float, raw_d: float, dt: float, cutoff_hz: float) -> float:
	var alpha := clampf((TAU * cutoff_hz * dt) / (1.0 + TAU * cutoff_hz * dt), 0.02, 0.92)
	return lerpf(prev_d, raw_d, alpha)

## Update motor RPM & asymmetric spin-up/coast-down in kinematic/hybrid modes (e.g. main.gd sync)
func update_motors_from_state(dt: float, spec: Dictionary, flying: bool, is_armed: bool, thrust_norm: float, sticks: Dictionary, yaw_rate_err: float = 0.0) -> void:
	var pp := _ensure_pid()
	var max_w := pp.max_omega
	var hover_w := hover_omega(spec)
	var pitch_cmd := float(sticks.get("ry", 0.0)) * 0.12
	var roll_cmd := float(sticks.get("rx", 0.0)) * 0.12
	var yaw_cmd := float(sticks.get("lx", 0.0)) * 0.10 + clampf(yaw_rate_err * 0.08, -0.08, 0.08)

	var mix_res := mix_x_quad(
		hover_w * hover_w * maxf(0.1, thrust_norm),
		hover_w * hover_w * pitch_cmd,
		hover_w * hover_w * roll_cmd,
		hover_w * hover_w * yaw_cmd,
		0.0, max_w * max_w
	)
	var forces: Array = mix_res["forces"]
	mixer_saturation = float(mix_res["saturation"])
	yaw_reduced = bool(mix_res["yaw_reduced"])

	var min_health := 1.0
	for i in range(4):
		var target_w := 0.0
		if flying:
			target_w = clampf(sqrt(maxf(0.0, float(forces[i]))), max_w * pp.idle_omega_ratio, max_w) * motor_health[i]
		elif is_armed:
			target_w = max_w * pp.idle_omega_ratio * motor_health[i]
		var tau := pp.tau_motor_up if target_w >= motor_omega[i] else pp.tau_motor_down
		motor_omega[i] += (target_w - motor_omega[i]) * minf(1.0, dt / maxf(0.01, tau))
		motor_cmd[i] = clampf(motor_omega[i] / max_w, 0.0, 1.0)
		motor_rpm[i] = motor_omega[i] * 60.0 / TAU
		min_health = minf(min_health, motor_health[i])
	# Coherent vibration from damaged prop/motor scales with RPM
	var mean_cmd := (motor_cmd[0] + motor_cmd[1] + motor_cmd[2] + motor_cmd[3]) * 0.25
	vibration_amp = clampf((1.0 - min_health) * mean_cmd * 1.4 + vrs_intensity * 0.35, 0.0, 1.0)

	dbg_state["armed"] = is_armed or flying
	dbg_state["mixer_sat"] = mixer_saturation
	dbg_state["yaw_reduced"] = yaw_reduced
	dbg_state["vib"] = vibration_amp

func step_body(body: RigidBody3D, dt: float, spec: Dictionary, mode: String, sticks: Dictionary, agl: float, elapsed: float, base_wind: float, wind_dir: float, motors_armed: bool, target_vel_override: Vector3 = Vector3(999, 999, 999)) -> void:
	var pp := _ensure_pid()
	if phys_config == null:
		phys_config = PhysCfgRes.from_spec(spec)
	var m := total_mass(spec)
	body.mass = m
	var k_t := _thrust_coeff(spec)
	var k_q := _torque_coeff(spec)
	var max_w := minf(pp.max_omega, float(phys_config.max_omega_rad_s))
	var gains: Dictionary = MODE_GAINS.get(mode, MODE_GAINS["normal"])
	var mode_scale: float = pp.cine_scale if mode == "cine" else (pp.sport_scale if mode == "sport" else pp.normal_scale)
	var d_hz := pp.d_lpf_hz
	var inv_dt := 1.0 / maxf(0.0005, dt)

	# Wind & relative airspeed
	var wv := compute_wind(elapsed, base_wind, wind_dir, body.global_position)
	var vel := body.linear_velocity
	var air_vel := vel - wv

	# Altitude + temperature density & icing
	var alt_asl := maxf(0.0, body.global_position.y)
	var temp_k := ambient_temp_c + 273.15
	air_density_ratio = clampf(exp(-alt_asl / 8500.0) * (293.15 / maxf(230.0, temp_k)), 0.58, 1.15)
	if ambient_temp_c <= 4.0 and rain_active:
		icing_level = minf(1.0, icing_level + dt * 0.045)
	else:
		icing_level = maxf(0.0, icing_level - dt * 0.08)
	var env_thrust_mult := air_density_ratio * (1.0 - icing_level * 0.20) * thrust_cal_scale

	# Ground Effect (Cheeseman-Bennett)
	var prop_r := float(spec["prop_radius"])
	var h_eff := maxf(prop_r * 0.6, agl)
	var ratio := prop_r / (4.0 * h_eff)
	ige_factor = clampf(1.0 / maxf(0.55, 1.0 - ratio * ratio), 1.0, 1.28) if agl < prop_r * 5.0 else 1.0

	# Vortex Ring State (VRS)
	var h_spd := Vector2(air_vel.x, air_vel.z).length()
	if vel.y < -1.8 and vel.y > -7.2 and h_spd < 2.8 and agl > 1.5:
		var v_peak := 1.0 - clampf(absf(vel.y + 3.8) / 3.0, 0.0, 1.0)
		var h_fade := 1.0 - clampf(h_spd / 2.8, 0.0, 1.0)
		vrs_intensity = clampf(v_peak * h_fade, 0.0, 1.0)
	else:
		vrs_intensity = lerpf(vrs_intensity, 0.0, minf(1.0, dt * 4.0))

	# Always update IMU sensor suite & complementary attitude estimator at imu_hz (even on ground)
	var euler_g := body.global_transform.basis.get_euler(EULER_ORDER_YXZ)
	if imu_sensors == null:
		imu_sensors = SensorsRes.new()
		imu_sensors.reset_imu(euler_g.x, euler_g.z, pp.imu_gyro_bias_std)
	var imu_dt := 1.0 / maxf(30.0, pp.imu_hz)
	_imu_accum += dt
	if _imu_accum >= imu_dt:
		while _imu_accum >= imu_dt:
			imu_sensors.update_imu(imu_dt, body.global_transform.basis, body.angular_velocity, last_accel, pp.imu_gyro_noise, pp.imu_accel_noise, pp.imu_comp_alpha)
			_imu_accum -= imu_dt

	if not motors_armed:
		armed = false
		pos_hold_active = false
		for i in range(4):
			motor_cmd[i] = 0.0
			motor_omega[i] += (0.0 - motor_omega[i]) * minf(1.0, dt / maxf(0.01, pp.tau_motor_down * 1.4))
			motor_rpm[i] = motor_omega[i] * 60.0 / TAU
			motor_thrust[i] = 0.0
		_reset_integrators()
		mixer_saturation = 0.0; yaw_reduced = false; vibration_amp = 0.0
		_update_battery(dt, spec, 0.4, false)
		return
	armed = true

	var euler := euler_g
	var cur_yaw := euler.y
	var cur_pitch := imu_sensors.est_pitch if pp.imu_enabled else euler.x
	var cur_roll := imu_sensors.est_roll if pp.imu_enabled else euler.z
	var loc_rate := imu_sensors.est_gyro_local if pp.imu_enabled else (body.global_transform.basis.inverse() * body.angular_velocity)

	var fwd := Vector3(-sin(cur_yaw), 0.0, -cos(cur_yaw))
	var rgt := Vector3(cos(cur_yaw), 0.0, -sin(cur_yaw))

	var nc := _ensure_nav()
	if mode != _last_flight_mode:
		# Smooth mode transition: clear outer-loop integrators to prevent jumps
		_int_pos = Vector2.ZERO
		_int_vel = Vector2.ZERO
		_int_alt_pos = 0.0
		_prev_err_pos = Vector2.ZERO
		_prev_err_alt_pos = 0.0
		_d_pos = Vector2.ZERO
		_d_alt_pos = 0.0
		if not (mode in ["cine", "normal", "sport", "pos_hold"]):
			pos_hold_active = false
		if not (mode in ["cine", "normal", "sport", "pos_hold", "alt_hold"]):
			alt_hold_active = false
		_last_flight_mode = mode

	var tgt_spd := float(gains["max_spd"])
	var tgt_asc := float(gains["max_v"])
	var tgt_dsc := float(gains["max_v"])
	var tgt_tilt_deg := float(gains["max_tilt_deg"])
	if mode == "cine":
		tgt_spd = pp.max_h_cine; tgt_asc = pp.max_ascent_cine; tgt_dsc = pp.max_descent_cine; tgt_tilt_deg = pp.max_tilt_cine_deg
	elif mode == "normal" or mode == "pos_hold":
		tgt_spd = pp.max_h_normal; tgt_asc = pp.max_ascent_normal; tgt_dsc = pp.max_descent_normal; tgt_tilt_deg = pp.max_tilt_normal_deg
	elif mode == "sport":
		tgt_spd = pp.max_h_sport; tgt_asc = pp.max_ascent_sport; tgt_dsc = pp.max_descent_sport; tgt_tilt_deg = pp.max_tilt_sport_deg
	elif mode == "atti" or mode == "alt_hold" or mode == "stabilize":
		tgt_spd = pp.max_h_sport; tgt_asc = pp.max_ascent_normal; tgt_dsc = pp.max_descent_normal
	var tgt_tilt := clampf(deg_to_rad(tgt_tilt_deg), 0.1, nc.max_tilt_rad)
	if not _env_inited:
		_eff_max_spd = tgt_spd; _eff_max_ascent = tgt_asc; _eff_max_descent = tgt_dsc; _eff_max_tilt = tgt_tilt
		_env_inited = true
	else:
		var env_k := clampf(dt * 3.5, 0.0, 1.0)
		_eff_max_spd = lerpf(_eff_max_spd, tgt_spd, env_k)
		_eff_max_ascent = lerpf(_eff_max_ascent, tgt_asc, env_k)
		_eff_max_descent = lerpf(_eff_max_descent, tgt_dsc, env_k)
		_eff_max_tilt = lerpf(_eff_max_tilt, tgt_tilt, env_k)
	var max_tilt := _eff_max_tilt
	var use_override := target_vel_override.x < 900.0
	var max_spd := _eff_max_spd
	var stick_h_mag := Vector2(float(sticks["rx"]), float(sticks["ry"])).length()
	var stick_v := float(sticks["ly"])

	var gps_ok := imu_sensors.gps_valid and imu_sensors.gps_eph <= nc.gps_max_eph_ok_m and imu_sensors.gps_age_s <= nc.gps_timeout_s
	var baro_ok := imu_sensors.baro_valid
	var is_gps_mode := mode in ["cine", "normal", "sport", "pos_hold"]
	var is_alt_mode := is_gps_mode or mode == "alt_hold"
	if is_gps_mode and not gps_ok:
		gps_degraded_alert = true
		effective_mode = nc.gps_loss_fallback
		pos_hold_active = false
		_int_pos = Vector2.ZERO
	else:
		gps_degraded_alert = false
		effective_mode = mode
	baro_degraded_alert = is_alt_mode and not baro_ok

	# --- Level 0: GPS Position Hold & Altitude Hold (cascaded outer loops) ---
	var des_v_h := Vector3.ZERO
	var des_vy := 0.0
	var des_pitch := 0.0
	var des_roll := 0.0
	var err_v_dbg := Vector3.ZERO

	var meas_xz := imu_sensors.gps_pos if imu_sensors.nav_synced else Vector2(body.global_position.x, body.global_position.z)
	var meas_alt := imu_sensors.est_alt if imu_sensors.nav_synced else body.global_position.y

	if use_override:
		pos_hold_active = false
		alt_hold_active = false
		des_v_h = Vector3(target_vel_override.x, 0.0, target_vel_override.z)
		des_vy = target_vel_override.y
	else:
		if effective_mode in ["atti", "stabilize", "alt_hold", "manual"]:
			pos_hold_active = false
			pos_error_m = 0.0
			des_pitch = clampf(-float(sticks["ry"]) * max_tilt, -max_tilt, max_tilt)
			des_roll = clampf(-float(sticks["rx"]) * max_tilt, -max_tilt, max_tilt)
			_int_pos = Vector2.ZERO; _int_vel = Vector2.ZERO
			_prev_des_vh = Vector3(vel.x, 0.0, vel.z)
		else:
			if stick_h_mag < 0.05:
				if not pos_hold_active:
					pos_hold_active = true
					hold_pos.x = meas_xz.x
					hold_pos.z = meas_xz.y
					hold_latlon = Vector2(
						48.856613 - hold_pos.z / 111320.0,
						2.352222 + hold_pos.x / (111320.0 * cos(deg_to_rad(48.856613)))
					)
					_prev_err_pos = Vector2.ZERO
					_int_pos = Vector2.ZERO
					_prev_des_vh = Vector3(vel.x, 0.0, vel.z)
				var e_pos := Vector2(hold_pos.x - meas_xz.x, hold_pos.z - meas_xz.y)
				pos_error_m = e_pos.length()
				_d_pos.x = _lpf_d(_d_pos.x, (e_pos.x - _prev_err_pos.x) * inv_dt, dt, d_hz * 0.5)
				_d_pos.y = _lpf_d(_d_pos.y, (e_pos.y - _prev_err_pos.y) * inv_dt, dt, d_hz * 0.5)
				_prev_err_pos = e_pos
				if mixer_saturation < 0.5 and pos_error_m > nc.pos_tolerance_m * 0.5 and pos_error_m < 1.0:
					_int_pos = (_int_pos + e_pos * dt).clamp(Vector2(-1.5, -1.5), Vector2(1.5, 1.5))
				elif pos_error_m >= 1.0:
					_int_pos *= maxf(0.0, 1.0 - dt * 2.0)
				var raw_vh := Vector3(
					e_pos.x * nc.kp_pos + _int_pos.x * nc.ki_pos + _d_pos.x * nc.kd_pos,
					0.0,
					e_pos.y * nc.kp_pos + _int_pos.y * nc.ki_pos + _d_pos.y * nc.kd_pos
				).limit_length(minf(max_spd, nc.max_pos_speed))
				var dv_h := raw_vh - _prev_des_vh
				var max_dv_h := nc.max_pos_accel * dt
				if dv_h.length() > max_dv_h:
					raw_vh = _prev_des_vh + dv_h.normalized() * max_dv_h
				des_v_h = raw_vh
			else:
				pos_hold_active = false
				pos_error_m = 0.0
				_int_pos *= maxf(0.0, 1.0 - dt * 4.0)
				des_v_h = (fwd * float(sticks["ry"]) + rgt * float(sticks["rx"])) * max_spd
			_prev_des_vh = des_v_h

		# Altitude Hold outer loop (when vertical stick centered in hold modes & baro valid)
		if (effective_mode in ["cine", "normal", "sport", "pos_hold", "alt_hold"]) and baro_ok:
			if absf(stick_v) < nc.throttle_deadzone:
				if not alt_hold_active:
					alt_hold_active = true
					hold_alt = meas_alt
					_prev_err_alt_pos = 0.0
					_int_alt_pos = 0.0
				var e_alt := hold_alt - meas_alt
				alt_error_m = absf(e_alt)
				_d_alt_pos = _lpf_d(_d_alt_pos, (e_alt - _prev_err_alt_pos) * inv_dt, dt, d_hz * 0.5)
				_prev_err_alt_pos = e_alt
				if mixer_saturation < 0.5 and alt_error_m > nc.alt_tolerance_m * 0.5:
					_int_alt_pos = clampf(_int_alt_pos + e_alt * dt, -2.5, 2.5)
				des_vy = clampf(e_alt * nc.kp_alt + _int_alt_pos * nc.ki_alt + _d_alt_pos * nc.kd_alt, -_eff_max_descent, _eff_max_ascent)
			else:
				alt_hold_active = false
				alt_error_m = 0.0
				_int_alt_pos *= maxf(0.0, 1.0 - dt * 4.0)
				des_vy = stick_v * (_eff_max_ascent if stick_v >= 0.0 else _eff_max_descent)
		else:
			alt_hold_active = false
			alt_error_m = 0.0
			_int_alt_pos = 0.0
			des_vy = stick_v * (_eff_max_ascent if stick_v >= 0.0 else _eff_max_descent)

	# --- Level 1: Velocity -> Desired Attitude (with anti-windup & LPF derivative + active braking) ---
	if use_override or not (effective_mode in ["atti", "stabilize", "alt_hold", "manual"]):
		var err_h := des_v_h - Vector3(vel.x, 0.0, vel.z)
		var loc_f := err_h.dot(fwd)
		var loc_r := err_h.dot(rgt)
		err_v_dbg = Vector3(loc_r, des_vy - vel.y, loc_f)
		var ev2 := Vector2(loc_f, loc_r)
		_d_vel.x = _lpf_d(_d_vel.x, (ev2.x - _prev_err_vel.x) * inv_dt, dt, d_hz)
		_d_vel.y = _lpf_d(_d_vel.y, (ev2.y - _prev_err_vel.y) * inv_dt, dt, d_hz)
		_prev_err_vel = ev2
		var brake_k := float(gains["brake"]) if stick_h_mag < 0.05 else 1.0
		var kp_v := pp.kp_vel * mode_scale * brake_k
		var raw_p := -(loc_f * kp_v * 0.048 + _int_vel.x * pp.ki_vel * 0.045 + _d_vel.x * pp.kd_vel * 0.04)
		var raw_r := -(loc_r * kp_v * 0.048 + _int_vel.y * pp.ki_vel * 0.045 + _d_vel.y * pp.kd_vel * 0.04)
		des_pitch = clampf(raw_p, -max_tilt, max_tilt)
		des_roll = clampf(raw_r, -max_tilt, max_tilt)
		# Conditional anti-windup: only integrate when axis is not saturated
		if absf(raw_p) < max_tilt and mixer_saturation < 0.45:
			_int_vel.x = clampf(_int_vel.x + loc_f * dt, -3.5, 3.5)
		if absf(raw_r) < max_tilt and mixer_saturation < 0.45:
			_int_vel.y = clampf(_int_vel.y + loc_r * dt, -3.5, 3.5)

	# Altitude / Vertical velocity PID with anti-windup & D-term filter
	var err_vy := des_vy - vel.y
	_d_alt = _lpf_d(_d_alt, (err_vy - _prev_err_alt) * inv_dt, dt, d_hz)
	_prev_err_alt = err_vy
	var cos_tilt := maxf(0.45, cos(cur_pitch) * cos(cur_roll))
	var raw_thrust := (m * G + m * (err_vy * pp.kp_alt_vel + _int_alt * pp.ki_alt_vel + _d_alt * pp.kd_alt_vel)) / cos_tilt
	var max_total_f := 4.0 * k_t * max_w * max_w * env_thrust_mult
	var min_total_f := m * G * 0.10
	if raw_thrust > min_total_f and raw_thrust < max_total_f and mixer_saturation < 0.5:
		_int_alt = clampf(_int_alt + err_vy * dt, -3.5, 3.5)
	var base_thrust := clampf(raw_thrust, min_total_f, max_total_f)

	# --- Level 2: Attitude -> Desired Angular Rate (Independent Roll & Pitch + Setpoint Shaping) ---
	var sp_alpha := clampf(dt * pp.setpoint_smooth_hz, 0.02, 1.0)
	_sp_pitch = lerpf(_sp_pitch, des_pitch, sp_alpha)
	_sp_roll = lerpf(_sp_roll, des_roll, sp_alpha)
	var raw_yaw_rate := -float(sticks["lx"]) * deg_to_rad(float(spec["max_yaw_rate"].get(mode, spec["max_yaw_rate"].get("normal", 180.0))))
	_sp_yaw_rate = lerpf(_sp_yaw_rate, raw_yaw_rate, sp_alpha)

	var err_att := Vector2(_sp_pitch - cur_pitch, _sp_roll - cur_roll)
	_d_att.x = _lpf_d(_d_att.x, (err_att.x - _prev_err_att.x) * inv_dt, dt, d_hz)
	_d_att.y = _lpf_d(_d_att.y, (err_att.y - _prev_err_att.y) * inv_dt, dt, d_hz)
	_prev_err_att = err_att
	var des_rate := Vector3.ZERO
	if effective_mode == "manual" and not use_override:
		des_rate = Vector3(
			-float(sticks["ry"]) * deg_to_rad(180.0),
			_sp_yaw_rate,
			-float(sticks["rx"]) * deg_to_rad(180.0)
		)
	else:
		des_rate = Vector3(
			err_att.x * pp.kp_pitch_att * mode_scale + _d_att.x * pp.kd_pitch_att,
			_sp_yaw_rate,
			err_att.y * pp.kp_roll_att * mode_scale + _d_att.y * pp.kd_roll_att
		)

	# --- Level 3: Independent Per-Axis Angular Rate PID -> Moments ---
	var rate_err := des_rate - loc_rate
	_d_rate.x = _lpf_d(_d_rate.x, (rate_err.x - _prev_err_rate.x) * inv_dt, dt, d_hz)
	_d_rate.y = _lpf_d(_d_rate.y, (rate_err.y - _prev_err_rate.y) * inv_dt, dt, d_hz)
	_d_rate.z = _lpf_d(_d_rate.z, (rate_err.z - _prev_err_rate.z) * inv_dt, dt, d_hz)
	_prev_err_rate = rate_err
	if mixer_saturation < 0.45:
		_int_rate = (_int_rate + rate_err * dt).clamp(Vector3(-0.6, -0.6, -0.6), Vector3(0.6, 0.6, 0.6))

	var base_f := base_thrust * 0.25
	var auth_f := maxf(base_f, (m * G * 0.25) * 0.55)
	var mr_lim := pp.max_moment_ratio_rp
	var my_lim := pp.max_moment_ratio_yaw
	var m_p := -auth_f * clampf((rate_err.x * pp.kp_pitch_rate * mode_scale + _int_rate.x * pp.ki_pitch_rate * mode_scale + _d_rate.x * pp.kd_pitch_rate) * 0.16, -mr_lim, mr_lim)
	var m_r := -auth_f * clampf((rate_err.z * pp.kp_roll_rate * mode_scale + _int_rate.z * pp.ki_roll_rate * mode_scale + _d_rate.z * pp.kd_roll_rate) * 0.16, -mr_lim, mr_lim)
	var m_y := auth_f * clampf((rate_err.y * pp.kp_yaw_rate * mode_scale + _int_rate.y * pp.ki_yaw_rate * mode_scale + _d_rate.y * pp.kd_yaw_rate) * 0.18, -my_lim, my_lim)

	# --- Stability-Priority X-Quad Motor Mixer @ controller_hz ---
	var max_f_motor := k_t * max_w * max_w
	var min_f_motor := k_t * pow(max_w * pp.idle_omega_ratio, 2.0)
	var ctrl_dt := 1.0 / maxf(30.0, pp.controller_hz)
	_ctrl_accum += dt
	var f_req: Array = _last_f_req
	if _ctrl_accum >= ctrl_dt or _last_f_req[0] <= 0.0:
		while _ctrl_accum >= ctrl_dt:
			_ctrl_accum -= ctrl_dt
		var mix_res := mix_x_quad(base_f, m_p, m_r, m_y, min_f_motor, max_f_motor)
		f_req = mix_res["forces"]
		for mi in range(4): _last_f_req[mi] = float(f_req[mi])
		mixer_saturation = float(mix_res["saturation"])
		yaw_reduced = bool(mix_res["yaw_reduced"])

	var arm_l := (float(phys_config.arm_length_m) if phys_config != null else float(spec["arm_length"])) * 0.7071
	var motor_pos: Array[Vector3] = [
		Vector3(-arm_l, 0.05, -arm_l),
		Vector3( arm_l, 0.05, -arm_l),
		Vector3( arm_l, 0.05,  arm_l),
		Vector3(-arm_l, 0.05,  arm_l),
	]

	var bc := _ensure_batt(spec)
	var total_force_local := Vector3.ZERO
	var total_torque_local := Vector3.ZERO
	var total_power_w := 0.0
	var min_health := 1.0
	var p_lim := float(phys_config.motor_power_limit_w) if phys_config != null else 480.0
	if batt_alert_level >= 4:
		p_lim *= bc.danger_power_cap_ratio
	var max_w_eff := max_w * voltage_thrust_scale
	var com_off: Vector3 = phys_config.center_of_mass_offset if phys_config != null else Vector3.ZERO
	var tau_up := float(phys_config.tau_motor_up_s) if phys_config != null else pp.tau_motor_up
	var tau_dn := float(phys_config.tau_motor_down_s) if phys_config != null else pp.tau_motor_down
	var eta_drive := maxf(0.45, bc.motor_efficiency * bc.esc_efficiency)
	var drag_mult := 1.0 + (0.06 if rain_active else 0.0) + icing_level * 0.14
	var hover_w_ref := sqrt(maxf(0.1, (m * G * 0.25) / maxf(1e-7, k_t)))

	for i in range(4):
		var target_w := clampf(sqrt(maxf(0.0, float(f_req[i])) / maxf(1e-7, k_t)), max_w * pp.idle_omega_ratio, max_w_eff) * motor_health[i]
		var est_f := k_t * target_w * target_w
		var est_p := (est_f * 7.8 * (0.45 + 0.55 * (target_w / maxf(1.0, hover_w_ref))) * drag_mult) / eta_drive
		if est_p > p_lim and p_lim > 10.0:
			target_w *= sqrt(p_lim / est_p)
		motor_cmd[i] = target_w / max_w
		# Asymmetric first-order motor acceleration vs deceleration lag
		var tau_i := tau_up if target_w >= motor_omega[i] else tau_dn
		motor_omega[i] += (target_w - motor_omega[i]) * minf(1.0, dt / maxf(0.01, tau_i))
		motor_rpm[i] = motor_omega[i] * 60.0 / TAU
		var f_i := k_t * motor_omega[i] * motor_omega[i] * ige_factor * env_thrust_mult * (1.0 - vrs_intensity * 0.28)
		motor_thrust[i] = f_i
		total_force_local.y += f_i
		var r_vec: Vector3 = motor_pos[i] - com_off - Vector3(0.0, 0.0, 0.02 if payload_kg > 0.0 else 0.0)
		total_torque_local += r_vec.cross(Vector3(0.0, f_i, 0.0))
		total_torque_local.y += MOTOR_DIR[i] * k_q * motor_omega[i] * motor_omega[i]
		var p_mech_i := f_i * 7.8 * (0.45 + 0.55 * (motor_omega[i] / maxf(1.0, hover_w_ref))) * drag_mult
		var p_elec_i := p_mech_i / eta_drive
		motor_mech_power_w[i] = p_mech_i
		motor_power_w[i] = p_elec_i
		motor_current_a[i] = p_elec_i / maxf(8.0, voltage_v)
		total_power_w += p_elec_i
		min_health = minf(min_health, motor_health[i])

	var mean_cmd := (motor_cmd[0] + motor_cmd[1] + motor_cmd[2] + motor_cmd[3]) * 0.25
	vibration_amp = clampf((1.0 - min_health) * mean_cmd * 1.45 + vrs_intensity * 0.35, 0.0, 1.0)

	var world_force := body.global_transform.basis * total_force_local
	var world_torque := body.global_transform.basis * total_torque_local

	# 3-Axis aerodynamic drag (quadratic + linear) & angular damping
	var dq: Vector3 = phys_config.drag_quad_coeff if phys_config != null else Vector3(0.28, 0.62, 0.28)
	var dl: Vector3 = phys_config.drag_linear_coeff if phys_config != null else Vector3(0.45, 0.30, 0.45)
	var ang_d := float(phys_config.angular_drag_coeff) if phys_config != null else 0.45
	var skid_k := 1.0 + (0.35 if bool(spec["skids"]) else 0.0)
	var cd_x := dq.x * drag_scale * air_density_ratio * skid_k
	var cd_y := dq.y * drag_scale * air_density_ratio
	var cd_z := dq.z * drag_scale * air_density_ratio * skid_k
	var drag := Vector3(
		-air_vel.x * absf(air_vel.x) * cd_x - air_vel.x * dl.x,
		-air_vel.y * absf(air_vel.y) * cd_y - air_vel.y * dl.y,
		-air_vel.z * absf(air_vel.z) * cd_z - air_vel.z * dl.z
	)
	if vrs_intensity > 0.05 or vibration_amp > 0.08:
		world_torque += Vector3(sin(elapsed * 23.0), 0.0, cos(elapsed * 19.0)) * (vrs_intensity * 0.85 + vibration_amp * 0.55) * m

	body.apply_central_force(world_force + drag)
	var ang_drag := Vector3(body.angular_velocity.x * ang_d, body.angular_velocity.y * ang_d * 2.5, body.angular_velocity.z * ang_d) * m
	body.apply_torque(world_torque - ang_drag)

	last_accel = (vel - _prev_vel) * inv_dt
	_prev_vel = vel

	# Update live debug dictionary
	dbg_state = {
		"profile": pp.profile_id, "mode": mode, "effective_mode": effective_mode,
		"armed": armed, "pos_hold": pos_hold_active, "alt_hold": alt_hold_active,
		"hold_alt": hold_alt, "pos_err": pos_error_m, "alt_err": alt_error_m,
		"gps_degraded": gps_degraded_alert, "baro_degraded": baro_degraded_alert,
		"sp_vel": des_v_h + Vector3(0, des_vy, 0), "meas_vel": vel, "err_vel": err_v_dbg,
		"sp_att": Vector2(rad_to_deg(des_pitch), rad_to_deg(des_roll)),
		"meas_att": Vector2(rad_to_deg(cur_pitch), rad_to_deg(cur_roll)),
		"err_att": Vector2(rad_to_deg(err_att.x), rad_to_deg(err_att.y)),
		"sp_rate": Vector3(rad_to_deg(des_rate.x), rad_to_deg(des_rate.y), rad_to_deg(des_rate.z)),
		"meas_rate": Vector3(rad_to_deg(loc_rate.x), rad_to_deg(loc_rate.y), rad_to_deg(loc_rate.z)),
		"err_rate": Vector3(rad_to_deg(rate_err.x), rad_to_deg(rate_err.y), rad_to_deg(rate_err.z)),
		"mixer_sat": mixer_saturation, "yaw_reduced": yaw_reduced, "vib": vibration_amp,
	}

	var total_elec_w := total_power_w + bc.avionics_power_w
	var v_nom := maxf(float(bc.cells) * 3.05, voltage_v)
	var load_amps := total_elec_w / maxf(10.0, v_nom)
	_update_battery(dt, spec, load_amps, true, air_vel.length())

func _lipo_ocv_per_cell(soc_pct: float, bc: BattCfgRes) -> float:
	var s := clampf(soc_pct / 100.0, 0.0, 1.0)
	var v0 := bc.min_cell_v
	var v_knee := minf(bc.full_cell_v - 0.15, v0 + 0.30)
	var v_plat_hi := minf(bc.full_cell_v - 0.05, v0 + 0.72)
	if s < 0.12:
		return lerpf(v0, v_knee, s / 0.12)
	elif s < 0.82:
		return lerpf(v_knee, v_plat_hi, (s - 0.12) / 0.70)
	return lerpf(v_plat_hi, bc.full_cell_v, (s - 0.82) / 0.18)

func _update_battery(dt: float, spec: Dictionary, target_amps: float, flying: bool, air_speed: float = 0.0) -> void:
	var bc := _ensure_batt(spec)
	current_a = lerpf(current_a, target_amps, minf(1.0, dt * 4.5))
	var cells := float(bc.cells)
	soh_pct = bc.soh_pct
	cycle_count = bc.cycle_count
	var soh_factor := clampf(soh_pct / 100.0, 0.65, 1.0)
	var temp_factor := 1.0 + clampf((20.0 - battery_temp_c) * 0.030, -0.15, 0.95)
	capacity_temp_factor = 1.0 - clampf((15.0 - battery_temp_c) * 0.015, 0.0, 0.35)
	effective_capacity_mah = maxf(200.0, bc.capacity_mah * soh_factor * capacity_temp_factor)
	var r_eff := bc.internal_res_ohm * temp_factor * (1.0 + (1.0 - soh_factor) * bc.soh_res_growth)

	if flying:
		var d_mah := (current_a * 1000.0 * dt) / 3600.0
		remaining_mah = clampf(remaining_mah - d_mah, 0.0, effective_capacity_mah)
		battery_pct = clampf((remaining_mah / effective_capacity_mah) * 100.0, 0.0, 100.0)
		_cycle_depth_used = maxf(_cycle_depth_used, (100.0 - battery_pct) / 100.0)
		energy_used_wh += (voltage_v * current_a * dt) / 3600.0
		var heat_w := current_a * current_a * r_eff
		var cool_k := 0.035 + minf(0.06, air_speed * 0.004)
		battery_temp_c += (heat_w * 0.075 - (battery_temp_c - ambient_temp_c) * cool_k) * dt
	else:
		battery_temp_c = lerpf(battery_temp_c, ambient_temp_c + 1.0, dt * 0.05)
	battery_temp_c = clampf(battery_temp_c, -10.0, 72.0)

	# ESC & 4-motor thermal model
	var esc_loss_w := (power_w * (1.0 - bc.esc_efficiency)) if flying else 0.5
	var esc_cool := 0.09 + minf(0.14, air_speed * 0.012)
	esc_temp_c = clampf(esc_temp_c + (esc_loss_w * 0.14 - (esc_temp_c - ambient_temp_c) * esc_cool) * dt, -10.0, 115.0)
	var max_mot_t := -50.0
	for mi in range(4):
		var m_loss := (motor_power_w[mi] * (1.0 - bc.motor_efficiency)) if flying else 0.1
		var m_cool := 0.10 + minf(0.16, air_speed * 0.014 + motor_cmd[mi] * 0.06)
		motor_temps_c[mi] = clampf(motor_temps_c[mi] + (m_loss * 0.22 - (motor_temps_c[mi] - ambient_temp_c) * m_cool) * dt, -10.0, 125.0)
		max_mot_t = maxf(max_mot_t, motor_temps_c[mi])

	# OCV + Ohmic Sag + Polarization Relaxation
	ocv_v = cells * _lipo_ocv_per_cell(battery_pct, bc)
	var r_pol := r_eff * bc.polarization_res_ratio
	_pol_drop_v += ((current_a * r_pol) - _pol_drop_v) * minf(1.0, dt / maxf(0.2, bc.polarization_tau_s))
	var target_v := maxf(cells * 2.95, ocv_v - current_a * r_eff - _pol_drop_v)
	voltage_v = lerpf(voltage_v, target_v, minf(1.0, dt / maxf(0.05, bc.sag_tau_s)))
	cell_voltage_v = voltage_v / maxf(1.0, cells)

	power_w = voltage_v * current_a
	avg_power_w = lerpf(maxf(bc.avionics_power_w, avg_power_w), maxf(bc.avionics_power_w, power_w), minf(1.0, dt * 0.35))
	remaining_wh = (remaining_mah / 1000.0) * maxf(cells * bc.min_cell_v, ocv_v * 0.96)

	# 4-Level Low-Battery Protection & Electrical->Thrust Coupling
	if battery_pct <= bc.danger_soc_pct or cell_voltage_v <= bc.danger_cell_v:
		batt_alert_level = 4
	elif battery_pct <= bc.critical_soc_pct or cell_voltage_v <= bc.critical_cell_v:
		batt_alert_level = 3
	elif battery_pct <= bc.low_soc_pct:
		batt_alert_level = 2
	else:
		batt_alert_level = 1

	if battery_temp_c >= bc.batt_temp_critical_c or esc_temp_c >= bc.esc_temp_critical_c or max_mot_t >= bc.motor_temp_critical_c:
		thermal_alert_level = 2
	elif battery_temp_c >= bc.batt_temp_elevated_c or esc_temp_c >= bc.esc_temp_elevated_c or max_mot_t >= bc.motor_temp_elevated_c:
		thermal_alert_level = 1
	else:
		thermal_alert_level = 0

	var v_ratio := voltage_v / maxf(10.0, cells * bc.nominal_cell_v)
	var raw_scale := lerpf(1.0, v_ratio, bc.kv_voltage_coupling)
	if batt_alert_level >= 4:
		raw_scale *= lerpf(1.0, 0.88, 1.0)
	voltage_thrust_scale = clampf(raw_scale, bc.min_voltage_throttle_scale, 1.08)

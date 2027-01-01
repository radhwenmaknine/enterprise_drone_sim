class_name MotorModel
extends RefCounted
## Independent 4-motor propulsion & ESC simulation model (with FlightPhysics facade compatibility).
## Models: command input -> ESC 1st-order filter -> asymmetric rotor RPM dynamics -> T = kT*w^2
## -> mechanical/electrical power -> motor/ESC thermal state -> controlled degradation/failure modes.

const FlightPhysicsRes := preload("res://scripts/flight_physics.gd")
const DEFAULT_CFG_PATH := "res://data/motor_config.json"

var _phys: FlightPhysicsRes
var motors: Array[Dictionary] = []

func _init() -> void:
	reset_motors("mavic3t")

func bind(phys: FlightPhysicsRes) -> void:
	_phys = phys

func reset_motors(preset_id: String = "mavic3t", ambient_temp_c: float = 20.0) -> void:
	motors.clear()
	for i in range(4):
		motors.append({
			"idx": i,
			"max_omega_rad_s": 1250.0,
			"idle_omega_ratio": 0.16,
			"k_t": 1.85e-5,
			"k_q": 2.00e-6,
			"tau_esc_s": 0.008,
			"tau_up_s": 0.030,
			"tau_down_s": 0.052,
			"eta_motor": 0.84,
			"eta_esc": 0.95,
			"power_limit_w": 180.0,
			"nominal_bus_v": 15.28,
			"health": 1.0,
			"failure_mode": "none", # none, power_loss, stuck_idle, cutoff, overheat_derate
			"cmd": 0.0,
			"esc_cmd": 0.0,
			"omega": 0.0,
			"rpm": 0.0,
			"thrust_n": 0.0,
			"torque_nm": 0.0,
			"mech_power_w": 0.0,
			"elec_power_w": 0.0,
			"current_a": 0.0,
			"temp_c": ambient_temp_c + 2.0,
			"esc_temp_c": ambient_temp_c + 2.0,
		})
	load_config(preset_id, DEFAULT_CFG_PATH)

func load_config(preset_id: String, json_path: String = DEFAULT_CFG_PATH) -> bool:
	if not FileAccess.file_exists(json_path):
		return false
	var f := FileAccess.open(json_path, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false
	var presets: Dictionary = parsed.get("presets", {})
	var p: Dictionary = presets.get(preset_id, presets.get("mavic3t", {}))
	if p.is_empty():
		return false
	for m in motors:
		for key in ["max_omega_rad_s", "idle_omega_ratio", "k_t", "k_q", "tau_esc_s", "tau_up_s", "tau_down_s", "eta_motor", "eta_esc", "power_limit_w", "nominal_bus_v"]:
			if p.has(key):
				m[key] = float(p[key])
	return true

func configure_motor(idx: int, overrides: Dictionary) -> void:
	if idx < 0 or idx >= motors.size():
		return
	for k in overrides.keys():
		motors[idx][k] = overrides[k]

func set_failure(idx: int, failure_mode: String, health: float = 1.0) -> void:
	if idx < 0 or idx >= motors.size():
		return
	motors[idx]["failure_mode"] = failure_mode
	motors[idx]["health"] = clampf(health, 0.0, 1.0)

func step_all(cmds: Array, dt: float, bus_v: float = 15.28, air_speed: float = 0.0, ambient_temp_c: float = 20.0, env_mult: float = 1.0, armed: bool = true) -> void:
	for i in range(4):
		var c := float(cmds[i]) if i < cmds.size() else 0.0
		step_motor(i, c, dt, bus_v, air_speed, ambient_temp_c, env_mult, armed)

func step_motor(idx: int, cmd_norm: float, dt: float, bus_v: float = 15.28, air_speed: float = 0.0, ambient_temp_c: float = 20.0, env_mult: float = 1.0, armed: bool = true) -> Dictionary:
	var m: Dictionary = motors[idx]
	var safe_dt := clampf(dt, 0.0002, 0.05)
	var u := clampf(cmd_norm, 0.0, 1.0) if armed else 0.0
	m["cmd"] = u

	# 1. ESC 1st-order response filter
	var tau_esc := maxf(0.001, float(m["tau_esc_s"]))
	var esc_cmd := float(m["esc_cmd"]) + (u - float(m["esc_cmd"])) * minf(1.0, safe_dt / tau_esc)
	m["esc_cmd"] = esc_cmd

	# 2. Failure & thermal derating
	var fmode := str(m["failure_mode"])
	var health := clampf(float(m["health"]), 0.0, 1.0)
	var max_w := float(m["max_omega_rad_s"])
	var idle_w := max_w * float(m["idle_omega_ratio"])
	var v_ratio := clampf(bus_v / maxf(8.0, float(m["nominal_bus_v"])), 0.70, 1.08)
	var eff_max_w := max_w * lerpf(1.0, v_ratio, 0.65)

	var target_w := 0.0
	if not armed or fmode == "cutoff":
		target_w = 0.0
	elif fmode == "stuck_idle":
		target_w = idle_w
	else:
		target_w = lerpf(idle_w, eff_max_w, esc_cmd) * health
		if fmode == "power_loss":
			target_w *= 0.55
		elif fmode == "overheat_derate" or float(m["temp_c"]) >= 95.0:
			target_w *= 0.75

	# 3. Power cap enforcement
	var k_t := float(m["k_t"])
	var eta_drive := maxf(0.40, float(m["eta_motor"]) * float(m["eta_esc"]))
	var p_lim := float(m["power_limit_w"])
	var est_f := k_t * target_w * target_w
	var est_p := (est_f * 7.8 * (0.45 + 0.55 * (target_w / maxf(1.0, max_w * 0.55)))) / eta_drive
	if est_p > p_lim and p_lim > 10.0:
		target_w *= sqrt(p_lim / est_p)
	target_w = clampf(target_w, 0.0, max_w)

	# 4. Asymmetric 1st-order rotor RPM dynamics
	var cur_w := float(m["omega"])
	var tau_r := float(m["tau_up_s"]) if target_w >= cur_w else float(m["tau_down_s"])
	cur_w += (target_w - cur_w) * minf(1.0, safe_dt / maxf(0.005, tau_r))
	cur_w = clampf(cur_w, 0.0, max_w)
	m["omega"] = cur_w
	m["rpm"] = cur_w * 60.0 / TAU

	# 5. Aerodynamic thrust & torque + electrical power
	var thrust_n := k_t * cur_w * cur_w * env_mult
	var torque_nm := float(m["k_q"]) * cur_w * cur_w * env_mult
	var p_mech := thrust_n * 7.8 * (0.45 + 0.55 * (cur_w / maxf(1.0, max_w * 0.55)))
	var p_elec := p_mech / eta_drive
	var curr_a := p_elec / maxf(6.0, bus_v)

	m["thrust_n"] = thrust_n
	m["torque_nm"] = torque_nm
	m["mech_power_w"] = p_mech
	m["elec_power_w"] = p_elec
	m["current_a"] = curr_a

	# 6. Motor & ESC thermal balance
	var mot_loss := p_elec * (1.0 - float(m["eta_motor"]))
	var esc_loss := p_elec * (1.0 - float(m["eta_esc"]))
	var cool := 0.10 + minf(0.16, air_speed * 0.014 + (cur_w / maxf(1.0, max_w)) * 0.06)
	m["temp_c"] = clampf(float(m["temp_c"]) + (mot_loss * 0.22 - (float(m["temp_c"]) - ambient_temp_c) * cool) * safe_dt, -10.0, 140.0)
	m["esc_temp_c"] = clampf(float(m["esc_temp_c"]) + (esc_loss * 0.18 - (float(m["esc_temp_c"]) - ambient_temp_c) * cool) * safe_dt, -10.0, 125.0)
	return m

# --- FlightPhysics facade compatibility ---
func get_omega() -> Array[float]:
	if _phys != null:
		return _phys.motor_omega
	return [float(motors[0]["omega"]), float(motors[1]["omega"]), float(motors[2]["omega"]), float(motors[3]["omega"])]

func get_rpm() -> Array[float]:
	if _phys != null:
		return _phys.motor_rpm
	return [float(motors[0]["rpm"]), float(motors[1]["rpm"]), float(motors[2]["rpm"]), float(motors[3]["rpm"])]

func get_thrusts() -> Array[float]:
	if _phys != null:
		return _phys.motor_thrust
	return [float(motors[0]["thrust_n"]), float(motors[1]["thrust_n"]), float(motors[2]["thrust_n"]), float(motors[3]["thrust_n"])]

func get_power_w() -> Array[float]:
	if _phys != null:
		return _phys.motor_power_w
	return [float(motors[0]["elec_power_w"]), float(motors[1]["elec_power_w"]), float(motors[2]["elec_power_w"]), float(motors[3]["elec_power_w"])]

func get_temperatures_c() -> Array[float]:
	if _phys != null:
		return _phys.motor_temps_c
	return [float(motors[0]["temp_c"]), float(motors[1]["temp_c"]), float(motors[2]["temp_c"]), float(motors[3]["temp_c"])]

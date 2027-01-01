class_name SensorManager
extends RefCounted
## Modular UAV Avionics & Sensor-Fusion Subsystem (SI units).
## Strictly separates: (1) True Physical State -> (2) Delayed/Noisy/Biased Measured State -> (3) Estimated State.
## Preserves facade compatibility with legacy Sensors (`bind`, `update_nav`, `is_gps_valid`, `is_baro_valid`).

const G := 9.81
const SensorsRes := preload("res://scripts/sensors.gd")
const EkfRes := preload("res://scripts/sensors/ekf_estimator.gd")

var sensors: SensorsRes
var ekf := EkfRes.new()
var use_ekf: bool = true
var _rng := RandomNumberGenerator.new()
var _sim_time: float = 0.0

# Independent configurable sensor parameter blocks
var imu_cfg := {
	"accel_hz": 240.0, "accel_noise": 0.035, "accel_bias": Vector3(0.02, -0.015, 0.01), "accel_range_mps2": 16.0 * G, "accel_delay_s": 0.004, "accel_fail": "none",
	"gyro_hz": 240.0, "gyro_noise": 0.0035, "gyro_bias_std": 0.0018, "gyro_range_rps": deg_to_rad(2000.0), "gyro_delay_s": 0.004, "gyro_fail": "none",
}
var mag_cfg := {"hz": 50.0, "noise_deg": 0.8, "bias_deg": 1.2, "delay_s": 0.02, "range_deg": 180.0, "fail": "none"}
var baro_cfg := {"hz": 50.0, "noise_m": 0.04, "drift_mps": 0.012, "delay_s": 0.04, "min_alt_m": -500.0, "max_alt_m": 9000.0, "fail": "none"}
var gps_cfg := {"hz": 10.0, "noise_m": 0.18, "vert_noise_m": 0.35, "drift_mps": 0.04, "delay_s": 0.12, "rtk_enabled": true, "fail": "none"}

# Internal accumulators, random-walk drifts & latency queues
var _acc := {"accel": 0.0, "gyro": 0.0, "mag": 0.0, "baro": 0.0, "gps": 0.0}
var _q := {"accel": [], "gyro": [], "mag": [], "baro": [], "gps": []}
var _gyro_bias := Vector3.ZERO
var _baro_drift: float = 0.0
var _gps_drift := Vector2.ZERO

# Measured States (output of sensor hardware models)
var meas_accel := Vector3(0.0, G, 0.0)
var meas_gyro := Vector3.ZERO
var meas_mag_yaw_rad: float = 0.0
var meas_mag_vec := Vector3(0.0, 0.0, -1.0)
var meas_baro_alt_m: float = 0.0
var meas_gps_pos_xz := Vector2.ZERO
var meas_gps_alt_m: float = 0.0
var meas_gps_eph: float = 0.25
var meas_gps_sats: int = 22
var meas_rtk_status: String = "RTK FIX"
var sensor_valid := {"accel": true, "gyro": true, "mag": true, "baro": true, "gps": true}

# Estimated States (output of Sensor Fusion / Complementary Estimator — NEVER raw ground truth)
var est_quat := Quaternion.IDENTITY
var est_pitch: float = 0.0
var est_roll: float = 0.0
var est_yaw: float = 0.0
var est_gyro_body := Vector3.ZERO
var est_alt_m: float = 0.0
var est_vel_world := Vector3.ZERO
var est_pos_xz := Vector2.ZERO

func _init() -> void:
	reset(42)

func bind(s: SensorsRes) -> void:
	sensors = s

func reset(seed_val: int = 42, init_alt_m: float = 0.0, init_pos_xz: Vector2 = Vector2.ZERO) -> void:
	if sensors != null:
		sensors.reset()
	_rng.seed = seed_val
	_sim_time = 0.0
	for k in _acc.keys():
		_acc[k] = 0.0
		_q[k].clear()
		sensor_valid[k] = true
	_gyro_bias = Vector3(
		_rng.randfn(0.0, float(imu_cfg["gyro_bias_std"])),
		_rng.randfn(0.0, float(imu_cfg["gyro_bias_std"])),
		_rng.randfn(0.0, float(imu_cfg["gyro_bias_std"]) * 0.8)
	)
	_baro_drift = 0.0
	_gps_drift = Vector2.ZERO

	meas_accel = Vector3(0.0, G, 0.0)
	meas_gyro = Vector3.ZERO
	meas_mag_yaw_rad = 0.0
	meas_mag_vec = Vector3(0.0, 0.0, -1.0)
	meas_baro_alt_m = init_alt_m
	meas_gps_pos_xz = init_pos_xz
	meas_gps_alt_m = init_alt_m
	meas_gps_eph = 0.25
	meas_gps_sats = 22
	meas_rtk_status = "RTK FIX"

	est_quat = Quaternion.IDENTITY
	est_pitch = 0.0
	est_roll = 0.0
	est_yaw = 0.0
	est_gyro_body = Vector3.ZERO
	est_alt_m = init_alt_m
	est_vel_world = Vector3.ZERO
	est_pos_xz = init_pos_xz
	ekf.reset(Vector3(init_pos_xz.x, init_alt_m, init_pos_xz.y), Quaternion.IDENTITY)

func set_sensor_failure(sensor_name: String, fail_mode: String) -> void:
	match sensor_name:
		"accel": imu_cfg["accel_fail"] = fail_mode
		"gyro": imu_cfg["gyro_fail"] = fail_mode
		"mag": mag_cfg["fail"] = fail_mode
		"baro": baro_cfg["fail"] = fail_mode
		"gps": gps_cfg["fail"] = fail_mode

## Step all sensor hardware models and the complementary estimation layer.
func step_avionics(dt: float, true_pos: Vector3, true_vel: Vector3, true_basis: Basis, true_ang_vel_world: Vector3, true_accel_world: Vector3, mag_interference_deg: float = 0.0, occluded: bool = false, rtk_base_xz: Vector2 = Vector2(-7.6, -4.8)) -> void:
	var safe_dt := clampf(dt, 0.0002, 0.05)
	_sim_time += safe_dt

	# 1. Accelerometer (specific force in body frame)
	var a_dt := 1.0 / maxf(10.0, float(imu_cfg["accel_hz"]))
	_acc["accel"] += safe_dt
	while _acc["accel"] >= a_dt:
		_acc["accel"] -= a_dt
		var afail := str(imu_cfg["accel_fail"])
		if afail == "dropout":
			sensor_valid["accel"] = false
		elif afail != "frozen":
			sensor_valid["accel"] = true
			var sf_body := true_basis.inverse() * (true_accel_world + Vector3(0.0, G, 0.0))
			var n := float(imu_cfg["accel_noise"])
			var raw_a: Vector3 = sf_body + (imu_cfg["accel_bias"] as Vector3) + Vector3(_rng.randfn(0.0, n), _rng.randfn(0.0, n), _rng.randfn(0.0, n))
			if afail == "bias_spike":
				raw_a += Vector3(4.5, -3.2, 2.8)
			var rmax := float(imu_cfg["accel_range_mps2"])
			raw_a = Vector3(clampf(raw_a.x, -rmax, rmax), clampf(raw_a.y, -rmax, rmax), clampf(raw_a.z, -rmax, rmax))
			_q["accel"].append({"t": _sim_time, "v": raw_a})
	_pop_delayed("accel", float(imu_cfg["accel_delay_s"]), func(smp): meas_accel = smp["v"])

	# 2. Gyroscope (body angular rate)
	var g_dt := 1.0 / maxf(10.0, float(imu_cfg["gyro_hz"]))
	_acc["gyro"] += safe_dt
	while _acc["gyro"] >= g_dt:
		_acc["gyro"] -= g_dt
		var gfail := str(imu_cfg["gyro_fail"])
		if gfail == "dropout":
			sensor_valid["gyro"] = false
		elif gfail != "frozen":
			sensor_valid["gyro"] = true
			var w_body := true_basis.inverse() * true_ang_vel_world
			var n := float(imu_cfg["gyro_noise"])
			var raw_g := w_body + _gyro_bias + Vector3(_rng.randfn(0.0, n), _rng.randfn(0.0, n), _rng.randfn(0.0, n))
			if gfail == "bias_spike":
				raw_g += Vector3(0.45, -0.35, 0.25)
			var rmax := float(imu_cfg["gyro_range_rps"])
			raw_g = Vector3(clampf(raw_g.x, -rmax, rmax), clampf(raw_g.y, -rmax, rmax), clampf(raw_g.z, -rmax, rmax))
			_q["gyro"].append({"t": _sim_time, "v": raw_g})
	_pop_delayed("gyro", float(imu_cfg["gyro_delay_s"]), func(smp): meas_gyro = smp["v"])

	# 3. Magnetometer
	var m_dt := 1.0 / maxf(5.0, float(mag_cfg["hz"]))
	_acc["mag"] += safe_dt
	while _acc["mag"] >= m_dt:
		_acc["mag"] -= m_dt
		var mfail := str(mag_cfg["fail"])
		if mfail == "dropout":
			sensor_valid["mag"] = false
		elif mfail != "frozen":
			sensor_valid["mag"] = true
			var true_yaw := true_basis.get_euler(EULER_ORDER_YXZ).y
			var err_deg := float(mag_cfg["bias_deg"]) + _rng.randfn(0.0, float(mag_cfg["noise_deg"])) + mag_interference_deg
			var y_meas := wrapf(true_yaw + deg_to_rad(err_deg), -PI, PI)
			_q["mag"].append({"t": _sim_time, "yaw": y_meas, "vec": Vector3(-sin(y_meas), 0.0, -cos(y_meas))})
	_pop_delayed("mag", float(mag_cfg["delay_s"]), func(smp):
		meas_mag_yaw_rad = float(smp["yaw"])
		meas_mag_vec = smp["vec"]
	)

	# 4. Barometer
	var b_dt := 1.0 / maxf(5.0, float(baro_cfg["hz"]))
	_acc["baro"] += safe_dt
	while _acc["baro"] >= b_dt:
		_acc["baro"] -= b_dt
		var bfail := str(baro_cfg["fail"])
		if bfail == "dropout":
			sensor_valid["baro"] = false
		elif bfail != "frozen":
			sensor_valid["baro"] = true
			_baro_drift = clampf(_baro_drift + _rng.randfn(0.0, float(baro_cfg["drift_mps"])) * b_dt, -0.5, 0.5)
			var raw_alt := clampf(true_pos.y + _baro_drift + _rng.randfn(0.0, float(baro_cfg["noise_m"])), float(baro_cfg["min_alt_m"]), float(baro_cfg["max_alt_m"]))
			_q["baro"].append({"t": _sim_time, "alt": raw_alt})
	_pop_delayed("baro", float(baro_cfg["delay_s"]), func(smp): meas_baro_alt_m = float(smp["alt"]))

	# 5. GPS & RTK
	var gps_dt := 1.0 / maxf(1.0, float(gps_cfg["hz"]))
	_acc["gps"] += safe_dt
	while _acc["gps"] >= gps_dt:
		_acc["gps"] -= gps_dt
		var gpfail := str(gps_cfg["fail"])
		if gpfail == "dropout":
			sensor_valid["gps"] = false
			meas_gps_sats = 3
			meas_rtk_status = "NO GPS"
			meas_gps_eph = 18.0
		elif gpfail != "frozen":
			sensor_valid["gps"] = true
			var d_base := Vector2(true_pos.x - rtk_base_xz.x, true_pos.z - rtk_base_xz.y).length()
			var rtk_ok := bool(gps_cfg["rtk_enabled"]) and not occluded and d_base <= 135.0
			if rtk_ok:
				meas_gps_sats = 24; meas_rtk_status = "RTK FIX"; meas_gps_eph = 0.03
				_gps_drift = _gps_drift.lerp(Vector2.ZERO, gps_dt * 1.5)
			elif bool(gps_cfg["rtk_enabled"]):
				meas_gps_sats = 16 if occluded else 20; meas_rtk_status = "RTK FLOAT"; meas_gps_eph = 0.45
				_gps_drift = _gps_drift.lerp(Vector2(_rng.randfn(0.0, float(gps_cfg["drift_mps"]) * 2.5), _rng.randfn(0.0, float(gps_cfg["drift_mps"]) * 2.5)), gps_dt * 0.5)
			else:
				meas_gps_sats = 18; meas_rtk_status = "GPS 3D"; meas_gps_eph = 0.95
				_gps_drift = _gps_drift.lerp(Vector2(_rng.randfn(0.0, float(gps_cfg["drift_mps"]) * 8.0), _rng.randfn(0.0, float(gps_cfg["drift_mps"]) * 8.0)), gps_dt * 0.4)
			var n_scale := 0.15 if meas_rtk_status == "RTK FIX" else 1.0
			var nh := float(gps_cfg["noise_m"]) * n_scale
			var nv := float(gps_cfg["vert_noise_m"]) * n_scale
			var gp := Vector2(true_pos.x, true_pos.z) + _gps_drift + Vector2(_rng.randfn(0.0, nh), _rng.randfn(0.0, nh))
			var ga := true_pos.y + _rng.randfn(0.0, nv)
			_q["gps"].append({"t": _sim_time, "pos": gp, "alt": ga})
	_pop_delayed("gps", float(gps_cfg["delay_s"]), func(smp):
		meas_gps_pos_xz = smp["pos"]
		meas_gps_alt_m = float(smp["alt"])
	)

	# 6. Complementary Estimation Layer (strictly consumes measured states, NEVER true states!)
	_update_estimator(safe_dt)

func _pop_delayed(key: String, delay_s: float, apply_fn: Callable) -> void:
	var q: Array = _q[key]
	while not q.is_empty() and (_sim_time - float(q[0]["t"])) >= delay_s:
		var smp: Dictionary = q.pop_front()
		apply_fn.call(smp)

func _update_estimator(dt: float) -> void:
	if use_ekf:
		ekf.predict(meas_accel, meas_gyro, dt, bool(sensor_valid["accel"]) and bool(sensor_valid["gyro"]))
		ekf.update_baro(meas_baro_alt_m, bool(sensor_valid["baro"]))
		ekf.update_gps(meas_gps_pos_xz, meas_gps_alt_m, meas_gps_eph, bool(sensor_valid["gps"]))
		ekf.update_mag(meas_mag_yaw_rad, bool(sensor_valid["mag"]))
		est_quat = ekf.est_quat
		var eul_ekf := est_quat.get_euler(EULER_ORDER_YXZ)
		est_pitch = eul_ekf.x
		est_yaw = eul_ekf.y
		est_roll = eul_ekf.z
		est_gyro_body = meas_gyro - ekf.est_gyro_bias
		est_alt_m = ekf.est_pos.y
		est_pos_xz = Vector2(ekf.est_pos.x, ekf.est_pos.z)
		est_vel_world = ekf.est_vel
		return

	# Attitude complementary filter (fallback when use_ekf=false)
	est_gyro_body = meas_gyro
	var g_mag := est_gyro_body.length()
	if g_mag > 1e-8 and sensor_valid["gyro"]:
		var dq := Quaternion(est_gyro_body / g_mag, g_mag * dt)
		est_quat = (est_quat * dq).normalized()

	if sensor_valid["accel"]:
		var a_len := meas_accel.length()
		if a_len > 6.0 and a_len < 13.5:
			var a_n := meas_accel / a_len
			var acc_pitch := atan2(-a_n.z, maxf(0.15, sqrt(a_n.x * a_n.x + a_n.y * a_n.y)))
			var acc_roll := atan2(a_n.x, maxf(0.15, a_n.y))
			var e := est_quat.get_euler(EULER_ORDER_YXZ)
			var y_est := e.y
			if sensor_valid["mag"]:
				var y_err := wrapf(meas_mag_yaw_rad - y_est, -PI, PI)
				y_est = wrapf(y_est + y_err * clampf(dt * 1.5, 0.0, 0.1), -PI, PI)
			var fused_e := Vector3(lerpf(e.x, acc_pitch, 0.015), y_est, lerpf(e.z, acc_roll, 0.015))
			est_quat = Quaternion.from_euler(fused_e)

	var eul := est_quat.get_euler(EULER_ORDER_YXZ)
	est_pitch = eul.x
	est_yaw = eul.y
	est_roll = eul.z

	# Vertical & horizontal complementary position/velocity estimation
	var world_acc := Basis(est_quat) * meas_accel - Vector3(0.0, G, 0.0)
	est_vel_world += world_acc * dt
	if sensor_valid["baro"]:
		var baro_err := meas_baro_alt_m - est_alt_m
		est_alt_m += est_vel_world.y * dt + baro_err * clampf(dt * 6.0, 0.0, 0.4)
		est_vel_world.y += baro_err * clampf(dt * 1.8, 0.0, 0.2)
	if sensor_valid["gps"]:
		var pos_err := meas_gps_pos_xz - est_pos_xz
		est_pos_xz += Vector2(est_vel_world.x, est_vel_world.z) * dt + pos_err * clampf(dt * 5.0, 0.0, 0.5)
		est_vel_world.x = lerpf(est_vel_world.x, pos_err.x * 2.2, clampf(dt * 3.0, 0.0, 0.3))
		est_vel_world.z = lerpf(est_vel_world.z, pos_err.y * 2.2, clampf(dt * 3.0, 0.0, 0.3))

func get_diagnostics() -> Dictionary:
	return {
		"sim_time_s": _sim_time,
		"sensor_valid": sensor_valid.duplicate(),
		"meas_gps_eph": meas_gps_eph,
		"meas_rtk_status": meas_rtk_status,
		"est_att_deg": Vector3(rad_to_deg(est_pitch), rad_to_deg(est_yaw), rad_to_deg(est_roll)),
		"est_alt_m": est_alt_m,
		"est_pos_xz": est_pos_xz,
	}

# --- Legacy Sensors facade compatibility ---
func update_nav(dt: float, true_pos: Vector3, true_vel: Vector3, spec: Dictionary, rtk_base_pos: Vector2, occluded: bool, gps_failed: bool, baro_failed: bool, nav_cfg: Resource) -> void:
	if sensors != null:
		sensors.update_nav(dt, true_pos, true_vel, spec, rtk_base_pos, occluded, gps_failed, baro_failed, nav_cfg)

func is_gps_valid() -> bool:
	return sensors.gps_valid if sensors != null else bool(sensor_valid["gps"])

func is_baro_valid() -> bool:
	return sensors.baro_valid if sensors != null else bool(sensor_valid["baro"])

class_name Sensors
extends RefCounted
## Realistic noisy & drifting sensor suite: IMU, Barometer, GPS, RTK, Compass

var rng := RandomNumberGenerator.new()

# Slow random-walk drift states
var _baro_drift := 0.0
var _gps_drift := Vector2.ZERO
var _gyro_bias := Vector3.ZERO
var _compass_bias := 0.0

var imu_accel := Vector3.ZERO
var imu_gyro := Vector3.ZERO
var est_gyro_local := Vector3.ZERO
var est_pitch := 0.0
var est_roll := 0.0
var _est_quat := Quaternion.IDENTITY
var baro_alt := 0.0
var est_alt := 0.0
var baro_valid := true
var gps_pos := Vector2.ZERO
var gps_alt := 0.0
var gps_lat := 48.856613
var gps_lon := 2.352222
var gps_eph := 0.5
var gps_epv := 0.8
var gps_age_s := 0.0
var gps_valid := true
var gps_sats := 22
var rtk_status := "RTK FIX"
var compass_deg := 0.0
var mag_interference := 0.0

var _nav_time := 0.0
var _gps_accum := 0.0
var _baro_accum := 0.0
var _gps_queue: Array = []
var _baro_queue: Array = []
var nav_synced := false

func _init() -> void:
	rng.randomize()
	_gyro_bias = Vector3(rng.randfn(0.0, 0.002), rng.randfn(0.0, 0.002), rng.randfn(0.0, 0.0015))
	_compass_bias = rng.randfn(0.0, 0.6)

func reset() -> void:
	_baro_drift = 0.0
	_gps_drift = Vector2.ZERO
	mag_interference = 0.0
	est_pitch = 0.0
	est_roll = 0.0
	_est_quat = Quaternion.IDENTITY
	est_gyro_local = Vector3.ZERO
	est_alt = 0.0
	baro_alt = 0.0
	baro_valid = true
	gps_pos = Vector2.ZERO
	gps_alt = 0.0
	gps_eph = 0.5
	gps_epv = 0.8
	gps_age_s = 0.0
	gps_valid = true
	_nav_time = 0.0
	_gps_accum = 0.0
	_baro_accum = 0.0
	_gps_queue.clear()
	_baro_queue.clear()
	nav_synced = false

func update_nav(dt: float, true_pos: Vector3, true_vel: Vector3, spec: Dictionary, rtk_base_pos: Vector2, occluded: bool, gps_failed: bool, baro_failed: bool, nav_cfg: Resource) -> void:
	nav_synced = true
	_nav_time += dt
	var g_hz: float = float(nav_cfg.gps_hz) if nav_cfg != null else 10.0
	var g_delay: float = float(nav_cfg.gps_delay_s) if nav_cfg != null else 0.12
	var g_noise: float = float(nav_cfg.gps_noise_m) if nav_cfg != null else 0.18
	var g_vnoise: float = float(nav_cfg.gps_vert_noise_m) if nav_cfg != null else 0.35
	var g_drift_r: float = float(nav_cfg.gps_drift_mps) if nav_cfg != null else 0.04
	var g_max_eph: float = float(nav_cfg.gps_max_eph_ok_m) if nav_cfg != null else 3.5
	var g_timeout: float = float(nav_cfg.gps_timeout_s) if nav_cfg != null else 1.2

	var b_hz: float = float(nav_cfg.baro_hz) if nav_cfg != null else 50.0
	var b_delay: float = float(nav_cfg.baro_delay_s) if nav_cfg != null else 0.04
	var b_noise: float = float(nav_cfg.baro_noise_m) if nav_cfg != null else 0.04
	var b_drift_r: float = float(nav_cfg.baro_drift_mps) if nav_cfg != null else 0.012
	var b_alpha: float = float(nav_cfg.baro_alt_fusion_alpha) if nav_cfg != null else 0.96

	# 1. Barometer model @ baro_hz with delay buffer & IMU vertical fusion
	var b_dt := 1.0 / maxf(5.0, b_hz)
	_baro_accum += dt
	if _baro_accum >= b_dt:
		while _baro_accum >= b_dt:
			_baro_accum -= b_dt
			if not baro_failed:
				_baro_drift = clampf(_baro_drift + rng.randfn(0.0, b_drift_r) * b_dt, -0.35, 0.35)
				var raw_b := maxf(0.0, true_pos.y + _baro_drift + rng.randfn(0.0, b_noise))
				_baro_queue.append({"t": _nav_time, "alt": raw_b})
	if baro_failed:
		baro_valid = false
	else:
		var got_b := false
		while not _baro_queue.is_empty() and _nav_time - float(_baro_queue[0]["t"]) >= b_delay:
			var smp: Dictionary = _baro_queue.pop_front()
			baro_alt = float(smp["alt"])
			got_b = true
		baro_valid = got_b or _baro_queue.size() > 0 or baro_alt >= 0.0
	if baro_valid:
		est_alt = b_alpha * (est_alt + true_vel.y * dt) + (1.0 - b_alpha) * baro_alt
	else:
		est_alt = maxf(0.0, est_alt + true_vel.y * dt)

	# 2. GPS / RTK model @ gps_hz with latency queue & accuracy metrics
	var d_base := Vector2(true_pos.x - rtk_base_pos.x, true_pos.z - rtk_base_pos.y).length()
	var g_dt := 1.0 / maxf(1.0, g_hz)
	_gps_accum += dt
	if _gps_accum >= g_dt:
		while _gps_accum >= g_dt:
			_gps_accum -= g_dt
			if gps_failed:
				gps_sats = 3; rtk_status = "NO GPS"
				_gps_drift += Vector2(rng.randfn(0.0, 0.8), rng.randfn(0.0, 0.8)) * g_dt
				gps_eph = 18.0; gps_epv = 28.0
			elif not bool(spec.get("has_rtk", false)):
				gps_sats = 16 if occluded else 20; rtk_status = "GPS 3D"
				_gps_drift = _gps_drift.lerp(Vector2(rng.randfn(0.0, g_drift_r * 8.0), rng.randfn(0.0, g_drift_r * 8.0)), g_dt * 0.4)
				gps_eph = 1.6 if occluded else 0.75; gps_epv = 2.4 if occluded else 1.2
			elif occluded or d_base > 135.0:
				gps_sats = 14 if occluded else 19; rtk_status = "RTK FLOAT"
				_gps_drift = _gps_drift.lerp(Vector2(rng.randfn(0.0, g_drift_r * 2.5), rng.randfn(0.0, g_drift_r * 2.5)), g_dt * 0.5)
				gps_eph = 0.45 if occluded else 0.25; gps_epv = 0.75
			else:
				gps_sats = 24; rtk_status = "RTK FIX"
				_gps_drift = _gps_drift.lerp(Vector2.ZERO, g_dt * 1.5)
				gps_eph = 0.03; gps_epv = 0.05
			if not gps_failed:
				var gp := Vector2(true_pos.x, true_pos.z) + _gps_drift + Vector2(rng.randfn(0.0, g_noise * (0.15 if rtk_status == "RTK FIX" else 1.0)), rng.randfn(0.0, g_noise * (0.15 if rtk_status == "RTK FIX" else 1.0)))
				var ga := maxf(0.0, true_pos.y + rng.randfn(0.0, g_vnoise * (0.2 if rtk_status == "RTK FIX" else 1.0)))
				_gps_queue.append({"t": _nav_time, "pos": gp, "alt": ga, "eph": gps_eph, "epv": gps_epv})

	if gps_failed:
		gps_age_s += dt
		gps_valid = false
	else:
		var updated_g := false
		while not _gps_queue.is_empty() and _nav_time - float(_gps_queue[0]["t"]) >= g_delay:
			var gsmp: Dictionary = _gps_queue.pop_front()
			gps_pos = gsmp["pos"]
			gps_alt = float(gsmp["alt"])
			gps_eph = float(gsmp["eph"])
			gps_epv = float(gsmp["epv"])
			gps_age_s = 0.0
			updated_g = true
		if not updated_g:
			gps_age_s += dt
		gps_valid = (gps_age_s <= g_timeout) and (gps_eph <= g_max_eph) and (gps_sats >= 5)
	gps_lat = 48.856613 - gps_pos.y / 111320.0
	gps_lon = 2.352222 + gps_pos.x / (111320.0 * cos(deg_to_rad(48.856613)))

func reset_imu(pitch_rad: float = 0.0, roll_rad: float = 0.0, bias_std: float = 0.0018) -> void:
	est_pitch = pitch_rad
	est_roll = roll_rad
	_est_quat = Quaternion.from_euler(Vector3(pitch_rad, 0.0, roll_rad))
	est_gyro_local = Vector3.ZERO
	_gyro_bias = Vector3(rng.randfn(0.0, bias_std), rng.randfn(0.0, bias_std), rng.randfn(0.0, bias_std * 0.8))

func update_imu(dt: float, body_basis: Basis, true_ang_vel_world: Vector3, true_accel_world: Vector3, gyro_noise: float = 0.0035, accel_noise: float = 0.035, comp_alpha: float = 0.985) -> void:
	var loc_gyro := body_basis.inverse() * true_ang_vel_world
	est_gyro_local = loc_gyro + _gyro_bias + Vector3(
		rng.randfn(0.0, gyro_noise), rng.randfn(0.0, gyro_noise), rng.randfn(0.0, gyro_noise * 0.85)
	)
	imu_gyro = est_gyro_local
	var body_sf := body_basis.inverse() * (true_accel_world + Vector3(0.0, 9.81, 0.0))
	imu_accel = body_sf + Vector3(
		rng.randfn(0.0, accel_noise), rng.randfn(0.0, accel_noise * 1.2), rng.randfn(0.0, accel_noise)
	)
	# Velocity-aided AHRS complementary filter (matches DJI EKF: gyro integration + gravity tilt reference)
	var w_mag := est_gyro_local.length()
	if w_mag > 1e-6:
		_est_quat = (_est_quat * Quaternion(est_gyro_local / w_mag, w_mag * dt)).normalized()
	var grav_body_meas := (imu_accel - body_basis.inverse() * true_accel_world)
	if grav_body_meas.length() > 1.0:
		var est_up := (_est_quat.inverse() * Vector3.UP).normalized()
		var acc_up := grav_body_meas.normalized()
		if est_up.dot(acc_up) > -0.95:
			var tilt_corr := Quaternion(acc_up, est_up).normalized()
			var blend := clampf(clampf((1.0 - comp_alpha) * 120.0, 1.0, 6.0) * dt, 0.0, 0.15)
			_est_quat = (_est_quat * Quaternion.IDENTITY.slerp(tilt_corr, blend)).normalized()
			var err_axis := acc_up.cross(est_up)
			_gyro_bias = (_gyro_bias + err_axis * 0.01 * dt).clamp(Vector3(-0.015, -0.015, -0.015), Vector3(0.015, 0.015, 0.015))
	var est_eul := _est_quat.get_euler(EULER_ORDER_YXZ)
	est_pitch = clampf(est_eul.x, -1.35, 1.35)
	est_roll = clampf(est_eul.z, -1.35, 1.35)

func update(dt: float, true_pos: Vector3, true_vel: Vector3, true_yaw: float, true_ang_vel: Vector3, true_accel: Vector3, spec: Dictionary, rtk_base_pos: Vector2, occluded: bool, gps_failed: bool = false) -> void:
	# 1. IMU (gyro + accel with bias & Gaussian noise)
	imu_gyro = true_ang_vel + _gyro_bias + Vector3(
		rng.randfn(0.0, 0.004), rng.randfn(0.0, 0.004), rng.randfn(0.0, 0.003)
	)
	imu_accel = true_accel + Vector3(
		rng.randfn(0.0, 0.04), rng.randfn(0.0, 0.05), rng.randfn(0.0, 0.04)
	)

	# 2. Barometer (pressure drift + altitude noise)
	_baro_drift = clampf(_baro_drift + rng.randfn(0.0, 0.015) * dt, -0.35, 0.35)
	baro_alt = maxf(0.0, true_pos.y + _baro_drift + rng.randfn(0.0, 0.03))

	# 3. Magnetic interference near HV Substation (+42, -40)
	var d_sub := Vector2(true_pos.x - 42.0, true_pos.z + 40.0).length()
	mag_interference = clampf(1.0 - d_sub / 22.0, 0.0, 1.0)
	var comp_noise := rng.randfn(0.0, 0.25 + mag_interference * 3.8)
	var true_deg := fposmod(-rad_to_deg(true_yaw), 360.0)
	compass_deg = fposmod(true_deg + _compass_bias + comp_noise + mag_interference * 14.0 * sin(true_pos.x * 0.4), 360.0)

	# 4. GPS / RTK (occluded or far from D-RTK 2 base degrades FIX -> FLOAT -> GPS 3D)
	var d_base := Vector2(true_pos.x - rtk_base_pos.x, true_pos.z - rtk_base_pos.y).length()
	if gps_failed:
		gps_sats = 3
		rtk_status = "NO GPS"
		_gps_drift += Vector2(rng.randfn(0.0, 0.8), rng.randfn(0.0, 0.8)) * dt
		gps_pos = Vector2(true_pos.x, true_pos.z) + _gps_drift
	elif not bool(spec.get("has_rtk", false)):
		gps_sats = 16 if occluded else 20
		rtk_status = "GPS 3D"
		_gps_drift = _gps_drift.lerp(Vector2(rng.randfn(0.0, 0.4), rng.randfn(0.0, 0.4)), dt * 0.2)
		gps_pos = Vector2(true_pos.x, true_pos.z) + _gps_drift + Vector2(rng.randfn(0.0, 0.08), rng.randfn(0.0, 0.08))
	elif occluded or d_base > 135.0:
		gps_sats = 14 if occluded else 19
		rtk_status = "RTK FLOAT"
		_gps_drift = _gps_drift.lerp(Vector2(rng.randfn(0.0, 0.12), rng.randfn(0.0, 0.12)), dt * 0.35)
		gps_pos = Vector2(true_pos.x, true_pos.z) + _gps_drift
	else:
		gps_sats = 24
		rtk_status = "RTK FIX"
		_gps_drift = _gps_drift.lerp(Vector2.ZERO, dt * 1.5)
		gps_pos = Vector2(true_pos.x, true_pos.z) + Vector2(rng.randfn(0.0, 0.015), rng.randfn(0.0, 0.015))
	var _unused_vel := true_vel

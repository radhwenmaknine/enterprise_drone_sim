extends SceneTree
## Avionics Sensor Suite & Sensor-Fusion Estimator Tests
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_sensor_suite.gd

var passed := 0
var failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _initialize() -> void:
	var sm_s: GDScript = load("res://scripts/sensors/sensor_manager.gd")
	var sm = sm_s.new()
	sm.reset(101, 20.0, Vector2(5.0, -3.0))
	var dt := 1.0 / 240.0

	# 1. Latency check on GPS (120ms delay): step for 40ms with shifted pos -> GPS must NOT jump yet
	for _k in range(10): # 41.7 ms
		sm.step_avionics(dt, Vector3(15.0, 20.0, -3.0), Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO)
	_assert(sm.meas_gps_pos_xz.distance_to(Vector2(5.0, -3.0)) < 1.0, "GPS latency holds old pos for <120ms (pos=%s)" % str(sm.meas_gps_pos_xz))

	# 2. Estimator convergence after latency settles (2.0s)
	for _k in range(480):
		sm.step_avionics(dt, Vector3(15.0, 25.0, -8.0), Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO)
	_assert(sm.est_pos_xz.distance_to(Vector2(15.0, -8.0)) < 0.5, "Estimator converges to delayed/noisy GPS pos (err=%.3fm)" % sm.est_pos_xz.distance_to(Vector2(15.0, -8.0)))
	_assert(absf(sm.est_alt_m - 25.0) < 0.4, "Estimator converges to baro altitude (est=%.2fm, true=25.0m)" % sm.est_alt_m)

	# 3. Attitude complementary filter convergence under tilt
	var tilted_basis := Basis(Quaternion.from_euler(Vector3(deg_to_rad(15.0), deg_to_rad(30.0), deg_to_rad(-10.0))))
	sm.est_quat = Quaternion.from_euler(Vector3(deg_to_rad(14.0), deg_to_rad(28.0), deg_to_rad(-9.0)))
	for _k in range(360): # 1.5s
		sm.step_avionics(dt, Vector3(15.0, 25.0, -8.0), Vector3.ZERO, tilted_basis, Vector3.ZERO, Vector3.ZERO)
	_assert(absf(rad_to_deg(sm.est_pitch) - 15.0) < 2.0 and absf(rad_to_deg(sm.est_roll) + 10.0) < 2.0, "Complementary filter tracks attitude (P=%.2f, R=%.2f)" % [rad_to_deg(sm.est_pitch), rad_to_deg(sm.est_roll)])

	# 4. Measurement range clamping (Accel ±16g)
	sm.step_avionics(dt, Vector3(15.0, 25.0, -8.0), Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Vector3(0.0, 500.0, 0.0))
	for _k in range(4):
		sm.step_avionics(dt, Vector3(15.0, 25.0, -8.0), Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Vector3(0.0, 500.0, 0.0))
	_assert(sm.meas_accel.y <= 16.0 * 9.81 + 0.01, "Accelerometer saturates at +/-16g measurement range (%.2f)" % sm.meas_accel.y)

	# 5. Configurable failure modes (GPS dropout + Baro dropout)
	sm.set_sensor_failure("gps", "dropout")
	sm.set_sensor_failure("baro", "dropout")
	for _k in range(30):
		sm.step_avionics(dt, Vector3(15.0, 25.0, -8.0), Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO)
	var diag: Dictionary = sm.get_diagnostics()
	_assert(not bool(diag["sensor_valid"]["gps"]) and not bool(diag["sensor_valid"]["baro"]) and str(diag["meas_rtk_status"]) == "NO GPS", "Sensor failure modes report invalid & NO GPS")

	print("=== TEST SENSOR SUITE SUMMARY: %d passed, %d failed ===" % [passed, failed])
	quit(1 if failed > 0 else 0)

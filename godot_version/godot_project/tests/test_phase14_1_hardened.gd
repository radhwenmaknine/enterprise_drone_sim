extends SceneTree
## Phase 14.1: Hardened, Isolated, Reproducible Physics, EKF, Motor, Battery, Wind & Full-Pipeline 240 Hz Benchmark
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_phase14_1_hardened.gd

var passed := 0
var failed := 0
var world_root: Node3D
var dd
var fp_s: GDScript
var sens_s: GDScript
var sm_s: GDScript
var spec: Dictionary

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _quat_angle_deg(a: Quaternion, b: Quaternion) -> float:
	var d := clampf(absf(a.normalized().dot(b.normalized())), 0.0, 1.0)
	return rad_to_deg(2.0 * acos(d))

## Strictly isolated rig builder: frees previous node immediately and resets every subsystem state.
func _make_isolated_rig(start_pos: Vector3, seed_val: int = 42) -> Dictionary:
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs; rb.add_child(cs); world_root.add_child(rb)
	rb.global_position = start_pos

	var fp = fp_s.new()
	var sens = sens_s.new()
	sens.rng.seed = seed_val
	var sm = sm_s.new()
	sm.bind_subsystems(fp, sens, null)
	sm.reset_session(spec)
	fp.payload_kg = 0.0
	for i in range(4): fp.motor_health[i] = 1.0
	fp.apply_body_properties(rb, spec)
	sens.est_alt = start_pos.y
	sens.baro_alt = start_pos.y
	sens.gps_pos = Vector2(start_pos.x, start_pos.z)
	phase_t = 0.0
	return {"rb": rb, "fp": fp, "sens": sens, "sm": sm}

func _free_rig(rig: Dictionary) -> void:
	if rig.has("rb") and is_instance_valid(rig["rb"]):
		var rb: RigidBody3D = rig["rb"]
		world_root.remove_child(rb)
		rb.free()

func _run_ekf_suite(dt: float) -> void:
	print("--- TASK 2: DEDICATED EKF VALIDATION ---")
	var av = load("res://scripts/sensors/sensor_manager.gd").new()
	av.reset(42, 10.0, Vector2.ZERO)

	var sq_pos := 0.0; var sq_vel := 0.0; var sq_att := 0.0
	var n := 0
	var p_init: float = av.ekf.p_pos.x

	# 4.0s trajectory: stationary -> climb -> forward motion
	for k in range(960):
		var t := float(k) * dt
		var pos := Vector3(t * 1.5, 10.0 + t * 0.8, -t * 1.0)
		var vel := Vector3(1.5, 0.8, -1.0)
		var q_true := Quaternion.from_euler(Vector3(deg_to_rad(5.0), deg_to_rad(15.0), deg_to_rad(-4.0)))
		av.step_avionics(dt, pos, vel, Basis(q_true), Vector3.ZERO, Vector3.ZERO)
		if k >= 240: # measure after 1.0s initial settle
			var ep: float = (av.ekf.est_pos - pos).length()
			var ev: float = (av.ekf.est_vel - vel).length()
			var ea := _quat_angle_deg(av.ekf.est_quat, q_true)
			sq_pos += ep * ep; sq_vel += ev * ev; sq_att += ea * ea
			n += 1

	var rms_pos := sqrt(sq_pos / float(n))
	var rms_vel := sqrt(sq_vel / float(n))
	var rms_att := sqrt(sq_att / float(n))
	var p_conv: float = av.ekf.p_pos.x
	_assert(rms_pos < 0.65 and rms_vel < 0.65 and rms_att < 3.0, "EKF 3D RMS errors within bounds (pos=%.3fm, vel=%.3fm/s, att=%.2fdeg)" % [rms_pos, rms_vel, rms_att])
	_assert(p_conv < p_init * 0.25, "EKF position covariance converges (%.4f -> %.4f)" % [p_init, p_conv])
	_assert(av.ekf.est_gyro_bias.length() < 0.1 and av.ekf.est_accel_bias.length() < 0.5, "EKF bias estimates bounded (bg=%.4f, ba=%.4f)" % [av.ekf.est_gyro_bias.length(), av.ekf.est_accel_bias.length()])

	# GPS outage (1.0s) -> covariance grows -> recovery (2.0s)
	av.set_sensor_failure("gps", "dropout")
	for _k in range(240):
		av.step_avionics(dt, Vector3(6.0, 13.2, -4.0), Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO)
	var p_outage: float = av.ekf.p_pos.x
	_assert(p_outage > p_conv, "EKF covariance grows during GPS outage (%.4f > %.4f)" % [p_outage, p_conv])

	av.set_sensor_failure("gps", "none")
	for _k in range(480):
		av.step_avionics(dt, Vector3(6.0, 13.2, -4.0), Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO)
	var rec_err: float = (av.ekf.est_pos - Vector3(6.0, 13.2, -4.0)).length()
	_assert(rec_err < 0.55, "EKF recovers position after GPS restoration (err=%.3fm)" % rec_err)

	var rej: bool = not av.ekf.update_gps(Vector2(60.0, 60.0), 13.2, 0.5, true)
	_assert(rej and av.ekf.rejected_gps >= 1, "EKF outlier gate rejects 60m jump (rejected=%d)" % av.ekf.rejected_gps)

func _run_battery_suite(dt: float) -> void:
	print("--- TASK 4: BATTERY TIME-EVOLUTION & INJECTION TESTS ---")
	var rig := _make_isolated_rig(Vector3(0, 15, 0), 42)
	var rb: RigidBody3D = rig["rb"]
	var fp = rig["fp"]
	var sens = rig["sens"]
	var sm = rig["sm"]

	# Physical discharge over 5.0s hover then 3.0s climb (no state injection)
	for _k in range(1200):
		sens.update_nav(dt, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
		sm.step(rb, dt, spec, "pos_hold", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
	var v_hov: float = fp.voltage_v
	var soc_hov: float = fp.battery_pct

	for _k in range(720):
		sens.update_nav(dt, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
		sm.step(rb, dt, spec, "normal", {"lx": 0.0, "ly": 0.9, "rx": 0.0, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
	_assert(fp.voltage_v < v_hov and fp.battery_pct < soc_hov and fp.energy_used_wh > 0.05, "Physical discharge & sag under climb (V: %.3f->%.3fV, SOC: %.3f%%, E=%.3fWh)" % [v_hov, fp.voltage_v, fp.battery_pct, fp.energy_used_wh])

	# Separate threshold injection checks
	fp.remaining_mah = fp.effective_capacity_mah * 0.22
	sm.step(rb, dt, spec, "pos_hold", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}, 15.0, 0.0, 0.0, true)
	var l2: int = fp.batt_alert_level
	fp.remaining_mah = fp.effective_capacity_mah * 0.12
	sm.step(rb, dt, spec, "pos_hold", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}, 15.0, 0.0, 0.0, true)
	var l3: int = fp.batt_alert_level
	fp.remaining_mah = fp.effective_capacity_mah * 0.04
	sm.step(rb, dt, spec, "pos_hold", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}, 15.0, 0.0, 0.0, true)
	_assert(l2 == 2 and l3 == 3 and fp.batt_alert_level == 4 and fp.voltage_thrust_scale < 1.0, "Low/Critical/Danger warnings & thrust scale (L%d->L%d->L%d, scale=%.3f)" % [l2, l3, fp.batt_alert_level, fp.voltage_thrust_scale])
	_free_rig(rig)

func _run_full_pipeline_benchmark(dt: float) -> void:
	print("--- TASK 7: FULL INTEGRATED PIPELINE 10,000-TICK BENCHMARK ---")
	var rig := _make_isolated_rig(Vector3(0, 15, 0), 42)
	var rb: RigidBody3D = rig["rb"]
	var fp = rig["fp"]
	var sens = rig["sens"]
	var sm = rig["sm"]
	var av = load("res://scripts/sensors/sensor_manager.gd").new()
	av.reset(42, 15.0, Vector2.ZERO)
	var sticks := {"lx": 0.0, "ly": 0.0, "rx": 0.1, "ry": 0.1}

	# Warm-up 500 ticks
	for _w in range(500):
		av.step_avionics(dt, rb.global_position, rb.linear_velocity, rb.global_transform.basis, rb.angular_velocity, fp.last_accel)
		sens.update_nav(dt, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
		sm.step(rb, dt, spec, "pos_hold", sticks, 15.0, 2.5, 0.4, true)

	var mem_before := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	var times_us: Array[int] = []
	times_us.resize(10000)
	var total_t0 := Time.get_ticks_usec()

	for k in range(10000):
		var t0 := Time.get_ticks_usec()
		av.step_avionics(dt, rb.global_position, rb.linear_velocity, rb.global_transform.basis, rb.angular_velocity, fp.last_accel)
		sens.update_nav(dt, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
		sm.step(rb, dt, spec, "pos_hold", sticks, 15.0, 2.5, 0.4, true)
		sm.recorder.record_step(dt, func(ts: float) -> Dictionary:
			return sm.recorder.build_full_sample(ts, rb, fp, sens, sticks, "pos_hold", [])
		)
		times_us[k] = Time.get_ticks_usec() - t0

	var total_ms := float(Time.get_ticks_usec() - total_t0) / 1000.0
	var mem_after := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	times_us.sort()
	var p50_ms := float(times_us[5000]) / 1000.0
	var p95_ms := float(times_us[9500]) / 1000.0
	var p99_ms := float(times_us[9900]) / 1000.0
	var max_ms := float(times_us[9999]) / 1000.0
	var sim_ms := 10000.0 * dt * 1000.0 # 41666.7 ms
	var rtf := sim_ms / maxf(0.01, total_ms)

	print("[PIPELINE 10,000 TICKS @ 240Hz] Total=%.1fms | P50=%.4fms | P95=%.4fms | P99=%.4fms | Max=%.4fms (Budget=4.167ms) | RTF=%.1fx | Mem=%.2f->%.2fMB" % [
		total_ms, p50_ms, p95_ms, p99_ms, max_ms, rtf, mem_before, mem_after
	])
	_assert(p99_ms < 4.167 and rtf > 10.0, "Full pipeline P99 (%.4fms) < 4.167ms budget & RTF (%.1fx) > 10x" % [p99_ms, rtf])
	_free_rig(rig)

var phase := 0
var phase_t := 0.0
var active_rig: Dictionary = {}
var wind_recovery_peak := 0.0

func _initialize() -> void:
	dd = load("res://scripts/drone_data.gd").new()
	fp_s = load("res://scripts/flight_physics.gd")
	sens_s = load("res://scripts/sensors.gd")
	sm_s = load("res://scripts/core/simulation_manager.gd")
	spec = dd.SPECS["mavic3t"].duplicate(true)
	world_root = Node3D.new()
	get_root().add_child(world_root)

func _physics_process(delta: float) -> bool:
	if phase == 0:
		var dt := 1.0 / 240.0
		_run_ekf_suite(dt)
		_run_battery_suite(dt)
		_run_full_pipeline_benchmark(dt)
		print("--- TASK 3, 5, 6: PROGRESSIVE MOTOR FAILURE, WIND & QUATERNION ATTITUDE ---")
		active_rig = _make_isolated_rig(Vector3(0, 15, 0), 42)
		phase = 1
		return false
	phase_t += delta
	var rb: RigidBody3D = active_rig["rb"]
	var fp = active_rig["fp"]
	var sens = active_rig["sens"]
	var sm = active_rig["sm"]
	var idle := {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}

	match phase:
		1: # Motor 100% health (0.8s)
			for i in range(4): fp.motor_health[i] = 1.0
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				_assert(absf(rb.global_position.y - 15.0) < 0.35, "Motor 100%% maintains altitude (y=%.2fm)" % rb.global_position.y)
				_free_rig(active_rig); active_rig = _make_isolated_rig(Vector3(0, 15, 0), 42); phase = 2
		2: # Motor #2 70% health (0.8s)
			fp.motor_health[2] = 0.70
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				_assert(not is_nan(rb.global_position.y) and fp.motor_rpm[2] <= fp.pid_profile.max_omega * 0.71 * 60.0 / TAU, "Motor 70%% health stays controllable (y=%.2fm, sat=%.2f)" % [rb.global_position.y, fp.mixer_saturation])
				_free_rig(active_rig); active_rig = _make_isolated_rig(Vector3(0, 15, 0), 42); phase = 3
		3: # Motor #2 40% health (0.8s)
			fp.motor_health[2] = 0.40
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				_assert(not is_nan(rb.global_position.y), "Motor 40%% health remains numerically finite (y=%.2fm, T2=%.2fN)" % [rb.global_position.y, fp.motor_thrust[2]])
				_free_rig(active_rig); active_rig = _make_isolated_rig(Vector3(0, 15, 0), 42); phase = 4
		4: # Motor #2 0% complete failure (0.8s) -> physically loses thrust & tilts/drops
			fp.motor_health[2] = 0.0
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				var att_dev := _quat_angle_deg(rb.global_transform.basis.get_rotation_quaternion(), Quaternion.IDENTITY)
				_assert(fp.motor_thrust[2] < 0.01 and att_dev > 10.0, "Complete motor failure #2: T2=%.3fN, att_dev=%.1fdeg, y=%.2fm" % [fp.motor_thrust[2], att_dev, rb.global_position.y])
				_free_rig(active_rig); active_rig = _make_isolated_rig(Vector3(0, 15, 0), 42); phase = 5
		5: # Wind + gust + recovery (2.0s wind=6m/s -> 2.5s wind=0m/s)
			var w := 6.0 if phase_t < 2.0 else 0.0
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), w, 0.0, true)
			var d := Vector2(rb.global_position.x, rb.global_position.z).length()
			if phase_t < 2.0:
				wind_recovery_peak = maxf(wind_recovery_peak, d)
			elif phase_t >= 4.5:
				_assert(wind_recovery_peak < 1.5 and d < wind_recovery_peak, "Wind 6m/s & recovery: peak=%.2fm -> final=%.2fm" % [wind_recovery_peak, d])
				_free_rig(active_rig); active_rig = _make_isolated_rig(Vector3(0, 15, 0), 42); phase = 6
		6: # Combined Roll+Pitch quaternion attitude tracking (0.8s, rx=0.6, ry=0.6 in atti)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": 0.6, "ry": 0.6}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				var max_t := deg_to_rad(35.0)
				var q_sp := Quaternion.from_euler(Vector3(-0.6 * max_t, 0.0, -0.6 * max_t))
				var q_meas := rb.global_transform.basis.get_rotation_quaternion()
				var q_err := _quat_angle_deg(q_meas, q_sp)
				_assert(q_err < 6.0, "Combined Roll+Pitch quaternion attitude error < 6.0 deg (err=%.2f deg)" % q_err)
				_free_rig(active_rig)
				print("=== PHASE 14.1 HARDENED VALIDATION SUMMARY: %d passed, %d failed ===" % [passed, failed])
				return true
	return false

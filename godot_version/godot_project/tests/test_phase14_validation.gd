extends SceneTree
## Phase 14: 12-Scenario Repeatable Physics, EKF & Control Validation + Performance Benchmark
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_phase14_validation.gd

var passed := 0
var failed := 0
var world_root: Node3D
var dd
var fp_s: GDScript
var sens_s: GDScript
var sm_s: GDScript
var spec: Dictionary
var rig: Dictionary
var phase := 1
var phase_t := 0.0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _spawn_rig(start_pos: Vector3, seed_val: int = 42) -> void:
	if rig.has("rb") and rig["rb"] != null:
		(rig["rb"] as RigidBody3D).queue_free()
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
	fp.apply_body_properties(rb, spec)
	sens.est_alt = start_pos.y
	sens.baro_alt = start_pos.y
	sens.gps_pos = Vector2(start_pos.x, start_pos.z)
	rig = {"rb": rb, "fp": fp, "sens": sens, "sm": sm}
	phase_t = 0.0

func _initialize() -> void:
	dd = load("res://scripts/drone_data.gd").new()
	fp_s = load("res://scripts/flight_physics.gd")
	sens_s = load("res://scripts/sensors.gd")
	sm_s = load("res://scripts/core/simulation_manager.gd")
	spec = dd.SPECS["mavic3t"].duplicate(true)
	world_root = Node3D.new()
	get_root().add_child(world_root)
	_spawn_rig(Vector3(0, 15, 0), 42)

func _physics_process(delta: float) -> bool:
	phase_t += delta
	var rb: RigidBody3D = rig["rb"]
	var fp = rig["fp"]
	var sens = rig["sens"]
	var sm = rig["sm"]
	var idle := {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}

	match phase:
		1: # 1. Stable hover (2.0s)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 2.0:
				var d := Vector2(rb.global_position.x, rb.global_position.z).length()
				_assert(d <= 0.50, "01 Stable hover drift <= 0.50m (got %.4fm)" % d)
				phase = 2; _spawn_rig(Vector3(0, 10, 0), 42)
		2: # 2. Vertical climb (1.5s, ly=0.8)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "normal", {"lx": 0.0, "ly": 0.8, "rx": 0.0, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 1.5:
				_assert(rb.linear_velocity.y >= 2.5, "02 Vertical climb vy >= 2.5 m/s (got %.3f)" % rb.linear_velocity.y)
				phase = 3; _spawn_rig(Vector3(0, 20, 0), 42)
		3: # 3. Controlled descent (1.5s, ly=-0.4)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "normal", {"lx": 0.0, "ly": -0.4, "rx": 0.0, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 1.5:
				_assert(rb.linear_velocity.y <= -1.0 and rb.linear_velocity.y >= -4.5, "03 Controlled descent vy in [-4.5, -1.0] (got %.3f)" % rb.linear_velocity.y)
				phase = 4; _spawn_rig(Vector3(0, 15, 0), 42)
		4: # 4. Roll response (0.8s, rx=0.8 in atti)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": 0.8, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				var rd := absf(rad_to_deg(rb.global_transform.basis.get_euler(EULER_ORDER_YXZ).z))
				_assert(rd >= 18.0 and rd <= 38.0, "04 Roll response in 18..38 deg (got %.2f)" % rd)
				phase = 5; _spawn_rig(Vector3(0, 15, 0), 42)
		5: # 5. Pitch response (0.8s, ry=0.8 in atti)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.8}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				var pd := absf(rad_to_deg(rb.global_transform.basis.get_euler(EULER_ORDER_YXZ).x))
				_assert(pd >= 18.0 and pd <= 38.0, "05 Pitch response in 18..38 deg (got %.2f)" % pd)
				phase = 6; _spawn_rig(Vector3(0, 15, 0), 42)
		6: # 6. Yaw response (1.5s, lx=0.8)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "normal", {"lx": 0.8, "ly": 0.0, "rx": 0.0, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 1.5:
				var wy := absf(rb.angular_velocity.y)
				_assert(wy >= 0.40, "06 Yaw response |wy| >= 0.40 rad/s (got %.3f)" % wy)
				phase = 7; _spawn_rig(Vector3(0, 15, 0), 42)
		7: # 7. Wind disturbance rejection (2.5s @ 6 m/s)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 6.0, 0.0, true)
			if phase_t >= 2.5:
				var d := Vector2(rb.global_position.x, rb.global_position.z).length()
				_assert(d <= 1.25, "07 Wind rejection drift <= 1.25m (got %.3fm)" % d)
				phase = 8; _spawn_rig(Vector3(0, 15, 0), 42)
		8: # 8. GPS outage (0.5s)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, true, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.5:
				_assert(fp.gps_degraded_alert and fp.effective_mode == "alt_hold", "08 GPS outage triggers alert & alt_hold fallback")
				phase = 9; _spawn_rig(Vector3(0, 15, 0), 42)
		9: # 9. Sensor noise & EKF outlier rejection
			var sm_av = load("res://scripts/sensors/sensor_manager.gd").new()
			sm_av.reset(99, 15.0, Vector2.ZERO)
			for _k in range(240):
				sm_av.step_avionics(delta, Vector3(0, 15, 0), Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO)
			# Inject multipath outlier (+40m) into EKF GPS update
			var accepted: bool = sm_av.ekf.update_gps(Vector2(40.0, 40.0), 15.0, 0.5, true)
			_assert(not accepted and sm_av.ekf.rejected_gps >= 1, "09 EKF rejects 40m GPS multipath outlier (rejected=%d)" % sm_av.ekf.rejected_gps)
			phase = 10; _spawn_rig(Vector3(0, 15, 0), 42)
		10: # 10. Motor failure (severe motor #2 health=0.15 -> max thrust < hover)
			fp.motor_health[2] = 0.15
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 1.0:
				_assert(fp.motor_thrust[2] < fp.motor_thrust[1] * 0.5 and not is_nan(rb.global_position.y), "10 Motor failure #2 degrades thrust stably (T2=%.2f vs T1=%.2f N)" % [fp.motor_thrust[2], fp.motor_thrust[1]])
				phase = 11; _spawn_rig(Vector3(0, 15, 0), 42)
		11: # 11. Payload change (+0.6 kg increases hover omega)
			var base_w: float = fp.hover_omega(spec)
			fp.payload_kg = 0.6
			fp.apply_body_properties(rb, spec)
			var load_w: float = fp.hover_omega(spec)
			_assert(load_w > base_w * 1.2, "11 Payload +0.6kg raises hover omega (%.0f -> %.0f rad/s)" % [base_w, load_w])
			phase = 12; _spawn_rig(Vector3(0, 15, 0), 42)
		12: # 12. Battery voltage reduction lowers thrust ceiling
			fp.remaining_mah = fp.effective_capacity_mah * 0.04
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.6:
				_assert(fp.voltage_thrust_scale < 0.99 and fp.batt_alert_level == 4, "12 Battery voltage sag limits motor ceiling (scale=%.3f)" % fp.voltage_thrust_scale)
				_run_perf_benchmark()
				print("=== PHASE 14 VALIDATION SUMMARY: %d passed, %d failed ===" % [passed, failed])
				return true
	return false

func _run_perf_benchmark() -> void:
	var fd = load("res://scripts/physics/flight_dynamics.gd").new()
	fd.reset_state(Vector3(0, 15, 0))
	var sm_av = load("res://scripts/sensors/sensor_manager.gd").new()
	sm_av.reset(42, 15.0, Vector2.ZERO)
	var dt := 1.0 / 240.0
	var ticks := 2400 # 10s of simulated flight @ 240 Hz

	var t0 := Time.get_ticks_usec()
	for _k in range(ticks):
		fd.step_6dof(dt, [2.25, 2.25, 2.25, 2.25], [0.05, 0.05, 0.05, 0.05])
	var t_phys_us := Time.get_ticks_usec() - t0

	var t1 := Time.get_ticks_usec()
	for _k in range(ticks):
		sm_av.step_avionics(dt, Vector3(0, 15, 0), Vector3.ZERO, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO)
	var t_sens_us := Time.get_ticks_usec() - t1

	var total_ms := float(t_phys_us + t_sens_us) / 1000.0
	var rtf := 10000.0 / maxf(0.01, total_ms)
	var mem_mb := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
	print("[PERF 240Hz x 10s] 6DOF=%.2fms | Sensors+EKF=%.2fms | RTF=%.1fx | StaticMem=%.1fMB" % [float(t_phys_us) / 1000.0, float(t_sens_us) / 1000.0, rtf, mem_mb])
	_assert(rtf > 10.0, "Real-time factor > 10x at 240Hz (RTF=%.1fx)" % rtf)

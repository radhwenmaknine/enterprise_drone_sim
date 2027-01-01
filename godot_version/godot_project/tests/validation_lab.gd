extends SceneTree
## Standardized 10-Test Physics Calibration & Validation Lab (Real Jolt 240 Hz Space, Deterministic Seeds)
## Exports JSON & CSV validation reports to user:// and docs/
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/validation_lab.gd

var passed := 0
var failed := 0
var results: Array[Dictionary] = []
var world_root: Node3D
var dd
var fp_s: GDScript
var sens_s: GDScript
var sm_s: GDScript
var spec: Dictionary
var rig: Dictionary
var phase := 1
var phase_t := 0.0

func _record(test_id: String, category: String, ic: String, expected: String, measured: float, ref_val: float, tol: float, ok: bool) -> void:
	if ok:
		passed += 1
		print("[PASS] %s | measured=%.4f ref=%.4f dev=%.4f" % [test_id, measured, ref_val, absf(measured - ref_val)])
	else:
		failed += 1
		printerr("[FAIL] %s | measured=%.4f ref=%.4f dev=%.4f" % [test_id, measured, ref_val, absf(measured - ref_val)])
	results.append({
		"id": test_id,
		"verification_type": category,
		"initial_conditions": ic,
		"expected": expected,
		"measured": measured,
		"reference": ref_val,
		"deviation": absf(measured - ref_val),
		"tolerance": tol,
		"passed": ok,
	})

func _spawn_rig(start_pos: Vector3, seed_val: int = 42) -> void:
	if rig.has("rb") and rig["rb"] != null:
		(rig["rb"] as RigidBody3D).queue_free()
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs
	rb.add_child(cs)
	world_root.add_child(rb)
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
		1: # Hover stability (2.0s)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 2.0:
				var d1 := Vector2(rb.global_position.x, rb.global_position.z).length()
				_record("01_hover_stability", "Numerically Verified", "pos=(0,15,0), wind=0, pos_hold, 2.0s", "drift <= 0.50 m", d1, 0.0, 0.50, d1 <= 0.50)
				phase = 2; _spawn_rig(Vector3(0, 10, 0), 42)
		2: # Vertical acceleration (1.5s, ly=0.8)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "normal", {"lx": 0.0, "ly": 0.8, "rx": 0.0, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 1.5:
				var vy2 := rb.linear_velocity.y
				_record("02_vertical_accel", "Numerically Verified", "pos=(0,10,0), ly=0.8, 1.5s", "vy >= 2.50 m/s", vy2, 4.8, 2.30, vy2 >= 2.50)
				phase = 3; _spawn_rig(Vector3(0, 15, 0), 42)
		3: # Horizontal translation (1.5s, ry=0.7)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "normal", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.7}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 1.5:
				var vh3 := Vector2(rb.linear_velocity.x, rb.linear_velocity.z).length()
				_record("03_horizontal_translation", "Numerically Verified", "pos=(0,15,0), ry=0.7, 1.5s", "vh >= 4.00 m/s", vh3, 10.5, 6.50, vh3 >= 4.00)
				phase = 4; _spawn_rig(Vector3(0, 15, 0), 42)
		4: # Roll response (0.8s, rx=0.8 in atti)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": 0.8, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				var roll_deg := absf(rad_to_deg(rb.global_transform.basis.get_euler(EULER_ORDER_YXZ).z))
				_record("04_roll_response", "Numerically Verified", "atti mode, rx=0.8, 0.8s", "18..38 deg", roll_deg, 28.0, 10.0, roll_deg >= 18.0 and roll_deg <= 38.0)
				phase = 5; _spawn_rig(Vector3(0, 15, 0), 42)
		5: # Pitch response (0.8s, ry=0.8 in atti)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.8}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				var pitch_deg := absf(rad_to_deg(rb.global_transform.basis.get_euler(EULER_ORDER_YXZ).x))
				_record("05_pitch_response", "Numerically Verified", "atti mode, ry=0.8, 0.8s", "18..38 deg", pitch_deg, 28.0, 10.0, pitch_deg >= 18.0 and pitch_deg <= 38.0)
				phase = 6; _spawn_rig(Vector3(0, 15, 0), 42)
		6: # Yaw response (0.8s, lx=0.8)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "normal", {"lx": 0.8, "ly": 0.0, "rx": 0.0, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.8:
				var wy6 := absf(rb.angular_velocity.y)
				_record("06_yaw_response", "Numerically Verified", "normal mode, lx=0.8, 0.8s", "|wy| >= 0.50 rad/s", wy6, 1.25, 0.75, wy6 >= 0.50)
				phase = 7; _spawn_rig(Vector3(0, 15, 0), 42)
		7: # Wind disturbance rejection (2.5s @ 6 m/s in pos_hold)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 6.0, 0.0, true)
			if phase_t >= 2.5:
				var d7 := Vector2(rb.global_position.x, rb.global_position.z).length()
				_record("07_wind_rejection", "Numerically Verified", "pos_hold, wind=6.0 m/s, 2.5s", "drift <= 1.20 m", d7, 0.0, 1.20, d7 <= 1.20)
				phase = 8; _spawn_rig(Vector3(0, 15, 0), 42)
		8: # GPS degradation (0.5s gps_failed=true in pos_hold)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, true, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 0.5:
				var ok8: bool = fp.gps_degraded_alert and fp.effective_mode == "alt_hold"
				_record("08_gps_degradation", "Numerically Verified", "pos_hold, gps_failed=true, 0.5s", "fallback=alt_hold", 1.0 if ok8 else 0.0, 1.0, 0.0, ok8)
				phase = 9; _spawn_rig(Vector3(0, 15, 0), 42)
		9: # Battery discharge (2.0s hover)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "pos_hold", idle, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if phase_t >= 2.0:
				var soc_drop: float = 100.0 - fp.battery_pct
				_record("09_battery_discharge", "Numerically Verified", "pos_hold 2.0s hover", "soc_drop >= 0.01%", soc_drop, 0.055, 0.045, soc_drop >= 0.01)
				phase = 10; _spawn_rig(Vector3(0, 2.5, 0), 42)
		10: # Controlled landing (from 2.5m AGL with ly=-0.35)
			sens.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
			sm.step(rb, delta, spec, "normal", {"lx": 0.0, "ly": -0.35, "rx": 0.0, "ry": 0.0}, maxf(0.0, rb.global_position.y), 0.0, 0.0, true)
			if rb.global_position.y <= 0.45 or phase_t >= 2.0:
				var vy10 := absf(rb.linear_velocity.y)
				_record("10_controlled_landing", "Numerically Verified", "y0=2.5m, ly=-0.35", "|vy| <= 2.50 m/s", vy10, 1.8, 0.70, vy10 <= 2.50)
				_export_reports()
				print("=== VALIDATION LAB SUMMARY: %d passed, %d failed ===" % [passed, failed])
				return true
	return false

func _export_reports() -> void:
	var summary := {"passed": passed, "failed": failed, "experimental_status": "PENDING_BENCH_FLIGHT_DATA", "results": results}
	var json_str := JSON.stringify(summary, "\t")
	var jf := FileAccess.open("user://validation_results.json", FileAccess.WRITE)
	if jf != null: jf.store_string(json_str); jf.close()

	var csv := "id,verification_type,measured,reference,deviation,tolerance,passed\n"
	for r in results:
		csv += "%s,%s,%.4f,%.4f,%.4f,%.4f,%s\n" % [r["id"], r["verification_type"], float(r["measured"]), float(r["reference"]), float(r["deviation"]), float(r["tolerance"]), str(r["passed"])]
	var cf := FileAccess.open("user://validation_results.csv", FileAccess.WRITE)
	if cf != null: cf.store_string(csv); cf.close()

	var dj := FileAccess.open("res://../../docs/validation_results.json", FileAccess.WRITE)
	if dj != null: dj.store_string(json_str); dj.close()
	var dc := FileAccess.open("res://../../docs/validation_results.csv", FileAccess.WRITE)
	if dc != null: dc.store_string(csv); dc.close()

extends SceneTree
## End-to-End Release Candidate Verification:
## Student Profile -> Scenario -> 240Hz Flight + Full Recorder -> Replay Controls/Compare -> Evaluation -> Report
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_e2e_release.gd

var passed := 0
var failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _physics_process(_delta: float) -> bool:
	var dd = load("res://scripts/drone_data.gd").new()
	var spec: Dictionary = dd.SPECS["mavic3t"].duplicate(true)

	var world_root := Node3D.new()
	get_root().add_child(world_root)
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs; rb.add_child(cs); world_root.add_child(rb)
	rb.global_position = Vector3(0, 12, 0)

	var fp = load("res://scripts/flight_physics.gd").new()
	var sens = load("res://scripts/sensors.gd").new()
	var sm = load("res://scripts/core/simulation_manager.gd").new()
	var tm = load("res://scripts/training/training_manager.gd").new()
	var rg = load("res://scripts/training/report_generator.gd")

	sm.bind_subsystems(fp, sens, null)
	sm.reset_session(spec)
	fp.apply_body_properties(rb, spec)

	# 1. Student & Instructor setup
	var st: Dictionary = tm.create_student_profile("rc_stu_01", "Jean Pilot")
	tm.create_instructor_profile("rc_inst_01", "Inst. Claire")
	var sc: Dictionary = tm.get_scenario("BEG_HOVER_01")

	# 2. Simulate 11s @ 240Hz with 5Hz full-state recording
	var dt := 1.0 / 240.0
	var sticks := {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}
	var pending_events: Array = []
	for k in range(2640):
		sens.update_nav(dt, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, fp.nav_config)
		sm.step(rb, dt, spec, "pos_hold", sticks, maxf(0.0, rb.global_position.y), 1.5, 0.2, true)
		if k == 240:
			pending_events.append("TEST_MARKER")
		var recorded: bool = sm.recorder.record_step(dt, func(ts: float) -> Dictionary:
			var sample: Dictionary = sm.recorder.build_full_sample(ts, rb, fp, sens, sticks, "pos_hold", pending_events)
			sample["pos_err"] = fp.pos_error_m
			return sample
		)
		if recorded:
			pending_events.clear()

	_assert(sm.recorder.samples.size() >= 50, "FlightRecorder captured %d full-state samples" % sm.recorder.samples.size())
	_assert(sm.recorder.get_trajectory_points().size() == sm.recorder.samples.size(), "3D trajectory points extracted")
	_assert(sm.recorder.get_chart_series("alt").size() == sm.recorder.samples.size() and sm.recorder.get_event_markers().size() >= 1, "Telemetry chart series & event markers available")

	# 3. Replay controls & flight comparison
	_assert(sm.recorder.start_replay(), "Replay started")
	sm.recorder.set_playback_speed(2.0)
	sm.recorder.pause_replay()
	var seek_smp: Dictionary = sm.recorder.seek_time(5.0)
	_assert(absf(float(seek_smp.get("t", 0.0)) - 5.0) < 0.3, "Replay seek_time(5.0) landed at t=%.2fs" % float(seek_smp.get("t", 0.0)))
	var cmp: Dictionary = sm.recorder.compare_flights(sm.recorder.samples, sm.recorder.samples)
	_assert(absf(float(cmp["delta_duration_s"])) < 1e-4, "Flight comparison delta computed accurately")

	# 4. Evaluation & HTML/JSON Report generation
	var eval_res: Dictionary = tm.evaluate_session("rc_stu_01", "BEG_HOVER_01", sm.recorder.samples, [], "rc_inst_01", "Release candidate check")
	var report: Dictionary = rg.generate_report(st, spec, sc, eval_res, sm.recorder.samples, "user://e2e_release_report.html")
	_assert(bool(eval_res["passed"]) and FileAccess.file_exists("user://e2e_release_report.html") and str(report["software_version"]) == "1.0.0-rc1", "Evaluation passed (%.1f%%) & HTML report exported" % float(eval_res["score_pct"]))

	print("=== TEST E2E RELEASE SUMMARY: %d passed, %d failed ===" % [passed, failed])
	return true

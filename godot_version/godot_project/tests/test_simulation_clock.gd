extends SceneTree
## Deterministic SimulationClock & SimulationManager Acceptance Tests
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_simulation_clock.gd

var passed := 0
var failed := 0
var _done := false

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _run_sim_sequence(spec: Dictionary, world_root: Node3D) -> Dictionary:
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs
	rb.add_child(cs)
	world_root.add_child(rb)
	rb.global_position = Vector3(0.0, 10.0, 0.0)

	var fp_s: GDScript = load("res://scripts/flight_physics.gd")
	var sens_s: GDScript = load("res://scripts/sensors.gd")
	var dmg_s: GDScript = load("res://scripts/damage_system.gd")
	var sm_s: GDScript = load("res://scripts/core/simulation_manager.gd")

	var fp = fp_s.new()
	var sens = sens_s.new()
	var dmg = dmg_s.new()
	var sm = sm_s.new()
	fp.load_pid_profile("mavic3t")
	fp.pid_profile.imu_enabled = false
	sm.bind_subsystems(fp, sens, dmg)
	sm.reset_session(spec)
	fp.apply_body_properties(rb, spec)

	var dt := 1.0 / 240.0
	for k in range(240):
		var sticks := {"lx": 0.0, "ly": 0.35 if k < 120 else 0.0, "rx": 0.15 if k >= 120 else 0.0, "ry": 0.25}
		sm.step(rb, dt, spec, "normal", sticks, rb.global_position.y, 0.0, 0.0, true)

	var out := {
		"pos": rb.global_position,
		"vel": rb.linear_velocity,
		"batt": fp.battery_pct,
		"volt": fp.voltage_v,
		"ticks": sm.clock.tick_count,
		"elapsed": sm.clock.elapsed_sec,
	}
	rb.queue_free()
	return out

func _physics_process(_delta: float) -> bool:
	if _done:
		return true
	_done = true

	var clock_s: GDScript = load("res://scripts/core/simulation_clock.gd")
	var c = clock_s.new()
	c.reset(240.0)

	# 1. Fixed timestep consistency under variable frame deltas
	var frame_dts := [0.008, 0.012, 0.005, 0.016, 0.009] # sums to 0.050s per cycle
	var steps_total := 0
	for _rep in range(10): # total = 0.500s
		for fdt in frame_dts:
			c.accumulate(fdt)
			while c.consume_step():
				steps_total += 1
	_assert(steps_total == 120 and absf(c.elapsed_sec - 0.500) < 1e-4, "Fixed timestep consistency: 120 ticks for 0.500s (elapsed=%.5fs)" % c.elapsed_sec)

	# 2. Pause/resume & time_scale correctness
	var ticks_before: int = c.tick_count
	c.pause()
	c.accumulate(0.20)
	var paused_steps := 0
	while c.consume_step():
		paused_steps += 1
	_assert(paused_steps == 0 and c.tick_count == ticks_before, "Pause freezes clock & blocks substeps")

	c.resume()
	c.set_time_scale(2.0)
	var scaled_steps := 0
	for _f in range(5): # 5 * 0.02s = 0.10s real time @ 2.0x -> 0.20s sim = 48 ticks
		c.accumulate(0.02)
		while c.consume_step():
			scaled_steps += 1
	_assert(scaled_steps == 48, "Resume + time_scale=2.0 produces 48 ticks for 0.10s real time (got %d)" % scaled_steps)

	# 3. Long-frame spiral-of-death protection
	c.reset(240.0)
	c.accumulate(1.50) # 1.5s stall -> clamped to max_frame_dt (0.10s = 24 steps)
	var stall_steps := 0
	while c.consume_step():
		stall_steps += 1
	var diag: Dictionary = c.get_diagnostics()
	_assert(int(diag["clamped_frames"]) == 1 and float(diag["dropped_time_sec"]) > 1.3 and stall_steps <= 32, "Long-frame clamped safely (steps=%d, clamped=%d, dropped=%.2fs)" % [stall_steps, int(diag["clamped_frames"]), float(diag["dropped_time_sec"])])

	# 4. Reproducible simulation under identical inputs
	var dd_s: GDScript = load("res://scripts/drone_data.gd")
	var dd = dd_s.new()
	var spec: Dictionary = dd.SPECS["mavic3t"].duplicate(true)
	var world_root := Node3D.new()
	get_root().add_child(world_root)

	var run_a := _run_sim_sequence(spec, world_root)
	var run_b := _run_sim_sequence(spec, world_root)
	var pos_diff: float = (run_a["pos"] as Vector3).distance_to(run_b["pos"])
	var vel_diff: float = (run_a["vel"] as Vector3).distance_to(run_b["vel"])
	_assert(pos_diff < 1e-4 and vel_diff < 1e-4 and int(run_a["ticks"]) == 240, "Reproducible 240Hz simulation (dpos=%.6fm, dvel=%.6fm/s, ticks=%d)" % [pos_diff, vel_diff, int(run_a["ticks"])])

	print("=== TEST SIMULATION CLOCK SUMMARY: %d passed, %d failed ===" % [passed, failed])
	return true

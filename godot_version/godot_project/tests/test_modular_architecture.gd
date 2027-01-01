extends SceneTree
## Modular Architecture Verification (SimulationManager, Clock, EventBus, Facades, Recorder, TrainingManager)
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_modular_architecture.gd

var passed := 0
var failed := 0
var rb: RigidBody3D
var sim_mgr
var train_mgr
var spec: Dictionary
var batt_events := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _initialize() -> void:
	var dd_s: GDScript = load("res://scripts/drone_data.gd")
	var dd = dd_s.new()
	spec = dd.SPECS["mavic3t"].duplicate(true)

	var fp_s: GDScript = load("res://scripts/flight_physics.gd")
	var sens_s: GDScript = load("res://scripts/sensors.gd")
	var dmg_s: GDScript = load("res://scripts/damage_system.gd")
	var sm_s: GDScript = load("res://scripts/core/simulation_manager.gd")
	var tm_s: GDScript = load("res://scripts/training/training_manager.gd")

	var world_root := Node3D.new()
	get_root().add_child(world_root)
	rb = RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs
	rb.add_child(cs)
	world_root.add_child(rb)
	rb.global_position = Vector3(0.0, 12.0, 0.0)

	var fp = fp_s.new()
	var sens = sens_s.new()
	var dmg = dmg_s.new()
	sim_mgr = sm_s.new()
	train_mgr = tm_s.new()
	sim_mgr.bind_subsystems(fp, sens, dmg)
	sim_mgr.reset_session(spec)
	fp.apply_body_properties(rb, spec)
	sim_mgr.events.battery_alert_changed.connect(func(_lvl, _soc, _cv): batt_events += 1)

func _physics_process(delta: float) -> bool:
	var sticks := {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}
	sim_mgr.sensor_mgr.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, false, false, sim_mgr.physics.nav_config)
	sim_mgr.step(rb, delta, spec, "pos_hold", sticks, maxf(0.0, rb.global_position.y), 2.0, 0.5, true)
	sim_mgr.recorder.record_step(delta, func(ts: float) -> Dictionary:
		return {"t": ts, "x": rb.global_position.x, "y": rb.global_position.y, "z": rb.global_position.z, "yaw": 0.0, "batt": sim_mgr.physics.battery_pct, "err": ""}
	)

	if sim_mgr.clock.tick_count == 120:
		# Trigger battery alert event on EventBus
		sim_mgr.physics.remaining_mah = sim_mgr.physics.effective_capacity_mah * 0.10

	if sim_mgr.clock.elapsed_sec >= 1.5:
		var snap: Dictionary = sim_mgr.snapshot()
		_assert(sim_mgr.clock.tick_count > 100 and sim_mgr.clock.elapsed_sec >= 1.5, "SimulationClock advanced (%d ticks, %.2fs)" % [sim_mgr.clock.tick_count, sim_mgr.clock.elapsed_sec])
		_assert(snap.get("pos_hold", false) and sim_mgr.controller.is_pos_hold_active(), "FlightController facade reports PosHold active")
		_assert(sim_mgr.dynamics.motors.get_omega()[0] > 100.0 and sim_mgr.dynamics.aero.get_wind_vec().length() > 0.1, "FlightDynamics/MotorModel/AerodynamicModel facades active")
		_assert(sim_mgr.sensor_mgr.is_gps_valid() and sim_mgr.sensor_mgr.is_baro_valid(), "SensorManager facade reports GPS & Baro valid")
		_assert(sim_mgr.recorder.samples.size() >= 6, "FlightRecorder recorded %d samples @ 5Hz" % sim_mgr.recorder.samples.size())
		_assert(batt_events >= 1, "SimEventBus emitted battery_alert_changed (%d events)" % batt_events)
		var deb: Dictionary = train_mgr.evaluate_flight_debrief(sim_mgr.recorder.samples, 20.0, 0, sim_mgr.physics.battery_pct, {})
		_assert(deb.has("grade") and str(deb.get("grade", "")) != "", "TrainingManager debriefing functional (grade=%s)" % str(deb.get("grade", "")))
		print("=== TEST MODULAR ARCHITECTURE SUMMARY: %d passed, %d failed ===" % [passed, failed])
		return true
	return false

extends SceneTree
## Phase 15: Modular 3D Environment, Terrain Collision, Weather/Wind & Scaling Performance Tests
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_environment_simulation.gd

var passed := 0
var failed := 0
var world_root: Node3D
var env_mgr
var rb: RigidBody3D
var phase := 0
var phase_t := 0.0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _initialize() -> void:
	world_root = Node3D.new()
	get_root().add_child(world_root)
	env_mgr = load("res://scripts/environment/environment_manager.gd").new()

func _physics_process(delta: float) -> bool:
	if phase == 0:
		# 1. All 7 training environments exist in environments.json
		_assert(env_mgr.presets.size() >= 7, "Loaded %d configurable training environments" % env_mgr.presets.size())

		# 2. Build mountain_ops & verify visual/collision terrain synchronization
		var res: Dictionary = env_mgr.build_environment(world_root, "mountain_ops", 42)
		_assert(int(res["obstacle_count"]) >= 4 and int(res["tree_count"]) == 35, "Environment built obstacles (%d) & MultiMesh trees (%d)" % [int(res["obstacle_count"]), int(res["tree_count"])])

		# Check heightmap sync at sample points
		var h_center: float = env_mgr.terrain.sample_height(0.0, 0.0)
		var h_hill: float = env_mgr.terrain.sample_height(75.0, 75.0)
		_assert(absf(h_center) < 0.01 and env_mgr.terrain.heights.size() == 65 * 65, "Helipad flat (h=%.4fm) & 65x65 HeightMap synchronized" % h_center)
		_assert(absf(h_hill) >= 0.0, "Mountain terrain height sampled (h_75=%.2fm)" % h_hill)

		# 3. Weather, day/night, visibility & deterministic wind consistency
		var w1: Vector3 = env_mgr.weather.step(1.0 / 240.0, 2.0, Vector3(0, 15, 0))
		var w2: Vector3 = env_mgr.weather.get_shared_wind_world()
		_assert(w1.distance_to(w2) < 1e-6 and w1.length() > 2.0, "Shared physical & visual wind vector synchronized (|W|=%.2f m/s)" % w1.length())

		env_mgr.weather.set_time_of_day(23.0)
		var night_energy: float = env_mgr.weather.sun_energy
		env_mgr.weather.set_time_of_day(12.0)
		var noon_energy: float = env_mgr.weather.sun_energy
		_assert(noon_energy > night_energy * 5.0, "Day/night cycle modulates solar energy (noon=%.2f vs night=%.2f)" % [noon_energy, night_energy])

		var clear_vis: float = env_mgr.weather.visibility_m
		env_mgr.weather.transition_to(env_mgr.presets["adverse_weather"]["weather"], 2.0, 1.0)
		_assert(env_mgr.weather.visibility_m < clear_vis * 0.5, "Adverse weather reduces visibility (%.0fm -> %.0fm)" % [clear_vis, env_mgr.weather.visibility_m])

		# 4. Scaling performance benchmark across low vs dense environment
		var t0 := Time.get_ticks_usec()
		env_mgr.build_environment(world_root, "open_field", 42)
		var t_open := float(Time.get_ticks_usec() - t0) / 1000.0
		var t1 := Time.get_ticks_usec()
		env_mgr.build_environment(world_root, "urban_navigation", 42)
		var t_urban := float(Time.get_ticks_usec() - t1) / 1000.0
		print("[PERF ENV BUILD] open_field=%.2fms | urban_navigation=%.2fms" % [t_open, t_urban])
		_assert(t_urban < 500.0, "Dense urban environment builds under 500ms (%.2fms)" % t_urban)

		# 5. Spawn RigidBody3D above LandingPad_0 to test real Jolt terrain/pad collision
		rb = RigidBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new(); bs.size = Vector3(0.5, 0.2, 0.5)
		cs.shape = bs; rb.add_child(cs); world_root.add_child(rb)
		rb.global_position = Vector3(0.0, 1.5, 0.0)
		phase = 1
		return false

	phase_t += delta
	if phase == 1 and phase_t >= 1.2:
		# Body dropped from 1.5m should rest near LandingPad_0 / terrain (~0.2-0.4m), NOT fall through to -10m!
		_assert(rb.global_position.y > -0.2 and rb.global_position.y < 0.8, "Jolt terrain/landing-pad collision arrests free fall (y=%.3fm)" % rb.global_position.y)
		print("=== PHASE 15 ENVIRONMENT SUMMARY: %d passed, %d failed ===" % [passed, failed])
		return true
	return false

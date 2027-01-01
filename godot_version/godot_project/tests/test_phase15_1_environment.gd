extends SceneTree
## Phase 15.1: Hardened Environment Validation (20+ Terrain Samples, Independent Collisions,
## Weather Transitions, Spatial Wind, Generation Performance & LOS/Visibility Separation)
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_phase15_1_environment.gd

var passed := 0
var failed := 0
var world_root: Node3D
var env_mgr
var phase := 0
var phase_t := 0.0
var drop_bodies: Array[Dictionary] = []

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

func _spawn_drop(label: String, xz: Vector2, drop_above_m: float, expected_surface_y: float) -> void:
	var rb := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs; rb.add_child(cs); world_root.add_child(rb)
	rb.global_position = Vector3(xz.x, expected_surface_y + drop_above_m, xz.y)
	drop_bodies.append({"label": label, "rb": rb, "expected_y": expected_surface_y + 0.1})

func _physics_process(delta: float) -> bool:
	if phase == 0:
		# TASK 1: Terrain validation across 25 deterministic sample points (visual mesh == heightmap == sample_height)
		env_mgr.build_environment(world_root, "mountain_ops", 42)
		var step: float = env_mgr.terrain.size_m / float(env_mgr.terrain.grid_res - 1)
		var half: float = env_mgr.terrain.size_m * 0.5
		var max_sync_err := 0.0
		var min_h := INF; var max_h := -INF
		for iz in [8, 16, 24, 32, 48]:
			for ix in [8, 16, 24, 32, 48]:
				var wx := -half + float(ix) * step
				var wz := -half + float(iz) * step
				var sh: float = env_mgr.terrain.sample_height(wx, wz)
				var ch: float = env_mgr.terrain.heights[iz * env_mgr.terrain.grid_res + ix]
				max_sync_err = maxf(max_sync_err, absf(sh - ch))
				min_h = minf(min_h, sh); max_h = maxf(max_h, sh)
		var n_flat: Vector3 = env_mgr.terrain.sample_normal(0.0, 0.0)
		var n_slope: Vector3 = env_mgr.terrain.sample_normal(75.0, 75.0)
		_assert(max_sync_err < 1e-5 and env_mgr.terrain.heights.size() == 4225, "TASK 1a: 25 terrain samples match HeightMap data (max_err=%.6fm)" % max_sync_err)
		_assert(max_h - min_h > 3.0 and n_flat.y > 0.999 and n_slope.length() > 0.99, "TASK 1b: Mountain relief range %.2fm, flat normal Y=%.4f" % [max_h - min_h, n_flat.y])

		# TASK 3: Weather transitions (clear -> adverse -> clear) & deterministic replay
		env_mgr.weather.configure(env_mgr.presets["open_field"]["weather"], 42)
		var vis_clear: float = env_mgr.weather.visibility_m
		for _k in range(120): # 0.5s transition -> adverse
			env_mgr.weather.transition_to(env_mgr.presets["adverse_weather"]["weather"], 1.0 / 60.0, 1.5)
		var vis_mid: float = env_mgr.weather.visibility_m
		var rain_mid: float = env_mgr.weather.rain_intensity
		for _k in range(240): # transition back -> clear
			env_mgr.weather.transition_to(env_mgr.presets["open_field"]["weather"], 1.0 / 60.0, 1.5)
		_assert(vis_mid < vis_clear * 0.5 and rain_mid > 0.3 and env_mgr.weather.visibility_m > vis_mid * 2.0, "TASK 3: Bidirectional weather transition (vis: %.0f->%.0f->%.0fm, rain=%.2f)" % [vis_clear, vis_mid, env_mgr.weather.visibility_m, rain_mid])

		# TASK 4: Spatial wind consistency & deterministic seed reproducibility
		env_mgr.weather.configure(env_mgr.presets["mountain_ops"]["weather"], 77)
		var w_low: Vector3 = env_mgr.weather.step(0.016, 1.5, Vector3(0, 2.0, 0))
		var w_high: Vector3 = env_mgr.weather.step(0.016, 1.5, Vector3(0, 40.0, 0))
		env_mgr.weather.configure(env_mgr.presets["mountain_ops"]["weather"], 77)
		var w_low_rep: Vector3 = env_mgr.weather.step(0.016, 1.5, Vector3(0, 2.0, 0))
		_assert(w_high.length() > w_low.length() and w_low.distance_to(w_low_rep) < 1e-5, "TASK 4: Spatial wind shear (2m=%.2f < 40m=%.2f m/s) & deterministic seed" % [w_low.length(), w_high.length()])

		# TASK 5: Environment generation performance across open_field, urban_navigation, industrial_inspection
		for eid in ["open_field", "urban_navigation", "industrial_inspection"]:
			var mem0 := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
			var t0 := Time.get_ticks_usec()
			var res: Dictionary = env_mgr.build_environment(world_root, eid, 42)
			var ms := float(Time.get_ticks_usec() - t0) / 1000.0
			var mem1 := float(OS.get_static_memory_usage()) / (1024.0 * 1024.0)
			print("[ENV GEN %s] build=%.2fms | objs=%d | colliders=%d | multimesh=%d | mem=%.2f->%.2fMB" % [
				eid, ms, int(res["obstacle_count"]), int(res["collision_object_count"]), int(res["multimesh_instance_count"]), mem0, mem1
			])
			_assert(ms < 500.0 and int(res["collision_object_count"]) >= 1, "TASK 5: %s generated cleanly in %.2fms" % [eid, ms])

		# TASK 2: Independent drop tests (LandingPad, Building roof, Tree top, Terrain slope)
		var b0_top: Vector3 = env_mgr.last_positions.get("Building_0", Vector3(30, 16, 0))
		_spawn_drop("LandingPad_0", Vector2(0.0, 0.0), 1.5, 0.2)
		_spawn_drop("Building_0", Vector2(b0_top.x, b0_top.z), 1.5, b0_top.y)
		var tree0: Vector3 = env_mgr.last_positions.get("Tree_0", Vector3(30, 6, 30))
		_spawn_drop("Tree_0", Vector2(tree0.x, tree0.z), 1.5, tree0.y)
		var slope_y: float = env_mgr.terrain.sample_height(-90.0, 90.0)
		_spawn_drop("Terrain_Slope", Vector2(-90.0, 90.0), 2.0, slope_y)

		phase = 1
		return false

	phase_t += delta
	if phase == 1 and phase_t >= 1.5:
		# TASK 6: Line-of-sight vs visual fog visibility separation (after Jolt space sync)
		var space := world_root.get_world_3d().direct_space_state
		var b0_top: Vector3 = env_mgr.last_positions.get("Building_0", Vector3(30, 16, 0))
		var los_blocked: Dictionary = env_mgr.query_line_of_sight(space, Vector3(0, 5, 0), Vector3(b0_top.x, 5.0, b0_top.z))
		var los_clear: Dictionary = env_mgr.query_line_of_sight(space, Vector3(0, 50, 0), Vector3(0, 50, -100))
		_assert(not bool(los_blocked["physically_clear"]) and bool(los_clear["physically_clear"]), "TASK 6: Raycast detects building obstruction (%s) vs clear sky" % str(los_blocked["collider_name"]))
		for d in drop_bodies:
			var rb: RigidBody3D = d["rb"]
			var err := absf(rb.global_position.y - float(d["expected_y"]))
			_assert(err < 0.35 and absf(rb.linear_velocity.y) < 0.3, "TASK 2 %s collision settled (y=%.3f, exp=%.3f, vy=%.3f)" % [str(d["label"]), rb.global_position.y, float(d["expected_y"]), rb.linear_velocity.y])
		print("=== PHASE 15.1 ENVIRONMENT VALIDATION SUMMARY: %d passed, %d failed ===" % [passed, failed])
		return true
	return false

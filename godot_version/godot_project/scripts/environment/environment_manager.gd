class_name EnvironmentManager
extends RefCounted
## Modular 3D Environment Coordinator: Terrain, Objects/Obstacles/Infrastructure,
## MultiMesh Vegetation, Weather/Lighting, and Configurable Training Environments.

const TerrainMgrRes := preload("res://scripts/environment/terrain_manager.gd")
const WeatherCtrlRes := preload("res://scripts/environment/weather_controller.gd")
const ENV_CFG_PATH := "res://data/environments.json"

var terrain := TerrainMgrRes.new()
var weather := WeatherCtrlRes.new()
var presets: Dictionary = {}
var active_env_id: String = "open_field"
var obstacle_count: int = 0
var tree_collider_count: int = 0
var multimesh_instance_count: int = 0
var last_positions: Dictionary = {}
var root_node: Node3D
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	load_presets()

func load_presets(path: String = ENV_CFG_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		presets = parsed.get("environments", {})
		return true
	return false

func build_environment(parent: Node3D, env_id: String = "open_field", seed_val: int = 42) -> Dictionary:
	if root_node != null and is_instance_valid(root_node):
		parent.remove_child(root_node)
		root_node.free()
	root_node = Node3D.new()
	root_node.name = "ModularEnvironment_" + env_id
	parent.add_child(root_node)

	active_env_id = env_id
	_rng.seed = seed_val
	var cfg: Dictionary = presets.get(env_id, presets.get("open_field", {}))
	var tcfg: Dictionary = cfg.get("terrain", {})
	var wcfg: Dictionary = cfg.get("weather", {})
	var ocfg: Dictionary = cfg.get("objects", {})

	terrain.configure(400.0, 65, float(tcfg.get("amplitude_m", 4.0)), float(tcfg.get("frequency", 0.004)), float(tcfg.get("water_level_m", -2.0)), seed_val)
	var t_res := terrain.build_into(root_node)
	weather.configure(wcfg, seed_val)

	obstacle_count = 0
	tree_collider_count = 0
	multimesh_instance_count = 0
	last_positions.clear()
	# Spawn colliding boxes for buildings/industrial/towers/bridges/poles & MultiMesh trees
	var b_cnt := int(ocfg.get("buildings", 0))
	var ind_cnt := int(ocfg.get("industrial", 0))
	var tow_cnt := int(ocfg.get("towers", 0))
	var br_cnt := int(ocfg.get("bridges", 0))
	var pol_cnt := int(ocfg.get("poles", 0))
	var pad_cnt := int(ocfg.get("landing_pads", 1))
	var tree_cnt := int(ocfg.get("trees", 0))

	for i in range(b_cnt):
		_spawn_box_obstacle("Building_%d" % i, _rand_clear_xz(24.0, 140.0), Vector3(10, 16, 10), Color(0.55, 0.58, 0.62))
	for i in range(ind_cnt):
		_spawn_box_obstacle("Industrial_%d" % i, _rand_clear_xz(28.0, 130.0), Vector3(6, 12, 6), Color(0.65, 0.48, 0.25))
	for i in range(tow_cnt):
		_spawn_box_obstacle("Tower_%d" % i, _rand_clear_xz(35.0, 150.0), Vector3(2.5, 28, 2.5), Color(0.75, 0.22, 0.20))
	for i in range(br_cnt):
		_spawn_box_obstacle("Bridge_%d" % i, Vector3(float(i) * 45.0 - 20.0, 0.0, -55.0), Vector3(26, 4, 8), Color(0.45, 0.47, 0.50))
	for i in range(pol_cnt):
		_spawn_box_obstacle("Pole_%d" % i, _rand_clear_xz(20.0, 120.0), Vector3(0.6, 11, 0.6), Color(0.35, 0.35, 0.38))
	for i in range(pad_cnt):
		_spawn_box_obstacle("LandingPad_%d" % i, Vector3(float(i) * 30.0, 0.0, 0.0), Vector3(4.0, 0.2, 4.0), Color(0.95, 0.72, 0.12))

	if tree_cnt > 0:
		_spawn_tree_multimesh(tree_cnt)

	return {
		"terrain": t_res,
		"obstacle_count": obstacle_count,
		"collision_object_count": obstacle_count + tree_collider_count + 1, # +1 terrain
		"multimesh_instance_count": multimesh_instance_count,
		"tree_count": tree_cnt,
		"env_id": env_id,
	}

func _rand_clear_xz(min_r: float, max_r: float) -> Vector3:
	var ang := _rng.randf_range(0.0, TAU)
	var rad := _rng.randf_range(min_r, max_r)
	return Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)

func _spawn_box_obstacle(obs_name: String, xz: Vector3, size: Vector3, col: Color) -> void:
	var y := terrain.sample_height(xz.x, xz.z)
	var sb := StaticBody3D.new()
	sb.name = obs_name
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new(); mat.albedo_color = col; mat.roughness = 0.78
	mi.material_override = mat
	sb.add_child(mi)
	root_node.add_child(sb)
	sb.global_position = Vector3(xz.x, y + size.y * 0.5, xz.z)
	last_positions[obs_name] = Vector3(xz.x, y + size.y, xz.z)
	obstacle_count += 1

func _spawn_tree_multimesh(count: int) -> void:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "VegetationMultiMesh"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = count
	var cyl := CylinderMesh.new(); cyl.top_radius = 0.2; cyl.bottom_radius = 1.6; cyl.height = 6.0
	mm.mesh = cyl

	var tree_body := StaticBody3D.new()
	tree_body.name = "VegetationColliders"
	root_node.add_child(tree_body)

	for i in range(count):
		var p := _rand_clear_xz(22.0, 160.0)
		var y := terrain.sample_height(p.x, p.z)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(p.x, y + 3.0, p.z)))
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new(); shape.radius = 0.7; shape.height = 6.0
		cs.shape = shape
		cs.position = Vector3(p.x, y + 3.0, p.z)
		tree_body.add_child(cs)
		if i == 0:
			last_positions["Tree_0"] = Vector3(p.x, y + 6.0, p.z)
		tree_collider_count += 1
	mmi.multimesh = mm
	multimesh_instance_count = count
	root_node.add_child(mmi)

## Physical line-of-sight raycast separated from visual fog visibility range.
func query_line_of_sight(space_state: PhysicsDirectSpaceState3D, from_pos: Vector3, to_pos: Vector3) -> Dictionary:
	var dist := from_pos.distance_to(to_pos)
	var visually_visible := dist <= weather.visibility_m
	var q := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	var hit := space_state.intersect_ray(q)
	if hit.is_empty():
		return {"physically_clear": true, "visually_visible": visually_visible, "distance_m": dist, "hit_pos": to_pos, "collider_name": ""}
	return {
		"physically_clear": false,
		"visually_visible": visually_visible and (from_pos.distance_to(hit["position"]) >= dist - 0.05),
		"distance_m": from_pos.distance_to(hit["position"]),
		"hit_pos": hit["position"],
		"collider_name": str(hit["collider"].name) if hit.has("collider") else "",
	}

class_name TerrainManager
extends RefCounted
## Modular Heightmap Terrain & Synchronized Collision Manager.
## Ensures visual terrain mesh and HeightMapShape3D physics collision share identical elevation data.

var size_m: float = 400.0
var grid_res: int = 65 # vertices per side (odd for exact center)
var amplitude_m: float = 8.0
var frequency: float = 0.005
var water_level_m: float = -2.0
var seed_val: int = 1337

var _noise := FastNoiseLite.new()
var heights: PackedFloat32Array = PackedFloat32Array()
var terrain_body: StaticBody3D
var terrain_mesh_inst: MeshInstance3D

func configure(p_size_m: float = 400.0, p_grid_res: int = 65, p_amp_m: float = 8.0, p_freq: float = 0.005, p_water_m: float = -2.0, p_seed: int = 1337) -> void:
	size_m = maxf(50.0, p_size_m)
	grid_res = maxi(17, p_grid_res)
	amplitude_m = maxf(0.0, p_amp_m)
	frequency = maxf(0.0005, p_freq)
	water_level_m = p_water_m
	seed_val = p_seed
	_noise.seed = seed_val
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 4
	_noise.frequency = frequency

func sample_height(x: float, z: float) -> float:
	# Flatten helipad/landing zone (radius < 14m) & main access road (|x| < 6m)
	var d_home := Vector2(x, z).length()
	var pad_blend := clampf((d_home - 12.0) / 14.0, 0.0, 1.0)
	var road_blend := clampf((absf(x) - 5.0) / 8.0, 0.0, 1.0)
	var blend := minf(pad_blend, road_blend)
	var raw := _noise.get_noise_2d(x, z) * amplitude_m
	# Carve river channel around z = -55m
	var river_d := absf(z + 55.0 - sin(x * 0.02) * 10.0)
	var river_carve := -2.8 * clampf(1.0 - river_d / 14.0, 0.0, 1.0)
	return (raw + river_carve) * blend

func sample_normal(x: float, z: float) -> Vector3:
	var eps := 0.5
	var hx0 := sample_height(x - eps, z)
	var hx1 := sample_height(x + eps, z)
	var hz0 := sample_height(x, z - eps)
	var hz1 := sample_height(x, z + eps)
	return Vector3(hx0 - hx1, 2.0 * eps, hz0 - hz1).normalized()

func is_water_at(x: float, z: float) -> bool:
	return sample_height(x, z) < water_level_m

## Build synchronized visual ArrayMesh + Jolt HeightMapShape3D collider under parent.
func build_into(parent: Node3D) -> Dictionary:
	if terrain_body != null and is_instance_valid(terrain_body):
		terrain_body.queue_free()
	heights.resize(grid_res * grid_res)

	var step := size_m / float(grid_res - 1)
	var half := size_m * 0.5
	for iz in range(grid_res):
		for ix in range(grid_res):
			var wx := -half + float(ix) * step
			var wz := -half + float(iz) * step
			heights[iz * grid_res + ix] = sample_height(wx, wz)

	# 1. Physics StaticBody3D with HeightMapShape3D
	terrain_body = StaticBody3D.new()
	terrain_body.name = "ModularTerrainCollider"
	var cs := CollisionShape3D.new()
	var hmap := HeightMapShape3D.new()
	hmap.map_width = grid_res
	hmap.map_depth = grid_res
	# HeightMapShape3D uses unit cell spacing (1.0m) scaled via CollisionShape3D.scale
	hmap.map_data = heights
	cs.shape = hmap
	cs.scale = Vector3(step, 1.0, step)
	terrain_body.add_child(cs)
	parent.add_child(terrain_body)

	# 2. Synchronized visual ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in range(grid_res - 1):
		for ix in range(grid_res - 1):
			var idx00 := iz * grid_res + ix
			var idx10 := idx00 + 1
			var idx01 := (iz + 1) * grid_res + ix
			var idx11 := idx01 + 1
			var x0 := -half + float(ix) * step; var x1 := x0 + step
			var z0 := -half + float(iz) * step; var z1 := z0 + step
			var v00 := Vector3(x0, heights[idx00], z0)
			var v10 := Vector3(x1, heights[idx10], z0)
			var v01 := Vector3(x0, heights[idx01], z1)
			var v11 := Vector3(x1, heights[idx11], z1)
			st.set_normal(sample_normal(x0, z0)); st.add_vertex(v00)
			st.set_normal(sample_normal(x1, z0)); st.add_vertex(v10)
			st.set_normal(sample_normal(x0, z1)); st.add_vertex(v01)
			st.set_normal(sample_normal(x1, z0)); st.add_vertex(v10)
			st.set_normal(sample_normal(x1, z1)); st.add_vertex(v11)
			st.set_normal(sample_normal(x0, z1)); st.add_vertex(v01)

	terrain_mesh_inst = MeshInstance3D.new()
	terrain_mesh_inst.name = "ModularTerrainMesh"
	terrain_mesh_inst.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.24, 0.34, 0.21)
	mat.roughness = 0.88
	terrain_mesh_inst.material_override = mat
	terrain_mesh_inst.lod_bias = 1.0
	parent.add_child(terrain_mesh_inst)

	return {"body": terrain_body, "mesh": terrain_mesh_inst, "step_m": step, "grid_res": grid_res}

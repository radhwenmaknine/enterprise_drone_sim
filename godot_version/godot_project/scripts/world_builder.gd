class_name WorldBuilder
extends RefCounted
const WorldFx := preload("res://scripts/world_fx.gd")
const WorldZones := preload("res://scripts/world_zones.gd")
const WorldExpansion := preload("res://scripts/world_expansion.gd")
## High-craft procedural PBR world (1200m x 1200m) for Godot 4 (Forward+ / Low-PC, 100% offline)

static func _hash(i: int, seed_v: int) -> float:
	var v := sin(float(i) * 127.1 + float(seed_v) * 311.7) * 43758.5453123
	return v - floorf(v)

static func _make_grass_tex() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	img.fill(Color(0.24, 0.35, 0.21))
	for y in range(256):
		for x in range(256):
			var n := sin(float(x) * 0.09) * cos(float(y) * 0.09) * 0.04
			var g := _hash(x + y * 257, 3) * 0.07 - 0.035
			var col := Color(
				clampf(0.24 + n + g * 0.9, 0.14, 0.42),
				clampf(0.36 + n * 1.1 + g, 0.22, 0.52),
				clampf(0.21 + n * 0.6 + g * 0.7, 0.12, 0.35)
			)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_road_tex(vertical: bool) -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in range(128):
		for x in range(128):
			var g := (_hash(x + y * 131, 9) - 0.5) * 0.05
			var u := x if vertical else y
			var v := y if vertical else x
			var c := Color(0.18 + g, 0.19 + g, 0.22 + g)
			# Tire wear tracks
			if (u > 28 and u < 48) or (u > 80 and u < 100):
				c = c.darkened(0.14)
			# White outer curbs
			if (u >= 5 and u <= 8) or (u >= 119 and u <= 122):
				c = Color(0.88, 0.90, 0.92)
			# Dashed yellow center line
			if u >= 62 and u <= 65 and (v % 32) < 18:
				c = Color(0.95, 0.78, 0.12)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_solar_tex(faulty: bool) -> ImageTexture:
	var img := Image.create(128, 80, false, Image.FORMAT_RGB8)
	for y in range(80):
		for x in range(128):
			if x < 3 or x >= 125 or y < 3 or y >= 77:
				img.set_pixel(x, y, Color(0.76, 0.80, 0.85)) # aluminum frame
				continue
			var cx := (x - 3) % 12
			var cy := (y - 3) % 12
			var c := Color(0.05, 0.13, 0.34)
			if cx == 0 or cy == 0:
				c = Color(0.72, 0.80, 0.90) # silver cell border
			elif cx == 4 or cx == 8:
				c = Color(0.28, 0.42, 0.66) # fine busbars
			else:
				var shimmer := float(cy) / 12.0 * 0.04
				c = Color(0.06 + shimmer * 0.5, 0.15 + shimmer, 0.38 + shimmer)
			if faulty:
				var d := Vector2(float(x) - 66.0, float(y) - 40.0).length()
				if d < 18.0:
					c = c.lerp(Color(0.55, 0.25, 0.15), (1.0 - d / 18.0) * 0.32)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_gravel_tex(base: Color) -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in range(128):
		for x in range(128):
			var n := (_hash(x + y * 137, 21) - 0.5) * 0.14
			img.set_pixel(x, y, Color(clampf(base.r + n, 0.1, 0.9), clampf(base.g + n, 0.1, 0.9), clampf(base.b + n, 0.1, 0.9)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_cladding_tex() -> ImageTexture:
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in range(128):
		for x in range(128):
			var rib := 0.045 if (x % 8) < 3 else -0.045
			var c := Color(0.41 + rib, 0.47 + rib, 0.56 + rib)
			if y > 14 and y < 22:
				c = Color(0.14, 0.58, 0.88) # enterprise blue stripe
			elif y == 48 or y == 92:
				c = c.darkened(0.28)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_helipad_tex() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	for y in range(256):
		for x in range(256):
			var g := (_hash(x + y * 263, 33) - 0.5) * 0.04
			var c := Color(0.30 + g, 0.35 + g, 0.41 + g)
			var dx := float(x) - 128.0
			var dy := float(y) - 128.0
			var d := sqrt(dx * dx + dy * dy)
			if d >= 96.0 and d <= 108.0:
				c = Color(0.98, 0.80, 0.08) # yellow ring
			elif d >= 74.0 and d <= 77.0 and int(rad_to_deg(atan2(dy, dx)) + 180.0) % 24 < 12:
				c = Color(0.92, 0.94, 0.96) # inner dashed ring
			# Crisp white H
			if (x >= 88 and x <= 106 and y >= 72 and y <= 184) or (x >= 150 and x <= 168 and y >= 72 and y <= 184) or (x >= 88 and x <= 168 and y >= 118 and y <= 138):
				c = Color(0.97, 0.98, 0.99)
			# Cardinal N triangle
			if y >= 10 and y <= 28 and absf(dx) <= float(y - 10) * 0.65:
				c = Color(0.22, 0.74, 0.97)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _tex_mat(tex: Texture2D, rough: float, metal: float, uv_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.roughness = rough
	m.metallic = metal
	m.uv1_scale = uv_scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return m

static func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rough: float = 0.8, metal: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = WorldFx.get_cached_mat(color, rough, metal)
	mi.position = pos
	var span := size.length()
	if span < 3.5:
		mi.visibility_range_end = 180.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif span < 15.0:
		mi.visibility_range_end = 360.0
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, color: Color, rough: float = 0.7, metal: float = 0.2, segs: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rt
	cm.bottom_radius = rb
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = WorldFx.get_cached_mat(color, rough, metal)
	mi.position = pos
	if maxf(rt, rb) < 1.2 and h < 4.0:
		mi.visibility_range_end = 180.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif h < 15.0:
		mi.visibility_range_end = 360.0
	parent.add_child(mi)
	return mi

static func _cone(parent: Node3D, r: float, h: float, pos: Vector3, color: Color, segs: int = 8) -> MeshInstance3D:
	return _cyl(parent, 0.01, r, h, pos, color, 0.9, 0.0, segs)

static func _reg(reg_list: Array, mi: MeshInstance3D, temp_c: float, label: String, obs_list: Array = [], add_obs: bool = false, pad: float = 0.2) -> void:
	reg_list.append({"mesh": mi, "temp": temp_c, "label": label, "orig_mat": mi.material_override})
	if add_obs and mi.mesh != null:
		var aabb := mi.mesh.get_aabb()
		aabb.position += mi.position
		aabb = aabb.grow(pad)
		obs_list.append(aabb)

static func _add_static_cyl(parent: Node3D, r: float, h: float, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new(); sh.radius = r; sh.height = h
	cs.shape = sh; cs.position = pos; cs.rotation = rot
	sb.add_child(cs)
	parent.add_child(sb)

static func _add_static_box(parent: Node3D, sz: Vector3, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new(); sh.size = sz
	cs.shape = sh; cs.position = pos
	sb.add_child(cs)
	parent.add_child(sb)

static func _add_static_sph(parent: Node3D, r: float, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new(); sh.radius = r
	cs.shape = sh; cs.position = pos
	sb.add_child(cs)
	parent.add_child(sb)

static func build(parent: Node3D) -> Dictionary:
	var thermal_objs: Array = []
	var obstacles: Array = []
	var fx_nodes: Array = []
	var turbines: Array = []
	var tree_crowns: Array = []
	var hikers: Array = []
	var clouds: Array = []
	var pad_beacons: Array = []
	var smoke_puffs: Array = []
	var wet_mats: Array = []
	var night_lights: Array = []
	var night_emissives: Array = []
	var anim_vehicles: Array = []
	var anim_people: Array = []
	var puddle_mats: Array = []

	# Procedural PBR textures 256px (albedo + normal + roughness + wear/grime)
	var grass_pbr := WorldFx.make_noise_pbr(256, Color(0.29, 0.38, 0.25), 0.10, 3, true)
	var dirt_pbr := WorldFx.make_noise_pbr(256, Color(0.36, 0.27, 0.18), 0.18, 11, true)
	var gravel_pbr := WorldFx.make_noise_pbr(256, Color(0.44, 0.46, 0.49), 0.20, 21, true)
	var asphalt_pbr := WorldFx.make_noise_pbr(256, Color(0.18, 0.19, 0.22), 0.11, 31, true)
	var road_ew_tex := _make_road_tex(false)
	var road_ns_tex := _make_road_tex(true)
	var solar_ok_tex := _make_solar_tex(false)
	var solar_bad_tex := _make_solar_tex(true)
	var gravel_light_tex := _make_gravel_tex(Color(0.45, 0.48, 0.52))
	var gravel_dark_tex := _make_gravel_tex(Color(0.32, 0.34, 0.38))
	var clad_tex := _make_cladding_tex()
	var pad_tex := _make_helipad_tex()

	# Relief terrain (1200m x 1200m, 128x128) with alpine peaks, snow caps, river/lake basins & anti-tiling shader
	var terrain_mat := WorldFx.make_terrain_shader_mat(grass_pbr, dirt_pbr, gravel_pbr, asphalt_pbr)
	var ground := MeshInstance3D.new()
	ground.name = "ReliefTerrain"
	ground.mesh = WorldFx.build_terrain_mesh(1200.0, 128)
	ground.material_override = terrain_mat
	parent.add_child(ground)
	_reg(thermal_objs, ground, 16.0, "Terrain Relief")

	var road_ew := _box(parent, Vector3(760, 0.06, 8.2), Vector3(-10, 0.03, 0), Color.WHITE, 0.86)
	var rm_ew := _tex_mat(road_ew_tex, 0.86, 0.02, Vector3(48, 1, 1))
	WorldFx.apply_pbr_maps(rm_ew, asphalt_pbr, 0.65)
	road_ew.material_override = rm_ew
	wet_mats.append({"mat": rm_ew, "base_r": 0.86, "base_col": Color.WHITE})
	_reg(thermal_objs, road_ew, 29.0, "Asphalt Road")

	var road_ns := _box(parent, Vector3(8.2, 0.06, 560), Vector3(0, 0.035, -35), Color.WHITE, 0.86)
	var rm_ns := _tex_mat(road_ns_tex, 0.86, 0.02, Vector3(1, 36, 1))
	WorldFx.apply_pbr_maps(rm_ns, asphalt_pbr, 0.65)
	road_ns.material_override = rm_ns
	wet_mats.append({"mat": rm_ns, "base_r": 0.86, "base_col": Color.WHITE})
	_reg(thermal_objs, road_ns, 29.0, "Asphalt Road")

	# Helipad with painted H, cardinal N & glowing perimeter beacons
	var pad := _cyl(parent, 5.6, 6.0, 0.14, Vector3(0, 0.07, 0), Color(0.30, 0.35, 0.41), 0.84, 0.0, 32)
	_reg(thermal_objs, pad, 24.0, "Helipad")
	var pad_top := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 5.58; pm.bottom_radius = 5.58; pm.height = 0.02; pm.radial_segments = 32
	pad_top.mesh = pm
	var pad_mat := _tex_mat(pad_tex, 0.80, 0.02)
	WorldFx.apply_pbr_maps(pad_mat, gravel_pbr, 0.35, 0.45)
	pad_top.material_override = pad_mat
	wet_mats.append({"mat": pad_mat, "base_r": 0.80, "base_m": 0.02, "base_col": Color.WHITE})
	pad_top.position = Vector3(0, 0.145, 0)
	parent.add_child(pad_top)
	fx_nodes.append(pad_top)

	for i in range(8):
		var a := float(i) / 8.0 * TAU
		var bm := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.12; sm.height = 0.24
		bm.mesh = sm
		var bmat := StandardMaterial3D.new()
		var bcol := Color(0.98, 0.82, 0.12) if i % 2 == 0 else Color(0.22, 0.74, 0.97)
		bmat.albedo_color = bcol
		bmat.emission_enabled = true; bmat.emission = bcol; bmat.emission_energy_multiplier = 3.4
		bm.material_override = bmat
		bm.position = Vector3(cos(a) * 5.38, 0.22, sin(a) * 5.38)
		parent.add_child(bm)
		fx_nodes.append(bm)
		pad_beacons.append(bm)

	# Wind sock
	var sp := _cyl(parent, 0.08, 0.11, 5.5, Vector3(8.5, 2.75, 5.5), Color(0.88, 0.90, 0.93), 0.35, 0.6, 10)
	_reg(thermal_objs, sp, 20.0, "Wind Pole")
	_add_static_cyl(parent, 0.12, 5.5, Vector3(8.5, 2.75, 5.5))
	var wind_sock := Node3D.new()
	wind_sock.position = Vector3(8.5, 5.3, 5.5)
	var sc := _cone(wind_sock, 0.35, 1.9, Vector3(0.95, 0, 0), Color(0.98, 0.45, 0.09), 10)
	sc.rotation.z = -PI * 0.5
	parent.add_child(wind_sock)

	# D-RTK 2 Base Station
	var rtk := Node3D.new()
	rtk.position = Vector3(-7.6, 0, -4.8)
	for i in range(3):
		var a := float(i) / 3.0 * TAU
		var leg := _cyl(rtk, 0.03, 0.035, 1.85, Vector3(cos(a) * 0.36, 0.85, sin(a) * 0.36), Color(0.98, 0.80, 0.08), 0.5, 0.15, 6)
		leg.rotation.z = -cos(a) * 0.32
		leg.rotation.x = sin(a) * 0.32
	_cyl(rtk, 0.035, 0.035, 0.65, Vector3(0, 1.9, 0), Color(0.2, 0.25, 0.33), 0.4, 0.6, 8)
	_cyl(rtk, 0.18, 0.14, 0.18, Vector3(0, 2.26, 0), Color(0.97, 0.98, 0.99), 0.22, 0.05, 14)
	var rtk_led := MeshInstance3D.new()
	var rsm := SphereMesh.new(); rsm.radius = 0.04; rsm.height = 0.08
	rtk_led.mesh = rsm
	var rtk_mat := StandardMaterial3D.new()
	rtk_mat.albedo_color = Color(0.13, 0.77, 0.37)
	rtk_mat.emission_enabled = true; rtk_mat.emission = Color(0.13, 0.77, 0.37); rtk_mat.emission_energy_multiplier = 2.5
	rtk_led.material_override = rtk_mat
	rtk_led.position = Vector3(0.16, 2.24, 0)
	rtk.add_child(rtk_led)
	_add_static_cyl(rtk, 0.35, 2.3, Vector3(0, 1.15, 0))
	parent.add_child(rtk)
	fx_nodes.append(rtk)

	# No-Fly Zone (NFZ) Geofence Cylinder
	var nfz_pos := Vector2(-82.0, -88.0)
	var nfz_r := 22.0
	var nfz_mat := StandardMaterial3D.new()
	nfz_mat.albedo_color = Color(0.94, 0.27, 0.27, 0.16)
	nfz_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	nfz_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	nfz_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var nfz_cyl := _cyl(parent, nfz_r, nfz_r, 65.0, Vector3(nfz_pos.x, 32.5, nfz_pos.y), Color.RED, 1.0, 0.0, 28)
	nfz_cyl.material_override = nfz_mat
	fx_nodes.append(nfz_cyl)

	# Organic mountain ridge is sculpted directly in ReliefTerrain heightmap (no low-poly cone hills)
	for ax in [-165.0, 165.0]:
		var m_marker := _box(parent, Vector3(0.1, 0.1, 0.1), Vector3(ax, 2.0, -195.0), Color.TRANSPARENT)
		m_marker.visible = false

	# Solar Farm (-38, 0, -45) with crisp monocrystalline cell grid texture
	var solar_pad := _box(parent, Vector3(46, 0.12, 38), Vector3(-38, 0.06, -45), Color.WHITE, 0.94)
	var sp_mat := _tex_mat(gravel_light_tex, 0.92, 0.0, Vector3(6, 5, 1))
	WorldFx.apply_pbr_maps(sp_mat, gravel_pbr, 0.85, 0.55)
	solar_pad.material_override = sp_mat
	_reg(thermal_objs, solar_pad, 22.0, "Solar Gravel")

	var sol_ok_mat := _tex_mat(solar_ok_tex, 0.16, 0.72)
	var sol_bad_mat := _tex_mat(solar_bad_tex, 0.18, 0.70)
	for r in range(4):
		for c in range(6):
			var px := -55.0 + float(c) * 6.8
			var pz := -58.0 + float(r) * 8.2
			var f1 := (r == 1 and c == 3)
			var f2 := (r == 2 and c == 1)
			var panel := _box(parent, Vector3(5.4, 0.12, 3.2), Vector3(px, 1.5, pz), Color.WHITE, 0.16, 0.72)
			panel.material_override = sol_bad_mat if (f1 or f2) else sol_ok_mat
			panel.rotation.x = 0.36
			_reg(thermal_objs, panel, 92.0 if f1 else (78.0 if f2 else 34.0), "HOT CELL FAULT" if f1 else ("STRING OVERHEAT" if f2 else "Solar Panel"), obstacles, true, 0.15)
			for lx in [-1.8, 1.8]:
				var sleg := _box(parent, Vector3(0.16, 1.45, 0.16), Vector3(px + lx, 0.72, pz), Color(0.70, 0.75, 0.80), 0.38, 0.7)
				_add_static_box(parent, Vector3(0.18, 1.45, 0.18), sleg.position)
	var inv := _box(parent, Vector3(2.6, 2.3, 1.7), Vector3(-19, 1.15, -45), Color(0.88, 0.90, 0.92), 0.32, 0.35)
	_reg(thermal_objs, inv, 63.0, "Solar Inverter", obstacles, true, 0.2)

	# Electrical Substation (+42, 0, -40) with radiator fins & catenary HV wires
	var sub_pad := _box(parent, Vector3(40, 0.15, 36), Vector3(42, 0.07, -40), Color.WHITE, 0.92)
	var sub_p_mat := _tex_mat(gravel_dark_tex, 0.92, 0.0, Vector3(6, 5, 1))
	WorldFx.apply_pbr_maps(sub_p_mat, gravel_pbr, 0.85, 0.55)
	sub_pad.material_override = sub_p_mat
	_reg(thermal_objs, sub_pad, 23.0, "Substation Yard")
	var t_xs := [34.0, 49.0]
	for idx in range(t_xs.size()):
		var tx: float = t_xs[idx]
		var tank := _box(parent, Vector3(5.6, 4.6, 4.4), Vector3(tx, 2.3, -40), Color(0.30, 0.34, 0.40), 0.42, 0.56)
		_reg(thermal_objs, tank, 86.0 if idx == 0 else 51.0, "OVERHEATED XFMR" if idx == 0 else "Transformer", obstacles, true, 0.2)
		for f in range(-2, 3):
			_box(parent, Vector3(0.18, 3.3, 5.2), Vector3(tx + float(f) * 0.95, 2.0, -40), Color(0.22, 0.26, 0.31), 0.48, 0.6)
		var drum := _cyl(parent, 0.52, 0.52, 3.2, Vector3(tx, 5.2, -41.5), Color(0.26, 0.30, 0.35), 0.42, 0.55, 12)
		drum.rotation.z = PI * 0.5
		for bi in range(3):
			var bx := tx + float(bi - 1) * 1.5
			var bush := _cyl(parent, 0.26, 0.36, 2.1, Vector3(bx, 5.65, -40), Color(0.52, 0.19, 0.08), 0.24, 0.2, 10)
			_reg(thermal_objs, bush, 98.0 if (idx == 0 and bi == 1) else 42.0, "HOT BUSHING" if (idx == 0 and bi == 1) else "HV Bushing")

	for pz in [-52.0, -24.0]:
		var tw := _box(parent, Vector3(2.2, 18, 2.2), Vector3(60, 9, pz), Color(0.66, 0.70, 0.75), 0.38, 0.72)
		_reg(thermal_objs, tw, 19.0, "HV Pylon", obstacles, true, 0.3)
		var arm := _box(parent, Vector3(10, 0.7, 0.7), Vector3(60, 16, pz), Color(0.66, 0.70, 0.75), 0.38, 0.72)
		_reg(thermal_objs, arm, 19.0, "Pylon Arm", obstacles, true, 0.15)
		for ox in [-4.2, 0.0, 4.2]:
			var ins_s := _cyl(parent, 0.16, 0.24, 1.2, Vector3(60.0 + ox, 15.1, pz), Color(0.32, 0.38, 0.46), 0.22, 0.3, 8)
			_add_static_cyl(parent, 0.22, 1.2, ins_s.position)

	# Sagging catenary power lines using ImmediateMesh
	var wire_mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.12, 0.15, 0.18)
	wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var wire_col_body := StaticBody3D.new()
	wire_col_body.name = "HVWireColliders"
	parent.add_child(wire_col_body)
	im.surface_begin(Mesh.PRIMITIVE_LINES, wmat)
	for ox in [-4.2, 0.0, 4.2]:
		for i in range(14):
			var t0 := float(i) / 14.0
			var t1 := float(i + 1) / 14.0
			var q0 := Vector3(60.0 + ox, 14.5 - 2.6 * 4.0 * t0 * (1.0 - t0), -52.0 + t0 * 28.0)
			var q1 := Vector3(60.0 + ox, 14.5 - 2.6 * 4.0 * t1 * (1.0 - t1), -52.0 + t1 * 28.0)
			im.surface_add_vertex(q0)
			im.surface_add_vertex(q1)
			var seg_v := q1 - q0
			var seg_len := seg_v.length()
			if seg_len > 0.05:
				var wcs := CollisionShape3D.new()
				var wsh := CylinderShape3D.new(); wsh.radius = 0.14; wsh.height = seg_len
				wcs.shape = wsh
				var q_rot := Quaternion(Vector3.UP, seg_v / seg_len)
				wcs.transform = Transform3D(Basis(q_rot), (q0 + q1) * 0.5)
				wire_col_body.add_child(wcs)
	im.surface_end()
	wire_mi.mesh = im
	parent.add_child(wire_mi)
	fx_nodes.append(wire_mi)

	# Industrial Warehouse (-40, 0, +35) with corrugated cladding, skylights & doors
	var wh := _box(parent, Vector3(30, 11, 20), Vector3(-40, 5.5, 35), Color.WHITE, 0.58, 0.32)
	var clad_pbr := WorldFx.make_corrugated_pbr(Color(0.76, 0.79, 0.84))
	var wh_mat := _tex_mat(clad_tex, 0.42, 0.55, Vector3(3, 1, 1))
	WorldFx.apply_pbr_maps(wh_mat, clad_pbr, 0.95, 0.65)
	wh.material_override = wh_mat
	_reg(thermal_objs, wh, 22.0, "Warehouse", obstacles, true, 0.25)
	_box(parent, Vector3(30.4, 0.55, 20.4), Vector3(-40, 11.15, 35), Color(0.20, 0.25, 0.33), 0.62, 0.4)
	for dx in [-49.0, -40.0, -31.0]:
		_box(parent, Vector3(4.6, 5.2, 0.2), Vector3(dx, 2.6, 24.9), Color(0.88, 0.90, 0.93), 0.42, 0.35)
	for sx in [-46.0, -40.0, -34.0]:
		_box(parent, Vector3(3.2, 0.22, 10.5), Vector3(sx, 11.48, 35), Color(0.73, 0.90, 0.99), 0.10, 0.88)
	for hx in [-46.0, -34.0]:
		var hvac := _box(parent, Vector3(4.2, 1.8, 3.2), Vector3(hx, 12.15, 35), Color(0.82, 0.85, 0.88), 0.42, 0.38)
		_reg(thermal_objs, hvac, 55.0, "HVAC Unit", obstacles, true, 0.15)
	var stk := _cyl(parent, 1.1, 1.5, 22, Vector3(-22, 11, 35), Color(0.65, 0.68, 0.72), 0.46, 0.50, 16)
	_reg(thermal_objs, stk, 66.0, "Exhaust Stack", obstacles, true, 0.25)
	var stkt := _cyl(parent, 1.0, 1.1, 1.2, Vector3(-22, 22.2, 35), Color(0.94, 0.27, 0.27), 0.35, 0.1, 16)
	_reg(thermal_objs, stkt, 115.0, "HOT EXHAUST")
	_add_static_cyl(parent, 1.1, 1.2, stkt.position)

	# Tower Crane (0, 0, -68)
	var mast := _box(parent, Vector3(2.2, 30, 2.2), Vector3(0, 15, -68), Color(0.94, 0.72, 0.04), 0.38, 0.48)
	_reg(thermal_objs, mast, 21.0, "Tower Crane", obstacles, true, 0.3)
	var jib := _box(parent, Vector3(30, 1.4, 1.4), Vector3(6.5, 29.5, -68), Color(0.94, 0.72, 0.04), 0.38, 0.48)
	_reg(thermal_objs, jib, 21.0, "Crane Jib", obstacles, true, 0.25)
	_box(parent, Vector3(2.4, 2.6, 2.2), Vector3(2.2, 28.0, -66.7), Color(0.06, 0.09, 0.16), 0.10, 0.88)
	_add_static_box(parent, Vector3(2.4, 2.6, 2.2), Vector3(2.2, 28.0, -66.7))
	_box(parent, Vector3(3.4, 2.1, 2.2), Vector3(-7.5, 29.8, -68), Color(0.58, 0.64, 0.72), 0.86)
	_add_static_box(parent, Vector3(3.4, 2.1, 2.2), Vector3(-7.5, 29.8, -68))
	_cyl(parent, 0.05, 0.05, 13.0, Vector3(16.0, 22.8, -68.0), Color(0.12, 0.15, 0.18), 0.6, 0.5, 6)
	_add_static_cyl(parent, 0.12, 13.0, Vector3(16.0, 22.8, -68.0))

	# Wind turbines (4 original + 6 ridge expansion turbines across enlarged valley)
	var t_coords := [
		Vector2(-105, -95), Vector2(-68, -112), Vector2(95, -102), Vector2(122, -62),
		Vector2(-220, -260), Vector2(-145, -280), Vector2(-60, -290),
		Vector2(85, -275), Vector2(165, -255), Vector2(-320, -175),
	]
	for tc in t_coords:
		var ty_base := WorldFx.terrain_height(tc.x, tc.y)
		var tt := _cyl(parent, 0.65, 1.35, 36.0, Vector3(tc.x, ty_base + 18.0, tc.y), Color(0.92, 0.94, 0.96), 0.36, 0.25, 12)
		_reg(thermal_objs, tt, 20.0, "Wind Turbine")
		_add_static_cyl(parent, 1.05, 36.0, Vector3(tc.x, ty_base + 18.0, tc.y))
		_box(parent, Vector3(2.2, 1.8, 4.2), Vector3(tc.x, ty_base + 36.2, tc.y), Color(0.92, 0.94, 0.96), 0.36, 0.25)
		_add_static_box(parent, Vector3(2.2, 1.8, 4.2), Vector3(tc.x, ty_base + 36.2, tc.y))
		var hub := Node3D.new()
		hub.position = Vector3(tc.x, ty_base + 36.2, tc.y + 2.3)
		var hub_ab := AnimatableBody3D.new()
		for b in range(3):
			var arm := Node3D.new()
			arm.rotation.z = float(b) / 3.0 * TAU
			_box(arm, Vector3(0.65, 15.5, 0.22), Vector3(0, 7.8, 0), Color.WHITE, 0.32)
			hub.add_child(arm)
			var bcs := CollisionShape3D.new()
			var bsh := BoxShape3D.new(); bsh.size = Vector3(0.7, 15.5, 0.3)
			bcs.shape = bsh
			bcs.transform = Transform3D(Basis().rotated(Vector3.BACK, float(b) / 3.0 * TAU), Basis().rotated(Vector3.BACK, float(b) / 3.0 * TAU) * Vector3(0, 7.8, 0))
			hub_ab.add_child(bcs)
		hub.add_child(hub_ab)
		parent.add_child(hub)
		fx_nodes.append(hub)
		turbines.append(hub)

	# Moving service truck with wheels, cab glass, headlights & taillights
	var car := Node3D.new()
	car.position = Vector3(-85, 0.06, 2.0)
	var cb := _box(car, Vector3(4.4, 1.30, 2.05), Vector3(0, 1.05, 0), Color(0.96, 0.62, 0.04), 0.30, 0.42)
	_box(car, Vector3(2.2, 0.85, 1.84), Vector3(-0.2, 1.92, 0), Color(0.08, 0.12, 0.20), 0.08, 0.92)
	var car_ab := AnimatableBody3D.new()
	var car_cs := CollisionShape3D.new()
	var car_sh := BoxShape3D.new(); car_sh.size = Vector3(4.4, 2.05, 2.05)
	car_cs.shape = car_sh; car_cs.position = Vector3(0, 1.28, 0)
	car_ab.add_child(car_cs); car.add_child(car_ab)
	for wx in [-1.4, 1.4]:
		for wz in [-1.02, 1.02]:
			var wh_m := _cyl(car, 0.42, 0.42, 0.28, Vector3(wx, 0.42, wz), Color(0.07, 0.08, 0.09), 0.85, 0.1, 10)
			wh_m.rotation.x = PI * 0.5
	var hl := _box(car, Vector3(0.14, 0.26, 1.5), Vector3(2.22, 0.95, 0), Color(1.0, 0.98, 0.8), 0.2)
	(hl.material_override as StandardMaterial3D).emission_enabled = true
	(hl.material_override as StandardMaterial3D).emission = Color(1.0, 0.96, 0.7)
	parent.add_child(car)
	_reg(thermal_objs, cb, 48.0, "Service Vehicle")

	# Multi-species sculpted Trees (Broadleaf Oaks + Layered Conifers) + SAR Forest
	var trees := [
		Vector2(30,30), Vector2(38,26), Vector2(52,28), Vector2(62,34), Vector2(28,46), Vector2(36,54),
		Vector2(58,52), Vector2(64,46), Vector2(46,62), Vector2(32,62), Vector2(72,24), Vector2(74,42),
		Vector2(-18,-14), Vector2(-68,-28), Vector2(-74,-56), Vector2(-64,12), Vector2(20,68), Vector2(76,60),
		Vector2(-24,-92), Vector2(22,-88), Vector2(-92,38), Vector2(-88,-42),
	]
	var tree_col_body := StaticBody3D.new()
	tree_col_body.name = "TreeColliders"
	parent.add_child(tree_col_body)
	for i in range(trees.size()):
		var tc: Vector2 = trees[i]
		var h := 7.8 + float(i % 4) * 2.1
		var trk := _cyl(parent, 0.28, 0.50, h * 0.46, Vector3(tc.x, h * 0.23, tc.y), Color(0.32, 0.22, 0.15), 0.96, 0.0, 8)
		_reg(thermal_objs, trk, 14.0, "Tree Trunk")
		var tcs := CollisionShape3D.new()
		var tsh := CylinderShape3D.new(); tsh.radius = 0.44; tsh.height = h * 0.46
		tcs.shape = tsh; tcs.position = trk.position
		tree_col_body.add_child(tcs)
		if i % 2 == 0:
			# Sculpted Broadleaf Canopy (overlapping foliage globes)
			var cbase := Color(0.14 + _hash(i, 5) * 0.06, 0.34 + _hash(i, 6) * 0.10, 0.16)
			for ci in range(4):
				var sp_c := MeshInstance3D.new()
				var sph := SphereMesh.new(); sph.radius = 2.0 + float(ci == 0) * 0.55; sph.height = sph.radius * 1.65; sph.radial_segments = 10; sph.rings = 6
				sp_c.mesh = sph
				var smat := StandardMaterial3D.new(); smat.albedo_color = cbase.lightened(float(ci) * 0.04); smat.roughness = 0.88
				sp_c.material_override = smat
				var off_ang := float(ci) * 2.1
				var off_r := 0.0 if ci == 0 else 1.25
				sp_c.position = Vector3(tc.x + cos(off_ang) * off_r, h * (0.58 + float(ci % 2) * 0.14), tc.y + sin(off_ang) * off_r)
				parent.add_child(sp_c)
				_reg(thermal_objs, sp_c, 12.0, "Oak Foliage", obstacles, ci == 0, 0.1)
				var fcs := CollisionShape3D.new()
				var fsh := SphereShape3D.new(); fsh.radius = sph.radius * 0.92
				fcs.shape = fsh; fcs.position = sp_c.position
				tree_col_body.add_child(fcs)
				tree_crowns.append({"node": sp_c, "phase": float(i) * 0.7 + float(ci) * 0.4})
		else:
			# Crisp Alpine Pine (4 tapered bough tiers)
			for tier in range(4):
				var ccol := Color(0.11, 0.28 + float(tier) * 0.025, 0.15)
				var t_r := 2.7 - float(tier) * 0.55
				var t_h := h * (0.34 - float(tier) * 0.04)
				var cr := _cone(parent, t_r, t_h, Vector3(tc.x, h * (0.42 + float(tier) * 0.16), tc.y), ccol, 9)
				_reg(thermal_objs, cr, 12.0, "Pine Foliage", obstacles, tier == 0, 0.1)
				var pcs := CollisionShape3D.new()
				var psh := CylinderShape3D.new(); psh.radius = maxf(0.45, t_r * 0.72); psh.height = t_h
				pcs.shape = psh; pcs.position = cr.position
				tree_col_body.add_child(pcs)
				tree_crowns.append({"node": cr, "phase": float(i) * 0.7 + float(tier) * 0.4})

	# Rescue SUV + glowing red/blue lightbar
	var suv := _box(parent, Vector3(2.4, 2.0, 5.2), Vector3(42, 1.15, 32), Color(0.95, 0.96, 0.98), 0.30, 0.38)
	_reg(thermal_objs, suv, 25.0, "Rescue Truck", obstacles, true, 0.15)
	var hood := _box(parent, Vector3(2.25, 0.48, 1.75), Vector3(42, 1.35, 29.7), Color(0.89, 0.91, 0.93), 0.30, 0.38)
	_reg(thermal_objs, hood, 62.0, "Warm Engine")
	_box(parent, Vector3(2.45, 0.72, 3.2), Vector3(42, 1.65, 32.3), Color(0.06, 0.09, 0.16), 0.08, 0.92)
	var bar_r := _box(parent, Vector3(0.65, 0.20, 0.26), Vector3(41.55, 2.28, 31.6), Color.RED, 0.1)
	(bar_r.material_override as StandardMaterial3D).emission_enabled = true
	(bar_r.material_override as StandardMaterial3D).emission = Color(1.0, 0.1, 0.1)
	(bar_r.material_override as StandardMaterial3D).emission_energy_multiplier = 3.0
	var bar_b := _box(parent, Vector3(0.65, 0.20, 0.26), Vector3(42.45, 2.28, 31.6), Color.BLUE, 0.1)
	(bar_b.material_override as StandardMaterial3D).emission_enabled = true
	(bar_b.material_override as StandardMaterial3D).emission = Color(0.2, 0.5, 1.0)
	(bar_b.material_override as StandardMaterial3D).emission_energy_multiplier = 3.0
	fx_nodes.append(bar_r); fx_nodes.append(bar_b)

	# Waving hikers with Godot 4.3 Skeleton3D + SkeletonIK3D adapted to terrain
	var hcoords := [Vector2(47, 45), Vector2(53, 39)]
	for idx in range(hcoords.size()):
		var hc: Vector2 = hcoords[idx]
		var hy := WorldFx.terrain_height(hc.x, hc.y)
		var hik := preload("res://scripts/human_ik_builder.gd")
		var rig: Dictionary = hik.build_person(parent, Vector3(hc.x, hy, hc.y), Color(0.22, 0.74, 0.97), true)
		_reg(thermal_objs, rig["torso"], 37.0, "PERSON #" + str(idx + 1))
		_reg(thermal_objs, rig["head"], 36.5, "PERSON #" + str(idx + 1))
		_reg(thermal_objs, rig["arm_mesh"], 35.0, "PERSON #" + str(idx + 1))
		rig["base_x"] = hc.x
		rig["phase"] = float(idx) * 2.1
		hikers.append(rig)

	# Flickering Campfire + Rising Smoke Puffs
	var fire := _cone(parent, 0.65, 1.25, Vector3(49.5, 0.62, 43), Color(1.0, 0.42, 0.0), 10)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.45, 0.05)
	fmat.emission_enabled = true; fmat.emission = Color(1.0, 0.42, 0.05); fmat.emission_energy_multiplier = 3.2
	fire.material_override = fmat
	_reg(thermal_objs, fire, 145.0, "HOTSPOT / FIRE")
	var fire_light := OmniLight3D.new()
	fire_light.light_color = Color(1.0, 0.55, 0.18)
	fire_light.light_energy = 2.6; fire_light.omni_range = 18.0
	fire_light.position = Vector3(49.5, 1.8, 43)
	parent.add_child(fire_light)
	fx_nodes.append(fire_light)

	var smk_mat := StandardMaterial3D.new()
	smk_mat.albedo_color = Color(0.82, 0.85, 0.89, 0.34)
	smk_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in range(6):
		var spf := MeshInstance3D.new()
		var ssm := SphereMesh.new(); ssm.radius = 0.5; ssm.height = 1.0
		spf.mesh = ssm; spf.material_override = smk_mat
		spf.position = Vector3(49.5, 1.5 + float(i), 43)
		parent.add_child(spf)
		fx_nodes.append(spf)
		smoke_puffs.append({"node": spf, "phase": float(i) / 6.0})

	# Multi-layered drifting cumulus clouds across the 1200m sky
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.95, 0.96, 0.98, 0.72)
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.roughness = 0.98
	for i in range(28):
		var cl := Node3D.new()
		var ang := float(i) / 28.0 * TAU + _hash(i, 41) * 0.2
		var dist := 90.0 + float(i % 5) * 95.0
		cl.position = Vector3(cos(ang) * dist, 112.0 + float(i % 4) * 16.0, sin(ang) * dist)
		for p in range(5):
			var puff := MeshInstance3D.new()
			var psm := SphereMesh.new(); psm.radius = 12.0 + float(p % 3) * 4.5; psm.height = 18.0; psm.radial_segments = 16; psm.rings = 8
			puff.mesh = psm; puff.material_override = cmat
			puff.position = Vector3(float(p - 2.0) * 14.0, float(p % 2) * 3.0, float((p % 3) - 1) * 6.0)
			puff.scale = Vector3(1.5, 0.42, 1.15)
			cl.add_child(puff)
		parent.add_child(cl)
		fx_nodes.append(cl)
		clouds.append(cl)

	# 480-Star Night Skyfield surrounding enlarged 1200m world
	var star_mm := MultiMeshInstance3D.new()
	var smm := MultiMesh.new(); smm.transform_format = MultiMesh.TRANSFORM_3D
	var stmesh := BoxMesh.new(); stmesh.size = Vector3(1.8, 1.8, 1.8)
	var stmat := StandardMaterial3D.new()
	stmat.albedo_color = Color(0.95, 0.97, 1.0)
	stmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	stmesh.material = stmat; smm.mesh = stmesh; smm.instance_count = 480
	for i in range(480):
		var th := _hash(i, 71) * TAU
		var ph := _hash(i, 72) * 1.15 + 0.14
		var sr := 720.0
		smm.set_instance_transform(i, Transform3D(Basis(), Vector3(sr * cos(ph) * cos(th), sr * sin(ph), sr * cos(ph) * sin(th))))
	star_mm.multimesh = smm
	star_mm.visible = false
	parent.add_child(star_mm)

	# Low soft meadow tufts (replaces pointy cones/sticks for calm realistic grass)
	var wind_veg_mat := WorldFx.make_wind_veg_mat()
	var veg_mm := MultiMeshInstance3D.new()
	var vmm := MultiMesh.new()
	vmm.transform_format = MultiMesh.TRANSFORM_3D
	vmm.use_colors = true
	var tuft_mesh := SphereMesh.new()
	tuft_mesh.radius = 0.42; tuft_mesh.height = 0.26; tuft_mesh.radial_segments = 8; tuft_mesh.rings = 4
	tuft_mesh.material = wind_veg_mat
	vmm.mesh = tuft_mesh
	vmm.instance_count = 180
	var placed := 0
	for i in range(420):
		if placed >= 180: break
		var vx := (_hash(i, 91) - 0.5) * 195.0
		var vz := (_hash(i, 92) - 0.5) * 195.0
		# Skip roads, helipad, solar pad, substation pad, warehouse & water basin
		if absf(vx) < 9.5 or absf(vz) < 9.5: continue
		if Vector2(vx, vz).length() < 14.0: continue
		if vx > -63.0 and vx < -13.0 and vz > -66.0 and vz < -24.0: continue
		if vx > 20.0 and vx < 64.0 and vz > -60.0 and vz < -20.0: continue
		if vx > -57.0 and vx < -23.0 and vz > 23.0 and vz < 47.0: continue
		if absf(vx) < 58.0 and vz > 84.0: continue
		var sc_v := 0.85 + _hash(i, 93) * 1.15
		var vy := WorldFx.terrain_height(vx, vz) + 0.04 * sc_v
		var xf := Transform3D(Basis().scaled(Vector3(sc_v * 1.3, sc_v * 0.48, sc_v * 1.3)), Vector3(vx, vy, vz))
		vmm.set_instance_transform(placed, xf)
		vmm.set_instance_color(placed, Color(0.27 + _hash(i, 94) * 0.06, 0.36 + _hash(i, 95) * 0.07, 0.24 + _hash(i, 96) * 0.04))
		placed += 1
	vmm.visible_instance_count = placed
	veg_mm.multimesh = vmm
	veg_mm.visibility_range_end = 90.0 # LOD culling
	parent.add_child(veg_mm)
	fx_nodes.append(veg_mm)

	# Keep grass_mm node registered for API compatibility, disabled to remove artificial stick blades
	var grass_mm := MultiMeshInstance3D.new()
	var gmm := MultiMesh.new()
	gmm.transform_format = MultiMesh.TRANSFORM_3D
	gmm.instance_count = 0
	gmm.visible_instance_count = 0
	grass_mm.multimesh = gmm
	grass_mm.visible = false
	parent.add_child(grass_mm)
	fx_nodes.append(grass_mm)

	# Zoned MultiMeshInstance3D (Alpha-masked Wind Grass, Trees LOD0/1, Rocks LOD0/1, Road Signs, Alpha-masked Birds)
	var bark_pbr := WorldFx.make_bark_pbr()
	var winst := preload("res://scripts/world_instancing.gd")
	var inst_data: Dictionary = winst.build_zoned_instances(parent, fx_nodes, bark_pbr)

	# Rain Puddle reflective patches on helipad & roads (fade in smoothly with rain)
	for pp in [Vector2(-18.0, 1.5), Vector2(22.0, -1.2), Vector2(2.0, -28.0), Vector2(-42.0, 1.0), Vector2(-4.0, 4.5)]:
		var pm_i := MeshInstance3D.new()
		var cm_p := CylinderMesh.new(); cm_p.top_radius = 2.6; cm_p.bottom_radius = 2.6; cm_p.height = 0.012; cm_p.radial_segments = 14
		pm_i.mesh = cm_p
		var p_mat := StandardMaterial3D.new()
		p_mat.albedo_color = Color(0.14, 0.20, 0.28, 0.0)
		p_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		p_mat.roughness = 0.04; p_mat.metallic = 0.55
		pm_i.material_override = p_mat
		pm_i.position = Vector3(pp.x, 0.072, pp.y)
		pm_i.visible = false
		parent.add_child(pm_i)
		fx_nodes.append(pm_i)
		puddle_mats.append({"node": pm_i, "mat": p_mat})

	var zone_ctx := {
		"thermal_objs": thermal_objs, "obstacles": obstacles, "fx_nodes": fx_nodes,
		"night_lights": night_lights, "night_emissives": night_emissives,
		"anim_vehicles": anim_vehicles, "anim_people": anim_people,
	}
	WorldZones.build_urban(parent, zone_ctx)
	WorldZones.build_port(parent, zone_ctx)
	WorldZones.build_telecom_hv(parent, zone_ctx)
	WorldZones.build_farm(parent, zone_ctx)
	WorldZones.build_quarry(parent, zone_ctx)
	WorldZones.build_wildfire(parent, zone_ctx)
	WorldExpansion.build_airfield(parent, zone_ctx)
	WorldExpansion.build_downtown(parent, zone_ctx)
	WorldExpansion.build_refinery(parent, zone_ctx)
	WorldExpansion.build_logistics(parent, zone_ctx)
	WorldExpansion.build_alpine_dam(parent, zone_ctx)
	WorldExpansion.build_sports(parent, zone_ctx)
	var props_cat := preload("res://scripts/world_props_catalog.gd")
	var props_data: Dictionary = props_cat.build_all(parent, zone_ctx)

	var poi_targets := [
		{"name": "Helipad HOME", "pos": Vector3(0, 1.0, 0), "temp": 24.0},
		{"name": "Solar Fault #1", "pos": Vector3(-34.6, 1.6, -49.8), "temp": 92.0},
		{"name": "Solar Fault #2", "pos": Vector3(-48.2, 1.6, -41.6), "temp": 78.0},
		{"name": "Solar Inverter", "pos": Vector3(-19.0, 1.5, -45.0), "temp": 63.0},
		{"name": "Overheated XFMR", "pos": Vector3(34.0, 3.5, -40.0), "temp": 86.0},
		{"name": "Hot HV Bushing", "pos": Vector3(34.0, 5.8, -40.0), "temp": 98.0},
		{"name": "Exhaust Stack", "pos": Vector3(-22.0, 22.0, 35.0), "temp": 115.0},
		{"name": "Tower Crane", "pos": Vector3(0.0, 24.0, -68.0), "temp": 21.0},
		{"name": "SAR Person #1", "pos": Vector3(47.0, 1.3, 45.0), "temp": 37.0},
		{"name": "SAR Person #2", "pos": Vector3(53.0, 1.3, 39.0), "temp": 37.0},
		{"name": "SAR Campfire", "pos": Vector3(49.5, 0.8, 43.0), "temp": 145.0},
		{"name": "Wind Bearing Fault", "pos": Vector3(-105.0, 36.2, -95.0), "temp": 84.0},
		{"name": "Viaduct Bridge Pier", "pos": Vector3(0.0, 8.0, 98.0), "temp": 48.0},
		{"name": "5G Telecom Dish", "pos": Vector3(102.0, 32.0, 10.0), "temp": 91.0},
		{"name": "Wildfire Front", "pos": Vector3(102.0, 1.8, 92.0), "temp": 185.0},
		{"name": "Dry Crop Patch", "pos": Vector3(-105.0, 0.5, 92.0), "temp": 44.0},
		{"name": "Urban Roof HVAC", "pos": Vector3(-148.0, 22.8, -16.0), "temp": 58.0},
		{"name": "Port Gantry & Containers", "pos": Vector3(0.0, 14.0, 144.0), "temp": 36.0},
		{"name": "Hot HV Insulator", "pos": Vector3(78.0, 15.1, 10.0), "temp": 94.0},
		{"name": "Farm Tractor", "pos": Vector3(-105.0, 1.5, 108.0), "temp": 58.0},
		{"name": "Quarry Crusher & Truck", "pos": Vector3(0.0, 3.0, -148.0), "temp": 64.0},
		{"name": "Airfield Control Tower", "pos": Vector3(222.0, 26.0, -32.0), "temp": 26.0},
		{"name": "Downtown Skyscrapers", "pos": Vector3(-268.0, 36.0, -20.0), "temp": 58.0},
		{"name": "Refinery Gas Flare", "pos": Vector3(-220.0, 40.0, 178.0), "temp": 210.0},
		{"name": "Logistics Rail Hub", "pos": Vector3(235.0, 6.0, 225.0), "temp": 68.0},
		{"name": "Alpine Dam & Lake", "pos": Vector3(285.0, 8.0, -172.0), "temp": 52.0},
		{"name": "Sports Stadium", "pos": Vector3(-135.0, 8.0, 235.0), "temp": 37.5},
	]

	# --- 5 NEW METIER SCENARIOS ---
	# 1. Windfarm nacelle hotspot (-105, 36.2, -95)
	var wf_hot := _box(parent, Vector3(1.6, 1.4, 2.2), Vector3(-105.0, 36.2, -95.0), Color(0.92, 0.45, 0.25), 0.35)
	_reg(thermal_objs, wf_hot, 84.0, "HOT NACELLE BEARING")

	# 2. Concrete Viaduct Bridge (0, 0, +98) over animated river & lake water
	var water_mi := MeshInstance3D.new()
	var wm := PlaneMesh.new()
	wm.size = Vector2(114.0, 82.0)
	wm.subdivide_width = 24
	wm.subdivide_depth = 20
	water_mi.mesh = wm
	var water_mat := WorldFx.make_water_shader_mat()
	water_mi.material_override = water_mat
	water_mi.layers = 4
	water_mi.position = Vector3(0.0, -0.35, 128.0)
	parent.add_child(water_mi)
	_reg(thermal_objs, water_mi, 11.0, "Animated River & Lake")

	var deck := _box(parent, Vector3(54.0, 1.6, 9.4), Vector3(0.0, 9.0, 98.0), Color(0.62, 0.64, 0.67), 0.85)
	_reg(thermal_objs, deck, 32.0, "Bridge Deck", obstacles, true, 0.2)
	for gz in [93.4, 102.6]:
		_box(parent, Vector3(54.0, 0.9, 0.25), Vector3(0.0, 10.2, gz), Color(0.45, 0.48, 0.52), 0.5, 0.4)
		_add_static_box(parent, Vector3(54.0, 0.9, 0.25), Vector3(0.0, 10.2, gz))
	# Visible expansion joint crack defect on deck
	var deck_crack := _box(parent, Vector3(0.55, 0.18, 9.2), Vector3(4.5, 9.82, 98.0), Color(0.22, 0.16, 0.14), 0.95)
	_reg(thermal_objs, deck_crack, 52.0, "BRIDGE EXPANSION CRACK")
	for px in [-18.0, 0.0, 18.0]:
		var pier := _box(parent, Vector3(2.8, 10.2, 4.2), Vector3(px, 3.7, 98.0), Color(0.55, 0.57, 0.60), 0.88)
		_reg(thermal_objs, pier, 48.0 if px == 0.0 else 23.0, "CRACK / HOT PIER" if px == 0.0 else "Bridge Pier", obstacles, true, 0.2)
		if px == 0.0:
			var spall := _box(parent, Vector3(3.0, 1.5, 1.2), Vector3(0.0, 5.8, 95.8), Color(0.28, 0.18, 0.14), 0.96)
			_reg(thermal_objs, spall, 56.0, "CONCRETE SPALLING DEFECT")

	# 3. 5G Telecom Lattice Mast (+102, 0, +10)
	var t_mast := _cyl(parent, 0.8, 1.5, 40.0, Vector3(102.0, 20.0, 10.0), Color(0.75, 0.78, 0.82), 0.4, 0.6, 8)
	_reg(thermal_objs, t_mast, 24.0, "5G Telecom Tower", obstacles, true, 0.25)
	for d_ang in [0.0, 2.1, 4.2]:
		var dish := _cyl(parent, 0.9, 0.9, 0.4, Vector3(102.0 + cos(d_ang) * 1.4, 32.0, 10.0 + sin(d_ang) * 1.4), Color(0.92, 0.93, 0.95), 0.3)
		dish.rotation.z = PI * 0.5
		_reg(thermal_objs, dish, 91.0 if d_ang == 0.0 else 38.0, "HOT 5G RRU" if d_ang == 0.0 else "5G Antenna")
		_add_static_cyl(parent, 0.9, 0.4, dish.position, dish.rotation)

	# 4. Forest Wildfire Front (+102, 0, +92) + rising smoke puffs
	var w_smk_mat := StandardMaterial3D.new()
	w_smk_mat.albedo_color = Color(0.28, 0.28, 0.30, 0.42)
	w_smk_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for fi in range(4):
		var fx_p := 96.0 + float(fi) * 5.2
		var fz_p := 88.0 + float(fi % 2) * 7.0
		var wf := _cone(parent, 1.4, 3.2, Vector3(fx_p, 1.6, fz_p), Color(1.0, 0.35, 0.0), 8)
		var wfmat := StandardMaterial3D.new()
		wfmat.albedo_color = Color(1.0, 0.38, 0.02); wfmat.emission_enabled = true; wfmat.emission = Color(1.0, 0.35, 0.0); wfmat.emission_energy_multiplier = 3.5
		wf.material_override = wfmat
		_reg(thermal_objs, wf, 185.0 - float(fi) * 15.0, "WILDFIRE HOTSPOT #%d" % (fi + 1))
		var wsp := MeshInstance3D.new()
		var wsm := SphereMesh.new(); wsm.radius = 0.9 + float(fi % 2) * 0.4; wsm.height = 1.8
		wsp.mesh = wsm; wsp.material_override = w_smk_mat
		wsp.position = Vector3(fx_p, 3.8 + float(fi) * 1.4, fz_p)
		parent.add_child(wsp)
		fx_nodes.append(wsp)

	# 5. Precision Agriculture Field (-105, 0, +92)
	var agri_base := _box(parent, Vector3(40.0, 0.1, 34.0), Vector3(-105.0, 0.05, 92.0), Color(0.18, 0.45, 0.16), 0.92)
	_reg(thermal_objs, agri_base, 22.0, "Healthy Irrigated Crop")
	var agri_dry := _box(parent, Vector3(11.0, 0.14, 10.0), Vector3(-105.0, 0.08, 92.0), Color(0.62, 0.54, 0.22), 0.95)
	_reg(thermal_objs, agri_dry, 44.0, "WATER STRESS PATCH")

	# Custom Scenario Editor Container & Complete Jolt 240 Hz Collider Tree
	var col_root := StaticBody3D.new()
	col_root.name = "WorldColliders"
	var gnd_cs := CollisionShape3D.new()
	var hm_sh := HeightMapShape3D.new()
	var subdivs_c := 128
	var step_c := 1200.0 / float(subdivs_c)
	hm_sh.map_width = subdivs_c + 1
	hm_sh.map_depth = subdivs_c + 1
	var hdata := PackedFloat32Array()
	hdata.resize((subdivs_c + 1) * (subdivs_c + 1))
	for gz in range(subdivs_c + 1):
		var wz := -600.0 + float(gz) * step_c
		for gx in range(subdivs_c + 1):
			var wx := -600.0 + float(gx) * step_c
			hdata[gz * (subdivs_c + 1) + gx] = WorldFx.terrain_height(wx, wz) / step_c
	hm_sh.map_data = hdata
	gnd_cs.shape = hm_sh
	gnd_cs.scale = Vector3(step_c, step_c, step_c)
	col_root.add_child(gnd_cs)
	for ob in obstacles:
		var box: AABB = ob
		var ocs := CollisionShape3D.new()
		var osh := BoxShape3D.new()
		osh.size = box.size
		ocs.shape = osh
		ocs.position = box.position + box.size * 0.5
		col_root.add_child(ocs)
	parent.add_child(col_root)

	var custom_root := Node3D.new()
	custom_root.name = "CustomScenarioRoot"
	parent.add_child(custom_root)

	# OccluderInstance3D for major opaque buildings (software occlusion culling)
	for occ_cfg in [
		{"pos": Vector3(-40.0, 5.5, 35.0), "size": Vector3(29.0, 10.5, 19.0)},
		{"pos": Vector3(-268.0, 32.0, -20.0), "size": Vector3(24.0, 62.0, 24.0)},
		{"pos": Vector3(-232.0, 22.0, 12.0), "size": Vector3(22.0, 42.0, 22.0)},
		{"pos": Vector3(285.0, 12.0, -172.0), "size": Vector3(68.0, 22.0, 8.0)},
	]:
		var occ := OccluderInstance3D.new()
		var b_occ := BoxOccluder3D.new()
		b_occ.size = occ_cfg["size"]
		occ.occluder = b_occ
		occ.position = occ_cfg["pos"]
		parent.add_child(occ)

	# Localized ReflectionProbes for realistic metallic/wet/glass reflections (baked once, zero per-frame cost)
	var reflection_probes: Array = []
	for rp_cfg in [
		{"pos": Vector3(0.0, 12.0, 0.0), "size": Vector3(130.0, 48.0, 130.0), "int": 0.95},
		{"pos": Vector3(0.0, 10.0, 120.0), "size": Vector3(130.0, 42.0, 110.0), "int": 1.05},
	]:
		var rp := ReflectionProbe.new()
		rp.position = rp_cfg["pos"]
		rp.size = rp_cfg["size"]
		rp.intensity = float(rp_cfg["int"])
		rp.update_mode = ReflectionProbe.UPDATE_ONCE
		rp.ambient_mode = ReflectionProbe.AMBIENT_ENVIRONMENT
		rp.enable_shadows = false
		parent.add_child(rp)
		reflection_probes.append(rp)

	# Localized FogVolumes (River/Lake mist, SAR forest mist, Wildfire smoke)
	var fog_volumes: Array = []
	for fv_cfg in [
		{"pos": Vector3(0.0, 2.0, 128.0), "size": Vector3(115.0, 6.5, 85.0), "dens": 0.038, "col": Color(0.78, 0.86, 0.94)},
		{"pos": Vector3(50.0, 2.5, 42.0), "size": Vector3(44.0, 7.5, 44.0), "dens": 0.025, "col": Color(0.74, 0.80, 0.88)},
		{"pos": Vector3(102.0, 8.0, 92.0), "size": Vector3(38.0, 18.0, 34.0), "dens": 0.055, "col": Color(0.32, 0.30, 0.28)},
	]:
		var fv := FogVolume.new()
		fv.position = fv_cfg["pos"]
		fv.size = fv_cfg["size"]
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var fvm := FogMaterial.new()
		fvm.density = float(fv_cfg["dens"])
		fvm.albedo = fv_cfg["col"]
		fvm.edge_fade = 0.45
		fv.material = fvm
		parent.add_child(fv)
		fog_volumes.append(fv)

	return {
		"thermal_objs": thermal_objs, "obstacles": obstacles, "fx_nodes": fx_nodes,
		"turbines": turbines, "tree_crowns": tree_crowns, "hikers": hikers,
		"clouds": clouds, "cloud_mat": cmat, "stars": star_mm, "smoke_puffs": smoke_puffs,
		"wind_sock": wind_sock, "pad_beacons": pad_beacons, "bar_r": bar_r, "bar_b": bar_b,
		"fire": fire, "fire_light": fire_light, "car": car, "rtk_led_mat": rtk_mat,
		"nfz_pos": nfz_pos, "nfz_r": nfz_r, "poi_targets": poi_targets,
		"custom_root": custom_root, "col_root": col_root,
		"terrain_mat": terrain_mat, "wind_veg_mat": wind_veg_mat,
		"wet_mats": wet_mats, "puddle_mats": puddle_mats,
		"night_lights": night_lights, "night_emissives": night_emissives,
		"anim_vehicles": anim_vehicles, "anim_people": anim_people,
		"reflection_probes": reflection_probes,
		"fog_volumes": fog_volumes,
		"instancing": inst_data,
		"props_data": props_data,
		"water_mat": water_mat,
		"water_pos": water_mi.position,
	}

static func apply_thermal(world: Dictionary, active: bool, palette: String, emissivity: float = 0.95) -> void:
	var th_cache := {}
	for item in world["thermal_objs"]:
		var mi: MeshInstance3D = item["mesh"]
		if not active:
			mi.material_override = item["orig_mat"]
		else:
			var app_t := 20.0 + (float(item["temp"]) - 20.0) / maxf(0.5, emissivity)
			var bucket := int(round(app_t / 4.0))
			if not th_cache.has(bucket):
				var mat := StandardMaterial3D.new()
				var dd := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("DroneData")
				mat.albedo_color = dd.thermal_color(float(bucket) * 4.0, palette) if dd != null else Color.WHITE
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				th_cache[bucket] = mat
			mi.material_override = th_cache[bucket]
	for fx in world["fx_nodes"]:
		(fx as Node3D).visible = not active
	if active:
		(world["stars"] as Node3D).visible = false

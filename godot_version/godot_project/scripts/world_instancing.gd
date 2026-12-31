class_name WorldInstancing
extends RefCounted
## Zoned MultiMeshInstance3D instancing (grass, trees, rocks, signs, birds) with LOD
## + Alpha-masked textured planes animated by vertex shaders (wind grass & flapping birds).

static func _hash(i: int, s: int) -> float:
	var x := sin(float(i) * 12.9898 + float(s) * 78.233) * 43758.5453
	return x - floor(x)

static func _make_grass_alpha_tex() -> ImageTexture:
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for b in range(11):
		var bx := 10.0 + float(b) * 10.2 + (_hash(b, 11) - 0.5) * 4.0
		var bh := 72.0 + _hash(b, 12) * 48.0
		var lean := (_hash(b, 13) - 0.5) * 26.0
		var w0 := 4.2 + _hash(b, 14) * 2.2
		for y in range(sz):
			var fy := float(sz - 1 - y) / bh
			if fy < 0.0 or fy > 1.0:
				continue
			var cx := bx + lean * fy * fy
			var hw := w0 * (1.0 - fy * 0.88)
			var col_b := Color(
				clampf(0.18 + fy * 0.18, 0.0, 1.0),
				clampf(0.32 + fy * 0.30, 0.0, 1.0),
				clampf(0.14 + fy * 0.10, 0.0, 1.0),
				clampf(1.0 - smoothstep(0.75, 1.0, fy), 0.0, 1.0)
			)
			for x in range(maxi(0, int(cx - hw - 1)), mini(sz, int(cx + hw + 2))):
				var d := absf(float(x) - cx)
				if d <= hw:
					var edge_a := clampf(1.0 - smoothstep(hw * 0.55, hw, d), 0.0, 1.0)
					var prev := img.get_pixel(x, y)
					if col_b.a * edge_a > prev.a:
						img.set_pixel(x, y, Color(col_b.r, col_b.g, col_b.b, col_b.a * edge_a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_bird_feather_tex() -> ImageTexture:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(sz):
		var fy := float(y) / float(sz - 1)
		for x in range(sz):
			var fx := absf(float(x) / float(sz - 1) * 2.0 - 1.0)
			# Swept gull/hawk wing silhouette with feather-tip serrations
			var wing_le := 0.25 + fx * 0.30
			var wing_te := 0.62 + fx * 0.18 + sin(fx * 28.0) * 0.04 * smoothstep(0.55, 1.0, fx)
			var body := fx < 0.11 and fy > 0.14 and fy < 0.86
			var in_wing := fy >= wing_le and fy <= wing_te and fx <= 0.96
			if body or in_wing:
				var shade := 0.18 + (1.0 - fx) * 0.14 + (1.0 - fy) * 0.10
				var edge := 1.0
				if not body:
					edge = clampf(minf(fy - wing_le, wing_te - fy) * 14.0, 0.0, 1.0) * (1.0 - smoothstep(0.86, 0.98, fx))
				img.set_pixel(x, y, Color(shade, shade * 1.02, shade * 1.08, edge))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_crossed_grass_mesh(w: float = 0.95, h: float = 0.62) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ang in [0.0, PI * 0.33, PI * 0.67]:
		var dx := cos(ang) * w * 0.5
		var dz := sin(ang) * w * 0.5
		var p0 := Vector3(-dx, 0.0, -dz)
		var p1 := Vector3(dx, 0.0, dz)
		var p2 := Vector3(dx, h, dz)
		var p3 := Vector3(-dx, h, -dz)
		st.set_normal(Vector3(0, 1, 0))
		st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_uv(Vector2(1, 1)); st.add_vertex(p1)
		st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
		st.set_uv(Vector2(0, 1)); st.add_vertex(p0)
		st.set_uv(Vector2(1, 0)); st.add_vertex(p2)
		st.set_uv(Vector2(0, 0)); st.add_vertex(p3)
	return st.commit()

static func _make_bird_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p0 := Vector3(-0.65, 0.0, -0.32)
	var p1 := Vector3(0.65, 0.0, -0.32)
	var p2 := Vector3(0.65, 0.0, 0.32)
	var p3 := Vector3(-0.65, 0.0, 0.32)
	st.set_normal(Vector3(0, 1, 0))
	st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
	st.set_uv(Vector2(1, 0)); st.add_vertex(p1)
	st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
	st.set_uv(Vector2(0, 0)); st.add_vertex(p0)
	st.set_uv(Vector2(1, 1)); st.add_vertex(p2)
	st.set_uv(Vector2(0, 1)); st.add_vertex(p3)
	return st.commit()

static func make_grass_shader_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D tex_grass : source_color, filter_linear_mipmap;
uniform float wind_strength : hint_range(0.0, 1.5) = 0.22;

void vertex() {
	vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float tip = 1.0 - UV.y;
	float gust = sin(TIME * 2.4 + wpos.x * 0.21 + wpos.z * 0.17) + 0.45 * cos(TIME * 4.1 + wpos.x * 0.47);
	VERTEX.x += gust * wind_strength * tip * tip * 0.32;
	VERTEX.z += gust * wind_strength * tip * tip * 0.18;
}

void fragment() {
	vec4 tx = texture(tex_grass, UV);
	if (tx.a < 0.32) { discard; }
	ALBEDO = tx.rgb * COLOR.rgb * 1.45;
	ALPHA = tx.a;
	ALPHA_SCISSOR_THRESHOLD = 0.35;
	ROUGHNESS = 0.82;
	BACKLIGHT = vec3(0.18, 0.28, 0.12);
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("tex_grass", _make_grass_alpha_tex())
	return sm

static func make_bird_shader_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex_bird : source_color, filter_linear_mipmap;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.28318;
	float flap = sin(TIME * 7.8 + phase);
	float span = abs(VERTEX.x);
	VERTEX.y += flap * span * span * 0.52;
}

void fragment() {
	vec4 tx = texture(tex_bird, UV);
	if (tx.a < 0.25) { discard; }
	ALBEDO = tx.rgb;
	ALPHA = tx.a;
	ROUGHNESS = 0.72;
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("tex_bird", _make_bird_feather_tex())
	return sm

static func _zone_index(x: float, z: float) -> int:
	return (1 if x >= 0.0 else 0) + (2 if z >= 0.0 else 0)

static func build_zoned_instances(parent: Node3D, fx_nodes: Array, bark_pbr: Dictionary) -> Dictionary:
	# 1. Zoned Alpha-Masked Wind Grass (4 zones x 220 tufts, LOD 0..95m)
	var grass_mat := make_grass_shader_mat()
	var grass_mesh := _make_crossed_grass_mesh(0.95, 0.58)
	grass_mesh.surface_set_material(0, grass_mat)
	var zone_xfs: Array = [[], [], [], []]
	var zone_cols: Array = [[], [], [], []]
	for i in range(1400):
		var vx := (_hash(i, 901) - 0.5) * 260.0
		var vz := (_hash(i, 902) - 0.5) * 260.0
		if absf(vx) < 8.5 or absf(vz) < 8.5: continue
		if Vector2(vx, vz).length() < 13.0: continue
		if vx > -63.0 and vx < -13.0 and vz > -66.0 and vz < -24.0: continue
		if vx > 20.0 and vx < 64.0 and vz > -60.0 and vz < -20.0: continue
		if absf(vx) < 58.0 and vz > 84.0: continue
		var vy := WorldFx.terrain_height(vx, vz)
		if vy < 0.05 or vy > 26.0: continue
		var vn := WorldFx.veg_noise(vx, vz)
		if vn < -0.28: continue
		var zi := _zone_index(vx, vz)
		if zone_xfs[zi].size() >= 220: continue
		var sc := 0.75 + _hash(i, 903) * 0.95
		zone_xfs[zi].append(Transform3D(Basis().rotated(Vector3.UP, _hash(i, 904) * TAU).scaled(Vector3(sc, sc, sc)), Vector3(vx, vy, vz)))
		zone_cols[zi].append(Color(0.82 + vn * 0.18 + _hash(i, 905) * 0.15, 0.88 + vn * 0.14 + _hash(i, 906) * 0.16, 0.78 + _hash(i, 907) * 0.18))
	for zi in range(4):
		if zone_xfs[zi].is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = grass_mesh
		mm.instance_count = zone_xfs[zi].size()
		for j in range(zone_xfs[zi].size()):
			mm.set_instance_transform(j, zone_xfs[zi][j])
			mm.set_instance_color(j, zone_cols[zi][j])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "GrassZone_%d" % zi
		mmi.multimesh = mm
		mmi.visibility_range_end = 95.0
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)
		fx_nodes.append(mmi)

	# 2. Zoned Trees (4 zones, LOD0 0..190m + LOD1 190..420m)
	var pine_mat := StandardMaterial3D.new(); pine_mat.vertex_color_use_as_albedo = true; pine_mat.roughness = 0.86; pine_mat.metallic = 0.0
	var p_lod0 := SphereMesh.new(); p_lod0.radius = 3.2; p_lod0.height = 7.4; p_lod0.radial_segments = 12; p_lod0.rings = 8
	p_lod0.material = pine_mat
	var p_lod1 := SphereMesh.new(); p_lod1.radius = 3.2; p_lod1.height = 7.4; p_lod1.radial_segments = 6; p_lod1.rings = 3
	p_lod1.material = pine_mat
	var trk_mat := StandardMaterial3D.new(); trk_mat.albedo_texture = bark_pbr["albedo"]; trk_mat.roughness = 0.95
	WorldFx.apply_pbr_maps(trk_mat, bark_pbr, 0.85, 0.65)
	var trk_mesh := CylinderMesh.new(); trk_mesh.top_radius = 0.35; trk_mesh.bottom_radius = 0.55; trk_mesh.height = 5.0; trk_mesh.radial_segments = 8
	trk_mesh.material = trk_mat

	var tz_trk := [[], [], [], []]
	var tz_crn := [[], [], [], []]
	var tz_col := [[], [], [], []]
	for ti in range(950):
		var tx := (_hash(ti, 211) - 0.5) * 900.0
		var tz := (_hash(ti, 212) - 0.5) * 900.0
		if Vector2(tx, tz).length() < 168.0: continue
		var ty := WorldFx.terrain_height(tx, tz)
		if ty > 34.0 or ty < -0.1: continue
		var vn_t := WorldFx.veg_noise(tx * 0.5, tz * 0.5)
		if vn_t < -0.22: continue
		if absf(tz) < 18.0 or absf(tx) < 18.0: continue
		if tx > -345.0 and tx < -185.0 and tz > -110.0 and tz < 220.0: continue
		if tx > 190.0 and tx < 380.0 and tz > -70.0 and tz < 100.0: continue
		if tx > 148.0 and tx < 335.0 and tz > 160.0 and tz < 300.0: continue
		if tx > -192.0 and tx < -80.0 and tz > 184.0 and tz < 288.0: continue
		if tx > 210.0 and tx < 365.0 and tz > -300.0 and tz < -150.0: continue
		var zi := _zone_index(tx, tz)
		if tz_crn[zi].size() >= 75: continue
		var sc_t := 0.85 + _hash(ti, 213) * 0.95
		tz_trk[zi].append(Transform3D(Basis().scaled(Vector3(sc_t, sc_t, sc_t)), Vector3(tx, ty + 2.2 * sc_t, tz)))
		tz_crn[zi].append(Transform3D(Basis().scaled(Vector3(sc_t * 1.15, sc_t * 1.05, sc_t * 1.15)), Vector3(tx, ty + 7.2 * sc_t, tz)))
		tz_col[zi].append(Color(0.14 + _hash(ti, 214) * 0.06, 0.28 + _hash(ti, 215) * 0.09, 0.15 + _hash(ti, 216) * 0.04))

	var veg_col_body := StaticBody3D.new()
	veg_col_body.name = "InstancedVegColliders"
	parent.add_child(veg_col_body)
	var shared_trk_sh := CylinderShape3D.new(); shared_trk_sh.radius = 0.46; shared_trk_sh.height = 5.0
	var shared_crn_sh := SphereShape3D.new(); shared_crn_sh.radius = 3.1
	var shared_rock_sh := SphereShape3D.new(); shared_rock_sh.radius = 1.35
	var shared_sign_sh := CylinderShape3D.new(); shared_sign_sh.radius = 0.06; shared_sign_sh.height = 2.4

	for zi in range(4):
		if tz_crn[zi].is_empty(): continue
		var cnt: int = tz_crn[zi].size()
		var tmm := MultiMesh.new(); tmm.transform_format = MultiMesh.TRANSFORM_3D; tmm.mesh = trk_mesh; tmm.instance_count = cnt
		var cmm0 := MultiMesh.new(); cmm0.transform_format = MultiMesh.TRANSFORM_3D; cmm0.use_colors = true; cmm0.mesh = p_lod0; cmm0.instance_count = cnt
		var cmm1 := MultiMesh.new(); cmm1.transform_format = MultiMesh.TRANSFORM_3D; cmm1.use_colors = true; cmm1.mesh = p_lod1; cmm1.instance_count = cnt
		for j in range(cnt):
			tmm.set_instance_transform(j, tz_trk[zi][j])
			cmm0.set_instance_transform(j, tz_crn[zi][j]); cmm0.set_instance_color(j, tz_col[zi][j])
			cmm1.set_instance_transform(j, tz_crn[zi][j]); cmm1.set_instance_color(j, tz_col[zi][j])
			var trk_xf: Transform3D = tz_trk[zi][j]
			var crn_xf: Transform3D = tz_crn[zi][j]
			var crn_s := (crn_xf.basis.get_scale().x + crn_xf.basis.get_scale().y + crn_xf.basis.get_scale().z) / 3.0
			var cs_t := CollisionShape3D.new(); cs_t.shape = shared_trk_sh; cs_t.transform = trk_xf
			veg_col_body.add_child(cs_t)
			var cs_c := CollisionShape3D.new(); cs_c.shape = shared_crn_sh; cs_c.transform = Transform3D(Basis().scaled(Vector3.ONE * crn_s), crn_xf.origin)
			veg_col_body.add_child(cs_c)
		var tmmi := MultiMeshInstance3D.new(); tmmi.name = "TreeTrkZone_%d" % zi; tmmi.multimesh = tmm; tmmi.visibility_range_end = 220.0; parent.add_child(tmmi); fx_nodes.append(tmmi)
		var cmmi0 := MultiMeshInstance3D.new(); cmmi0.name = "TreeCrownLOD0_Zone_%d" % zi; cmmi0.multimesh = cmm0; cmmi0.visibility_range_end = 190.0; parent.add_child(cmmi0); fx_nodes.append(cmmi0)
		var cmmi1 := MultiMeshInstance3D.new(); cmmi1.name = "TreeCrownLOD1_Zone_%d" % zi; cmmi1.multimesh = cmm1; cmmi1.visibility_range_begin = 185.0; cmmi1.visibility_range_end = 420.0; parent.add_child(cmmi1); fx_nodes.append(cmmi1)

	# 3. Zoned Rocks (4 zones, LOD0 0..160m + LOD1 160..320m) with Normal Mapping
	var rock_pbr := WorldFx.make_noise_pbr(128, Color.WHITE, 0.24, 43, true)
	var r_mat := StandardMaterial3D.new(); r_mat.vertex_color_use_as_albedo = true; r_mat.roughness = 0.90; r_mat.metallic = 0.0
	WorldFx.apply_pbr_maps(r_mat, rock_pbr, 1.15, 0.70)
	var r_lod0 := SphereMesh.new(); r_lod0.radius = 1.6; r_lod0.height = 2.0; r_lod0.radial_segments = 10; r_lod0.rings = 6; r_lod0.material = r_mat
	var r_lod1 := SphereMesh.new(); r_lod1.radius = 1.6; r_lod1.height = 2.0; r_lod1.radial_segments = 5; r_lod1.rings = 3; r_lod1.material = r_mat
	var rz_xf := [[], [], [], []]
	var rz_col := [[], [], [], []]
	for ri in range(480):
		var rx := (_hash(ri, 311) - 0.5) * 860.0
		var rz := (_hash(ri, 312) - 0.5) * 860.0
		if Vector2(rx, rz).length() < 158.0 or absf(rx) < 16.0 or absf(rz) < 16.0: continue
		var zi := _zone_index(rx, rz)
		if rz_xf[zi].size() >= 45: continue
		var ry := WorldFx.terrain_height(rx, rz)
		var sc_r := 0.7 + _hash(ri, 313) * 2.1
		rz_xf[zi].append(Transform3D(Basis().rotated(Vector3.UP, _hash(ri, 314) * TAU).scaled(Vector3(sc_r, sc_r * 0.6, sc_r * 1.1)), Vector3(rx, ry + 0.3 * sc_r, rz)))
		var g_col := 0.36 + _hash(ri, 315) * 0.16
		rz_col[zi].append(Color(g_col, g_col * 0.98, g_col * 0.94))
	for zi in range(4):
		if rz_xf[zi].is_empty(): continue
		var cnt: int = rz_xf[zi].size()
		var rm0 := MultiMesh.new(); rm0.transform_format = MultiMesh.TRANSFORM_3D; rm0.use_colors = true; rm0.mesh = r_lod0; rm0.instance_count = cnt
		var rm1 := MultiMesh.new(); rm1.transform_format = MultiMesh.TRANSFORM_3D; rm1.use_colors = true; rm1.mesh = r_lod1; rm1.instance_count = cnt
		for j in range(cnt):
			rm0.set_instance_transform(j, rz_xf[zi][j]); rm0.set_instance_color(j, rz_col[zi][j])
			rm1.set_instance_transform(j, rz_xf[zi][j]); rm1.set_instance_color(j, rz_col[zi][j])
			var r_xf: Transform3D = rz_xf[zi][j]
			var r_s := (r_xf.basis.get_scale().x + r_xf.basis.get_scale().y + r_xf.basis.get_scale().z) / 3.0
			var cs_r := CollisionShape3D.new(); cs_r.shape = shared_rock_sh; cs_r.transform = Transform3D(Basis().scaled(Vector3.ONE * r_s), r_xf.origin)
			veg_col_body.add_child(cs_r)
		var rmi0 := MultiMeshInstance3D.new(); rmi0.name = "RocksLOD0_Zone_%d" % zi; rmi0.multimesh = rm0; rmi0.visibility_range_end = 160.0; parent.add_child(rmi0); fx_nodes.append(rmi0)
		var rmi1 := MultiMeshInstance3D.new(); rmi1.name = "RocksLOD1_Zone_%d" % zi; rmi1.multimesh = rm1; rmi1.visibility_range_begin = 155.0; rmi1.visibility_range_end = 320.0; parent.add_child(rmi1); fx_nodes.append(rmi1)

	# 4. Zoned Road & Safety Signs (MultiMeshInstance3D per zone, LOD 0..140m)
	var sign_post_mesh := CylinderMesh.new(); sign_post_mesh.top_radius = 0.04; sign_post_mesh.bottom_radius = 0.05; sign_post_mesh.height = 2.4; sign_post_mesh.radial_segments = 6
	var sp_mat := StandardMaterial3D.new(); sp_mat.albedo_color = Color(0.65, 0.68, 0.72); sp_mat.metallic = 0.75; sp_mat.roughness = 0.35
	sign_post_mesh.material = sp_mat
	var sign_face_mesh := BoxMesh.new(); sign_face_mesh.size = Vector3(0.65, 0.65, 0.05)
	var sf_mat := StandardMaterial3D.new(); sf_mat.vertex_color_use_as_albedo = true; sf_mat.roughness = 0.35; sf_mat.metallic = 0.25
	sign_face_mesh.material = sf_mat
	var sz_post := [[], [], [], []]
	var sz_face := [[], [], [], []]
	var sz_col := [[], [], [], []]
	for si in range(28):
		var along := -220.0 + float(si) * 16.5
		if absf(along) < 12.0: continue
		var sx := along if (si % 2 == 0) else 5.0
		var sz := 5.0 if (si % 2 == 0) else along
		var sy := WorldFx.terrain_height(sx, sz)
		var zi := _zone_index(sx, sz)
		var yaw_s := 0.0 if (si % 2 == 0) else PI * 0.5
		sz_post[zi].append(Transform3D(Basis(), Vector3(sx, sy + 1.2, sz)))
		sz_face[zi].append(Transform3D(Basis().rotated(Vector3.UP, yaw_s), Vector3(sx, sy + 2.25, sz)))
		sz_col[zi].append(Color(0.95, 0.78, 0.12) if si % 3 == 0 else Color(0.14, 0.52, 0.88))
	for zi in range(4):
		if sz_post[zi].is_empty(): continue
		var cnt: int = sz_post[zi].size()
		var spm := MultiMesh.new(); spm.transform_format = MultiMesh.TRANSFORM_3D; spm.mesh = sign_post_mesh; spm.instance_count = cnt
		var sfm := MultiMesh.new(); sfm.transform_format = MultiMesh.TRANSFORM_3D; sfm.use_colors = true; sfm.mesh = sign_face_mesh; sfm.instance_count = cnt
		for j in range(cnt):
			spm.set_instance_transform(j, sz_post[zi][j])
			sfm.set_instance_transform(j, sz_face[zi][j]); sfm.set_instance_color(j, sz_col[zi][j])
			var cs_s := CollisionShape3D.new(); cs_s.shape = shared_sign_sh; cs_s.transform = sz_post[zi][j]
			veg_col_body.add_child(cs_s)
		var spmi := MultiMeshInstance3D.new(); spmi.name = "SignsPostZone_%d" % zi; spmi.multimesh = spm; spmi.visibility_range_end = 140.0; parent.add_child(spmi); fx_nodes.append(spmi)
		var sfmi := MultiMeshInstance3D.new(); sfmi.name = "SignsFaceZone_%d" % zi; sfmi.multimesh = sfm; sfmi.visibility_range_end = 140.0; parent.add_child(sfmi); fx_nodes.append(sfmi)

	# 5. Alpha-masked Animated Birds (feathers shader, circling flocks)
	var bird_mat := make_bird_shader_mat()
	var bird_mesh := _make_bird_mesh()
	bird_mesh.surface_set_material(0, bird_mat)
	var bmm := MultiMesh.new()
	bmm.transform_format = MultiMesh.TRANSFORM_3D
	bmm.use_custom_data = true
	bmm.mesh = bird_mesh
	bmm.instance_count = 24
	var bird_data: Array = []
	for bi in range(24):
		var ctr := Vector3(50.0, 28.0, 40.0) if bi < 12 else Vector3(-20.0, 34.0, 120.0)
		var rad := 16.0 + _hash(bi, 701) * 24.0
		var ang := _hash(bi, 702) * TAU
		var spd := 0.25 + _hash(bi, 703) * 0.22
		bird_data.append({"center": ctr, "radius": rad, "angle": ang, "speed": spd, "y_off": (_hash(bi, 704) - 0.5) * 6.0})
		bmm.set_instance_custom_data(bi, Color(_hash(bi, 705), 0.0, 0.0, 0.0))
		bmm.set_instance_transform(bi, Transform3D(Basis(), ctr + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)))
	var bird_mmi := MultiMeshInstance3D.new()
	bird_mmi.name = "BirdsFlock"
	bird_mmi.multimesh = bmm
	bird_mmi.visibility_range_end = 260.0
	bird_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(bird_mmi)
	fx_nodes.append(bird_mmi)

	return {
		"grass_mat": grass_mat,
		"bird_mmi": bird_mmi,
		"bird_data": bird_data,
	}

static func update_birds(inst_data: Dictionary, elapsed: float) -> void:
	var bmmi: MultiMeshInstance3D = inst_data.get("bird_mmi")
	if bmmi == null or not is_instance_valid(bmmi) or not bmmi.visible:
		return
	var bmm := bmmi.multimesh
	var bdata: Array = inst_data.get("bird_data", [])
	for i in range(bdata.size()):
		var d: Dictionary = bdata[i]
		var ang: float = float(d["angle"]) + elapsed * float(d["speed"])
		var r: float = float(d["radius"])
		var c: Vector3 = d["center"]
		var p := Vector3(c.x + cos(ang) * r, c.y + float(d["y_off"]) + sin(elapsed * 1.4 + float(i)) * 1.2, c.z + sin(ang) * r)
		var b := Basis().rotated(Vector3.UP, -ang)
		bmm.set_instance_transform(i, Transform3D(b, p))

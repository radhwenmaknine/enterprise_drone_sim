class_name WorldFx
extends RefCounted
## High-Craft Procedural PBR Materials (Carbon, Facade, Grass, Soil, Gravel, Asphalt),
## FBM Mountain & River Basin Relief, Anti-Tiling Terrain Shader & Fresnel Water Shader

static func _hash(x: int, y: int, s: int) -> float:
	var v := sin(float(x) * 127.1 + float(y) * 311.7 + float(s) * 74.7) * 43758.5453123
	return v - floorf(v)

static func smoothstep_val(e0: float, e1: float, v: float) -> float:
	if absf(e1 - e0) < 1e-5:
		return 0.0
	var t := clampf((v - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static var _fnl_terrain: FastNoiseLite
static var _fnl_veg: FastNoiseLite
static var _mat_cache: Dictionary = {}

static func get_cached_mat(color: Color, rough: float = 0.75, metal: float = 0.05) -> StandardMaterial3D:
	var k := "%s_%.2f_%.2f" % [color.to_html(true), snappedf(rough, 0.05), snappedf(metal, 0.05)]
	if _mat_cache.has(k):
		return _mat_cache[k] as StandardMaterial3D
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_mat_cache[k] = m
	return m

static func tex_from_img_compressed(img: Image, has_mipmaps: bool = true) -> ImageTexture:
	if has_mipmaps and not img.has_mipmaps():
		img.generate_mipmaps()
	if img.get_width() >= 4 and img.get_height() >= 4 and (img.get_width() % 4 == 0) and (img.get_height() % 4 == 0):
		img.compress(Image.COMPRESS_S3TC)
	return ImageTexture.create_from_image(img)

static func _ensure_noise() -> FastNoiseLite:
	if _fnl_terrain == null:
		_fnl_terrain = FastNoiseLite.new()
		_fnl_terrain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_fnl_terrain.fractal_type = FastNoiseLite.FRACTAL_FBM
		_fnl_terrain.fractal_octaves = 4
		_fnl_terrain.fractal_lacunarity = 2.05
		_fnl_terrain.fractal_gain = 0.48
		_fnl_terrain.frequency = 0.0085
		_fnl_terrain.seed = 42
	return _fnl_terrain

static func veg_noise(x: float, z: float) -> float:
	if _fnl_veg == null:
		_fnl_veg = FastNoiseLite.new()
		_fnl_veg.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_fnl_veg.fractal_type = FastNoiseLite.FRACTAL_FBM
		_fnl_veg.fractal_octaves = 3
		_fnl_veg.frequency = 0.028
		_fnl_veg.seed = 137
	return _fnl_veg.get_noise_2d(x, z)

static func _fbm2(x: float, z: float) -> float:
	return _ensure_noise().get_noise_2d(x, z) * 1.15

static func terrain_height(x: float, z: float) -> float:
	# Keep central mission/road zones cleanly level (y = 0)
	var r := Vector2(x, z).length()
	# River & Lake basin south of z=84
	if absf(x) < 58.0 and z > 86.0 and z < 172.0:
		var bx := smoothstep_val(58.0, 44.0, absf(x))
		var bz := smoothstep_val(86.0, 93.0, z) * smoothstep_val(172.0, 160.0, z)
		if z < 126.0 or (absf(x) < 34.0 and z >= 132.0):
			return -1.55 * bx * bz
	# Second scenic Alpine Lake basin in NE valley (+285, -225)
	var al_d := Vector2((x - 285.0) / 56.0, (z + 225.0) / 48.0).length()
	if al_d < 1.15:
		return -1.85 * smoothstep_val(1.15, 0.65, al_d)
	# Keep expanded landmark zone pads cleanly level (Downtown, Airfield, Refinery, Logistics, Sports)
	if (x > -340.0 and x < -190.0 and z > -105.0 and z < 65.0): return 0.0 # Downtown
	if (x > 195.0 and x < 375.0 and z > -65.0 and z < 95.0): return 0.0 # Airfield
	if (x > -335.0 and x < -180.0 and z > 82.0 and z < 215.0): return 0.0 # Refinery
	if (x > 152.0 and x < 330.0 and z > 165.0 and z < 295.0): return 0.0 # Logistics Rail Hub
	if (x > -188.0 and x < -84.0 and z > 188.0 and z < 282.0): return 0.0 # Sports Stadium
	if (x > -230.0 and x < -170.0 and z > -175.0 and z < -115.0): return 0.0 # Radar Dome
	# Keep main extended highway corridors flat
	if absf(z) < 16.0 and absf(x) < 420.0: return 0.0
	if absf(x) < 16.0 and z > -320.0 and z < 290.0: return 0.0
	if r <= 165.0:
		return 0.0
	# Gentle rolling hills (165..340m) rising into dramatic alpine mountain ring (340..600m)
	var foot_b := smoothstep_val(165.0, 290.0, r)
	var peak_b := smoothstep_val(340.0, 560.0, r)
	var ridge := absf(_fbm2(x, z))
	var meadow_h := (0.45 + 0.55 * sin(x * 0.012) * cos(z * 0.014)) * 11.5 * foot_b
	var alpine_h := (0.55 + ridge * 1.15 + maxf(0.0, sin(x * 0.009 - z * 0.011)) * 0.45) * 62.0 * peak_b
	# Damp gently around the alpine dam wall corridor
	var dam_damp := smoothstep_val(35.0, 110.0, Vector2(x - 285.0, z + 225.0).length())
	return maxf(0.0, (meadow_h + alpine_h) * dam_damp)

static func _ao_from_hmap(hmap: Array[float], size: int, strength: float = 1.0) -> Image:
	var ao := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		for x in range(size):
			var c := hmap[y * size + x]
			var ym := (y - 1 + size) % size
			var yp := (y + 1) % size
			var xm := (x - 1 + size) % size
			var xp := (x + 1) % size
			var avg := (hmap[ym * size + x] + hmap[yp * size + x] + hmap[y * size + xm] + hmap[y * size + xp]) * 0.25
			var cavity := clampf(1.0 - maxf(0.0, avg - c) * 3.5 * strength, 0.25, 1.0)
			var v := clampf(cavity * (0.75 + c * 0.25), 0.20, 1.0)
			ao.set_pixel(x, y, Color(v, v, v))
	return ao

static func make_noise_pbr(size: int, base: Color, grain: float, seed_v: int, grime: bool = false, metal_base: float = 0.0) -> Dictionary:
	var alb := Image.create(size, size, false, Image.FORMAT_RGB8)
	var rgh := Image.create(size, size, false, Image.FORMAT_RGB8)
	var met := Image.create(size, size, false, Image.FORMAT_RGB8)
	var hmap: Array[float] = []
	hmap.resize(size * size)
	for y in range(size):
		for x in range(size):
			var n1 := (_hash(x, y, seed_v) - 0.5) * grain
			var n2 := (_hash(x / 2, y / 2, seed_v + 17) - 0.5) * grain * 0.75
			var mac := sin(float(x) * 0.09 + float(seed_v)) * cos(float(y) * 0.09) * grain * 0.45
			var dirt := 0.0
			if grime:
				dirt = clampf(sin(float(x) * 0.065) * cos(float(y) * 0.082) - 0.22, 0.0, 0.75) * 0.19
			var h_v := clampf(0.5 + n1 * 1.1 + n2 * 0.9 + mac - dirt, 0.0, 1.0)
			hmap[y * size + x] = h_v
			var col := Color(
				clampf(base.r + n1 + n2 * 0.6 + mac - dirt * 0.85, 0.03, 0.96),
				clampf(base.g + n1 + n2 * 0.6 + mac - dirt * 0.90, 0.03, 0.96),
				clampf(base.b + n1 * 0.8 + n2 * 0.5 + mac * 0.75 - dirt * 0.95, 0.03, 0.96)
			)
			alb.set_pixel(x, y, col)
			var rv := clampf(0.78 - n1 * 0.7 + dirt * 0.55, 0.22, 0.98)
			rgh.set_pixel(x, y, Color(rv, rv, rv))
			var mv := clampf(metal_base + n1 * 0.15 - dirt * 0.2, 0.0, 1.0)
			met.set_pixel(x, y, Color(mv, mv, mv))
	var nrm := _height_to_normal(hmap, size, 3.0)
	var ao := _ao_from_hmap(hmap, size, 1.0)
	return {
		"albedo": tex_from_img_compressed(alb),
		"normal": tex_from_img_compressed(nrm),
		"rough": tex_from_img_compressed(rgh),
		"ao": tex_from_img_compressed(ao),
		"metallic": tex_from_img_compressed(met),
	}

static func make_carbon_pbr(tint: Color) -> Dictionary:
	var sz := 64
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var rgh := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var met := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var hmap: Array[float] = []
	hmap.resize(sz * sz)
	for y in range(sz):
		for x in range(sz):
			var w := ((x / 2 + y / 2) % 2)
			var f := 0.06 if w == 0 else -0.05
			var micro := sin(float((x + y) % 4) * PI * 0.5) * 0.03
			hmap[y * sz + x] = 0.5 + f * 3.0 + micro * 2.0
			alb.set_pixel(x, y, Color(clampf(tint.r + f, 0.04, 0.92), clampf(tint.g + f, 0.04, 0.92), clampf(tint.b + f, 0.04, 0.94)))
			var rv := 0.24 if w == 0 else 0.42
			rgh.set_pixel(x, y, Color(rv, rv, rv))
			var mv := 0.52 if w == 0 else 0.34
			met.set_pixel(x, y, Color(mv, mv, mv))
	var nrm := _height_to_normal(hmap, sz, 2.0)
	var ao := _ao_from_hmap(hmap, sz, 0.9)
	return {
		"albedo": tex_from_img_compressed(alb),
		"normal": tex_from_img_compressed(nrm),
		"rough": tex_from_img_compressed(rgh),
		"ao": tex_from_img_compressed(ao),
		"metallic": tex_from_img_compressed(met),
	}

static func make_corrugated_pbr(base_col: Color) -> Dictionary:
	var sz := 64
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var rgh := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var met := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var hmap: Array[float] = []
	hmap.resize(sz * sz)
	for y in range(sz):
		for x in range(sz):
			var rib := sin(float(x) * 0.78) * 0.5 + 0.5
			var wear := (_hash(x, y, 61) - 0.5) * 0.06
			var shade := (rib - 0.5) * 0.14 + wear
			hmap[y * sz + x] = clampf(0.5 + (rib - 0.5) * 0.7 + wear, 0.0, 1.0)
			alb.set_pixel(x, y, Color(clampf(base_col.r + shade, 0.04, 0.96), clampf(base_col.g + shade, 0.04, 0.96), clampf(base_col.b + shade, 0.04, 0.96)))
			var rv := clampf(0.45 + (1.0 - rib) * 0.28 + wear, 0.2, 0.9)
			rgh.set_pixel(x, y, Color(rv, rv, rv))
			var mv := clampf(0.55 + rib * 0.25, 0.2, 0.9)
			met.set_pixel(x, y, Color(mv, mv, mv))
	var nrm := _height_to_normal(hmap, sz, 2.8)
	var ao := _ao_from_hmap(hmap, sz, 1.1)
	return {
		"albedo": tex_from_img_compressed(alb),
		"normal": tex_from_img_compressed(nrm),
		"rough": tex_from_img_compressed(rgh),
		"ao": tex_from_img_compressed(ao),
		"metallic": tex_from_img_compressed(met),
	}

static func make_bark_pbr() -> Dictionary:
	var sz := 64
	var alb := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	var hmap: Array[float] = []
	hmap.resize(sz * sz)
	for y in range(sz):
		for x in range(sz):
			var furrow := sin(float(x) * 0.9 + sin(float(y) * 0.15) * 1.4) * 0.5 + 0.5
			var n := (_hash(x, y, 73) - 0.5) * 0.10
			hmap[y * sz + x] = clampf(furrow * 0.8 + n, 0.0, 1.0)
			var base := Color(0.29, 0.20, 0.14)
			var d := (furrow - 0.5) * 0.12 + n * 0.7
			alb.set_pixel(x, y, Color(clampf(base.r + d, 0.08, 0.55), clampf(base.g + d * 0.8, 0.06, 0.44), clampf(base.b + d * 0.6, 0.04, 0.34)))
	var nrm := _height_to_normal(hmap, sz, 3.2)
	alb.generate_mipmaps(); nrm.generate_mipmaps()
	return {"albedo": ImageTexture.create_from_image(alb), "normal": ImageTexture.create_from_image(nrm)}

static func make_runway_tex() -> ImageTexture:
	var w := 256; var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		for x in range(w):
			var g := (_hash(x, y, 81) - 0.5) * 0.04
			var c := Color(0.16 + g, 0.17 + g, 0.20 + g)
			if y <= 3 or y >= h - 4:
				c = Color(0.92, 0.93, 0.95) # side edge lines
			elif y >= 30 and y <= 33 and (x % 28) < 16 and x > 20 and x < w - 20:
				c = Color(0.94, 0.95, 0.96) # centerline dashes
			elif ((x >= 8 and x <= 20) or (x >= w - 21 and x <= w - 9)) and (y % 8) < 4 and y > 6 and y < h - 6:
				c = Color(0.94, 0.95, 0.96) # threshold piano keys
			elif x > 38 and x < w - 38 and (y == 22 or y == 41):
				c = c.darkened(0.15) # touchdown tire tracks
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func make_pitch_tex() -> ImageTexture:
	var w := 256; var h := 160
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for y in range(h):
		for x in range(w):
			var stripe := ((x / 16) % 2)
			var c := Color(0.16, 0.48, 0.18) if stripe == 0 else Color(0.20, 0.55, 0.21)
			var dx := float(x) - float(w) * 0.5
			var dy := float(y) - float(h) * 0.5
			var d_ctr := sqrt(dx * dx + dy * dy)
			if x <= 3 or x >= w - 4 or y <= 3 or y >= h - 4:
				c = Color(0.95, 0.97, 0.95)
			elif absf(dx) < 1.5 or absf(d_ctr - 22.0) < 1.5:
				c = Color(0.95, 0.97, 0.95)
			elif ((x < 34 or x > w - 35) and absf(dy) < 38.0 and (absf(absf(dy) - 38.0) < 1.5 or x == 33 or x == w - 34)):
				c = Color(0.95, 0.97, 0.95)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func make_facade_tex(wall_col: Color, glass_col: Color) -> ImageTexture:
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGB8)
	for y in range(sz):
		for x in range(sz):
			var cx := x % 16
			var cy := y % 20
			var c := wall_col
			if cy >= 4 and cy <= 15 and cx >= 2 and cx <= 13:
				# Multi-tone subtle glass window reflection gradient + mullion
				var shade := float(cy - 4) / 11.0 * 0.14
				c = Color(clampf(glass_col.r + shade, 0.04, 0.9), clampf(glass_col.g + shade * 1.1, 0.05, 0.95), clampf(glass_col.b + shade * 1.3, 0.08, 0.98))
				if cx == 7:
					c = wall_col.darkened(0.25)
			else:
				c = wall_col.darkened((_hash(x, y, 45) - 0.5) * 0.08)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _height_to_normal(hmap: Array[float], size: int, strength: float) -> Image:
	var nrm := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in range(size):
		var ym := (y - 1 + size) % size
		var yp := (y + 1) % size
		for x in range(size):
			var xm := (x - 1 + size) % size
			var xp := (x + 1) % size
			var dx := (hmap[y * size + xp] - hmap[y * size + xm]) * strength
			var dy := (hmap[yp * size + x] - hmap[ym * size + x]) * strength
			var nv := Vector3(-dx, -dy, 1.0).normalized() * 0.5 + Vector3(0.5, 0.5, 0.5)
			nrm.set_pixel(x, y, Color(nv.x, nv.y, nv.z))
	return nrm

static func apply_pbr_maps(mat: StandardMaterial3D, pbr: Dictionary, norm_scale: float = 0.85, ao_strength: float = 0.65) -> void:
	if pbr.has("normal"):
		mat.normal_enabled = true
		mat.normal_texture = pbr["normal"]
		mat.normal_scale = norm_scale
	if pbr.has("rough"):
		mat.roughness_texture = pbr["rough"]
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if pbr.has("ao"):
		mat.ao_enabled = true
		mat.ao_texture = pbr["ao"]
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.ao_light_affect = ao_strength
	if pbr.has("metallic"):
		mat.metallic_texture = pbr["metallic"]
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED

static func build_terrain_mesh(size_m: float = 560.0, subdivs: int = 96) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := size_m * 0.5
	var step := size_m / float(subdivs)
	var verts: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	verts.resize((subdivs + 1) * (subdivs + 1))
	uvs.resize((subdivs + 1) * (subdivs + 1))
	for gz in range(subdivs + 1):
		var wz := -half + float(gz) * step
		for gx in range(subdivs + 1):
			var wx := -half + float(gx) * step
			var idx := gz * (subdivs + 1) + gx
			verts[idx] = Vector3(wx, terrain_height(wx, wz), wz)
			uvs[idx] = Vector2(float(gx) / float(subdivs), float(gz) / float(subdivs))
	for gz in range(subdivs):
		for gx in range(subdivs):
			var i0 := gz * (subdivs + 1) + gx
			var i1 := i0 + 1
			var i2 := (gz + 1) * (subdivs + 1) + gx
			var i3 := i2 + 1
			st.set_uv(uvs[i0]); st.add_vertex(verts[i0])
			st.set_uv(uvs[i1]); st.add_vertex(verts[i1])
			st.set_uv(uvs[i3]); st.add_vertex(verts[i3])
			st.set_uv(uvs[i0]); st.add_vertex(verts[i0])
			st.set_uv(uvs[i3]); st.add_vertex(verts[i3])
			st.set_uv(uvs[i2]); st.add_vertex(verts[i2])
	st.generate_normals()
	return st.commit()

static func make_terrain_shader_mat(grass_pbr: Dictionary, dirt_pbr: Dictionary, gravel_pbr: Dictionary, asphalt_pbr: Dictionary) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
uniform sampler2D tex_grass : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D norm_grass : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ao_grass : filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_grass : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_gravel : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_asphalt : source_color, filter_linear_mipmap, repeat_enable;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Dual-scale anti-tiling sample (micro + macro detail)
	vec2 uv_hi = wpos.xz * 0.11;
	vec2 uv_lo = wpos.xz * 0.023 + vec2(0.37, 0.71);
	vec3 c_grass = mix(texture(tex_grass, uv_hi).rgb, texture(tex_grass, uv_lo).rgb, 0.42);
	float meadow_hue = sin(wpos.x * 0.031) * cos(wpos.z * 0.029);
	c_grass *= mix(vec3(0.92, 0.98, 0.88), vec3(1.06, 1.02, 0.90), meadow_hue * 0.5 + 0.5);

	vec3 c_dirt = mix(texture(tex_dirt, uv_hi * 1.15).rgb, texture(tex_dirt, uv_lo * 1.2).rgb, 0.38);
	vec3 c_gravel = mix(texture(tex_gravel, uv_hi * 1.4).rgb, texture(tex_gravel, uv_lo * 1.5).rgb, 0.40);
	vec3 c_asph = texture(tex_asphalt, uv_hi * 1.6).rgb;

	float slope_jit = sin(wpos.x * 0.14) * cos(wpos.z * 0.13) * 0.055 + sin((wpos.x + wpos.z) * 0.29) * 0.028;
	float ny_j = wnrm.y + slope_jit;
	float dirt_slope = smoothstep(0.91, 0.78, ny_j);
	float dirt_w = clamp(dirt_slope + smoothstep(0.15, 0.72, sin(wpos.x * 0.041) * cos(wpos.z * 0.047) * 0.5 + 0.25) * 0.35, 0.0, 1.0);
	float agri_d = clamp(1.0 - length(wpos.xz - vec2(-105.0, 92.0)) / 36.0, 0.0, 1.0);
	float river_bank = smoothstep(-0.04, -0.85, wpos.y);
	float hill_rock = smoothstep(0.76, 0.58, ny_j) + smoothstep(18.0, 36.0, wpos.y) * 0.65;
	float gravel_w = clamp(river_bank * 0.88 + hill_rock, 0.0, 1.0);
	float road_prox = clamp(max(1.0 - abs(wpos.z) / 8.5, 1.0 - abs(wpos.x) / 8.5), 0.0, 1.0) * 0.38;
	float snow_noise = sin(wpos.x * 0.045) * cos(wpos.z * 0.048) * 5.0;
	float snow_w = smoothstep(42.0, 56.0, wpos.y + snow_noise) * smoothstep(0.62, 0.88, wnrm.y);

	vec3 col = mix(c_grass, c_dirt, clamp(dirt_w * 0.78 + agri_d * 0.55, 0.0, 0.90));
	col = mix(col, c_gravel, clamp(gravel_w, 0.0, 0.94));
	col = mix(col, c_asph, road_prox);
	col = mix(col, vec3(0.92, 0.95, 0.99), snow_w);

	// Wet shoreline darkening + rain wetness & glossy puddles
	float shore_wet = smoothstep(-0.15, -0.55, wpos.y);
	float puddle_n = sin(wpos.x * 0.27) * cos(wpos.z * 0.23) + 0.45 * sin((wpos.x - wpos.z) * 0.41);
	float puddle = wetness * smoothstep(0.55, 0.92, puddle_n) * smoothstep(0.92, 0.99, wnrm.y) * (1.0 - snow_w);
	float total_wet = max(wetness, shore_wet * 0.85);
	col *= mix(1.0, 0.65, total_wet * 0.60 + puddle * 0.35);

	ALBEDO = col;
	vec3 n_hi = texture(norm_grass, uv_hi).rgb;
	vec3 n_lo = texture(norm_grass, uv_lo).rgb;
	NORMAL_MAP = normalize(mix(n_hi, n_lo, 0.35) * 2.0 - 1.0) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = mix(0.95, 0.14, puddle);
	float r_tex = texture(rough_grass, uv_hi).r;
	float base_r = mix(mix(0.84, 0.94, r_tex), 0.72, snow_w);
	ROUGHNESS = mix(mix(base_r, 0.24, total_wet), 0.04, puddle);
	SPECULAR = mix(0.35, 0.96, puddle);
	METALLIC = mix(0.0, 0.14, puddle);
	AO = mix(texture(ao_grass, uv_hi).r, 1.0, snow_w * 0.6);
	AO_LIGHT_AFFECT = 0.65;
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("tex_grass", grass_pbr["albedo"])
	sm.set_shader_parameter("norm_grass", grass_pbr["normal"])
	sm.set_shader_parameter("ao_grass", grass_pbr["ao"])
	sm.set_shader_parameter("rough_grass", grass_pbr["rough"])
	sm.set_shader_parameter("tex_dirt", dirt_pbr["albedo"])
	sm.set_shader_parameter("tex_gravel", gravel_pbr["albedo"])
	sm.set_shader_parameter("tex_asphalt", asphalt_pbr["albedo"])
	sm.set_shader_parameter("wetness", 0.0)
	return sm

static func make_water_shader_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back;
uniform float wave_spd = 1.15;
uniform sampler2D planar_refl_tex : source_color, filter_linear;
uniform float use_planar_refl : hint_range(0.0, 1.0) = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(wpos.x * 0.45 + TIME * 1.5) * 0.045 + cos(wpos.z * 0.58 - TIME * 1.2) * 0.04;
}

void fragment() {
	float t = TIME * wave_spd;
	float dx = cos(wpos.x * 1.5 + t * 1.8) * 0.10 + cos((wpos.x + wpos.z) * 3.1 - t * 2.4) * 0.06 + cos(wpos.x * 6.5 + t * 3.2) * 0.025;
	float dz = sin(wpos.z * 1.7 - t * 1.6) * 0.10 + sin((wpos.x - wpos.z) * 2.8 + t * 2.1) * 0.06 + sin(wpos.z * 6.2 - t * 3.0) * 0.025;
	NORMAL = normalize(vec3(-dx, 1.0, -dz));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2);
	float edge_foam = smoothstep(50.0, 56.5, abs(wpos.x)) * (0.4 + 0.6 * sin(wpos.z * 2.2 + t * 2.5));
	vec3 deep = vec3(0.03, 0.18, 0.30);
	vec3 shallow = vec3(0.08, 0.34, 0.42);
	vec3 sky_refl = vec3(0.46, 0.72, 0.92);
	if (use_planar_refl > 0.5) {
		vec2 ruv = clamp(vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + vec2(dx, dz) * 0.045, vec2(0.002), vec2(0.998));
		vec3 p_col = texture(planar_refl_tex, ruv).rgb;
		sky_refl = mix(sky_refl, p_col, use_planar_refl * 0.85);
	}
	vec3 base_w = mix(deep, shallow, clamp(edge_foam * 0.55 + fres * 0.2, 0.0, 1.0));
	ALBEDO = mix(base_w, sky_refl, fres * 0.78) + vec3(0.65, 0.72, 0.75) * max(0.0, edge_foam - 0.55);
	ROUGHNESS = 0.045;
	METALLIC = 0.42;
	SPECULAR = 0.98;
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	return sm

static func make_wind_veg_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode cull_disabled;
uniform float wind_strength = 0.25;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 2.3 + wpos.x * 0.45 + wpos.z * 0.37) * 0.15 * wind_strength * max(0.0, VERTEX.y + 0.35);
	VERTEX.x += sway;
	VERTEX.z += sway * 0.6;
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2));
	ROUGHNESS = 0.92;
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("wind_strength", 0.35)
	return sm

static func make_volumetric_sky_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type sky;
uniform vec3 sky_top_col : source_color = vec3(0.22, 0.46, 0.86);
uniform vec3 sky_horizon_col : source_color = vec3(0.68, 0.82, 0.94);
uniform vec3 ground_col : source_color = vec3(0.18, 0.22, 0.18);
uniform vec3 cloud_tint : source_color = vec3(0.96, 0.97, 1.0);
uniform vec2 wind_offset = vec2(0.0);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.44;
uniform int raymarch_steps = 12;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm_cloud(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = p * 2.03 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 rd = normalize(EYEDIR);
	float up_f = clamp(rd.y, 0.0, 1.0);
	vec3 col = mix(sky_horizon_col, sky_top_col, pow(up_f, 0.55));
	if (rd.y < 0.0) {
		col = mix(sky_horizon_col, ground_col, clamp(-rd.y * 4.0, 0.0, 1.0));
	}

	// Atmospheric Mie scattering & solar disc linked to LIGHT0_DIRECTION
	vec3 sun_d = normalize(LIGHT0_DIRECTION);
	float sun_dot = max(dot(rd, sun_d), 0.0);
	col += LIGHT0_COLOR * (pow(sun_dot, 8.0) * 0.22 + pow(sun_dot, 96.0) * 0.55 + smoothstep(0.9993, 0.99985, sun_dot) * 2.4);

	// Limited-cost raymarched volumetric clouds
	if (raymarch_steps > 0 && rd.y > 0.015) {
		float trans = 1.0;
		vec3 c_acc = vec3(0.0);
		float t_min = 0.16 / rd.y;
		float t_max = 0.34 / rd.y;
		float dt = (t_max - t_min) / float(raymarch_steps);
		float fade_h = smoothstep(0.015, 0.16, rd.y);
		for (int s = 0; s < 16; s++) {
			if (s >= raymarch_steps || trans < 0.05) { break; }
			float t = t_min + (float(s) + 0.5) * dt;
			vec3 p = rd * t;
			float n = fbm_cloud(p.xz * 1.15 + wind_offset + vec2(float(s) * 0.04));
			float dens = smoothstep(1.0 - cloud_coverage, 1.0, n) * 0.28 * fade_h;
			if (dens > 0.002) {
				float sun_lit = 0.65 + 0.35 * pow(sun_dot, 3.0);
				vec3 sample_col = cloud_tint * mix(vec3(0.72, 0.78, 0.86), LIGHT0_COLOR * 1.15, sun_lit);
				float step_a = 1.0 - exp(-dens * 1.8);
				c_acc += trans * sample_col * step_a;
				trans *= (1.0 - step_a);
			}
		}
		col = col * trans + c_acc;
	}
	COLOR = col;
}"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	return sm

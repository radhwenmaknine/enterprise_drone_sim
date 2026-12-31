class_name DroneBuilder
extends RefCounted
## High-craft photorealistic 3D procedural DJI Enterprise aircraft builder (100% offline):
## - Aerodynamic teardrop Mavic 3/3E/3T hulls & rugged chamfered Matrice 30T/350 RTK airframes
## - Clearcoat 2x2 woven carbon PBR, brushed titanium, copper motor windings & AR-coated optical glass
## - Machined folding arm knuckles, quick-release twisted airfoil blades & radial motion-blur prop discs
## - Dampened 3-axis U-yoke gimbal turrets with Wide/Tele/Germanium-IR/LRF lenses & heatsink fins
## - Dual hot-swap battery packs w/ pull handles & glowing charge LEDs, RTK radomes & LiDAR L2 puck

static var _prop_blur_cache: Dictionary = {}

static func _get_prop_blur_tex(tip_col: Color) -> ImageTexture:
	var ck := tip_col.to_html()
	if _prop_blur_cache.has(ck):
		return _prop_blur_cache[ck] as ImageTexture
	# Smooth anti-aliased radial motion-blur disc texture w/ swept arcs & soft safety tip ring
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var ctr := Vector2(float(sz) * 0.5, float(sz) * 0.5)
	var max_r := float(sz) * 0.49
	for y in range(sz):
		for x in range(sz):
			var dx := float(x) - ctr.x
			var dy := float(y) - ctr.y
			var r := sqrt(dx * dx + dy * dy) / max_r
			if r > 1.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var ang := atan2(dy, dx)
			var streak := pow(maxf(0.0, cos(ang * 2.0) * 0.5 + 0.5), 1.8)
			var body_a := (0.04 + streak * 0.24) * smoothstep(0.06, 0.28, r) * (1.0 - smoothstep(0.90, 0.99, r))
			var col := Color(0.08, 0.11, 0.15, body_a)
			# Soft anti-aliased outer enterprise safety tip ring
			var ring_dist := absf(r - 0.915)
			if ring_dist < 0.048:
				var ring_f := cos((ring_dist / 0.048) * PI * 0.5)
				var ring_a := (0.28 + streak * 0.42) * ring_f * ring_f
				col = Color(tip_col.r, tip_col.g, tip_col.b, ring_a)
			elif r < 0.15:
				col = Color(0.06, 0.08, 0.11, 0.34 * (1.0 - r / 0.15))
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_prop_blur_cache[ck] = tex
	return tex

static func _box(size: Vector3, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	return mi

static func _cyl(r_top: float, r_bot: float, h: float, mat: Material, pos: Vector3 = Vector3.ZERO, segs: int = 12, rot: Vector3 = Vector3.ZERO, vis_end: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = clampi(segs, 6, 16)
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	return mi

static func _sphere(r: float, mat: Material, pos: Vector3 = Vector3.ZERO, scale_v: Vector3 = Vector3.ONE, segs: int = 12, vis_end: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = clampi(segs, 6, 16)
	sm.rings = maxi(5, int(sm.radial_segments / 2))
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale_v
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	return mi

static func _capsule(r: float, h: float, mat: Material, pos: Vector3 = Vector3.ZERO, scale_v: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO, vis_end: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	cm.radial_segments = 14
	cm.rings = 5
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.scale = scale_v
	mi.rotation = rot
	if vis_end > 0.0:
		mi.visibility_range_end = vis_end
	return mi

static func _std_mat(color: Color, rough: float = 0.36, metal: float = 0.45, _clearcoat: float = 0.0) -> StandardMaterial3D:
	# Keep standard GGX PBR without expensive extra clearcoat BRDF lobe so LOW preset stays 180+ FPS on iGPU
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m

static func _emissive_mat(color: Color, energy: float = 2.4) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.15
	return m

static func _get_contact_shadow_tex() -> ImageTexture:
	if _prop_blur_cache.has("_shadow"):
		return _prop_blur_cache["_shadow"] as ImageTexture
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var ctr := Vector2(float(sz) * 0.5, float(sz) * 0.5)
	for y in range(sz):
		for x in range(sz):
			var d := Vector2(float(x) - ctr.x, float(y) - ctr.y).length() / (float(sz) * 0.48)
			var a := clampf(1.0 - smoothstep(0.10, 1.0, d), 0.0, 1.0)
			img.set_pixel(x, y, Color(0.02, 0.03, 0.04, a * a * 0.58))
	var tex := ImageTexture.create_from_image(img)
	_prop_blur_cache["_shadow"] = tex
	return tex

static func _add_sensor_eye(parent: Node3D, pos: Vector3, rot: Vector3, housing_mat: Material, glass_mat: Material, r: float = 0.022) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation = rot
	g.add_child(_cyl(r * 1.24, r * 1.32, 0.022, housing_mat, Vector3.ZERO, 10, Vector3(PI * 0.5, 0, 0), 45.0))
	g.add_child(_sphere(r, glass_mat, Vector3(0, 0, -0.008), Vector3(1, 1, 0.55), 10, 45.0))
	parent.add_child(g)

static func build(spec: Dictionary) -> Dictionary:
	var root := Node3D.new()
	var tilt := Node3D.new()
	var body := Node3D.new()
	root.add_child(tilt)
	tilt.add_child(body)

	var wfx := preload("res://scripts/world_fx.gd")
	var cb := wfx.make_carbon_pbr(spec["body_color"])
	var body_mat := _std_mat(Color.WHITE, 0.30, 0.45)
	body_mat.albedo_texture = cb["albedo"]
	wfx.apply_pbr_maps(body_mat, cb, 0.65, 0.60)
	body_mat.uv1_scale = Vector3(4, 4, 1)

	var dk_cb := wfx.make_carbon_pbr(Color(0.08, 0.095, 0.12))
	var dark_mat := _std_mat(Color.WHITE, 0.36, 0.58)
	dark_mat.albedo_texture = dk_cb["albedo"]
	wfx.apply_pbr_maps(dark_mat, dk_cb, 0.55, 0.55)
	dark_mat.uv1_scale = Vector3(4, 4, 1)

	var alloy_pbr := wfx.make_noise_pbr(64, Color(0.56, 0.60, 0.66), 0.04, 19, false, 0.88)
	var alloy_mat := _std_mat(Color.WHITE, 0.22, 0.90) # CNC brushed titanium/alu
	alloy_mat.albedo_texture = alloy_pbr["albedo"]
	wfx.apply_pbr_maps(alloy_mat, alloy_pbr, 0.35, 0.45)
	alloy_mat.uv1_scale = Vector3(3, 3, 1)
	var copper_mat := _std_mat(Color(0.76, 0.42, 0.18), 0.28, 0.90) # Exposed motor stator coils
	var rubber_mat := _std_mat(Color(0.06, 0.065, 0.075), 0.86, 0.04) # Grips, dampers & feet
	var plastic_mat := _std_mat(spec["body_color"].lightened(0.06), 0.52, 0.04) # Matte engineering ABS plastic
	var vent_mat := _std_mat(Color(0.025, 0.03, 0.04), 0.90, 0.10)
	var trim_mat := _std_mat(spec["trim_color"], 0.20, 0.72, 0.55)
	var glass_mat := _std_mat(Color(0.03, 0.09, 0.22), 0.03, 0.96, 1.0) # AR-coated sapphire optic
	var ir_mat := _std_mat(Color(0.42, 0.16, 0.04), 0.10, 0.94, 0.9) # Coated Germanium IR lens
	var prop_mat := _std_mat(Color(0.07, 0.08, 0.10, 0.95), 0.28, 0.38, 0.4)
	var batt_led_mat := _emissive_mat(Color(0.14, 0.92, 0.46), 1.8)

	var skids: bool = bool(spec["skids"])
	var id: String = str(spec["id"])
	var hw := (0.44 if id == "m30t" else 0.58) if skids else 0.27
	var hh := (0.18 if id == "m30t" else 0.22) if skids else 0.14
	var hl := (0.52 if id == "m30t" else 0.66) if skids else 0.52

	# --- 1. SCULPTED FUSELAGE (Aerodynamic Mavic vs Rugged Industrial Matrice) ---
	if skids:
		# Matrice 30T / 350 RTK chamfered magnesium-alloy armored core + rounded payload shoulders
		body.add_child(_box(Vector3(hw * 0.94, hh * 0.84, hl * 0.90), body_mat))
		body.add_child(_capsule(hh * 0.30, hl * 0.82, dark_mat, Vector3(0, hh * 0.42, 0.0), Vector3(hw * 0.90 / (hh * 0.60), 0.72, 1.0), Vector3(PI * 0.5, 0, 0)))
		body.add_child(_capsule(hh * 0.48, hl * 0.92, body_mat, Vector3(0, -hh * 0.06, -hl * 0.06), Vector3(hw * 0.98 / (hh * 0.96), 0.68, 1.0), Vector3(PI * 0.5, 0, 0)))
		# Armored nose fairing + recessed weather-seal orange/cyan trim strip
		body.add_child(_capsule(hh * 0.36, hw * 0.84, dark_mat, Vector3(0, 0.0, -hl * 0.46), Vector3(1.0, 0.84, 0.70), Vector3(0, 0, PI * 0.5)))
		body.add_child(_capsule(0.011, hw * 0.72, trim_mat, Vector3(0, hh * 0.28, -hl * 0.48), Vector3(1.0, 0.85, 1.0), Vector3(0, 0, PI * 0.5)))
		# Side machined aluminum heatsink cooling louver fins
		for side in [-1.0, 1.0]:
			var sx_f: float = float(side)
			for fi in range(4):
				body.add_child(_box(Vector3(0.018, 0.012, hl * 0.42), alloy_mat, Vector3(sx_f * (hw * 0.485), -0.02 + float(fi) * 0.024, 0.02)))
				body.add_child(_box(Vector3(0.012, 0.010, hl * 0.40), vent_mat, Vector3(sx_f * (hw * 0.478), -0.008 + float(fi) * 0.024, 0.02)))
	else:
		# Mavic 3 / 3E / 3T sleek sculpted aerodynamic teardrop body (engineering plastic + carbon)!
		body.add_child(_sphere(hw * 0.54, plastic_mat, Vector3(0, 0.0, 0.02), Vector3(0.95, 0.56, 1.86), 14))
		body.add_child(_sphere(hw * 0.48, dark_mat, Vector3(0, hh * 0.24, -0.04), Vector3(0.88, 0.34, 1.55), 12))
		# Characteristic Mavic 3 front folding landing pods under front arms
		for side in [-1.0, 1.0]:
			var sx_p: float = float(side) * (hw * 0.62)
			body.add_child(_cyl(0.014, 0.010, 0.085, plastic_mat, Vector3(sx_p, -0.045, -hl * 0.24), 8, Vector3(0.18, 0, 0), 65.0))
			body.add_child(_sphere(0.013, rubber_mat, Vector3(sx_p, -0.088, -hl * 0.25), Vector3(1.0, 0.7, 1.2), 8, 35.0))
		# Tapered rear tail cone & cooling exhaust grille
		body.add_child(_sphere(hw * 0.34, dark_mat, Vector3(0, -0.01, hl * 0.44), Vector3(0.82, 0.48, 0.95), 12))
		body.add_child(_box(Vector3(hw * 0.48, 0.028, 0.020), vent_mat, Vector3(0, 0.01, hl * 0.52)))
		# Sleek contoured nose brow & subtle curved enterprise trim stripe tucked neatly into nose
		body.add_child(_capsule(hh * 0.22, hw * 0.58, body_mat, Vector3(0, hh * 0.14, -hl * 0.38), Vector3(1.0, 0.62, 0.78), Vector3(0, 0, PI * 0.5)))
		body.add_child(_capsule(0.009, hw * 0.48, trim_mat, Vector3(0, hh * 0.30, -hl * 0.34), Vector3(1.0, 0.75, 1.0), Vector3(0, 0, PI * 0.5)))
		# Recessed intake louvers along sides
		for side in [-1.0, 1.0]:
			var sx_m: float = float(side)
			for fi in range(3):
				body.add_child(_box(Vector3(0.012, 0.009, 0.14), vent_mat, Vector3(sx_m * hw * 0.45, -0.015 + float(fi) * 0.018, -0.04)))
		# Belly downward optical flow + ToF landing sensors
		_add_sensor_eye(body, Vector3(-0.045, -hh * 0.54, 0.06), Vector3(-PI * 0.5, 0, 0), dark_mat, glass_mat, 0.016)
		_add_sensor_eye(body, Vector3(0.045, -hh * 0.54, 0.06), Vector3(-PI * 0.5, 0, 0), dark_mat, glass_mat, 0.016)

	# --- 2. OMNIDIRECTIONAL STEREO OBSTACLE VISION SENSORS (Fish-eye domes) ---
	var f_sep := hw * 0.30
	var f_z := -hl * (0.58 if skids else 0.54)
	_add_sensor_eye(body, Vector3(-f_sep, hh * 0.18, f_z), Vector3(0.18, 0.24, 0), dark_mat, glass_mat, 0.025 if skids else 0.018)
	_add_sensor_eye(body, Vector3(f_sep, hh * 0.18, f_z), Vector3(0.18, -0.24, 0), dark_mat, glass_mat, 0.025 if skids else 0.018)
	# Rear wide-angle vision sensors
	_add_sensor_eye(body, Vector3(-f_sep * 0.85, hh * 0.12, hl * 0.48), Vector3(0, PI, 0), dark_mat, glass_mat, 0.020 if skids else 0.014)
	_add_sensor_eye(body, Vector3(f_sep * 0.85, hh * 0.12, hl * 0.48), Vector3(0, PI, 0), dark_mat, glass_mat, 0.020 if skids else 0.014)
	# Upward beacon / obstacle dome on industrial Matrice
	if skids:
		_add_sensor_eye(body, Vector3(0.0, hh * 0.68, -hl * 0.28), Vector3(PI * 0.5, 0, 0), dark_mat, glass_mat, 0.022)

	# --- 3. BATTERIES (Dual Hot-Swap TB65/TB30 w/ Handles & Charge LEDs) ---
	if bool(spec["dual_battery"]):
		for bx in [-hw * 0.24, hw * 0.24]:
			body.add_child(_box(Vector3(hw * 0.34, hh * 0.48, hl * 0.62), dark_mat, Vector3(bx, hh * 0.64, hl * 0.13)))
			body.add_child(_capsule(hh * 0.12, hl * 0.56, body_mat, Vector3(bx, hh * 0.84, hl * 0.13), Vector3(hw * 0.16 / (hh * 0.12), 0.75, 1.0), Vector3(PI * 0.5, 0, 0)))
			# Machined alloy rear latch clasp + ergonomic grab strip
			body.add_child(_box(Vector3(hw * 0.22, 0.024, 0.032), alloy_mat, Vector3(bx, hh * 0.72, hl * 0.45)))
			body.add_child(_box(Vector3(hw * 0.28, 0.014, 0.038), trim_mat, Vector3(bx, hh * 0.88, hl * 0.36)))
			# 4 glowing green battery charge status LEDs!
			for li in range(4):
				body.add_child(_box(Vector3(0.018, 0.008, 0.012), batt_led_mat, Vector3(bx - 0.033 + float(li) * 0.022, hh * 0.76, hl * 0.455)))
	else:
		# Sculpted Mavic 3 slide-in rear intelligent flight battery + power LED dots
		body.add_child(_capsule(hh * 0.30, hl * 0.52, body_mat, Vector3(0, hh * 0.34, 0.09), Vector3(hw * 0.36 / (hh * 0.30), 0.58, 1.0), Vector3(PI * 0.5, 0, 0)))
		body.add_child(_box(Vector3(hw * 0.32, 0.012, 0.020), alloy_mat, Vector3(0, hh * 0.41, hl * 0.35)))
		for li in range(4):
			body.add_child(_box(Vector3(0.012, 0.007, 0.009), batt_led_mat, Vector3(-0.021 + float(li) * 0.014, hh * 0.49, hl * 0.22)))

	# --- 4. RTK GNSS ANTENNAS (Ceramic white radomes w/ anodized collars) ---
	if bool(spec["rtk_antennas"]):
		var cap_mat := _std_mat(Color(0.92, 0.93, 0.95), 0.22, 0.08, 0.55)
		var offsets: Array = [Vector3(-hw * 0.42, hh * 1.18, hl * 0.30), Vector3(hw * 0.42, hh * 1.18, hl * 0.30)] if bool(spec["dual_rtk"]) else [Vector3(0, hh * 0.94, 0.08)]
		for o in offsets:
			var ov: Vector3 = o
			body.add_child(_cyl(0.022, 0.028, 0.032, alloy_mat, Vector3(ov.x, ov.y - 0.12, ov.z), 12)) # base collar
			body.add_child(_cyl(0.014, 0.016, 0.12, dark_mat, Vector3(ov.x, ov.y - 0.055, ov.z), 10))
			body.add_child(_cyl(0.048, 0.040, 0.026, cap_mat, Vector3(ov.x, ov.y + 0.012, ov.z), 18))
			body.add_child(_sphere(0.046, cap_mat, Vector3(ov.x, ov.y + 0.024, ov.z), Vector3(1.0, 0.36, 1.0), 16))
			body.add_child(_cyl(0.049, 0.049, 0.008, trim_mat, Vector3(ov.x, ov.y + 0.006, ov.z), 18))

	# --- 5. LIDAR L2 PUCK (M350 RTK — Sapphire 360° scan window + blue telemetry LED) ---
	if bool(spec["lidar_puck"]):
		var lp := Vector3(0.24, -hh * 0.92, -0.18)
		body.add_child(_cyl(0.055, 0.062, 0.03, alloy_mat, lp + Vector3(0, 0.055, 0), 16))
		body.add_child(_cyl(0.074, 0.078, 0.088, dark_mat, lp, 20))
		body.add_child(_cyl(0.076, 0.076, 0.032, glass_mat, lp + Vector3(0, -0.004, 0), 20))
		body.add_child(_cyl(0.068, 0.060, 0.016, alloy_mat, lp + Vector3(0, -0.05, 0), 16))
		body.add_child(_sphere(0.009, _emissive_mat(Color(0.22, 0.74, 0.97), 2.5), lp + Vector3(0.0, 0.026, -0.074), Vector3.ONE, 8))

	# --- 6. LANDING SKIDS (T-jointed Carbon Tubes + CNC Clamps + Rubber Foot Pads) ---
	if skids:
		var sx_abs := 0.27 if id == "m30t" else 0.37
		var sy := -0.32 if id == "m30t" else -0.46
		var sl := 0.76 if id == "m30t" else 1.04
		for sx in [-sx_abs, sx_abs]:
			# Main carbon runner tube
			body.add_child(_cyl(0.022, 0.022, sl, dark_mat, Vector3(sx, sy, 0), 12, Vector3(PI * 0.5, 0, 0)))
			# Rubberized end-caps & shock-absorbing foot pads
			for end_s in [-1.0, 1.0]:
				var ez: float = float(end_s) * sl * 0.48
				body.add_child(_sphere(0.028, rubber_mat, Vector3(sx, sy - 0.004, ez), Vector3(1.1, 0.82, 1.35), 10))
			# Dual angled brace struts + machined CNC T-clamp collars
			for sz in [-sl * 0.25, sl * 0.25]:
				body.add_child(_cyl(0.030, 0.030, 0.048, alloy_mat, Vector3(sx, sy + 0.008, sz), 12))
				var strut := _cyl(0.016, 0.018, absf(sy) - 0.05, dark_mat, Vector3(sx * 0.82, sy * 0.52, sz), 10)
				strut.rotation.z = 0.28 if sx > 0.0 else -0.28
				body.add_child(strut)
				# Upper chassis mounting collar
				body.add_child(_cyl(0.026, 0.026, 0.036, alloy_mat, Vector3(sx * 0.66, -hh * 0.42, sz), 10))

	# --- 7. TUBULAR ARMS, CNC KNUCKLES, BRUSHLESS MOTORS & TWISTED AIRFOIL PROPS ---
	var rotors: Array = []
	var arm_len := float(spec["arm_length"])
	var prop_r := float(spec["prop_radius"])
	var angles := [-PI * 0.25, PI * 0.25, PI * 0.75, -PI * 0.75]
	var disc_tex := _get_prop_blur_tex(spec["trim_color"])
	# X-Quad rotation from TOP VIEW (+Y looking down): FL=CW(-1), FR=CCW(+1), RR=CW(-1), RL=CCW(+1)
	var visual_dirs: Array[float] = [-1.0, 1.0, -1.0, 1.0]

	for idx in range(angles.size()):
		var ang: float = angles[idx]
		var dir_v := Vector3(sin(ang), 0.0, -cos(ang))
		var mx := dir_v.x * arm_len
		var mz := dir_v.z * arm_len
		var is_front := mz < 0.0

		# Machined CNC folding arm hinge knuckle & silver pivot bolt at root
		var root_p := dir_v * (hw * 0.44)
		body.add_child(_cyl(0.036 if skids else 0.024, 0.038 if skids else 0.026, 0.068 if skids else 0.044, alloy_mat, Vector3(root_p.x, 0.02, root_p.z), 12))
		body.add_child(_cyl(0.014 if skids else 0.010, 0.014 if skids else 0.010, 0.078 if skids else 0.052, dark_mat, Vector3(root_p.x, 0.02, root_p.z), 10))

		# Tapered carbon-fiber tubular arm
		var arm := _cyl(0.024 if skids else 0.016, 0.034 if skids else 0.022, arm_len * 0.88, body_mat, Vector3(mx * 0.52, 0.02, mz * 0.52), 12)
		arm.look_at_from_position(Vector3(mx * 0.52, 0.02, mz * 0.52), Vector3(mx, 0.02, mz), Vector3.UP)
		arm.rotate_object_local(Vector3.RIGHT, PI * 0.5)
		body.add_child(arm)

		# Detailed Brushless Outrunner Motor: base mount + copper coils + anodized bell + prop hub
		var m_r := 0.072 if skids else 0.046
		body.add_child(_cyl(m_r * 1.04, m_r * 1.12, 0.026, alloy_mat, Vector3(mx, 0.026, mz), 18)) # stator base
		body.add_child(_cyl(m_r * 0.86, m_r * 0.86, 0.024, copper_mat, Vector3(mx, 0.044, mz), 16)) # visible copper windings!
		body.add_child(_cyl(m_r * 1.02, m_r * 1.06, 0.044 if skids else 0.032, dark_mat, Vector3(mx, 0.068, mz), 18)) # outer bell
		body.add_child(_cyl(m_r * 0.82, m_r * 0.94, 0.014, trim_mat, Vector3(mx, 0.095 if skids else 0.088, mz), 16)) # anodized trim collar
		# Central quick-release prop spinner cap
		var hub_y := 0.112 if skids else 0.098
		body.add_child(_cyl(m_r * 0.34, m_r * 0.44, 0.024, alloy_mat, Vector3(mx, hub_y, mz), 12))

		# Per-rotor materials so each blade & blur disc crossfade independently with motor RPM
		var r_blade_mat := prop_mat.duplicate() as StandardMaterial3D
		r_blade_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var r_disc_mat := StandardMaterial3D.new()
		r_disc_mat.albedo_texture = disc_tex
		r_disc_mat.albedo_color = Color(1, 1, 1, 0.0)
		r_disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		r_disc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		r_disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

		# Twisted Airfoil Propeller Blades (folding twin-blade pair w/ safety stripes)
		var rotor := Node3D.new()
		rotor.position = Vector3(mx, hub_y + 0.004, mz)
		var bw := 0.056 if skids else 0.034
		var spin_s: float = visual_dirs[idx]
		for bs in [-1.0, 1.0]:
			var b_f: float = float(bs)
			var blade := _box(Vector3(prop_r * 0.96, 0.007, bw), r_blade_mat, Vector3(b_f * prop_r * 0.49, 0.0, 0.0), Vector3(b_f * spin_s * 0.14, 0.0, 0.0))
			rotor.add_child(blade)
			# Dual painted enterprise warning stripes near tip
			var tip_a := _box(Vector3(0.052 if skids else 0.032, 0.009, bw * 1.02), trim_mat, Vector3(b_f * (prop_r - 0.032), 0.0, 0.0), Vector3(b_f * spin_s * 0.14, 0.0, 0.0))
			var tip_b := _box(Vector3(0.018, 0.009, bw * 1.02), alloy_mat, Vector3(b_f * (prop_r - 0.082), 0.0, 0.0), Vector3(b_f * spin_s * 0.14, 0.0, 0.0))
			rotor.add_child(tip_a)
			rotor.add_child(tip_b)
		body.add_child(rotor)

		# Radial motion-blur spinning disc (crossfades smoothly in with RPM!)
		var disc := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(prop_r * 2.04, prop_r * 2.04)
		disc.mesh = pm
		disc.material_override = r_disc_mat
		disc.position = Vector3(mx, hub_y + 0.008, mz)
		disc.visible = false
		body.add_child(disc)
		rotors.append({"node": rotor, "disc": disc, "blade_mat": r_blade_mat, "disc_mat": r_disc_mat, "dir": spin_s})

		# Aviation Navigation LEDs inside translucent diffuser domes
		var led_col: Color = spec["led_front"] if is_front else spec["led_rear"]
		var led_mat := _emissive_mat(led_col, 2.8)
		body.add_child(_sphere(0.024 if skids else 0.016, led_mat, Vector3(mx, -0.016, mz), Vector3(1.0, 0.72, 1.0), 12))
		body.add_child(_cyl(0.032 if skids else 0.022, 0.036 if skids else 0.024, 0.018, alloy_mat, Vector3(mx, -0.004, mz), 12))

	# --- 8. DAMPENED 3-AXIS U-YOKE GIMBAL & MULTI-SENSOR CAMERA TURRET ---
	var gimbal := Node3D.new()
	gimbal.position = spec["gimbal_offset"]
	root.add_child(gimbal)

	# Vibration-dampening upper plate + mounting neck + 4 rubber isolator balls
	var dp_w := 0.22 if skids else 0.12
	var g_off: Vector3 = spec["gimbal_offset"]
	body.add_child(_cyl(dp_w * 0.28, dp_w * 0.34, 0.09 if skids else 0.055, alloy_mat, Vector3(g_off.x, g_off.y + (0.14 if skids else 0.09), g_off.z + (0.04 if skids else 0.08)), 12))
	body.add_child(_box(Vector3(dp_w, 0.014, dp_w * 0.9), dark_mat, g_off + Vector3(0, 0.115 if skids else 0.072, 0.02)))
	for dx_b in [-dp_w * 0.36, dp_w * 0.36]:
		for dz_b in [-dp_w * 0.32, dp_w * 0.32]:
			body.add_child(_sphere(0.016 if skids else 0.010, rubber_mat, g_off + Vector3(dx_b, 0.095 if skids else 0.060, dz_b + 0.02), Vector3.ONE, 8))

	# Machined CNC U-yoke arms cradling the camera housing
	var t_w := 0.23 if skids else 0.13
	var t_h := 0.16 if skids else 0.095
	var t_d := 0.18 if skids else 0.115
	gimbal.add_child(_box(Vector3(0.024 if skids else 0.015, t_h * 0.9, 0.032), alloy_mat, Vector3(-t_w * 0.54, 0.01, 0.02)))
	gimbal.add_child(_box(Vector3(0.024 if skids else 0.015, t_h * 0.9, 0.032), alloy_mat, Vector3(t_w * 0.54, 0.01, 0.02)))
	gimbal.add_child(_cyl(0.028 if skids else 0.018, 0.028 if skids else 0.018, 0.028, dark_mat, Vector3(t_w * 0.58, 0.0, 0.02), 12, Vector3(0, 0, PI * 0.5)))

	# Rounded main camera housing + rear cooling fins + anodized accent ring
	gimbal.add_child(_box(Vector3(t_w, t_h, t_d), dark_mat))
	gimbal.add_child(_capsule(t_h * 0.44, t_w * 0.85, dark_mat, Vector3(0, 0, -t_d * 0.36), Vector3(1.0, 0.96, 0.52), Vector3(0, 0, PI * 0.5)))
	for ri in range(3):
		gimbal.add_child(_box(Vector3(t_w * 0.78, 0.010, 0.018), alloy_mat, Vector3(0, -0.026 + float(ri) * 0.026, t_d * 0.52)))

	# Multi-element Optical Lenses matching real DJI aircraft payload
	var l_x := -0.042 if bool(spec["has_thermal"]) else 0.0
	var l_z := -t_d * 0.58
	var main_r := 0.044 if skids else 0.030
	gimbal.add_child(_cyl(main_r * 1.15, main_r * 1.18, 0.042, alloy_mat, Vector3(l_x, 0.0, l_z), 18, Vector3(PI * 0.5, 0, 0))) # machined lens barrel
	gimbal.add_child(_cyl(main_r * 1.19, main_r * 1.19, 0.008, trim_mat, Vector3(l_x, 0.0, l_z - 0.018), 18, Vector3(PI * 0.5, 0, 0))) # Hasselblad/Enterprise ring!
	gimbal.add_child(_cyl(main_r * 0.92, main_r * 0.92, 0.046, glass_mat, Vector3(l_x, 0.0, l_z - 0.004), 18, Vector3(PI * 0.5, 0, 0)))

	if id == "mavic3" or id == "mavic3e":
		# Upper tele lens (Mavic 3 Hasselblad dual-cam module!)
		gimbal.add_child(_cyl(0.018, 0.020, 0.034, alloy_mat, Vector3(0.0, 0.030, l_z + 0.004), 14, Vector3(PI * 0.5, 0, 0)))
		gimbal.add_child(_cyl(0.014, 0.014, 0.038, glass_mat, Vector3(0.0, 0.030, l_z + 0.002), 14, Vector3(PI * 0.5, 0, 0)))
	if bool(spec["has_thermal"]):
		# Coated Germanium IR lens (golden-copper metallic glint!)
		var ir_r := 0.028 if skids else 0.020
		gimbal.add_child(_cyl(ir_r * 1.16, ir_r * 1.16, 0.040, alloy_mat, Vector3(0.046 if skids else 0.032, 0.014, l_z), 16, Vector3(PI * 0.5, 0, 0)))
		gimbal.add_child(_cyl(ir_r, ir_r, 0.046, ir_mat, Vector3(0.046 if skids else 0.032, 0.014, l_z - 0.004), 16, Vector3(PI * 0.5, 0, 0)))
	if bool(spec["has_lrf"]):
		# Laser Rangefinder emitter window w/ cyan optical coating
		var lrf_mat := _emissive_mat(Color(0.20, 0.78, 1.0), 1.6)
		gimbal.add_child(_box(Vector3(0.046, 0.024, 0.032), alloy_mat, Vector3(0.046, -0.040, l_z + 0.002)))
		gimbal.add_child(_box(Vector3(0.034, 0.014, 0.036), lrf_mat, Vector3(0.046, -0.040, l_z - 0.002)))

	# Gimbal Spotlight for Night SAR (+ Volumetric Beam)
	var spot := SpotLight3D.new()
	spot.light_color = Color(1.0, 0.98, 0.90)
	spot.light_energy = 6.0
	spot.light_volumetric_fog_energy = 3.5
	spot.spot_range = 95.0
	spot.spot_angle = 28.0
	spot.visible = false
	var beam_mi := MeshInstance3D.new()
	var beam_cm := CylinderMesh.new()
	beam_cm.top_radius = 0.05; beam_cm.bottom_radius = 4.2; beam_cm.height = 16.0; beam_cm.radial_segments = 20
	beam_mi.mesh = beam_cm
	beam_mi.rotation.x = PI * 0.5
	beam_mi.position = Vector3(0, 0, -8.1)
	beam_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam_sh := Shader.new()
	beam_sh.code = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;
void fragment() {
	float along = clamp(UV.y * 2.0, 0.0, 1.0);
	float fade = (1.0 - along) * (1.0 - along) * 0.14;
	float edge = pow(abs(dot(NORMAL, VIEW)), 1.6);
	ALBEDO = vec3(1.0, 0.96, 0.85);
	ALPHA = fade * edge;
}"""
	var beam_mat := ShaderMaterial.new(); beam_mat.shader = beam_sh
	beam_mi.material_override = beam_mat
	spot.add_child(beam_mi)
	gimbal.add_child(spot)

	# --- 9. TOP ANTI-COLLISION STROBE ---
	var strobe_mat := _emissive_mat(Color.WHITE, 3.6)
	body.add_child(_cyl(0.032, 0.036, 0.018, alloy_mat, Vector3(0, hh * 0.90 if skids else hh * 0.64, -0.09), 10, Vector3.ZERO, 45.0))
	var strobe := _sphere(0.024, strobe_mat, Vector3(0, hh * 0.96 if skids else hh * 0.72, -0.09), Vector3(1.0, 0.72, 1.0), 10)
	tilt.add_child(strobe)

	# --- 10. LOD2 FAR SILHOUETTE PROXY (65m..260m) + GROUND CONTACT SHADOW ---
	var lod2_proxy := MeshInstance3D.new()
	var l2_bm := BoxMesh.new(); l2_bm.size = Vector3(arm_len * 1.6, hh * 1.1, arm_len * 1.6)
	lod2_proxy.mesh = l2_bm
	lod2_proxy.material_override = dark_mat
	lod2_proxy.visibility_range_begin = 60.0
	lod2_proxy.visibility_range_end = 260.0
	tilt.add_child(lod2_proxy)

	var ground_shadow := MeshInstance3D.new()
	var gs_pm := PlaneMesh.new()
	var gs_sz := arm_len * 2.4
	gs_pm.size = Vector2(gs_sz, gs_sz)
	ground_shadow.mesh = gs_pm
	var gs_mat := StandardMaterial3D.new()
	gs_mat.albedo_texture = _get_contact_shadow_tex()
	gs_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gs_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground_shadow.material_override = gs_mat
	ground_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground_shadow)

	# Assign LOD1 (0..65m) to all detailed drone meshes so LOD2 proxy takes over beyond 65m
	for grp in [body, gimbal]:
		for ch in grp.get_children():
			if ch is MeshInstance3D and (ch as MeshInstance3D).visibility_range_end <= 0.0:
				(ch as MeshInstance3D).visibility_range_end = 65.0
			for gch in ch.get_children():
				if gch is MeshInstance3D and (gch as MeshInstance3D).visibility_range_end <= 0.0:
					(gch as MeshInstance3D).visibility_range_end = 65.0

	return {"root": root, "tilt": tilt, "body": body, "gimbal": gimbal, "rotors": rotors, "strobe": strobe, "spot": spot, "ground_shadow": ground_shadow, "shadow_mat": gs_mat, "custom": null}

static func attach_compound_colliders(rb: RigidBody3D, spec: Dictionary) -> void:
	## Attaches compound CollisionShape3D shapes: body hull, 4 arms, 4 prop discs & gimbal turret
	var skids: bool = bool(spec["skids"])
	var id: String = str(spec["id"])
	var hw := (0.44 if id == "m30t" else 0.58) if skids else 0.27
	var hh := (0.18 if id == "m30t" else 0.22) if skids else 0.14
	var hl := (0.52 if id == "m30t" else 0.66) if skids else 0.52

	# 1. Core body hull
	var hull_cs := CollisionShape3D.new()
	var hull_b := BoxShape3D.new()
	hull_b.size = Vector3(hw, hh, hl)
	hull_cs.shape = hull_b
	hull_cs.name = "Col_Body"
	rb.add_child(hull_cs)

	# 2. Gimbal turret collider
	var g_cs := CollisionShape3D.new()
	var g_b := BoxShape3D.new()
	g_b.size = Vector3(0.24 if skids else 0.14, 0.18 if skids else 0.10, 0.22 if skids else 0.13)
	g_cs.shape = g_b
	g_cs.position = spec["gimbal_offset"]
	g_cs.name = "Col_Gimbal"
	rb.add_child(g_cs)

	# 3. Four arms + four propeller disc colliders
	var arm_len := float(spec["arm_length"])
	var prop_r := float(spec["prop_radius"])
	var angles := [-PI * 0.25, PI * 0.25, PI * 0.75, -PI * 0.75]
	for i in range(4):
		var ang: float = angles[i]
		var mx := sin(ang) * arm_len
		var mz := -cos(ang) * arm_len

		var arm_cs := CollisionShape3D.new()
		var arm_b := BoxShape3D.new()
		arm_b.size = Vector3(0.06 if skids else 0.04, 0.05 if skids else 0.03, arm_len)
		arm_cs.shape = arm_b
		arm_cs.position = Vector3(mx * 0.5, 0.02, mz * 0.5)
		arm_cs.rotation.y = ang
		arm_cs.name = "Col_Arm_%d" % i
		rb.add_child(arm_cs)

		var prop_cs := CollisionShape3D.new()
		var prop_c := CylinderShape3D.new()
		prop_c.radius = prop_r
		prop_c.height = 0.03
		prop_cs.shape = prop_c
		prop_cs.position = Vector3(mx, 0.11, mz)
		prop_cs.name = "Col_Prop_%d" % i
		rb.add_child(prop_cs)

static func attach_glb_file(model: Dictionary, file_path: String, spec: Dictionary) -> bool:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(file_path, state) != OK:
		return false
	var scene := doc.generate_scene(state)
	if scene == null:
		return false
	var body: Node3D = model["body"]
	var tilt: Node3D = model["tilt"]
	body.visible = false
	if model["custom"] != null:
		tilt.remove_child(model["custom"])
		model["custom"].queue_free()
	var target := float(spec["radius"]) * 3.0
	scene.scale = Vector3.ONE * target
	tilt.add_child(scene)
	model["custom"] = scene
	return true

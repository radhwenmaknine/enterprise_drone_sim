class_name WorldZones
extends RefCounted
## Modular Zone Builders (Urban, Port, Telecom/HV, Agriculture, Quarry, Wildfire)
## Every obstacle registers AABB -> StaticBody3D; every mesh registers thermal temp -> IR camera.

static func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color, rough: float = 0.78, metal: float = 0.1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm
	mi.material_override = WorldFx.get_cached_mat(col, rough, metal)
	mi.position = pos
	var span := size.length()
	if span < 3.5:
		mi.visibility_range_end = 180.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif span < 14.0:
		mi.visibility_range_end = 360.0
	else:
		mi.visibility_range_end = 700.0
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, col: Color, rough: float = 0.65, metal: float = 0.2, segs: int = 8) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = WorldFx.get_cached_mat(col, rough, metal)
	mi.position = pos
	if maxf(rt, rb) < 1.2 and h < 4.0:
		mi.visibility_range_end = 180.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif h < 14.0:
		mi.visibility_range_end = 380.0
	else:
		mi.visibility_range_end = 700.0
	parent.add_child(mi)
	return mi

static func _add_anim_box(node: Node3D, sz: Vector3, offset: Vector3) -> void:
	var ab := AnimatableBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = sz
	cs.shape = sh
	cs.position = offset
	ab.add_child(cs)
	node.add_child(ab)

static func _reg(ctx: Dictionary, mi: MeshInstance3D, temp_c: float, label: String, add_obs: bool = false, pad: float = 0.2) -> void:
	(ctx["thermal_objs"] as Array).append({"mesh": mi, "temp": temp_c, "label": label, "orig_mat": mi.material_override})
	if add_obs and mi.mesh != null:
		var aabb := mi.mesh.get_aabb()
		aabb.position += mi.position
		aabb = aabb.grow(pad)
		(ctx["obstacles"] as Array).append(aabb)

static func _add_lamp(parent: Node3D, ctx: Dictionary, pos: Vector3) -> void:
	var pole := _cyl(parent, 0.12, 0.16, 6.4, Vector3(pos.x, 3.2, pos.z), Color(0.28, 0.31, 0.35), 0.4, 0.7, 6)
	_reg(ctx, pole, 18.0, "Streetlight Pole", true, 0.12)
	var bulb := _box(parent, Vector3(0.65, 0.16, 0.38), Vector3(pos.x, 6.35, pos.z), Color(1.0, 0.92, 0.68), 0.2, 0.1)
	var bmat := bulb.material_override as StandardMaterial3D
	bmat.emission_enabled = true; bmat.emission = Color(1.0, 0.88, 0.55); bmat.emission_energy_multiplier = 0.0
	(ctx["night_emissives"] as Array).append({"mat": bmat, "day_e": 0.0, "night_e": 3.4})
	(ctx["fx_nodes"] as Array).append(bulb)
	var lgt := OmniLight3D.new()
	lgt.light_color = Color(1.0, 0.86, 0.58); lgt.light_energy = 2.6; lgt.omni_range = 18.0
	lgt.position = Vector3(pos.x, 5.9, pos.z); lgt.visible = false
	parent.add_child(lgt)
	(ctx["night_lights"] as Array).append(lgt)

static func _add_person(parent: Node3D, ctx: Dictionary, p0: Vector3, p1: Vector3, col: Color, phase: float, lbl: String = "Pedestrian") -> void:
	var hik := preload("res://scripts/human_ik_builder.gd")
	var rig: Dictionary = hik.build_person(parent, p0, col, false)
	if rig.has("root") and rig["root"] is Node3D:
		var pab := AnimatableBody3D.new()
		var pcs := CollisionShape3D.new()
		var psh := CapsuleShape3D.new(); psh.radius = 0.28; psh.height = 1.65
		pcs.shape = psh; pcs.position = Vector3(0, 0.88, 0)
		pab.add_child(pcs); (rig["root"] as Node3D).add_child(pab)
	_reg(ctx, rig["torso"], 36.8, lbl)
	_reg(ctx, rig["head"], 36.5, lbl)
	rig["p0"] = p0
	rig["p1"] = p1
	rig["spd"] = 0.075
	rig["phase"] = phase
	(ctx["anim_people"] as Array).append(rig)

static func build_urban(parent: Node3D, ctx: Dictionary) -> void:
	var wfx := preload("res://scripts/world_fx.gd")
	# Crossroad Avenue N-S (-130, 0) + Crosswalk Stripes + Asphalt Parking Lot
	var ave_ns := _box(parent, Vector3(8.2, 0.05, 68.0), Vector3(-130.0, 0.03, 0.0), Color(0.16, 0.18, 0.21), 0.86)
	_reg(ctx, ave_ns, 30.0, "Urban Avenue")
	for cw in range(-2, 3):
		_box(parent, Vector3(0.75, 0.06, 2.2), Vector3(-130.0 + float(cw) * 1.4, 0.04, 4.8), Color(0.92, 0.94, 0.96), 0.75)
		_box(parent, Vector3(2.2, 0.06, 0.75), Vector3(-124.2, 0.04, float(cw) * 1.4), Color(0.92, 0.94, 0.96), 0.75)
	var park := _box(parent, Vector3(22.0, 0.05, 16.0), Vector3(-114.0, 0.03, 18.0), Color(0.20, 0.22, 0.25), 0.88)
	_reg(ctx, park, 31.0, "Urban Parking Lot")

	# 3 Multi-story Urban Buildings with Architectural Window-Glass Facade PBR & Parapets
	var bspecs := [
		{"pos": Vector3(-148.0, 0, -16.0), "size": Vector3(16.0, 22.0, 14.0), "col": Color(0.62, 0.66, 0.72), "glass": Color(0.14, 0.28, 0.42), "hvac": 58.0},
		{"pos": Vector3(-146.0, 0, 16.0), "size": Vector3(14.0, 16.0, 14.0), "col": Color(0.74, 0.66, 0.58), "glass": Color(0.18, 0.26, 0.34), "hvac": 52.0},
		{"pos": Vector3(-114.0, 0, -17.0), "size": Vector3(14.0, 18.0, 13.0), "col": Color(0.56, 0.62, 0.68), "glass": Color(0.12, 0.32, 0.48), "hvac": 61.0},
	]
	for b in bspecs:
		var sz: Vector3 = b["size"]; var bp: Vector3 = b["pos"]
		var bldg := _box(parent, sz, bp + Vector3(0, sz.y * 0.5, 0), Color.WHITE, 0.32, 0.24)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_texture = wfx.make_facade_tex(b["col"], b["glass"])
		fmat.uv1_scale = Vector3(4, 3, 1); fmat.uv1_triplanar = true; fmat.roughness = 0.28; fmat.metallic = 0.30
		bldg.material_override = fmat
		_reg(ctx, bldg, 22.0, "Urban Building", true, 0.25)
		_box(parent, Vector3(sz.x + 0.6, 0.7, sz.z + 0.6), bp + Vector3(0, sz.y + 0.35, 0), Color(0.24, 0.27, 0.32), 0.7, 0.2)
		var hvac := _box(parent, Vector3(2.8, 1.3, 2.2), bp + Vector3(0, sz.y + 1.1, 0), Color(0.82, 0.84, 0.87), 0.45, 0.4)
		_reg(ctx, hvac, float(b["hvac"]), "Building Roof HVAC", true, 0.15)
		# Lit window strips for night lighting
		for fy in [4.5, 9.5, 14.5]:
			if fy < sz.y - 1.5:
				var win := _box(parent, Vector3(sz.x + 0.14, 1.1, sz.z * 0.75), bp + Vector3(0, fy, 0), Color(0.18, 0.24, 0.34), 0.15, 0.85)
				var wmat := win.material_override as StandardMaterial3D
				wmat.emission_enabled = true; wmat.emission = Color(1.0, 0.84, 0.48); wmat.emission_energy_multiplier = 0.0
				(ctx["night_emissives"] as Array).append({"mat": wmat, "day_e": 0.0, "night_e": 1.6})

	# 3 Residential Houses with pitched roofs & warm chimneys
	for hx in [-144.0, -158.0, -112.0]:
		var hz := -32.0 if hx > -150.0 else 4.0
		var house := _box(parent, Vector3(8.5, 4.2, 7.2), Vector3(hx, 2.1, hz), Color(0.88, 0.84, 0.76), 0.88)
		_reg(ctx, house, 24.0, "Residential House", true, 0.2)
		var roof := _cyl(parent, 0.4, 5.8, 2.8, Vector3(hx, 5.5, hz), Color(0.64, 0.25, 0.18), 0.82, 0.0, 4)
		roof.rotation.y = PI * 0.25
		_reg(ctx, roof, 29.0, "House Roof", true, 0.15)
		var chim := _box(parent, Vector3(0.7, 1.8, 0.7), Vector3(hx + 2.2, 6.2, hz), Color(0.55, 0.32, 0.26), 0.9)
		_reg(ctx, chim, 43.0, "Warm Chimney", true, 0.1)

	# Parked Cars with wheels & windshields in Parking Lot
	for ci in range(3):
		var px := -120.0 + float(ci) * 5.2
		var pcar := _box(parent, Vector3(2.1, 1.15, 4.2), Vector3(px, 0.78, 18.0), [Color(0.22, 0.46, 0.82), Color(0.78, 0.20, 0.20), Color(0.84, 0.86, 0.88)][ci], 0.26, 0.48)
		_reg(ctx, pcar, 42.0 if ci == 0 else 28.0, "Parked Car", true, 0.15)
		var pcab := _box(parent, Vector3(1.86, 0.62, 2.1), Vector3(px, 1.58, 18.0), Color(0.08, 0.13, 0.20), 0.06, 0.90)
		_reg(ctx, pcab, 30.0, "Parked Car Cabin", true, 0.08)
		for wx in [-1.04, 1.04]:
			for wz in [-1.3, 1.3]:
				var pw := _cyl(parent, 0.35, 0.35, 0.22, Vector3(px + wx, 0.35, 18.0 + wz), Color(0.07, 0.08, 0.10), 0.85, 0.1, 8)
				pw.rotation.z = PI * 0.5

	# Urban Streetlights & Crossroad Traffic + Pedestrians
	for lp in [Vector3(-124.5, 0, -6.0), Vector3(-135.5, 0, 6.0), Vector3(-124.5, 0, 24.0), Vector3(-104.0, 0, -6.0)]:
		_add_lamp(parent, ctx, lp)
	var ucar := Node3D.new(); ucar.position = Vector3(-130, 0.06, -24)
	var ucb := _box(ucar, Vector3(2.1, 1.35, 4.3), Vector3(0, 0.8, 0), Color(0.18, 0.65, 0.92), 0.3, 0.45)
	var u_body := AnimatableBody3D.new()
	var u_cs := CollisionShape3D.new()
	var u_sh := BoxShape3D.new(); u_sh.size = Vector3(2.1, 1.35, 4.3)
	u_cs.shape = u_sh; u_cs.position = Vector3(0, 0.8, 0)
	u_body.add_child(u_cs); ucar.add_child(u_body)
	parent.add_child(ucar)
	_reg(ctx, ucb, 52.0, "Moving Sedan")
	(ctx["anim_vehicles"] as Array).append({"node": ucar, "route": "line", "p0": Vector3(-130.0, 0.06, -28.0), "p1": Vector3(-130.0, 0.06, 28.0), "spd": 0.09})
	_add_person(parent, ctx, Vector3(-125.0, 0, -10.0), Vector3(-125.0, 0, 14.0), Color(0.92, 0.45, 0.20), 0.1, "Citizen #1")
	_add_person(parent, ctx, Vector3(-136.0, 0, 14.0), Vector3(-136.0, 0, -12.0), Color(0.25, 0.82, 0.55), 0.55, "Citizen #2")

static func build_port(parent: Node3D, ctx: Dictionary) -> void:
	# Concrete Port Quay along South Bank of Lake (z = 136..158)
	var quay := _box(parent, Vector3(72.0, 2.2, 22.0), Vector3(0.0, 0.1, 146.0), Color(0.56, 0.58, 0.61), 0.86, 0.05)
	_reg(ctx, quay, 26.0, "Port Concrete Quay", true, 0.2)
	# Gantry Crane
	for lx in [-16.0, -8.0]:
		var leg := _box(parent, Vector3(1.1, 15.0, 1.1), Vector3(lx, 8.5, 137.0), Color(0.86, 0.22, 0.18), 0.45, 0.55)
		_reg(ctx, leg, 24.0, "Port Gantry Leg", true, 0.2)
	var boom := _box(parent, Vector3(11.0, 1.4, 14.0), Vector3(-12.0, 16.0, 134.0), Color(0.92, 0.68, 0.10), 0.45, 0.5)
	_reg(ctx, boom, 27.0, "Port Gantry Boom", true, 0.2)
	# Stacked Shipping Containers
	var c_cols := [Color(0.76, 0.20, 0.16), Color(0.14, 0.44, 0.72), Color(0.18, 0.58, 0.34), Color(0.84, 0.56, 0.12)]
	for ci in range(6):
		var cx := 4.0 + float(ci % 3) * 7.2
		var cy := 2.4 + float(ci / 3) * 2.7
		var ctn := _box(parent, Vector3(6.2, 2.6, 2.5), Vector3(cx, cy, 144.0), c_cols[ci % c_cols.size()], 0.55, 0.45)
		_reg(ctx, ctn, 7.0 if ci == 1 else 36.0, "Reefer Container (Cold)" if ci == 1 else "Shipping Container", true, 0.15)
	# 2 Animated Boats on River/Lake (z = 114..128)
	for bi in range(2):
		var boat := Node3D.new(); boat.position = Vector3(-15.0 + float(bi) * 26.0, 0.0, 118.0 + float(bi) * 8.0)
		var hull := _box(boat, Vector3(3.6, 1.4, 10.5), Vector3(0, 0.25, 0), Color(0.16, 0.24, 0.34) if bi == 0 else Color(0.72, 0.24, 0.18), 0.42, 0.35)
		var cab := _box(boat, Vector3(2.4, 1.9, 3.2), Vector3(0, 1.85, -2.5), Color(0.95, 0.96, 0.98), 0.35, 0.2)
		_add_anim_box(boat, Vector3(3.6, 1.4, 10.5), Vector3(0, 0.25, 0))
		_add_anim_box(boat, Vector3(2.4, 1.9, 3.2), Vector3(0, 1.85, -2.5))
		parent.add_child(boat)
		_reg(ctx, hull, 22.0, "Cargo Vessel")
		_reg(ctx, cab, 48.0, "Boat Engine Cabin")
		(ctx["anim_vehicles"] as Array).append({"node": boat, "route": "circle", "center": Vector3(0.0, -0.15, 118.0), "rad": 14.0 + float(bi) * 9.0, "spd": 0.032 - float(bi) * 0.008, "phase": float(bi) * 0.5})
	_add_lamp(parent, ctx, Vector3(-24.0, 1.0, 138.0))
	_add_lamp(parent, ctx, Vector3(24.0, 1.0, 138.0))
	_add_person(parent, ctx, Vector3(-22.0, 1.2, 140.0), Vector3(24.0, 1.2, 140.0), Color(0.98, 0.72, 0.12), 0.2, "Dock Worker")

static func build_telecom_hv(parent: Node3D, ctx: Dictionary) -> void:
	# Enrich 5G Telecom Site (+102, +10): Equipment Shelter + HVAC + Aviation Strobe
	var shelter := _box(parent, Vector3(4.2, 2.8, 3.4), Vector3(106.5, 1.4, 10.0), Color(0.84, 0.86, 0.89), 0.5, 0.3)
	_reg(ctx, shelter, 26.0, "Telecom BTS Shelter", true, 0.2)
	var bts_ac := _box(parent, Vector3(0.9, 1.2, 1.0), Vector3(108.9, 1.5, 10.0), Color(0.75, 0.78, 0.82), 0.4, 0.5)
	_reg(ctx, bts_ac, 64.0, "Telecom Shelter HVAC", true, 0.1)
	var av_beacon := _box(parent, Vector3(0.65, 0.55, 0.65), Vector3(102.0, 40.3, 10.0), Color(1.0, 0.12, 0.12), 0.2)
	var av_mat := av_beacon.material_override as StandardMaterial3D
	av_mat.emission_enabled = true; av_mat.emission = Color(1.0, 0.1, 0.1); av_mat.emission_energy_multiplier = 3.5
	(ctx["night_emissives"] as Array).append({"mat": av_mat, "day_e": 1.2, "night_e": 4.2})

	# Extended High-Voltage Transmission Line: (60,-24) -> (78,10) -> (102,48)
	var hv_pts := [Vector3(60.0, 0.0, -24.0), Vector3(78.0, 0.0, 10.0), Vector3(102.0, 0.0, 48.0)]
	for hi in range(1, hv_pts.size()):
		var p: Vector3 = hv_pts[hi]
		var tw := _box(parent, Vector3(2.2, 18.0, 2.2), Vector3(p.x, 9.0, p.z), Color(0.66, 0.70, 0.75), 0.38, 0.72)
		_reg(ctx, tw, 19.0, "HV Corridor Pylon", true, 0.3)
		var arm := _box(parent, Vector3(10.0, 0.7, 0.7), Vector3(p.x, 16.0, p.z), Color(0.66, 0.70, 0.75), 0.38, 0.72)
		_reg(ctx, arm, 19.0, "HV Crossarm", true, 0.15)
		for ox in [-4.2, 0.0, 4.2]:
			var ins := _cyl(parent, 0.18, 0.24, 1.2, Vector3(p.x + ox, 15.1, p.z), Color(0.32, 0.38, 0.46), 0.22, 0.3, 8)
			_reg(ctx, ins, 94.0 if (hi == 1 and ox == 0.0) else 34.0, "HOT HV INSULATOR" if (hi == 1 and ox == 0.0) else "HV Insulator", true, 0.1)
	var wire_mi := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	var wmat := StandardMaterial3D.new(); wmat.albedo_color = Color(0.12, 0.15, 0.18); wmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var wire_col_body := StaticBody3D.new()
	wire_col_body.name = "HVExtendedWireColliders"
	parent.add_child(wire_col_body)
	im.surface_begin(Mesh.PRIMITIVE_LINES, wmat)
	for si in range(hv_pts.size() - 1):
		var a: Vector3 = hv_pts[si]; var b: Vector3 = hv_pts[si + 1]
		for ox in [-4.2, 0.0, 4.2]:
			for k in range(12):
				var t0 := float(k) / 12.0; var t1 := float(k + 1) / 12.0
				var q0 := a.lerp(b, t0) + Vector3(ox, 14.5 - 2.4 * 4.0 * t0 * (1.0 - t0), 0.0)
				var q1 := a.lerp(b, t1) + Vector3(ox, 14.5 - 2.4 * 4.0 * t1 * (1.0 - t1), 0.0)
				im.surface_add_vertex(q0); im.surface_add_vertex(q1)
				var seg_v := q1 - q0
				var seg_len := seg_v.length()
				if seg_len > 0.05:
					var wcs := CollisionShape3D.new()
					var wsh := CylinderShape3D.new(); wsh.radius = 0.14; wsh.height = seg_len
					wcs.shape = wsh
					var up_d := seg_v / seg_len
					var q_rot := Quaternion(Vector3.UP, up_d)
					wcs.transform = Transform3D(Basis(q_rot), (q0 + q1) * 0.5)
					wire_col_body.add_child(wcs)
	im.surface_end()
	wire_mi.mesh = im; parent.add_child(wire_mi)
	(ctx["fx_nodes"] as Array).append(wire_mi)

static func build_farm(parent: Node3D, ctx: Dictionary) -> void:
	# Enriched Farm (-105, +92): 2 Greenhouses, Barn/Silo, Crop Rows, Moving Tractor & Animals
	for gz in [72.0, 81.0]:
		var gh := _box(parent, Vector3(13.0, 3.6, 6.2), Vector3(-130.0, 1.8, gz), Color(0.76, 0.90, 0.96, 0.62), 0.12, 0.25)
		(gh.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_reg(ctx, gh, 34.0, "Agricultural Greenhouse", true, 0.2)
	var barn := _box(parent, Vector3(12.0, 6.2, 9.5), Vector3(-130.0, 3.1, 96.0), Color(0.68, 0.22, 0.16), 0.85)
	_reg(ctx, barn, 25.0, "Farm Barn", true, 0.2)
	var silo := _cyl(parent, 2.2, 2.2, 11.5, Vector3(-138.0, 5.75, 96.0), Color(0.78, 0.80, 0.84), 0.35, 0.55, 12)
	_reg(ctx, silo, 28.0, "Grain Silo", true, 0.2)
	for ri in range(6):
		var row_m := _box(parent, Vector3(36.0, 0.28, 1.2), Vector3(-105.0, 0.2, 78.0 + float(ri) * 5.2), Color(0.24, 0.52, 0.18), 0.92)
		_reg(ctx, row_m, 23.0, "Irrigated Crop Row")
	# Moving Tractor
	var trac := Node3D.new(); trac.position = Vector3(-92.0, 0.1, 84.0)
	var tb := _box(trac, Vector3(2.2, 1.4, 3.8), Vector3(0, 1.0, 0), Color(0.84, 0.18, 0.14), 0.38, 0.4)
	_box(trac, Vector3(1.5, 1.2, 1.6), Vector3(0, 2.2, -0.4), Color(0.14, 0.18, 0.24), 0.15, 0.8)
	_add_anim_box(trac, Vector3(2.2, 2.5, 3.8), Vector3(0, 1.25, 0))
	parent.add_child(trac)
	_reg(ctx, tb, 58.0, "Farm Tractor")
	(ctx["anim_vehicles"] as Array).append({"node": trac, "route": "line", "p0": Vector3(-121.0, 0.1, 108.0), "p1": Vector3(-88.0, 0.1, 108.0), "spd": 0.055})
	# Grazing Animals (Cows / Sheep with warm thermal signatures)
	for ai in range(4):
		var ax := -116.0 + float(ai) * 6.5
		var an := Node3D.new(); an.position = Vector3(ax, 0.0, 113.0)
		var ab := _box(an, Vector3(0.75, 0.72, 1.45), Vector3(0, 0.55, 0), Color(0.92, 0.90, 0.85) if ai % 2 == 0 else Color(0.35, 0.24, 0.16), 0.9)
		_add_anim_box(an, Vector3(0.75, 0.72, 1.45), Vector3(0, 0.55, 0))
		parent.add_child(an)
		_reg(ctx, ab, 37.8, "Farm Animal #%d" % (ai + 1))
		(ctx["anim_people"] as Array).append({"node": an, "p0": Vector3(ax, 0, 112.0), "p1": Vector3(ax + 4.5, 0, 116.0), "spd": 0.04, "phase": float(ai) * 0.25})

static func build_quarry(parent: Node3D, ctx: Dictionary) -> void:
	# Industrial Quarry (0, -150): Stepped benches, gravel piles, crusher, excavator & moving dump truck
	var floor_q := _box(parent, Vector3(68.0, 0.14, 52.0), Vector3(0.0, 0.07, -150.0), Color(0.56, 0.52, 0.44), 0.95)
	_reg(ctx, floor_q, 28.0, "Quarry Floor")
	for bi in range(2):
		var bench := _box(parent, Vector3(58.0, 4.5, 7.0), Vector3(0.0, 2.25 + float(bi) * 4.0, -172.0 + float(bi) * 5.0), Color(0.50, 0.46, 0.40), 0.94)
		_reg(ctx, bench, 24.0, "Quarry Rock Bench", true, 0.2)
	for si in range(3):
		var sx := -18.0 + float(si) * 18.0
		var pile := _cyl(parent, 0.6, 5.2, 4.6, Vector3(sx, 2.3, -138.0), [Color(0.72, 0.64, 0.46), Color(0.52, 0.52, 0.54), Color(0.62, 0.56, 0.48)][si], 0.96, 0.0, 10)
		_reg(ctx, pile, 27.0, "Material Stockpile #%d" % (si + 1), true, 0.2)
	var crusher := _box(parent, Vector3(6.4, 5.2, 5.4), Vector3(14.0, 2.6, -154.0), Color(0.32, 0.36, 0.42), 0.48, 0.55)
	_reg(ctx, crusher, 54.0, "Quarry Rock Crusher", true, 0.25)
	var exc := _box(parent, Vector3(3.4, 2.6, 4.6), Vector3(-16.0, 1.4, -156.0), Color(0.95, 0.72, 0.06), 0.38, 0.45)
	_reg(ctx, exc, 58.0, "Quarry Excavator", true, 0.2)
	var boom := _box(parent, Vector3(0.6, 0.8, 6.2), Vector3(-16.0, 3.6, -153.0), Color(0.95, 0.72, 0.06), 0.38, 0.45)
	boom.rotation.x = -0.45
	_reg(ctx, boom, 34.0, "Excavator Boom", true, 0.15)
	# Moving Dump Truck
	var dtrk := Node3D.new(); dtrk.position = Vector3(-10.0, 0.1, -148.0)
	var dt_b := _box(dtrk, Vector3(3.2, 2.4, 6.4), Vector3(0, 1.35, 0), Color(0.92, 0.65, 0.08), 0.4, 0.4)
	_add_anim_box(dtrk, Vector3(3.2, 2.4, 6.4), Vector3(0, 1.35, 0))
	parent.add_child(dtrk)
	_reg(ctx, dt_b, 64.0, "Dump Truck")
	(ctx["anim_vehicles"] as Array).append({"node": dtrk, "route": "line", "p0": Vector3(-14.0, 0.1, -148.0), "p1": Vector3(10.0, 0.1, -148.0), "spd": 0.06})
	_add_person(parent, ctx, Vector3(-22.0, 0.1, -144.0), Vector3(-22.0, 0.1, -132.0), Color(0.96, 0.52, 0.10), 0.3, "Quarry Worker")

static func build_wildfire(parent: Node3D, ctx: Dictionary) -> void:
	# Enriched Wildfire Front (+102, +92): Charred earth, Fire Truck, Firefighters & Extra Flames
	var burn := _box(parent, Vector3(34.0, 0.08, 28.0), Vector3(102.0, 0.04, 92.0), Color(0.11, 0.09, 0.08), 0.98)
	_reg(ctx, burn, 46.0, "Charred Wildfire Ground")
	var ftrk := _box(parent, Vector3(2.8, 2.4, 7.2), Vector3(84.0, 1.25, 86.0), Color(0.84, 0.12, 0.12), 0.32, 0.42)
	_reg(ctx, ftrk, 62.0, "Firefighting Truck", true, 0.2)
	var fl_b := _box(parent, Vector3(1.2, 0.28, 0.35), Vector3(84.0, 2.6, 83.2), Color(0.2, 0.5, 1.0), 0.1)
	var flm := fl_b.material_override as StandardMaterial3D
	flm.emission_enabled = true; flm.emission = Color(0.2, 0.55, 1.0); flm.emission_energy_multiplier = 3.2
	(ctx["fx_nodes"] as Array).append(fl_b)
	for li in range(3):
		var lx := 95.0 + float(li) * 6.5
		var log_m := _cyl(parent, 0.35, 0.42, 4.8, Vector3(lx, 0.35, 96.0), Color(0.18, 0.10, 0.06), 0.95, 0.0, 8)
		log_m.rotation.z = PI * 0.5
		_reg(ctx, log_m, 162.0, "Smoldering Log #%d" % (li + 1), true, 0.1)
	_add_person(parent, ctx, Vector3(87.0, 0.0, 82.0), Vector3(92.0, 0.0, 96.0), Color(0.95, 0.80, 0.12), 0.4, "Firefighter #1")
	_add_person(parent, ctx, Vector3(91.0, 0.0, 79.0), Vector3(98.0, 0.0, 82.0), Color(0.95, 0.80, 0.12), 0.8, "Firefighter #2")


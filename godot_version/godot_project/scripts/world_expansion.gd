class_name WorldExpansion
extends RefCounted
## Large-scale map expansion zones for the 1200m x 1200m Enterprise Drone Simulator:
## Airfield, Downtown Skyscrapers, Oil Refinery, Logistics Rail Hub, Alpine Dam & Lake, Sports Stadium & Radome.

const WFx := preload("res://scripts/world_fx.gd")

static func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color, rough: float = 0.78, metal: float = 0.1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = size
	mi.mesh = bm
	mi.material_override = WFx.get_cached_mat(col, rough, metal)
	mi.position = pos
	var span := size.length()
	if span < 4.0:
		mi.visibility_range_end = 220.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif span < 18.0:
		mi.visibility_range_end = 420.0
	else:
		mi.visibility_range_end = 780.0
	parent.add_child(mi)
	return mi

static func _cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, col: Color, rough: float = 0.65, metal: float = 0.2, segs: int = 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = WFx.get_cached_mat(col, rough, metal)
	mi.position = pos
	if maxf(rt, rb) < 1.2 and h < 4.0:
		mi.visibility_range_end = 220.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif h < 16.0:
		mi.visibility_range_end = 440.0
	else:
		mi.visibility_range_end = 780.0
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

static func _add_static_cyl(parent: Node3D, r: float, h: float, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new(); sh.radius = r; sh.height = h
	cs.shape = sh; cs.position = pos
	sb.add_child(cs)
	parent.add_child(sb)

static func _add_static_box(parent: Node3D, sz: Vector3, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new(); sh.size = sz
	cs.shape = sh; cs.position = pos
	sb.add_child(cs)
	parent.add_child(sb)

static func _reg(ctx: Dictionary, mi: MeshInstance3D, temp_c: float, label: String, add_obs: bool = false, pad: float = 0.2) -> void:
	(ctx["thermal_objs"] as Array).append({"mesh": mi, "temp": temp_c, "label": label, "orig_mat": mi.material_override})
	if add_obs and mi.mesh != null:
		var aabb := mi.mesh.get_aabb()
		aabb.position += mi.position
		aabb = aabb.grow(pad)
		(ctx["obstacles"] as Array).append(aabb)

static func _night_bulb(parent: Node3D, ctx: Dictionary, pos: Vector3, col: Color, sz: Vector3 = Vector3(0.55, 0.45, 0.55), day_e: float = 0.0, night_e: float = 3.8, add_omni: bool = false, omni_r: float = 24.0) -> void:
	var b := _box(parent, sz, pos, col, 0.2, 0.0)
	var m := b.material_override as StandardMaterial3D
	m.emission_enabled = true; m.emission = col; m.emission_energy_multiplier = day_e
	(ctx["night_emissives"] as Array).append({"mat": m, "day_e": day_e, "night_e": night_e})
	(ctx["fx_nodes"] as Array).append(b)
	if add_omni:
		var lgt := OmniLight3D.new()
		lgt.light_color = col; lgt.light_energy = 2.8; lgt.omni_range = omni_r
		lgt.position = pos - Vector3(0, 0.6, 0); lgt.visible = false
		parent.add_child(lgt)
		(ctx["night_lights"] as Array).append(lgt)

static func _person(parent: Node3D, ctx: Dictionary, p0: Vector3, p1: Vector3, col: Color, phase: float, lbl: String) -> void:
	var p := Node3D.new(); p.position = p0
	var b := _cyl(p, 0.24, 0.30, 1.12, Vector3(0, 0.85, 0), col, 0.75, 0.0, 8)
	var hd := _cyl(p, 0.18, 0.18, 0.32, Vector3(0, 1.56, 0), Color(0.92, 0.74, 0.56), 0.65, 0.0, 8)
	var pab := AnimatableBody3D.new()
	var pcs := CollisionShape3D.new()
	var psh := CapsuleShape3D.new(); psh.radius = 0.28; psh.height = 1.65
	pcs.shape = psh; pcs.position = Vector3(0, 0.88, 0)
	pab.add_child(pcs); p.add_child(pab)
	parent.add_child(p)
	_reg(ctx, b, 36.8, lbl); _reg(ctx, hd, 36.5, lbl)
	(ctx["anim_people"] as Array).append({"node": p, "p0": p0, "p1": p1, "spd": 0.065, "phase": phase})

static func build_airfield(parent: Node3D, ctx: Dictionary) -> void:
	# Regional Airfield (+280, +15): 144m Runway, Control Tower, 2 Corrugated Hangars, Light Aircraft, Fuel Truck
	var rwy_tex := WFx.make_runway_tex()
	var rwy := _box(parent, Vector3(144.0, 0.07, 18.0), Vector3(280.0, 0.04, 15.0), Color.WHITE, 0.84, 0.02)
	var rmat := StandardMaterial3D.new(); rmat.albedo_texture = rwy_tex; rmat.roughness = 0.84
	rwy.material_override = rmat
	_reg(ctx, rwy, 31.0, "Airfield Runway 09/27")
	for rx in range(-64, 72, 16):
		_night_bulb(parent, ctx, Vector3(280.0 + float(rx), 0.32, 5.2), Color(0.98, 0.94, 0.75), Vector3(0.32, 0.35, 0.32), 0.3, 3.2)
		_night_bulb(parent, ctx, Vector3(280.0 + float(rx), 0.32, 24.8), Color(0.98, 0.94, 0.75), Vector3(0.32, 0.35, 0.32), 0.3, 3.2)
	# Apron
	var apron := _box(parent, Vector3(72.0, 0.06, 36.0), Vector3(270.0, 0.035, -18.0), Color(0.28, 0.30, 0.34), 0.88)
	_reg(ctx, apron, 28.0, "Airfield Apron")
	# 2 Corrugated Metal Hangars
	var hg_pbr := WFx.make_corrugated_pbr(Color(0.56, 0.62, 0.68))
	var hg_mat := StandardMaterial3D.new(); hg_mat.albedo_texture = hg_pbr["albedo"]; hg_mat.roughness = 0.45; hg_mat.metallic = 0.48
	WFx.apply_pbr_maps(hg_mat, hg_pbr, 0.8)
	hg_mat.uv1_scale = Vector3(3, 2, 1); hg_mat.uv1_triplanar = true
	for hx in [248.0, 294.0]:
		var hg := _box(parent, Vector3(26.0, 10.5, 22.0), Vector3(hx, 5.25, -44.0), Color.WHITE, 0.45, 0.48)
		hg.material_override = hg_mat
		_reg(ctx, hg, 26.0, "Aircraft Hangar", true, 0.25)
		_box(parent, Vector3(18.0, 6.8, 0.3), Vector3(hx, 3.4, -32.9), Color(0.10, 0.14, 0.20), 0.35, 0.6)
	# ATC Control Tower
	var twr := _box(parent, Vector3(6.8, 24.0, 6.8), Vector3(222.0, 12.0, -32.0), Color(0.84, 0.86, 0.89), 0.72, 0.1)
	_reg(ctx, twr, 23.0, "ATC Control Tower", true, 0.25)
	var cab := _cyl(parent, 5.4, 4.2, 4.4, Vector3(222.0, 26.0, -32.0), Color(0.10, 0.24, 0.36), 0.08, 0.88, 8)
	_reg(ctx, cab, 26.0, "ATC Glass Cab", true, 0.2)
	_night_bulb(parent, ctx, Vector3(222.0, 29.2, -32.0), Color(1.0, 0.16, 0.14), Vector3(0.65, 0.65, 0.65), 1.4, 4.5, true, 20.0)
	# Parked Light Twin-Prop Aircraft on Apron
	var plane := Node3D.new(); plane.position = Vector3(270.0, 0.1, -14.0)
	var fus := _cyl(plane, 0.95, 0.72, 11.2, Vector3(0, 1.55, 0), Color(0.95, 0.96, 0.98), 0.26, 0.35, 12)
	fus.rotation.z = PI * 0.5
	var wing := _box(plane, Vector3(2.1, 0.22, 14.5), Vector3(0.3, 1.75, 0), Color(0.94, 0.95, 0.97), 0.28, 0.30)
	_box(plane, Vector3(1.5, 2.5, 0.24), Vector3(-5.1, 2.6, 0), Color(0.14, 0.44, 0.78), 0.30, 0.25)
	var eng_l := _cyl(plane, 0.42, 0.42, 1.8, Vector3(1.3, 1.65, -2.6), Color(0.82, 0.84, 0.87), 0.3, 0.5, 10); eng_l.rotation.z = PI * 0.5
	var eng_r := _cyl(plane, 0.42, 0.42, 1.8, Vector3(1.3, 1.65, 2.6), Color(0.82, 0.84, 0.87), 0.3, 0.5, 10); eng_r.rotation.z = PI * 0.5
	_add_anim_box(plane, Vector3(11.2, 1.9, 1.9), Vector3(0, 1.55, 0))
	_add_anim_box(plane, Vector3(2.1, 0.3, 14.5), Vector3(0.3, 1.75, 0))
	_add_anim_box(plane, Vector3(1.5, 2.5, 0.24), Vector3(-5.1, 2.6, 0))
	_add_anim_box(plane, Vector3(1.8, 0.85, 0.85), Vector3(1.3, 1.65, -2.6))
	_add_anim_box(plane, Vector3(1.8, 0.85, 0.85), Vector3(1.3, 1.65, 2.6))
	parent.add_child(plane)
	_reg(ctx, fus, 24.0, "Parked Aircraft Fuselage")
	_reg(ctx, wing, 25.0, "Aircraft Wing")
	_reg(ctx, eng_l, 48.0, "Warm Aircraft Engine L")
	_reg(ctx, eng_r, 46.0, "Warm Aircraft Engine R")
	# Moving Fuel Truck + Technician
	var ft := Node3D.new(); ft.position = Vector3(240.0, 0.06, -4.0)
	var ftb := _box(ft, Vector3(5.6, 1.9, 2.4), Vector3(0, 1.25, 0), Color(0.96, 0.72, 0.08), 0.34, 0.35)
	_add_anim_box(ft, Vector3(5.6, 1.9, 2.4), Vector3(0, 1.25, 0))
	parent.add_child(ft)
	_reg(ctx, ftb, 56.0, "Airport Fuel Truck")
	(ctx["anim_vehicles"] as Array).append({"node": ft, "route": "line", "p0": Vector3(236.0, 0.06, -5.0), "p1": Vector3(312.0, 0.06, -5.0), "spd": 0.055, "yaw_off": PI * 0.5})
	_person(parent, ctx, Vector3(262.0, 0.0, -24.0), Vector3(286.0, 0.0, -24.0), Color(0.98, 0.52, 0.12), 0.2, "Ground Crew")

static func build_downtown(parent: Node3D, ctx: Dictionary) -> void:
	# Expanded Downtown Skyscraper District (-268, -20): 8 High-Rises + Plaza + Night Lights + Traffic
	var plaza := _box(parent, Vector3(132.0, 0.06, 146.0), Vector3(-268.0, 0.03, -20.0), Color(0.32, 0.34, 0.38), 0.88)
	_reg(ctx, plaza, 27.0, "Downtown District Plaza")
	var towers := [
		{"p": Vector3(-232.0, 0, -48.0), "s": Vector3(20.0, 48.0, 18.0), "w": Color(0.45, 0.52, 0.60), "g": Color(0.10, 0.30, 0.48)},
		{"p": Vector3(-268.0, 0, -56.0), "s": Vector3(22.0, 62.0, 20.0), "w": Color(0.50, 0.56, 0.64), "g": Color(0.12, 0.36, 0.56)},
		{"p": Vector3(-308.0, 0, -46.0), "s": Vector3(18.0, 42.0, 18.0), "w": Color(0.66, 0.60, 0.52), "g": Color(0.16, 0.26, 0.36)},
		{"p": Vector3(-228.0, 0, 32.0), "s": Vector3(18.0, 34.0, 16.0), "w": Color(0.58, 0.62, 0.66), "g": Color(0.14, 0.28, 0.44)},
		{"p": Vector3(-266.0, 0, 34.0), "s": Vector3(22.0, 54.0, 18.0), "w": Color(0.40, 0.48, 0.56), "g": Color(0.08, 0.32, 0.52)},
		{"p": Vector3(-304.0, 0, 30.0), "s": Vector3(20.0, 38.0, 18.0), "w": Color(0.68, 0.64, 0.58), "g": Color(0.18, 0.28, 0.36)},
		{"p": Vector3(-254.0, 0, -18.0), "s": Vector3(15.0, 28.0, 14.0), "w": Color(0.52, 0.58, 0.64), "g": Color(0.12, 0.30, 0.46)},
		{"p": Vector3(-296.0, 0, -16.0), "s": Vector3(16.0, 46.0, 15.0), "w": Color(0.48, 0.54, 0.62), "g": Color(0.10, 0.34, 0.50)},
	]
	for ti in range(towers.size()):
		var t: Dictionary = towers[ti]
		var sz: Vector3 = t["s"]; var tp: Vector3 = t["p"]
		var m := _box(parent, sz, tp + Vector3(0, sz.y * 0.5, 0), Color.WHITE, 0.24, 0.36)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_texture = WFx.make_facade_tex(t["w"], t["g"])
		fmat.uv1_scale = Vector3(4, 3, 1); fmat.uv1_triplanar = true; fmat.roughness = 0.22; fmat.metallic = 0.38
		m.material_override = fmat
		_reg(ctx, m, 22.0 + float(ti % 3) * 1.5, "Skyscraper #%d" % (ti + 1), true, 0.3)
		# Roof crown + HVAC + aviation strobe on tall towers
		_box(parent, Vector3(sz.x + 0.8, 1.1, sz.z + 0.8), tp + Vector3(0, sz.y + 0.55, 0), Color(0.22, 0.25, 0.30), 0.6, 0.25)
		var hv := _box(parent, Vector3(3.6, 1.8, 2.8), tp + Vector3(0, sz.y + 1.9, 0), Color(0.80, 0.83, 0.86), 0.45, 0.4)
		_reg(ctx, hv, 58.0 + float(ti) * 1.2, "Tower Roof HVAC", true, 0.15)
		if sz.y >= 42.0:
			_cyl(parent, 0.14, 0.24, 9.0, tp + Vector3(0, sz.y + 5.5, 0), Color(0.76, 0.80, 0.84), 0.35, 0.6, 6)
			_add_static_cyl(parent, 0.22, 9.0, tp + Vector3(0, sz.y + 5.5, 0))
			_night_bulb(parent, ctx, tp + Vector3(0, sz.y + 10.2, 0), Color(1.0, 0.12, 0.12), Vector3(0.75, 0.75, 0.75), 1.0, 4.5)
		for fy in range(8, int(sz.y) - 4, 9):
			_night_bulb(parent, ctx, tp + Vector3(0, float(fy), 0), Color(1.0, 0.86, 0.55), Vector3(sz.x + 0.16, 1.1, sz.z * 0.72), 0.0, 1.45)
	# Downtown Traffic & Pedestrians
	var dcar := Node3D.new(); dcar.position = Vector3(-278.0, 0.06, -40.0)
	var dcb := _box(dcar, Vector3(2.2, 1.4, 4.6), Vector3(0, 0.82, 0), Color(0.88, 0.22, 0.18), 0.28, 0.46)
	_add_anim_box(dcar, Vector3(2.2, 1.4, 4.6), Vector3(0, 0.82, 0))
	parent.add_child(dcar)
	_reg(ctx, dcb, 50.0, "Downtown Taxi")
	(ctx["anim_vehicles"] as Array).append({"node": dcar, "route": "line", "p0": Vector3(-278.0, 0.06, -72.0), "p1": Vector3(-278.0, 0.06, 48.0), "spd": 0.065})
	_person(parent, ctx, Vector3(-242.0, 0.0, -30.0), Vector3(-242.0, 0.0, 22.0), Color(0.24, 0.72, 0.94), 0.15, "Downtown Pedestrian #1")
	_person(parent, ctx, Vector3(-284.0, 0.0, 22.0), Vector3(-284.0, 0.0, -30.0), Color(0.95, 0.65, 0.18), 0.65, "Downtown Pedestrian #2")

static func build_refinery(parent: Node3D, ctx: Dictionary) -> void:
	# Oil Refinery & Tank Farm (-255, +145): 6 Storage Tanks, 2 Flare Stacks (210°C), Cooling Tower, Pump House
	var pad := _box(parent, Vector3(132.0, 0.16, 112.0), Vector3(-255.0, 0.08, 145.0), Color(0.42, 0.43, 0.45), 0.92)
	_reg(ctx, pad, 27.0, "Refinery Concrete Bund")
	for row in range(2):
		for col_i in range(3):
			var tx := -295.0 + float(col_i) * 32.0
			var tz := 122.0 + float(row) * 34.0
			var tk := _cyl(parent, 10.5, 10.5, 13.0, Vector3(tx, 6.5, tz), Color(0.88, 0.90, 0.92), 0.34, 0.42, 18)
			_reg(ctx, tk, 88.0 if (row == 0 and col_i == 1) else 29.0, "OVERHEATING TANK LEAK" if (row == 0 and col_i == 1) else "Storage Tank", true, 0.25)
			_cyl(parent, 10.9, 10.9, 0.8, Vector3(tx, 13.2, tz), Color(0.76, 0.22, 0.18) if (row == 0 and col_i == 1) else Color(0.55, 0.60, 0.66), 0.4, 0.4, 18)
	# 2 Tall Flare Stacks with thermal flame tips (210°C)
	for fx in [-220.0, -206.0]:
		var st := _cyl(parent, 0.75, 1.35, 38.0, Vector3(fx, 19.0, 178.0), Color(0.38, 0.40, 0.44), 0.45, 0.65, 10)
		_reg(ctx, st, 48.0, "Refinery Flare Stack", true, 0.25)
		var fl := _cyl(parent, 0.05, 1.65, 4.6, Vector3(fx, 40.3, 178.0), Color(1.0, 0.42, 0.05), 0.1)
		var fm := fl.material_override as StandardMaterial3D
		fm.emission_enabled = true; fm.emission = Color(1.0, 0.45, 0.05); fm.emission_energy_multiplier = 4.2
		_reg(ctx, fl, 210.0, "ACTIVE GAS FLARE")
		_night_bulb(parent, ctx, Vector3(fx, 39.2, 178.0), Color(1.0, 0.55, 0.15), Vector3(1.0, 1.0, 1.0), 1.5, 4.2, true, 32.0)
	var pump := _box(parent, Vector3(18.0, 7.5, 12.0), Vector3(-255.0, 3.75, 182.0), Color(0.54, 0.58, 0.62), 0.6, 0.35)
	_reg(ctx, pump, 62.0, "Refinery Pump House", true, 0.2)
	_person(parent, ctx, Vector3(-280.0, 0.1, 140.0), Vector3(-230.0, 0.1, 140.0), Color(0.95, 0.45, 0.08), 0.35, "Refinery Inspector")

static func build_logistics(parent: Node3D, ctx: Dictionary) -> void:
	# Logistics Mega-Hub & Rail Freight Yard (+235, +225)
	var yard := _box(parent, Vector3(156.0, 0.12, 108.0), Vector3(235.0, 0.06, 225.0), Color(0.30, 0.32, 0.35), 0.90)
	_reg(ctx, yard, 28.0, "Logistics Rail Yard")
	var cl_pbr := WFx.make_corrugated_pbr(Color(0.76, 0.79, 0.84))
	var cl_mat := StandardMaterial3D.new(); cl_mat.albedo_texture = cl_pbr["albedo"]; cl_mat.roughness = 0.48; cl_mat.metallic = 0.40
	WFx.apply_pbr_maps(cl_mat, cl_pbr, 0.75); cl_mat.uv1_scale = Vector3(4, 2, 1); cl_mat.uv1_triplanar = true
	for wx in [198.0, 268.0]:
		var wh := _box(parent, Vector3(54.0, 12.5, 32.0), Vector3(wx, 6.25, 198.0), Color.WHITE, 0.48, 0.40)
		wh.material_override = cl_mat
		_reg(ctx, wh, 25.0, "Distribution Hub", true, 0.25)
		var hv := _box(parent, Vector3(6.5, 2.0, 4.2), Vector3(wx, 13.5, 198.0), Color(0.82, 0.85, 0.88), 0.42, 0.4)
		_reg(ctx, hv, 58.0, "Logistics HVAC Array", true, 0.15)
	# 12 Stacked Corrugated Containers (including cold reefers)
	var ccols := [Color(0.78, 0.20, 0.16), Color(0.14, 0.46, 0.76), Color(0.18, 0.60, 0.34), Color(0.88, 0.60, 0.12)]
	for ci in range(12):
		var row_c := ci / 6
		var col_c := ci % 6
		var ctn := _box(parent, Vector3(11.5, 2.7, 2.6), Vector3(190.0 + float(col_c) * 14.0, 1.45 + float(row_c) * 2.8, 240.0), ccols[ci % ccols.size()], 0.50, 0.45)
		_reg(ctx, ctn, 6.5 if ci % 5 == 0 else 35.0, "Reefer Container" if ci % 5 == 0 else "Freight Container", true, 0.15)
	# Rail Freight Line + Locomotive (68°C) + 4 Cargo Wagons
	_box(parent, Vector3(148.0, 0.18, 3.2), Vector3(235.0, 0.12, 260.0), Color(0.28, 0.24, 0.20), 0.96)
	var loco := _box(parent, Vector3(14.5, 4.0, 3.0), Vector3(188.0, 2.2, 260.0), Color(0.86, 0.24, 0.12), 0.35, 0.45)
	_reg(ctx, loco, 68.0, "Diesel Locomotive", true, 0.2)
	for wi in range(4):
		var wag := _box(parent, Vector3(13.5, 3.4, 2.9), Vector3(205.0 + float(wi) * 15.0, 1.9, 260.0), ccols[(wi + 1) % ccols.size()], 0.55, 0.4)
		_reg(ctx, wag, 26.0, "Freight Wagon #%d" % (wi + 1), true, 0.15)
	# Moving Semi-Truck
	var trk := Node3D.new(); trk.position = Vector3(180.0, 0.08, 224.0)
	var trb := _box(trk, Vector3(10.5, 2.8, 2.6), Vector3(0, 1.6, 0), Color(0.95, 0.96, 0.98), 0.38, 0.32)
	_box(trk, Vector3(2.8, 2.4, 2.5), Vector3(6.8, 1.4, 0), Color(0.16, 0.42, 0.78), 0.30, 0.45)
	_add_anim_box(trk, Vector3(13.5, 2.8, 2.6), Vector3(1.5, 1.5, 0))
	parent.add_child(trk)
	_reg(ctx, trb, 54.0, "Logistics Semi-Truck")
	(ctx["anim_vehicles"] as Array).append({"node": trk, "route": "line", "p0": Vector3(175.0, 0.08, 224.0), "p1": Vector3(295.0, 0.08, 224.0), "spd": 0.048, "yaw_off": PI * 0.5})

static func build_alpine_dam(parent: Node3D, ctx: Dictionary) -> void:
	# NE Valley Alpine Lake + Concrete Gravity Dam + Powerhouse + Pier + Lodge (+285, -225)
	var lake := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(118.0, 98.0); pm.subdivide_width = 24; pm.subdivide_depth = 20
	lake.mesh = pm; lake.material_override = WFx.make_water_shader_mat()
	lake.position = Vector3(285.0, -0.35, -225.0)
	parent.add_child(lake)
	_reg(ctx, lake, 9.5, "Alpine Mountain Lake")
	# Concrete Dam Wall on south rim
	var dam := _box(parent, Vector3(72.0, 14.0, 6.2), Vector3(285.0, 5.8, -172.0), Color(0.62, 0.64, 0.66), 0.88, 0.05)
	_reg(ctx, dam, 20.0, "Hydro Concrete Dam", true, 0.25)
	var ph := _box(parent, Vector3(16.0, 8.2, 12.0), Vector3(285.0, 4.1, -162.0), Color(0.74, 0.76, 0.78), 0.75, 0.15)
	_reg(ctx, ph, 52.0, "Hydroelectric Powerhouse", true, 0.2)
	# Wooden Pier & Moored Boat
	_box(parent, Vector3(3.4, 0.35, 16.0), Vector3(256.0, 0.35, -198.0), Color(0.46, 0.30, 0.18), 0.92)
	_add_static_box(parent, Vector3(3.4, 0.35, 16.0), Vector3(256.0, 0.35, -198.0))
	var lodge := _box(parent, Vector3(11.0, 5.0, 8.5), Vector3(236.0, 2.5, -192.0), Color(0.52, 0.34, 0.22), 0.92)
	_reg(ctx, lodge, 24.0, "Alpine Ranger Cabin", true, 0.2)
	var ch := _box(parent, Vector3(1.1, 2.2, 1.1), Vector3(240.0, 5.8, -192.0), Color(0.45, 0.32, 0.26), 0.9)
	_reg(ctx, ch, 41.0, "Cabin Chimney", true, 0.1)
	# Radar Dome Security Compound (-200, -145)
	var rpad := _box(parent, Vector3(34.0, 0.15, 34.0), Vector3(-200.0, 0.08, -145.0), Color(0.40, 0.42, 0.45), 0.92)
	_reg(ctx, rpad, 26.0, "Radar Station Compound")
	var rbase := _cyl(parent, 5.2, 6.2, 10.5, Vector3(-200.0, 5.25, -145.0), Color(0.76, 0.79, 0.82), 0.55, 0.2, 14)
	_reg(ctx, rbase, 24.0, "Radar Tower Base", true, 0.25)
	var dome := MeshInstance3D.new()
	var dsm := SphereMesh.new(); dsm.radius = 6.2; dsm.height = 12.4; dsm.radial_segments = 18; dsm.rings = 10
	dome.mesh = dsm
	var dmat := StandardMaterial3D.new(); dmat.albedo_color = Color(0.95, 0.96, 0.98); dmat.roughness = 0.28; dmat.metallic = 0.05
	dome.material_override = dmat; dome.position = Vector3(-200.0, 14.5, -145.0)
	parent.add_child(dome)
	_reg(ctx, dome, 21.0, "Doppler Radar Dome", true, 0.25)

static func build_sports(parent: Node3D, ctx: Dictionary) -> void:
	# Soccer Stadium / Sports Complex (-135, +235): Striped Pitch, Stands, 4 Floodlight Pylons & Players
	var pitch := _box(parent, Vector3(68.0, 0.12, 44.0), Vector3(-135.0, 0.08, 235.0), Color.WHITE, 0.88)
	var pmat := StandardMaterial3D.new(); pmat.albedo_texture = WFx.make_pitch_tex(); pmat.roughness = 0.88
	pitch.material_override = pmat
	_reg(ctx, pitch, 24.0, "Stadium Turf Pitch")
	for sz in [207.0, 263.0]:
		var stand := _box(parent, Vector3(58.0, 7.2, 10.0), Vector3(-135.0, 3.6, sz), Color(0.62, 0.65, 0.70), 0.82)
		_reg(ctx, stand, 25.0, "Stadium Bleachers", true, 0.2)
	for lx in [-172.0, -98.0]:
		for lz in [209.0, 261.0]:
			var pole := _cyl(parent, 0.35, 0.52, 22.0, Vector3(lx, 11.0, lz), Color(0.70, 0.74, 0.78), 0.4, 0.6, 8)
			_reg(ctx, pole, 21.0, "Stadium Floodlight Pole", true, 0.2)
			_night_bulb(parent, ctx, Vector3(lx, 22.6, lz), Color(0.95, 0.98, 1.0), Vector3(2.8, 1.2, 1.2), 0.4, 4.8, true, 42.0)
	_person(parent, ctx, Vector3(-152.0, 0.15, 228.0), Vector3(-118.0, 0.15, 242.0), Color(0.18, 0.55, 0.94), 0.2, "Athlete #1")
	_person(parent, ctx, Vector3(-118.0, 0.15, 228.0), Vector3(-152.0, 0.15, 242.0), Color(0.92, 0.22, 0.22), 0.7, "Athlete #2")

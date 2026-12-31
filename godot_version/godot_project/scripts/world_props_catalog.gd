class_name WorldPropsCatalog
extends RefCounted
## Procedural CC0 / code-generated 3D reusable prop scenes (.tscn) for 8 categories:
## Industry, Infrastructure, Transport, Nature, Life, Training, Inspection, Rescue.
## Each prop includes simplified collision, LOD visibility_range_end, and thermal temperature.

const WFx := preload("res://scripts/world_fx.gd")
const PROPS_DIR := "res://scenes/props"

static func _is_clear(p: Vector3) -> bool:
	# Keep helipad, main road corridors & core mission zones completely clear
	if Vector2(p.x, p.z).length() < 24.0: return false
	if absf(p.x) < 15.0 or absf(p.z) < 15.0: return false
	if p.x > -68.0 and p.x < -10.0 and p.z > -70.0 and p.z < -20.0: return false # Solar
	if p.x > 18.0 and p.x < 68.0 and p.z > -65.0 and p.z < -18.0: return false # Substation
	if p.x > -60.0 and p.x < -18.0 and p.z > 20.0 and p.z < 52.0: return false # Warehouse
	if p.x > 36.0 and p.x < 64.0 and p.z > 30.0 and p.z < 58.0: return false # SAR
	return true

static func _mk_mesh_box(parent: Node3D, sz: Vector3, pos: Vector3, col: Color, rough: float = 0.7, metal: float = 0.2, vis_end: float = 360.0, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm
	mi.material_override = WFx.get_cached_mat(col, rough, metal)
	mi.position = pos
	mi.rotation = rot
	mi.visibility_range_end = vis_end
	if sz.length() < 3.5:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _mk_mesh_cyl(parent: Node3D, rt: float, rb: float, h: float, pos: Vector3, col: Color, rough: float = 0.65, metal: float = 0.3, segs: int = 12, vis_end: float = 360.0, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = rt; cm.bottom_radius = rb; cm.height = h; cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = WFx.get_cached_mat(col, rough, metal)
	mi.position = pos
	mi.rotation = rot
	mi.visibility_range_end = vis_end
	if maxf(rt, rb) < 1.2 and h < 4.0:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _add_box_col(parent: Node3D, sz: Vector3, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new(); sh.size = sz
	cs.shape = sh; cs.position = pos
	sb.add_child(cs)
	parent.add_child(sb)

static func _add_anim_box_col(parent: Node3D, sz: Vector3, pos: Vector3) -> void:
	var ab := AnimatableBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new(); sh.size = sz
	cs.shape = sh; cs.position = pos
	ab.add_child(cs)
	parent.add_child(ab)

static func _add_cyl_col(parent: Node3D, r: float, h: float, pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new(); sh.radius = r; sh.height = h
	cs.shape = sh; cs.position = pos
	sb.add_child(cs)
	parent.add_child(sb)

static func _add_cap_col(parent: Node3D, r: float, h: float, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CapsuleShape3D.new(); sh.radius = r; sh.height = h
	cs.shape = sh; cs.position = pos; cs.rotation = rot
	sb.add_child(cs)
	parent.add_child(sb)

static func _reg_prop(ctx: Dictionary, mi: MeshInstance3D, temp_c: float, label: String) -> void:
	(ctx["thermal_objs"] as Array).append({"mesh": mi, "temp": temp_c, "label": label, "orig_mat": mi.material_override})

static func _save_reusable_scene(node: Node3D, fname: String) -> void:
	if not DirAccess.dir_exists_absolute(PROPS_DIR):
		DirAccess.make_dir_recursive_absolute(PROPS_DIR)
	var path := "%s/%s.tscn" % [PROPS_DIR, fname]
	if FileAccess.file_exists(path):
		return
	var ps := PackedScene.new()
	for ch in node.get_children():
		ch.owner = node
		for gch in ch.get_children():
			gch.owner = node
	if ps.pack(node) == OK:
		ResourceSaver.save(ps, path)

static func build_all(parent: Node3D, ctx: Dictionary) -> Dictionary:
	var anim_cyclists: Array = []
	var anim_helis: Array = []

	# 1. INDUSTRY: Industrial Silos & Pipe Rack
	var silo_pos := Vector3(-165.0, 0.0, 125.0)
	if _is_clear(silo_pos):
		var silo_n := Node3D.new(); silo_n.name = "IndustrialSilo"; silo_n.position = silo_pos
		for sx in [-4.5, 0.0, 4.5]:
			var s_body := _mk_mesh_cyl(silo_n, 2.0, 2.0, 14.0, Vector3(sx, 7.0, 0), Color(0.76, 0.78, 0.81), 0.35, 0.75, 14, 520.0)
			_mk_mesh_cyl(silo_n, 0.2, 2.0, 2.2, Vector3(sx, 15.1, 0), Color(0.62, 0.65, 0.68), 0.4, 0.7, 14, 420.0)
			_reg_prop(ctx, s_body, 34.0, "Industrial Silo")
		_mk_mesh_box(silo_n, Vector3(12.0, 0.9, 1.2), Vector3(0, 15.8, 0), Color(0.45, 0.48, 0.52), 0.45, 0.7, 420.0)
		_add_box_col(silo_n, Vector3(13.0, 16.0, 4.2), Vector3(0, 8.0, 0))
		parent.add_child(silo_n)
		_save_reusable_scene(silo_n, "industrial_silo")

	var piperack_pos := Vector3(-185.0, 0.0, 92.0)
	if _is_clear(piperack_pos):
		var pr_n := Node3D.new(); pr_n.name = "PipeRack"; pr_n.position = piperack_pos
		for pz in [-12.0, 0.0, 12.0]:
			_mk_mesh_box(pr_n, Vector3(4.5, 5.2, 0.5), Vector3(0, 2.6, pz), Color(0.48, 0.50, 0.54), 0.5, 0.6, 360.0)
		for px in [-1.4, 0.0, 1.4]:
			var pipe := _mk_mesh_cyl(pr_n, 0.35, 0.35, 28.0, Vector3(px, 4.8, 0), Color(0.72, 0.74, 0.76), 0.3, 0.85, 10, 380.0, Vector3(PI * 0.5, 0, 0))
			_reg_prop(ctx, pipe, 68.0 if px == 0.0 else 38.0, "Hot Process Pipe" if px == 0.0 else "Pipeline")
		_add_box_col(pr_n, Vector3(4.6, 5.5, 28.0), Vector3(0, 2.75, 0))
		parent.add_child(pr_n)
		_save_reusable_scene(pr_n, "pipe_rack")

	# 2. INFRASTRUCTURE: Water Tower & Railway Tunnel Portal
	var wt_pos := Vector3(-158.0, 0.0, -68.0)
	if _is_clear(wt_pos):
		var wt_n := Node3D.new(); wt_n.name = "WaterTower"; wt_n.position = wt_pos
		for lx in [-2.2, 2.2]:
			for lz in [-2.2, 2.2]:
				_mk_mesh_cyl(wt_n, 0.24, 0.32, 16.0, Vector3(lx, 8.0, lz), Color(0.55, 0.58, 0.62), 0.45, 0.75, 8, 520.0)
		var wt_tank := _mk_mesh_cyl(wt_n, 4.2, 4.2, 5.5, Vector3(0, 18.5, 0), Color(0.84, 0.86, 0.89), 0.38, 0.45, 16, 620.0)
		_mk_mesh_cyl(wt_n, 0.2, 4.3, 2.4, Vector3(0, 22.4, 0), Color(0.22, 0.48, 0.72), 0.42, 0.35, 16, 520.0)
		_reg_prop(ctx, wt_tank, 16.0, "Water Tower Tank")
		_add_box_col(wt_n, Vector3(8.5, 23.0, 8.5), Vector3(0, 11.5, 0))
		parent.add_child(wt_n)
		_save_reusable_scene(wt_n, "water_tower")

	var tun_pos := Vector3(235.0, 0.0, 148.0)
	if _is_clear(tun_pos):
		var tun_n := Node3D.new(); tun_n.name = "RailTunnel"; tun_n.position = tun_pos
		var t_wall_l := _mk_mesh_box(tun_n, Vector3(2.2, 7.2, 18.0), Vector3(-4.2, 3.6, 0), Color(0.54, 0.56, 0.58), 0.88, 0.0, 480.0)
		_mk_mesh_box(tun_n, Vector3(2.2, 7.2, 18.0), Vector3(4.2, 3.6, 0), Color(0.54, 0.56, 0.58), 0.88, 0.0, 480.0)
		_mk_mesh_box(tun_n, Vector3(10.6, 2.2, 18.0), Vector3(0, 8.2, 0), Color(0.48, 0.50, 0.53), 0.90, 0.0, 480.0)
		_reg_prop(ctx, t_wall_l, 19.0, "Rail Tunnel Portal")
		# Open passable tunnel: 2 side walls + roof
		_add_box_col(tun_n, Vector3(2.2, 7.2, 18.0), Vector3(-4.2, 3.6, 0))
		_add_box_col(tun_n, Vector3(2.2, 7.2, 18.0), Vector3(4.2, 3.6, 0))
		_add_box_col(tun_n, Vector3(10.6, 2.2, 18.0), Vector3(0, 8.2, 0))
		parent.add_child(tun_n)
		_save_reusable_scene(tun_n, "rail_tunnel")

	# 3. TRANSPORT: Utility Helicopter (Airfield Apron) & Transit Bus
	var heli_pos := Vector3(248.0, 0.0, 26.0)
	if _is_clear(heli_pos):
		var hl_n := Node3D.new(); hl_n.name = "UtilityHelicopter"; hl_n.position = heli_pos
		var h_fuse := _mk_mesh_box(hl_n, Vector3(2.2, 1.8, 5.4), Vector3(0, 1.4, 0), Color(0.86, 0.22, 0.18), 0.32, 0.55, 420.0)
		_mk_mesh_box(hl_n, Vector3(0.5, 0.55, 4.8), Vector3(0, 1.5, 4.8), Color(0.86, 0.22, 0.18), 0.35, 0.55, 380.0)
		for sx in [-1.0, 1.0]:
			_mk_mesh_cyl(hl_n, 0.06, 0.06, 4.4, Vector3(sx, 0.15, 0), Color(0.25, 0.28, 0.32), 0.4, 0.8, 8, 260.0, Vector3(PI * 0.5, 0, 0))
		var rotor_h := Node3D.new(); rotor_h.position = Vector3(0, 2.6, 0)
		_mk_mesh_box(rotor_h, Vector3(9.4, 0.06, 0.34), Vector3.ZERO, Color(0.14, 0.16, 0.18), 0.4, 0.3, 380.0)
		_mk_mesh_box(rotor_h, Vector3(0.34, 0.06, 9.4), Vector3.ZERO, Color(0.14, 0.16, 0.18), 0.4, 0.3, 380.0)
		hl_n.add_child(rotor_h)
		_reg_prop(ctx, h_fuse, 42.0, "Rescue Helicopter")
		_add_box_col(hl_n, Vector3(3.2, 2.8, 9.5), Vector3(0, 1.4, 1.2))
		parent.add_child(hl_n)
		anim_helis.append(rotor_h)
		_save_reusable_scene(hl_n, "utility_helicopter")

	var bus_pos := Vector3(-130.0, 0.0, -42.0)
	if _is_clear(bus_pos):
		var bus_n := Node3D.new(); bus_n.name = "TransitBus"; bus_n.position = bus_pos
		var b_body := _mk_mesh_box(bus_n, Vector3(2.5, 2.9, 10.6), Vector3(0, 1.75, 0), Color(0.16, 0.48, 0.84), 0.35, 0.4, 380.0)
		_mk_mesh_box(bus_n, Vector3(2.54, 1.0, 9.6), Vector3(0, 2.1, 0), Color(0.08, 0.14, 0.22), 0.08, 0.2, 320.0)
		_reg_prop(ctx, b_body, 38.0, "City Transit Bus")
		_add_anim_box_col(bus_n, Vector3(2.6, 3.1, 10.8), Vector3(0, 1.6, 0))
		parent.add_child(bus_n)
		(ctx["anim_vehicles"] as Array).append({"node": bus_n, "route": "line", "p0": Vector3(-130.0, 0.06, -54.0), "p1": Vector3(-130.0, 0.06, 54.0), "spd": 0.065})
		_save_reusable_scene(bus_n, "transit_bus")

	# 4. NATURE: Alpine Waterfall Cliff (near Alpine Dam +285, -210)
	var wf_pos := Vector3(315.0, 0.0, -215.0)
	if _is_clear(wf_pos):
		var wf_n := Node3D.new(); wf_n.name = "WaterfallCliff"; wf_n.position = wf_pos
		var cliff := _mk_mesh_box(wf_n, Vector3(22.0, 26.0, 14.0), Vector3(0, 13.0, 0), Color(0.36, 0.38, 0.41), 0.94, 0.0, 680.0)
		var fall := _mk_mesh_box(wf_n, Vector3(5.5, 25.0, 0.8), Vector3(0, 12.5, 7.2), Color(0.68, 0.86, 0.98), 0.12, 0.1, 560.0)
		_reg_prop(ctx, cliff, 14.0, "Alpine Cliff")
		_reg_prop(ctx, fall, 9.0, "Alpine Waterfall")
		_add_box_col(wf_n, Vector3(22.0, 26.0, 14.5), Vector3(0, 13.0, 0))
		parent.add_child(wf_n)
		_save_reusable_scene(wf_n, "waterfall_cliff")

	# 5. LIFE: Cyclists on outer road loop
	var cyc_n := Node3D.new(); cyc_n.name = "Cyclist"; cyc_n.position = Vector3(-90.0, 0.0, 3.2)
	var c_frame := _mk_mesh_box(cyc_n, Vector3(0.12, 0.55, 1.45), Vector3(0, 0.58, 0), Color(0.95, 0.38, 0.12), 0.35, 0.7, 220.0)
	var c_rider := _mk_mesh_box(cyc_n, Vector3(0.38, 0.85, 0.34), Vector3(0, 1.25, -0.05), Color(0.22, 0.76, 0.96), 0.65, 0.0, 220.0, Vector3(0.28, 0, 0))
	_reg_prop(ctx, c_frame, 24.0, "Bicycle")
	_reg_prop(ctx, c_rider, 36.8, "Cyclist")
	_add_anim_box_col(cyc_n, Vector3(0.5, 1.55, 1.5), Vector3(0, 0.78, 0))
	parent.add_child(cyc_n)
	anim_cyclists.append({"node": cyc_n, "p0": Vector3(-115.0, 0.05, 3.2), "p1": Vector3(-25.0, 0.05, 3.2), "spd": 0.09})
	_save_reusable_scene(cyc_n, "cyclist")

	# 6. TRAINING: Dedicated Training Park (x = 128..162, z = -125..-85) via MultiMesh + reusable props
	var ring_mesh := TorusMesh.new(); ring_mesh.inner_radius = 1.65; ring_mesh.outer_radius = 1.95; ring_mesh.rings = 16; ring_mesh.ring_segments = 10
	var ring_mat := StandardMaterial3D.new(); ring_mat.albedo_color = Color(0.98, 0.56, 0.12); ring_mat.emission_enabled = true; ring_mat.emission = Color(0.98, 0.56, 0.12); ring_mat.emission_energy_multiplier = 1.8
	ring_mesh.material = ring_mat
	var ring_mm := MultiMesh.new(); ring_mm.transform_format = MultiMesh.TRANSFORM_3D; ring_mm.mesh = ring_mesh; ring_mm.instance_count = 6
	for ri in range(6):
		var rp := Vector3(132.0 + float(ri) * 5.2, 6.0 + sin(float(ri)) * 2.5, -108.0 + cos(float(ri) * 1.1) * 10.0)
		ring_mm.set_instance_transform(ri, Transform3D(Basis().rotated(Vector3.RIGHT, PI * 0.5), rp))
	var ring_mmi := MultiMeshInstance3D.new(); ring_mmi.name = "TrainingRingsMM"; ring_mmi.multimesh = ring_mm; ring_mmi.visibility_range_end = 280.0
	parent.add_child(ring_mmi)

	# Precision Tunnel & Photo Target & Secondary Landing Platform
	var pt_n := Node3D.new(); pt_n.name = "PrecisionTunnel"; pt_n.position = Vector3(145.0, 0.0, -90.0)
	for ti in range(4):
		var arch := _mk_mesh_box(pt_n, Vector3(4.2, 0.35, 0.45), Vector3(0, 4.2, float(ti) * 3.0), Color(0.18, 0.78, 0.96), 0.4, 0.2, 260.0)
		_mk_mesh_box(pt_n, Vector3(0.35, 4.2, 0.45), Vector3(-2.0, 2.1, float(ti) * 3.0), Color(0.18, 0.78, 0.96), 0.4, 0.2, 260.0)
		_mk_mesh_box(pt_n, Vector3(0.35, 4.2, 0.45), Vector3(2.0, 2.1, float(ti) * 3.0), Color(0.18, 0.78, 0.96), 0.4, 0.2, 260.0)
		_reg_prop(ctx, arch, 22.0, "Precision Tunnel")
	# Open passable arches: 2 side pillars + roof beam per arch
	for ti in range(4):
		var tz := float(ti) * 3.0
		_add_box_col(pt_n, Vector3(4.2, 0.35, 0.45), Vector3(0, 4.2, tz))
		_add_box_col(pt_n, Vector3(0.35, 4.2, 0.45), Vector3(-2.0, 2.1, tz))
		_add_box_col(pt_n, Vector3(0.35, 4.2, 0.45), Vector3(2.0, 2.1, tz))
	parent.add_child(pt_n)
	_save_reusable_scene(pt_n, "precision_tunnel")

	var lp_n := Node3D.new(); lp_n.name = "TrainingLandingPad"; lp_n.position = Vector3(156.0, 0.0, -118.0)
	var lp_top := _mk_mesh_cyl(lp_n, 3.2, 3.4, 0.22, Vector3(0, 0.11, 0), Color(0.24, 0.28, 0.34), 0.8, 0.1, 16, 320.0)
	_mk_mesh_box(lp_n, Vector3(1.6, 0.04, 0.35), Vector3(0, 0.24, 0), Color(0.96, 0.82, 0.14), 0.5, 0.0, 260.0)
	_reg_prop(ctx, lp_top, 25.0, "Training Landing Pad")
	_add_cyl_col(lp_n, 3.3, 0.22, Vector3(0, 0.11, 0))
	parent.add_child(lp_n)
	_save_reusable_scene(lp_n, "training_landing_pad")

	# Photo Targets (MultiMesh)
	var tgt_mesh := BoxMesh.new(); tgt_mesh.size = Vector3(1.8, 0.08, 1.8)
	var tgt_mat := StandardMaterial3D.new(); tgt_mat.albedo_color = Color(0.95, 0.95, 0.96); tgt_mat.roughness = 0.65
	tgt_mesh.material = tgt_mat
	var tgt_mm := MultiMesh.new(); tgt_mm.transform_format = MultiMesh.TRANSFORM_3D; tgt_mm.mesh = tgt_mesh; tgt_mm.instance_count = 4
	for ti in range(4):
		tgt_mm.set_instance_transform(ti, Transform3D(Basis(), Vector3(132.0 + float(ti) * 7.0, 0.06, -120.0)))
	var tgt_mmi := MultiMeshInstance3D.new(); tgt_mmi.name = "PhotoTargetsMM"; tgt_mmi.multimesh = tgt_mm; tgt_mmi.visibility_range_end = 220.0
	parent.add_child(tgt_mmi)

	# 7. INSPECTION: Randomly placed Cracks, Rust, Leaks, Broken Panels & Hotspots
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261229
	for ii in range(10):
		var ix := rng.randf_range(-190.0, 190.0)
		var iz := rng.randf_range(-160.0, 160.0)
		var ip := Vector3(ix, WFx.terrain_height(ix, iz), iz)
		if not _is_clear(ip): continue
		var kind := ii % 5
		if kind == 0:
			var ck := _mk_mesh_box(parent, Vector3(1.8, 0.08, 0.35), ip + Vector3(0, 0.04, 0), Color(0.16, 0.14, 0.12), 0.95, 0.0, 180.0, Vector3(0, rng.randf() * TAU, 0))
			_reg_prop(ctx, ck, 44.0, "Random Crack Defect")
		elif kind == 1:
			var rs := _mk_mesh_box(parent, Vector3(1.4, 0.12, 1.4), ip + Vector3(0, 0.06, 0), Color(0.55, 0.24, 0.10), 0.90, 0.2, 180.0)
			_reg_prop(ctx, rs, 39.0, "Random Rust Patch")
		elif kind == 2:
			var lk := _mk_mesh_cyl(parent, 0.9, 1.1, 0.08, ip + Vector3(0, 0.04, 0), Color(0.12, 0.38, 0.54), 0.08, 0.4, 10, 180.0)
			_reg_prop(ctx, lk, 15.0, "Random Pipe Leak")
		elif kind == 3:
			var bp := _mk_mesh_box(parent, Vector3(1.6, 1.1, 0.12), ip + Vector3(0, 0.6, 0), Color(0.45, 0.48, 0.52), 0.7, 0.3, 180.0, Vector3(0.35, rng.randf() * TAU, 0.25))
			_reg_prop(ctx, bp, 32.0, "Broken Sign/Panel")
		else:
			var hs := _mk_mesh_box(parent, Vector3(0.85, 0.65, 0.85), ip + Vector3(0, 0.32, 0), Color(0.95, 0.35, 0.10), 0.4, 0.3, 220.0)
			_reg_prop(ctx, hs, 88.0, "Random Thermal Hotspot")

	# 8. RESCUE: Road Accident, Missing Person & Collapsed Building (outer rescue zone)
	var acc_pos := Vector3(165.0, 0.0, 62.0)
	if _is_clear(acc_pos):
		var acc_n := Node3D.new(); acc_n.name = "RoadAccident"; acc_n.position = acc_pos
		var car_a := _mk_mesh_box(acc_n, Vector3(2.0, 1.3, 4.3), Vector3(-1.1, 0.75, 0), Color(0.82, 0.18, 0.18), 0.35, 0.5, 320.0, Vector3(0.12, 0.45, 0.35))
		var car_b := _mk_mesh_box(acc_n, Vector3(1.9, 1.2, 4.0), Vector3(1.5, 0.62, 1.2), Color(0.24, 0.52, 0.84), 0.35, 0.5, 320.0, Vector3(0, -0.6, 0))
		_reg_prop(ctx, car_a, 62.0, "Accident Vehicle A")
		_reg_prop(ctx, car_b, 48.0, "Accident Vehicle B")
		_add_box_col(acc_n, Vector3(5.2, 1.8, 5.5), Vector3(0.2, 0.9, 0.5))
		parent.add_child(acc_n)
		_save_reusable_scene(acc_n, "road_accident")

	var mp_pos := Vector3(182.0, WFx.terrain_height(182.0, 78.0), 78.0)
	if _is_clear(mp_pos):
		var mp_n := Node3D.new(); mp_n.name = "MissingPerson"; mp_n.position = mp_pos
		var mp_body := _mk_mesh_cyl(mp_n, 0.25, 0.28, 1.2, Vector3(0, 0.28, 0), Color(0.96, 0.58, 0.12), 0.75, 0.0, 10, 240.0, Vector3(PI * 0.5, 0.4, 0))
		_reg_prop(ctx, mp_body, 37.2, "Missing Person (37C)")
		_add_cap_col(mp_n, 0.28, 1.25, Vector3(0, 0.28, 0), Vector3(PI * 0.5, 0.4, 0))
		parent.add_child(mp_n)
		_save_reusable_scene(mp_n, "missing_person")

	var col_pos := Vector3(154.0, 0.0, 86.0)
	if _is_clear(col_pos):
		var cb_n := Node3D.new(); cb_n.name = "CollapsedBuilding"; cb_n.position = col_pos
		var slab1 := _mk_mesh_box(cb_n, Vector3(9.5, 0.8, 7.5), Vector3(0, 1.4, 0), Color(0.56, 0.58, 0.61), 0.92, 0.0, 420.0, Vector3(0.28, 0.15, -0.22))
		var slab2 := _mk_mesh_box(cb_n, Vector3(7.0, 0.7, 6.0), Vector3(1.2, 2.6, -0.5), Color(0.50, 0.52, 0.55), 0.92, 0.0, 420.0, Vector3(-0.35, 0.4, 0.18))
		var surv := _mk_mesh_box(cb_n, Vector3(0.9, 0.5, 1.4), Vector3(-1.5, 0.5, 1.2), Color(0.92, 0.35, 0.18), 0.75, 0.0, 220.0)
		_reg_prop(ctx, slab1, 23.0, "Collapsed Concrete Slab")
		_reg_prop(ctx, slab2, 23.0, "Collapsed Roof Debris")
		_reg_prop(ctx, surv, 37.0, "Trapped Survivor Heat")
		_add_box_col(cb_n, Vector3(10.0, 3.6, 8.2), Vector3(0, 1.8, 0))
		parent.add_child(cb_n)
		_save_reusable_scene(cb_n, "collapsed_building")

	return {
		"anim_cyclists": anim_cyclists,
		"anim_helis": anim_helis,
	}

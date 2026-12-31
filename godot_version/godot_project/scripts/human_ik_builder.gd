class_name HumanIkBuilder
extends RefCounted
## Godot 4.3 Skeleton3D + SkeletonIK3D humanoid builder for hikers & workers.
## Adapts legs/feet to terrain height (WorldFx.terrain_height) and animates arms via IK targets.

static func _limb_mesh(r: float, h: float, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	cm.radial_segments = 10
	cm.rings = 4
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.72
	mi.material_override = m
	return mi

static func _attach_mesh(skel: Skeleton3D, bone_name: String, mesh: MeshInstance3D, offset: Vector3) -> void:
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone_name
	mesh.position = offset
	ba.add_child(mesh)
	skel.add_child(ba)

static func _add_ik(skel: Skeleton3D, root_b: String, tip_b: String, target_m: Marker3D, magnet: Vector3) -> SkeletonIK3D:
	var ik := SkeletonIK3D.new()
	ik.name = "IK_" + tip_b
	ik.root_bone = root_b
	ik.tip_bone = tip_b
	ik.use_magnet = true
	ik.magnet = magnet
	ik.interpolation = 1.0
	skel.add_child(ik)
	ik.target_node = ik.get_path_to(target_m)
	ik.start()
	return ik

static func build_person(parent: Node3D, pos: Vector3, jacket_col: Color, is_hiker: bool = false) -> Dictionary:
	var root := Node3D.new()
	root.position = pos
	parent.add_child(root)

	var skel := Skeleton3D.new()
	skel.name = "HumanSkeleton"
	root.add_child(skel)

	# Bone hierarchy: Hips -> Spine -> Head, Left/Right Arm chains, Left/Right Leg chains
	var b_hips := skel.add_bone("Hips")
	skel.set_bone_rest(b_hips, Transform3D(Basis(), Vector3(0, 0.90, 0)))

	var b_spine := skel.add_bone("Spine")
	skel.set_bone_parent(b_spine, b_hips)
	skel.set_bone_rest(b_spine, Transform3D(Basis(), Vector3(0, 0.45, 0)))

	var b_head := skel.add_bone("Head")
	skel.set_bone_parent(b_head, b_spine)
	skel.set_bone_rest(b_head, Transform3D(Basis(), Vector3(0, 0.28, 0)))

	# Arms
	var b_lua := skel.add_bone("LeftUpperArm"); skel.set_bone_parent(b_lua, b_spine)
	skel.set_bone_rest(b_lua, Transform3D(Basis(), Vector3(-0.24, 0.05, 0)))
	var b_lla := skel.add_bone("LeftLowerArm"); skel.set_bone_parent(b_lla, b_lua)
	skel.set_bone_rest(b_lla, Transform3D(Basis(), Vector3(0, -0.28, 0)))
	var b_lh := skel.add_bone("LeftHand"); skel.set_bone_parent(b_lh, b_lla)
	skel.set_bone_rest(b_lh, Transform3D(Basis(), Vector3(0, -0.26, 0)))

	var b_rua := skel.add_bone("RightUpperArm"); skel.set_bone_parent(b_rua, b_spine)
	skel.set_bone_rest(b_rua, Transform3D(Basis(), Vector3(0.24, 0.05, 0)))
	var b_rla := skel.add_bone("RightLowerArm"); skel.set_bone_parent(b_rla, b_rua)
	skel.set_bone_rest(b_rla, Transform3D(Basis(), Vector3(0, -0.28, 0)))
	var b_rh := skel.add_bone("RightHand"); skel.set_bone_parent(b_rh, b_rla)
	skel.set_bone_rest(b_rh, Transform3D(Basis(), Vector3(0, -0.26, 0)))

	# Legs
	var b_lt := skel.add_bone("LeftThigh"); skel.set_bone_parent(b_lt, b_hips)
	skel.set_bone_rest(b_lt, Transform3D(Basis(), Vector3(-0.12, -0.05, 0)))
	var b_ls := skel.add_bone("LeftShin"); skel.set_bone_parent(b_ls, b_lt)
	skel.set_bone_rest(b_ls, Transform3D(Basis(), Vector3(0, -0.42, 0)))
	var b_lf := skel.add_bone("LeftFoot"); skel.set_bone_parent(b_lf, b_ls)
	skel.set_bone_rest(b_lf, Transform3D(Basis(), Vector3(0, -0.42, 0)))

	var b_rt := skel.add_bone("RightThigh"); skel.set_bone_parent(b_rt, b_hips)
	skel.set_bone_rest(b_rt, Transform3D(Basis(), Vector3(0.12, -0.05, 0)))
	var b_rs := skel.add_bone("RightShin"); skel.set_bone_parent(b_rs, b_rt)
	skel.set_bone_rest(b_rs, Transform3D(Basis(), Vector3(0, -0.42, 0)))
	var b_rf := skel.add_bone("RightFoot"); skel.set_bone_parent(b_rf, b_rs)
	skel.set_bone_rest(b_rf, Transform3D(Basis(), Vector3(0, -0.42, 0)))

	# Visual meshes attached to bones
	var pants_col := Color(0.16, 0.20, 0.28)
	var skin_col := Color(0.86, 0.70, 0.58)
	var torso_m := _limb_mesh(0.18, 0.56, jacket_col)
	_attach_mesh(skel, "Hips", torso_m, Vector3(0, 0.22, 0))
	var head_m := MeshInstance3D.new()
	var hsm := SphereMesh.new(); hsm.radius = 0.14; hsm.height = 0.28; hsm.radial_segments = 12; hsm.rings = 6
	head_m.mesh = hsm
	var hmat := StandardMaterial3D.new(); hmat.albedo_color = Color(0.95, 0.72, 0.12) if not is_hiker else skin_col; hmat.roughness = 0.5
	head_m.material_override = hmat
	_attach_mesh(skel, "Head", head_m, Vector3(0, 0.08, 0))

	_attach_mesh(skel, "LeftUpperArm", _limb_mesh(0.055, 0.28, jacket_col), Vector3(0, -0.14, 0))
	var l_fore := _limb_mesh(0.048, 0.26, jacket_col)
	_attach_mesh(skel, "LeftLowerArm", l_fore, Vector3(0, -0.13, 0))
	_attach_mesh(skel, "RightUpperArm", _limb_mesh(0.055, 0.28, jacket_col), Vector3(0, -0.14, 0))
	var r_fore := _limb_mesh(0.048, 0.26, jacket_col)
	_attach_mesh(skel, "RightLowerArm", r_fore, Vector3(0, -0.13, 0))

	_attach_mesh(skel, "LeftThigh", _limb_mesh(0.075, 0.42, pants_col), Vector3(0, -0.21, 0))
	_attach_mesh(skel, "LeftShin", _limb_mesh(0.062, 0.42, pants_col), Vector3(0, -0.21, 0))
	_attach_mesh(skel, "RightThigh", _limb_mesh(0.075, 0.42, pants_col), Vector3(0, -0.21, 0))
	_attach_mesh(skel, "RightShin", _limb_mesh(0.062, 0.42, pants_col), Vector3(0, -0.21, 0))

	# IK Target Markers (in root local space)
	var mk_lf := Marker3D.new(); mk_lf.position = Vector3(-0.12, 0.02, 0); root.add_child(mk_lf)
	var mk_rf := Marker3D.new(); mk_rf.position = Vector3(0.12, 0.02, 0); root.add_child(mk_rf)
	var mk_lh := Marker3D.new(); mk_lh.position = Vector3(-0.26, 0.86, 0.06); root.add_child(mk_lh)
	var mk_rh := Marker3D.new(); mk_rh.position = Vector3(0.26, 0.86, 0.06); root.add_child(mk_rh)

	_add_ik(skel, "LeftThigh", "LeftFoot", mk_lf, Vector3(0, 0, 1.5))
	_add_ik(skel, "RightThigh", "RightFoot", mk_rf, Vector3(0, 0, 1.5))
	_add_ik(skel, "LeftUpperArm", "LeftHand", mk_lh, Vector3(0, 0, -1.5))
	_add_ik(skel, "RightUpperArm", "RightHand", mk_rh, Vector3(0, 0, -1.5))

	return {
		"node": root,
		"skel": skel,
		"torso": torso_m,
		"head": head_m,
		"arm_mesh": r_fore,
		"mk_lf": mk_lf,
		"mk_rf": mk_rf,
		"mk_lh": mk_lh,
		"mk_rh": mk_rh,
		"is_hiker": is_hiker,
	}

static func update_terrain_ik(rig: Dictionary, elapsed: float, phase: float, is_walking: bool) -> void:
	var root: Node3D = rig.get("node")
	if root == null or not is_instance_valid(root) or not root.is_inside_tree() or not rig.has("mk_lf"):
		return
	var gp := root.global_position
	var lf_mk: Marker3D = rig["mk_lf"]
	var rf_mk: Marker3D = rig["mk_rf"]
	var lh_mk: Marker3D = rig["mk_lh"]
	var rh_mk: Marker3D = rig["mk_rh"]

	var stride := sin(elapsed * 4.5 + phase) if is_walking else 0.0
	var lift_l := maxf(0.0, cos(elapsed * 4.5 + phase)) * 0.14 if is_walking else 0.0
	var lift_r := maxf(0.0, -cos(elapsed * 4.5 + phase)) * 0.14 if is_walking else 0.0

	var lf_w := root.to_global(Vector3(-0.12, 0.0, stride * 0.28))
	var rf_w := root.to_global(Vector3(0.12, 0.0, -stride * 0.28))
	var h_l := WorldFx.terrain_height(lf_w.x, lf_w.z)
	var h_r := WorldFx.terrain_height(rf_w.x, rf_w.z)
	var h_c := WorldFx.terrain_height(gp.x, gp.z)

	lf_mk.position = Vector3(-0.12, (h_l - gp.y) + 0.04 + lift_l, stride * 0.28)
	rf_mk.position = Vector3(0.12, (h_r - gp.y) + 0.04 + lift_r, -stride * 0.28)

	if bool(rig.get("is_hiker", false)):
		# Waving right arm overhead + left hand steady
		rh_mk.position = Vector3(0.32 + sin(elapsed * 4.2 + phase) * 0.16, 1.68 + cos(elapsed * 4.2 + phase) * 0.10, 0.12)
		lh_mk.position = Vector3(-0.28, 0.92 + (h_c - gp.y), 0.08)
	else:
		# Natural counter-swinging arms while walking
		lh_mk.position = Vector3(-0.26, 0.88 + (h_c - gp.y), -stride * 0.22 + 0.06)
		rh_mk.position = Vector3(0.26, 0.88 + (h_c - gp.y), stride * 0.22 + 0.06)

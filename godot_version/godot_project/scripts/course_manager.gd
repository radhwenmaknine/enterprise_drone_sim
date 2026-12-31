class_name CourseManager
extends RefCounted
## Obstacle Course System: loads JSON courses, builds hollow-passable 3D obstacles + faithful Jolt colliders,
## enforces countdown, start crossing, order, direction, penalties (+2s touch, +5s missed, crash=fail),
## next-obstacle highlight, 3D directional arrow, and star ratings.

const COURSES_DIR := "res://data/courses"
const COURSE_IDS := ["beginner", "intermediate", "expert"]
const TOUCH_PENALTY_S := 2.0
const MISSED_PENALTY_S := 5.0
const TOUCH_COOLDOWN_S := 1.0

var root_node: Node3D
var arrow_node: Node3D
var active_course: Dictionary = {}
var obstacles: Array = [] # runtime dicts with center, fwd, type, radius, width, height, node, mats, label
var obs_nodes: Array = []
var active := false
var status := "idle" # idle, countdown, running, finished, failed
var countdown_s := 0.0
var raw_time := 0.0
var penalty_time := 0.0
var collisions := 0
var missed := 0
var next_idx := 0 # index in obstacles[] (0 = start, last = finish)
var _last_touch_t := -99.0
var _prev_drone_pos := Vector3.ZERO
var _has_prev_pos := false
var _checker_tex: ImageTexture
var saved_apas_on := true
var has_saved_apas := false

static func load_course_json(course_id: String) -> Dictionary:
	var path := "%s/%s.json" % [COURSES_DIR, course_id]
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}

static func list_courses() -> Array:
	var out: Array = []
	for cid in COURSE_IDS:
		var d := load_course_json(cid)
		if not d.is_empty():
			out.append(d)
	return out

static func _course_name(course: Dictionary, lang: String) -> String:
	var nm: Variant = course.get("name", {})
	if nm is Dictionary:
		return str(nm.get(lang, nm.get("fr", course.get("id", ""))))
	return str(course.get("id", ""))

func get_checker_tex() -> ImageTexture:
	if _checker_tex != null:
		return _checker_tex
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in range(64):
		for x in range(64):
			var black := ((x / 8) + (y / 8)) % 2 == 0
			img.set_pixel(x, y, Color(0.06, 0.06, 0.08) if black else Color(0.96, 0.96, 0.98))
	img.generate_mipmaps()
	_checker_tex = ImageTexture.create_from_image(img)
	return _checker_tex

func _mk_mat(col: Color, emit_energy: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.35
	m.metallic = 0.2
	if emit_energy > 0.0:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = emit_energy
	return m

func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, with_col: bool = true, col_body: StaticBody3D = null, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	if with_col and col_body != null:
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new(); sh.size = sz
		cs.shape = sh; cs.position = pos; cs.rotation = rot
		col_body.add_child(cs)
	return mi

func _add_cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, with_col: bool = true, col_body: StaticBody3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = r; cm.bottom_radius = r; cm.height = h; cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	if with_col and col_body != null:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new(); sh.radius = r; sh.height = h
		cs.shape = sh; cs.position = pos
		col_body.add_child(cs)
	return mi

func build_course(parent: Node3D, course_id: String, ground_height_fn: Callable = Callable()) -> bool:
	clear()
	var data := load_course_json(course_id)
	if data.is_empty():
		return false
	active_course = data
	root_node = Node3D.new()
	root_node.name = "CourseRoot_" + course_id
	parent.add_child(root_node)

	var checker_mat := StandardMaterial3D.new()
	checker_mat.albedo_texture = get_checker_tex()
	checker_mat.uv1_scale = Vector3(4, 1, 1)
	checker_mat.roughness = 0.55

	var obs_list: Array = data.get("obstacles", [])
	for i in range(obs_list.size()):
		var od: Dictionary = obs_list[i]
		var otype := str(od.get("type", "gate"))
		var pa: Array = od.get("pos", [0, 0, 0])
		var px := float(pa[0]); var py := float(pa[1]); var pz := float(pa[2])
		var gy := 0.0
		if ground_height_fn.is_valid():
			gy = float(ground_height_fn.call(px, pz))
		var base_pos := Vector3(px, gy + py, pz)
		var yaw_rad := deg_to_rad(float(od.get("yaw_deg", 0.0)))
		var fwd := Vector3(-sin(yaw_rad), 0.0, -cos(yaw_rad)).normalized()

		var holder := Node3D.new()
		holder.name = "Obs_%d_%s" % [i, otype]
		holder.position = base_pos
		holder.rotation = Vector3(0, yaw_rad, 0)
		root_node.add_child(holder)

		var col_body := StaticBody3D.new()
		col_body.name = "CourseCol_%d" % i
		col_body.set_meta("course_obs_idx", i)
		holder.add_child(col_body)

		var mats: Array[StandardMaterial3D] = []
		var center_offset := Vector3.ZERO
		var rad := float(od.get("radius", 3.0))
		var w := float(od.get("width", 6.0))
		var h := float(od.get("height", 5.0))
		var thick := float(od.get("thickness", 0.35))

		if otype == "start" or otype == "finish":
			var base_col := Color(0.14, 0.85, 0.38) if otype == "start" else Color(0.96, 0.96, 0.98)
			var m_pillar := _mk_mat(base_col, 1.4 if otype == "start" else 0.5)
			mats.append(m_pillar)
			_add_box(holder, Vector3(0.45, h, 0.45), Vector3(-w * 0.5, h * 0.5, 0), m_pillar, true, col_body)
			_add_box(holder, Vector3(0.45, h, 0.45), Vector3(w * 0.5, h * 0.5, 0), m_pillar, true, col_body)
			_add_box(holder, Vector3(w + 0.45, 0.9, 0.5), Vector3(0, h, 0), checker_mat if otype == "finish" else m_pillar, true, col_body)
			# Ground checkered line (no collider)
			_add_box(holder, Vector3(w, 0.06, 1.4), Vector3(0, 0.05, 0), checker_mat, false)
			center_offset = Vector3(0, h * 0.5, 0)
		elif otype == "ring":
			var m_ring := _mk_mat(Color(0.98, 0.56, 0.12), 1.6)
			mats.append(m_ring)
			var mi := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = maxf(0.8, rad - thick)
			tm.outer_radius = rad + thick
			tm.rings = 20; tm.ring_segments = 12
			mi.mesh = tm
			mi.material_override = m_ring
			mi.rotation = Vector3(PI * 0.5, 0, 0)
			holder.add_child(mi)
			# Hollow ring collision: 12 tangent BoxShape3Ds (interior completely empty!)
			var segs := 12
			var seg_len := (TAU * rad / float(segs)) * 1.05
			for si in range(segs):
				var ang := float(si) / float(segs) * TAU
				var cs := CollisionShape3D.new()
				var sh := BoxShape3D.new()
				sh.size = Vector3(seg_len, thick * 1.6, thick * 1.6)
				cs.shape = sh
				cs.position = Vector3(cos(ang) * rad, sin(ang) * rad, 0.0)
				cs.rotation = Vector3(0, 0, ang + PI * 0.5)
				col_body.add_child(cs)
			center_offset = Vector3.ZERO
		elif otype == "gate":
			var m_gate := _mk_mat(Color(0.18, 0.78, 0.96), 1.2)
			mats.append(m_gate)
			_add_box(holder, Vector3(0.4, h, 0.4), Vector3(-w * 0.5, h * 0.5, 0), m_gate, true, col_body)
			_add_box(holder, Vector3(0.4, h, 0.4), Vector3(w * 0.5, h * 0.5, 0), m_gate, true, col_body)
			_add_box(holder, Vector3(w + 0.4, 0.45, 0.45), Vector3(0, h, 0), m_gate, true, col_body)
			center_offset = Vector3(0, h * 0.5, 0)
		elif otype == "tunnel":
			var m_tun := _mk_mat(Color(0.18, 0.78, 0.96), 1.1)
			mats.append(m_tun)
			var arches := int(od.get("arches", 4))
			var sp := float(od.get("spacing", 3.2))
			for ti in range(arches):
				var tz := -float(arches - 1) * sp * 0.5 + float(ti) * sp
				_add_box(holder, Vector3(0.35, h, 0.45), Vector3(-w * 0.5, h * 0.5, tz), m_tun, true, col_body)
				_add_box(holder, Vector3(0.35, h, 0.45), Vector3(w * 0.5, h * 0.5, tz), m_tun, true, col_body)
				_add_box(holder, Vector3(w + 0.35, 0.35, 0.45), Vector3(0, h, tz), m_tun, true, col_body)
			center_offset = Vector3(0, h * 0.5, 0)
		elif otype == "slalom":
			var m_sl := _mk_mat(Color(0.98, 0.32, 0.22), 1.0)
			mats.append(m_sl)
			_add_cyl(holder, 0.28, h, Vector3(0, h * 0.5, 0), m_sl, true, col_body)
			center_offset = Vector3(0, h * 0.5, 0)
		elif otype == "bar":
			var bar_h := float(od.get("bar_height", 4.5))
			var rule := str(od.get("rule", "under"))
			var m_bar := _mk_mat(Color(0.98, 0.76, 0.14) if rule == "under" else Color(0.76, 0.36, 0.98), 1.3)
			mats.append(m_bar)
			_add_box(holder, Vector3(0.3, bar_h, 0.3), Vector3(-w * 0.5, bar_h * 0.5, 0), m_bar, true, col_body)
			_add_box(holder, Vector3(0.3, bar_h, 0.3), Vector3(w * 0.5, bar_h * 0.5, 0), m_bar, true, col_body)
			_add_box(holder, Vector3(w + 0.3, 0.45, 0.45), Vector3(0, bar_h, 0), m_bar, true, col_body)
			center_offset = Vector3(0, bar_h - 1.5 if rule == "under" else bar_h + 1.5, 0)
		elif otype == "landing_pad":
			var m_pad := _mk_mat(Color(0.24, 0.28, 0.34), 0.0)
			var m_ring_p := _mk_mat(Color(0.96, 0.82, 0.14), 1.1)
			mats.append(m_ring_p)
			_add_cyl(holder, rad, 0.22, Vector3(0, 0.11, 0), m_pad, true, col_body)
			_add_box(holder, Vector3(rad * 0.55, 0.05, 0.35), Vector3(0, 0.24, 0), m_ring_p, false)
			center_offset = Vector3(0, 0.25, 0)

		# 3D numbered label above obstacle
		var lbl := Label3D.new()
		if otype == "start":
			lbl.text = "DEPART"
		elif otype == "finish":
			lbl.text = "ARRIVEE"
		else:
			lbl.text = str(i)
		lbl.font_size = 64
		lbl.pixel_size = 0.025
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.position = Vector3(0, (rad + 1.8 if otype == "ring" else h + 1.4), 0)
		holder.add_child(lbl)

		obstacles.append({
			"idx": i,
			"id": str(od.get("id", "o%d" % i)),
			"type": otype,
			"center": base_pos + center_offset,
			"fwd": fwd,
			"radius": rad,
			"width": w,
			"height": h,
			"bar_height": float(od.get("bar_height", 4.5)),
			"rule": str(od.get("rule", "under")),
			"side": str(od.get("side", "right")),
			"node": holder,
			"mats": mats,
			"label": lbl,
			"passed": false,
			"missed": false,
		})
		obs_nodes.append(holder)

	# 3D directional arrow pointing to the next obstacle
	arrow_node = Node3D.new()
	arrow_node.name = "CourseNextArrow"
	var a_mesh := CylinderMesh.new(); a_mesh.top_radius = 0.0; a_mesh.bottom_radius = 0.38; a_mesh.height = 1.2; a_mesh.radial_segments = 8
	var a_mi := MeshInstance3D.new(); a_mi.mesh = a_mesh
	a_mi.material_override = _mk_mat(Color(0.22, 0.98, 0.56), 2.8)
	a_mi.rotation = Vector3(-PI * 0.5, 0, 0)
	arrow_node.add_child(a_mi)
	root_node.add_child(arrow_node)

	reset_run()
	return true

func reset_run() -> void:
	active = not obstacles.is_empty()
	status = "countdown" if active else "idle"
	countdown_s = 3.0
	raw_time = 0.0
	penalty_time = 0.0
	collisions = 0
	missed = 0
	next_idx = 0
	_last_touch_t = -99.0
	_has_prev_pos = false
	for ob in obstacles:
		ob["passed"] = false
		ob["missed"] = false
	_update_highlights()

func clear() -> void:
	if root_node != null and is_instance_valid(root_node):
		root_node.queue_free()
	root_node = null
	arrow_node = null
	obstacles.clear()
	obs_nodes.clear()
	active_course.clear()
	active = false
	status = "idle"

func register_touch(obs_node: Node, now_s: float = -1.0) -> bool:
	if not active or status != "running":
		return false
	if obs_node == null or not obs_node.has_meta("course_obs_idx"):
		return false
	var t_now := now_s if now_s >= 0.0 else raw_time
	if (t_now - _last_touch_t) < TOUCH_COOLDOWN_S:
		return false
	_last_touch_t = t_now
	collisions += 1
	penalty_time += TOUCH_PENALTY_S
	return true

func register_crash() -> void:
	if active and (status == "running" or status == "countdown"):
		status = "failed"

func _update_highlights() -> void:
	for i in range(obstacles.size()):
		var ob: Dictionary = obstacles[i]
		var mats: Array = ob["mats"]
		var is_next := (i == next_idx and (status == "countdown" or status == "running"))
		for m in mats:
			if m is StandardMaterial3D:
				if is_next:
					m.emission_enabled = true
					m.emission = Color(0.18, 0.98, 0.58)
					m.emission_energy_multiplier = 3.2
				elif bool(ob["passed"]):
					m.emission_enabled = true
					m.emission = Color(0.14, 0.72, 0.36)
					m.emission_energy_multiplier = 0.6
				elif bool(ob["missed"]):
					m.emission_enabled = true
					m.emission = Color(0.96, 0.22, 0.22)
					m.emission_energy_multiplier = 1.4
				else:
					m.emission_energy_multiplier = 0.7

func _check_plane_cross(ob: Dictionary, p0: Vector3, p1: Vector3) -> bool:
	var c: Vector3 = ob["center"]
	var fwd: Vector3 = ob["fwd"]
	var d0 := (p0 - c).dot(fwd)
	var d1 := (p1 - c).dot(fwd)
	# Must cross from negative (behind plane) to >= 0 (forward direction only!)
	if not (d0 < 0.0 and d1 >= 0.0):
		return false
	var t_hit := -d0 / maxf(0.0001, d1 - d0)
	var p_hit := p0.lerp(p1, clampf(t_hit, 0.0, 1.0))
	var local := p_hit - c
	var rgt := Vector3.UP.cross(fwd).normalized()
	var lat := local.dot(rgt)
	var vert := local.y
	var otype := str(ob["type"])
	if otype == "ring":
		return Vector2(lat, vert).length() <= float(ob["radius"]) * 0.98
	elif otype == "gate" or otype == "start" or otype == "finish" or otype == "tunnel":
		return absf(lat) <= float(ob["width"]) * 0.5 and absf(vert) <= float(ob["height"]) * 0.52
	elif otype == "slalom":
		var side := str(ob["side"])
		if side == "right":
			return lat > 0.25 and lat < 8.5 and p_hit.y <= float(ob["height"]) + 2.0
		return lat < -0.25 and lat > -8.5 and p_hit.y <= float(ob["height"]) + 2.0
	elif otype == "bar":
		if absf(lat) > float(ob["width"]) * 0.55:
			return false
		var bh := float(ob["bar_height"])
		return p_hit.y < bh if str(ob["rule"]) == "under" else p_hit.y > bh
	return false

func step(delta: float, drone_pos: Vector3, is_grounded: bool = false) -> String:
	if not active or status == "finished" or status == "failed":
		return status
	if not _has_prev_pos:
		_prev_drone_pos = drone_pos
		_has_prev_pos = true

	if status == "countdown":
		countdown_s -= delta
		if countdown_s <= 0.0:
			countdown_s = 0.0
			status = "running"
		_update_arrow(drone_pos)
		_prev_drone_pos = drone_pos
		return status

	# Running: timer starts once start gate (index 0) is crossed in the right direction
	if next_idx > 0:
		raw_time += delta

	# Check current obstacle first
	if next_idx < obstacles.size():
		var cur: Dictionary = obstacles[next_idx]
		var passed_cur := false
		if str(cur["type"]) == "landing_pad":
			var hd := Vector2(drone_pos.x - float(cur["center"].x), drone_pos.z - float(cur["center"].z)).length()
			passed_cur = is_grounded and hd <= float(cur["radius"])
		else:
			passed_cur = _check_plane_cross(cur, _prev_drone_pos, drone_pos)

		if passed_cur:
			cur["passed"] = true
			next_idx += 1
			if next_idx >= obstacles.size():
				status = "finished"
			_update_highlights()
		elif next_idx > 0:
			# Detect skipped obstacles (crossed a later obstacle in order)
			for j in range(next_idx + 1, obstacles.size()):
				var later: Dictionary = obstacles[j]
				if str(later["type"]) != "landing_pad" and _check_plane_cross(later, _prev_drone_pos, drone_pos):
					for m_i in range(next_idx, j):
						obstacles[m_i]["missed"] = true
						missed += 1
						penalty_time += MISSED_PENALTY_S
					later["passed"] = true
					next_idx = j + 1
					if next_idx >= obstacles.size():
						status = "finished"
					_update_highlights()
					break

	_update_arrow(drone_pos)
	_prev_drone_pos = drone_pos
	return status

func _update_arrow(drone_pos: Vector3) -> void:
	if arrow_node == null or not is_instance_valid(arrow_node):
		return
	if next_idx >= obstacles.size() or (status != "countdown" and status != "running"):
		arrow_node.visible = false
		return
	var target: Vector3 = obstacles[next_idx]["center"]
	var dir := (target - drone_pos)
	if dir.length() < 0.8:
		arrow_node.visible = false
		return
	arrow_node.visible = true
	arrow_node.global_position = drone_pos + Vector3(0, 1.8, 0) + dir.normalized() * 1.4
	arrow_node.look_at(target, Vector3.UP)

func get_result() -> Dictionary:
	var final_t := raw_time + penalty_time
	var st_arr: Array = active_course.get("star_times", [40.0, 60.0, 90.0])
	var stars := 0
	if status == "finished":
		if final_t <= float(st_arr[0]) and collisions == 0:
			stars = 3
		elif final_t <= float(st_arr[1]):
			stars = 2
		else:
			stars = 1
	return {
		"course_id": str(active_course.get("id", "")),
		"status": status,
		"raw_time": raw_time,
		"penalty_time": penalty_time,
		"final_time": final_t,
		"collisions": collisions,
		"missed": missed,
		"stars": stars,
		"next_idx": next_idx,
		"total_obs": obstacles.size(),
	}

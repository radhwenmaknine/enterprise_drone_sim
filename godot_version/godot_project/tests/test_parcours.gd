extends SceneTree
## Automated tests for Obstacle Courses (feature/parcours)
## Verifies: 3 JSON courses, hollow colliders (interior clear / frame hit), countdown,
## start crossing, wrong direction rejected, missed penalty (+5s), touch penalty (+2s + cooldown),
## crash = fail, stars & per-pilot Database save/load.

const CourseMgr := preload("res://scripts/course_manager.gd")

var _passed := 0
var _failed := 0

func _check(ok: bool, label: String, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("[PASS] %s%s" % [label, (" (%s)" % detail) if detail != "" else ""])
	else:
		_failed += 1
		print("[FAIL] %s%s" % [label, (" (%s)" % detail) if detail != "" else ""])

func _initialize() -> void:
	var wr := Node3D.new()
	wr.name = "CourseTestWorld"
	root.add_child(wr)

	# 1. JSON loading & FR/EN/AR names
	var courses := CourseMgr.list_courses()
	_check(courses.size() == 3, "All 3 JSON courses loaded", str(courses.size()))
	for c in courses:
		var nm: Dictionary = c.get("name", {})
		_check(nm.has("fr") and nm.has("en") and nm.has("ar"), "Course %s has FR/EN/AR names" % str(c.get("id", "")))
		var obs: Array = c.get("obstacles", [])
		_check(obs.size() >= 5 and str(obs[0]["type"]) == "start" and str(obs[obs.size() - 1]["type"]) == "finish", "Course %s has start..finish" % str(c.get("id", "")))

	# 2. Build beginner course & verify hollow ring / gate colliders in Jolt
	var cm := CourseMgr.new()
	var ok_b := cm.build_course(wr, "beginner")
	_check(ok_b, "Beginner course built")
	for _i in range(4):
		await physics_frame
	var space := wr.get_world_3d().direct_space_state

	# Gate g1 (index 1): center (350, 3, 118), width=8, yaw=180 (fwd = +Z)
	var g1_c: Vector3 = cm.obstacles[1]["center"]
	var g1_in := space.intersect_ray(PhysicsRayQueryParameters3D.create(g1_c + Vector3(0, 0, -4), g1_c + Vector3(0, 0, 4)))
	_check(g1_in.is_empty(), "Gate interior is passable")
	var g1_post := space.intersect_ray(PhysicsRayQueryParameters3D.create(g1_c + Vector3(-4.0, 0, -3), g1_c + Vector3(-4.0, 0, 3)))
	_check(not g1_post.is_empty(), "Gate pillar blocks ray")

	# Ring r1 (index 2): center (352, 4.5, 138), radius=4.2
	var r1_c: Vector3 = cm.obstacles[2]["center"]
	var r1_in := space.intersect_ray(PhysicsRayQueryParameters3D.create(r1_c + Vector3(0, 0, -4), r1_c + Vector3(0, 0, 4)))
	_check(r1_in.is_empty(), "Ring interior is passable")
	var r1_rim := space.intersect_ray(PhysicsRayQueryParameters3D.create(r1_c + Vector3(0, 4.2, -3), r1_c + Vector3(0, 4.2, 3)))
	_check(not r1_rim.is_empty(), "Ring rim blocks ray")

	# 3. Build intermediate course & verify hollow tunnel
	var cm_t := CourseMgr.new()
	_check(cm_t.build_course(wr, "intermediate"), "Intermediate course built")
	for _i in range(4):
		await physics_frame
	var t_ob: Dictionary = cm_t.obstacles[5] # t1 tunnel
	var tc: Vector3 = t_ob["center"]
	var t_fwd: Vector3 = t_ob["fwd"]
	var t_in := space.intersect_ray(PhysicsRayQueryParameters3D.create(tc - t_fwd * 8.0, tc + t_fwd * 8.0))
	_check(t_in.is_empty(), "Tunnel interior is passable")
	cm_t.clear()

	# 4. Rules: countdown -> wrong direction rejected -> start -> timer -> touch penalty -> missed penalty -> finish
	cm.reset_run()
	_check(cm.status == "countdown" and absf(cm.countdown_s - 3.0) < 0.01, "Starts in 3s countdown")
	cm.step(3.1, Vector3(350, 3, 95))
	_check(cm.status == "running" and cm.next_idx == 0 and cm.raw_time == 0.0, "Running after countdown, timer waits for start")

	# Cross start BACKWARDS (place behind-reverse at z=104 then move to z=96, fwd is +Z) -> must be rejected!
	cm.reset_run()
	cm.step(3.1, Vector3(350, 3, 104)) # start countdown finish on the far side of start gate
	cm.step(0.1, Vector3(350, 3, 96))  # cross backwards through start!
	_check(cm.next_idx == 0 and cm.raw_time == 0.0, "Wrong-direction start crossing rejected")

	# Cross start FORWARD (from z=96 to z=104)
	cm.step(0.1, Vector3(350, 3, 104))
	_check(cm.next_idx == 1, "Forward start crossing accepted")
	cm.step(1.5, Vector3(350, 3, 106))
	_check(cm.raw_time >= 1.49, "Timer runs after start crossing", "%.2fs" % cm.raw_time)

	# Touch penalty (+2s) + cooldown
	var fake_col := Node3D.new(); fake_col.set_meta("course_obs_idx", 1)
	_check(cm.register_touch(fake_col, 2.0), "First obstacle touch triggers penalty")
	_check(not cm.register_touch(fake_col, 2.3), "Touch cooldown ignores duplicate hit")
	_check(absf(cm.penalty_time - 2.0) < 0.01 and cm.collisions == 1, "Touch penalty is +2s", "%.1fs" % cm.penalty_time)
	fake_col.free()

	# Missed penalty: fly around g1 (x=370) and cross ring r1 (idx 2) forward!
	var r1_fwd: Vector3 = cm.obstacles[2]["fwd"]
	cm.step(0.1, Vector3(370, 4.5, 118))
	cm.step(0.1, r1_c - r1_fwd * 2.0)
	cm.step(0.1, r1_c + r1_fwd * 2.0)
	_check(cm.missed == 1 and absf(cm.penalty_time - 7.0) < 0.01 and cm.next_idx == 3, "Skipping g1 adds +5s missed penalty", "total_pen=%.1fs" % cm.penalty_time)

	# Crash = failure
	cm.register_crash()
	_check(cm.status == "failed", "Crash fails the course")

	# Complete a clean run (star calculation)
	cm.reset_run()
	cm.step(3.1, Vector3(350, 3, 95))
	cm.step(0.1, Vector3(350, 3, 105)) # start
	for i in range(1, cm.obstacles.size()):
		var ob: Dictionary = cm.obstacles[i]
		if str(ob["type"]) == "landing_pad":
			cm.step(0.2, ob["center"], true)
		else:
			var f_d: Vector3 = ob["fwd"]
			cm.step(0.1, ob["center"] - f_d * 2.0)
			cm.step(0.1, ob["center"] + f_d * 2.0)
	var res := cm.get_result()
	_check(res["status"] == "finished" and int(res["stars"]) == 3 and int(res["collisions"]) == 0, "Clean fast finish awards 3 stars", "stars=%d final=%.2fs" % [int(res["stars"]), float(res["final_time"])])

	# 5. Per-pilot Database save/load (isolated pilot, cleaned up after)
	var db_s: GDScript = load("res://scripts/database.gd")
	var db = db_s.new()
	var test_pilot := "__TEST_PARCOURS_TMP__"
	var prev_pilots: Dictionary = db.data["pilots"].duplicate(true)
	db.select_or_create_pilot(test_pilot)
	db.record_course_result("beginner", 42.5, 2, false, test_pilot)
	var b1: Dictionary = db.get_course_best("beginner", test_pilot)
	_check(absf(float(b1.get("best_time", -1.0)) - 42.5) < 0.01 and int(b1.get("best_stars", 0)) == 2, "DB stores best time & stars")
	db.record_course_result("beginner", 55.0, 1, false, test_pilot)
	var b2: Dictionary = db.get_course_best("beginner", test_pilot)
	_check(absf(float(b2.get("best_time", -1.0)) - 42.5) < 0.01, "DB keeps faster best time")
	db.data["pilots"] = prev_pilots
	db.active_pilot = str(db.data.get("last_pilot", ""))
	db.save_db()
	db.free()

	cm.clear()
	print("=== TEST PARCOURS SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)

extends SceneTree
## Professional UAV Training Engine & Reproducible Evaluation Tests
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_training_engine.gd

var passed := 0
var failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _initialize() -> void:
	var tm_s: GDScript = load("res://scripts/training/training_manager.gd")
	var tm = tm_s.new()

	# 1. Curriculum 5 progressive levels loaded
	var levels: Array = tm.curriculum.get("levels", [])
	_assert(levels.size() == 5, "Curriculum has 5 progressive levels (got %d)" % levels.size())

	# 2. Student & Instructor profiles
	var st: Dictionary = tm.create_student_profile("stu_01", "Alice Pilot")
	var inst: Dictionary = tm.create_instructor_profile("inst_01", "Capt. Bob")
	_assert(st["unlocked_level"] == "beginner" and inst["id"] == "inst_01", "Student & Instructor profiles created")

	# 3. Reproducible telemetry-based evaluation
	var samples := []
	for k in range(60): # 12s @ 5 Hz
		samples.append({"t": float(k) * 0.2, "alt": 12.0, "hspd": 1.2, "batt": 95.0 - float(k) * 0.05, "pos_err": 0.3, "tilt_deg": 6.0})
	var r1: Dictionary = tm.evaluate_session("stu_01", "BEG_HOVER_01", samples, [], "inst_01", "Clean hover")
	var r2: Dictionary = tm.evaluate_session("stu_01", "BEG_HOVER_01", samples, [], "inst_01", "Clean hover")
	_assert(absf(float(r1["score_pct"]) - float(r2["score_pct"])) < 1e-5 and bool(r1["passed"]), "Reproducible scoring (score=%.2f, grade=%s)" % [float(r1["score_pct"]), str(r1["grade"])])
	_assert(st["unlocked_level"] == "intermediate", "Progression unlocked intermediate level after passing BEG_HOVER_01")

	# 4. Critical safety violation penalty & failure
	var r_viol: Dictionary = tm.evaluate_session("stu_01", "INT_TRANS_01", samples, ["NFZ_BREACH"], "inst_01", "Entered NFZ")
	_assert(not bool(r_viol["passed"]) and (r_viol["safety_criteria"]["critical_violations"] as Array).has("NFZ_BREACH"), "Critical violation blocks pass & records NFZ_BREACH (score=%.2f)" % float(r_viol["score_pct"]))

	# 5. Training report generation
	var rep: Dictionary = tm.generate_training_report("stu_01")
	_assert(int(rep["total_sessions"]) == 3 and str(rep["disclaimer"]).find("Not a Regulatory") >= 0, "Training report generated with 3 sessions & non-regulatory disclaimer")

	print("=== TEST TRAINING ENGINE SUMMARY: %d passed, %d failed ===" % [passed, failed])
	quit(1 if failed > 0 else 0)

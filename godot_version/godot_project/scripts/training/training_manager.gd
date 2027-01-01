class_name TrainingManager
extends RefCounted
## Modular coordinator for Academy drills, curriculum levels, student/instructor profiles,
## reproducible telemetry-based evaluation, progression, and training reports.

const SchoolEvalRes := preload("res://scripts/school_eval.gd")
const AnalysisRes := preload("res://scripts/analysis.gd")
const EvalEngineRes := preload("res://scripts/training/evaluation_engine.gd")
const CURRICULUM_PATH := "res://data/training_curriculum.json"

var eval_engine := EvalEngineRes.new()
var curriculum: Dictionary = {}
var students: Dictionary = {}
var instructors: Dictionary = {}
var training_history: Array[Dictionary] = []

var active_mission: Dictionary = {}
var mission_time: float = 0.0
var active_course_id: String = ""
var instructor_freeze: bool = false
var active_drill: Dictionary = {}
var drill_time: float = 0.0
var drill_faults: Array[String] = []

func _init() -> void:
	load_curriculum(CURRICULUM_PATH)

func load_curriculum(path: String = CURRICULUM_PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		curriculum = parsed
		return true
	return false

func create_student_profile(student_id: String, full_name: String) -> Dictionary:
	if not students.has(student_id):
		students[student_id] = {
			"id": student_id,
			"name": full_name,
			"unlocked_level": "beginner",
			"completed_scenarios": [],
			"best_scores": {},
		}
	return students[student_id]

func create_instructor_profile(instructor_id: String, full_name: String) -> Dictionary:
	if not instructors.has(instructor_id):
		instructors[instructor_id] = {"id": instructor_id, "name": full_name}
	return instructors[instructor_id]

func get_scenario(code: String) -> Dictionary:
	for lvl in curriculum.get("levels", []):
		for sc in lvl.get("scenarios", []):
			if str(sc.get("code", "")) == code:
				var out: Dictionary = sc.duplicate(true)
				out["level_id"] = str(lvl.get("id", "beginner"))
				out["min_pass_score"] = float(lvl.get("min_pass_score", 75.0))
				return out
	return {}

func evaluate_session(student_id: String, scenario_code: String, samples: Array, safety_events: Array = [], instructor_id: String = "", comments: String = "") -> Dictionary:
	var sc := get_scenario(scenario_code)
	if sc.is_empty():
		sc = {"code": scenario_code, "min_pass_score": 75.0}
	var note := {"instructor_id": instructor_id, "comments": comments}
	var res := eval_engine.evaluate_from_telemetry(samples, sc, safety_events, note)
	res["student_id"] = student_id
	training_history.append(res)

	if students.has(student_id):
		var st: Dictionary = students[student_id]
		var prev := float(st["best_scores"].get(scenario_code, 0.0))
		st["best_scores"][scenario_code] = maxf(prev, float(res["score_pct"]))
		if bool(res["passed"]) and not (st["completed_scenarios"] as Array).has(scenario_code):
			(st["completed_scenarios"] as Array).append(scenario_code)
			_update_progression(st)
	return res

func _update_progression(st: Dictionary) -> void:
	var order := ["beginner", "intermediate", "advanced", "degraded", "professional"]
	var levels: Array = curriculum.get("levels", [])
	var highest := "beginner"
	for i in range(levels.size()):
		var lvl: Dictionary = levels[i]
		var all_done := true
		for sc in lvl.get("scenarios", []):
			if not (st["completed_scenarios"] as Array).has(str(sc.get("code", ""))):
				all_done = false
				break
		if all_done and i + 1 < order.size():
			highest = order[i + 1]
	st["unlocked_level"] = highest

func generate_training_report(student_id: String) -> Dictionary:
	var st: Dictionary = students.get(student_id, {})
	var student_evals: Array = []
	for h in training_history:
		if str(h.get("student_id", "")) == student_id:
			student_evals.append(h)
	return {
		"disclaimer": "Simulation Training Report Only — Not a Regulatory Aviation Certificate",
		"student": st,
		"total_sessions": student_evals.size(),
		"evaluations": student_evals,
	}

func reset_drill() -> void:
	active_drill.clear()
	drill_time = 0.0
	drill_faults.clear()
	instructor_freeze = false

func evaluate_flight_debrief(flight_log: Array, min_obs_seen: float, crashes_cnt: int, batt_pct: float, msgs: Dictionary = {}) -> Dictionary:
	return AnalysisRes.compute_debriefing(flight_log, min_obs_seen, crashes_cnt, batt_pct, msgs)

func evaluate_school_exercise(ex: Dictionary, metrics: Dictionary) -> Dictionary:
	return SchoolEvalRes.evaluate_exercise(ex, metrics)

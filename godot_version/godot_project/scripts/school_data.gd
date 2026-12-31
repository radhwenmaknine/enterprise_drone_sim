class_name SchoolData
extends RefCounted
## Loads editable offline JSON school curriculum (res://data/school/*.json)
## plus user-editable regulatory overrides (user://regulations_custom.json).

const BASE_DIR := "res://data/school/"
const CUSTOM_REG_PATH := "user://regulations_custom.json"

static var _loaded := false
static var modules: Array = []
static var theory: Dictionary = {}
static var reg_packs: Dictionary = {}
static var checklists: Dictionary = {}
static var badges: Array = []
static var exercises: Array = []

static func ensure_loaded(force: bool = false) -> void:
	if _loaded and not force:
		return
	var m_d := _read_json(BASE_DIR + "modules.json")
	modules = m_d.get("modules", []) if m_d is Dictionary else []
	theory = _read_json(BASE_DIR + "theory.json")
	var r_d := _read_json(BASE_DIR + "regulations.json")
	reg_packs = (r_d.get("packs", {}) as Dictionary).duplicate(true) if r_d is Dictionary else {}
	if FileAccess.file_exists(CUSTOM_REG_PATH):
		var c_d := _read_json(CUSTOM_REG_PATH)
		if c_d is Dictionary:
			for ck in c_d.keys():
				reg_packs[str(ck)] = c_d[ck]
	checklists = _read_json(BASE_DIR + "checklists.json")
	var b_d := _read_json(BASE_DIR + "badges.json")
	badges = b_d.get("badges", []) if b_d is Dictionary else []
	var e_d := _read_json(BASE_DIR + "exercises.json")
	exercises = e_d.get("exercises", []) if e_d is Dictionary else []
	_loaded = true

static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}

static func tr_field(d: Dictionary, lang: String, fallback: String = "") -> String:
	if d.has(lang) and str(d[lang]) != "":
		return str(d[lang])
	if d.has("en") and str(d["en"]) != "":
		return str(d["en"])
	return fallback

static func tr_list(d: Dictionary, lang: String) -> Array:
	if d.has(lang) and d[lang] is Array:
		return d[lang]
	if d.has("en") and d["en"] is Array:
		return d["en"]
	return []

static func get_exercise(ex_id: String) -> Dictionary:
	ensure_loaded()
	for ex in exercises:
		if str(ex.get("id", "")) == ex_id:
			return ex
	return {}

static func get_module(mod_id: String) -> Dictionary:
	ensure_loaded()
	for m in modules:
		if str(m.get("id", "")) == mod_id:
			return m
	return {}

static func get_reg_pack(code: String) -> Dictionary:
	ensure_loaded()
	if reg_packs.has(code):
		return reg_packs[code]
	return reg_packs.get("EU", {})

static func save_custom_reg_pack(code: String, pack: Dictionary) -> bool:
	ensure_loaded()
	var custom := {}
	if FileAccess.file_exists(CUSTOM_REG_PATH):
		custom = _read_json(CUSTOM_REG_PATH)
	var d := Time.get_date_dict_from_system()
	var p_copy := pack.duplicate(true)
	p_copy["updated_at"] = "%04d-%02d-%02d" % [d["year"], d["month"], d["day"]]
	custom[code] = p_copy
	reg_packs[code] = p_copy
	var f := FileAccess.open(CUSTOM_REG_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(custom, "  "))
	f.close()
	return true

static func get_exam_questions(count: int = 10) -> Array:
	ensure_loaded()
	var src: Array = (theory.get("questions", []) as Array).duplicate()
	src.shuffle()
	var n := mini(count, src.size())
	return src.slice(0, n)

static func grade_quiz(questions: Array, answers: Array) -> Dictionary:
	var correct := 0
	var details: Array = []
	for i in range(questions.size()):
		var q: Dictionary = questions[i]
		var picked := int(answers[i]) if i < answers.size() else -1
		var ans := int(q.get("ans", 0))
		var ok := (picked == ans)
		if ok:
			correct += 1
		details.append({"id": str(q.get("id", "")), "topic": str(q.get("topic", "")), "picked": picked, "ans": ans, "ok": ok})
	var pct := int(round(100.0 * float(correct) / float(maxi(1, questions.size()))))
	var pass_pct := int(theory.get("pass_pct", 75))
	return {"correct": correct, "total": questions.size(), "pct": pct, "passed": pct >= pass_pct, "details": details}

## Placement test at enrollment: maps theory+experience answers -> starting module & level
static func score_placement(quiz_pct: int, exp_hours: int) -> Dictionary:
	var level := "beginner"
	var start_module := "m1_theory"
	var assist_level := 0
	if quiz_pct >= 80 and exp_hours >= 20:
		level = "advanced"
		start_module = "m4_emergency"
		assist_level = 2
	elif quiz_pct >= 65 and exp_hours >= 5:
		level = "intermediate"
		start_module = "m3_mastery"
		assist_level = 1
	elif quiz_pct >= 50:
		level = "novice"
		start_module = "m2_basics"
		assist_level = 0
	return {"level": level, "start_module": start_module, "assist_level": assist_level, "quiz_pct": quiz_pct, "exp_hours": exp_hours}

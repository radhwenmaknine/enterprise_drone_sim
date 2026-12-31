class_name SchoolEval
extends RefCounted
## Professional Remote Pilot School evaluation, progression, badges,
## eliminatory faults, logbook & Simulator Training Attestation generator.

const SD := preload("res://scripts/school_data.gd")

const FAULT_TEXT := {
	"CRASH": {
		"en": "ELIMINATORY: Aircraft collision / crash",
		"fr": "ÉLIMINATOIRE : Collision / crash de l'appareil",
		"ar": "خطأ إقصائي: اصطدام / تحطم الطائرة",
	},
	"NFZ_BREACH": {
		"en": "ELIMINATORY: No-Fly Zone (NFZ) breach",
		"fr": "ÉLIMINATOIRE : Violation de zone interdite (NFZ)",
		"ar": "خطأ إقصائي: اختراق منطقة حظر طيران (NFZ)",
	},
	"NO_PREFLIGHT": {
		"en": "ELIMINATORY: Preflight inspection skipped",
		"fr": "ÉLIMINATOIRE : Inspection pré-vol non effectuée",
		"ar": "خطأ إقصائي: تخطي الفحص قبل الإقلاع",
	},
	"ALT_EXCEED": {
		"en": "ELIMINATORY: Legal ceiling exceeded",
		"fr": "ÉLIMINATOIRE : Dépassement du plafond légal",
		"ar": "خطأ إقصائي: تجاوز الارتفاع القانوني",
	},
	"AIRCRAFT_CONFLICT": {
		"en": "ELIMINATORY: Failed to yield to manned aircraft",
		"fr": "ÉLIMINATOIRE : Non-respect de la priorité aéronef habité",
		"ar": "خطأ إقصائي: عدم إفساح المجال للطائرة المأهولة",
	},
	"BATT_DEPLETED": {
		"en": "ELIMINATORY: Battery depleted before touchdown",
		"fr": "ÉLIMINATOIRE : Batterie épuisée avant l'atterrissage",
		"ar": "خطأ إقصائي: نفاد البطارية قبل الهبوط",
	},
}

static func ensure_school_state(prof: Dictionary) -> Dictionary:
	if not prof.has("school") or not (prof["school"] is Dictionary):
		prof["school"] = {
			"placement_done": false,
			"level": "beginner",
			"country": "EU",
			"assist_level": 0,
			"lessons_read": [],
			"best_exam_pct": 0,
			"exam_attempts": 0,
			"inspected_parts": [],
			"checks_before": [],
			"checks_during": [],
			"checks_after": [],
			"exercises": {},
			"modules_validated": [],
			"badges": [],
			"assignments": [],
			"logbook": [],
			"competencies": {"precision": 0, "smoothness": 0, "safety": 0, "procedures": 0, "decisions": 0},
		}
	return prof["school"]

static func fault_label(code: String, lang: String) -> String:
	var d: Dictionary = FAULT_TEXT.get(code, {})
	return SD.tr_field(d, lang, code)

static func is_module_unlocked(mod_id: String, school: Dictionary) -> bool:
	SD.ensure_loaded()
	var m := SD.get_module(mod_id)
	if m.is_empty():
		return false
	# Placement bypass unlocks up to assigned starting module
	var order := int(m.get("order", 1))
	var lvl := str(school.get("level", "beginner"))
	if lvl == "advanced" and order <= 4:
		return true
	if lvl == "intermediate" and order <= 3:
		return true
	if lvl == "novice" and order <= 2:
		return true
	var prereqs: Array = m.get("prerequisites", [])
	for pr in prereqs:
		if not is_module_completed(str(pr), school):
			return false
	return true

static func is_module_completed(mod_id: String, school: Dictionary) -> bool:
	if (school.get("modules_validated", []) as Array).has(mod_id):
		return true
	SD.ensure_loaded()
	var m := SD.get_module(mod_id)
	if m.is_empty():
		return false
	var crit: Dictionary = m.get("pass_criteria", {})
	if mod_id == "m1_theory":
		var need_l := int(crit.get("lessons_read", 7))
		var need_p := int(crit.get("exam_min_pct", 75))
		return (school.get("lessons_read", []) as Array).size() >= need_l and int(school.get("best_exam_pct", 0)) >= need_p
	var ex_map: Dictionary = school.get("exercises", {})
	var passed_cnt := 0
	for ex_id in m.get("items", []):
		var st: Dictionary = ex_map.get(str(ex_id), {})
		if bool(st.get("passed", false)):
			passed_cnt += 1
	return passed_cnt >= int(crit.get("exercises_passed", (m.get("items", []) as Array).size()))

## 5-axis professional rubric with eliminatory faults & remedial advice
static func evaluate_exercise(ex: Dictionary, metrics: Dictionary, lang: String = "fr") -> Dictionary:
	var min_score := int(ex.get("min_score", 70))
	var max_err := float(metrics.get("land_err_m", 1.2))
	var gates_hit := int(metrics.get("gates_hit", 0))
	var gates_total := int(metrics.get("gates_total", 0))
	var avg_jerk := float(metrics.get("avg_jerk", 0.35))
	var min_obs := float(metrics.get("min_obs_m", 12.0))
	var preflight_ok := bool(metrics.get("preflight_ok", true))
	var checklist_pct := float(metrics.get("checklist_pct", 1.0))
	var batt_end := float(metrics.get("batt_end_pct", 65.0))
	var time_frac := clampf(float(metrics.get("time_left_frac", 0.5)), 0.0, 1.0)
	var faults_in: Array = metrics.get("faults", [])

	var gate_ratio := 1.0 if gates_total <= 0 else clampf(float(gates_hit) / float(gates_total), 0.0, 1.0)
	var precision := clampi(int(round(gate_ratio * 75.0 + clampf(1.0 - max_err / 6.0, 0.0, 1.0) * 25.0)), 0, 100)
	var smoothness := clampi(int(round(100.0 - avg_jerk * 26.0)), 15, 100)
	var safety := clampi(int(round(100.0 - (22.0 if min_obs < 3.5 else (10.0 if min_obs < 5.5 else 0.0)) - float(faults_in.size()) * 25.0)), 0, 100)
	var procedures := clampi(int(round((55.0 if preflight_ok else 10.0) + checklist_pct * 45.0)), 0, 100)
	var decisions := clampi(int(round(40.0 + time_frac * 25.0 + (35.0 if batt_end >= 20.0 else batt_end * 1.4))), 0, 100)

	# Eliminatory faults force immediate fail regardless of raw score
	var elim_triggered: Array[String] = []
	var allowed_elim: Array = ex.get("elim_faults", ["CRASH", "NFZ_BREACH"])
	for fc in faults_in:
		var fcs := str(fc)
		if (fcs in allowed_elim or fcs in ["CRASH", "NO_PREFLIGHT", "ALT_EXCEED"]) and not elim_triggered.has(fcs):
			elim_triggered.append(fcs)

	var weighted := int(round(precision * 0.24 + smoothness * 0.16 + safety * 0.26 + procedures * 0.18 + decisions * 0.16))
	var passed := elim_triggered.is_empty() and weighted >= min_score and (gates_total <= 0 or gates_hit >= gates_total)
	var grade := "F" if not elim_triggered.is_empty() else ("A" if weighted >= 88 else ("B" if weighted >= 78 else ("C" if weighted >= 68 else ("D" if weighted >= 55 else "F"))))

	# Recommend remedial exercise based on weakest axis or fault
	var remedial := str(ex.get("remedial", "ex_hover"))
	if not elim_triggered.is_empty():
		if elim_triggered.has("AIRCRAFT_CONFLICT"): remedial = "em_aircraft"
		elif elim_triggered.has("NFZ_BREACH"): remedial = "regulation"
		elif elim_triggered.has("NO_PREFLIGHT"): remedial = "preflight"
		elif elim_triggered.has("CRASH"): remedial = "ex_hover"
	elif not passed:
		var lowest := precision
		if smoothness < lowest: lowest = smoothness; remedial = "ex_circle"
		if safety < lowest: lowest = safety; remedial = "ex_vlos"
		if procedures < lowest: lowest = procedures; remedial = "preflight"
		if decisions < lowest: remedial = "em_batt"

	var fault_msgs: Array[String] = []
	for ef in elim_triggered:
		fault_msgs.append(fault_label(ef, lang))

	return {
		"exercise_id": str(ex.get("id", "")),
		"precision": precision,
		"smoothness": smoothness,
		"safety": safety,
		"procedures": procedures,
		"decisions": decisions,
		"score": weighted,
		"grade": grade,
		"passed": passed,
		"elim_faults": elim_triggered,
		"fault_msgs": fault_msgs,
		"remedial": remedial,
	}

## Records exercise outcome, updates competencies, reduces assistance progressively, awards badges & logs flight
static func record_exercise_result(school: Dictionary, ex: Dictionary, eval_res: Dictionary, duration_s: float, drone_name: String) -> Array[String]:
	var ex_id := str(ex.get("id", ""))
	var ex_map: Dictionary = school["exercises"]
	var cur: Dictionary = ex_map.get(ex_id, {"passed": false, "best_score": 0, "attempts": 0, "clean_streak": 0, "grade": "F"})
	cur["attempts"] = int(cur.get("attempts", 0)) + 1
	cur["best_score"] = maxi(int(cur.get("best_score", 0)), int(eval_res["score"]))
	cur["last_grade"] = str(eval_res["grade"])
	if bool(eval_res["passed"]):
		cur["passed"] = true
		cur["clean_streak"] = int(cur.get("clean_streak", 0)) + 1
		# Progressively reduce virtual instructor assistance (0→1→2→3) after clean passes
		if int(eval_res["score"]) >= 82 and int(school.get("assist_level", 0)) < 3:
			school["assist_level"] = mini(3, int(school.get("assist_level", 0)) + 1)
	else:
		cur["clean_streak"] = 0
	ex_map[ex_id] = cur

	# Update rolling competency averages
	var comps: Dictionary = school["competencies"]
	for ax in ["precision", "smoothness", "safety", "procedures", "decisions"]:
		var prev := int(comps.get(ax, 0))
		var val := int(eval_res.get(ax, 0))
		comps[ax] = val if prev == 0 else int(round(prev * 0.65 + val * 0.35))

	# Append to student logbook (Carnet de vol)
	var d := Time.get_datetime_dict_from_system()
	var dt_str := "%04d-%02d-%02d %02d:%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"]]
	var lb: Array = school["logbook"]
	lb.push_front({
		"date": dt_str,
		"exercise": ex_id,
		"mode": str(ex.get("mode", "vlos")).to_upper(),
		"drone": drone_name,
		"duration_s": round(duration_s * 10.0) / 10.0,
		"score": int(eval_res["score"]),
		"grade": str(eval_res["grade"]),
		"passed": bool(eval_res["passed"]),
		"faults": eval_res["elim_faults"],
	})
	if lb.size() > 150:
		lb.resize(150)

	# Remove from instructor assignments if passed
	if bool(eval_res["passed"]):
		var assigns: Array = school.get("assignments", [])
		assigns.erase(ex_id)
		school["assignments"] = assigns

	return refresh_badges(school)

static func refresh_badges(school: Dictionary) -> Array[String]:
	SD.ensure_loaded()
	var earned: Array = school.get("badges", [])
	var newly: Array[String] = []
	var ex_map: Dictionary = school.get("exercises", {})
	for b in SD.badges:
		var bid := str(b.get("id", ""))
		if earned.has(bid):
			continue
		var cond := str(b.get("cond", ""))
		var ok := false
		if cond == "preflight":
			ok = (school.get("inspected_parts", []) as Array).size() >= 7
		elif cond.begins_with("m"):
			ok = is_module_completed(cond, school)
		else:
			ok = bool((ex_map.get(cond, {}) as Dictionary).get("passed", false))
		if ok:
			earned.append(bid)
			newly.append(bid)
	school["badges"] = earned
	return newly

## Exports official-looking Simulator Training Attestation (explicitly NOT an official pilot license!)
static func export_attestation_html(pilot_name: String, school: Dictionary, lang: String = "fr") -> String:
	SD.ensure_loaded()
	var safe_nm := pilot_name.strip_edges()
	if safe_nm == "":
		return ""
	var done_mods := 0
	var rows := ""
	for m in SD.modules:
		var mid := str(m["id"])
		var ok := is_module_completed(mid, school)
		if ok:
			done_mods += 1
		var st_txt := "VALIDÉ" if ok else "EN COURS"
		if lang == "en": st_txt = "PASSED" if ok else "IN PROGRESS"
		elif lang == "ar": st_txt = "مكتمل" if ok else "قيد التدريب"
		rows += "<tr><td>%s</td><td>%d min</td><td><b>%s</b></td></tr>" % [SD.tr_field(m["title"], lang), int(m["duration_min"]), st_txt]
	var comps: Dictionary = school.get("competencies", {})
	var lb: Array = school.get("logbook", [])
	var total_s := 0.0
	for e in lb:
		total_s += float(e.get("duration_s", 0.0))
	var disclaimer := "Cette attestation confirme uniquement un entraînement sur simulateur. Elle ne remplace PAS un certificat officiel ni une licence délivrée par l'autorité aéronautique."
	var title_t := "Attestation d'entraînement sur simulateur"
	if lang == "en":
		title_t = "Simulator Training Attestation"
		disclaimer = "This document confirms simulator training only. It does NOT replace an official certificate or license issued by a civil aviation authority."
	elif lang == "ar":
		title_t = "إفادة تدريب على المحاكي"
		disclaimer = "تؤكد هذه الإفادة إتمام التدريب على المحاكي فقط، ولا تحل محل الشهادة أو الرخصة الرسمية الصادرة عن سلطة الطيران المدني."
	var html := """<!DOCTYPE html><html><head><meta charset="utf-8"><title>%s - %s</title>
<style>body{font-family:Segoe UI,Arial,sans-serif;background:#0b1220;color:#e2e8f0;padding:32px}
.card{max-width:780px;margin:auto;background:#111a2c;border:2px solid #22c55e;border-radius:12px;padding:28px}
table{width:100%%;border-collapse:collapse;margin-top:14px}td,th{border:1px solid #334155;padding:8px;text-align:left}
.disc{margin-top:18px;padding:10px;border-left:4px solid #f59e0b;background:#1e293b;font-size:12px;color:#fcd34d}</style></head>
<body><div class="card"><h1>%s</h1><h2>%s</h2>
<p>Modules: <b>%d/5</b> · Exam: <b>%d%%</b> · Logged time: <b>%.1f min</b> · Precision: %d%% · Smoothness: %d%% · Safety: %d%% · Procedures: %d%% · Decisions: %d%%</p>
<table><tr><th>Module</th><th>Duration</th><th>Status</th></tr>%s</table>
<div class="disc">%s</div></div></body></html>""" % [
		title_t, safe_nm, title_t, safe_nm, done_mods, int(school.get("best_exam_pct", 0)), total_s / 60.0,
		int(comps.get("precision", 0)), int(comps.get("smoothness", 0)), int(comps.get("safety", 0)),
		int(comps.get("procedures", 0)), int(comps.get("decisions", 0)), rows, disclaimer,
	]
	var out_path := "user://attestation_ecole_%s.html" % safe_nm.replace(" ", "_")
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(html)
	f.close()
	return out_path

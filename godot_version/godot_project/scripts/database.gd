extends Node
## Offline persistent JSON database for multi-pilot profiles, missions, flights & crashes
## File: user://drone_sim_db.json (Autoload: Database)

signal pilot_changed(pilot_name: String)

const DB_PATH := "user://drone_sim_db.json"
const DB_BACKUP_PATH := "user://drone_sim_db.backup.json"

var active_pilot := ""
var data := {
	"version": 1,
	"last_pilot": "",
	"pilots": {},
}

func _ready() -> void:
	load_db()

func _try_parse_db(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary and parsed.has("pilots"):
		return parsed
	return {}

func load_db() -> void:
	var loaded := _try_parse_db(DB_PATH)
	if loaded.is_empty():
		# Automatic fallback recovery from backup if primary JSON was corrupted
		loaded = _try_parse_db(DB_BACKUP_PATH)
	if loaded.is_empty():
		save_db()
		return
	data = loaded
	active_pilot = str(data.get("last_pilot", ""))
	if active_pilot != "" and not data["pilots"].has(active_pilot):
		active_pilot = ""

func save_db() -> void:
	data["last_pilot"] = active_pilot
	var payload := JSON.stringify(data, "\t")
	# Keep rolling backup of last valid database before overwriting
	if FileAccess.file_exists(DB_PATH):
		var old_f := FileAccess.open(DB_PATH, FileAccess.READ)
		if old_f != null:
			var old_txt := old_f.get_as_text()
			old_f.close()
			if old_txt.length() > 10:
				var bf := FileAccess.open(DB_BACKUP_PATH, FileAccess.WRITE)
				if bf != null:
					bf.store_string(old_txt)
					bf.close()
	var f := FileAccess.open(DB_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(payload)
	f.close()

func get_global_stats() -> Dictionary:
	var p_names := list_pilots()
	var total_f := 0
	var total_s := 0.0
	var total_c := 0
	var cert_cnt := 0
	var pct_sum := 0
	for nm in p_names:
		var prof := get_profile(nm)
		total_f += int(prof.get("total_flights", 0))
		total_s += float(prof.get("total_flight_sec", 0.0))
		total_c += int(prof.get("total_crashes", 0))
		if is_ready_for_real_flight(nm):
			cert_cnt += 1
		pct_sum += int(get_pilot_summary(nm)["pct"])
	return {
		"pilots_count": p_names.size(),
		"certified_count": cert_cnt,
		"total_flights": total_f,
		"total_hours": total_s / 3600.0,
		"total_crashes": total_c,
		"avg_readiness_pct": int(round(float(pct_sum) / float(maxi(1, p_names.size())))) if p_names.size() > 0 else 0,
	}

func _now_str() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d %02d:%02d" % [d["year"], d["month"], d["day"], d["hour"], d["minute"]]

func _clean_name(raw: String) -> String:
	return raw.strip_edges().substr(0, 32)

func select_or_create_pilot(raw_name: String) -> String:
	var nm := _clean_name(raw_name)
	if nm == "":
		return ""
	var pilots: Dictionary = data["pilots"]
	if not pilots.has(nm):
		pilots[nm] = {
			"name": nm,
			"created_at": _now_str(),
			"last_active": _now_str(),
			"total_flights": 0,
			"total_flight_sec": 0.0,
			"total_crashes": 0,
			"total_photos": 0,
			"total_pins": 0,
			"missions": {},
			"history": [],
		}
	else:
		pilots[nm]["last_active"] = _now_str()
	active_pilot = nm
	save_db()
	pilot_changed.emit(active_pilot)
	return active_pilot

func delete_pilot(nm: String) -> void:
	var pilots: Dictionary = data["pilots"]
	if pilots.has(nm):
		pilots.erase(nm)
		if active_pilot == nm:
			active_pilot = ""
		save_db()
		pilot_changed.emit(active_pilot)

func list_pilots() -> Array[String]:
	var out: Array[String] = []
	for k in (data["pilots"] as Dictionary).keys():
		out.append(str(k))
	out.sort()
	return out

func get_profile(nm: String = "") -> Dictionary:
	var target := active_pilot if nm == "" else nm
	var pilots: Dictionary = data["pilots"]
	if target == "" or not pilots.has(target):
		return {}
	return pilots[target]

func get_mission_state(mission_id: String, nm: String = "") -> Dictionary:
	var prof := get_profile(nm)
	if prof.is_empty():
		return {"passed": false, "stars": 0, "best_score": 0, "attempts": 0, "crashes": 0}
	var ms: Dictionary = prof.get("missions", {})
	return ms.get(mission_id, {"passed": false, "stars": 0, "best_score": 0, "attempts": 0, "crashes": 0})

func record_mission_attempt(mission_id: String) -> void:
	var prof := get_profile()
	if prof.is_empty():
		return
	var ms: Dictionary = prof["missions"]
	var cur: Dictionary = ms.get(mission_id, {"passed": false, "stars": 0, "best_score": 0, "attempts": 0, "crashes": 0})
	cur["attempts"] = int(cur.get("attempts", 0)) + 1
	ms[mission_id] = cur
	prof["last_active"] = _now_str()
	save_db()

func record_mission_pass(mission_id: String, stars: int, score: int, time_left: float) -> void:
	var prof := get_profile()
	if prof.is_empty():
		return
	var ms: Dictionary = prof["missions"]
	var cur: Dictionary = ms.get(mission_id, {"passed": false, "stars": 0, "best_score": 0, "attempts": 1, "crashes": 0, "best_time_left": 0.0})
	cur["passed"] = true
	cur["stars"] = maxi(int(cur.get("stars", 0)), stars)
	cur["best_score"] = maxi(int(cur.get("best_score", 0)), score)
	cur["best_time_left"] = maxf(float(cur.get("best_time_left", 0.0)), time_left)
	ms[mission_id] = cur
	prof["last_active"] = _now_str()
	save_db()

func record_flight_event(drone_name: String, mode_str: String, duration_sec: float, status: String, mission_code: String = "", score: int = 0, stars: int = 0) -> void:
	var prof := get_profile()
	if prof.is_empty():
		return
	prof["total_flights"] = int(prof.get("total_flights", 0)) + 1
	prof["total_flight_sec"] = float(prof.get("total_flight_sec", 0.0)) + maxf(0.0, duration_sec)
	if status == "CRASH":
		prof["total_crashes"] = int(prof.get("total_crashes", 0)) + 1
	var hist: Array = prof["history"]
	hist.push_front({
		"date": _now_str(),
		"drone": drone_name,
		"mode": mode_str,
		"mission": mission_code if mission_code != "" else "LIBRE",
		"duration_s": roundf(duration_sec * 10.0) / 10.0,
		"status": status,
		"score": score,
		"stars": stars,
	})
	if hist.size() > 80:
		hist.resize(80)
	prof["last_active"] = _now_str()
	save_db()

func record_photo() -> void:
	var prof := get_profile()
	if prof.is_empty():
		return
	prof["total_photos"] = int(prof.get("total_photos", 0)) + 1
	save_db()

func record_pin() -> void:
	var prof := get_profile()
	if prof.is_empty():
		return
	prof["total_pins"] = int(prof.get("total_pins", 0)) + 1
	save_db()

func get_pilot_summary(nm: String = "") -> Dictionary:
	var prof := get_profile(nm)
	if prof.is_empty():
		return {"passed": 0, "total": AcademyData.MISSIONS.size(), "stars": 0, "max_stars": AcademyData.MISSIONS.size() * 3, "pct": 0}
	var passed := 0
	var stars := 0
	var ms: Dictionary = prof.get("missions", {})
	for m in AcademyData.MISSIONS:
		var st: Dictionary = ms.get(str(m["id"]), {})
		if bool(st.get("passed", false)):
			passed += 1
			stars += int(st.get("stars", 0))
	return {
		"passed": passed,
		"total": AcademyData.MISSIONS.size(),
		"stars": stars,
		"max_stars": AcademyData.MISSIONS.size() * 3,
		"pct": int(round(100.0 * float(passed) / float(AcademyData.MISSIONS.size()))),
	}

func set_pilot_note(nm: String, note: String) -> void:
	var prof := get_profile(nm)
	if prof.is_empty():
		return
	prof["instructor_note"] = note.strip_edges().substr(0, 400)
	prof["last_active"] = _now_str()
	save_db()

func is_ready_for_real_flight(nm: String = "") -> bool:
	var prof := get_profile(nm)
	if prof.is_empty():
		return false
	var ms: Dictionary = prof.get("missions", {})
	for req in ["l1_hover", "l2_box", "l3_camera", "l4_rth", "l10_atti"]:
		if not bool((ms.get(req, {}) as Dictionary).get("passed", false)):
			return false
	return true

func export_pilot_certificate_html(nm: String = "") -> String:
	var target := active_pilot if nm == "" else nm
	var prof := get_profile(target)
	if prof.is_empty():
		return ""
	var s := get_pilot_summary(target)
	var ready := is_ready_for_real_flight(target)
	var badge := "Attestation d'entraînement sur simulateur (VALIDÉE)" if ready else "Attestation d'entraînement sur simulateur (EN COURS)"
	var badge_col := "#16a34a" if ready else "#d97706"
	var rows := ""
	for m in AcademyData.MISSIONS:
		var st := get_mission_state(str(m["id"]), target)
		var passed := bool(st.get("passed", false))
		var stars := "★".repeat(int(st.get("stars", 0))) + "☆".repeat(3 - int(st.get("stars", 0)))
		rows += "<tr><td><b>%s</b></td><td>%s</td><td>%s</td><td>%s</td><td>%d</td><td>%d</td><td>%d</td></tr>\n" % [
			m["code"], m["title"],
			"RÉUSSI" if passed else "À FAIRE",
			stars, int(st.get("best_score", 0)),
			int(st.get("attempts", 0)), int(st.get("crashes", 0)),
		]
	var note := str(prof.get("instructor_note", "")).replace("<", "&lt;").replace(">", "&gt;")
	var safe_name := target.replace("<", "&lt;").replace(">", "&gt;")
	var path := "user://fiche_pilote_%s_%d.html" % [target.replace(" ", "_"), Time.get_unix_time_from_system()]
	var html := """<!DOCTYPE html><html lang="fr"><head><meta charset="UTF-8"><title>Fiche Élève - %s</title>
<style>
body{font-family:'Segoe UI',system-ui,sans-serif;margin:32px;color:#0f172a;background:#f8fafc;}
.sheet{background:#fff;border:2px solid #0f172a;border-radius:10px;padding:24px 28px;max-width:860px;margin:auto;}
h1{margin:0;font-size:22px;} .sub{color:#475569;margin:4px 0 14px;font-size:13px;}
.badge{display:inline-block;padding:6px 14px;border-radius:6px;color:#fff;font-weight:800;background:%s;margin-bottom:16px;}
.kpis{display:flex;gap:12px;flex-wrap:wrap;margin-bottom:16px;}
.kpi{border:1px solid #cbd5e1;border-radius:8px;padding:8px 14px;min-width:110px;}
.kpi small{display:block;font-size:10px;color:#64748b;text-transform:uppercase;} .kpi b{font-size:18px;}
table{width:100%%;border-collapse:collapse;font-size:12px;margin:12px 0 18px;}
th,td{border:1px solid #cbd5e1;padding:6px 8px;text-align:left;} th{background:#0f172a;color:#fff;}
.note{border:1px solid #cbd5e1;border-radius:6px;padding:10px;background:#f1f5f9;font-size:12px;min-height:42px;}
.sig{display:flex;justify-content:space-between;margin-top:28px;font-size:12px;}
.sig div{width:44%%;border-top:1px solid #334155;padding-top:6px;}
@media print{body{background:#fff;margin:8px;}}
</style></head><body><div class="sheet">
<h1>FICHE DE FORMATION &amp; ÉVALUATION PILOTE DRONE</h1>
<div class="sub">Stagiaire : <b>%s</b> · Date : %s · Préparation globale : %d%%</div>
<div class="badge">%s</div>
<div class="kpis">
<div class="kpi"><small>Missions</small><b>%d / %d</b></div>
<div class="kpi"><small>Étoiles</small><b>%d / %d ★</b></div>
<div class="kpi"><small>Vols totaux</small><b>%d</b></div>
<div class="kpi"><small>Temps de vol</small><b>%.0f s</b></div>
<div class="kpi"><small>Crashs</small><b>%d</b></div>
</div>
<table><thead><tr><th>Code</th><th>Mission</th><th>État</th><th>Note</th><th>Score</th><th>Essais</th><th>Crashs</th></tr></thead><tbody>%s</tbody></table>
<div style="font-size:12px;font-weight:700;margin-bottom:4px;">Observations du Moniteur :</div>
<div class="note">%s</div>
<div class="sig"><div>Signature du Moniteur</div><div>Signature du Stagiaire</div></div>
<p style="font-size:11px;color:#64748b;margin-top:16px;">Validation « Attestation d'entraînement sur simulateur » : réussite obligatoire de L1, L2, L3, L4 et L10 (ATTI). Astuce : Ctrl+P → Enregistrer en PDF.</p>
</div></body></html>""" % [safe_name, badge_col, safe_name, _now_str(), int(s["pct"]), badge, int(s["passed"]), int(s["total"]), int(s["stars"]), int(s["max_stars"]), int(prof.get("total_flights", 0)), float(prof.get("total_flight_sec", 0.0)), int(prof.get("total_crashes", 0)), rows, note if note != "" else "Aucune observation saisie."]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(html)
	f.close()
	return path

func export_all_csv() -> String:
	var path := "user://pilots_database_%d.csv" % Time.get_unix_time_from_system()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_line("pilot_name,last_active,flights,flight_sec,crashes,photos,pins,missions_passed,stars,readiness_pct")
	for nm in list_pilots():
		var p := get_profile(nm)
		var s := get_pilot_summary(nm)
		f.store_line("%s,%s,%d,%.1f,%d,%d,%d,%d/%d,%d/%d,%d%%" % [
			nm.replace(",", " "), str(p.get("last_active", "")),
			int(p.get("total_flights", 0)), float(p.get("total_flight_sec", 0.0)),
			int(p.get("total_crashes", 0)), int(p.get("total_photos", 0)),
			int(p.get("total_pins", 0)), int(s["passed"]), int(s["total"]),
			int(s["stars"]), int(s["max_stars"]), int(s["pct"]),
		])
	f.close()
	return path

func get_course_best(course_id: String, pilot_name: String = "") -> Dictionary:
	var nm := pilot_name if pilot_name != "" else active_pilot
	var prof := get_profile(nm)
	if prof.is_empty():
		return {}
	var courses: Dictionary = prof.get("courses", {})
	if not courses.has(course_id):
		return {}
	return (courses[course_id] as Dictionary).duplicate(true)

func record_course_result(course_id: String, final_time: float, stars: int, failed: bool = false, pilot_name: String = "") -> Dictionary:
	var nm := pilot_name if pilot_name != "" else active_pilot
	if nm == "":
		return {}
	var pilots: Dictionary = data["pilots"]
	if not pilots.has(nm):
		select_or_create_pilot(nm)
	var prof: Dictionary = pilots[nm]
	if not prof.has("courses") or not (prof["courses"] is Dictionary):
		prof["courses"] = {}
	var courses: Dictionary = prof["courses"]
	var cur: Dictionary = courses.get(course_id, {"best_time": -1.0, "best_stars": 0, "attempts": 0, "crashes": 0})
	cur["attempts"] = int(cur.get("attempts", 0)) + 1
	if failed:
		cur["crashes"] = int(cur.get("crashes", 0)) + 1
	else:
		var prev_best := float(cur.get("best_time", -1.0))
		if prev_best < 0.0 or final_time < prev_best:
			cur["best_time"] = final_time
		if stars > int(cur.get("best_stars", 0)):
			cur["best_stars"] = stars
	courses[course_id] = cur
	prof["last_active"] = _now_str()
	save_db()
	return cur.duplicate(true)

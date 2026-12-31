class_name Analysis
extends RefCounted
const DD := preload("res://scripts/drone_data.gd")
## Professional Drone Analytics:
## 1. DJI Real Flight Log CSV Parser & Physics Calibration (with curve overlay)
## 2. Automatic Pilot Debriefing (precision, smoothness, safety, battery, targeted advice)
## 3. Photo Overlap & Uncovered Zone Coverage Calculator
## 4. Full Enterprise Inspection Report HTML (photos, temps, defects, recommendations)

static func shape_axis(raw_in: float, dz: float, expo_val: float, trim_val: float = 0.0, inv_flag: bool = false) -> float:
	var raw := raw_in - trim_val
	if inv_flag:
		raw = -raw
	raw = clampf(raw, -1.0, 1.0)
	if absf(raw) < dz:
		return 0.0
	var norm := signf(raw) * ((absf(raw) - dz) / maxf(0.05, 1.0 - dz))
	return clampf(norm * (1.0 - expo_val) + (norm * norm * norm) * expo_val, -1.0, 1.0)

static func get_sample_dji_log() -> Array[Dictionary]:
	# Built-in reference DJI flight telemetry profile (real-world ascent, cruise & descent)
	var out: Array[Dictionary] = []
	for i in range(61):
		var t := float(i) * 0.5
		var alt := 0.0
		var spd := 0.0
		if t < 6.0:
			alt = 0.2 + (t / 6.0) * 18.0
			spd = 1.2
		elif t < 22.0:
			alt = 18.2 + sin(t * 0.3) * 0.6
			spd = 9.8 + sin(t * 0.7) * 0.9
		else:
			alt = maxf(0.2, 18.2 - (t - 22.0) * 2.2)
			spd = 2.0
		var batt := maxf(15.0, 100.0 - t * 1.15)
		out.append({"t": t, "alt": alt, "hspd": spd, "batt": batt})
	return out

static func parse_dji_csv(path: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	var header := f.get_line().to_lower().split(",")
	var i_t := header.find("time_s")
	if i_t < 0: i_t = 0
	var i_alt := header.find("alt_m")
	if i_alt < 0: i_alt = 3
	var i_spd := header.find("hspd_ms")
	if i_spd < 0: i_spd = 4
	var i_batt := header.find("batt_pct")
	if i_batt < 0: i_batt = 5
	while not f.eof_reached():
		var row := f.get_line().strip_edges()
		if row == "": continue
		var cols := row.split(",")
		if cols.size() <= maxi(i_t, i_alt): continue
		out.append({
			"t": float(cols[i_t]),
			"alt": float(cols[i_alt]) if i_alt < cols.size() else 0.0,
			"hspd": float(cols[i_spd]) if i_spd < cols.size() else 0.0,
			"batt": float(cols[i_batt]) if i_batt < cols.size() else 100.0,
		})
	f.close()
	return out

static func calibrate_from_log(real_log: Array, sim_log: Array) -> Dictionary:
	if real_log.is_empty():
		return {"rmse_alt": 0.0, "rmse_spd": 0.0, "drag_scale": 1.0, "thrust_scale": 1.0}
	var n := mini(real_log.size(), sim_log.size())
	if n < 2:
		return {"rmse_alt": 0.0, "rmse_spd": 0.0, "drag_scale": 1.0, "thrust_scale": 1.0}
	var err_a := 0.0
	var err_s := 0.0
	var mean_r_spd := 0.0
	var mean_s_spd := 0.0
	for i in range(n):
		var r: Dictionary = real_log[i]
		var s: Dictionary = sim_log[i]
		var da := float(r["alt"]) - float(s["alt"])
		var ds := float(r["hspd"]) - float(s["hspd"])
		err_a += da * da
		err_s += ds * ds
		mean_r_spd += float(r["hspd"])
		mean_s_spd += float(s["hspd"])
	var drag_sc := clampf((mean_s_spd + 0.5) / (mean_r_spd + 0.5), 0.72, 1.38)
	return {
		"rmse_alt": sqrt(err_a / float(n)),
		"rmse_spd": sqrt(err_s / float(n)),
		"drag_scale": drag_sc,
		"thrust_scale": 1.0,
	}

static func compute_debriefing(flight_log: Array, min_obs_seen: float, crashes: int, batt_end: float, msgs: Dictionary = {}) -> Dictionary:
	var m_empty := str(msgs.get("empty", "Complete a flight to get a detailed debriefing."))
	var m_smooth := str(msgs.get("smooth", "• Smoothness: soften stick inputs (increase RC Expo in CAL)."))
	var m_safety := str(msgs.get("safety", "• Safety: keep >5m clearance around towers/buildings and keep APAS enabled."))
	var m_batt := str(msgs.get("batt", "• Battery: trigger RTH before 25% to keep a safe landing reserve."))
	var m_good := str(msgs.get("good", "• Excellent flying: smooth trajectory, safe clearances, and optimal battery management."))
	if flight_log.size() < 3:
		return {
			"precision": 80, "smoothness": 80, "safety": 100, "battery": int(batt_end),
			"grade": "B", "advice": [m_empty],
		}
	var jerk_sum := 0.0
	var err_count := 0
	var prev_spd := float(flight_log[0].get("hspd", 0.0))
	for i in range(1, flight_log.size()):
		var s: Dictionary = flight_log[i]
		var spd := float(s.get("hspd", 0.0))
		jerk_sum += absf(spd - prev_spd)
		prev_spd = spd
		if str(s.get("err", "")) != "":
			err_count += 1
	var avg_jerk := jerk_sum / float(flight_log.size())
	var smooth := clampi(int(round(100.0 - avg_jerk * 28.0)), 25, 100)
	var safety := clampi(100 - crashes * 40 - err_count * 4 - (15 if min_obs_seen < 3.5 else 0), 10, 100)
	var prec := clampi(95 - err_count * 5 - crashes * 25, 20, 100)
	var batt_sc := clampi(100 if batt_end >= 30.0 else int(batt_end * 3.0), 10, 100)
	var avg := (smooth + safety + prec + batt_sc) / 4
	var grade := "A" if avg >= 85 else ("B" if avg >= 70 else ("C" if avg >= 55 else "D"))
	var advice: Array[String] = []
	if smooth < 72: advice.append(m_smooth)
	if safety < 75: advice.append(m_safety)
	if batt_sc < 65: advice.append(m_batt)
	if advice.is_empty(): advice.append(m_good)
	return {"precision": prec, "smoothness": smooth, "safety": safety, "battery": batt_sc, "grade": grade, "advice": advice}

static func compute_overlap_grid(zone_key: String, photo_footprints: Array) -> Dictionary:
	var z: Dictionary = DD.SURVEY_ZONES.get(zone_key, DD.SURVEY_ZONES["solar"])
	var cols := 12
	var rows := 10
	var grid: Array = []
	var covered := 0
	var overlapped := 0
	var cx := float(z["cx"]); var cz := float(z["cz"])
	var w := float(z["width"]); var d := float(z["depth"])
	for r in range(rows):
		for c in range(cols):
			var px := cx - w * 0.5 + (float(c) + 0.5) * (w / float(cols))
			var pz := cz - d * 0.5 + (float(r) + 0.5) * (d / float(rows))
			var hits := 0
			for fp in photo_footprints:
				var fpos: Vector2 = fp["pos"]
				var fr: float = float(fp["radius"])
				if Vector2(px - fpos.x, pz - fpos.y).length() <= fr:
					hits += 1
			grid.append(hits)
			if hits >= 1: covered += 1
			if hits >= 2: overlapped += 1
	var total := cols * rows
	return {
		"cols": cols, "rows": rows, "grid": grid,
		"coverage_pct": int(round(100.0 * float(covered) / float(total))),
		"overlap_pct": int(round(100.0 * float(overlapped) / float(total))),
	}

static func export_inspection_report(pilot: String, drone_name: String, payload_name: String, pins: Array, photo_paths: Array, cov_info: Dictionary, debrief: Dictionary) -> String:
	var path := "user://rapport_inspection_%d.html" % Time.get_unix_time_from_system()
	var pin_rows := ""
	for i in range(pins.size()):
		var p: Dictionary = pins[i]
		var t := float(p.get("temp", 35.0))
		var rec := "Intervention urgente requise (surchauffe critique)" if t >= 85.0 else ("Contrôle préventif conseillé" if t >= 60.0 else "Surveillance normale")
		pin_rows += "<tr><td>#%d</td><td>%s</td><td><b>%.1f °C</b></td><td>%.5f, %.5f</td><td>%s</td></tr>\n" % [
			i + 1, str(p.get("label", "Défaut")), t, float(p.get("lat", 0.0)), float(p.get("lon", 0.0)), rec
		]
	if pin_rows == "":
		pin_rows = "<tr><td colspan='5'>Aucun défaut marqué (appuyez sur B en vol pour marquer un défaut).</td></tr>"
	var ph_html := ""
	for pp in photo_paths:
		var abs_p := ProjectSettings.globalize_path(str(pp)).replace("\\", "/")
		ph_html += "<div class='ph'><img src='file:///%s' alt='Photo'/><small>%s</small></div>" % [abs_p, str(pp).get_file()]
	if ph_html == "":
		ph_html = "<p>Aucune photo capturée (touche F ou bouton X sur manette).</p>"
	var adv_html := "<br/>".join(debrief.get("advice", []))
	var html := """<!DOCTYPE html><html lang='fr'><head><meta charset='UTF-8'><title>Rapport d'Inspection Drone</title>
<style>body{font-family:'Segoe UI',sans-serif;margin:28px;background:#f8fafc;color:#0f172a;}
.card{background:#fff;border:1px solid #cbd5e1;border-radius:10px;padding:22px;max-width:920px;margin:auto;}
h1{margin:0 0 4px;} .kpis{display:flex;gap:12px;flex-wrap:wrap;margin:14px 0;}
.kpi{border:1px solid #cbd5e1;border-radius:8px;padding:8px 14px;min-width:110px;}
.kpi small{display:block;font-size:10px;color:#64748b;} .kpi b{font-size:18px;}
table{width:100%%;border-collapse:collapse;font-size:12px;margin:12px 0;}
th,td{border:1px solid #cbd5e1;padding:7px;text-align:left;} th{background:#0f172a;color:#fff;}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:10px;}
.ph{border:1px solid #cbd5e1;border-radius:6px;overflow:hidden;} .ph img{width:100%%;display:block;} .ph small{display:block;padding:4px 6px;font-size:11px;}
</style></head><body><div class='card'>
<h1>RAPPORT D'INSPECTION &amp; DÉBRIEFING</h1>
<p>Pilote : <b>%s</b> · Drone : <b>%s</b> (%s) · Note vol : <b>%s</b></p>
<div class='kpis'>
<div class='kpi'><small>Couverture</small><b>%d%%</b></div>
<div class='kpi'><small>Recouvrement</small><b>%d%%</b></div>
<div class='kpi'><small>Précision</small><b>%d%%</b></div>
<div class='kpi'><small>Fluidité</small><b>%d%%</b></div>
<div class='kpi'><small>Sécurité</small><b>%d%%</b></div>
</div>
<h2>Défauts détectés &amp; Recommandations</h2>
<table><thead><tr><th>#</th><th>Élément</th><th>Température</th><th>GPS</th><th>Recommandation</th></tr></thead><tbody>%s</tbody></table>
<h2>Conseils automatiques</h2><p>%s</p>
<h2>Photographies capturées</h2><div class='grid'>%s</div>
</div></body></html>""" % [
		pilot if pilot != "" else "Stagiaire", drone_name, payload_name, str(debrief.get("grade", "B")),
		int(cov_info.get("coverage_pct", 0)), int(cov_info.get("overlap_pct", 0)),
		int(debrief.get("precision", 80)), int(debrief.get("smoothness", 80)), int(debrief.get("safety", 80)),
		pin_rows, adv_html, ph_html,
	]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(html)
	f.close()
	return path

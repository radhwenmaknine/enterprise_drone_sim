class_name ReportGenerator
extends RefCounted
## Structured Training Report Generator (JSON + Offline HTML with SVG telemetry charts).

const SIM_VERSION := "1.0.0-rc1"
const PHYSICS_VERSION := "6DOF-Jolt240-v1"

static func generate_report(student: Dictionary, aircraft: Dictionary, scenario: Dictionary, eval_res: Dictionary, samples: Array, out_html_path: String = "user://training_report.html") -> Dictionary:
	var dur := 0.0
	if samples.size() > 1:
		dur = maxf(0.0, float(samples[samples.size() - 1].get("t", 0.0)) - float(samples[0].get("t", 0.0)))

	var report := {
		"software_version": SIM_VERSION,
		"physics_version": PHYSICS_VERSION,
		"disclaimer": "Simulation Training Report Only — Not a Regulatory Aviation Certificate",
		"student": student,
		"aircraft": {"id": aircraft.get("id", "mavic3t"), "name": aircraft.get("name", "MAVIC 3T")},
		"scenario": {"code": scenario.get("code", "CUSTOM"), "title": scenario.get("title", "Training Flight")},
		"flight_duration_s": dur,
		"evaluation": eval_res,
		"sample_count": samples.size(),
	}

	var alt_svg := _svg_polyline(samples, "alt", 0.0, 40.0, "#38bdf8")
	var batt_svg := _svg_polyline(samples, "batt", 0.0, 100.0, "#22c55e")
	var html := "<!doctype html><html><head><meta charset='utf-8'><title>EDS Training Report</title>"
	html += "<style>body{font-family:Segoe UI,sans-serif;background:#0f172a;color:#e2e8f0;padding:24px}h1,h2{color:#38bdf8}.card{background:#1e293b;padding:16px;border-radius:8px;margin-bottom:16px}</style></head><body>"
	html += "<h1>Enterprise Drone Simulator — Training Report (%s)</h1>" % SIM_VERSION
	html += "<p><i>%s</i></p>" % report["disclaimer"]
	html += "<div class='card'><b>Student:</b> %s (%s) | <b>Aircraft:</b> %s | <b>Scenario:</b> %s | <b>Duration:</b> %.1fs</div>" % [
		str(student.get("name", "N/A")), str(student.get("id", "")), str(report["aircraft"]["name"]), str(report["scenario"]["title"]), dur
	]
	html += "<div class='card'><b>Score:</b> %.1f%% (%s) | <b>Passed:</b> %s | <b>Instructor Comments:</b> %s</div>" % [
		float(eval_res.get("score_pct", 0.0)), str(eval_res.get("grade", "N/A")), str(eval_res.get("passed", false)),
		str(eval_res.get("instructor_assessment", {}).get("comments", ""))
	]
	html += "<div class='card'><h2>Altitude (m)</h2>%s<h2>Battery (%%)</h2>%s</div>" % [alt_svg, batt_svg]
	html += "</body></html>"

	var f := FileAccess.open(out_html_path, FileAccess.WRITE)
	if f != null:
		f.store_string(html)
		f.close()
	report["html_path"] = out_html_path
	return report

static func _svg_polyline(samples: Array, field: String, min_v: float, max_v: float, color: String) -> String:
	if samples.is_empty():
		return "<svg width='420' height='90'></svg>"
	var w := 420.0; var h := 90.0; var pts := ""
	var n := samples.size()
	for i in range(n):
		var x := (float(i) / float(maxi(1, n - 1))) * (w - 20.0) + 10.0
		var v := clampf((float(samples[i].get(field, min_v)) - min_v) / maxf(1e-3, max_v - min_v), 0.0, 1.0)
		var y := h - 10.0 - v * (h - 20.0)
		pts += "%.1f,%.1f " % [x, y]
	return "<svg width='420' height='90' style='background:#0b1220;border-radius:4px'><polyline fill='none' stroke='%s' stroke-width='2' points='%s'/></svg>" % [color, pts.strip_edges()]

class_name EvaluationEngine
extends RefCounted
## Reproducible telemetry-driven UAV training evaluation engine.
## Separates: Technical Metrics, Training Objectives, Safety Criteria, and Instructor Assessment.
## Note: Simulation training tool only — does not issue real aviation licenses or regulatory certifications.

var weights := {
	"objectives": 0.45,
	"stability": 0.30,
	"energy": 0.25,
	"critical_violation_penalty": 25.0,
}

func evaluate_from_telemetry(samples: Array, scenario: Dictionary, safety_events: Array = [], instructor_note: Dictionary = {}) -> Dictionary:
	# 1. Technical flight metrics computed deterministically from recorded telemetry
	var n := samples.size()
	var duration_s := 0.0
	var max_alt_m := 0.0
	var max_hspd_mps := 0.0
	var min_batt_pct := 100.0
	var max_tilt_deg := 0.0
	var sum_pos_err := 0.0

	if n > 0:
		duration_s = maxf(0.0, float(samples[n - 1].get("t", 0.0)) - float(samples[0].get("t", 0.0)))
	for s in samples:
		max_alt_m = maxf(max_alt_m, float(s.get("alt", 0.0)))
		max_hspd_mps = maxf(max_hspd_mps, float(s.get("hspd", 0.0)))
		min_batt_pct = minf(min_batt_pct, float(s.get("batt", 100.0)))
		max_tilt_deg = maxf(max_tilt_deg, absf(float(s.get("tilt_deg", 0.0))))
		sum_pos_err += float(s.get("pos_err", 0.0))
	var avg_pos_err_m := (sum_pos_err / float(n)) if n > 0 else 99.0

	var tech_metrics := {
		"sample_count": n,
		"duration_s": duration_s,
		"max_alt_m": max_alt_m,
		"max_hspd_mps": max_hspd_mps,
		"avg_pos_err_m": avg_pos_err_m,
		"min_batt_pct": min_batt_pct,
		"max_tilt_deg": max_tilt_deg,
	}

	# 2. Training objectives evaluation
	var tgt_dur := float(scenario.get("target_duration_s", 10.0))
	var min_alt := float(scenario.get("min_alt_m", 2.0))
	var max_alt := float(scenario.get("max_alt_m", 60.0))
	var max_pe := float(scenario.get("max_pos_err_m", 2.5))
	var max_tilt := float(scenario.get("max_tilt_deg", 35.0))

	var obj_checks := {
		"duration_met": duration_s >= tgt_dur * 0.85,
		"altitude_envelope": max_alt_m >= min_alt and max_alt_m <= max_alt,
		"precision_met": avg_pos_err_m <= max_pe,
	}
	var obj_passed := 0
	for k in obj_checks.keys():
		if bool(obj_checks[k]):
			obj_passed += 1
	var obj_ratio := float(obj_passed) / float(obj_checks.size())

	# 3. Safety criteria & critical violations
	var violations: Array[String] = []
	for ev in safety_events:
		violations.append(str(ev))
	if max_tilt_deg > max_tilt + 8.0 and not violations.has("EXCESSIVE_TILT"):
		violations.append("EXCESSIVE_TILT")
	if min_batt_pct < 10.0 and not violations.has("BATTERY_CRITICAL"):
		violations.append("BATTERY_CRITICAL")
	if max_alt_m > max_alt + 10.0 and not violations.has("ALTITUDE_CEILING_BREACH"):
		violations.append("ALTITUDE_CEILING_BREACH")

	var safety_criteria := {
		"critical_violations": violations,
		"violation_count": violations.size(),
		"safety_clean": violations.is_empty(),
	}

	# 4. Deterministic scoring
	var stability_score := clampf(100.0 - (avg_pos_err_m / maxf(0.5, max_pe)) * 35.0, 0.0, 100.0)
	var energy_score := clampf(min_batt_pct * 1.05, 0.0, 100.0)
	var raw_score := (obj_ratio * 100.0) * float(weights["objectives"]) + stability_score * float(weights["stability"]) + energy_score * float(weights["energy"])
	var final_score := clampf(raw_score - float(violations.size()) * float(weights["critical_violation_penalty"]), 0.0, 100.0)

	var pass_thresh := float(scenario.get("min_pass_score", 75.0))
	var passed := (final_score >= pass_thresh) and violations.is_empty()
	var grade := "A" if final_score >= 90.0 else ("B" if final_score >= 80.0 else ("C" if final_score >= 70.0 else ("D" if final_score >= 60.0 else "F")))

	return {
		"disclaimer": "Simulation Training Assessment Only — Not a Regulatory Aviation License",
		"scenario_code": str(scenario.get("code", "CUSTOM")),
		"technical_metrics": tech_metrics,
		"training_objectives": {"checks": obj_checks, "completion_ratio": obj_ratio},
		"safety_criteria": safety_criteria,
		"instructor_assessment": instructor_note,
		"score_pct": final_score,
		"grade": grade,
		"passed": passed,
	}

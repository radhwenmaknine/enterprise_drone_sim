class_name DamageSystem
extends RefCounted
## Per-part structural health & impact energy model (E = 0.5 * m * v_rel²)

var parts := {
	"body": 100.0,
	"gimbal": 100.0,
	"arm_0": 100.0, "arm_1": 100.0, "arm_2": 100.0, "arm_3": 100.0,
	"prop_0": 100.0, "prop_1": 100.0, "prop_2": 100.0, "prop_3": 100.0,
}
var last_hit_part := ""
var last_energy_j := 0.0
var total_impacts := 0

func reset() -> void:
	for k in parts.keys():
		parts[k] = 100.0
	last_hit_part = ""
	last_energy_j = 0.0
	total_impacts = 0

func register_impact(mass_kg: float, rel_speed: float, local_hit_pos: Vector3) -> Dictionary:
	var energy := 0.5 * mass_kg * rel_speed * rel_speed
	last_energy_j = energy
	total_impacts += 1
	var part := _classify_part(local_hit_pos)
	last_hit_part = part

	# Damage scaled by impact energy (Joules) & fragility of part
	var fragility := 1.0
	if part.begins_with("prop_"): fragility = 2.6
	elif part == "gimbal": fragility = 2.1
	elif part.begins_with("arm_"): fragility = 1.4

	var dmg := clampf(energy * 2.1 * fragility, 0.0, 100.0)
	parts[part] = maxf(0.0, float(parts[part]) - dmg)

	# Strong impact also transfers shock to chassis
	if energy > 6.0 and part != "body":
		parts["body"] = maxf(0.0, float(parts["body"]) - dmg * 0.32)

	var crashed := (float(parts["body"]) <= 15.0) or (energy >= 24.0) or (_broken_props() >= 2)
	return {"part": part, "energy_j": energy, "damage": dmg, "crashed": crashed}

func motor_health_for(idx: int) -> float:
	var arm_h := float(parts.get("arm_%d" % idx, 100.0)) / 100.0
	var prop_h := float(parts.get("prop_%d" % idx, 100.0)) / 100.0
	return clampf(minf(arm_h, prop_h), 0.0, 1.0)

func overall_pct() -> int:
	var s := 0.0
	for k in parts.keys(): s += float(parts[k])
	return int(round(s / float(parts.size())))

func _broken_props() -> int:
	var c := 0
	for i in range(4):
		if float(parts["prop_%d" % i]) <= 10.0: c += 1
	return c

func _classify_part(lp: Vector3) -> String:
	if lp.y < -0.05 and lp.z < -0.15:
		return "gimbal"
	if Vector2(lp.x, lp.z).length() > 0.28:
		var idx := 0
		if lp.x < 0.0 and lp.z < 0.0: idx = 0
		elif lp.x >= 0.0 and lp.z < 0.0: idx = 1
		elif lp.x >= 0.0 and lp.z >= 0.0: idx = 2
		else: idx = 3
		return ("prop_%d" % idx) if lp.y >= 0.03 else ("arm_%d" % idx)
	return "body"

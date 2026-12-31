class_name FlightPlanner
extends RefCounted
## Enterprise Mission Engineering Helper:
## - 3D route distance, ETA & battery budget feasibility validation
## - Live camera ground swath footprint corners (photogrammetry visualization)
## - FPV Home bearing & realistic remaining flight time from live amp draw

static func route_distance(waypoints: Array[Vector3]) -> float:
	if waypoints.size() < 2:
		return 0.0
	var total := 0.0
	for i in range(1, waypoints.size()):
		total += waypoints[i - 1].distance_to(waypoints[i])
	return total

static func estimate_mission(waypoints: Array[Vector3], cruise_spd: float, spec: Dictionary, current_batt_pct: float = 100.0) -> Dictionary:
	var dist := route_distance(waypoints)
	if waypoints.size() > 0:
		# Include transit from Home (0, 0) to WP1 and return leg back to Home
		dist += Vector2(waypoints[0].x, waypoints[0].z).length()
		dist += Vector2(waypoints[waypoints.size() - 1].x, waypoints[waypoints.size() - 1].z).length()
	var spd := maxf(2.0, cruise_spd)
	var eta_s := dist / spd + float(waypoints.size()) * 1.6 # turn/hover overhead per WP
	var batt_min := maxf(10.0, float(spec.get("battery_min", 45.0)))
	var batt_need := clampf((eta_s / (batt_min * 60.0)) * 100.0 * 1.18, 0.0, 200.0) # +18% headwind reserve
	var margin := current_batt_pct - batt_need
	return {
		"dist_m": dist,
		"eta_s": eta_s,
		"batt_need_pct": batt_need,
		"margin_pct": margin,
		"safe": margin >= 20.0, # Keep >=20% landing reserve per Part 107 / EASA best practice
	}

static func remaining_flight_sec(batt_pct: float, spec: Dictionary, current_a: float, remaining_wh: float = -1.0, avg_power_w: float = -1.0) -> float:
	if remaining_wh >= 0.0 and avg_power_w > 5.0:
		# Dynamic estimate from real remaining Wh & smoothed recent power (with 10% reserve)
		return (maxf(0.0, remaining_wh - (remaining_wh * 0.10 if batt_pct > 10.0 else 0.0)) / avg_power_w) * 3600.0
	var usable_pct := maxf(0.0, batt_pct - 10.0) # Reserve floor 10%
	var batt_min := maxf(10.0, float(spec.get("battery_min", 45.0)))
	var nom_hover_a := float(spec.get("mass_kg", 1.0)) * (4.2 if bool(spec.get("dual_battery", false)) else 10.5)
	var load_ratio := clampf(current_a / maxf(1.5, nom_hover_a), 0.65, 3.2)
	return (usable_pct / 100.0) * (batt_min * 60.0) / load_ratio

static func home_rel_bearing_deg(pos: Vector3, yaw: float) -> float:
	# Simulator forward is (-sin(yaw), 0, -cos(yaw)); vector to Home is (-pos.x, -pos.z).
	var home_yaw := atan2(pos.x, pos.z)
	var diff := wrapf(yaw - home_yaw, -PI, PI)
	return rad_to_deg(diff)

static func swath_corners(pos: Vector3, yaw: float, gimbal_pitch_deg: float, fov_deg: float, aspect: float, ground_y: float = 0.0) -> Array[Vector3]:
	var agl := maxf(1.5, pos.y - ground_y)
	var v_half := tan(deg_to_rad(clampf(fov_deg, 10.0, 95.0)) * 0.5) * agl
	var h_half := v_half * clampf(aspect, 0.8, 2.5)
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var rgt := Vector3(cos(yaw), 0.0, -sin(yaw))
	# Shift footprint center along camera line-of-sight clamped to reasonable range
	var pitch_rad := deg_to_rad(clampf(gimbal_pitch_deg, -90.0, -8.0))
	var shift := clampf(agl / maxf(0.25, tan(-pitch_rad)), 0.0, agl * 2.6)
	var ctr := Vector3(pos.x, ground_y + 0.28, pos.z) + fwd * shift
	return [
		ctr - rgt * h_half - fwd * v_half,
		ctr + rgt * h_half - fwd * v_half,
		ctr + rgt * h_half + fwd * v_half,
		ctr - rgt * h_half + fwd * v_half,
	]

static func fmt_mmss(sec: float) -> String:
	var s := maxi(0, int(round(sec)))
	return "%02d:%02d" % [int(s / 60), s % 60]

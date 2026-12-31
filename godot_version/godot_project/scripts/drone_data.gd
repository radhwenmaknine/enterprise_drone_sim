extends Node
## Aircraft specifications, GPS conversion & survey grid generator (Autoload: DroneData)

const GPS_ORIGIN_LAT := 48.856613
const GPS_ORIGIN_LON := 2.352222
const METERS_PER_DEG_LAT := 111320.0
var meters_per_deg_lon: float = 111320.0 * cos(deg_to_rad(GPS_ORIGIN_LAT))

const DRONE_ORDER := ["mavic3", "mavic3e", "mavic3t", "m30t", "m350rtk"]

const SPECS := {
	"mavic3": {
		"id": "mavic3",
		"name": "MAVIC 3",
		"tag": "Cinema / Survey",
		"mass_kg": 0.895,
		"has_thermal": false,
		"has_rtk": false,
		"has_lrf": false,
		"lrf_max_m": 0.0,
		"max_zoom": 28.0,
		"base_fov": 62.0,
		"battery_min": 46.0,
		"cells": 4,
		"full_cell_v": 4.35,
		"empty_cell_v": 3.35,
		"internal_res": 0.045,
		"wind_resist": 12.0,
		"max_speed": {"cine": 5.0, "normal": 15.0, "sport": 21.0, "atti": 21.0},
		"max_ascent": {"cine": 3.0, "normal": 6.0, "sport": 8.0, "atti": 8.0},
		"max_descent": {"cine": 2.5, "normal": 5.0, "sport": 6.0, "atti": 6.0},
		"max_yaw_rate": {"cine": 45.0, "normal": 90.0, "sport": 130.0, "atti": 110.0},
		"max_tilt_deg": {"cine": 15.0, "normal": 30.0, "sport": 40.0, "atti": 35.0},
		"accel": {"cine": 3.5, "normal": 7.5, "sport": 11.5, "atti": 6.5},
		"rth_alt": 40.0,
		"radius": 0.35,
		"body_color": Color(0.36, 0.39, 0.43),
		"trim_color": Color(0.61, 0.64, 0.69),
		"led_front": Color(0.94, 0.27, 0.27),
		"led_rear": Color(0.13, 0.77, 0.37),
		"arm_length": 0.56,
		"prop_radius": 0.30,
		"skids": false,
		"rtk_antennas": false,
		"dual_rtk": false,
		"dual_battery": false,
		"lidar_puck": false,
		"gimbal_offset": Vector3(0.0, -0.09, -0.32),
		"chase_offset": Vector3(0.0, 1.45, 3.6),
		"rc_model": "dji_rc",
	},
	"mavic3e": {
		"id": "mavic3e",
		"name": "MAVIC 3E",
		"tag": "Enterprise Mapping",
		"mass_kg": 0.915,
		"has_thermal": false,
		"has_rtk": true,
		"has_lrf": false,
		"lrf_max_m": 0.0,
		"max_zoom": 56.0,
		"base_fov": 60.0,
		"battery_min": 45.0,
		"cells": 4,
		"full_cell_v": 4.35,
		"empty_cell_v": 3.35,
		"internal_res": 0.044,
		"wind_resist": 12.0,
		"max_speed": {"cine": 5.0, "normal": 15.0, "sport": 21.0, "atti": 21.0},
		"max_ascent": {"cine": 3.0, "normal": 6.0, "sport": 8.0, "atti": 8.0},
		"max_descent": {"cine": 2.5, "normal": 5.0, "sport": 6.0, "atti": 6.0},
		"max_yaw_rate": {"cine": 45.0, "normal": 90.0, "sport": 130.0, "atti": 110.0},
		"max_tilt_deg": {"cine": 15.0, "normal": 30.0, "sport": 40.0, "atti": 35.0},
		"accel": {"cine": 3.5, "normal": 7.5, "sport": 11.2, "atti": 6.5},
		"rth_alt": 40.0,
		"radius": 0.36,
		"body_color": Color(0.29, 0.33, 0.39),
		"trim_color": Color(0.90, 0.91, 0.92),
		"led_front": Color(0.94, 0.27, 0.27),
		"led_rear": Color(0.13, 0.77, 0.37),
		"arm_length": 0.57,
		"prop_radius": 0.305,
		"skids": false,
		"rtk_antennas": true,
		"dual_rtk": false,
		"dual_battery": false,
		"lidar_puck": false,
		"gimbal_offset": Vector3(0.0, -0.09, -0.33),
		"chase_offset": Vector3(0.0, 1.5, 3.7),
		"rc_model": "rcpro",
	},
	"mavic3t": {
		"id": "mavic3t",
		"name": "MAVIC 3T",
		"tag": "Enterprise Thermal",
		"mass_kg": 0.920,
		"has_thermal": true,
		"has_rtk": true,
		"has_lrf": false,
		"lrf_max_m": 0.0,
		"max_zoom": 56.0,
		"base_fov": 60.0,
		"battery_min": 45.0,
		"cells": 4,
		"full_cell_v": 4.35,
		"empty_cell_v": 3.35,
		"internal_res": 0.044,
		"wind_resist": 12.0,
		"max_speed": {"cine": 5.0, "normal": 15.0, "sport": 21.0, "atti": 21.0},
		"max_ascent": {"cine": 3.0, "normal": 6.0, "sport": 8.0, "atti": 8.0},
		"max_descent": {"cine": 2.5, "normal": 5.0, "sport": 6.0, "atti": 6.0},
		"max_yaw_rate": {"cine": 45.0, "normal": 90.0, "sport": 130.0, "atti": 110.0},
		"max_tilt_deg": {"cine": 15.0, "normal": 30.0, "sport": 40.0, "atti": 35.0},
		"accel": {"cine": 3.5, "normal": 7.5, "sport": 11.0, "atti": 6.5},
		"rth_alt": 40.0,
		"radius": 0.36,
		"body_color": Color(0.31, 0.33, 0.37),
		"trim_color": Color(0.98, 0.57, 0.24),
		"led_front": Color(0.94, 0.27, 0.27),
		"led_rear": Color(0.13, 0.77, 0.37),
		"arm_length": 0.58,
		"prop_radius": 0.31,
		"skids": false,
		"rtk_antennas": true,
		"dual_rtk": false,
		"dual_battery": false,
		"lidar_puck": false,
		"gimbal_offset": Vector3(0.0, -0.09, -0.34),
		"chase_offset": Vector3(0.0, 1.5, 3.8),
		"rc_model": "rcpro",
	},
	"m30t": {
		"id": "m30t",
		"name": "MATRICE 30T",
		"tag": "Compact IR + LRF",
		"mass_kg": 3.77,
		"has_thermal": true,
		"has_rtk": true,
		"has_lrf": true,
		"lrf_max_m": 1200.0,
		"max_zoom": 200.0,
		"base_fov": 58.0,
		"battery_min": 41.0,
		"cells": 6,
		"full_cell_v": 4.35,
		"empty_cell_v": 3.35,
		"internal_res": 0.055,
		"wind_resist": 15.0,
		"max_speed": {"cine": 6.0, "normal": 16.0, "sport": 23.0, "atti": 23.0},
		"max_ascent": {"cine": 3.0, "normal": 6.0, "sport": 6.0, "atti": 6.0},
		"max_descent": {"cine": 2.5, "normal": 5.0, "sport": 7.0, "atti": 7.0},
		"max_yaw_rate": {"cine": 40.0, "normal": 85.0, "sport": 115.0, "atti": 100.0},
		"max_tilt_deg": {"cine": 15.0, "normal": 30.0, "sport": 38.0, "atti": 32.0},
		"accel": {"cine": 3.0, "normal": 6.5, "sport": 9.8, "atti": 5.5},
		"rth_alt": 45.0,
		"radius": 0.54,
		"body_color": Color(0.17, 0.20, 0.23),
		"trim_color": Color(0.96, 0.62, 0.04),
		"led_front": Color(0.94, 0.27, 0.27),
		"led_rear": Color(0.13, 0.77, 0.37),
		"arm_length": 0.74,
		"prop_radius": 0.39,
		"skids": true,
		"rtk_antennas": true,
		"dual_rtk": true,
		"dual_battery": true,
		"lidar_puck": false,
		"gimbal_offset": Vector3(0.0, -0.17, -0.34),
		"chase_offset": Vector3(0.0, 1.9, 4.6),
		"rc_model": "rcplus",
	},
	"m350rtk": {
		"id": "m350rtk",
		"name": "MATRICE 350 RTK",
		"tag": "Heavy Industrial Flagship",
		"mass_kg": 6.47,
		"has_thermal": true,
		"has_rtk": true,
		"has_lrf": true,
		"lrf_max_m": 1800.0,
		"max_zoom": 200.0,
		"base_fov": 58.0,
		"battery_min": 55.0,
		"cells": 12,
		"full_cell_v": 4.30,
		"empty_cell_v": 3.30,
		"internal_res": 0.085,
		"wind_resist": 15.0,
		"max_speed": {"cine": 6.0, "normal": 17.0, "sport": 23.0, "atti": 23.0},
		"max_ascent": {"cine": 3.0, "normal": 6.0, "sport": 6.0, "atti": 6.0},
		"max_descent": {"cine": 2.5, "normal": 5.0, "sport": 7.0, "atti": 7.0},
		"max_yaw_rate": {"cine": 35.0, "normal": 75.0, "sport": 105.0, "atti": 90.0},
		"max_tilt_deg": {"cine": 14.0, "normal": 28.0, "sport": 35.0, "atti": 30.0},
		"accel": {"cine": 2.6, "normal": 5.8, "sport": 8.5, "atti": 5.0},
		"rth_alt": 50.0,
		"radius": 0.72,
		"body_color": Color(0.10, 0.13, 0.15),
		"trim_color": Color(0.22, 0.74, 0.97),
		"led_front": Color(0.94, 0.27, 0.27),
		"led_rear": Color(0.13, 0.77, 0.37),
		"arm_length": 0.94,
		"prop_radius": 0.49,
		"skids": true,
		"rtk_antennas": true,
		"dual_rtk": true,
		"dual_battery": true,
		"lidar_puck": true,
		"gimbal_offset": Vector3(0.0, -0.25, -0.26),
		"chase_offset": Vector3(0.0, 2.35, 5.8),
		"rc_model": "rcplus",
	},
}

const M350_PAYLOADS := {
	"h20t": {
		"id": "h20t", "name": "Zenmuse H20T", "mass_kg": 0.828, # DJI official: 828 ± 5 g
		"has_thermal": true, "thermal_res": "640x512", "has_lrf": true, "lrf_max_m": 1200.0,
		"has_lidar": false, "optical_zoom": 23.0, "max_zoom": 200.0, "base_fov": 66.6, "nir_assist": false,
	},
	"h30t": {
		"id": "h30t", "name": "Zenmuse H30T", "mass_kg": 0.920, # DJI official: 920 ± 5 g
		"has_thermal": true, "thermal_res": "1280x1024", "has_lrf": true, "lrf_max_m": 3000.0,
		"has_lidar": false, "optical_zoom": 34.0, "max_zoom": 400.0, "base_fov": 65.0, "nir_assist": true,
	},
	"l2": {
		"id": "l2", "name": "Zenmuse L2", "mass_kg": 0.905, # DJI official: 905 ± 5 g
		"has_thermal": false, "thermal_res": "N/A", "has_lrf": true, "lrf_max_m": 450.0,
		"has_lidar": true, "optical_zoom": 1.0, "max_zoom": 8.0, "base_fov": 84.0, "nir_assist": false,
	},
}

const SURVEY_ZONES := {
	"solar": {"name": "Solar Farm", "cx": -38.0, "cz": -45.0, "width": 42.0, "depth": 34.0, "alt": 20.0, "spacing": 10.0},
	"substation": {"name": "Substation", "cx": 42.0, "cz": -40.0, "width": 34.0, "depth": 30.0, "alt": 24.0, "spacing": 10.0},
	"warehouse": {"name": "Warehouse Roof", "cx": -40.0, "cz": 35.0, "width": 30.0, "depth": 20.0, "alt": 26.0, "spacing": 9.0},
	"sar": {"name": "SAR Search Grid", "cx": 47.0, "cz": 43.0, "width": 38.0, "depth": 34.0, "alt": 28.0, "spacing": 11.0},
	"agri": {"name": "Agriculture Field", "cx": -105.0, "cz": 92.0, "width": 38.0, "depth": 32.0, "alt": 22.0, "spacing": 9.0},
}

func world_to_latlon(pos: Vector3) -> Dictionary:
	return {
		"lat": GPS_ORIGIN_LAT - pos.z / METERS_PER_DEG_LAT,
		"lon": GPS_ORIGIN_LON + pos.x / meters_per_deg_lon,
	}

func latlon_to_world(lat: float, lon: float) -> Vector2:
	return Vector2(
		(lon - GPS_ORIGIN_LON) * meters_per_deg_lon,
		(GPS_ORIGIN_LAT - lat) * METERS_PER_DEG_LAT
	)

func ground_clearance(spec: Dictionary) -> float:
	if not spec.get("skids", false):
		return 0.16
	return 0.34 if spec["id"] == "m30t" else 0.48

func generate_grid_waypoints(zone_key: String, alt: float, spacing: float, crosshatch: bool = false) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	if not SURVEY_ZONES.has(zone_key):
		return pts
	var z: Dictionary = SURVEY_ZONES[zone_key]
	var sp := maxf(5.0, spacing)
	var hw := float(z["width"]) * 0.5
	var hd := float(z["depth"]) * 0.5
	var rows := maxi(2, int(round(float(z["depth"]) / sp)) + 1)
	for r in range(rows):
		var f := float(r) / float(maxi(1, rows - 1))
		var pz := float(z["cz"]) - hd + f * float(z["depth"])
		var x1 := float(z["cx"]) - hw
		var x2 := float(z["cx"]) + hw
		if r % 2 == 0:
			pts.append(Vector3(x1, alt, pz))
			pts.append(Vector3(x2, alt, pz))
		else:
			pts.append(Vector3(x2, alt, pz))
			pts.append(Vector3(x1, alt, pz))
	if crosshatch:
		var cols := maxi(2, int(round(float(z["width"]) / sp)) + 1)
		for c in range(cols):
			var fc := float(c) / float(maxi(1, cols - 1))
			var px := float(z["cx"]) - hw + fc * float(z["width"])
			var z1 := float(z["cz"]) - hd
			var z2 := float(z["cz"]) + hd
			if c % 2 == 0:
				pts.append(Vector3(px, alt, z1))
				pts.append(Vector3(px, alt, z2))
			else:
				pts.append(Vector3(px, alt, z2))
				pts.append(Vector3(px, alt, z1))
	return pts

func thermal_color(temp_c: float, palette: String, t_min: float = 5.0, t_max: float = 100.0) -> Color:
	var t := clampf((temp_c - t_min) / maxf(1.0, t_max - t_min), 0.0, 1.0)
	if palette == "whitehot":
		return Color(t, t, t)
	if palette == "blackhot":
		var inv := 1.0 - t
		return Color(inv, inv, inv)
	# Ironbow palette
	var stops := [
		[0.00, Color(0.02, 0.01, 0.09)],
		[0.20, Color(0.30, 0.04, 0.48)],
		[0.42, Color(0.72, 0.16, 0.37)],
		[0.66, Color(0.95, 0.47, 0.10)],
		[0.86, Color(0.99, 0.91, 0.15)],
		[1.00, Color(1.00, 1.00, 1.00)],
	]
	for i in range(stops.size() - 1):
		var p0: float = stops[i][0]
		var p1: float = stops[i + 1][0]
		if t >= p0 and t <= p1:
			var f := (t - p0) / (p1 - p0)
			return (stops[i][1] as Color).lerp(stops[i + 1][1] as Color, f)
	return Color.WHITE

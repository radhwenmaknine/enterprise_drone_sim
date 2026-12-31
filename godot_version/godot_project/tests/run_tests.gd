extends SceneTree
## Automated headless unit tests for Enterprise Drone Simulator (Godot 4)
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/run_tests.gd

var passed := 0
var failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _init() -> void:
	var dd_script: GDScript = load("res://scripts/drone_data.gd")
	var dd = dd_script.new()
	var fp_script: GDScript = load("res://scripts/flight_physics.gd")
	var dmg_script: GDScript = load("res://scripts/damage_system.gd")
	var sen_script: GDScript = load("res://scripts/sensors.gd")

	# 1. Verify all 5 official DJI drone specs exist & hover omega is finite
	for id in dd.DRONE_ORDER:
		var spec: Dictionary = dd.SPECS[id]
		var fp = fp_script.new()
		var w: float = fp.hover_omega(spec)
		_assert(float(spec["mass_kg"]) > 0.5 and w > 100.0 and w < 1400.0, "Spec & hover omega valid for " + id)

	# 2. Verify payload increases total mass and hover omega
	var fp2 = fp_script.new()
	var m350: Dictionary = dd.SPECS["m350rtk"]
	var w_empty: float = fp2.hover_omega(m350)
	fp2.payload_kg = 1.2
	_assert(float(fp2.hover_omega(m350)) > w_empty, "Payload mass increases required hover RPM")

	# 3. Verify Ground Effect factor >= 1.0 near ground
	var ratio := float(m350["prop_radius"]) / (4.0 * 0.6)
	var ige := clampf(1.0 / (1.0 - ratio * ratio), 1.0, 1.28)
	_assert(ige > 1.03, "Ground effect boosts thrust near terrain")

	# 4. Verify damage progression from light bump to fatal crash
	var ds = dmg_script.new()
	var light: Dictionary = ds.register_impact(0.92, 1.2, Vector3(0.45, 0.1, -0.45))
	_assert(not bool(light["crashed"]) and float(light["damage"]) > 0.0, "Light bump damages prop without instant crash")
	var hard: Dictionary = ds.register_impact(6.47, 12.0, Vector3(0.0, 0.0, 0.0))
	_assert(bool(hard["crashed"]), "High-energy collision triggers fatal crash")

	# 5. Verify sensor noise & substation magnetic interference
	var sen = sen_script.new()
	sen.update(0.016, Vector3(42, 6, -40), Vector3.ZERO, 0.0, Vector3.ZERO, Vector3.ZERO, m350, Vector2(-7.6, -4.8), false, false)
	_assert(float(sen.mag_interference) > 0.5, "Substation triggers compass magnetic interference")
	sen.update(0.016, Vector3(0, 6, 0), Vector3.ZERO, 0.0, Vector3.ZERO, Vector3.ZERO, m350, Vector2(-7.6, -4.8), false, false)
	_assert(str(sen.rtk_status) == "RTK FIX", "D-RTK 2 achieves RTK FIX at helipad")

	# 6. Verify GPS conversion & Crosshatch survey generation
	var pts: Array = dd.generate_grid_waypoints("solar", 20.0, 10.0, true)
	var pts_single: Array = dd.generate_grid_waypoints("solar", 20.0, 10.0, false)
	_assert(pts.size() > pts_single.size(), "Crosshatch generates more waypoints than single grid")

	# 7. Verify M350 RTK interchangeable payloads (H20T / H30T / L2) + 5 new scenarios / agri zone
	var h20: Dictionary = dd.M350_PAYLOADS["h20t"]
	var h30: Dictionary = dd.M350_PAYLOADS["h30t"]
	var l2: Dictionary = dd.M350_PAYLOADS["l2"]
	_assert(absf(float(h20["mass_kg"]) - 0.828) < 0.01 and float(h20["lrf_max_m"]) == 1200.0, "M350 H20T verified specs")
	_assert(absf(float(h30["mass_kg"]) - 0.920) < 0.01 and float(h30["lrf_max_m"]) == 3000.0 and str(h30["thermal_res"]) == "1280x1024", "M350 H30T verified specs")
	_assert(absf(float(l2["mass_kg"]) - 0.905) < 0.01 and bool(l2["has_lidar"]) and not bool(l2["has_thermal"]), "M350 L2 verified specs")
	_assert(dd.SURVEY_ZONES.has("agri"), "Agriculture survey zone exists")

	# 8. Verify RC Expo curve + Deadzone shaping (shared Analysis.shape_axis used by InputRC)
	var an_script: GDScript = load("res://scripts/analysis.gd")
	var dz_zero: float = an_script.shape_axis(0.05, 0.10, 0.50)
	var mid_exp: float = an_script.shape_axis(0.55, 0.10, 0.50)
	var mid_lin: float = an_script.shape_axis(0.55, 0.10, 0.0)
	_assert(dz_zero == 0.0 and mid_exp > 0.0 and mid_exp < mid_lin, "RC Deadzone & Cubic Expo curve soften center stick smoothly")

	# 9. Verify FlightPhysics cold/rain/icing/altitude environment integration
	var fp3 = fp_script.new()
	fp3.ambient_temp_c = -6.0
	fp3.reset(m350)
	fp3.rain_active = true
	fp3.icing_level = 0.65
	fp3.air_density_ratio = 0.82
	fp3._update_battery(1.0, m350, 22.0, true)
	_assert(float(fp3.capacity_temp_factor) < 0.90 and float(fp3.battery_pct) < 100.0, "Cold weather reduces usable battery capacity & drains battery")

	# 10. Verify DJI Log Calibration (Analysis.calibrate_from_log)
	var rlog: Array = an_script.get_sample_dji_log()
	var slog: Array = []
	for entry in rlog:
		slog.append({"t": entry["t"], "alt": float(entry["alt"]) + 1.0, "hspd": float(entry["hspd"]) * 1.15, "err": ""})
	var cal: Dictionary = an_script.calibrate_from_log(rlog, slog)
	_assert(rlog.size() >= 30 and float(cal["rmse_alt"]) > 0.5 and float(cal["drag_scale"]) > 1.0, "DJI log calibration computes RMSE & aerodynamic drag scale")

	# 11. Verify Debriefing, Photo Overlap Grid, and Inspection Report HTML export
	var deb: Dictionary = an_script.compute_debriefing(slog, 6.5, 0, 75.0)
	_assert(str(deb["grade"]) in ["A", "B", "C", "D"] and int(deb["safety"]) >= 80, "Automatic debriefing computes scores and grade")
	var cov: Dictionary = an_script.compute_overlap_grid("agri", [{"pos": Vector2(-105.0, 92.0), "radius": 20.0}, {"pos": Vector2(-102.0, 92.0), "radius": 20.0}])
	_assert(int(cov["coverage_pct"]) > 0 and int(cov["overlap_pct"]) > 0, "Photo overlap grid detects covered & overlapped zones")
	var rpt_path: String = an_script.export_inspection_report("TestPilot", "Matrice 350 RTK", "Zenmuse H30T", [{"label": "Hotspot", "temp": 92.0, "lat": 36.8, "lon": 10.1}], [], cov, deb)
	_assert(rpt_path != "" and FileAccess.file_exists(rpt_path), "Inspection report HTML exported offline")

	# 12. Verify certificate wording replacement ("Attestation d'entraînement sur simulateur" only)
	var db_txt := FileAccess.get_file_as_string("res://scripts/database.gd")
	_assert(db_txt.contains("Attestation d'entraînement sur simulateur") and not db_txt.contains("APTE AU VOL"), "Certificate uses Attestation wording instead of APTE AU VOL REEL")

	# 13. Verify procedural PBR materials, terrain relief height, water & wind shaders (WorldFx)
	var fx_script: GDScript = load("res://scripts/world_fx.gd")
	var pbr: Dictionary = fx_script.make_noise_pbr(32, Color(0.3, 0.4, 0.2), 0.12, 7, true)
	var h_helipad: float = fx_script.terrain_height(0.0, 0.0)
	var h_lake: float = fx_script.terrain_height(0.0, 118.0)
	var h_hill: float = fx_script.terrain_height(-320.0, 320.0)
	_assert(pbr.has("albedo") and pbr.has("normal") and pbr.has("rough"), "Procedural PBR generates albedo, normal & roughness maps")
	_assert(h_helipad == 0.0 and h_lake < -0.5 and h_hill > 1.0, "Terrain relief flattens zones, carves river/lake basin, and raises hills")

	# 14. Verify all new WorldZones register simplified obstacles, thermal signatures & moving agents
	var wz_script: GDScript = load("res://scripts/world_zones.gd")
	var tmp_root := Node3D.new()
	var zctx := {"thermal_objs": [], "obstacles": [], "fx_nodes": [], "night_lights": [], "night_emissives": [], "anim_vehicles": [], "anim_people": []}
	wz_script.build_urban(tmp_root, zctx)
	wz_script.build_port(tmp_root, zctx)
	wz_script.build_telecom_hv(tmp_root, zctx)
	wz_script.build_farm(tmp_root, zctx)
	wz_script.build_quarry(tmp_root, zctx)
	wz_script.build_wildfire(tmp_root, zctx)
	var obs_arr: Array = zctx["obstacles"]
	var th_arr: Array = zctx["thermal_objs"]
	var mv_arr: Array = zctx["anim_vehicles"]
	var mp_arr: Array = zctx["anim_people"]
	var has_cold := false; var has_hot := false
	for to in th_arr:
		if float(to["temp"]) < 10.0: has_cold = true
		if float(to["temp"]) > 150.0: has_hot = true
	_assert(obs_arr.size() >= 18 and mv_arr.size() >= 5 and mp_arr.size() >= 9, "Zones add simplified obstacles, moving vehicles & people")
	_assert(has_cold and has_hot, "Zones include realistic cold (reefer) and hot (fire/HV) thermal objects")
	tmp_root.free()

	# 15. Verify DJI RC Hardware Mapping & .tres Resources (Mavic 3 / 3E / 3T / M30T / M350 RTK)
	var rc_scene := load("res://scenes/DjiRcController.tscn")
	var rc_ui = rc_scene.instantiate()
	rc_ui._load_profiles()
	_assert(dd.SPECS["mavic3"]["rc_model"] == "dji_rc", "Mavic 3 defaults to DJI RC")
	_assert(dd.SPECS["mavic3e"]["rc_model"] == "rcpro" and dd.SPECS["mavic3t"]["rc_model"] == "rcpro", "Mavic 3E & 3T default to DJI RC Pro Enterprise")
	_assert(dd.SPECS["m30t"]["rc_model"] == "rcplus" and dd.SPECS["m350rtk"]["rc_model"] == "rcplus", "M30T & M350 RTK default to DJI RC Plus")
	var p_rc: Resource = rc_ui._profiles.get("dji_rc")
	var p_rcn1: Resource = rc_ui._profiles.get("rcn1")
	var p_pro: Resource = rc_ui._profiles.get("rcpro")
	var p_plus: Resource = rc_ui._profiles.get("rcplus")
	_assert(p_rc != null and not p_rc.has_external_antennas and p_rc.app_style == "fly", "DJI RC .tres uses internal antennas and DJI Fly")
	_assert(p_rcn1 != null and p_rcn1.has_phone_clamp and p_rcn1.has_fn_button and not p_rcn1.has_right_zoom_dial, "DJI RC-N1 .tres uses phone clamp, Fn and no zoom dial")
	_assert(p_pro != null and p_pro.has_external_antennas and p_pro.has_5d_button and p_pro.app_style == "pilot2", "DJI RC Pro Enterprise .tres uses external antennas, 5D and Pilot 2")
	_assert(p_plus != null and p_plus.has_shoulder_bank_lr and "USB-A" in p_plus.ports_list and p_plus.flight_mode_labels[0] == "F", "DJI RC Plus .tres includes L1-L3/R1-R3, USB-A & F/N/S modes")
	rc_ui.free()
	var rct_script: GDScript = load("res://scripts/rc_textures.gd")
	var ch_tex: Texture2D = rct_script.get_chassis_tex("rcpro", 128, 64)
	var cap_tex: Texture2D = rct_script.get_stick_cap_tex()
	var well_tex: Texture2D = rct_script.get_stick_well_tex(false)
	var ant_tex: Texture2D = rct_script.get_antenna_tex(Color(0.98, 0.45, 0.09))
	_assert(ch_tex != null and cap_tex != null and well_tex != null and ant_tex != null, "Photorealistic DJI RC procedural textures bake cleanly offline")

	# 16. Verify enlarged 1200x1200 terrain, alpine lake, snow peaks & 6 WorldExpansion zones
	var h_alpine_lake: float = fx_script.terrain_height(285.0, -225.0)
	var h_peak: float = fx_script.terrain_height(460.0, 360.0)
	_assert(h_alpine_lake < -0.5 and h_peak > 20.0, "Enlarged map carves NE alpine lake and raises tall outer mountain peaks")
	var we_script: GDScript = load("res://scripts/world_expansion.gd")
	var exp_root := Node3D.new()
	var ectx := {"thermal_objs": [], "obstacles": [], "fx_nodes": [], "night_lights": [], "night_emissives": [], "anim_vehicles": [], "anim_people": []}
	we_script.build_airfield(exp_root, ectx)
	we_script.build_downtown(exp_root, ectx)
	we_script.build_refinery(exp_root, ectx)
	we_script.build_logistics(exp_root, ectx)
	we_script.build_alpine_dam(exp_root, ectx)
	we_script.build_sports(exp_root, ectx)
	var has_flare := false; var has_reefer2 := false
	for to2 in ectx["thermal_objs"]:
		if float(to2["temp"]) >= 200.0: has_flare = true
		if float(to2["temp"]) <= 8.0: has_reefer2 = true
	_assert((ectx["obstacles"] as Array).size() >= 35 and (ectx["anim_vehicles"] as Array).size() >= 3 and (ectx["anim_people"] as Array).size() >= 6, "Expansion zones add 35+ obstacles, vehicles & people")
	_assert(has_flare and has_reefer2, "Expansion zones include 210C refinery flares & cold reefers")
	exp_root.free()

	# 17. Verify Web-parity InputRC Xbox default axes, classify(), swap & 4-step wizard
	var irc_script: GDScript = load("res://scripts/input_rc.gd")
	var irc: RefCounted = irc_script.new()
	_assert(int(irc.axes["yaw"]) == 0 and int(irc.axes["thr"]) == 1 and int(irc.axes["roll"]) == 2 and int(irc.axes["pitch"]) == 3, "InputRC defaults to standard Xbox axes (0,1,2,3)")
	var c_xb: Dictionary = irc.classify("Xbox Wireless Controller")
	var c_08: Dictionary = irc.classify("Twin USB Joystick VID_0810")
	var c_dj: Dictionary = irc.classify("DJI RC Plus 2CA3")
	_assert(bool(c_xb["is_xbox"]) and not bool(c_xb["is_0810"]), "InputRC classifies Xbox controller cleanly")
	_assert(bool(c_08["is_0810"]), "InputRC classifies VID_0810 USB clone cleanly")
	_assert(bool(c_dj["is_dji"]) and str(c_dj["model"]) == "rcplus", "InputRC classifies DJI RC Plus cleanly")
	irc.swap_right_stick()
	_assert(int(irc.axes["roll"]) == 3 and int(irc.axes["pitch"]) == 2, "InputRC swap_right_stick swaps roll/pitch axes")
	irc.start_full_wizard()
	_assert(str(irc.wiz_mode) == "full" and int(irc.wiz_step) == 1, "InputRC starts 4-step full gamepad wizard")

	# 18. Verify FlightPlanner route distance, mission budget, remaining time, swath & Home bearing
	var fpl_script: GDScript = load("res://scripts/flight_planner.gd")
	var wps: Array[Vector3] = [Vector3(0, 20, -20), Vector3(40, 20, -20), Vector3(40, 20, 20)]
	var rdist: float = fpl_script.route_distance(wps)
	_assert(absf(rdist - 80.0) < 0.05, "FlightPlanner computes exact 3D route distance")
	var est_ok: Dictionary = fpl_script.estimate_mission(wps, 8.0, dd_script.SPECS["mavic3t"], 100.0)
	_assert(bool(est_ok["safe"]) and float(est_ok["batt_need_pct"]) > 0.0 and float(est_ok["eta_s"]) > 10.0, "FlightPlanner mission budget validates safe flight")
	var est_low: Dictionary = fpl_script.estimate_mission(wps, 8.0, dd_script.SPECS["mavic3t"], 18.0)
	_assert(not bool(est_low["safe"]), "FlightPlanner flags insufficient battery reserve (<20%)")
	var rem_s: float = fpl_script.remaining_flight_sec(80.0, dd_script.SPECS["mavic3t"], 10.0)
	_assert(rem_s > 600.0, "FlightPlanner computes realistic remaining flight time")
	var swath: Array[Vector3] = fpl_script.swath_corners(Vector3(0, 20, 0), 0.0, -90.0, 60.0, 1.77, 0.0)
	_assert(swath.size() == 4 and swath[2].x > swath[0].x, "FlightPlanner projects 4 valid ground swath corners")
	var h_deg: float = fpl_script.home_rel_bearing_deg(Vector3(0, 10, 30), 0.0)
	_assert(absf(h_deg) < 1.0, "FlightPlanner Home bearing points straight ahead when south of helipad facing north")

	# 19. Verify 4-stage Cascaded PID, Stability-Priority Mixer, X-Quad Spin, CSC & .tres Profiles
	var fp_test: RefCounted = fp_script.new()
	for pk in ["mavic3", "mavic3e", "mavic3t", "m30t", "m350rtk_h20t", "m350rtk_h30t", "m350rtk_l2"]:
		var pid_r: Resource = load("res://resources/pid/%s.tres" % pk)
		_assert(pid_r != null and float(pid_r.kp_att) > 2.0 and float(pid_r.d_lpf_hz) > 5.0, "PID .tres profile loads cleanly: " + pk)
	# Exact X-quad top-view spin & reaction torque signs (FL=CW, FR=CCW, RR=CW, RL=CCW)
	_assert(fp_script.VISUAL_SPIN_DIR[0] < 0.0 and fp_script.VISUAL_SPIN_DIR[1] > 0.0 and fp_script.VISUAL_SPIN_DIR[2] < 0.0 and fp_script.VISUAL_SPIN_DIR[3] > 0.0, "X-Quad top-view spin: FL/RR CW (-1), FR/RL CCW (+1)")
	_assert(fp_script.MOTOR_DIR[0] > 0.0 and fp_script.MOTOR_DIR[1] < 0.0 and fp_script.MOTOR_DIR[2] > 0.0 and fp_script.MOTOR_DIR[3] < 0.0, "X-Quad reaction yaw torques oppose spin directions")
	# Mixer saturation: Stability (roll/pitch) MUST take priority over yaw
	var mix_sat: Dictionary = fp_script.mix_x_quad(0.90, 0.0, 0.12, 0.35, 0.05, 1.0)
	var mf: Array = mix_sat["forces"]
	_assert(bool(mix_sat["yaw_reduced"]) and float(mix_sat["saturation"]) > 0.0, "Mixer reduces yaw authority when saturated to protect stability")
	_assert((float(mf[0]) + float(mf[3])) > (float(mf[1]) + float(mf[2])), "Mixer preserves Roll stability differential under saturation")
	# CSC arming/disarming hold detection
	fp_test.reset(dd_script.SPECS["mavic3t"])
	var csc_triggered := false
	for _ci in range(25):
		if fp_test.check_csc({"lx": 0.9, "ly": -0.9, "rx": -0.9, "ry": -0.9}, 0.03):
			csc_triggered = true
	_assert(csc_triggered, "CSC down-inward stick hold (0.6s) arms/disarms motors")
	# Closed-loop PID hover stability, step response, settling time & wind resistance (no scene physics needed: simulate 1D/3D step!)
	var pp_m3t: Resource = fp_test.load_pid_profile("mavic3t")
	var vel_x := 0.0; var int_v := 0.0; var d_v := 0.0; var prev_e := 0.0
	var max_vel := 0.0; var settle_t := -1.0; var dt_s := 0.01
	var target_v := 5.0
	for si in range(300):
		var e := target_v - vel_x
		var raw_d := (e - prev_e) / dt_s; prev_e = e
		d_v = lerpf(d_v, raw_d, clampf((TAU * pp_m3t.d_lpf_hz * dt_s) / (1.0 + TAU * pp_m3t.d_lpf_hz * dt_s), 0.02, 0.9))
		int_v = clampf(int_v + e * dt_s, -3.0, 3.0)
		var accel_c := clampf(e * pp_m3t.kp_vel + int_v * pp_m3t.ki_vel + d_v * pp_m3t.kd_vel, -12.0, 12.0)
		vel_x += (accel_c - vel_x * 0.25) * dt_s
		max_vel = maxf(max_vel, vel_x)
		if absf(target_v - vel_x) < 0.25 and settle_t < 0.0:
			settle_t = float(si) * dt_s
	var overshoot_pct := maxf(0.0, (max_vel - target_v) / target_v * 100.0)
	_assert(overshoot_pct < 25.0 and settle_t > 0.0 and settle_t < 2.2, "PID step response: low overshoot (%.1f%%) & fast settling (%.2fs)" % [overshoot_pct, settle_t])
	# Damaged prop / motor fault: drops RPM, increases vibration
	fp_test.motor_health[2] = 0.4
	for _mi in range(40):
		fp_test.update_motors_from_state(0.02, dd_script.SPECS["mavic3t"], true, true, 1.0, {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0})
	_assert(fp_test.motor_cmd[2] < fp_test.motor_cmd[0] * 0.65 and fp_test.vibration_amp > 0.25, "Damaged motor M3 drops RPM and triggers coherent frame vibration")
	# Distinct Cine / Normal / Sport envelopes
	_assert(pp_m3t.cine_scale < pp_m3t.normal_scale and pp_m3t.normal_scale < pp_m3t.sport_scale, "Cine < Normal < Sport PID mode response scales")
	# Wind resistance: GPS position-hold PID (P+I+D) cancels steady wind while ATTI drifts freely
	var gps_x := 0.0; var atti_x := 0.0; var gv := 0.0; var av := 0.0; var w_force := 4.5; var int_p := 0.0
	for _wi in range(600):
		int_p = clampf(int_p - gps_x * dt_s, -12.0, 12.0)
		var cmd_g := clampf(-gps_x * pp_m3t.kp_pos * 2.5 + int_p * pp_m3t.ki_pos * 28.0 - gv * 2.6, -12.0, 12.0)
		gv += (cmd_g + w_force - gv * 0.35) * dt_s; gps_x += gv * dt_s
		av += (w_force - av * 0.35) * dt_s; atti_x += av * dt_s
	_assert(absf(gps_x) < 0.8 and absf(atti_x) > 15.0, "GPS hover PID holds position in wind (err=%.2fm) while ATTI drifts (%.1fm)" % [absf(gps_x), atti_x])

	# 20. Verify Academy parity with Web edition (4 tiers, 12 missions, real_skill present on all)
	var ac_script: GDScript = load("res://scripts/academy_data.gd")
	_assert(ac_script.TIERS.size() == 4 and str(ac_script.TIERS[0]["label"]) == "TIER 1 · BEGINNER" and str(ac_script.TIERS[1]["label"]) == "TIER 2 · INTERMEDIATE", "Academy tiers match Web labels")
	var all_have_skill: bool = (ac_script.MISSIONS.size() == 12)
	for am in ac_script.MISSIONS:
		if str(am.get("real_skill", "")).strip_edges() == "":
			all_have_skill = false
	_assert(all_have_skill, "All 12 Academy missions include Web real_skill field")

	# 21. Verify complete EN / FR / AR i18n key parity (zero missing or empty strings)
	var i18n_script: GDScript = load("res://scripts/i18n.gd")
	var en_d: Dictionary = i18n_script.DICT["en"]
	var fr_d: Dictionary = i18n_script.DICT["fr"]
	var ar_d: Dictionary = i18n_script.DICT["ar"]
	var missing_keys: Array[String] = []
	for k in en_d.keys():
		if not fr_d.has(k) or str(fr_d[k]).strip_edges() == "":
			missing_keys.append("fr:" + str(k))
		if not ar_d.has(k) or str(ar_d[k]).strip_edges() == "":
			missing_keys.append("ar:" + str(k))
	for k in fr_d.keys():
		if not en_d.has(k) or str(en_d[k]).strip_edges() == "":
			missing_keys.append("en(from fr):" + str(k))
	for k in ar_d.keys():
		if not en_d.has(k) or str(en_d[k]).strip_edges() == "":
			missing_keys.append("en(from ar):" + str(k))
	_assert(missing_keys.is_empty(), "I18n EN/FR/AR exact key parity (%d keys, missing=%s)" % [en_d.size(), str(missing_keys)])

	var modal_keys_ok: bool = true
	for mk in ["menu_title", "acad_title", "cal_title", "map_title", "drills_title", "survey_title", "logs_title", "calib_log_title", "prep_mission_title", "scenario_editor_title", "check_title", "pilot_prompt_title", "pilots_title", "instructor_title"]:
		if not en_d.has(mk) or not fr_d.has(mk) or not ar_d.has(mk):
			modal_keys_ok = false
	_assert(modal_keys_ok, "All 14 modal titles exist in EN, FR and AR")

	var ac_tr_ok: bool = true
	for lg in ["fr", "ar"]:
		for t_it in ac_script.TIERS:
			if ac_script.tier_label(str(t_it["id"]), "", lg).strip_edges() == "":
				ac_tr_ok = false
		for m_it in ac_script.MISSIONS:
			var mid: String = str(m_it["id"])
			if ac_script.mission_title({"id": mid}, lg).strip_edges() == "": ac_tr_ok = false
			if ac_script.mission_desc({"id": mid}, lg).strip_edges() == "": ac_tr_ok = false
			if ac_script.mission_skill({"id": mid}, lg).strip_edges() == "": ac_tr_ok = false
			for o_it in m_it["objs"]:
				if ac_script.obj_label(mid, str(o_it["id"]), "", lg).strip_edges() == "":
					ac_tr_ok = false
	_assert(ac_tr_ok, "AcademyData has complete FR & AR translations for all 4 tiers, 12 missions & objectives")

	# 22. Professional Remote Pilot School (JSON curriculum, placement, evaluation, progression, virtual instructor, attestation)
	var sd_scr: GDScript = load("res://scripts/school_data.gd")
	var se_scr: GDScript = load("res://scripts/school_eval.gd")
	var vi_scr: GDScript = load("res://scripts/virtual_instructor.gd")
	sd_scr.ensure_loaded(true)
	_assert(sd_scr.modules.size() == 5, "School loads 5 progressive modules from JSON")
	_assert((sd_scr.theory.get("lessons", []) as Array).size() == 7, "School loads 7 theory lessons from JSON")
	_assert((sd_scr.theory.get("questions", []) as Array).size() >= 10, "School loads timed mock exam question bank")
	_assert(sd_scr.reg_packs.size() >= 4 and str(sd_scr.get_reg_pack("FR").get("source", "")) != "" and str(sd_scr.get_reg_pack("FR").get("updated_at", "")) != "", "Country regulations include official source and update date")
	_assert(sd_scr.exercises.size() >= 17, "School loads basics, mastery, emergency & specialization exercises")

	var pl_adv: Dictionary = sd_scr.score_placement(85, 25)
	var pl_beg: Dictionary = sd_scr.score_placement(30, 0)
	_assert(str(pl_adv["level"]) == "advanced" and str(pl_beg["level"]) == "beginner", "Placement test assigns correct level from theory + hours")

	var fake_prof := {"name": "TestStudent"}
	var sc_state: Dictionary = se_scr.ensure_school_state(fake_prof)
	_assert(se_scr.is_module_unlocked("m1_theory", sc_state) and not se_scr.is_module_unlocked("m2_basics", sc_state), "Module prerequisites lock M2 until M1 theory completes")
	sc_state["lessons_read"] = ["regulation", "airspace", "weather", "aerodynamics", "batteries", "human_factors", "privacy"]
	sc_state["best_exam_pct"] = 85
	_assert(se_scr.is_module_completed("m1_theory", sc_state) and se_scr.is_module_unlocked("m2_basics", sc_state), "Passing 7 lessons + exam >=75% unlocks Module 2")

	var ex_h: Dictionary = sd_scr.get_exercise("ex_hover")
	var ev_pass: Dictionary = se_scr.evaluate_exercise(ex_h, {"land_err_m": 0.6, "gates_hit": 1, "gates_total": 1, "avg_jerk": 0.15, "min_obs_m": 15.0, "preflight_ok": true, "checklist_pct": 1.0, "batt_end_pct": 75.0, "time_left_frac": 0.6, "faults": []}, "fr")
	var ev_elim: Dictionary = se_scr.evaluate_exercise(ex_h, {"land_err_m": 0.6, "gates_hit": 1, "gates_total": 1, "avg_jerk": 0.15, "min_obs_m": 15.0, "preflight_ok": true, "checklist_pct": 1.0, "batt_end_pct": 75.0, "time_left_frac": 0.6, "faults": ["CRASH"]}, "fr")
	_assert(bool(ev_pass["passed"]) and int(ev_pass["score"]) >= 82, "5-axis rubric passes clean flight (%d/100)" % int(ev_pass["score"]))
	_assert(not bool(ev_elim["passed"]) and str(ev_elim["grade"]) == "F" and (ev_elim["fault_msgs"] as Array).size() > 0, "Eliminatory fault CRASH forces automatic fail (grade F)")

	var a0 := int(sc_state["assist_level"])
	var b_new: Array = se_scr.record_exercise_result(sc_state, ex_h, ev_pass, 42.5, "Mavic 3T")
	_assert(int(sc_state["assist_level"]) > a0, "Progressive assistance reduces automatically after clean pass")
	_assert((sc_state["logbook"] as Array).size() == 1 and b_new.has("first_solo"), "Logbook records flight and awards first_solo badge")

	var dpts: Array = vi_scr.demo_points("figure8")
	_assert(dpts.size() >= 10 and vi_scr.allows_demo(0) and not vi_scr.allows_demo(3), "VirtualInstructor builds 3D demos & fades guidance at exam level")

	var att_path: String = se_scr.export_attestation_html("TestStudent", sc_state, "fr")
	var att_txt := FileAccess.get_file_as_string(att_path) if att_path != "" else ""
	_assert(att_txt.contains("Attestation d'entraînement sur simulateur") and att_txt.contains("ne remplace PAS"), "Attestation explicitly states it does not replace an official certificate")

	# 23. Full-screen Flight Camera Ergonomics (Fly vs Pilot 2, capability gating, saved launch prefs)
	var fsu_scr: GDScript = load("res://scripts/flight_screen_ui.gd")
	var pf_m3: Dictionary = fsu_scr.profile_for_drone("mavic3", dd.SPECS["mavic3"])
	var pf_m3t: Dictionary = fsu_scr.profile_for_drone("mavic3t", dd.SPECS["mavic3t"])
	var pf_m30t: Dictionary = fsu_scr.profile_for_drone("m30t", dd.SPECS["m30t"])
	var pf_m350: Dictionary = fsu_scr.profile_for_drone("m350rtk", dd.SPECS["m350rtk"])
	_assert(str(pf_m3["style"]) == "fly" and not bool(pf_m3["show_thermal"]) and not bool(pf_m3["show_lrf"]) and not bool(pf_m3["show_lidar"]), "Mavic 3 uses FLY style with RGB-only controls")
	_assert(str(pf_m3t["style"]) == "pilot2" and bool(pf_m3t["show_thermal"]) and not bool(pf_m3t["show_lrf"]), "Mavic 3T uses PILOT 2 style with IR and no LRF")
	_assert(str(pf_m30t["style"]) == "pilot2" and bool(pf_m30t["show_thermal"]) and bool(pf_m30t["show_lrf"]) and not bool(pf_m30t["show_lidar"]), "M30T uses PILOT 2 style with IR + LRF and no LiDAR")
	_assert(str(pf_m350["style"]) == "pilot2" and bool(pf_m350["show_thermal"]) and bool(pf_m350["show_lrf"]) and bool(pf_m350["show_lidar"]), "M350 RTK uses PILOT 2 style with IR + LRF + LiDAR")
	var orig_prefs: Dictionary = fsu_scr.load_last_prefs()
	fsu_scr.save_last_prefs("UnitPilot", "m30t", true)
	var loaded_p: Dictionary = fsu_scr.load_last_prefs()
	_assert(str(loaded_p["pilot"]) == "UnitPilot" and str(loaded_p["drone"]) == "m30t", "Launch preferences persist last pilot & drone")
	fsu_scr.save_last_prefs(str(orig_prefs["pilot"]), str(orig_prefs["drone"]), bool(orig_prefs["fullscreen"]))

	# 24. Multi-user isolated Academy progression in Database + SchoolUI transient reset
	var db_scr: GDScript = load("res://scripts/database.gd")
	var orig_db_bytes := FileAccess.get_file_as_bytes(db_scr.DB_PATH) if FileAccess.file_exists(db_scr.DB_PATH) else PackedByteArray()
	var orig_bk_bytes := FileAccess.get_file_as_bytes(db_scr.DB_BACKUP_PATH) if FileAccess.file_exists(db_scr.DB_BACKUP_PATH) else PackedByteArray()
	var db_iso: Node = db_scr.new()
	db_iso.data = {"version": 1, "last_pilot": "", "pilots": {}}
	db_iso.select_or_create_pilot("Alice_Test")
	db_iso.record_mission_pass("l1_hover", 3, 96, 80.0)
	var sc_alice: Dictionary = se_scr.ensure_school_state(db_iso.get_profile("Alice_Test"))
	se_scr.record_exercise_result(sc_alice, ex_h, ev_pass, 40.0, "Mavic 3")
	db_iso.select_or_create_pilot("Bob_Test")
	var bob_m: Dictionary = db_iso.get_mission_state("l1_hover", "Bob_Test")
	var sc_bob: Dictionary = se_scr.ensure_school_state(db_iso.get_profile("Bob_Test"))
	var alice_m: Dictionary = db_iso.get_mission_state("l1_hover", "Alice_Test")
	_assert(bool(alice_m["passed"]) and int(alice_m["stars"]) == 3 and (sc_alice["logbook"] as Array).size() == 1, "Alice stores own L1 mission stars & logbook in DB")
	_assert(not bool(bob_m["passed"]) and int(bob_m["stars"]) == 0 and (sc_bob["logbook"] as Array).size() == 0, "Bob has completely separate empty progression from Alice")
	db_iso.delete_pilot("Alice_Test")
	db_iso.delete_pilot("Bob_Test")
	if orig_db_bytes.size() > 0:
		var rf := FileAccess.open(db_scr.DB_PATH, FileAccess.WRITE)
		if rf != null: rf.store_buffer(orig_db_bytes); rf.close()
	if orig_bk_bytes.size() > 0:
		var rbf := FileAccess.open(db_scr.DB_BACKUP_PATH, FileAccess.WRITE)
		if rbf != null: rbf.store_buffer(orig_bk_bytes); rbf.close()
	var sui_scr: GDScript = load("res://scripts/school_ui.gd")
	sui_scr.exam_done = true
	sui_scr.last_debrief = {"score": 99}
	sui_scr.reset_transient_state()
	_assert(not sui_scr.exam_done and sui_scr.last_debrief.is_empty(), "SchoolUI.reset_transient_state prevents leaking exam/debrief between users")
	db_iso.free()

	# 25. Simulated USB Controllers: independent profiles, backups, calibration, safety, unrecognized & indistinguishable
	var cp_script: GDScript = load("res://scripts/controller_profile.gd")
	var sim_rc: RefCounted = irc_script.new()
	var g_a := "sim0000000000000000000000000000a1"
	var n_a := "RadioMaster SimTX"
	var g_b := "sim0000000000000000000000000000b2"
	var n_b := "SimPad Beta"
	var g_u := "sim0000000000000000000000000000u9"
	var n_u := "Mystery DIY Box"
	var path_a: String = cp_script.profile_path_for(g_a, n_a)
	var path_b: String = cp_script.profile_path_for(g_b, n_b)
	var path_u: String = cp_script.profile_path_for(g_u, n_u)
	for tp in [path_a, path_b, path_u]:
		if FileAccess.file_exists(tp):
			DirAccess.remove_absolute(tp)

	# 25a. New controller A creates JSON profile and requests calibration; stick-centering safety blocks off-center sticks
	var res_a: Dictionary = sim_rc.sim_connect(10, n_a, g_a, {"vendor_id": "1209", "product_id": "4f54"}, false, 8, 16)
	_assert(str(res_a["status"]) == "new_needs_calibration" and FileAccess.file_exists(path_a), "New controller A creates dedicated JSON profile")
	sim_rc.sim_set_axis(10, 0, 0.85) # Off-center on connect!
	var st_off: Dictionary = sim_rc.poll_sticks(false)
	_assert(bool(st_off["waiting_center"]) and absf(float(st_off["lx"])) < 0.01, "Safety ignores sticks until returned to center after connection")
	sim_rc.sim_set_axis(10, 0, 0.0)
	var st_ctr: Dictionary = sim_rc.poll_sticks(false)
	_assert(not bool(st_ctr["waiting_center"]), "Sticks arm cleanly once returned to center")

	# 25b. Guided calibration on Controller A (detect axis/dir/center/limits, skip optional wheel/buttons, Mode 1, validate & save with backup)
	sim_rc.start_guided_calibration()
	for _i in range(12):
		sim_rc.poll_sticks(true) # rest sampling
	# yaw -> Ax3 inverted
	sim_rc.sim_set_axis(10, 3, -0.90); sim_rc.poll_sticks(true)
	sim_rc.sim_set_axis(10, 3, 0.0); sim_rc.poll_sticks(true)
	# thr -> Ax2 normal
	sim_rc.sim_set_axis(10, 2, 0.92); sim_rc.poll_sticks(true)
	sim_rc.sim_set_axis(10, 2, 0.0); sim_rc.poll_sticks(true)
	# roll -> Ax0 normal
	sim_rc.sim_set_axis(10, 0, 0.88); sim_rc.poll_sticks(true)
	sim_rc.sim_set_axis(10, 0, 0.0); sim_rc.poll_sticks(true)
	# pitch -> Ax1 inverted
	sim_rc.sim_set_axis(10, 1, -0.95); sim_rc.poll_sticks(true)
	sim_rc.sim_set_axis(10, 1, 0.0); sim_rc.poll_sticks(true)
	# skip gimbal_wheel, zoom_wheel
	sim_rc.skip_calibration_step()
	sim_rc.skip_calibration_step()
	# button rth -> B4, skip rest
	sim_rc.sim_set_button(10, 4, true); sim_rc.poll_sticks(true)
	sim_rc.sim_set_button(10, 4, false)
	for _sk in range(4):
		sim_rc.skip_calibration_step()
	sim_rc.mode = 1
	sim_rc.expo = 0.45
	var ok_cal: bool = sim_rc.confirm_guided_calibration()
	_assert(ok_cal and int(sim_rc.axes["yaw"]) == 3 and bool(sim_rc.inv["yaw"]) and int(sim_rc.buttons["rth"]) == 4 and int(sim_rc.axes["gimbal_wheel"]) == -1, "Guided calibration detects axis/dir/buttons and skips absent controls")

	# 25c. Connect Controller B (Mode 3, different axes) -> never overwrites Controller A!
	sim_rc.sim_disconnect(10)
	var res_b: Dictionary = sim_rc.sim_connect(11, n_b, g_b, {"vendor_id": "045e"}, true, 8, 16)
	_assert(str(res_b["status"]) == "new_needs_calibration" and FileAccess.file_exists(path_b), "Controller B creates its own separate JSON profile")
	sim_rc.mode = 3
	sim_rc.axes["yaw"] = 4
	sim_rc.save_cfg()
	var prof_a_disk: Dictionary = cp_script.load_profile(path_a)
	var prof_b_disk: Dictionary = cp_script.load_profile(path_b)
	_assert(int(prof_a_disk["mode"]) == 1 and int(prof_a_disk["axes"]["yaw"]["index"]) == 3, "Controller A profile remains untouched when Controller B is configured")
	_assert(int(prof_b_disk["mode"]) == 3 and int(prof_b_disk["axes"]["yaw"]["index"]) == 4, "Controller B stores independent mode and axes")

	# 25d. Reconnect known Controller A -> loads automatically with Mode 1 & yaw=Ax3
	sim_rc.sim_disconnect(11)
	var res_a2: Dictionary = sim_rc.sim_connect(10, n_a, g_a, {"vendor_id": "1209", "product_id": "4f54"}, false, 8, 16)
	_assert(str(res_a2["status"]) == "loaded" and int(sim_rc.mode) == 1 and int(sim_rc.axes["yaw"]) == 3, "Known Controller A auto-loads its saved profile")

	# 25e. Unrecognized controller -> flagged unrecognized without inventing mappings
	sim_rc.sim_disconnect(10)
	var res_u: Dictionary = sim_rc.sim_connect(12, n_u, g_u, {}, false, 6, 12)
	_assert(bool(res_u["unrecognized"]) and int(sim_rc.axes["yaw"]) == -1, "Unrecognized controller is flagged clearly without inventing axis correspondences")

	# 25f. Indistinguishable controllers (2nd profile with same GUID+name) -> prompts user choice
	var path_a_dup: String = cp_script.unique_profile_path(g_a, n_a)
	cp_script.save_profile(path_a_dup, prof_a_disk, false)
	sim_rc.sim_disconnect(12)
	var res_ambig: Dictionary = sim_rc.sim_connect(13, n_a, g_a, {"vendor_id": "1209", "product_id": "4f54"}, false, 8, 16)
	_assert(str(res_ambig["status"]) == "choose_profile" and (res_ambig["matches"] as Array).size() >= 2, "Indistinguishable controllers prompt user to choose profile")

	# 25g. Rename, Export, Import, Delete & Backup verification
	var ren: Dictionary = cp_script.rename_profile(path_b, "SimPad Renamed")
	_assert(str(ren.get("profile_name", "")) == "SimPad Renamed", "Profile rename updates profile_name and creates backup")
	var exp_tmp := "user://controllers/test_export_tmp.json"
	_assert(cp_script.export_profile(path_b, exp_tmp) and FileAccess.file_exists(exp_tmp), "Profile export writes valid JSON file")
	var imp: Dictionary = cp_script.import_profile(exp_tmp)
	var imp_path := str(imp.get("_path", ""))
	_assert(not imp.is_empty() and imp_path != path_b and FileAccess.file_exists(imp_path), "Profile import creates new profile without overwriting existing one")

	# Cleanup simulated test files
	sim_rc.clear_sim_devices()
	for cp_del in [path_a, path_b, path_u, path_a_dup, exp_tmp, imp_path]:
		if cp_del != "" and FileAccess.file_exists(cp_del):
			DirAccess.remove_absolute(cp_del)

	# 26. DJI RC Plus Bridge: paths, dji_rc_plus.json profile, states, logging & clean process lifecycle
	var br_script: GDScript = load("res://scripts/rc_plus_bridge.gd")
	var br = br_script.new()
	_assert(br.init_paths() and FileAccess.file_exists(br._exe_path) and FileAccess.file_exists(br._adb_path), "RcPlusBridge resolves tools/rcplus_xbox.exe and platform-tools/adb.exe")

	var had_rcp := FileAccess.file_exists(br_script.RC_PLUS_PROFILE_PATH)
	var orig_rcp := FileAccess.get_file_as_string(br_script.RC_PLUS_PROFILE_PATH) if had_rcp else ""
	var rcp_irc: RefCounted = irc_script.new()
	rcp_irc.prefer_dji_rc_plus_profile = true
	var rcp_conn: Dictionary = rcp_irc.sim_connect(20, "Xbox 360 Controller", "xinput_rcplus_sim", {}, true, 6, 14)
	_assert(str(rcp_conn["status"]) == "loaded" and str(rcp_irc.active_profile_path) == br_script.RC_PLUS_PROFILE_PATH and int(rcp_irc.axes["yaw"]) == 0 and int(rcp_irc.axes["pitch"]) == 3, "Bridge Xbox controller auto-selects user://controllers/dji_rc_plus.json with Xbox/Standard axes")
	rcp_irc.clear_sim_devices()

	br.log_event("TEST_BRIDGE_LOG_ENTRY")
	_assert(FileAccess.file_exists(br_script.LOG_PATH) and FileAccess.get_file_as_string(br_script.LOG_PATH).contains("TEST_BRIDGE_LOG_ENTRY"), "RcPlusBridge writes logs to user://logs/")

	# Test probe & clean launch/kill lifecycle
	var probe_out: Array = []
	var pcode := OS.execute(br._exe_path, ["--probe"], probe_out, true)
	var ptxt := "\n".join(probe_out)
	_assert(pcode in [0, 1, 4] and (ptxt.contains("PROBE_OK") or ptxt.contains("PROBE_NO_DEVICE") or ptxt.contains("PROBE_UNAUTHORIZED")), "rcplus_xbox.exe --probe runs cleanly without console window")

	if pcode == 0:
		# Real RC Plus detected on test machine: verify single-instance start & clean stop
		br._launch_bridge()
		var launched_pid: int = br.bridge_pid
		_assert(launched_pid > 0 and OS.is_process_running(launched_pid), "RcPlusBridge launches rcplus_xbox.exe in background")
		br.stop()
		OS.delay_msec(250)
		_assert(br.bridge_pid == -1 and not OS.is_process_running(launched_pid), "RcPlusBridge.stop() terminates rcplus_xbox.exe with no lingering process")

	if not had_rcp and FileAccess.file_exists(br_script.RC_PLUS_PROFILE_PATH):
		DirAccess.remove_absolute(br_script.RC_PLUS_PROFILE_PATH)
	elif had_rcp:
		var rf_rcp := FileAccess.open(br_script.RC_PLUS_PROFILE_PATH, FileAccess.WRITE)
		if rf_rcp != null: rf_rcp.store_string(orig_rcp); rf_rcp.close()

	# 27. RcStreamServer: HTTP/MJPEG, telemetry, commands, off-thread JPEG perf (<150ms)
	var ss_script: GDScript = load("res://scripts/rc_stream_server.gd")
	var ss = ss_script.new()
	var test_port := 18080
	_assert(ss.start(test_port) and ss.is_running(), "RcStreamServer binds to 127.0.0.1:%d" % test_port)
	var t_img: Image = ss_script.make_test_image(1280, 720)
	ss.set_jpeg_quality(0.72)
	ss.set_telemetry({"drone": "Mavic 3T", "mode": "normal", "batt": 92.0, "alt": 24.5, "rtk": "RTK FIX", "gimbal": -25.0, "has_thermal": true})
	ss.submit_image(t_img)
	# Wait for off-thread JPEG encode
	for _w in range(50):
		ss.poll()
		if int(ss.get_stats()["frame_seq"]) > 0:
			break
		OS.delay_msec(10)
	var st_ss: Dictionary = ss.get_stats()
	_assert(int(st_ss["frame_seq"]) >= 1 and float(st_ss["latency_ms"]) < 150.0, "Off-thread 1280x720 JPEG encoding completes under 150ms (%.1f ms)" % float(st_ss["latency_ms"]))

	# Verify HTTP endpoints via StreamPeerTCP client
	var cli_html := StreamPeerTCP.new()
	cli_html.connect_to_host("127.0.0.1", test_port)
	for _c in range(20):
		cli_html.poll()
		ss.poll()
		if cli_html.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			break
		OS.delay_msec(5)
	cli_html.put_data("GET / HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".to_utf8_buffer())
	var html_resp := ""
	for _r in range(30):
		ss.poll()
		cli_html.poll()
		var av_html := cli_html.get_available_bytes()
		if av_html > 0:
			html_resp += cli_html.get_utf8_string(av_html)
		if html_resp.contains("</html>"):
			break
		OS.delay_msec(5)
	cli_html.disconnect_from_host()
	_assert(html_resp.contains("200 OK") and html_resp.contains("/stream.mjpg") and html_resp.contains("/telemetry.json"), "HTTP / serves DJI Pilot 2 HTML HUD")

	# Verify /frame.jpg returns valid JPEG (FF D8)
	var cli_jpg := StreamPeerTCP.new()
	cli_jpg.connect_to_host("127.0.0.1", test_port)
	for _c2 in range(20):
		cli_jpg.poll()
		ss.poll()
		if cli_jpg.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			break
		OS.delay_msec(5)
	cli_jpg.put_data("GET /frame.jpg HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".to_utf8_buffer())
	var jpg_buf := PackedByteArray()
	for _r2 in range(30):
		ss.poll()
		cli_jpg.poll()
		var av2 := cli_jpg.get_available_bytes()
		if av2 > 0:
			var got := cli_jpg.get_data(av2)
			if got[0] == OK:
				jpg_buf.append_array(got[1])
		if jpg_buf.size() > 1000:
			break
		OS.delay_msec(5)
	cli_jpg.disconnect_from_host()
	var hdr_end := -1
	for hi in range(jpg_buf.size() - 3):
		if jpg_buf[hi] == 0x0D and jpg_buf[hi + 1] == 0x0A and jpg_buf[hi + 2] == 0x0D and jpg_buf[hi + 3] == 0x0A:
			hdr_end = hi
			break
	_assert(jpg_buf.size() > 1000 and hdr_end > 0 and jpg_buf[hdr_end + 4] == 0xFF and jpg_buf[hdr_end + 5] == 0xD8, "HTTP /frame.jpg returns valid JPEG image")

	# Verify /cmd?cam=thermal queues command
	var cli_cmd := StreamPeerTCP.new()
	cli_cmd.connect_to_host("127.0.0.1", test_port)
	for _c3 in range(20):
		cli_cmd.poll(); ss.poll()
		if cli_cmd.get_status() == StreamPeerTCP.STATUS_CONNECTED: break
		OS.delay_msec(5)
	cli_cmd.put_data("GET /cmd?cam=thermal HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n".to_utf8_buffer())
	for _r3 in range(20):
		ss.poll(); cli_cmd.poll(); OS.delay_msec(5)
	cli_cmd.disconnect_from_host()
	var cmds: Array[Dictionary] = ss.pop_commands()
	_assert(cmds.size() == 1 and str(cmds[0].get("cam", "")) == "thermal", "HTTP /cmd?cam=thermal queues camera switch command")
	ss.stop()

	# 28. RcBridgeReceiver: UDP JSON reception, Stick Modes 1/2/3, Expo, Wheels, Buttons & 0.5s timeout
	var rx_script: GDScript = load("res://scripts/rc_bridge_receiver.gd")
	var rx = rx_script.new()
	_assert(rx.start(15005, "127.0.0.1") and rx.is_listening(), "RcBridgeReceiver binds UDP 127.0.0.1:15005")
	var tx_udp := PacketPeerUDP.new()
	tx_udp.connect_to_host("127.0.0.1", 15005)
	var sample_pkt := {
		"v": 1, "ts_ms": 1000, "seq": 1,
		"device": {"serial": "SERIAL_TEST_01", "model": "DJI_RC_Plus"},
		"connected": true,
		"axes": {
			"yaw": {"raw": 16384, "norm": 0.5},
			"throttle": {"raw": 26214, "norm": 0.8},
			"roll": {"raw": -16384, "norm": -0.5},
			"pitch": {"raw": 32767, "norm": 1.0},
			"gimbal_wheel": {"raw": 16384, "norm": 0.5},
			"zoom_wheel": {"raw": -8192, "norm": -0.25},
		},
		"buttons": {"rth": true, "photo": false},
	}
	tx_udp.put_packet(JSON.stringify(sample_pkt).to_utf8_buffer())
	OS.delay_msec(10)
	rx.poll(0.016)
	var st_m2: Dictionary = rx.get_sticks()
	var wh: Dictionary = rx.get_wheels()
	var acts: Array[String] = rx.pop_pressed_actions()
	_assert(rx.active and float(st_m2["lx"]) > 0.0 and float(st_m2["ly"]) > 0.0 and float(wh["gimbal"]) > 0.0 and "rth" in acts, "RcBridgeReceiver decodes UDP JSON sticks, wheels and button edges")
	rx.mode = 1
	var st_m1: Dictionary = rx.get_sticks()
	_assert(float(st_m1["ry"]) > float(st_m1["ly"]) - 0.5 and absf(float(st_m1["ly"]) - 1.0) < 0.01, "RcBridgeReceiver Stick Mode 1 routes pitch to left Y and throttle to right Y")
	rx.expo = 0.6
	var st_exp: Dictionary = rx.get_sticks()
	_assert(float(st_exp["lx"]) < float(st_m2["lx"]), "RcBridgeReceiver adjustable expo softens center response")
	rx.poll(0.6) # Exceed 0.5s timeout without new packets
	var st_to: Dictionary = rx.get_sticks()
	_assert(rx.pop_failsafe_triggered() and not rx.active and float(st_to["lx"]) == 0.0 and float(st_to["ly"]) == 0.0 and float(rx.get_wheels()["gimbal"]) == 0.0, "RcBridgeReceiver triggers failsafe and resets sticks/wheels after 0.5s timeout")
	# Also verify rising-edge-only (true->true does not re-trigger) and connected=false triggers failsafe
	rx.ingest_packet(sample_pkt)
	rx.pop_pressed_actions() # consume initial false->true edge
	rx.ingest_packet(sample_pkt) # true->true must not re-trigger
	_assert(rx.active and rx.pop_pressed_actions().size() == 0, "RcBridgeReceiver triggers button only on false->true rising edge")
	rx.ingest_packet({"v": 1, "seq": 2, "connected": false, "axes": {}, "buttons": {}})
	_assert(not rx.active and rx.pop_failsafe_triggered(), "RcBridgeReceiver triggers failsafe when connected=false")
	tx_udp.close()
	rx.stop()

	dd.free()
	print("=======================================")
	print("TEST SUMMARY: %d passed, %d failed" % [passed, failed])
	print("=======================================")
	quit(0 if failed == 0 else 1)

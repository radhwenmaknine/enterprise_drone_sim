extends Node3D
const Analysis := preload("res://scripts/analysis.gd")
const PilotHud := preload("res://scripts/pilot_hud.gd")
const FlightPlan := preload("res://scripts/flight_planner.gd")
const SchoolData := preload("res://scripts/school_data.gd")
const SchoolEval := preload("res://scripts/school_eval.gd")
const VirtualInstructor := preload("res://scripts/virtual_instructor.gd")
const SchoolUI := preload("res://scripts/school_ui.gd")
const FlightScreenUI := preload("res://scripts/flight_screen_ui.gd")
const RcFrameOverlay := preload("res://scripts/rc_frame_overlay.gd")
const ControllerProfile := preload("res://scripts/controller_profile.gd")
const RcPlusBridge := preload("res://scripts/rc_plus_bridge.gd")
const RcStreamServer := preload("res://scripts/rc_stream_server.gd")
const RcBridgeReceiver := preload("res://scripts/rc_bridge_receiver.gd")
const SimManagerRes := preload("res://scripts/core/simulation_manager.gd")
const TrainingMgrRes := preload("res://scripts/training/training_manager.gd")
const CourseManager := preload("res://scripts/course_manager.gd")
## Enterprise Drone Simulator — Main Godot 4 Controller (Forward+ / Jolt 240Hz)
## Preserves ALL features: 5 Drones, DJI RC, Xbox + VID_0810 Auto-Cal, Thermal IR,
## LRF Laser Beam, LiDAR L2, Grid/Crosshatch Survey, Map Editor, POI Orbit,
## Weather/Rain/Night/Spotlight, D-RTK 2, NFZ, TF, CSV/KML/HTML, Replay, GLB,
## Pilot Academy (L1-L12) + EN/FR/AR.

const MODES := ["cine", "normal", "sport", "atti", "alt_hold", "stabilize", "manual"]
const PALETTES := ["ironbow", "whitehot", "blackhot"]
const VIEWS := ["fpv", "chase", "orbit"]

var spec: Dictionary
var drone_id := "mavic3t"
var drone_model: Dictionary
var world: Dictionary
var input_rc := InputRC.new()
var rc_plus_bridge := RcPlusBridge.new()
var rc_stream_server := RcStreamServer.new()
var rc_bridge_rx := RcBridgeReceiver.new()
var rc_hud: DjiRcHud

# Environment & Cameras
var env: Environment
var sun: DirectionalLight3D
var sky_mat: PhysicalSkyMaterial
var rim_light: DirectionalLight3D
const MotionBlurCompositorScript := preload("res://scripts/motion_blur_compositor.gd")
const WorldInstancingScript := preload("res://scripts/world_instancing.gd")
const HumanIkBuilderScript := preload("res://scripts/human_ik_builder.gd")
const WeatherSystemScript := preload("res://scripts/weather_system.gd")

var graphics_quality := "med"
var exposure_scale := 1.0
var _tod_base_exposure := 1.08
var tonemap_mode_name := "aces"
var render_scale := 1.0
var fsr_mode := "fsr2"
var vol_sky_mat: ShaderMaterial
var cloud_wind_offset := Vector2.ZERO
var motion_blur_user_enabled := true
var motion_blur_fx: CompositorEffect
var cam_attrs: CameraAttributesPractical
var cam_auto_exp := true
var cam_dof_enabled := true
var cam_lens_drops_enabled := true
var cam_rf_noise_enabled := true
var zoom_live := 1.0
var _af_dist := 45.0
var cam_fx_overlay: ColorRect
var cam_fx_mat: ShaderMaterial
var refl_vp: SubViewport
var refl_cam: Camera3D
var cam: Camera3D
var chase_pos := Vector3(0, 2, 4)
var orbit_yaw := 0.0
var orbit_pitch := 0.35
var orbit_dist := 5.5
var orbiting_drag := false

# Flight state
var pos := Vector3(0, 0.16, 0)
var vel := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var roll := 0.0
var gimbal_pitch := -15.0
var gimbal_quat := Quaternion.IDENTITY
var cam_quat := Quaternion.IDENTITY
var gimbal_mode := "follow"
var zoom := 1.0
var flight_mode := "normal"
var flight_state := "grounded" # grounded, taking_off, landing, flying, rth, mission
var rth_phase := "climb"
var view_mode := "chase"
var cam_mode := "wide" # wide, zoom, thermal, split
var palette := "ironbow"
var emissivity := 0.95
var lrf_on := false
var iso_temp := 70.0
var auto_rth_enabled := true
var map_alt := 22.0
var active_drill := {}
var drill_time := 0.0
var drill_hits := {}
var terrain_follow := false
var time_of_day := "day"
var weather := "clear"
var wind_speed := 2.5
var wind_live := 2.5
var wind_dir := 0.9
var battery_pct := 100.0
var voltage_v := 17.4
var current_a := 0.0
var signal_pct := 100
var rtk_status := "RTK FIX"
var failsafe_done := false
var recording := false
var rec_sec := 0.0
var elapsed := 0.0
var banner_timer := 0.0
var crash_ang_vel := Vector3.ZERO
var crash_on_ground := false
var obs := {"f": 99.0, "b": 99.0, "l": 99.0, "r": 99.0, "u": 99.0, "d": 0.0}

# Missions, Waypoints, Pins, Logs, Replay
var waypoints: Array[Vector3] = []
var wp_index := 0
var is_survey := false
var wp_group := Node3D.new()
var pin_group := Node3D.new()
var gate_group := Node3D.new()
var pins: Array = []
var photo_count := 0
var flight_log: Array = []
var log_accum := 0.0
var log_time := 0.0
var replay_active := false
var replay_playing := false
var replay_idx := 0
var replay_accum := 0.0
var poi_active := false
var poi_target := {}
var poi_angle := 0.0

# Academy Mission State
var active_mission := {}
var mission_time := 0.0
var mission_done := {}
var mission_hover := 0.0
var mission_photos_start := 0
var mission_rth_used := false
var acad_tab := "beginner"
var pending_mission := {}
var pilot_btn: Button
var flight_elapsed_sec := 0.0
var instructor_freeze := false
var guided_tips := true
var coach_lbl: Label

# Professional Remote Pilot School (JSON-driven, 5 modules, virtual instructor, aircraft intrusion)
var active_school_ex := {}
var school_ex_time := 0.0
var school_ex_elapsed := 0.0
var school_ex_hover := 0.0
var school_ex_gates_done := {}
var school_ex_faults: Array[String] = []
var school_ex_jerk_sum := 0.0
var school_ex_samples := 0
var school_ex_prev_spd := 0.0
var school_ex_photos_start := 0
var school_ex_pins_start := 0
var school_ex_nfz_warned := false
var demo_active := false
var demo_pts: Array[Vector3] = []
var demo_t := 0.0
var demo_marker: MeshInstance3D
var demo_line: MeshInstance3D
var intruder_node: Node3D
var intruder_active := false
var intruder_t := 0.0
var intruder_yielded := false

# Full-screen Camera Flight UI (Fly for Mavic 3 / Pilot 2 for Enterprise)
var clean_cam_hud := true
var flight_ui: FlightScreenUI
var top_bar_node: Control
var right_dock_node: Control
var welcome_step := "home"
var settings_tab := "safety"
var rc_frame_ui: RcFrameOverlay
var rc_frame_mode := true
var rc_display_mode := "frame" # "off" | "dock" | "frame" (mutually exclusive!)
var btn_ir_dock: Button
var btn_split_dock: Button
var btn_rc_cycle_dock: Button
var dock_spacer_node: Control
var motors_panel_node: Control
var stick_dots_panel: PanelContainer
var stick_dots_ctrl: Control
var stick_dots_lbl: Label
var hud_sticks_cache := {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}

# Advanced 240 Hz Jolt Physics + Sensors + Damage + Modular Managers
var flight_phys := FlightPhysics.new()
var sensors := Sensors.new()
var dmg_sys := DamageSystem.new()
var sim_mgr := SimManagerRes.new()
var training_mgr := TrainingMgrRes.new()
var drone_rb: RigidBody3D
var last_sticks := {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}
var obs_brake_on := true
var day_cycle_on := false
var day_cycle_angle := 0.85
var motors_lbl: Label
var gps_failed_sim := false
var radio_failsafe := "rth" # rth, hover, land
var radio_lost_done := false
var m350_payload_id := "h30t"
var photo_paths: Array[String] = []
var photo_footprints: Array = []
var survey_zone_key := "solar"
var min_obs_seen := 99.0
var prep_confirmed := false
var exam_random_fault_done := false
var replay_ribbon: MeshInstance3D
var route_line: MeshInstance3D
var footprint_line: MeshInstance3D
var fpv_overlay: Control
var cal_real_log: Array = []
var cal_result := {}
var csv_dialog: FileDialog
var second_win: Window
var second_cam: Camera3D
var second_lbl: Label
var vr_active := false
var vr_overlay: Control
var vr_l_vp: SubViewport
var vr_r_vp: SubViewport
var vr_l_cam: Camera3D
var vr_r_cam: Camera3D
var custom_items: Array = []
var ambient_temp_c := 20.0
var bench_active := false
var bench_phase := 0
var bench_timer := 0.0
var bench_frames := 0
var bench_cap_dir := ""
var bench_cap_prefix := "cap"

# 3D FX (LRF beam, LiDAR point cloud, Rain)
var lrf_beam: MeshInstance3D
var lrf_dot: MeshInstance3D
var lidar_mm: MultiMeshInstance3D
var lidar_count := 0
var lidar_max := 2500
var lidar_on := false
var lidar_accum := 0.0
var rain_mm: MultiMeshInstance3D
var snow_mm: MultiMeshInstance3D
var rain_pts: Array[Vector3] = []
var dust_mm: MultiMeshInstance3D
var weather_sys: RefCounted
var dust_phases: Array[float] = []
var wetness_live := 0.0
var weather_blend := 0.0
var fog_target := 0.0026

# UI References (DJI Pilot 2 Glass Dashboard)
var canvas_layer: CanvasLayer
var top_info_lbl: Label
var pill_drone: Label
var pill_mode: Button
var pill_state: Label
var pill_rec_panel: Control
var pill_rec_lbl: Label
var pill_gps: Label
var pill_wind: Label
var pill_batt: Label
var pill_sig: Label
var pill_fps: Label
var compass_ctrl: Control
var obs_arcs_ctrl: Control
var thermal_panel: Control
var thermal_grad_ctrl: Control
var thermal_pal_btn: Button
var lbl_zoom_val: Label
var lbl_gimbal_val: Label
var lbl_gsd_pill: Label
var btn_takeoff_hud: Button
var btn_tf_hud: Button
var btn_obs_hud: Button
var telem_alt: Label
var telem_dist: Label
var telem_hspd: Label
var telem_vspd: Label
var telem_hdg: Label
var telem_gps: Label
var horizon_ctrl: Control
var mid_deck_node: Control
var bot_bar_node: Control
var banner_lbl: Label
var mission_panel: PanelContainer
var mission_title_lbl: Label
var mission_timer_lbl: Label
var mission_objs_box: VBoxContainer
var mission_exit_btn: Button
var mission_obj_rows: Array[Dictionary] = []
var mission_hud_sig := ""
var shutter_flash: ColorRect
var split_divider: ColorRect
var split_lbl_l: Label
var split_lbl_r: Label
var split_vp: SubViewport
var split_cam: Camera3D
var rc_vp: SubViewport
var rc_cam: Camera3D
var rc_stream_res := Vector2i(1280, 720)
var rc_stream_quality := 0.72
var rc_stream_fps := 30.0
var rc_stream_accum := 0.0
var split_rect: TextureRect
var hotspot_layer: Control
var thermal_stats_lbl: Label
var replay_bar: PanelContainer
var replay_scrub: HSlider
var replay_time_lbl: Label
var replay_play_btn: Button
var survey_prog_panel: PanelContainer
var survey_prog_lbl: Label
var survey_prog_bar: ProgressBar
var btn_gmb_mode: Button
var btn_pin_hud: Button
var btn_wp_run_hud: Button
var btn_swap_batt_hud: Button
var btn_cam_view_hud: Button
var btn_lrf_hud: Button
var btn_light_hud: Button
var btn_lidar_hud: Button
var btn_poi_hud: Button
var lang_btns := {}
var cal_sticks_ctrl: Control
var cal_expo_ctrl: Control
var cal_btn_pills: Array[Panel] = []
var cal_axis_bars := {}
var cal_raw_bars: Array[Control] = []
var cal_raw_vals: Array[Label] = []
var cal_dev_lbl: Label
var rcp_status_lbl: Label
var cal_guided_lbl: Label
var cal_guided_btn_row: HBoxContainer
var cal_tab := "calib"
var ctrl_export_dialog: FileDialog
var ctrl_import_dialog: FileDialog
var ctrl_export_src_path := ""
var pid_dbg_panel: PanelContainer
var pid_dbg_ctrl: Control
var motors_armed_idle := false
var last_sp_vel := Vector3.ZERO
var last_sp_att := Vector2.ZERO
var last_yaw_err := 0.0
var hdr_view_lbl: Label
var hdr_payload_lbl: Label
var hdr_capture_lbl: Label
var hdr_gimbal_lbl: Label
var hdr_flight_lbl: Label
var card_lbls: Array[Label] = []
var hints_lbl: Label
var hud_i18n_btns := {}
var btn_menu_hud: Button
var btn_inst_hud: Button
var btn_sec_hud: Button
var btn_vr_hud: Button

const DRILLS := {
	"solar_audit": {
		"id": "solar_audit", "tkey": "d_solar_t", "dkey": "d_solar_d", "title": "Solar Fault Hunter", "time": 180.0,
		"scenario": "solar", "weather": "clear", "tod": "day", "wind": 2.5, "spotlight": false,
		"desc": "Spot and mark (B) or photograph (F) both hot solar faults.",
		"targets": [
			{"id": "solar_f1", "lkey": "d_solar_f1", "label": "Hot cell (92°C)", "pos": Vector3(-34.6, 2.0, -49.8), "r": 12.0},
			{"id": "solar_f2", "lkey": "d_solar_f2", "label": "Overheated string (78°C)", "pos": Vector3(-48.2, 2.0, -41.6), "r": 12.0},
		],
	},
	"sub_audit": {
		"id": "sub_audit", "tkey": "d_sub_t", "dkey": "d_sub_d", "title": "Substation Thermal Audit", "time": 180.0,
		"scenario": "substation", "weather": "clear", "tod": "golden", "wind": 3.0, "spotlight": false,
		"desc": "Inspect and mark both transformers during golden hour.",
		"targets": [
			{"id": "xfmr_hot", "lkey": "d_sub_f1", "label": "Overheated XFMR (86°C)", "pos": Vector3(34.0, 4.0, -40.0), "r": 12.0},
			{"id": "xfmr_2", "lkey": "d_sub_f2", "label": "Transformer #2 (51°C)", "pos": Vector3(49.0, 4.0, -40.0), "r": 12.0},
		],
	},
	"night_sar": {
		"id": "night_sar", "tkey": "d_sar_t", "dkey": "d_sar_d", "title": "Night SAR Thermal Rescue", "time": 240.0,
		"scenario": "sar", "weather": "clear", "tod": "night", "wind": 4.0, "spotlight": true,
		"desc": "Use Thermal (3) & Spotlight (U) to locate 2 hikers + campfire.",
		"targets": [
			{"id": "hiker1", "lkey": "d_sar_h1", "label": "Person #1 (37°C)", "pos": Vector3(47.0, 1.5, 45.0), "r": 13.0},
			{"id": "hiker2", "lkey": "d_sar_h2", "label": "Person #2 (37°C)", "pos": Vector3(53.0, 1.5, 39.0), "r": 13.0},
			{"id": "fire", "lkey": "d_sar_fi", "label": "Campfire (145°C)", "pos": Vector3(49.5, 1.0, 43.0), "r": 13.0},
		],
	},
	"crosswind_land": {
		"id": "crosswind_land", "tkey": "d_cw_t", "dkey": "d_cw_d", "title": "Crosswind Helipad Landing", "time": 120.0,
		"scenario": "solar", "weather": "rain", "tod": "overcast", "wind": 10.5, "spotlight": false,
		"precision_landing": true,
		"desc": "Return in rain & 10.5 m/s gusts and land on the Helipad (<2.8m)!",
		"targets": [
			{"id": "land_pad", "lkey": "d_cw_t1", "label": "Land on Helipad (<2.8m)", "pos": Vector3(0.0, 0.2, 0.0), "r": 2.8},
		],
	},
}
var reticle_lbl: Label
var radar_ctrl: Control
var modal_root: Control
var modal_open := false
var current_modal := ""
var raw_axes_lbl: Label
var wiz_lbl: Label
var glb_dialog: FileDialog

var gfx_panel: Node

func _save_gfx_key(key: String, value: Variant) -> void:
	if gfx_panel != null and gfx_panel.has_method("save_setting"):
		gfx_panel.save_setting(key, value)

func _toggle_fullscreen_saved() -> void:
	var wm := DisplayServer.window_get_mode()
	var to_full := (wm != DisplayServer.WINDOW_MODE_FULLSCREEN)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if to_full else DisplayServer.WINDOW_MODE_WINDOWED)
	_save_gfx_key("window", "full" if to_full else "1280x720")

func _ready() -> void:
	sim_mgr.bind_subsystems(flight_phys, sensors, dmg_sys)
	flight_log = sim_mgr.recorder.samples
	input_rc.load_cfg()
	Input.joy_connection_changed.connect(_on_joy_changed)
	_setup_env_and_cam()
	world = WorldBuilder.build(self)
	add_child(wp_group)
	add_child(pin_group)
	add_child(gate_group)
	_setup_fx()
	_build_hud()
	_load_custom_scenarios()
	if not ("--bench" in OS.get_cmdline_user_args()):
		rc_plus_bridge.start()
		_setup_rc_stream_viewport()
		rc_bridge_rx.load_cfg()
		rc_bridge_rx.start(5005)
		var scan_res := input_rc.scan_connected_devices()
		if str(scan_res.get("status", "none")) != "none":
			_handle_controller_attach_result(scan_res)
	var launch_prefs := FlightScreenUI.load_last_prefs()
	if str(launch_prefs["pilot"]) != "":
		Database.select_or_create_pilot(str(launch_prefs["pilot"]))
	var start_drone := str(launch_prefs["drone"])
	if not DroneData.SPECS.has(start_drone):
		start_drone = "mavic3t"
	_load_drone(start_drone)
	_apply_tod("day")
	if "--bench" in OS.get_cmdline_user_args():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		_close_modal()
		for uarg in OS.get_cmdline_user_args():
			if uarg.begins_with("--cap="):
				bench_cap_dir = uarg.substr(6)
			elif uarg.begins_with("--cap-prefix="):
				bench_cap_prefix = uarg.substr(13)
		_apply_quality("low")
		_reset_drone("solar")
		bench_active = true
	else:
		var gcfg := ConfigFile.new()
		var has_gcfg := (gcfg.load("user://graphics_panel.cfg") == OK)
		if not DisplayServer.get_name().contains("headless") and not (has_gcfg and gcfg.has_section_key("gfx", "window")):
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		if not (has_gcfg and gcfg.has_section_key("gfx", "quality")):
			_apply_quality("med")
		_set_rc_frame_mode(true)
		view_mode = "fpv"
		_close_modal()
	I18n.lang_changed.connect(func(_l): _rebuild_hud_texts())
	Database.pilot_changed.connect(func(_p):
		SchoolUI.reset_transient_state()
		if pilot_btn != null:
			pilot_btn.text = _pilot_btn_text()
	)
	gfx_panel = preload("res://scripts/graphics_panel.gd").new(self)
	add_child(gfx_panel)
func _quit_app() -> void:
	rc_bridge_rx.stop()
	rc_stream_server.stop()
	rc_plus_bridge.stop()
	Database.save_db()
	FlightScreenUI.save_last_prefs(Database.active_pilot, drone_id, DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	get_tree().quit(0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		input_rc.virtual_stick = {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}
		last_sticks = {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		rc_bridge_rx.stop()
		rc_stream_server.stop()
		rc_plus_bridge.stop()
		Database.save_db()
		FlightScreenUI.save_last_prefs(Database.active_pilot, drone_id, DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)

func _exit_tree() -> void:
	rc_bridge_rx.stop()
	rc_stream_server.stop()
	rc_plus_bridge.stop()

func _pilot_btn_text() -> String:
	return I18n.t("pilot_lbl") + ": " + (Database.active_pilot if Database.active_pilot != "" else I18n.t("choose_pilot"))

func _setup_env_and_cam() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = PhysicalSkyMaterial.new()
	sky_mat.rayleigh_coefficient = 2.1
	sky_mat.rayleigh_color = Color(0.28, 0.54, 0.90)
	sky_mat.mie_coefficient = 0.006
	sky_mat.mie_eccentricity = 0.82
	sky_mat.mie_color = Color(0.78, 0.88, 0.98)
	sky_mat.turbidity = 3.2
	sky_mat.sun_disk_scale = 1.4
	sky_mat.ground_color = Color(0.18, 0.24, 0.16)
	sky_mat.energy_multiplier = 1.15
	sky.sky_material = sky_mat
	vol_sky_mat = WorldFx.make_volumetric_sky_mat()
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.78
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08 * exposure_scale
	env.tonemap_white = 6.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.10
	env.adjustment_saturation = 1.16
	env.fog_enabled = true
	env.fog_density = 0.00095
	env.fog_aerial_perspective = 0.72
	env.fog_light_color = Color(0.72, 0.83, 0.93)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var world_env_node := WorldEnvironment.new()
	world_env_node.environment = env
	add_child(world_env_node)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 38, 0)
	sun.light_energy = 1.68
	sun.light_angular_distance = 1.25
	sun.shadow_enabled = true
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 1.0
	sun.shadow_blur = 1.8
	sun.directional_shadow_max_distance = 220.0
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.light_volumetric_fog_energy = 1.85
	add_child(sun)

	# Cool fill/rim directional light (no shadows, makes dark Matrice hulls pop!)
	rim_light = DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(-28, -145, 0)
	rim_light.light_color = Color(0.58, 0.77, 0.99)
	rim_light.light_energy = 0.44
	rim_light.shadow_enabled = false
	add_child(rim_light)

	cam = Camera3D.new()
	cam.current = true
	cam.far = 1150.0
	cam_attrs = CameraAttributesPractical.new()
	cam_attrs.auto_exposure_enabled = cam_auto_exp
	cam_attrs.auto_exposure_speed = 2.4
	cam_attrs.auto_exposure_scale = 0.42
	cam_attrs.auto_exposure_min_sensitivity = 60.0
	cam_attrs.auto_exposure_max_sensitivity = 800.0
	cam.attributes = cam_attrs
	motion_blur_fx = MotionBlurCompositorScript.new()
	var comp := Compositor.new()
	comp.compositor_effects = [motion_blur_fx]
	cam.compositor = comp
	add_child(cam)

	refl_vp = SubViewport.new()
	refl_vp.size = Vector2i(256, 144)
	refl_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	refl_vp.own_world_3d = false
	refl_cam = Camera3D.new()
	refl_cam.cull_mask = 0xFFFFB
	refl_cam.far = 700.0
	refl_vp.add_child(refl_cam)
	add_child(refl_vp)

func _setup_fx() -> void:
	# LRF Beam & target dot
	lrf_beam = MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(0.05, 0.05, 1.0)
	lrf_beam.mesh = bm
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.22, 0.74, 0.97)
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lrf_beam.material_override = lmat
	lrf_beam.visible = false
	add_child(lrf_beam)

	lrf_dot = MeshInstance3D.new()
	var dm := SphereMesh.new(); dm.radius = 0.32; dm.height = 0.64
	lrf_dot.mesh = dm
	lrf_dot.material_override = lmat
	lrf_dot.visible = false
	add_child(lrf_dot)

	# LiDAR L2 MultiMesh Point Cloud
	lidar_mm = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var pmesh := BoxMesh.new(); pmesh.size = Vector3(0.42, 0.42, 0.42)
	var pmat := StandardMaterial3D.new()
	pmat.vertex_color_use_as_albedo = true
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmesh.material = pmat
	mm.mesh = pmesh
	mm.instance_count = lidar_max
	mm.visible_instance_count = 0
	lidar_mm.multimesh = mm
	lidar_mm.visible = false
	add_child(lidar_mm)

	# Rain streaks MultiMesh
	rain_mm = MultiMeshInstance3D.new()
	var rmm := MultiMesh.new()
	rmm.transform_format = MultiMesh.TRANSFORM_3D
	var rm := BoxMesh.new(); rm.size = Vector3(0.04, 1.4, 0.04)
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.80, 0.85, 0.92, 0.45)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.material = rmat
	rmm.mesh = rm
	rmm.instance_count = 350
	for i in range(350):
		rain_pts.append(Vector3(randf_range(-35, 35), randf_range(0, 38), randf_range(-35, 35)))
	rain_mm.multimesh = rmm
	rain_mm.visible = false
	add_child(rain_mm)

	# Snow MultiMesh (drifts with wind)
	snow_mm = MultiMeshInstance3D.new()
	var smm := MultiMesh.new()
	smm.transform_format = MultiMesh.TRANSFORM_3D
	var s_mesh := SphereMesh.new(); s_mesh.radius = 0.055; s_mesh.height = 0.11; s_mesh.radial_segments = 5; s_mesh.rings = 3
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.95, 0.97, 1.0, 0.85)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s_mesh.material = smat
	smm.mesh = s_mesh; smm.instance_count = 320
	snow_mm.multimesh = smm; snow_mm.visible = false
	add_child(snow_mm)

	# Rotor downwash dust particles (MultiMesh near ground)
	dust_mm = MultiMeshInstance3D.new()
	var dmm := MultiMesh.new()
	dmm.transform_format = MultiMesh.TRANSFORM_3D
	var dm_sh := SphereMesh.new(); dm_sh.radius = 0.24; dm_sh.height = 0.16; dm_sh.radial_segments = 6; dm_sh.rings = 3
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = Color(0.68, 0.62, 0.52, 0.34)
	dmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm_sh.material = dmat
	dmm.mesh = dm_sh
	dmm.instance_count = 48
	for di in range(48):
		dust_phases.append(float(di) / 48.0)
	dust_mm.multimesh = dmm
	dust_mm.visible = false
	add_child(dust_mm)

	replay_ribbon = MeshInstance3D.new()
	var rb_mat := StandardMaterial3D.new()
	rb_mat.vertex_color_use_as_albedo = true
	rb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	replay_ribbon.material_override = rb_mat
	replay_ribbon.visible = false
	add_child(replay_ribbon)

	# Glowing 3D Waypoint Path Ribbon (connects all waypoints in the sky)
	route_line = MeshInstance3D.new()
	var rt_mat := StandardMaterial3D.new()
	rt_mat.vertex_color_use_as_albedo = true
	rt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	route_line.material_override = rt_mat
	route_line.visible = false
	add_child(route_line)

	# Live 3D Camera Ground Swath Footprint (mapping projection in Chase/Orbit)
	footprint_line = MeshInstance3D.new()
	var fp_mat := StandardMaterial3D.new()
	fp_mat.albedo_color = Color(0.16, 0.88, 0.44, 0.90)
	fp_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	footprint_line.material_override = fp_mat
	footprint_line.visible = false
	add_child(footprint_line)

func _build_hud() -> void:
	canvas_layer = CanvasLayer.new()
	add_child(canvas_layer)

	cam_fx_overlay = ColorRect.new()
	cam_fx_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	cam_fx_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fx_sh := Shader.new()
	fx_sh.code = """shader_type canvas_item;
uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform float rain_drops = 0.0;
uniform float rf_noise = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 disp = vec2(0.0);
	float drop_hi = 0.0;
	if (rain_drops > 0.01) {
		for (int i = 0; i < 2; i++) {
			float sc = (i == 0) ? 10.0 : 18.0;
			vec2 gv = uv * sc + vec2(0.0, -TIME * (0.18 + float(i) * 0.12));
			vec2 id = floor(gv);
			vec2 f = fract(gv) - 0.5;
			float h = hash21(id + float(i) * 19.3);
			if (h > 0.62) {
				vec2 offs = (vec2(hash21(id * 1.7), hash21(id * 2.3)) - 0.5) * 0.42;
				vec2 d = f - offs;
				float r = length(d);
				float rad = 0.14 + (h - 0.62) * 0.18;
				if (r < rad) {
					float m = 1.0 - smoothstep(rad * 0.55, rad, r);
					disp += d * m * 0.045 * rain_drops;
					drop_hi += smoothstep(rad * 0.72, rad, r) * m * 0.16 * rain_drops;
				}
			}
		}
	}
	if (rf_noise > 0.01) {
		float line_jit = (hash21(vec2(floor(uv.y * 220.0), floor(TIME * 24.0))) - 0.5) * 0.008 * rf_noise;
		disp.x += line_jit;
	}
	vec3 col = textureLod(SCREEN_TEXTURE, clamp(uv + disp, vec2(0.001), vec2(0.999)), 0.0).rgb;
	col += vec3(0.85, 0.92, 1.0) * drop_hi;
	if (rf_noise > 0.01) {
		float grain = (hash21(uv * 480.0 + TIME * 60.0) - 0.5) * 0.22 * rf_noise;
		float vig = smoothstep(0.45, 0.98, length(uv - 0.5) * 1.35) * 0.35 * rf_noise;
		col = col * (1.0 - vig) + grain;
	}
	COLOR = vec4(col, 1.0);
}"""
	cam_fx_mat = ShaderMaterial.new()
	cam_fx_mat.shader = fx_sh
	cam_fx_overlay.material = cam_fx_mat
	cam_fx_overlay.visible = false
	canvas_layer.add_child(cam_fx_overlay)

	var theme := PilotHud.make_theme()

	# --- 1. TOP TELEMETRY BAR (DJI Pilot 2 Glass Strip + Scrolling Compass) ---
	var top_bar := PanelContainer.new()
	top_bar_node = top_bar
	top_bar.theme = theme
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_bottom = 48.0
	top_bar.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.03, 0.05, 0.08, 0.90), Color(0.26, 0.44, 0.64, 0.42), 0, 1, 8, 4))
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 5)
	th.alignment = BoxContainer.ALIGNMENT_CENTER
	top_bar.add_child(th)
	canvas_layer.add_child(top_bar)

	btn_menu_hud = PilotHud.style_btn(_mk_btn("☰ " + I18n.t("menu"), func(): _show_modal("menu")), "cyan", 10)
	th.add_child(btn_menu_hud)
	var pd := PilotHud.make_pill("MAVIC 3T", Color(0.08, 0.14, 0.22, 0.92), Color(0.95, 0.98, 1.0), Color(0.32, 0.56, 0.78, 0.55), 10)
	pill_drone = pd["label"]; th.add_child(pd["panel"])
	pill_mode = PilotHud.style_btn(_mk_btn("N-MODE", func(): _cycle_mode()), "default", 9)
	pill_mode.add_theme_stylebox_override("normal", PilotHud.style_box(Color(0.08, 0.12, 0.18, 0.86), Color(0.86, 0.56, 0.18, 0.55), 5, 1, 6, 2))
	pill_mode.add_theme_color_override("font_color", Color(0.95, 0.78, 0.45))
	th.add_child(pill_mode)
	var ps := PilotHud.make_pill("READY", Color(0.07, 0.12, 0.14, 0.82), Color(0.55, 0.88, 0.68), Color(0.24, 0.62, 0.42, 0.45), 9)
	pill_state = ps["label"]; th.add_child(ps["panel"])
	var pr := PilotHud.make_pill("● REC", Color(0.42, 0.07, 0.08, 0.95), Color(1.0, 0.45, 0.45), Color(0.96, 0.26, 0.26, 0.85), 10)
	pill_rec_panel = pr["panel"]; pill_rec_lbl = pr["label"]; pill_rec_panel.visible = false
	th.add_child(pill_rec_panel)

	var sp_l := Control.new(); sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; th.add_child(sp_l)
	compass_ctrl = Control.new(); compass_ctrl.custom_minimum_size = Vector2(148, 28)
	compass_ctrl.draw.connect(func(): PilotHud.draw_compass(compass_ctrl, fmod(rad_to_deg(-yaw) + 360.0, 360.0)))
	th.add_child(compass_ctrl)
	var sp_r := Control.new(); sp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL; th.add_child(sp_r)

	var pg := PilotHud.make_pill("● 24 RTK", Color(0.05, 0.12, 0.18, 0.90), Color(0.36, 0.92, 0.62), Color(0.22, 0.68, 0.52, 0.55), 10)
	pill_gps = pg["label"]; th.add_child(pg["panel"])
	var pw := PilotHud.make_pill("2.5m/s", Color(0.05, 0.10, 0.16, 0.90), Color(0.75, 0.88, 1.0), Color(0.28, 0.46, 0.66, 0.45), 10)
	pill_wind = pw["label"]; th.add_child(pw["panel"])
	var pb := PilotHud.make_pill("100% 17.4V", Color(0.05, 0.16, 0.12, 0.90), Color(0.45, 0.95, 0.65), Color(0.22, 0.72, 0.44, 0.55), 10)
	pill_batt = pb["label"]; th.add_child(pb["panel"])
	var psig := PilotHud.make_pill("SIG 100%", Color(0.05, 0.10, 0.16, 0.90), Color(0.45, 0.82, 1.0), Color(0.22, 0.62, 0.85, 0.50), 10)
	pill_sig = psig["label"]; th.add_child(psig["panel"])
	var pfps := PilotHud.make_pill("-- FPS", Color(0.05, 0.08, 0.12, 0.88), Color(0.82, 0.88, 0.96), Color(0.28, 0.42, 0.58, 0.40), 10)
	pill_fps = pfps["label"]; th.add_child(pfps["panel"])
	top_info_lbl = pill_fps # kept referenced for backward compatibility

	for l in ["en", "fr", "ar"]:
		var lc: String = l
		var lb := PilotHud.style_btn(_mk_btn(l.to_upper(), func(): I18n.set_lang(lc)), "cyan" if I18n.current_lang == l else "default", 9)
		lang_btns[l] = lb
		th.add_child(lb)
	I18n.lang_changed.connect(_apply_i18n_ui)
	pilot_btn = PilotHud.style_btn(_mk_btn(_pilot_btn_text(), func(): _show_modal("pilots")), "default", 9)
	th.add_child(pilot_btn)
	btn_inst_hud = PilotHud.style_btn(_mk_btn(I18n.t("instructor"), func(): _show_modal("instructor")), "amber", 9)
	th.add_child(btn_inst_hud)
	th.add_child(PilotHud.style_btn(_mk_btn("RC", func(): _cycle_rc_display_mode()), "default", 9))
	th.add_child(PilotHud.style_btn(_mk_btn("⚙", func(): _show_modal("cal")), "default", 10))
	btn_sec_hud = PilotHud.style_btn(_mk_btn(I18n.t("second_scr"), func(): _toggle_second_screen()), "default", 9)
	th.add_child(btn_sec_hud)
	btn_vr_hud = PilotHud.style_btn(_mk_btn(I18n.t("vr"), func(): _toggle_vr_mode()), "default", 9)
	th.add_child(btn_vr_hud)
	th.add_child(PilotHud.style_btn(_mk_btn("🔊", func(): AudioFx.set_enabled(not AudioFx.enabled)), "default", 10))
	var b_quit_top := PilotHud.style_btn(_mk_btn("⏻", func(): _quit_app()), "red", 10)
	b_quit_top.tooltip_text = I18n.t("quit_tip")
	th.add_child(b_quit_top)

	# --- 2. RIGHT CATEGORIZED PILOT 2 DOCK (Scrollable so nothing clips at 720p) ---
	var rp := PanelContainer.new()
	right_dock_node = rp
	rp.theme = theme
	rp.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	rp.offset_left = -148.0; rp.offset_right = -6.0
	rp.offset_top = 54.0; rp.offset_bottom = -98.0
	rp.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.03, 0.05, 0.09, 0.84), Color(0.28, 0.48, 0.68, 0.36), 8, 1, 5, 5))
	var r_scr := ScrollContainer.new(); r_scr.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rp.add_child(r_scr)
	var rv := VBoxContainer.new(); rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; rv.add_theme_constant_override("separation", 3)
	r_scr.add_child(rv)
	canvas_layer.add_child(rp)

	hdr_view_lbl = PilotHud.make_section_hdr(I18n.t("view")); rv.add_child(hdr_view_lbl)
	btn_cam_view_hud = PilotHud.style_btn(_mk_btn(I18n.t("view_btn"), func(): _cycle_view())); rv.add_child(btn_cam_view_hud); hud_i18n_btns["view_btn"] = btn_cam_view_hud
	btn_rc_cycle_dock = PilotHud.style_btn(_mk_btn("RC: FRAME", func(): _cycle_rc_display_mode()), "default", 9); rv.add_child(btn_rc_cycle_dock)

	hdr_payload_lbl = PilotHud.make_section_hdr(I18n.t("payload")); rv.add_child(hdr_payload_lbl)
	var b_w := PilotHud.style_btn(_mk_btn(I18n.t("wide"), func(): _set_cam("wide"))); rv.add_child(b_w); hud_i18n_btns["wide"] = b_w
	var b_z := PilotHud.style_btn(_mk_btn(I18n.t("zoom"), func(): _set_cam("zoom"))); rv.add_child(b_z); hud_i18n_btns["zoom"] = b_z
	btn_ir_dock = PilotHud.style_btn(_mk_btn(I18n.t("thermal"), func(): _set_cam("thermal"))); rv.add_child(btn_ir_dock); hud_i18n_btns["thermal"] = btn_ir_dock
	btn_split_dock = PilotHud.style_btn(_mk_btn(I18n.t("split"), func(): _set_cam("split"))); rv.add_child(btn_split_dock); hud_i18n_btns["split"] = btn_split_dock
	btn_lrf_hud = PilotHud.style_btn(_mk_btn("L · LRF", func(): _toggle_lrf())); rv.add_child(btn_lrf_hud)
	btn_pin_hud = PilotHud.style_btn(_mk_btn("B · +PIN (0)", func(): _drop_pin())); rv.add_child(btn_pin_hud)
	btn_light_hud = PilotHud.style_btn(_mk_btn("U · LIGHT", func(): _toggle_spotlight())); rv.add_child(btn_light_hud)
	btn_lidar_hud = PilotHud.style_btn(_mk_btn("O · LiDAR", func(): _toggle_lidar())); rv.add_child(btn_lidar_hud)
	var zr := HBoxContainer.new(); zr.add_theme_constant_override("separation", 2); rv.add_child(zr)
	zr.add_child(PilotHud.style_btn(_mk_btn("−", func(): zoom = clampf(zoom * 0.78, 1.0, float(spec["max_zoom"])))))
	lbl_zoom_val = Label.new(); lbl_zoom_val.text = "1.0×"; lbl_zoom_val.size_flags_horizontal = Control.SIZE_EXPAND_FILL; lbl_zoom_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lbl_zoom_val.add_theme_font_size_override("font_size", 10)
	zr.add_child(lbl_zoom_val)
	zr.add_child(PilotHud.style_btn(_mk_btn("+", func(): zoom = clampf(zoom * 1.28, 1.0, float(spec["max_zoom"])))))

	hdr_capture_lbl = PilotHud.make_section_hdr(I18n.t("capture")); rv.add_child(hdr_capture_lbl)
	var cr := HBoxContainer.new(); cr.add_theme_constant_override("separation", 3); rv.add_child(cr)
	var b_ph := PilotHud.style_btn(_mk_btn("📷", func(): _take_snapshot())); b_ph.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cr.add_child(b_ph)
	var b_rc := PilotHud.style_btn(_mk_btn("● " + I18n.t("rec"), func(): _toggle_rec()), "red"); b_rc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cr.add_child(b_rc); hud_i18n_btns["p_rec"] = b_rc

	hdr_gimbal_lbl = PilotHud.make_section_hdr(I18n.t("gimbal")); rv.add_child(hdr_gimbal_lbl)
	var gr := HBoxContainer.new(); gr.add_theme_constant_override("separation", 2); rv.add_child(gr)
	gr.add_child(PilotHud.style_btn(_mk_btn("▲", func(): gimbal_pitch = clampf(gimbal_pitch + 8.0, -90.0, 30.0))))
	lbl_gimbal_val = Label.new(); lbl_gimbal_val.text = "-15°"; lbl_gimbal_val.size_flags_horizontal = Control.SIZE_EXPAND_FILL; lbl_gimbal_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lbl_gimbal_val.add_theme_font_size_override("font_size", 10)
	gr.add_child(lbl_gimbal_val)
	gr.add_child(PilotHud.style_btn(_mk_btn("▼", func(): gimbal_pitch = clampf(gimbal_pitch - 8.0, -90.0, 30.0))))
	var b_ctr := PilotHud.style_btn(_mk_btn(I18n.t("center"), func(): gimbal_pitch = 0.0; _show_banner(I18n.t("b_gmb0"), 1.2)), "default", 9); rv.add_child(b_ctr); hud_i18n_btns["center"] = b_ctr
	btn_gmb_mode = PilotHud.style_btn(_mk_btn(I18n.t("gmb_follow"), func():
		gimbal_mode = "fpv" if gimbal_mode == "follow" else "follow"
		btn_gmb_mode.text = I18n.t("gmb_fpv") if gimbal_mode == "fpv" else I18n.t("gmb_follow")
		AudioFx.click()
		_show_banner(I18n.t("b_gmb_mode") + gimbal_mode.to_upper(), 1.6)
	), "default", 9)
	rv.add_child(btn_gmb_mode)
	lbl_gsd_pill = Label.new(); lbl_gsd_pill.text = "GSD -- cm/px"; lbl_gsd_pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lbl_gsd_pill.add_theme_font_size_override("font_size", 9); lbl_gsd_pill.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
	rv.add_child(lbl_gsd_pill)

	hdr_flight_lbl = PilotHud.make_section_hdr(I18n.t("flight")); rv.add_child(hdr_flight_lbl)
	btn_tf_hud = PilotHud.style_btn(_mk_btn(I18n.t("tf_off"), func(): _toggle_tf())); rv.add_child(btn_tf_hud)
	btn_obs_hud = PilotHud.style_btn(_mk_btn(I18n.t("apas_on"), func(): _toggle_obs_brake())); rv.add_child(btn_obs_hud)
	btn_takeoff_hud = PilotHud.style_btn(_mk_btn("▲ " + I18n.t("takeoff") + " (T)", func(): _trigger_takeoff_land()), "green"); rv.add_child(btn_takeoff_hud)
	var b_rth := PilotHud.style_btn(_mk_btn("⌂ " + I18n.t("rth") + " (H)", func(): _trigger_rth()), "amber"); rv.add_child(b_rth); hud_i18n_btns["p_rth"] = b_rth
	var b_sv := PilotHud.style_btn(_mk_btn("▦ " + I18n.t("survey"), func(): _show_modal("survey")), "cyan"); rv.add_child(b_sv); hud_i18n_btns["p_survey"] = b_sv
	var b_mp := PilotHud.style_btn(_mk_btn("🗺 " + I18n.t("map"), func(): _show_modal("map")), "cyan"); rv.add_child(b_mp); hud_i18n_btns["p_map"] = b_mp
	btn_poi_hud = PilotHud.style_btn(_mk_btn("J · " + I18n.t("poi"), func(): _toggle_poi())); rv.add_child(btn_poi_hud)
	var b_awp := PilotHud.style_btn(_mk_btn(I18n.t("add_wp"), func(): _add_waypoint())); rv.add_child(b_awp); hud_i18n_btns["add_wp"] = b_awp
	btn_wp_run_hud = PilotHud.style_btn(_mk_btn("▶ " + I18n.t("mission") + " (0)", func(): _toggle_mission_run())); rv.add_child(btn_wp_run_hud)
	var b_lg := PilotHud.style_btn(_mk_btn("📄 " + I18n.t("logs"), func(): _show_modal("logs"))); rv.add_child(b_lg); hud_i18n_btns["p_logs"] = b_lg
	var b_cl := PilotHud.style_btn(_mk_btn(I18n.t("calib_log"), func(): _show_modal("calib_log"))); rv.add_child(b_cl); hud_i18n_btns["calib_log"] = b_cl
	var b_ed := PilotHud.style_btn(_mk_btn(I18n.t("editor"), func(): _show_modal("scenario_editor"))); rv.add_child(b_ed); hud_i18n_btns["editor"] = b_ed
	var b_pd := PilotHud.style_btn(_mk_btn(I18n.t("pid_dbg"), func(): if pid_dbg_panel != null: pid_dbg_panel.visible = not pid_dbg_panel.visible), "cyan"); rv.add_child(b_pd); hud_i18n_btns["pid_dbg"] = b_pd
	var b_ck := PilotHud.style_btn(_mk_btn("✓ " + I18n.t("check"), func(): _show_modal("check"))); rv.add_child(b_ck); hud_i18n_btns["p_check"] = b_ck
	var b_dr := PilotHud.style_btn(_mk_btn("🏆 " + I18n.t("drills"), func(): _show_modal("drills")), "amber"); rv.add_child(b_dr); hud_i18n_btns["p_drills"] = b_dr
	var b_ac := PilotHud.style_btn(_mk_btn("🎓 " + I18n.t("academy") + " (N)", func(): _show_modal("academy")), "green"); rv.add_child(b_ac); hud_i18n_btns["p_academy"] = b_ac
	btn_swap_batt_hud = PilotHud.style_btn(_mk_btn("🔋 " + I18n.t("swap_batt"), func(): _swap_battery())); btn_swap_batt_hud.visible = false; rv.add_child(btn_swap_batt_hud)
	var b_rs := PilotHud.style_btn(_mk_btn("↺ " + I18n.t("reset") + " (R)", func(): _reset_drone("helipad"))); rv.add_child(b_rs); hud_i18n_btns["p_reset"] = b_rs

	# Split-screen RGB / Thermal overlay (only active when cam_mode == "split")
	split_rect = TextureRect.new()
	split_rect.visible = false
	split_rect.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	split_rect.anchor_left = 0.5; split_rect.anchor_right = 1.0
	split_rect.anchor_top = 0.0; split_rect.anchor_bottom = 1.0
	split_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	split_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	split_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_layer.add_child(split_rect)
	split_divider = ColorRect.new()
	split_divider.visible = false; split_divider.color = Color(0.22, 0.78, 1.0, 0.92)
	split_divider.set_anchors_preset(Control.PRESET_CENTER_TOP)
	split_divider.anchor_bottom = 1.0; split_divider.offset_left = -1; split_divider.offset_right = 1
	split_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_layer.add_child(split_divider)
	split_lbl_l = Label.new(); split_lbl_l.visible = false; split_lbl_l.text = I18n.t("split_rgb")
	split_lbl_l.position = Vector2(16, 56); split_lbl_l.add_theme_font_size_override("font_size", 10)
	split_lbl_l.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0)); canvas_layer.add_child(split_lbl_l)
	split_lbl_r = Label.new(); split_lbl_r.visible = false; split_lbl_r.text = I18n.t("split_ir")
	split_lbl_r.set_anchors_preset(Control.PRESET_CENTER_TOP); split_lbl_r.offset_left = 12; split_lbl_r.offset_top = 56
	split_lbl_r.add_theme_font_size_override("font_size", 10); split_lbl_r.add_theme_color_override("font_color", Color(0.99, 0.72, 0.24))
	canvas_layer.add_child(split_lbl_r)

	# Auto-hotspot bounding boxes overlay (thermal & split)
	hotspot_layer = Control.new()
	hotspot_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	hotspot_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hotspot_layer.draw.connect(_draw_hotspot_boxes)
	canvas_layer.add_child(hotspot_layer)

	# Enterprise FPV Pitch Ladder + Home Bearing Arrow + Remaining Flight Time + NFZ Alert
	fpv_overlay = Control.new()
	fpv_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	fpv_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fpv_overlay.draw.connect(func():
		var h_rel: float = FlightPlan.home_rel_bearing_deg(pos, yaw)
		var h_dist: float = Vector2(pos.x, pos.z).length()
		var rem_s: float = FlightPlan.remaining_flight_sec(battery_pct, spec, current_a)
		var nfz_d: float = 999.0
		if world.has("nfz_pos"):
			var np: Vector2 = world["nfz_pos"]
			nfz_d = maxf(0.0, Vector2(pos.x - np.x, pos.z - np.y).length() - float(world.get("nfz_r", 16.0)))
		PilotHud.draw_fpv_overlay(fpv_overlay, pitch, roll, h_rel, h_dist, FlightPlan.fmt_mmss(rem_s), nfz_d, view_mode == "fpv", I18n.t("home_lbl"), I18n.t("est_lbl"), I18n.t("nfz_warn"))
	)
	canvas_layer.add_child(fpv_overlay)

	# Live PID & M1–M4 Motor Debug Panel (toggle w/ F3 or "PID DBG" button)
	pid_dbg_panel = PanelContainer.new()
	pid_dbg_panel.visible = false
	pid_dbg_panel.position = Vector2(12, 96)
	pid_dbg_panel.custom_minimum_size = Vector2(290, 224)
	pid_dbg_panel.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.02, 0.04, 0.08, 0.90), Color(0.22, 0.74, 0.97, 0.65), 8, 1, 8, 6))
	pid_dbg_ctrl = Control.new()
	pid_dbg_ctrl.custom_minimum_size = Vector2(274, 212)
	pid_dbg_ctrl.draw.connect(_draw_pid_debug)
	pid_dbg_panel.add_child(pid_dbg_ctrl)
	canvas_layer.add_child(pid_dbg_panel)

	# Shutter flash white overlay on photo capture
	shutter_flash = ColorRect.new()
	shutter_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	shutter_flash.color = Color(1.0, 1.0, 1.0, 0.0)
	shutter_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_layer.add_child(shutter_flash)

	# --- 3. OBSTACLE INDICATORS (F--, B--, L--, R--), RETICLE & THERMAL LEGEND ---
	obs_arcs_ctrl = Control.new()
	obs_arcs_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	obs_arcs_ctrl.offset_left = 124.0; obs_arcs_ctrl.offset_right = -270.0
	obs_arcs_ctrl.offset_top = 98.0; obs_arcs_ctrl.offset_bottom = -150.0
	obs_arcs_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	obs_arcs_ctrl.draw.connect(func(): PilotHud.draw_obs_arcs(obs_arcs_ctrl, obs))
	canvas_layer.add_child(obs_arcs_ctrl)

	reticle_lbl = Label.new()
	reticle_lbl.set_anchors_preset(Control.PRESET_CENTER)
	reticle_lbl.offset_left = -100; reticle_lbl.offset_right = 100
	reticle_lbl.offset_top = -14; reticle_lbl.offset_bottom = 34
	reticle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	reticle_lbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0, 0.88))
	reticle_lbl.text = "+"
	canvas_layer.add_child(reticle_lbl)

	thermal_panel = PanelContainer.new()
	thermal_panel.theme = theme
	thermal_panel.visible = false
	thermal_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	thermal_panel.offset_left = -224.0; thermal_panel.offset_right = -154.0
	thermal_panel.offset_top = -155.0; thermal_panel.offset_bottom = 155.0
	var tv := VBoxContainer.new(); tv.alignment = BoxContainer.ALIGNMENT_CENTER; tv.add_theme_constant_override("separation", 3)
	thermal_panel.add_child(tv)
	var th_hi := Label.new(); th_hi.text = "120°C"; th_hi.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; th_hi.add_theme_font_size_override("font_size", 9); tv.add_child(th_hi)
	thermal_grad_ctrl = Control.new(); thermal_grad_ctrl.custom_minimum_size = Vector2(22, 110); thermal_grad_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	thermal_grad_ctrl.draw.connect(func(): PilotHud.draw_thermal_bar(thermal_grad_ctrl, palette))
	tv.add_child(thermal_grad_ctrl)
	var th_lo := Label.new(); th_lo.text = "0°C"; th_lo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; th_lo.add_theme_font_size_override("font_size", 9); tv.add_child(th_lo)
	thermal_pal_btn = PilotHud.style_btn(_mk_btn("IRON", func(): _cycle_palette()), "orange", 8)
	tv.add_child(thermal_pal_btn)
	var iso_l := Label.new(); iso_l.text = "ISO %d°" % int(iso_temp); iso_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; iso_l.add_theme_font_size_override("font_size", 8); tv.add_child(iso_l)
	var iso_s := HSlider.new(); iso_s.min_value = 25; iso_s.max_value = 130; iso_s.step = 5; iso_s.value = iso_temp
	iso_s.value_changed.connect(func(v: float): iso_temp = v; iso_l.text = "ISO %d°" % int(v))
	tv.add_child(iso_s)
	var em_l := Label.new(); em_l.text = "ε %.2f" % emissivity; em_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; em_l.add_theme_font_size_override("font_size", 8); tv.add_child(em_l)
	var em_s := HSlider.new(); em_s.min_value = 0.50; em_s.max_value = 1.00; em_s.step = 0.01; em_s.value = emissivity
	em_s.value_changed.connect(func(v: float): emissivity = v; em_l.text = "ε %.2f" % v; if cam_mode in ["thermal", "split"]: WorldBuilder.apply_thermal(world, true, palette, emissivity))
	tv.add_child(em_s)
	thermal_stats_lbl = Label.new(); thermal_stats_lbl.text = "MIN -- MAX --"; thermal_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; thermal_stats_lbl.add_theme_font_size_override("font_size", 7); tv.add_child(thermal_stats_lbl)
	canvas_layer.add_child(thermal_panel)

	# Survey Progress Bar Overlay
	survey_prog_panel = PanelContainer.new(); survey_prog_panel.visible = false; survey_prog_panel.theme = theme
	survey_prog_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	survey_prog_panel.offset_left = -160; survey_prog_panel.offset_right = 160; survey_prog_panel.offset_top = 104; survey_prog_panel.offset_bottom = 134
	var sp_h := HBoxContainer.new(); sp_h.add_theme_constant_override("separation", 8); survey_prog_panel.add_child(sp_h)
	survey_prog_lbl = Label.new(); survey_prog_lbl.text = "SURVEY 0/0"; survey_prog_lbl.add_theme_font_size_override("font_size", 10); sp_h.add_child(survey_prog_lbl)
	survey_prog_bar = ProgressBar.new(); survey_prog_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL; survey_prog_bar.show_percentage = false; sp_h.add_child(survey_prog_bar)
	canvas_layer.add_child(survey_prog_panel)

	# Interactive Replay Scrubber Bar (visible while replaying a flight)
	replay_bar = PanelContainer.new(); replay_bar.visible = false; replay_bar.theme = theme
	replay_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	replay_bar.offset_left = -220; replay_bar.offset_right = 220; replay_bar.offset_top = 104; replay_bar.offset_bottom = 140
	var rb_h := HBoxContainer.new(); rb_h.add_theme_constant_override("separation", 6); replay_bar.add_child(rb_h)
	replay_play_btn = PilotHud.style_btn(_mk_btn("II", func():
		replay_playing = not replay_playing
		replay_play_btn.text = "II" if replay_playing else "▶"
	), "cyan", 10)
	rb_h.add_child(replay_play_btn)
	replay_scrub = HSlider.new(); replay_scrub.size_flags_horizontal = Control.SIZE_EXPAND_FILL; replay_scrub.min_value = 0; replay_scrub.max_value = 100
	replay_scrub.value_changed.connect(func(v: float):
		if replay_active and flight_log.size() > 0:
			replay_idx = clampi(int(v), 0, flight_log.size() - 1)
	)
	rb_h.add_child(replay_scrub)
	replay_time_lbl = Label.new(); replay_time_lbl.text = "0.0s"; replay_time_lbl.add_theme_font_size_override("font_size", 10); rb_h.add_child(replay_time_lbl)
	rb_h.add_child(PilotHud.style_btn(_mk_btn("✕", func():
		replay_active = false; replay_playing = false; replay_bar.visible = false; replay_ribbon.visible = false
	), "red", 10))
	canvas_layer.add_child(replay_bar)

	# Status banner, Mission HUD & Coaching strip
	banner_lbl = Label.new()
	banner_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	banner_lbl.offset_top = 52; banner_lbl.offset_bottom = 78
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.25))
	banner_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	banner_lbl.add_theme_constant_override("shadow_offset_x", 0)
	banner_lbl.add_theme_constant_override("shadow_offset_y", 1)
	banner_lbl.add_theme_constant_override("shadow_outline_size", 4)
	canvas_layer.add_child(banner_lbl)

	mission_panel = PanelContainer.new()
	mission_panel.visible = false
	mission_panel.position = Vector2(12, 92)
	mission_panel.custom_minimum_size = Vector2(276, 0)
	mission_panel.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.11, 0.14, 0.19, 0.92), Color(0.92, 0.63, 0.10, 0.92), 8, 1, 12, 9))
	var m_vb := VBoxContainer.new()
	m_vb.add_theme_constant_override("separation", 6)
	var m_hdr := HBoxContainer.new()
	m_hdr.add_theme_constant_override("separation", 12)
	var m_bold_font := SystemFont.new()
	m_bold_font.font_weight = 700
	mission_title_lbl = Label.new()
	mission_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mission_title_lbl.add_theme_font_override("font", m_bold_font)
	mission_title_lbl.add_theme_font_size_override("font_size", 11)
	mission_title_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.24))
	m_hdr.add_child(mission_title_lbl)
	mission_timer_lbl = Label.new()
	mission_timer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mission_timer_lbl.add_theme_font_override("font", m_bold_font)
	mission_timer_lbl.add_theme_font_size_override("font_size", 11)
	mission_timer_lbl.add_theme_color_override("font_color", Color(0.98, 0.82, 0.24))
	m_hdr.add_child(mission_timer_lbl)
	m_vb.add_child(m_hdr)
	mission_objs_box = VBoxContainer.new()
	mission_objs_box.add_theme_constant_override("separation", 4)
	m_vb.add_child(mission_objs_box)
	var m_sp := Control.new()
	m_sp.custom_minimum_size = Vector2(0, 1)
	m_vb.add_child(m_sp)
	mission_exit_btn = Button.new()
	mission_exit_btn.text = I18n.t("exit")
	mission_exit_btn.custom_minimum_size = Vector2(0, 26)
	mission_exit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mission_exit_btn.add_theme_font_override("font", m_bold_font)
	mission_exit_btn.add_theme_font_size_override("font_size", 11)
	mission_exit_btn.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	mission_exit_btn.add_theme_stylebox_override("normal", PilotHud.style_box(Color(0.06, 0.09, 0.14, 0.96), Color(0.22, 0.29, 0.39, 0.85), 5, 1, 8, 4))
	mission_exit_btn.add_theme_stylebox_override("hover", PilotHud.style_box(Color(0.20, 0.10, 0.12, 0.96), Color(0.95, 0.38, 0.38, 0.90), 5, 1, 8, 4))
	mission_exit_btn.add_theme_stylebox_override("pressed", PilotHud.style_box(Color(0.32, 0.12, 0.14, 0.98), Color(1.0, 0.45, 0.45, 1.0), 5, 1, 8, 4))
	mission_exit_btn.pressed.connect(_exit_active_challenge)
	m_vb.add_child(mission_exit_btn)
	mission_panel.add_child(m_vb)
	canvas_layer.add_child(mission_panel)

	coach_lbl = Label.new()
	coach_lbl.set_anchors_preset(Control.PRESET_TOP_WIDE)
	coach_lbl.offset_top = 78; coach_lbl.offset_bottom = 102
	coach_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coach_lbl.add_theme_color_override("font_color", Color(0.49, 0.83, 0.99))
	coach_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.88))
	coach_lbl.add_theme_constant_override("shadow_offset_x", 0)
	coach_lbl.add_theme_constant_override("shadow_offset_y", 1)
	coach_lbl.add_theme_constant_override("shadow_outline_size", 4)
	canvas_layer.add_child(coach_lbl)

	# --- 4. BOTTOM TELEMETRY DECK (Radar + 6 Glass Cards + Live PFD Horizon + Motors) ---
	var bot_bar := PanelContainer.new()
	bot_bar_node = bot_bar
	bot_bar.theme = theme
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.offset_top = -94.0; bot_bar.offset_bottom = -2.0
	bot_bar.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	var bh := HBoxContainer.new(); bh.add_theme_constant_override("separation", 10); bh.alignment = BoxContainer.ALIGNMENT_CENTER
	bot_bar.add_child(bh)
	canvas_layer.add_child(bot_bar)

	radar_ctrl = Control.new()
	radar_ctrl.custom_minimum_size = Vector2(96, 118)
	radar_ctrl.draw.connect(_draw_radar)
	bh.add_child(radar_ctrl)

	var mid_deck := VBoxContainer.new(); mid_deck.size_flags_horizontal = Control.SIZE_EXPAND_FILL; mid_deck.alignment = BoxContainer.ALIGNMENT_CENTER; mid_deck.add_theme_constant_override("separation", 3)
	mid_deck_node = mid_deck
	bh.add_child(mid_deck)
	dock_spacer_node = Control.new()
	dock_spacer_node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dock_spacer_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dock_spacer_node.visible = false
	bh.add_child(dock_spacer_node)
	var card_row := HBoxContainer.new(); card_row.alignment = BoxContainer.ALIGNMENT_CENTER; card_row.add_theme_constant_override("separation", 6)
	mid_deck.add_child(card_row)
	card_lbls.clear()
	for ci in [
		["alt_lbl", "0.0 m", 80.0],
		["dist_lbl", "0.0 m", 84.0],
		["hspd_lbl", "0.0 m/s", 78.0],
		["vspd_lbl", "0.0 m/s", 78.0],
		["hdg_lbl", "000°", 68.0],
		["gps_lbl", "48.85661, 2.35222", 148.0],
	]:
		var cc_t := PilotHud.make_telem_card(I18n.t(ci[0]), ci[1], float(ci[2]))
		var pc_t: PanelContainer = cc_t["panel"]
		var ttl_l := (pc_t.get_child(0) as VBoxContainer).get_child(0) as Label
		card_lbls.append(ttl_l)
		card_row.add_child(pc_t)
		match str(ci[0]):
			"alt_lbl": telem_alt = cc_t["val"]
			"dist_lbl": telem_dist = cc_t["val"]
			"hspd_lbl": telem_hspd = cc_t["val"]
			"vspd_lbl": telem_vspd = cc_t["val"]
			"hdg_lbl": telem_hdg = cc_t["val"]
			"gps_lbl":
				telem_gps = cc_t["val"]
				telem_gps.add_theme_font_size_override("font_size", 11)

	hints_lbl = Label.new()
	hints_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hints_lbl.clip_text = true
	hints_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hints_lbl.add_theme_font_size_override("font_size", 8)
	hints_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96))
	hints_lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	hints_lbl.add_theme_constant_override("shadow_outline_size", 3)
	hints_lbl.text = I18n.t("hints_bar")
	mid_deck.add_child(hints_lbl)

	horizon_ctrl = Control.new()
	horizon_ctrl.custom_minimum_size = Vector2(78, 78)
	horizon_ctrl.draw.connect(func(): PilotHud.draw_horizon(horizon_ctrl, pitch, roll))
	bh.add_child(horizon_ctrl)

	var mpanel := PanelContainer.new()
	motors_panel_node = mpanel
	mpanel.custom_minimum_size = Vector2(188, 74)
	mpanel.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.04, 0.07, 0.12, 0.86), Color(0.28, 0.48, 0.68, 0.36), 6, 1, 7, 4))
	motors_lbl = Label.new()
	motors_lbl.add_theme_font_size_override("font_size", 9)
	motors_lbl.text = "JOLT 240Hz · M1-M4 OK"
	mpanel.add_child(motors_lbl)
	bh.add_child(mpanel)

	# Compact dual live stick-dot monitor matching RC: FRAME reference screenshot
	stick_dots_panel = PanelContainer.new()
	stick_dots_panel.custom_minimum_size = Vector2(126, 74)
	stick_dots_panel.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.04, 0.07, 0.12, 0.86), Color(0.28, 0.48, 0.68, 0.42), 8, 1, 6, 4))
	var sd_v := VBoxContainer.new(); sd_v.alignment = BoxContainer.ALIGNMENT_CENTER; sd_v.add_theme_constant_override("separation", 2); stick_dots_panel.add_child(sd_v)
	stick_dots_ctrl = Control.new(); stick_dots_ctrl.custom_minimum_size = Vector2(110, 50)
	stick_dots_ctrl.draw.connect(func():
		for pair in [[Vector2(28, 25), Vector2(float(hud_sticks_cache["lx"]), -float(hud_sticks_cache["ly"]))], [Vector2(82, 25), Vector2(float(hud_sticks_cache["rx"]), -float(hud_sticks_cache["ry"]))]]:
			var cc_s: Vector2 = pair[0]
			var vv_s: Vector2 = pair[1]
			stick_dots_ctrl.draw_circle(cc_s, 20.0, Color(0.06, 0.11, 0.18))
			stick_dots_ctrl.draw_arc(cc_s, 20.0, 0, TAU, 24, Color(0.32, 0.56, 0.78, 0.72), 1.2)
			stick_dots_ctrl.draw_circle(cc_s + vv_s * 14.0, 3.0, Color(0.28, 0.82, 1.0))
	)
	sd_v.add_child(stick_dots_ctrl)
	stick_dots_lbl = Label.new(); stick_dots_lbl.text = "RC: SIM"; stick_dots_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; stick_dots_lbl.add_theme_font_size_override("font_size", 8); stick_dots_lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.88))
	sd_v.add_child(stick_dots_lbl)
	bh.add_child(stick_dots_panel)

	# Full-screen sculpted RC FRAME bezel wrapping all 4 edges (default matching reference!)
	rc_frame_ui = RcFrameOverlay.new()
	rc_frame_ui.action_triggered.connect(_on_rc_action)
	rc_frame_ui.visible = false
	canvas_layer.add_child(rc_frame_ui)

	# --- 5. INTERACTIVE ON-SCREEN DJI RC DECK (cleanly above Bottom Deck, toggle w/ K) ---
	var rc_scene := preload("res://scenes/DjiRcController.tscn")
	rc_hud = rc_scene.instantiate() as DjiRcHud
	rc_hud.action_triggered.connect(_on_rc_action)
	rc_hud.visible = false # Drawn physical RC hidden by default; only full-screen camera view is shown!
	canvas_layer.add_child(rc_hud)

	# Full-screen Flight Camera Ergonomics (Fly / Pilot 2 — original icons, no DJI logos)
	flight_ui = FlightScreenUI.new()
	flight_ui.build(canvas_layer, {
		"open_welcome": func(): welcome_step = "home"; _show_modal("welcome"),
		"cycle_mode": func(): _cycle_mode(),
		"open_sim_menu": func(): _show_modal("sim_menu"),
		"open_settings": func(): _show_modal("settings"),
		"open_cam_settings": func(): settings_tab = "camera"; _show_modal("settings"),
		"takeoff": func(): if flight_state == "grounded": _trigger_takeoff_land(),
		"land": func(): if flight_state != "grounded": _trigger_takeoff_land(),
		"rth": func(): _trigger_rth(),
		"take_photo": func(): _take_snapshot(),
		"toggle_rec": func(): _toggle_rec(),
		"cycle_zoom": func():
			var zmax := float(spec["max_zoom"])
			zoom = 2.0 if zoom < 1.8 else (4.0 if (zoom < 3.8 and zmax >= 4.0) else (8.0 if (zoom < 7.8 and zmax >= 8.0) else 1.0))
			if zoom > 1.05 and cam_mode == "wide": cam_mode = "zoom"
			elif zoom <= 1.05 and cam_mode == "zoom": cam_mode = "wide",
		"open_playback": func(): _show_modal("playback"),
		"toggle_ir": func(): _set_cam("wide" if cam_mode == "thermal" else "thermal"),
		"toggle_split": func(): _set_cam("wide" if cam_mode == "split" else "split"),
		"toggle_lrf": func(): _toggle_lrf(),
		"toggle_lidar": func(): _toggle_lidar(),
		"toggle_spot": func(): _toggle_spotlight(),
		"quit_app": func(): _quit_app(),
	})
	canvas_layer.move_child(flight_ui.root, 0)

	# Dedicated low-overhead Split-Screen Thermal SubViewport (disabled except in 4·SPLIT mode)
	if not DisplayServer.get_name().contains("headless"):
		split_vp = SubViewport.new()
		split_vp.size = Vector2i(640, 720)
		split_vp.msaa_3d = Viewport.MSAA_DISABLED
		split_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		split_cam = Camera3D.new()
		split_cam.far = 1050.0
		split_vp.add_child(split_cam)
		add_child(split_vp)
		split_rect.texture = split_vp.get_texture()

	# Modal root
	modal_root = Control.new()
	modal_root.theme = theme
	modal_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	modal_root.visible = false
	canvas_layer.add_child(modal_root)

	# Native offline GLB FileDialog
	glb_dialog = FileDialog.new()
	glb_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	glb_dialog.access = FileDialog.ACCESS_FILESYSTEM
	glb_dialog.filters = PackedStringArray(["*.glb, *.gltf ; 3D Drone Models"])
	glb_dialog.file_selected.connect(func(path: String):
		if DroneBuilder.attach_glb_file(drone_model, path, spec):
			_set_node_render_layer(drone_model["root"], 2)
			_show_banner(I18n.t("b_glb_ok") + path.get_file(), 3.0)
		else:
			_show_banner(I18n.t("b_glb_err"), 3.0)
	)
	canvas_layer.add_child(glb_dialog)

	ctrl_export_dialog = FileDialog.new()
	ctrl_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	ctrl_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	ctrl_export_dialog.filters = PackedStringArray(["*.json ; Controller Profile JSON"])
	ctrl_export_dialog.file_selected.connect(func(path: String):
		if ControllerProfile.export_profile(ctrl_export_src_path, path):
			_show_banner(I18n.t("ctrl_export_ok") + path.get_file(), 2.8)
		else:
			_show_banner(I18n.t("ctrl_export_err"), 2.8)
	)
	canvas_layer.add_child(ctrl_export_dialog)

	ctrl_import_dialog = FileDialog.new()
	ctrl_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	ctrl_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	ctrl_import_dialog.filters = PackedStringArray(["*.json ; Controller Profile JSON"])
	ctrl_import_dialog.file_selected.connect(func(path: String):
		var imp := ControllerProfile.import_profile(path)
		if not imp.is_empty():
			_show_banner(I18n.t("ctrl_import_ok") + str(imp.get("profile_name", "")), 2.8)
			if modal_open and current_modal == "cal":
				_show_modal("cal")
		else:
			_show_banner(I18n.t("ctrl_import_err"), 2.8)
	)
	canvas_layer.add_child(ctrl_import_dialog)

	csv_dialog = FileDialog.new()
	csv_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	csv_dialog.access = FileDialog.ACCESS_FILESYSTEM
	csv_dialog.filters = PackedStringArray(["*.csv, *.CSV ; DJI Flight Log CSV"])
	csv_dialog.file_selected.connect(func(path: String):
		cal_real_log = Analysis.parse_dji_csv(path)
		if cal_real_log.size() >= 2:
			var sim_src := flight_log if flight_log.size() >= 2 else Analysis.get_sample_dji_log()
			cal_result = Analysis.calibrate_from_log(cal_real_log, sim_src)
			flight_phys.drag_scale = float(cal_result["drag_scale"])
			_show_modal("calib_log")
			_show_banner(I18n.t("csv_ok") % [cal_real_log.size(), flight_phys.drag_scale], 3.2)
		else:
			_show_banner(I18n.t("csv_err"), 2.5)
	)
	canvas_layer.add_child(csv_dialog)
	_apply_i18n_ui(I18n.current_lang)

func _mk_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.pressed.connect(cb)
	return b

func _rebuild_hud_texts() -> void:
	pass

func _show_banner(txt: String, dur: float = 2.6) -> void:
	banner_lbl.text = txt
	banner_timer = dur

func _load_drone(id: String) -> void:
	if drone_rb != null:
		drone_rb.queue_free()
		drone_rb = null
	drone_id = id
	spec = DroneData.SPECS[id].duplicate(true)
	# Create real Jolt RigidBody3D with Continuous Collision Detection (CCD)
	drone_rb = RigidBody3D.new()
	drone_rb.name = "DroneRigidBody"
	drone_rb.mass = flight_phys.total_mass(spec)
	drone_rb.continuous_cd = true
	drone_rb.can_sleep = false
	drone_rb.linear_damp = 0.25
	drone_rb.angular_damp = 0.65
	drone_rb.contact_monitor = true
	drone_rb.max_contacts_reported = 6
	drone_rb.body_entered.connect(_on_drone_body_entered)
	add_child(drone_rb)
	DroneBuilder.attach_compound_colliders(drone_rb, spec)
	drone_model = DroneBuilder.build(spec)
	drone_rb.add_child(drone_model["root"])
	_set_node_render_layer(drone_model["root"], 2)
	# Keep local visual root at origin of RigidBody3D
	(drone_model["root"] as Node3D).position = Vector3.ZERO
	flight_phys.imu_sensors = sensors
	flight_phys.reset(spec)
	flight_phys.load_pid_profile(drone_id, m350_payload_id if drone_id == "m350rtk" else "")
	flight_phys.apply_body_properties(drone_rb, spec)
	motors_armed_idle = false
	dmg_sys.reset()
	sensors.reset()
	if id == "m350rtk":
		_apply_m350_payload(m350_payload_id)
	if not bool(spec["has_thermal"]) and cam_mode == "thermal":
		_set_cam("wide")
	if not bool(spec["has_lrf"]):
		lrf_on = false
	rc_hud.set_drone_capabilities(id, spec)
	_apply_dock_capability_gating()
	if flight_ui != null:
		flight_ui.apply_drone_profile(id, spec, I18n.current_lang)
	rc_hud.set_stick_mode(input_rc.mode)
	rc_hud.set_model(str(spec["rc_model"]), id, not bench_active)
	if rc_frame_ui != null:
		rc_frame_ui.set_model(str(spec["rc_model"]))
		rc_frame_ui.set_stick_mode(input_rc.mode)
	_reset_drone("helipad")

func _apply_m350_payload(pid: String) -> void:
	if not DroneData.M350_PAYLOADS.has(pid):
		return
	m350_payload_id = pid
	var pl: Dictionary = DroneData.M350_PAYLOADS[pid]
	spec["has_thermal"] = bool(pl["has_thermal"])
	spec["has_lrf"] = bool(pl["has_lrf"])
	spec["lrf_max_m"] = float(pl["lrf_max_m"])
	spec["has_lidar"] = bool(pl["has_lidar"])
	spec["max_zoom"] = float(pl["max_zoom"])
	spec["base_fov"] = float(pl["base_fov"])
	flight_phys.payload_kg = float(pl["mass_kg"])
	flight_phys.payload_name = str(pl["name"])
	flight_phys.load_pid_profile(drone_id, m350_payload_id)
	if drone_rb != null:
		flight_phys.apply_body_properties(drone_rb, spec)
	if not bool(spec["has_thermal"]) and cam_mode == "thermal":
		_set_cam("wide")
	rc_hud.set_drone_capabilities(drone_id, spec)
	_apply_dock_capability_gating()
	if flight_ui != null:
		flight_ui.apply_drone_profile(drone_id, spec, I18n.current_lang)
	_show_banner(I18n.t("b_m350_pl") % [str(pl["name"]), float(pl["mass_kg"])], 2.5)

var prev_lin_vel := Vector3.ZERO
var reset_grace_sec := 0.0

func _on_drone_body_entered(_other: Node) -> void:
	if flight_state == "grounded" or flight_state == "crashed" or reset_grace_sec > 0.0:
		return
	if course_mgr.active:
		course_mgr.register_touch(_other)
	if drone_rb == null:
		return
	var rel_spd := maxf(prev_lin_vel.length(), drone_rb.linear_velocity.length())
	if rel_spd < 0.8:
		return
	var impact_v := prev_lin_vel if prev_lin_vel.length() >= drone_rb.linear_velocity.length() else drone_rb.linear_velocity
	var local_hit := drone_rb.global_transform.basis.inverse() * impact_v.normalized() * float(spec.get("radius", 0.35))
	var res := dmg_sys.register_impact(flight_phys.total_mass(spec), rel_spd, local_hit)
	for i in range(4):
		flight_phys.motor_health[i] = dmg_sys.motor_health_for(i)
	if bool(res["crashed"]):
		_trigger_crash(Vector2(-impact_v.x, -impact_v.z).normalized())
	else:
		input_rc.rumble(0.45, 0.35, 0.14)
		_show_banner(I18n.t("b_impact") % [str(res["part"]).to_upper(), float(res["damage"]), float(res["energy_j"])], 2.2)

func _reset_drone(scenario: String) -> void:
	vel = Vector3.ZERO; pitch = 0.0; roll = 0.0
	prev_lin_vel = Vector3.ZERO
	reset_grace_sec = 0.35
	last_sticks = {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}
	crash_ang_vel = Vector3.ZERO; crash_on_ground = false
	flight_state = "grounded"; battery_pct = 100.0
	voltage_v = float(spec["cells"]) * float(spec["full_cell_v"])
	current_a = 0.0; zoom = 1.0; failsafe_done = false
	radio_lost_done = false; min_obs_seen = 99.0; exam_random_fault_done = false
	replay_active = false
	if replay_ribbon != null: replay_ribbon.visible = false
	poi_active = false; gps_failed_sim = false
	flight_phys.imu_sensors = sensors
	flight_phys.reset(spec)
	flight_phys.load_pid_profile(drone_id, m350_payload_id if drone_id == "m350rtk" else "")
	flight_phys.apply_body_properties(drone_rb, spec)
	motors_armed_idle = false
	flight_phys.ambient_temp_c = ambient_temp_c
	flight_phys.rain_active = (weather == "rain")
	if drone_id == "m350rtk" and DroneData.M350_PAYLOADS.has(m350_payload_id):
		var pl: Dictionary = DroneData.M350_PAYLOADS[m350_payload_id]
		flight_phys.payload_kg = float(pl["mass_kg"])
		flight_phys.payload_name = str(pl["name"])
	dmg_sys.reset()
	sensors.reset()
	if scenario == "solar":
		pos = Vector3(-38, 18, -22); yaw = 0.0; gimbal_pitch = -35.0; flight_state = "flying"
	elif scenario == "substation":
		pos = Vector3(42, 16, -20); yaw = 0.0; gimbal_pitch = -30.0; flight_state = "flying"
	elif scenario == "sar":
		pos = Vector3(42, 22, 62); yaw = PI; gimbal_pitch = -40.0; flight_state = "flying"
	elif scenario == "windfarm":
		pos = Vector3(-105, 38, -68); yaw = 0.0; gimbal_pitch = -10.0; flight_state = "flying"
	elif scenario == "bridge":
		pos = Vector3(0, 14, 72); yaw = PI; gimbal_pitch = -20.0; flight_state = "flying"
	elif scenario == "telecom":
		pos = Vector3(84, 28, 10); yaw = -PI * 0.5; gimbal_pitch = -10.0; flight_state = "flying"
	elif scenario == "wildfire":
		pos = Vector3(82, 20, 74); yaw = -PI * 0.75; gimbal_pitch = -25.0; flight_state = "flying"
	elif scenario == "agri":
		pos = Vector3(-105, 22, 70); yaw = PI; gimbal_pitch = -75.0; flight_state = "flying"
	elif scenario == "urban":
		pos = Vector3(-104, 24, 0); yaw = PI * 0.5; gimbal_pitch = -22.0; flight_state = "flying"
	elif scenario == "port":
		pos = Vector3(0, 22, 118); yaw = PI; gimbal_pitch = -28.0; flight_state = "flying"
	elif scenario == "quarry":
		pos = Vector3(0, 20, -120); yaw = 0.0; gimbal_pitch = -24.0; flight_state = "flying"
	elif scenario == "airfield":
		pos = Vector3(220, 26, 15); yaw = -PI * 0.5; gimbal_pitch = -18.0; flight_state = "flying"
	elif scenario == "downtown":
		pos = Vector3(-195, 42, -16); yaw = PI * 0.5; gimbal_pitch = -16.0; flight_state = "flying"
	elif scenario == "refinery":
		pos = Vector3(-195, 28, 120); yaw = PI * 0.3; gimbal_pitch = -22.0; flight_state = "flying"
	elif scenario == "logistics":
		pos = Vector3(175, 28, 205); yaw = -PI * 0.45; gimbal_pitch = -22.0; flight_state = "flying"
	elif scenario == "alpine":
		pos = Vector3(235, 32, -160); yaw = -PI * 0.8; gimbal_pitch = -20.0; flight_state = "flying"
	elif scenario == "sports":
		pos = Vector3(-135, 28, 185); yaw = PI; gimbal_pitch = -28.0; flight_state = "flying"
	else:
		pos = Vector3(0, DroneData.ground_clearance(spec), 0); yaw = 0.0; gimbal_pitch = -15.0
	if drone_rb != null:
		var reset_xf := Transform3D(Basis().rotated(Vector3.UP, yaw), pos)
		drone_rb.global_transform = reset_xf
		drone_rb.linear_velocity = Vector3.ZERO
		drone_rb.angular_velocity = Vector3.ZERO
		drone_rb.sleeping = false
		PhysicsServer3D.body_set_state(drone_rb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, reset_xf)
		PhysicsServer3D.body_set_state(drone_rb.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(drone_rb.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(drone_rb.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, false)
	_update_drone_visuals(0.0)

func _sync_motion_blur() -> void:
	if motion_blur_fx == null:
		return
	motion_blur_fx.enabled = motion_blur_user_enabled and graphics_quality != "low" and not (cam_mode in ["thermal", "split"])
	motion_blur_fx.blur_strength = 0.28 if graphics_quality == "med" else 0.48

func _apply_render_scale() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	vp.scaling_3d_scale = clampf(render_scale, 0.5, 1.0)
	vp.fsr_sharpness = 0.25
	if fsr_mode == "fsr2":
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
	elif fsr_mode == "fsr1":
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
	else:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR

func _apply_tonemap() -> void:
	if env == null:
		return
	env.tonemap_mode = Environment.TONE_MAPPER_ACES if tonemap_mode_name == "aces" else Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = _tod_base_exposure * exposure_scale
	env.tonemap_white = 6.0

func _apply_exposure(scale_val: float) -> void:
	exposure_scale = clampf(scale_val, 0.5, 2.0)
	_apply_tonemap()

func _apply_quality(q: String) -> void:
	graphics_quality = q
	_apply_tonemap()
	if env != null and env.sky != null:
		if q == "low":
			env.sky.sky_material = sky_mat
		elif vol_sky_mat != null:
			env.sky.sky_material = vol_sky_mat
			vol_sky_mat.set_shader_parameter("raymarch_steps", 8 if q == "med" else 16)
	var rprobes: Array = world.get("reflection_probes", []) if world != null else []
	var fvols: Array = world.get("fog_volumes", []) if world != null else []
	if q == "low":
		render_scale = 1.0
		fsr_mode = "off"
		RenderingServer.directional_shadow_atlas_set_size(1024, true)
		sun.shadow_enabled = true
		sun.shadow_blur = 1.0
		sun.directional_shadow_max_distance = 85.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
		env.fog_aerial_perspective = 0.45
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.ssr_enabled = false
		env.sdfgi_enabled = false
		env.volumetric_fog_enabled = false
		env.glow_enabled = false
		env.adjustment_enabled = false
		for rp in rprobes:
			if is_instance_valid(rp): (rp as ReflectionProbe).visible = false
		for fv in fvols:
			if is_instance_valid(fv): (fv as FogVolume).visible = false
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	elif q == "med":
		render_scale = 0.80
		fsr_mode = "fsr2"
		RenderingServer.directional_shadow_atlas_set_size(2048, true)
		sun.shadow_enabled = true
		sun.shadow_blur = 1.6
		sun.directional_shadow_max_distance = 220.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.22
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		env.fog_aerial_perspective = 0.68
		env.ssao_enabled = true
		env.ssao_radius = 1.15
		env.ssao_intensity = 1.25
		env.ssil_enabled = false
		env.ssr_enabled = false
		env.sdfgi_enabled = false
		env.volumetric_fog_enabled = false
		env.glow_enabled = true
		env.glow_bloom = 0.06
		env.glow_intensity = 0.35
		env.glow_hdr_threshold = 1.05
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.04
		env.adjustment_saturation = 0.92
		for rp in rprobes:
			if is_instance_valid(rp): (rp as ReflectionProbe).visible = true
		for fv in fvols:
			if is_instance_valid(fv): (fv as FogVolume).visible = true
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED if fsr_mode == "fsr2" else Viewport.MSAA_2X
	else:
		# ULTRA (Forward+ full suite: SDFGI + SSIL + SSAO + SSR + ReflectionProbes + Volumetric Fog + 4-split shadows + FSR2)
		render_scale = 0.85
		fsr_mode = "fsr2"
		RenderingServer.directional_shadow_atlas_set_size(3072, true)
		sun.shadow_enabled = true
		sun.shadow_blur = 2.2
		sun.directional_shadow_max_distance = 340.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_split_1 = 0.08
		sun.directional_shadow_split_2 = 0.24
		sun.directional_shadow_split_3 = 0.55
		RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
		env.fog_aerial_perspective = 0.80
		env.ssao_enabled = true
		env.ssao_radius = 1.35
		env.ssao_intensity = 1.65
		env.ssil_enabled = true
		env.ssil_radius = 4.5
		env.ssil_intensity = 0.95
		env.ssr_enabled = true
		env.ssr_max_steps = 48
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = 0.25
		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = true
		env.sdfgi_bounce_feedback = 0.55
		env.sdfgi_cascades = 4
		env.sdfgi_min_cell_size = 0.4
		env.sdfgi_energy = 1.1
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0055 if weather != "clear" else 0.0016
		env.volumetric_fog_anisotropy = 0.68
		env.volumetric_fog_length = 160.0
		env.volumetric_fog_detail_spread = 2.0
		env.volumetric_fog_gi_inject = 0.85
		env.glow_enabled = true
		env.glow_bloom = 0.14
		env.glow_intensity = 0.55
		env.glow_hdr_threshold = 0.95
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.13
		env.adjustment_saturation = 1.18
		for rp in rprobes:
			if is_instance_valid(rp): (rp as ReflectionProbe).visible = true
		for fv in fvols:
			if is_instance_valid(fv): (fv as FogVolume).visible = true
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED if fsr_mode == "fsr2" else Viewport.MSAA_4X
	_apply_render_scale()
	_sync_motion_blur()
	_show_banner(I18n.t("b_gfx") + q.to_upper(), 1.8)

func _apply_tod(tod: String) -> void:
	time_of_day = tod
	if weather_sys == null:
		weather_sys = WeatherSystemScript.new()
		weather_sys.load_presets()
	weather_sys.set_ambiance(time_of_day, weather, elapsed < 0.1)

func _apply_weather(w: String) -> void:
	weather = w
	if weather_sys == null:
		weather_sys = WeatherSystemScript.new()
		weather_sys.load_presets()
	weather_sys.set_ambiance(time_of_day, weather, elapsed < 0.1)
	if weather in ["rain", "storm", "fog", "snow"]:
		var wp: Resource = weather_sys.presets.get(weather)
		if wp != null:
			fog_target = float(wp.get("fog_density"))

func _handle_controller_attach_result(res: Dictionary) -> void:
	var st := str(res.get("status", "none"))
	var nm := str(res.get("name", ""))
	var cls: Dictionary = res.get("classify", {})
	if bool(cls.get("is_dji", false)) and rc_hud != null:
		rc_hud.set_model(str(cls["model"]), drone_id, true)
	if rc_hud != null:
		rc_hud.set_stick_mode(input_rc.mode)
	if st == "choose_profile":
		_show_modal("choose_controller_profile")
		return
	if st == "new_needs_calibration":
		AudioFx.success()
		cal_tab = "calib"
		input_rc.start_guided_calibration()
		_show_modal("cal")
		if bool(res.get("unrecognized", false)):
			_show_banner(I18n.t("ctrl_unrecognized_warn"), 5.5)
		else:
			_show_banner(I18n.t("ctrl_new_calib") % nm.substr(0, 26), 4.5)
		return
	if st == "loaded":
		AudioFx.success()
		input_rc.rumble(0.35, 0.25, 0.14)
		if bool(res.get("unrecognized", false)) and not bool(res.get("calibrated", false)):
			_show_banner(I18n.t("ctrl_unrecognized_warn"), 5.5)
		elif input_rc.waiting_for_center:
			_show_banner(I18n.t("ctrl_center_safety") % nm.substr(0, 24), 4.0)
		else:
			var lbl := (I18n.t("b_dji_conn") % nm.substr(0, 28)) if bool(cls.get("is_dji", false)) else (I18n.t("b_xbox_conn") if bool(cls.get("is_xbox", false)) else (I18n.t("b_usb_conn") % nm.substr(0, 32)))
			_show_banner(lbl, 4.5)

func _on_joy_changed(dev: int, connected: bool) -> void:
	if connected:
		var was_fs := input_rc.disconnect_failsafe_active
		var res := input_rc.on_joy_connection_changed(dev, true)
		if was_fs:
			input_rc.disconnect_failsafe_active = false
			_show_banner(I18n.t("ctrl_reconn_resume"), 4.2)
		_handle_controller_attach_result(res)
	else:
		var res := input_rc.on_joy_connection_changed(dev, false)
		if str(res.get("status", "")) == "disconnected":
			if flight_state in ["flying", "taking_off", "mission"]:
				input_rc.disconnect_failsafe_active = true
				AudioFx.low_batt()
				if input_rc.disconnect_failsafe == "rth":
					_trigger_rth()
					_show_banner(I18n.t("ctrl_disc_rth"), 5.5)
				else:
					flight_state = "flying"
					vel = Vector3.ZERO
					_show_banner(I18n.t("ctrl_disc_hover"), 5.5)
			else:
				_show_banner(I18n.t("b_usb_off"), 2.8)

func _on_rc_action(act: String, arg: String) -> void:
	if act == "vstick":
		var sp := arg.split(":")
		var vals := sp[1].split(",")
		if sp[0] == "left":
			input_rc.virtual_stick["lx"] = float(vals[0])
			input_rc.virtual_stick["ly"] = float(vals[1])
		else:
			input_rc.virtual_stick["rx"] = float(vals[0])
			input_rc.virtual_stick["ry"] = float(vals[1])
	elif act == "mode":
		flight_mode = arg; AudioFx.mode_switch(); _show_banner(I18n.t("mode_suffix") + ": " + arg.to_upper(), 1.8)
	elif act == "rth": _trigger_rth()
	elif act == "takeoff": _trigger_takeoff_land()
	elif act == "cam_cycle":
		var order := ["wide", "zoom", "thermal"] if bool(spec["has_thermal"]) else ["wide", "zoom"]
		_set_cam(order[(order.find(cam_mode) + 1) % order.size()])
	elif act == "view_cycle": _cycle_view()
	elif act == "add_wp": _add_waypoint()
	elif act == "survey": _show_modal("survey")
	elif act == "pause":
		if flight_state in ["rth", "mission"]: flight_state = "flying"
		vel = Vector3.ZERO; _show_banner(I18n.t("b_pause"), 1.4)
	elif act == "photo": _take_snapshot()
	elif act == "rec": _toggle_rec()
	elif act == "gimbal": gimbal_pitch = clampf(gimbal_pitch + float(arg), -90.0, 30.0)
	elif act == "zoom":
		zoom = clampf(zoom * float(arg), 1.0, float(spec["max_zoom"]))
		if zoom > 1.05 and cam_mode == "wide":
			cam_mode = "zoom"
	elif act == "ctr_gmb": gimbal_pitch = 0.0; _show_banner(I18n.t("b_gmb0"), 1.2)
	elif act == "c1":
		if arg == "ir":
			_set_cam("thermal" if cam_mode != "thermal" else "wide")
		else:
			_cycle_palette()
	elif act == "c2":
		if arg == "lrf": _toggle_lrf()
		else: _drop_pin()
	elif act == "set_model":
		rc_hud.set_model(arg, drone_id, false)
		if rc_frame_ui != null: rc_frame_ui.set_model(arg)
	elif act == "set_rc_mode":
		_set_rc_display_mode(arg)
	elif act == "frame_dock":
		_set_rc_display_mode("dock")
	elif act == "frame_close":
		_set_rc_display_mode("off")
	elif act == "c2": _toggle_lrf()
	elif act == "stick_mode":
		input_rc.mode = clampi(int(arg), 1, 3)
		input_rc.save_cfg()
		AudioFx.click()
		_show_banner(I18n.t("b_sticks_m") % input_rc.mode, 1.8)
	elif act == "beep":
		AudioFx.click()
		input_rc.rumble(0.22, 0.15, 0.06)

func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT:
		orbiting_drag = ev.pressed
	elif ev is InputEventMouseMotion and orbiting_drag and view_mode == "orbit":
		orbit_yaw -= ev.relative.x * 0.008
		orbit_pitch = clampf(orbit_pitch + ev.relative.y * 0.006, 0.08, 1.35)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		var k: int = ev.physical_keycode
		if k == KEY_ESCAPE or k == KEY_P:
			if modal_open: _close_modal()
			else: _show_modal("menu")
		elif not modal_open:
			if k == KEY_M: _cycle_mode()
			elif k == KEY_C: _cycle_view()
			elif k == KEY_T: _trigger_takeoff_land()
			elif k == KEY_H: _trigger_rth()
			elif k == KEY_R:
				if course_mgr.active: _restart_course()
				else: _reset_drone("helipad")
			elif k == KEY_V: _cycle_palette()
			elif k == KEY_L: _toggle_lrf()
			elif k == KEY_F: _take_snapshot()
			elif k == KEY_B: _drop_pin()
			elif k == KEY_U: _toggle_spotlight()
			elif k == KEY_O: _toggle_lidar()
			elif k == KEY_J: _toggle_poi()
			elif k == KEY_G: _add_waypoint()
			elif k == KEY_K: _cycle_rc_display_mode()
			elif k == KEY_N: _show_modal("academy")
			elif k == KEY_I: _show_modal("instructor")
			elif k == KEY_1: _set_cam("wide")
			elif k == KEY_2: _set_cam("zoom")
			elif k == KEY_3: _set_cam("thermal")
			elif k == KEY_4: _set_cam("split")
			elif k == KEY_F3 and pid_dbg_panel != null:
				pid_dbg_panel.visible = not pid_dbg_panel.visible
			elif k == KEY_F10:
				_toggle_collision_debug()
			elif k == KEY_F11:
				_toggle_fullscreen_saved()

func _cycle_mode() -> void:
	flight_mode = MODES[(MODES.find(flight_mode) + 1) % MODES.size()]
	AudioFx.mode_switch(); _show_banner(I18n.t("mode_suffix") + ": " + flight_mode.to_upper(), 2.0)

func _cycle_view() -> void:
	view_mode = VIEWS[(VIEWS.find(view_mode) + 1) % VIEWS.size()]
	_show_banner(I18n.t("view") + ": " + view_mode.to_upper(), 1.6)

func _set_cam(m: String) -> void:
	if m in ["thermal", "split"] and not bool(spec["has_thermal"]):
		_show_banner(str(spec["name"]) + I18n.t("b_no_ir"), 2.8)
		return
	cam_mode = m
	_sync_motion_blur()
	var is_split := (m == "split")
	var is_therm := (m == "thermal")
	WorldBuilder.apply_thermal(world, is_therm, palette, emissivity)
	if split_rect != null: split_rect.visible = is_split
	if split_divider != null: split_divider.visible = is_split
	if split_lbl_l != null: split_lbl_l.visible = is_split
	if split_lbl_r != null: split_lbl_r.visible = is_split
	if split_vp != null:
		split_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_split else SubViewport.UPDATE_DISABLED
	if m == "wide": zoom = 1.0
	elif m == "zoom" and zoom < 2.0: zoom = 4.0
	if hotspot_layer != null: hotspot_layer.queue_redraw()

func _cycle_palette() -> void:
	palette = PALETTES[(PALETTES.find(palette) + 1) % PALETTES.size()]
	if cam_mode == "thermal": WorldBuilder.apply_thermal(world, true, palette, emissivity)
	_show_banner(I18n.t("b_palette") + palette.to_upper(), 1.6)

func _toggle_lrf() -> void:
	if not bool(spec["has_lrf"]):
		_show_banner(I18n.t("b_lrf_req"), 2.6); return
	lrf_on = not lrf_on
	_show_banner(I18n.t("lrf") + " " + (I18n.t("on") if lrf_on else I18n.t("off")), 1.5)

func _toggle_spotlight() -> void:
	var sp: SpotLight3D = drone_model["spot"]
	sp.visible = not sp.visible
	_show_banner(I18n.t("light") + " " + (I18n.t("on") if sp.visible else I18n.t("off")), 1.5)

func _toggle_lidar() -> void:
	lidar_on = not lidar_on
	lidar_mm.visible = lidar_on
	_show_banner("LiDAR L2 " + (I18n.t("b_lidar_on") if lidar_on else I18n.t("b_lidar_off")), 1.6)

func _toggle_tf() -> void:
	terrain_follow = not terrain_follow
	_show_banner(I18n.t("b_tf") + (I18n.t("on") if terrain_follow else I18n.t("off")), 1.6)

func _toggle_obs_brake() -> void:
	obs_brake_on = not obs_brake_on
	_show_banner(I18n.t("b_apas") + (I18n.t("on") if obs_brake_on else I18n.t("off")), 1.8)

func _swap_battery() -> void:
	flight_phys.swap_battery(spec, true)
	battery_pct = flight_phys.battery_pct
	voltage_v = flight_phys.voltage_v
	current_a = flight_phys.current_a
	failsafe_done = false
	_show_banner(I18n.t("b_batt_swap") + (" (SOH %.0f%% · C%d)" % [flight_phys.soh_pct, flight_phys.cycle_count]), 2.2)

func _trigger_crash(normal: Vector2) -> void:
	if instructor_freeze:
		AudioFx.update_rotor(flight_state != "grounded", 0.0)
		return

	if flight_state == "crashed":
		return
	var mcode := str(active_mission.get("code", ""))
	if mcode != "" and Database.active_pilot != "":
		var cur_m := Database.get_mission_state(str(active_mission["id"]))
		cur_m["crashes"] = int(cur_m.get("crashes", 0)) + 1
		var prof := Database.get_profile()
		if not prof.is_empty():
			prof["missions"][str(active_mission["id"])] = cur_m
	Database.record_flight_event(str(spec["name"]), flight_mode, flight_elapsed_sec, "CRASH", mcode)
	flight_elapsed_sec = 0.0
	flight_state = "crashed"
	crash_on_ground = false
	poi_active = false
	vel = Vector3(normal.x * maxf(2.2, vel.length() * 0.35), maxf(1.2, vel.y * 0.25), normal.y * maxf(2.2, vel.length() * 0.35))
	crash_ang_vel = Vector3(randf_range(3.5, 6.5), randf_range(-4.5, 4.5), randf_range(4.5, 8.0))
	if drone_rb != null:
		drone_rb.linear_velocity = vel
		drone_rb.angular_velocity = crash_ang_vel
	AudioFx.low_batt()
	input_rc.rumble(0.95, 0.95, 0.38)
	_show_banner(I18n.t("b_crash"), 8.0)
	if course_mgr.active:
		course_mgr.register_crash()
		_on_course_finished()

func _trigger_takeoff_land() -> void:
	if instructor_freeze:
		AudioFx.update_rotor(flight_state != "grounded", 0.0)
		return

	if flight_state == "crashed":
		_show_banner(I18n.t("b_crashed_r"), 2.5)
		return
	if flight_state == "grounded":
		flight_state = "taking_off"; AudioFx.click(); input_rc.rumble(0.3, 0.2, 0.1)
		_show_banner(I18n.t("b_auto_to"), 2.0)
	elif flight_state in ["rth", "mission"]:
		flight_state = "flying"; _show_banner(I18n.t("b_manual"), 1.8)
	else:
		flight_state = "landing"; _show_banner(I18n.t("b_auto_land"), 2.0)

func _trigger_rth() -> void:
	if flight_state == "grounded" or flight_state == "crashed": return
	if flight_state == "rth":
		flight_state = "flying"; _show_banner(I18n.t("b_rth_cancel"), 1.6)
	else:
		flight_state = "rth"
		rth_phase = "climb" if pos.y < float(spec["rth_alt"]) - 1.0 else "cruise"
		mission_rth_used = true
		AudioFx.rth_chime(); input_rc.rumble(0.45, 0.35, 0.15)
		_show_banner(I18n.t("b_rth_on"), 3.0)

func _toggle_poi() -> void:
	if poi_active:
		poi_active = false; _show_banner(I18n.t("b_poi_off"), 1.4); return
	var best: Dictionary = world["poi_targets"][0]
	var bd := 99999.0
	for t in world["poi_targets"]:
		var d := Vector2(pos.x - (t["pos"] as Vector3).x, pos.z - (t["pos"] as Vector3).z).length()
		if d < bd: bd = d; best = t
	poi_target = best
	var bp: Vector3 = best["pos"]
	poi_angle = atan2(pos.z - bp.z, pos.x - bp.x)
	poi_active = true; flight_state = "flying"
	_show_banner(I18n.t("b_poi_on") + str(best["name"]), 2.4)

func _add_waypoint() -> void:
	var wp := Vector3(pos.x, maxf(3.0, pos.y), pos.z)
	waypoints.append(wp)
	_spawn_wp_marker(wp, Color(0.22, 0.74, 0.97))
	_rebuild_route_line()
	_show_banner(I18n.t("b_wp_add") + str(waypoints.size()), 1.4)

func _rebuild_route_line() -> void:
	if route_line == null:
		return
	if waypoints.size() < 2:
		route_line.visible = false
		return
	var im := ImmediateMesh.new()
	var col := Color(0.16, 0.88, 0.44) if is_survey else Color(0.22, 0.78, 1.0)
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	# Include transit from Helipad (0, 2) to first waypoint
	im.surface_set_color(col * 0.75)
	im.surface_add_vertex(Vector3(0.0, 2.0, 0.0))
	for wp in waypoints:
		im.surface_set_color(col)
		im.surface_add_vertex(wp)
	im.surface_end()
	route_line.mesh = im
	route_line.visible = true

func _spawn_wp_marker(p: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new(); sm.radius = 0.6; sm.height = 1.2
	mi.mesh = sm
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m; mi.position = p
	wp_group.add_child(mi)

func _take_snapshot() -> void:
	photo_count += 1
	Database.record_photo()
	AudioFx.shutter(); input_rc.rumble(0.25, 0.1, 0.06)
	if motion_blur_fx != null:
		motion_blur_fx.enabled = false
	if is_inside_tree():
		await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_sync_motion_blur()
	if shutter_flash != null:
		shutter_flash.color = Color(1.0, 1.0, 1.0, 0.72)
		var tw := create_tween()
		tw.tween_property(shutter_flash, "color:a", 0.0, 0.18)
	var path := "user://snap_%s_%d.png" % [drone_id, Time.get_unix_time_from_system()]
	img.save_png(path)
	photo_paths.append(path)
	var fp_r := maxf(8.0, (pos.y - DroneData.ground_clearance(spec)) * 0.75)
	photo_footprints.append({"pos": Vector2(pos.x, pos.z), "radius": fp_r})
	_check_drill_progress(pos.x, pos.z)
	_show_banner(I18n.t("b_photo") + path, 2.2)

func _toggle_rec() -> void:
	recording = not recording
	rec_sec = 0.0
	_show_banner(I18n.t("b_rec_on") if recording else I18n.t("b_rec_off"), 1.8)

func _drop_pin() -> void:
	var gps := DroneData.world_to_latlon(pos)
	var p_temp := ambient_temp_c
	for tobj in world.get("thermal_objs", []):
		var tn: Node3D = tobj.get("node")
		if tn != null and tn.global_position.distance_to(pos) < 26.0:
			p_temp = maxf(p_temp, float(tobj.get("temp", ambient_temp_c)))
	pins.append({"x": pos.x, "y": pos.y, "z": pos.z, "lat": gps["lat"], "lon": gps["lon"], "temp": p_temp, "label": I18n.t("pin_label") + str(pins.size() + 1)})
	Database.record_pin()
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new(); cm.top_radius = 0.1; cm.bottom_radius = 0.1; cm.height = 4.5
	mi.mesh = cm
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.98, 0.45, 0.09); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = m; mi.position = Vector3(pos.x, 2.25, pos.z)
	pin_group.add_child(mi)
	AudioFx.pin_drop()
	_check_drill_progress(pos.x, pos.z)
	_show_banner(I18n.t("b_pin") % pins.size(), 2.0)

func _toggle_mission_run() -> void:
	if flight_state == "mission":
		flight_state = "flying"
		_show_banner(I18n.t("b_mpause"), 1.8)
	elif waypoints.size() > 0:
		if flight_state == "grounded": pos.y = maxf(pos.y, 6.0)
		wp_index = 0
		flight_state = "mission"
		if is_survey:
			gimbal_pitch = -90.0
			_show_banner(I18n.t("b_survey_on"), 2.8)
		else:
			_show_banner(I18n.t("mission") + " (%d WP)" % waypoints.size(), 2.4)
	else:
		_show_banner(I18n.t("b_need_wp"), 2.4)

func _check_drill_progress(px: float, pz: float) -> void:
	if active_drill.is_empty(): return
	var hit_new := false
	for tgt in active_drill["targets"]:
		var tid: String = str(tgt["id"])
		var tp: Vector3 = tgt["pos"]
		if not drill_hits.has(tid) and Vector2(tp.x - px, tp.z - pz).length() <= float(tgt["r"]):
			drill_hits[tid] = true
			hit_new = true
	if hit_new:
		AudioFx.success()
		var all_ok := true
		for tgt in active_drill["targets"]:
			if not drill_hits.has(str(tgt["id"])): all_ok = false
		if all_ok:
			var sc := int(drill_time * 5.0 + battery_pct * 10.0)
			_show_banner(I18n.t("drill_win") % sc, 5.0)
			active_drill = {}
			drill_hits = {}

func _apply_i18n_ui(lang: String) -> void:
	for lk in lang_btns.keys():
		var lb: Button = lang_btns[lk]
		PilotHud.style_btn(lb, "cyan" if lk == lang else "default", 9)
	if btn_menu_hud != null: btn_menu_hud.text = "☰ " + I18n.t("menu")
	if pilot_btn != null: pilot_btn.text = _pilot_btn_text()
	if btn_inst_hud != null: btn_inst_hud.text = I18n.t("instructor")
	if btn_sec_hud != null: btn_sec_hud.text = I18n.t("second_scr")
	if btn_vr_hud != null: btn_vr_hud.text = I18n.t("vr")
	if hdr_view_lbl != null: hdr_view_lbl.text = I18n.t("view")
	if hdr_payload_lbl != null: hdr_payload_lbl.text = I18n.t("payload")
	if hdr_capture_lbl != null: hdr_capture_lbl.text = I18n.t("capture")
	if hdr_gimbal_lbl != null: hdr_gimbal_lbl.text = I18n.t("gimbal")
	if hdr_flight_lbl != null: hdr_flight_lbl.text = I18n.t("flight")
	for bk in hud_i18n_btns.keys():
		var bn: Button = hud_i18n_btns[bk]
		match str(bk):
			"p_rec": bn.text = "● " + I18n.t("rec")
			"p_rth": bn.text = "⌂ " + I18n.t("rth") + " (H)"
			"p_survey": bn.text = "▦ " + I18n.t("survey")
			"p_map": bn.text = "🗺 " + I18n.t("map")
			"p_logs": bn.text = "📄 " + I18n.t("logs")
			"p_check": bn.text = "✓ " + I18n.t("check")
			"p_drills": bn.text = "🏆 " + I18n.t("drills")
			"p_academy": bn.text = "🎓 " + I18n.t("academy") + " (N)"
			"p_reset": bn.text = "↺ " + I18n.t("reset") + " (R)"
			_: bn.text = I18n.t(str(bk))
	if btn_tf_hud != null: btn_tf_hud.text = I18n.t("tf_on") if terrain_follow else I18n.t("tf_off")
	if btn_obs_hud != null: btn_obs_hud.text = I18n.t("apas_on") if obs_brake_on else I18n.t("apas_off")
	if btn_takeoff_hud != null: btn_takeoff_hud.text = ("▼ " + I18n.t("land") + " (T)") if flight_state != "grounded" and flight_state != "crashed" else ("▲ " + I18n.t("takeoff") + " (T)")
	if pill_mode != null: pill_mode.text = flight_mode.to_upper() + "-" + I18n.t("mode_suffix")
	if pill_state != null: pill_state.text = I18n.state_label(flight_state)
	if btn_pin_hud != null: btn_pin_hud.text = "B · %s (%d)" % [I18n.t("pin"), pins.size()]
	if btn_wp_run_hud != null: btn_wp_run_hud.text = ("■ " + I18n.t("stop") + " (%d)" if flight_state == "mission" else "▶ " + I18n.t("mission") + " (%d)") % waypoints.size()
	if banner_lbl != null: banner_lbl.text = ""; banner_timer = 0.0
	if fpv_overlay != null: fpv_overlay.queue_redraw()
	if btn_gmb_mode != null:
		btn_gmb_mode.text = I18n.t("gmb_fpv") if gimbal_mode == "fpv" else I18n.t("gmb_follow")
	if btn_lrf_hud != null: btn_lrf_hud.text = "L · " + I18n.t("lrf")
	if btn_light_hud != null: btn_light_hud.text = "U · " + I18n.t("light")
	if btn_lidar_hud != null: btn_lidar_hud.text = "O · " + I18n.t("lidar")
	if btn_poi_hud != null: btn_poi_hud.text = "J · " + I18n.t("poi")
	if btn_swap_batt_hud != null: btn_swap_batt_hud.text = "🔋 " + I18n.t("swap_batt")
	if split_lbl_l != null: split_lbl_l.text = I18n.t("split_rgb")
	if split_lbl_r != null: split_lbl_r.text = I18n.t("split_ir")
	if mission_exit_btn != null: mission_exit_btn.text = I18n.t("exit")
	if hints_lbl != null: hints_lbl.text = I18n.t("hints_bar")
	var ckeys := ["alt_lbl", "dist_lbl", "hspd_lbl", "vspd_lbl", "hdg_lbl", "gps_lbl"]
	for i in range(mini(ckeys.size(), card_lbls.size())):
		card_lbls[i].text = I18n.t(ckeys[i])
	if rc_hud != null and rc_hud.has_method("apply_lang"):
		rc_hud.apply_lang()
	if flight_ui != null:
		flight_ui.apply_drone_profile(drone_id, spec, lang)
	if modal_open and current_modal != "":
		_show_modal(current_modal)

func _draw_hotspot_boxes() -> void:
	if cam_mode not in ["thermal", "split"]: return
	var v_sz := hotspot_layer.size
	var is_sp := (cam_mode == "split")
	var font := ThemeDB.fallback_font
	var min_t := 999.0; var max_t := -999.0; var sum_t := 0.0; var cnt := 0
	for tobj in world.get("thermal_objs", []):
		var tn: Node3D = tobj.get("node")
		if tn == null or not is_instance_valid(tn): continue
		var temp_c: float = float(tobj.get("temp", 20.0))
		min_t = minf(min_t, temp_c); max_t = maxf(max_t, temp_c); sum_t += temp_c; cnt += 1
		if temp_c < iso_temp: continue
		var wp := tn.global_position
		if cam.is_position_behind(wp): continue
		var sp := cam.unproject_position(wp)
		if is_sp:
			sp.x = v_sz.x * 0.5 + sp.x * 0.5
		if sp.x < 0.0 or sp.x > v_sz.x or sp.y < 0.0 or sp.y > v_sz.y: continue
		var r := Rect2(sp - Vector2(20, 20), Vector2(40, 40))
		hotspot_layer.draw_rect(r, Color(1.0, 0.25, 0.15, 0.90), false, 2.0)
		hotspot_layer.draw_string(font, sp + Vector2(-16, -24), "%d°C" % int(round(temp_c)), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.85, 0.22))
	if cnt > 0 and thermal_stats_lbl != null:
		thermal_stats_lbl.text = "%d°/%d°/%d°" % [int(min_t), int(sum_t / float(cnt)), int(max_t)]

func _process(delta: float) -> void:
	if bench_active:
		bench_timer += delta
		if bench_timer >= 0.5:
			bench_frames += 1
		if bench_timer >= 2.0:
			var avg_fps: float = float(bench_frames) / maxf(0.1, bench_timer - 0.5)
			var dc := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			var objs := Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
			var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
			var tex_mb := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
			print("BENCH_%s: FPS=%.1f DC=%d TRIS=%d OBJS=%d VRAM=%.1fMB TEX=%.1fMB" % [graphics_quality.to_upper(), avg_fps, int(dc), int(tris), int(objs), vram_mb, tex_mb])
			if bench_cap_dir != "":
				var img := get_viewport().get_texture().get_image()
				img.save_png(bench_cap_dir.path_join("%s_%d_%s.png" % [bench_cap_prefix, bench_phase, graphics_quality]))
			bench_timer = 0.0
			bench_frames = 0
			bench_phase += 1
			if bench_phase == 1:
				_apply_quality("med")
				_reset_drone("substation")
			elif bench_phase == 2:
				_apply_quality("ultra")
				_reset_drone("sar")
			elif bench_phase == 3:
				_apply_quality("ultra")
				_apply_tod("night")
				_reset_drone("helipad")
				view_mode = "orbit"
				orbit_dist = 2.6
				orbit_pitch = 0.32
				orbit_yaw = 0.65
				if not (drone_model["spot"] as SpotLight3D).visible:
					_toggle_spotlight()
			else:
				get_tree().quit(0)
				return
	var dt := minf(0.05, delta)
	elapsed += dt
	if banner_timer > 0.0:
		banner_timer -= dt
		if banner_timer <= 0.0: banner_lbl.text = ""
	if recording: rec_sec += dt

	# Dynamic wind gusts
	wind_live = maxf(0.0, wind_speed * (1.0 + 0.25 * sin(elapsed * 0.7) + 0.18 * sin(elapsed * 2.1)))
	(world["wind_sock"] as Node3D).rotation.y = -wind_dir + sin(elapsed * 3.1) * 0.1
	if world.has("instancing"):
		WorldInstancingScript.update_birds(world["instancing"], elapsed)
		var gmat: ShaderMaterial = world["instancing"].get("grass_mat")
		if gmat != null:
			gmat.set_shader_parameter("wind_strength", clampf(0.15 + wind_live * 0.08, 0.10, 1.35))
	if vol_sky_mat != null and graphics_quality != "low":
		cloud_wind_offset += Vector2(cos(wind_dir), sin(wind_dir)) * (0.018 + wind_live * 0.006) * dt
		vol_sky_mat.set_shader_parameter("wind_offset", cloud_wind_offset)

	# Poll DJI RC Plus USB->Xbox bridge (non-blocking)
	var has_xb := input_rc.connected_dev >= 0 and bool(input_rc.classify(input_rc.connected_id, input_rc.connected_guid)["is_xbox"])
	input_rc.prefer_dji_rc_plus_profile = rc_plus_bridge.is_bridge_active()
	var bres := rc_plus_bridge.poll(has_xb)
	var bevt := str(bres.get("event", ""))
	if bevt == "connecting":
		_show_banner(I18n.t("rcp_connecting"), 2.5)
	elif bevt == "connected":
		if rc_hud != null:
			rc_hud.set_model("rcplus", drone_id, true)
		input_rc.ensure_dji_rc_plus_profile()
		if input_rc.disconnect_failsafe_active:
			input_rc.disconnect_failsafe_active = false
			_show_banner(I18n.t("ctrl_reconn_resume"), 4.0)
		else:
			_show_banner(I18n.t("rcp_connected"), 3.5)
	elif bevt == "usb_auth":
		_show_banner(I18n.t("rcp_usb_auth"), 4.5)
	elif bevt == "vigem_missing":
		_show_banner(I18n.t("rcp_vigem_missing"), 6.0)
	elif bevt == "cable_unplugged":
		if flight_state in ["flying", "taking_off", "mission"]:
			flight_state = "flying"
			vel = Vector3.ZERO
			input_rc.disconnect_failsafe_active = true
			AudioFx.low_batt()
		_show_banner(I18n.t("rcp_unplugged"), 5.5)

	# Poll sticks & buttons
	var sticks := input_rc.poll_sticks(modal_open)
	rc_bridge_rx.poll(dt)
	if rc_bridge_rx.pop_failsafe_triggered():
		sticks["lx"] = 0.0; sticks["ly"] = 0.0; sticks["rx"] = 0.0; sticks["ry"] = 0.0
		if flight_state in ["flying", "taking_off", "mission"]:
			flight_state = "flying"
			vel = Vector3.ZERO
			AudioFx.low_batt()
		_show_banner(I18n.t("rcp_unplugged"), 5.5)
	if rc_bridge_rx.active:
		if rc_plus_bridge.is_bridge_active():
			rc_plus_bridge.stop() # Disable virtual Xbox controller to avoid double input
	if rc_bridge_rx.active and not modal_open:
		var rxb := rc_bridge_rx.get_sticks()
		if absf(float(rxb["lx"])) > absf(float(sticks["lx"])): sticks["lx"] = float(rxb["lx"])
		if absf(float(rxb["ly"])) > absf(float(sticks["ly"])): sticks["ly"] = float(rxb["ly"])
		if absf(float(rxb["rx"])) > absf(float(sticks["rx"])): sticks["rx"] = float(rxb["rx"])
		if absf(float(rxb["ry"])) > absf(float(sticks["ry"])): sticks["ry"] = float(rxb["ry"])
		var rxw := rc_bridge_rx.get_wheels()
		if absf(float(rxw["gimbal"])) > 0.01:
			gimbal_pitch = clampf(gimbal_pitch - float(rxw["gimbal"]) * 55.0 * dt, -90.0, 30.0)
		if absf(float(rxw["zoom"])) > 0.01:
			zoom = clampf(zoom * (1.0 + float(rxw["zoom"]) * 1.15 * dt), 1.0, float(spec["max_zoom"]))
			if float(rxw["zoom"]) > 0.25 and cam_mode == "wide": cam_mode = "zoom"
		for rxa in rc_bridge_rx.pop_pressed_actions():
			if rxa == "rth": _trigger_rth()
			elif rxa == "pause":
				if flight_state in ["rth", "mission"]: flight_state = "flying"
				vel = Vector3.ZERO; _show_banner(I18n.t("b_pause"), 1.4)
			elif rxa == "photo": _take_snapshot()
			elif rxa == "rec": _toggle_rec()
			elif rxa == "mode_switch": _cycle_mode(); AudioFx.mode_switch()
			elif rxa == "c1":
				if bool(spec.get("has_thermal", false)): _set_cam("thermal" if cam_mode != "thermal" else "wide")
				else: _cycle_palette()
			elif rxa == "c2":
				if bool(spec.get("has_lrf", false)): _toggle_lrf()
				else: _drop_pin()
			elif rxa == "c3": _toggle_spotlight()
			elif rxa == "fn": gimbal_pitch = 0.0; _show_banner(I18n.t("b_gmb0"), 1.2)
	if bevt == "cable_unplugged":
		sticks["lx"] = 0.0; sticks["ly"] = 0.0; sticks["rx"] = 0.0; sticks["ry"] = 0.0
	if bool(sticks.get("waiting_center", false)) and not modal_open and banner_timer <= 0.1:
		_show_banner(I18n.t("ctrl_center_safety") % input_rc.connected_id.substr(0, 20), 0.5)
	if modal_open:
		if current_modal == "cal":
			if raw_axes_lbl != null:
				raw_axes_lbl.text = input_rc.raw_axes_text()
			if wiz_lbl != null and input_rc.wiz_status != "":
				wiz_lbl.text = input_rc.wiz_status
			if cal_guided_lbl != null:
				cal_guided_lbl.text = input_rc.guided_status if input_rc.guided_active else ""
			if rcp_status_lbl != null:
				rcp_status_lbl.text = "DJI RC Plus (Pont ADB) : " + rc_plus_bridge.status_label_fr() + ((" — " + rc_plus_bridge.last_error) if rc_plus_bridge.last_error != "" else "")
			if cal_dev_lbl != null:
				if input_rc.connected_dev >= 0:
					var extra := ""
					if input_rc.waiting_for_center:
						extra = "  ⚠ CENTRER STICKS"
					elif input_rc.profile_unrecognized and not input_rc.profile_calibrated:
						extra = "  ⚠ NON RECONNUE"
					cal_dev_lbl.text = (I18n.t("cal_connected") % [input_rc.connected_id, input_rc.mode]) + extra
				else:
					cal_dev_lbl.text = I18n.t("cal_waiting")
			for k in cal_axis_bars.keys():
				var bar_c: Control = cal_axis_bars[k]
				if bar_c != null: bar_c.queue_redraw()
			if cal_sticks_ctrl != null:
				cal_sticks_ctrl.queue_redraw()
			if cal_expo_ctrl != null:
				cal_expo_ctrl.queue_redraw()
			var raw_ax := input_rc.get_raw_axes_array(InputRC.MAX_RAW_AXES)
			for ri in range(mini(cal_raw_bars.size(), raw_ax.size())):
				if cal_raw_bars[ri] != null:
					cal_raw_bars[ri].queue_redraw()
				if ri < cal_raw_vals.size() and cal_raw_vals[ri] != null:
					cal_raw_vals[ri].text = "%.2f" % raw_ax[ri]
			for bi in range(cal_btn_pills.size()):
				var on := input_rc.is_button_down(bi)
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(0.14, 0.82, 0.42) if on else Color(0.12, 0.16, 0.22)
				sb.set_corner_radius_all(4)
				cal_btn_pills[bi].add_theme_stylebox_override("panel", sb)
		rc_hud.update_state(_hud_dict(), Vector2(sticks["lx"], sticks["ly"]), Vector2(sticks["rx"], sticks["ry"]))
		return

	# Automatic continuous day/night cycle if enabled
	if day_cycle_on:
		day_cycle_angle = fmod(day_cycle_angle + dt * 0.045, TAU)
		var elev := sin(day_cycle_angle)
		sun.rotation_degrees = Vector3(-maxf(-12.0, elev * 72.0), rad_to_deg(day_cycle_angle), 0)
		sun.light_energy = clampf(elev * 1.6 + 0.32, 0.22, 1.65)
		(world["stars"] as Node3D).visible = (elev < 0.08 and cam_mode != "thermal")

	_handle_gamepad_buttons(dt)
	last_sticks = sticks
	if Input.is_physical_key_pressed(KEY_Q): gimbal_pitch = clampf(gimbal_pitch + 55.0 * dt, -90.0, 30.0)
	if Input.is_physical_key_pressed(KEY_E): gimbal_pitch = clampf(gimbal_pitch - 55.0 * dt, -90.0, 30.0)
	if Input.is_physical_key_pressed(KEY_X): zoom = clampf(zoom * (1.0 + 1.2 * dt), 1.0, float(spec["max_zoom"]))
	if Input.is_physical_key_pressed(KEY_Z): zoom = clampf(zoom / (1.0 + 1.2 * dt), 1.0, float(spec["max_zoom"]))

	var occ_s := (pos.x < -20.0 and pos.z > 20.0 and pos.y < 14.0)
	var ang_v := drone_rb.angular_velocity if drone_rb != null else Vector3.ZERO
	sensors.update(dt, pos, vel, yaw, ang_v, flight_phys.last_accel, spec, Vector2(-7.6, -4.8), occ_s, gps_failed_sim)
	rtk_status = sensors.rtk_status
	if world != null and world.has("rtk_led_mat"):
		(world["rtk_led_mat"] as StandardMaterial3D).albedo_color = Color(0.13, 0.77, 0.37) if rtk_status == "RTK FIX" else Color(0.96, 0.62, 0.04)
	var airborne := (flight_state != "grounded" and flight_state != "crashed")
	if auto_rth_enabled and (battery_pct < 15.0 or flight_phys.batt_alert_level >= 3) and not failsafe_done and flight_state == "flying":
		failsafe_done = true; AudioFx.low_batt(); _trigger_rth()
	var d_home := Vector2(pos.x, pos.z).length()
	var occ := 0
	if pos.y < 14.0 and ((pos.x < -20.0 and pos.z > 20.0) or (pos.x > 25.0 and pos.z < -25.0)):
		occ = 30
	elif float(obs["f"]) < 4.5 or float(obs["b"]) < 4.5:
		occ = 18
	signal_pct = clampi(int(round(100.0 - d_home * 0.0135 - float(occ))), 0, 100)
	if signal_pct <= 12 and not radio_lost_done and flight_state == "flying":
		radio_lost_done = true
		AudioFx.low_batt()
		if radio_failsafe == "rth":
			_trigger_rth(); _show_banner(I18n.t("b_rf_rth"), 3.5)
		elif radio_failsafe == "hover":
			if drone_rb != null: drone_rb.linear_velocity = Vector3.ZERO
			_show_banner(I18n.t("b_rf_hov"), 3.5)
		else:
			flight_state = "landing"; _show_banner(I18n.t("b_rf_lnd"), 3.5)
	elif signal_pct > 25:
		radio_lost_done = false

	# Sync thermal/rain/icing/altitude environment into 240 Hz aerodynamics
	flight_phys.ambient_temp_c = ambient_temp_c
	flight_phys.rain_active = (weather in ["rain", "storm"])
	if ambient_temp_c < 0.0:
		flight_phys.capacity_temp_factor = clampf(1.0 - absf(ambient_temp_c) * 0.016, 0.55, 1.0)
	elif ambient_temp_c > 35.0:
		flight_phys.capacity_temp_factor = clampf(1.0 - (ambient_temp_c - 35.0) * 0.010, 0.72, 1.0)
	else:
		flight_phys.capacity_temp_factor = 1.0

	# Hidden random exam fault (unknown to trainee during L12 / exam tier)
	if not active_mission.is_empty() and (str(active_mission.get("tier", "")) == "exam" or str(active_mission.get("code", "")) == "L12") and not exam_random_fault_done and flight_elapsed_sec > 8.0 and flight_state == "flying":
		exam_random_fault_done = true
		var f_kind := randi() % 3
		if f_kind == 0:
			flight_mode = "atti"; gps_failed_sim = true; AudioFx.low_batt()
			_show_banner(I18n.t("b_exam_gps"), 4.0)
		elif f_kind == 1:
			dmg_sys.parts["prop_2"] = 0.55; flight_phys.motor_health[2] = 0.55; AudioFx.low_batt()
			_show_banner(I18n.t("b_exam_m3"), 4.0)
		else:
			wind_speed = 11.0; AudioFx.low_batt()
			_show_banner(I18n.t("b_exam_wind"), 4.0)

	# Live drill countdown & objectives
	if not active_drill.is_empty():
		drill_time = maxf(0.0, drill_time - dt)
		var d_items: Array[Dictionary] = []
		for tgt in active_drill["targets"]:
			d_items.append({"done": drill_hits.has(str(tgt["id"])), "text": I18n.t(str(tgt.get("lkey", tgt["label"])))})
		var d_title := I18n.t(str(active_drill.get("tkey", active_drill["title"]))).to_upper()
		_update_mission_hud(str(active_drill["id"]), d_title, drill_time, d_items)
		if bool(active_drill.get("precision_landing", false)) and flight_state == "grounded":
			var pad_err := Vector2(pos.x, pos.z).length()
			if pad_err <= 2.8:
				var sc_p := int(drill_time * 8.0 + (2.8 - pad_err) * 180.0 + battery_pct * 5.0)
				AudioFx.success(); _show_banner(I18n.t("drill_prec_win") % [pad_err, sc_p], 5.0)
				active_drill = {}; drill_hits = {}
				_hide_mission_hud()
		elif drill_time <= 0.0:
			_show_banner(I18n.t("drill_timeout") + d_title, 4.0)
			active_drill = {}; drill_hits = {}
			_hide_mission_hud()

	_update_school_exercise(dt)

	_update_world_fx(dt)
	_update_drone_visuals(dt)
	_update_camera(dt)
	_update_camera_fx(dt)
	_update_planar_reflection()
	_update_rc_stream(dt)
	_update_second_and_vr(dt)
	if rc_hud != null and not bench_active:
		rc_hud.sync_camera(cam, dt)
	_update_sensors(dt)
	_update_academy(dt)
	_update_hud(sticks)
	radar_ctrl.queue_redraw()

func _handle_gamepad_buttons(dt: float) -> void:
	if input_rc.connected_dev < 0: return
	if input_rc.waiting_for_center or not input_rc.pending_profile_choice.is_empty(): return
	if input_rc.profile_unrecognized and not input_rc.profile_calibrated: return
	var dev := input_rc.connected_dev
	var info := input_rc.classify(input_rc.connected_id, input_rc.connected_guid)

	# Calibrated Gimbal & Zoom wheels (if mapped in profile)
	var wheels := input_rc.get_calibrated_wheels()
	var w_g := float(wheels["gimbal"])
	var w_z := float(wheels["zoom"])
	if absf(w_g) > 0.01:
		gimbal_pitch = clampf(gimbal_pitch - w_g * 55.0 * dt, -90.0, 30.0)
	if absf(w_z) > 0.01:
		zoom = clampf(zoom * (1.0 + w_z * 1.15 * dt), 1.0, float(spec["max_zoom"]))
		if w_z > 0.25 and cam_mode == "wide": cam_mode = "zoom"

	# Smooth analog LT/RT gimbal control on Xbox / Standard controllers when no custom gimbal wheel is mapped
	if int(input_rc.axes.get("gimbal_wheel", -1)) < 0 and int(input_rc.axes.get("zoom_wheel", -1)) < 0:
		if info["is_xbox"] and not info["is_0810"]:
			var lt := maxf(0.0, Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT))
			var rt := maxf(0.0, Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT))
			if lt > 0.12: gimbal_pitch = clampf(gimbal_pitch - lt * 55.0 * dt, -90.0, 30.0)
			if rt > 0.12: gimbal_pitch = clampf(gimbal_pitch + rt * 55.0 * dt, -90.0, 30.0)
		elif info["is_radio"] and not modal_open:
			var wg := Input.get_joy_axis(dev, 4)
			var wz := Input.get_joy_axis(dev, 5)
			if absf(wg) > 0.14:
				gimbal_pitch = clampf(gimbal_pitch - wg * 55.0 * dt, -90.0, 30.0)
			if absf(wz) > 0.14:
				zoom = clampf(zoom * (1.0 + wz * 1.15 * dt), 1.0, float(spec["max_zoom"]))
				if wz > 0.25 and cam_mode == "wide": cam_mode = "zoom"

	var pressed := input_rc.poll_pressed_buttons()
	var mapped_acts := input_rc.poll_mapped_actions(pressed)
	for act in mapped_acts:
		if act == "rth": _trigger_rth(); input_rc.rumble(0.5, 0.35, 0.15)
		elif act == "pause":
			if flight_state in ["rth", "mission"]: flight_state = "flying"
			vel = Vector3.ZERO; _show_banner(I18n.t("b_pause"), 1.4)
		elif act == "photo": _take_snapshot(); input_rc.rumble(0.25, 0.1, 0.06)
		elif act == "rec": _toggle_rec(); input_rc.rumble(0.3, 0.15, 0.08)
		elif act == "modes": _cycle_mode(); AudioFx.mode_switch()
	if input_rc.has_any_custom_button():
		return

	for b in pressed:
		if info["is_xbox"] or info["is_0810"]:
			# Proper Godot 4 JOY_BUTTON_* mapping for Xbox / Standard controllers!
			if b == JOY_BUTTON_A: _trigger_takeoff_land(); input_rc.rumble(0.35, 0.2, 0.09)
			elif b == JOY_BUTTON_B: _trigger_rth(); input_rc.rumble(0.5, 0.35, 0.15)
			elif b == JOY_BUTTON_X: _take_snapshot(); input_rc.rumble(0.25, 0.1, 0.06)
			elif b == JOY_BUTTON_Y: _toggle_rec(); input_rc.rumble(0.3, 0.15, 0.08)
			elif b == JOY_BUTTON_LEFT_SHOULDER:
				var cams := ["wide", "zoom", "thermal", "split"] if bool(spec["has_thermal"]) else ["wide", "zoom"]
				_set_cam(cams[(cams.find(cam_mode) + 1) % cams.size()])
			elif b == JOY_BUTTON_RIGHT_SHOULDER: _cycle_mode()
			elif b == JOY_BUTTON_BACK: _cycle_view()
			elif b == JOY_BUTTON_START:
				if flight_state in ["rth", "mission"]: flight_state = "flying"
				vel = Vector3.ZERO; _show_banner(I18n.t("b_pause"), 1.4)
			elif b == JOY_BUTTON_LEFT_STICK: gimbal_pitch = 0.0; _show_banner(I18n.t("b_gmb_ctr"), 1.2)
			elif b == JOY_BUTTON_RIGHT_STICK: _drop_pin()
			elif b == JOY_BUTTON_DPAD_UP:
				zoom = clampf(zoom * 1.35, 1.0, float(spec["max_zoom"]))
				if cam_mode == "wide": cam_mode = "zoom"
			elif b == JOY_BUTTON_DPAD_DOWN: zoom = clampf(zoom / 1.35, 1.0, float(spec["max_zoom"]))
			elif b == JOY_BUTTON_DPAD_LEFT: _cycle_palette()
			elif b == JOY_BUTTON_DPAD_RIGHT:
				if bool(spec["has_lrf"]): _toggle_lrf()
				else: _toggle_spotlight()
		else:
			# DJI / Radio RC button mapping matching src/app.js
			if b == 0: _take_snapshot()
			elif b == 1: _toggle_rec()
			elif b == 2: _cycle_palette()
			elif b == 3: _toggle_lrf()
			elif b == 4 or b == 8: _trigger_rth()
			elif b == 5 or b == 9:
				if flight_state in ["rth", "mission"]: flight_state = "flying"
				vel = Vector3.ZERO; _show_banner(I18n.t("b_rc_pause"), 1.4)
			elif b == 6:
				flight_mode = MODES[(MODES.find(flight_mode) + MODES.size() - 1) % MODES.size()]
				AudioFx.mode_switch()
			elif b == 7: _cycle_mode()
			elif b == 10: gimbal_pitch = 0.0; _show_banner(I18n.t("b_gmb_ctr"), 1.2)
			elif b == 11: _trigger_takeoff_land()
			elif b == 12:
				var cams2 := ["wide", "zoom", "thermal", "split"] if bool(spec["has_thermal"]) else ["wide", "zoom"]
				_set_cam(cams2[(cams2.find(cam_mode) + 1) % cams2.size()])
			elif b == 13: _drop_pin()
			elif b == 14: _toggle_spotlight()
func _ground_y() -> float:
	var base: float = DroneData.ground_clearance(spec)
	if drone_rb == null:
		return base
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3(0, 0.3, 0), Vector3(pos.x, -5.0, pos.z))
	q.exclude = [drone_rb.get_rid()]
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return base
	return maxf(base, float(hit["position"].y) + base)

func _physics_process(delta: float) -> void:
	if drone_rb == null or modal_open:
		if drone_rb != null:
			drone_rb.freeze = true
		return
	if replay_active and flight_log.size() > 0:
		drone_rb.freeze = true
		if replay_playing:
			replay_accum += delta
			if replay_accum >= 0.2:
				replay_accum = 0.0
				replay_idx += 1
				if replay_idx >= flight_log.size():
					replay_idx = flight_log.size() - 1
					replay_playing = false
		var s: Dictionary = flight_log[replay_idx]
		pos = Vector3(float(s["x"]), float(s["y"]), float(s["z"])); yaw = float(s["yaw"])
		vel = Vector3.ZERO
		drone_rb.global_position = pos
		drone_rb.rotation = Vector3(0.0, yaw, 0.0)
		return
	if instructor_freeze:
		drone_rb.freeze = true
		AudioFx.update_rotor(flight_state != "grounded", 0.0)
		return

	drone_rb.freeze = false
	if reset_grace_sec > 0.0:
		reset_grace_sec = maxf(0.0, reset_grace_sec - delta)
	var gy := _ground_y()
	var agl := maxf(0.0, drone_rb.global_position.y - gy)

	if flight_state == "crashed":
		flight_phys.step_body(drone_rb, delta, spec, flight_mode, last_sticks, agl, elapsed, wind_live, wind_dir, false)
		pos = drone_rb.global_position; vel = drone_rb.linear_velocity
		var ce := drone_rb.global_transform.basis.get_euler(EULER_ORDER_YXZ)
		pitch = ce.x; yaw = ce.y; roll = ce.z
		AudioFx.update_rotor(false, 0.0)
		return

	if flight_state == "grounded":
		if flight_phys.check_csc(last_sticks, delta):
			motors_armed_idle = not motors_armed_idle
			AudioFx.mode_switch()
			_show_banner(I18n.t("b_csc_arm") if motors_armed_idle else I18n.t("b_csc_disarm"), 1.8)
		if float(last_sticks.get("ly", 0.0)) > 0.5:
			motors_armed_idle = true
			flight_state = "flying"
		else:
			flight_phys.step_body(drone_rb, delta, spec, flight_mode, last_sticks, 0.0, elapsed, wind_live, wind_dir, false)
			flight_phys.update_motors_from_state(delta, spec, false, motors_armed_idle, 0.0, last_sticks)
			pos = drone_rb.global_position; vel = drone_rb.linear_velocity
			var ge := drone_rb.global_transform.basis.get_euler(EULER_ORDER_YXZ)
			pitch = ge.x; yaw = ge.y; roll = ge.z
			AudioFx.update_motors(flight_phys.motor_cmd, flight_phys.motor_health)
			battery_pct = flight_phys.battery_pct; voltage_v = flight_phys.voltage_v; current_a = flight_phys.current_a
			return

	for i in range(4):
		flight_phys.motor_health[i] = dmg_sys.motor_health_for(i)

	var target_vel_override := Vector3(999, 999, 999)
	if poi_active and poi_target.has("pos"):
		poi_angle += delta * 0.42
		var tp: Vector3 = poi_target["pos"]
		var target := Vector3(tp.x + cos(poi_angle) * 16.0, maxf(10.0, tp.y + 8.0), tp.z + sin(poi_angle) * 16.0)
		target_vel_override = (target - drone_rb.global_position) * 2.1
		gimbal_pitch = clampf(rad_to_deg(atan2(tp.y - drone_rb.global_position.y, Vector2(tp.x - drone_rb.global_position.x, tp.z - drone_rb.global_position.z).length())), -90.0, 20.0)
	elif flight_state == "taking_off":
		if drone_rb.global_position.y < gy + 4.0:
			target_vel_override = Vector3(0.0, 2.6, 0.0)
		else:
			flight_state = "flying"
	elif flight_state == "landing":
		target_vel_override = Vector3(-drone_rb.linear_velocity.x * 0.3, -2.2 if agl > 2.5 else -0.9, -drone_rb.linear_velocity.z * 0.3)
		if agl <= 0.12 and absf(drone_rb.linear_velocity.y) < 0.45:
			flight_state = "grounded"; motors_armed_idle = false
			_show_banner(I18n.t("b_touchdown"), 2.0)
	elif flight_state == "rth":
		var dhome := Vector2(drone_rb.global_position.x, drone_rb.global_position.z).length()
		if rth_phase == "climb":
			target_vel_override = Vector3(0.0, minf(4.5, (float(spec["rth_alt"]) - drone_rb.global_position.y) * 1.2 + 0.8), 0.0)
			if drone_rb.global_position.y >= float(spec["rth_alt"]) - 0.5: rth_phase = "cruise"
		elif rth_phase == "cruise":
			if dhome < 0.8:
				rth_phase = "descend"; target_vel_override = Vector3.ZERO
			else:
				var spd := minf(10.0, dhome * 0.9 + 1.5)
				target_vel_override = Vector3((-drone_rb.global_position.x / dhome) * spd, 4.2 if float(obs["f"]) < 10.0 else (float(spec["rth_alt"]) - drone_rb.global_position.y) * 1.2, (-drone_rb.global_position.z / dhome) * spd)
		else:
			target_vel_override = Vector3(-drone_rb.global_position.x * 1.5, -2.8 if agl > 3.0 else -1.0, -drone_rb.global_position.z * 1.5)
			if agl <= 0.12:
				flight_state = "grounded"; motors_armed_idle = false; _show_banner(I18n.t("b_rth_done"), 2.8)
	elif flight_state == "mission":
		if wp_index >= waypoints.size():
			flight_state = "flying"; _show_banner(I18n.t("b_mdone"), 3.0)
		else:
			var wp: Vector3 = waypoints[wp_index]
			var diff := wp - drone_rb.global_position
			if diff.length() < 1.3:
				wp_index += 1
			else:
				target_vel_override = diff.normalized() * minf(8.0, diff.length() * 0.8 + 1.5)
	elif terrain_follow and drone_rb.global_position.y < gy + 8.5:
		last_sticks["ly"] = maxf(float(last_sticks.get("ly", 0.0)), 0.35)
	elif flight_phys.batt_alert_level >= 4 and flight_phys.batt_config != null and bool(flight_phys.batt_config.danger_auto_descend) and flight_state == "flying":
		# Level 4 protection: controlled descent without abrupt motor cutoff
		target_vel_override = Vector3(0.0, -1.2 if agl > 2.5 else -0.6, 0.0)
		if agl <= 0.14 and absf(drone_rb.linear_velocity.y) < 0.45:
			flight_state = "grounded"; motors_armed_idle = false
			_show_banner("⚠ LANDING — DANGER VOLTAGE", 3.0)

	# Sync nav sensors (GPS @ 10Hz + delay, Baro @ 50Hz + IMU fusion) for cascaded hold loops
	if flight_phys.imu_sensors != sensors:
		flight_phys.imu_sensors = sensors
	var occ_nav := (drone_rb.global_position.x < -20.0 and drone_rb.global_position.z > 20.0 and drone_rb.global_position.y < 14.0)
	sensors.update_nav(delta, drone_rb.global_position, drone_rb.linear_velocity, spec, Vector2(-7.6, -4.8), occ_nav, gps_failed_sim, false, flight_phys.nav_config)

	# Run true 240 Hz RigidBody3D quadrotor dynamics via SimulationManager
	prev_lin_vel = drone_rb.linear_velocity
	sim_mgr.step(drone_rb, delta, spec, flight_mode, last_sticks, agl, wind_live, wind_dir, true, target_vel_override)

	# Read back true RigidBody3D state
	pos = drone_rb.global_position
	vel = drone_rb.linear_velocity
	var eul := drone_rb.global_transform.basis.get_euler(EULER_ORDER_YXZ)
	pitch = eul.x; yaw = eul.y; roll = eul.z

	# NFZ Geofence boundary brake
	var nfz: Vector2 = world["nfz_pos"]
	var nr: float = float(world["nfz_r"])
	var dn := Vector2(pos.x - nfz.x, pos.z - nfz.y)
	if dn.length() < nr + 1.2:
		var push := dn.normalized() * (nr + 1.2)
		drone_rb.global_position = Vector3(nfz.x + push.x, pos.y, nfz.y + push.y)
		drone_rb.linear_velocity *= 0.2
		pos = drone_rb.global_position; vel = drone_rb.linear_velocity
		_show_banner(I18n.t("b_nfz"), 2.0)

	# APAS obstacle braking (all 4 horizontal directions; disabled = pure Jolt physical collision)
	if obs_brake_on and flight_state == "flying" and flight_mode in ["cine", "normal"]:
		var fdir_b := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var rdir_b := Vector3(cos(yaw), 0.0, -sin(yaw))
		var apas_brk := false
		if float(obs["f"]) < 4.5 and vel.dot(fdir_b) > 0.5:
			apas_brk = true
		elif float(obs["b"]) < 4.5 and vel.dot(-fdir_b) > 0.5:
			apas_brk = true
		elif float(obs["r"]) < 4.5 and vel.dot(rdir_b) > 0.5:
			apas_brk = true
		elif float(obs["l"]) < 4.5 and vel.dot(-rdir_b) > 0.5:
			apas_brk = true
		if apas_brk:
			drone_rb.linear_velocity.x *= 0.65; drone_rb.linear_velocity.z *= 0.65
			vel = drone_rb.linear_velocity
			_show_banner(I18n.t("b_apas_brk"), 1.2)

	if pos.y <= gy + 0.08 and float(last_sticks.get("ly", 0.0)) < -0.8:
		flight_state = "grounded"; motors_armed_idle = false

	_update_obstacles()
	if course_mgr.active:
		var st_c := course_mgr.step(delta, drone_rb.global_position, flight_state == "grounded")
		if course_hud_lbl != null and course_hud != null and course_hud.visible:
			if st_c == "countdown":
				course_hud_lbl.text = "%s: %d..." % [_course_tr("DÉPART", "START", "انطلاق"), int(ceil(course_mgr.countdown_s))]
			else:
				course_hud_lbl.text = "%.2fs (+%.0fs)  |  %d/%d  |  %s: %d" % [
					course_mgr.raw_time, course_mgr.penalty_time,
					mini(course_mgr.next_idx + 1, course_mgr.obstacles.size()), course_mgr.obstacles.size(),
					_course_tr("Chocs", "Hits", "اصطدام"), course_mgr.collisions
				]
		if st_c == "finished":
			_on_course_finished()
	var min_o := minf(minf(obs["f"], obs["b"]), minf(obs["l"], obs["r"]))
	min_obs_seen = minf(min_obs_seen, min_o)
	AudioFx.tick_proximity(min_o)
	AudioFx.update_motors(flight_phys.motor_cmd, flight_phys.motor_health)

	battery_pct = flight_phys.battery_pct
	voltage_v = flight_phys.voltage_v
	current_a = flight_phys.current_a
	last_sp_vel = flight_phys.dbg_state["sp_vel"]
	last_sp_att = flight_phys.dbg_state["sp_att"]

	# 5 Hz telemetry log via FlightRecorder with sticks & error timeline
	if flight_state != "grounded" and flight_state != "crashed" and not replay_active:
		flight_elapsed_sec += delta
		sim_mgr.recorder.record_step(delta, func(t_s: float) -> Dictionary:
			log_time = t_s
			var gps := DroneData.world_to_latlon(pos)
			var err_tag := ""
			if minf(minf(obs["f"], obs["b"]), minf(obs["l"], obs["r"])) < 3.2:
				err_tag = "PROX OBSTACLE"
			elif battery_pct < 20.0:
				err_tag = "BATT FAIBLE"
			elif flight_phys.icing_level > 0.35:
				err_tag = "GIVRAGE"
			elif signal_pct <= 15:
				err_tag = "SIGNAL FAIBLE"
			return {
				"t": t_s, "x": pos.x, "y": pos.y, "z": pos.z, "yaw": yaw,
				"lat": gps["lat"], "lon": gps["lon"], "alt": pos.y - gy, "hspd": Vector2(vel.x, vel.z).length(),
				"batt": battery_pct, "volt": voltage_v, "mode": flight_mode,
				"lx": float(last_sticks.get("lx", 0.0)), "ly": float(last_sticks.get("ly", 0.0)),
				"rx": float(last_sticks.get("rx", 0.0)), "ry": float(last_sticks.get("ry", 0.0)),
				"err": err_tag,
			}
		)

func _update_obstacles() -> void:
	# Proximity sensors only (f/b/l/r/d); real collisions & damage are handled by Jolt RigidBody3D + _on_drone_body_entered.
	obs = {"f": 99.0, "b": 99.0, "l": 99.0, "r": 99.0, "u": 99.0, "d": maxf(0.0, pos.y - DroneData.ground_clearance(spec))}
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var rgt := Vector2(cos(yaw), -sin(yaw))
	for b in world["obstacles"]:
		var box: AABB = b
		if pos.y > box.end.y + 0.8 or pos.y < box.position.y - 0.8: continue
		var cx := clampf(pos.x, box.position.x, box.end.x)
		var cz := clampf(pos.z, box.position.z, box.end.z)
		var dv := Vector2(cx - pos.x, cz - pos.z)
		var dist := dv.length()
		if dist < 30.0 and dist > 0.01:
			var df := dv.dot(fwd) / dist
			var dr := dv.dot(rgt) / dist
			if df > 0.55: obs["f"] = minf(obs["f"], dist)
			elif df < -0.55: obs["b"] = minf(obs["b"], dist)
			if dr > 0.55: obs["r"] = minf(obs["r"], dist)
			elif dr < -0.55: obs["l"] = minf(obs["l"], dist)

func _update_world_fx(dt: float) -> void:
	for tb in world["turbines"]: (tb as Node3D).rotation.z -= (0.3 + wind_live * 0.2) * dt
	var car: Node3D = world["car"]
	car.position.x += 7.2 * dt
	if car.position.x > 105.0: car.position.x = -95.0
	for tc in world["tree_crowns"]:
		(tc["node"] as Node3D).rotation.z = sin(elapsed * 1.6 + float(tc["phase"])) * minf(0.08, 0.01 + wind_live * 0.004)
	for hk in world["hikers"]:
		HumanIkBuilderScript.update_terrain_ik(hk, elapsed, float(hk["phase"]), false)
	var fr := sin(elapsed * 12.0) > 0.0
	(world["bar_r"] as MeshInstance3D).visible = fr
	(world["bar_b"] as MeshInstance3D).visible = not fr
	(world["fire"] as Node3D).scale = Vector3(1.0, 0.9 + sin(elapsed * 14.0) * 0.16, 1.0)
	(world["fire_light"] as OmniLight3D).light_energy = 2.2 + sin(elapsed * 16.0) * 0.65
	for cl in world["clouds"]:
		var cln: Node3D = cl
		cln.position.x += cos(wind_dir) * (0.4 + wind_live * 0.22) * dt
		cln.position.z += sin(wind_dir) * (0.4 + wind_live * 0.22) * dt
		if cln.position.x > 520.0: cln.position.x = -520.0
		if cln.position.z > 520.0: cln.position.z = -520.0
	for sp in world["smoke_puffs"]:
		var age := fmod(float(sp["phase"]) + elapsed * 0.14, 1.0)
		var sn: Node3D = sp["node"]
		sn.position = Vector3(49.5 + cos(wind_dir) * age * (2.2 + wind_live * 0.45), 1.4 + age * 8.5, 43.0 + sin(wind_dir) * age * (2.2 + wind_live * 0.45))
		sn.scale = Vector3.ONE * (0.55 + age * 2.1)
	var b_pulse := sin(elapsed * 3.0) > -0.2
	for bi in range((world["pad_beacons"] as Array).size()):
		(world["pad_beacons"][bi] as Node3D).visible = b_pulse or (bi % 2 == 1)
	# Unified WeatherSystem progressive transitions (sun, sky, clouds, fog, rain/snow/storm, wetness & drying)
	if weather_sys != null:
		var wres: Dictionary = weather_sys.update(dt, wind_live, wind_dir, env, sun, rim_light, sky_mat, vol_sky_mat, world, cam_mode, graphics_quality, exposure_scale)
		wetness_live = float(wres["wetness"])
		fog_target = float(wres["fog_target"])
		_tod_base_exposure = float(wres["base_exposure"])
		var r_amt := float(wres.get("rain", 0.0))
		var s_amt := float(wres.get("snow", 0.0))
		if rain_mm != null:
			rain_mm.visible = (r_amt > 0.05)
		if snow_mm != null:
			snow_mm.visible = (s_amt > 0.05)
			if snow_mm.visible:
				var smm := snow_mm.multimesh
				for si in range(320):
					var p := rain_pts[si]
					p.y = fposmod(p.y - dt * 2.8, 22.0)
					p.x = fposmod(p.x + cos(wind_dir) * wind_live * 0.45 * dt + 22.0, 44.0) - 22.0
					p.z = fposmod(p.z + sin(wind_dir) * wind_live * 0.45 * dt + 22.0, 44.0) - 22.0
					rain_pts[si] = p
					smm.set_instance_transform(si, Transform3D(Basis(), pos + p - Vector3(0, 10, 0)))
	if world.has("terrain_mat") and cam_mode != "thermal":
		(world["terrain_mat"] as ShaderMaterial).set_shader_parameter("wetness", wetness_live)
	if cam_mode != "thermal":
		for wm_entry in world.get("wet_mats", []):
			var wm: StandardMaterial3D = wm_entry["mat"]
			var br: float = float(wm_entry["base_r"])
			var bc: Color = wm_entry["base_col"]
			wm.roughness = lerpf(br, 0.14, wetness_live)
			wm.metallic = lerpf(float(wm_entry.get("base_m", 0.02)), 0.18, wetness_live)
			wm.albedo_color = bc.darkened(wetness_live * 0.28)
		for pd in world.get("puddle_mats", []):
			var pn: Node3D = pd["node"]
			var pmat: StandardMaterial3D = pd["mat"]
			pn.visible = wetness_live > 0.08
			pmat.albedo_color.a = wetness_live * 0.68

	# Sync wind strength into MultiMesh grass shader
	if world.has("wind_veg_mat"):
		(world["wind_veg_mat"] as ShaderMaterial).set_shader_parameter("wind_strength", clampf(0.18 + wind_live * 0.09, 0.1, 1.4))

	# Dynamic night lighting (streetlights, lit windows, beacons; skip heavy OmniLights in LOW preset)
	var is_dark := (time_of_day == "night" or time_of_day == "dusk" or (day_cycle_on and sin(day_cycle_angle) < 0.15))
	for nl in world.get("night_lights", []):
		var lgt: Light3D = nl
		lgt.visible = is_dark and graphics_quality != "low" and cam_mode != "thermal"
	for ne in world.get("night_emissives", []):
		var mat_e: StandardMaterial3D = ne["mat"]
		mat_e.emission_energy_multiplier = float(ne["night_e"]) if is_dark else float(ne.get("day_e", 0.0))

	# Rotor downwash dust near ground (AGL < 3.5 m)
	var agl_d := maxf(0.0, pos.y - DroneData.ground_clearance(spec))
	if dust_mm != null:
		dust_mm.visible = (flight_state != "grounded" and flight_state != "crashed" and agl_d < 3.6 and wetness_live < 0.6)
		if dust_mm.visible:
			var dmm := dust_mm.multimesh
			var wash := clampf(1.0 - agl_d / 3.6, 0.15, 1.0)
			for di in range(48):
				var age := fmod(dust_phases[di] + elapsed * (0.9 + wash * 0.7), 1.0)
				var ang := float(di) * 2.399 + elapsed * 1.4
				var rr := 0.45 + age * (2.8 + wash * 1.6)
				var sc_d := (1.0 - age) * (0.6 + wash * 0.9)
				dmm.set_instance_transform(di, Transform3D(Basis().scaled(Vector3.ONE * sc_d), Vector3(pos.x + cos(ang) * rr, 0.12 + age * 0.75, pos.z + sin(ang) * rr)))

	# Moving vehicles & pedestrians on defined routes
	for mv in world.get("anim_vehicles", []):
		var vn: Node3D = mv["node"]
		var route: String = str(mv["route"])
		var spd_v: float = float(mv["spd"])
		var t_v := fmod(elapsed * spd_v + float(mv.get("phase", 0.0)), 1.0)
		if route == "circle":
			var ang_v := t_v * TAU
			var ctr: Vector3 = mv["center"]
			var rad_v: float = float(mv["rad"])
			vn.position = Vector3(ctr.x + cos(ang_v) * rad_v, ctr.y, ctr.z + sin(ang_v) * rad_v)
			vn.rotation.y = -ang_v + float(mv.get("yaw_off", 0.0))
		elif route == "line":
			var p0: Vector3 = mv["p0"]
			var p1: Vector3 = mv["p1"]
			var ping := 1.0 - absf(t_v * 2.0 - 1.0)
			vn.position = p0.lerp(p1, ping)
			var dir_v := (p1 - p0) * (1.0 if t_v < 0.5 else -1.0)
			if dir_v.length() > 0.01:
				vn.rotation.y = atan2(dir_v.x, dir_v.z) + float(mv.get("yaw_off", 0.0))
	for mp in world.get("anim_people", []):
		var pn: Node3D = mp["node"]
		var p0p: Vector3 = mp["p0"]
		var p1p: Vector3 = mp["p1"]
		var tp := fmod(elapsed * float(mp["spd"]) + float(mp.get("phase", 0.0)), 1.0)
		var ping_p := 1.0 - absf(tp * 2.0 - 1.0)
		var pos_x := lerpf(p0p.x, p1p.x, ping_p)
		var pos_z := lerpf(p0p.z, p1p.z, ping_p)
		var base_y := maxf(lerpf(p0p.y, p1p.y, ping_p), WorldFx.terrain_height(pos_x, pos_z))
		pn.position = Vector3(pos_x, base_y, pos_z)
		var dp := (p1p - p0p) * (1.0 if tp < 0.5 else -1.0)
		if dp.length() > 0.01:
			pn.rotation.y = atan2(dp.x, dp.z)
		HumanIkBuilderScript.update_terrain_ik(mp, elapsed, float(mp.get("phase", 0.0)) * 6.28, true)
	if world.has("props_data"):
		var pd: Dictionary = world["props_data"]
		for cy in pd.get("anim_cyclists", []):
			var cn: Node3D = cy["node"]
			var t_c := fmod(elapsed * float(cy["spd"]), 1.0)
			var ping_c := 1.0 - absf(t_c * 2.0 - 1.0)
			cn.position = (cy["p0"] as Vector3).lerp(cy["p1"] as Vector3, ping_c)
			cn.rotation.y = PI * 0.5 if t_c < 0.5 else -PI * 0.5
		for hr in pd.get("anim_helis", []):
			(hr as Node3D).rotation.y += dt * 4.5

	if rain_mm.visible:
		var rmm := rain_mm.multimesh
		for i in range(rain_pts.size()):
			var p: Vector3 = rain_pts[i]
			p.y -= 28.0 * dt
			if p.y < 0.0: p.y = 36.0
			rain_pts[i] = p
			rmm.set_instance_transform(i, Transform3D(Basis(), pos + p - Vector3(0, 12, 0)))

func _update_drone_visuals(dt: float) -> void:
	if drone_rb == null:
		return
	var r: Node3D = drone_model["root"]
	r.position = Vector3.ZERO; r.rotation = Vector3.ZERO
	var tilt_n: Node3D = drone_model["tilt"]
	# Coherent RPM-coupled frame vibration when a motor/prop is damaged or in VRS
	var vib := flight_phys.vibration_amp
	if vib > 0.04 and flight_state != "crashed":
		tilt_n.rotation = Vector3(sin(elapsed * 58.0) * vib * 0.045, 0.0, cos(elapsed * 63.0) * vib * 0.045)
	else:
		tilt_n.rotation = Vector3.ZERO
	var target_g_q := Quaternion(Vector3.RIGHT, deg_to_rad(gimbal_pitch))
	gimbal_quat = target_g_q if dt <= 0.0 else gimbal_quat.slerp(target_g_q, clampf(dt * 14.0, 0.0, 1.0))
	(drone_model["gimbal"] as Node3D).basis = Basis(gimbal_quat)
	for i in range((drone_model["rotors"] as Array).size()):
		var rot: Dictionary = drone_model["rotors"][i]
		var cmd: float = float(flight_phys.motor_cmd[i]) if i < flight_phys.motor_cmd.size() else 0.0
		var v_dir: float = float(rot["dir"]) # FL=-1(CW), FR=+1(CCW), RR=-1(CW), RL=+1(CCW)
		if cmd > 0.005 and flight_state != "crashed":
			(rot["node"] as Node3D).rotation.y += cmd * 44.0 * v_dir * dt
		# Progressive crossfade: solid blades -> translucent motion-blur disc with RPM
		var blade_a := clampf(1.0 - smoothstep(0.22, 0.78, cmd) * 0.82, 0.18, 1.0)
		var disc_a := clampf(smoothstep(0.16, 0.72, cmd) * 0.90, 0.0, 0.90)
		var b_mat: StandardMaterial3D = rot.get("blade_mat")
		var d_mat: StandardMaterial3D = rot.get("disc_mat")
		if b_mat != null: b_mat.albedo_color.a = blade_a
		if d_mat != null: d_mat.albedo_color.a = disc_a
		(rot["disc"] as Node3D).visible = (disc_a > 0.02 and flight_state != "crashed")
	(drone_model["strobe"] as Node3D).visible = sin(elapsed * 7.0) > 0.75
	if drone_model.has("ground_shadow"):
		var gs: MeshInstance3D = drone_model["ground_shadow"]
		var gs_mat: StandardMaterial3D = drone_model["shadow_mat"]
		var gy_s := maxf(0.0, WorldFx.terrain_height(pos.x, pos.z))
		var agl_s := maxf(0.0, pos.y - gy_s)
		gs.global_position = Vector3(pos.x, gy_s + 0.04, pos.z)
		gs.global_rotation = Vector3.ZERO
		var sc_s := clampf(1.0 + agl_s * 0.12, 1.0, 2.4)
		gs.scale = Vector3(sc_s, 1.0, sc_s)
		gs.visible = (agl_s < 14.0 and cam_mode != "thermal")
		gs_mat.albedo_color.a = clampf(1.0 - agl_s / 14.0, 0.0, 1.0)
	if pid_dbg_panel != null and pid_dbg_panel.visible and pid_dbg_ctrl != null:
		pid_dbg_ctrl.queue_redraw()

func _draw_pid_debug() -> void:
	var f := ThemeDB.fallback_font
	var w := pid_dbg_ctrl.size.x
	var pp := flight_phys._ensure_pid()
	var y := 12.0
	pid_dbg_ctrl.draw_string(f, Vector2(2, y), "PID %s · %s · %s" % [pp.profile_id.to_upper(), flight_mode.to_upper(), "HOLD" if flight_phys.pos_hold_active else ("IDLE" if motors_armed_idle and flight_state == "grounded" else flight_state.to_upper())], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.28, 0.82, 1.0))
	y += 15.0
	var ev := last_sp_vel - vel
	pid_dbg_ctrl.draw_string(f, Vector2(2, y), "VEL  SP:(%.1f,%.1f,%.1f) ERR:(%.1f,%.1f,%.1f)" % [last_sp_vel.x, last_sp_vel.y, last_sp_vel.z, ev.x, ev.y, ev.z], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.84, 0.92, 1.0))
	y += 13.0
	var m_p := rad_to_deg(pitch); var m_r := rad_to_deg(roll)
	pid_dbg_ctrl.draw_string(f, Vector2(2, y), "ATT  SP:(%+.1f°,%+.1f°) MES:(%+.1f°,%+.1f°)" % [last_sp_att.x, last_sp_att.y, m_p, m_r], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.84, 0.92, 1.0))
	y += 13.0
	pid_dbg_ctrl.draw_string(f, Vector2(2, y), "MIX  SAT:%d%%  YAW_PRIO:%s  VIB:%d%%" % [int(flight_phys.mixer_saturation * 100.0), I18n.t("pid_limited") if flight_phys.yaw_reduced else I18n.t("ok"), int(flight_phys.vibration_amp * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.98, 0.72, 0.22) if flight_phys.yaw_reduced or flight_phys.vibration_amp > 0.2 else Color(0.45, 0.94, 0.62))
	y += 14.0
	pid_dbg_ctrl.draw_line(Vector2(0, y - 4), Vector2(w, y - 4), Color(0.28, 0.44, 0.62, 0.5), 1.0)
	var labels := ["M1 FL CW ", "M2 FR CCW", "M3 RR CW ", "M4 RL CCW"]
	for i in range(4):
		var cmd: float = float(flight_phys.motor_cmd[i]) if i < flight_phys.motor_cmd.size() else 0.0
		var rpm: float = float(flight_phys.motor_rpm[i]) if i < flight_phys.motor_rpm.size() else 0.0
		var hlth: float = float(flight_phys.motor_health[i]) if i < flight_phys.motor_health.size() else 1.0
		var ry := y + float(i) * 26.0
		pid_dbg_ctrl.draw_string(f, Vector2(2, ry + 11), "%s  %4.0f RPM  %d%%" % [labels[i], rpm, int(hlth * 100.0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.96, 0.35, 0.35) if hlth < 0.8 else Color(0.88, 0.95, 1.0))
		pid_dbg_ctrl.draw_rect(Rect2(2, ry + 15, w - 6, 6), Color(0.08, 0.12, 0.18))
		var bar_c := Color(0.96, 0.28, 0.28) if hlth < 0.5 else (Color(0.98, 0.72, 0.18) if cmd > 0.86 else Color(0.20, 0.84, 0.52))
		pid_dbg_ctrl.draw_rect(Rect2(2, ry + 15, (w - 6) * clampf(cmd, 0.0, 1.0), 6), bar_c)
	var fy := y + 114.0
	pid_dbg_ctrl.draw_string(f, Vector2(2, fy), "PID KP_V:%.2f KP_A:%.2f KP_R:%.2f LPF:%dHz" % [pp.kp_vel, pp.kp_att, pp.kp_rate, int(pp.d_lpf_hz)], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.58, 0.74, 0.90))
	pid_dbg_ctrl.draw_string(f, Vector2(2, fy + 12), I18n.t("pid_csc_hint"), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.65, 0.80, 0.92))

func _update_camera(dt: float) -> void:
	var ext := (view_mode != "fpv")
	(drone_model["root"] as Node3D).visible = ext
	if drone_model.has("root") and is_instance_valid(drone_model["root"]):
		(drone_model["root"] as Node3D).visible = (view_mode != "fpv")
	var target_q := cam_quat
	zoom_live = zoom if dt <= 0.0 else lerpf(zoom_live, zoom, clampf(dt * 8.0, 0.0, 1.0))
	if view_mode == "fpv":
		var gpos := pos + ((spec["gimbal_offset"] as Vector3) + Vector3(0.0, 0.08, -0.58)).rotated(Vector3.UP, yaw)
		cam.global_position = Vector3(gpos.x, maxf(gpos.y, 0.65), gpos.z)
		var q_yaw := Quaternion(Vector3.UP, yaw)
		var q_pitch := Quaternion(Vector3.RIGHT, deg_to_rad(gimbal_pitch))
		var q_roll := Quaternion(Vector3.FORWARD, -(roll * 0.8 if gimbal_mode == "fpv" else 0.0))
		target_q = (q_yaw * q_pitch * q_roll).normalized()
		var sensor_fov := float(spec["base_fov"])
		if cam_mode == "thermal":
			var th_fov := 40.6 if (drone_id == "m350rtk" and m350_payload_id == "h20t") else (45.2 if (drone_id == "m350rtk" and m350_payload_id == "h30t") else 48.0)
			sensor_fov = th_fov / minf(zoom_live, 8.0)
		elif cam_mode != "wide":
			sensor_fov = float(spec["base_fov"]) / zoom_live
		cam.fov = maxf(1.8, sensor_fov)
	elif view_mode == "orbit":
		var off := Vector3(sin(orbit_yaw) * cos(orbit_pitch), sin(orbit_pitch), cos(orbit_yaw) * cos(orbit_pitch)) * orbit_dist
		cam.global_position = pos + off
		var dir := (pos - cam.global_position).normalized()
		if dir.length_squared() > 0.0001 and absf(dir.dot(Vector3.UP)) < 0.999:
			target_q = Basis.looking_at(dir, Vector3.UP).get_rotation_quaternion()
		cam.fov = 58.0
	else:
		var off := (spec["chase_offset"] as Vector3).rotated(Vector3.UP, yaw)
		chase_pos = chase_pos.lerp(pos + off, 0.14)
		cam.global_position = chase_pos
		var dir := ((pos - Vector3(0, 0.1, 0)) - cam.global_position).normalized()
		if dir.length_squared() > 0.0001 and absf(dir.dot(Vector3.UP)) < 0.999:
			target_q = Basis.looking_at(dir, Vector3.UP).get_rotation_quaternion()
		cam.fov = 58.0
	cam_quat = target_q if dt <= 0.0 else cam_quat.slerp(target_q, clampf(dt * 16.0, 0.0, 1.0))
	cam.global_transform.basis = Basis(cam_quat)

func _update_camera_fx(dt: float) -> void:
	var is_fpv := (view_mode == "fpv")
	var is_therm := (cam_mode == "thermal")
	if cam_attrs != null:
		cam_attrs.auto_exposure_enabled = cam_auto_exp and not is_therm
		var use_dof := cam_dof_enabled and is_fpv and not is_therm
		if use_dof and get_world_3d() != null and get_world_3d().direct_space_state != null:
			var from_p := cam.global_position
			var to_p := from_p - cam.global_transform.basis.z * 280.0
			var rq := PhysicsRayQueryParameters3D.create(from_p, to_p)
			if drone_rb != null:
				rq.exclude = [drone_rb.get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(rq)
			var target_d := from_p.distance_to(hit["position"]) if not hit.is_empty() else 120.0
			_af_dist = target_d if dt <= 0.0 else lerpf(_af_dist, target_d, clampf(dt * 6.0, 0.0, 1.0))
		cam_attrs.dof_blur_far_enabled = use_dof
		cam_attrs.dof_blur_far_distance = _af_dist + maxf(16.0, _af_dist * 0.60)
		cam_attrs.dof_blur_far_transition = maxf(12.0, _af_dist * 0.45)
		cam_attrs.dof_blur_amount = 0.055
	if cam_fx_overlay != null and cam_fx_mat != null:
		var drops := wetness_live if (cam_lens_drops_enabled and is_fpv and not is_therm and weather in ["rain", "storm"]) else 0.0
		var rf_n := clampf((75.0 - float(signal_pct)) / 75.0, 0.0, 1.0) if (cam_rf_noise_enabled and is_fpv and signal_pct < 75) else 0.0
		cam_fx_overlay.visible = (drops > 0.01 or rf_n > 0.01)
		if cam_fx_overlay.visible:
			cam_fx_mat.set_shader_parameter("rain_drops", drops)
			cam_fx_mat.set_shader_parameter("rf_noise", rf_n)

func _update_planar_reflection() -> void:
	if refl_vp == null or refl_cam == null or world == null or not world.has("water_mat"):
		return
	var wmat: ShaderMaterial = world["water_mat"]
	var wpos: Vector3 = world.get("water_pos", Vector3(0.0, -0.35, 128.0))
	var near_water := cam.global_position.distance_to(wpos) < 165.0
	if graphics_quality == "low" or cam_mode == "thermal" or not near_water:
		refl_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		wmat.set_shader_parameter("use_planar_refl", 0.0)
		return
	var target_sz := Vector2i(512, 288) if graphics_quality == "ultra" else Vector2i(256, 144)
	if refl_vp.size != target_sz:
		refl_vp.size = target_sz
	refl_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	wmat.set_shader_parameter("planar_refl_tex", refl_vp.get_texture())
	wmat.set_shader_parameter("use_planar_refl", 1.0)
	var wy := wpos.y
	var cp := cam.global_position
	refl_cam.global_position = Vector3(cp.x, 2.0 * wy - cp.y, cp.z)
	var fwd := -cam.global_transform.basis.z
	fwd.y = -fwd.y
	if fwd.length_squared() > 0.0001 and absf(fwd.normalized().dot(Vector3.UP)) < 0.999:
		refl_cam.global_transform.basis = Basis.looking_at(fwd.normalized(), Vector3.UP)
	refl_cam.fov = cam.fov

	# Update split-screen thermal SubViewport camera only when active
	if split_vp != null and split_cam != null and cam_mode == "split":
		if split_vp.world_3d != get_viewport().world_3d:
			split_vp.world_3d = get_viewport().world_3d
		split_cam.global_transform = cam.global_transform
		split_cam.fov = maxf(4.5, float(spec["base_fov"]) / minf(zoom, 8.0))

func _set_node_render_layer(n: Node, layer_mask: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = layer_mask
	for ch in n.get_children():
		_set_node_render_layer(ch, layer_mask)

func _setup_rc_stream_viewport() -> void:
	rc_vp = SubViewport.new()
	rc_vp.size = rc_stream_res
	rc_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	rc_vp.own_world_3d = false
	rc_cam = Camera3D.new()
	rc_cam.cull_mask = 0xFFFFD # Exclude layer 2 (drone mesh) so RC sees only the world
	rc_cam.far = 1800.0
	rc_vp.add_child(rc_cam)
	add_child(rc_vp)
	rc_stream_server.set_jpeg_quality(rc_stream_quality)
	rc_stream_server.start(8080)

func _update_rc_stream(dt: float) -> void:
	if not rc_stream_server.is_running():
		return
	rc_stream_server.poll()

	for cmd in rc_stream_server.pop_commands():
		if cmd.has("cam"):
			var cm := str(cmd["cam"])
			if cm == "thermal" and not bool(spec.get("has_thermal", false)):
				continue
			if cm in ["wide", "zoom", "thermal"]:
				_set_cam(cm)

	var active_clients := rc_stream_server.has_stream_clients()
	if rc_vp != null:
		rc_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active_clients else SubViewport.UPDATE_DISABLED
		if active_clients and rc_cam != null:
			if rc_vp.world_3d != get_viewport().world_3d:
				rc_vp.world_3d = get_viewport().world_3d
			var gpos := pos + ((spec["gimbal_offset"] as Vector3) + Vector3(0.0, 0.08, -0.58)).rotated(Vector3.UP, yaw)
			rc_cam.global_position = Vector3(gpos.x, maxf(gpos.y, 0.65), gpos.z)
			rc_cam.rotation = Vector3(deg_to_rad(gimbal_pitch), yaw, roll * 0.8 if gimbal_mode == "fpv" else 0.0)
			rc_cam.fov = maxf(2.5, float(spec["base_fov"]) / (1.0 if cam_mode == "wide" else zoom))

	rc_stream_accum += dt
	var interval := 1.0 / maxf(10.0, rc_stream_fps)
	if active_clients and rc_stream_accum >= interval:
		rc_stream_accum = fmod(rc_stream_accum, interval)
		var alert_txt := ""
		if input_rc.disconnect_failsafe_active:
			alert_txt = "MANETTE DÉCONNECTÉE — STATIONNAIRE"
		elif battery_pct < 20.0:
			alert_txt = "BATTERIE FAIBLE (%.0f%%)" % battery_pct
		elif banner_timer > 0.0 and banner_lbl != null and banner_lbl.text != "":
			alert_txt = banner_lbl.text
		rc_stream_server.set_telemetry({
			"drone": str(spec.get("name", drone_id)),
			"mode": flight_mode,
			"state": flight_state,
			"rec": recording,
			"rtk": rtk_status,
			"sats": sensors.gps_sats,
			"sig": signal_pct,
			"batt": battery_pct,
			"volt": voltage_v,
			"alt": maxf(0.0, pos.y - DroneData.ground_clearance(spec)),
			"dist": Vector2(pos.x, pos.z).length(),
			"hspd": Vector2(vel.x, vel.z).length(),
			"vspd": vel.y,
			"gimbal": gimbal_pitch,
			"x": pos.x,
			"z": pos.z,
			"yaw": yaw,
			"cam_mode": cam_mode,
			"has_thermal": bool(spec.get("has_thermal", false)),
			"alert": alert_txt,
		})
		if rc_vp != null and not rc_stream_server.is_encoder_busy():
			var tex := rc_vp.get_texture()
			if tex != null:
				var img := tex.get_image()
				if img != null and not img.is_empty():
					rc_stream_server.submit_image(img)

func _update_sensors(dt: float) -> void:
	# LRF beam (simple ground/nearest target projection)
	if lrf_on and bool(spec["has_lrf"]):
		var dir := -cam.global_transform.basis.z
		var dist := 60.0
		if dir.y < -0.05: dist = minf(float(spec["lrf_max_m"]), maxf(2.0, -cam.global_position.y / dir.y))
		var hit := cam.global_position + dir * dist
		lrf_dot.position = hit; lrf_dot.visible = true
		lrf_beam.position = (cam.global_position + hit) * 0.5
		lrf_beam.scale = Vector3(1, 1, dist)
		lrf_beam.look_at(hit, Vector3.UP)
		lrf_beam.visible = true
		var gps := DroneData.world_to_latlon(hit)
		reticle_lbl.text = "+\nRNG %.1fm | %.4f,%.4f" % [dist, gps["lat"], gps["lon"]]
	else:
		lrf_beam.visible = false; lrf_dot.visible = false
		reticle_lbl.text = "+"

	# LiDAR L2 live scanning points
	if lidar_on:
		lidar_accum += dt
		if lidar_accum >= 0.08:
			lidar_accum = 0.0
			var mm := lidar_mm.multimesh
			for _i in range(18):
				var rx := pos.x + randf_range(-24.0, 24.0)
				var rz := pos.z + randf_range(-24.0, 24.0)
				var ry := 0.2
				if rx > -55 and rx < -25 and rz > 25 and rz < 45: ry = 11.2
				elif rx > -60 and rx < -16 and rz > -62 and rz < -28: ry = 2.0
				elif rx > 28 and rx < 56 and rz > -48 and rz < -32: ry = 4.6
				var idx := lidar_count % lidar_max
				mm.set_instance_transform(idx, Transform3D(Basis(), Vector3(rx, ry, rz)))
				mm.set_instance_color(idx, Color.from_hsv(clampf(0.66 - ry / 18.0, 0.0, 0.66), 0.9, 1.0))
				lidar_count += 1
			mm.visible_instance_count = mini(lidar_count, lidar_max)

	# Green ground swath footprint ONLY during active mapping survey (hidden in normal flight!)
	if footprint_line != null:
		var show_fp := (is_survey and flight_state == "mission" and view_mode != "fpv")
		footprint_line.visible = show_fp
		if show_fp:
			var asp := maxf(1.0, get_viewport().get_visible_rect().size.aspect())
			var eff_fov := maxf(12.0, float(spec["base_fov"]) / (1.0 if cam_mode == "wide" else minf(zoom, 6.0)))
			var corners: Array[Vector3] = FlightPlan.swath_corners(pos, yaw, gimbal_pitch, eff_fov, asp, 0.0)
			var im_fp := ImmediateMesh.new()
			im_fp.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
			for c_pt in corners:
				im_fp.surface_add_vertex(c_pt)
			im_fp.surface_add_vertex(corners[0])
			im_fp.surface_end()
			footprint_line.mesh = im_fp

func _hud_dict() -> Dictionary:
	var agl := maxf(0.0, pos.y - DroneData.ground_clearance(spec))
	return {
		"drone": spec["name"], "mode": flight_mode, "fstate": flight_state,
		"alt": agl, "dist": Vector2(pos.x, pos.z).length(), "hspd": Vector2(vel.x, vel.z).length(),
		"vspd": vel.y, "gmb": gimbal_pitch, "zoom": zoom,
		"batt": battery_pct, "volt": voltage_v, "cell_v": flight_phys.cell_voltage_v,
		"amps": current_a, "watts": flight_phys.power_w,
		"rem_mah": flight_phys.remaining_mah, "rem_wh": flight_phys.remaining_wh,
		"soh": flight_phys.soh_pct, "cycles": flight_phys.cycle_count,
		"esc_temp": flight_phys.esc_temp_c, "batt_lvl": flight_phys.batt_alert_level,
		"therm_lvl": flight_phys.thermal_alert_level,
		"rem_s": FlightPlan.remaining_flight_sec(battery_pct, spec, current_a, flight_phys.remaining_wh, flight_phys.avg_power_w),
		"usb": input_rc.connected_dev >= 0, "rec": recording,
		"px": pos.x, "pz": pos.z, "sats": sensors.gps_sats, "sig": signal_pct, "rtk": rtk_status,
		"alt_hold": flight_phys.alt_hold_active, "pos_hold": flight_phys.pos_hold_active,
		"pos_err": flight_phys.pos_error_m, "alt_err": flight_phys.alt_error_m,
		"eph": sensors.gps_eph, "gps_valid": sensors.gps_valid, "baro_valid": sensors.baro_valid,
		"gps_degraded": flight_phys.gps_degraded_alert, "baro_degraded": flight_phys.baro_degraded_alert,
	}

func _update_hud(sticks: Dictionary) -> void:
	var agl := maxf(0.0, pos.y - DroneData.ground_clearance(spec))
	var swath := 2.0 * maxf(1.0, agl) * tan(deg_to_rad(cam.fov) * 0.5) * 1.45
	var gsd := (swath / 5280.0) * 100.0
	var hdg_deg := fmod(rad_to_deg(-yaw) + 360.0, 360.0)
	var gps := DroneData.world_to_latlon(pos)
	pill_drone.text = str(spec["name"])
	var mode_tag := flight_mode.to_upper() + "-" + I18n.t("mode_suffix")
	if flight_phys.gps_degraded_alert:
		mode_tag += " [!GPS->" + flight_phys.effective_mode.to_upper() + "]"
	elif flight_phys.pos_hold_active and flight_phys.alt_hold_active:
		mode_tag += " [POS+ALT]"
	elif flight_phys.alt_hold_active:
		mode_tag += " [ALT]"
	pill_mode.text = mode_tag
	pill_state.text = I18n.state_label(flight_state)
	pill_rec_panel.visible = recording
	if recording:
		pill_rec_lbl.text = "● %02d:%02d" % [int(rec_sec / 60.0), int(fmod(rec_sec, 60.0))]
	pill_gps.text = ("⚠ %d %s (%.1fm)" % [sensors.gps_sats, rtk_status, sensors.gps_eph]) if not sensors.gps_valid else ("● %d %s" % [sensors.gps_sats, rtk_status])
	pill_wind.text = "💨 %.1fm/s" % wind_live
	pill_batt.text = "%.0f%% %.1fV(%.2fV/c) %.1fA %.0fW %.0f°C SOH%.0f%%" % [
		battery_pct, voltage_v, flight_phys.cell_voltage_v, current_a, flight_phys.power_w, flight_phys.battery_temp_c, flight_phys.soh_pct
	]
	pill_sig.text = "%s %d%%" % [I18n.t("sig_lbl"), signal_pct]
	pill_fps.text = "%d FPS" % Engine.get_frames_per_second()
	lbl_zoom_val.text = "%.1f×" % zoom
	lbl_gimbal_val.text = "%d°" % int(round(gimbal_pitch))
	lbl_gsd_pill.text = "GSD %.2f cm/px" % gsd
	btn_takeoff_hud.text = ("▼ " + I18n.t("land") + " (T)") if flight_state != "grounded" and flight_state != "crashed" else ("▲ " + I18n.t("takeoff") + " (T)")
	btn_tf_hud.text = I18n.t("tf_on") if terrain_follow else I18n.t("tf_off")
	btn_obs_hud.text = I18n.t("apas_on") if obs_brake_on else I18n.t("apas_off")
	telem_alt.text = "%.1f m" % agl
	telem_dist.text = "%.1f m" % Vector2(pos.x, pos.z).length()
	telem_hspd.text = "%.1f m/s" % Vector2(vel.x, vel.z).length()
	telem_vspd.text = "%+.1f m/s" % vel.y
	telem_hdg.text = "%03d°" % int(round(hdg_deg))
	if sensors.nav_synced:
		telem_gps.text = "%.5f, %.5f" % [sensors.gps_lat, sensors.gps_lon]
	else:
		telem_gps.text = "%.5f, %.5f" % [float(gps["lat"]), float(gps["lon"])]
	thermal_panel.visible = (cam_mode in ["thermal", "split"])
	if thermal_panel.visible:
		thermal_pal_btn.text = palette.substr(0, 5).to_upper()
		thermal_grad_ctrl.queue_redraw()
		if hotspot_layer != null: hotspot_layer.queue_redraw()
	if btn_pin_hud != null: btn_pin_hud.text = "B · %s (%d)" % [I18n.t("pin"), pins.size()]
	if btn_wp_run_hud != null:
		btn_wp_run_hud.text = ("■ " + I18n.t("stop") + " (%d)" if flight_state == "mission" else "▶ " + I18n.t("mission") + " (%d)") % waypoints.size()
	if btn_swap_batt_hud != null:
		btn_swap_batt_hud.visible = (flight_state == "grounded" and battery_pct < 95.0)
	if survey_prog_panel != null:
		var show_sp := (flight_state == "mission" and is_survey and waypoints.size() > 0)
		survey_prog_panel.visible = show_sp
		if show_sp:
			var pct := clampf(float(wp_index) / float(maxi(1, waypoints.size())) * 100.0, 0.0, 100.0)
			survey_prog_bar.value = pct
			survey_prog_lbl.text = "%s %d/%d · %d IMG" % [I18n.t("survey_lbl"), wp_index, waypoints.size(), photo_count]
	if replay_bar != null:
		replay_bar.visible = replay_active
		if replay_active and flight_log.size() > 0:
			replay_scrub.max_value = float(maxi(1, flight_log.size() - 1))
			replay_scrub.set_value_no_signal(float(replay_idx))
			replay_time_lbl.text = "%.1fs" % float(flight_log[replay_idx].get("t", 0.0))
	if mid_deck_node != null:
		mid_deck_node.visible = (rc_display_mode != "dock")
	compass_ctrl.queue_redraw()
	obs_arcs_ctrl.queue_redraw()
	horizon_ctrl.queue_redraw()
	if flight_ui != null and flight_ui.root != null and flight_ui.root.visible:
		var alert_s := ""
		if flight_state == "crashed": alert_s = I18n.t("b_crashed_r")
		elif flight_phys.batt_alert_level >= 4: alert_s = "⚠ DANGER VOLTAGE %.2fV/c (%.0f%%)" % [flight_phys.cell_voltage_v, battery_pct]
		elif flight_phys.batt_alert_level == 3 or battery_pct < 15.0: alert_s = "⚠ CRITICAL BATTERY %.0f%% (%.1fV)" % [battery_pct, voltage_v]
		elif flight_phys.batt_alert_level == 2 or battery_pct < 20.0: alert_s = "BATTERY LOW %.0f%% (%.0fmAh)" % [battery_pct, flight_phys.remaining_mah]
		elif flight_phys.thermal_alert_level >= 2: alert_s = "⚠ CRITICAL TEMP (B:%.0f° ESC:%.0f°)" % [flight_phys.battery_temp_c, flight_phys.esc_temp_c]
		elif signal_pct < 25: alert_s = "WEAK SIGNAL %d%%" % signal_pct
		elif intruder_active: alert_s = "⚠ AIRCRAFT TRAFFIC — DESCEND"
		var f_info := {
			"fstate": flight_state,
			"fstate_lbl": I18n.state_label(flight_state),
			"mode": flight_mode,
			"batt": battery_pct,
			"volt": voltage_v,
			"cell_v": flight_phys.cell_voltage_v,
			"amps": current_a,
			"watts": flight_phys.power_w,
			"rem_mah": flight_phys.remaining_mah,
			"soh": flight_phys.soh_pct,
			"batt_temp": flight_phys.battery_temp_c,
			"esc_temp": flight_phys.esc_temp_c,
			"rem_s": FlightPlan.remaining_flight_sec(battery_pct, spec, current_a, flight_phys.remaining_wh, flight_phys.avg_power_w),
			"sig": signal_pct,
			"sats": sensors.gps_sats,
			"rtk": rtk_status,
			"alt": agl,
			"dist": Vector2(pos.x, pos.z).length(),
			"hspd": Vector2(vel.x, vel.z).length(),
			"vspd": vel.y,
			"zoom": zoom,
			"rec": recording,
			"alert": alert_s,
		}
		var m_data := {
			"pos": pos, "yaw": yaw, "wps": waypoints, "pins": pins,
			"nfz_pos": world.get("nfz_pos", Vector2(999, 999)),
			"nfz_r": float(world.get("nfz_r", 16.0)),
		}
		flight_ui.update_state(f_info, I18n.current_lang, m_data)
	if fpv_overlay != null:
		fpv_overlay.visible = (not clean_cam_hud) and (not rc_frame_mode)
		fpv_overlay.queue_redraw()
	if motors_lbl != null:
		var alerts := ""
		if flight_phys.vrs_intensity > 0.2: alerts += " [VRS!]"
		if flight_phys.ige_factor > 1.05: alerts += " [IGE]"
		if sensors.mag_interference > 0.35: alerts += " [MAG!]"
		if flight_phys.icing_level > 0.2: alerts += " [%s %d%%]" % [I18n.t("icing_tag"), int(flight_phys.icing_level * 100.0)]
		motors_lbl.text = "JOLT 240Hz · %s %d%% · APAS %s%s\nM1:%d%% M2:%d%% M3:%d%% M4:%d%%\n%s: %.2fkg (%s) | %.0f°C\n%s: %03d° | %s: %.1fm" % [
			I18n.t("motors_health"), dmg_sys.overall_pct(), I18n.t("on") if obs_brake_on else I18n.t("off"), alerts,
			int(flight_phys.motor_health[0] * 100.0), int(flight_phys.motor_health[1] * 100.0),
			int(flight_phys.motor_health[2] * 100.0), int(flight_phys.motor_health[3] * 100.0),
			I18n.t("motors_mass"), flight_phys.total_mass(spec), flight_phys.payload_name if flight_phys.payload_name != "" else "STD", ambient_temp_c,
			I18n.t("motors_comp"), int(sensors.compass_deg), I18n.t("motors_baro"), sensors.baro_alt,
		]
	var hud_sticks := sticks
	if replay_active and flight_log.size() > 0:
		var rs: Dictionary = flight_log[replay_idx]
		hud_sticks = {"lx": float(rs.get("lx", 0.0)), "ly": float(rs.get("ly", 0.0)), "rx": float(rs.get("rx", 0.0)), "ry": float(rs.get("ry", 0.0))}
	rc_hud.update_state(_hud_dict(), Vector2(hud_sticks["lx"], hud_sticks["ly"]), Vector2(hud_sticks["rx"], hud_sticks["ry"]))
	hud_sticks_cache = hud_sticks
	if rc_frame_ui != null and rc_frame_ui.visible:
		rc_frame_ui.update_state(_hud_dict(), Vector2(hud_sticks["lx"], hud_sticks["ly"]), Vector2(hud_sticks["rx"], hud_sticks["ry"]))
	if stick_dots_ctrl != null and stick_dots_panel != null and stick_dots_panel.visible:
		stick_dots_ctrl.queue_redraw()
		stick_dots_lbl.text = ("RC: " + input_rc.connected_id.substr(0, 14)) if input_rc.connected_dev >= 0 else "RC: SIM"
	# Guided beginner coaching message (step-by-step from 0)
	if replay_active and flight_log.size() > 0:
		var rs2: Dictionary = flight_log[replay_idx]
		var rerr := str(rs2.get("err", ""))
		coach_lbl.text = I18n.t("c_replay") % [replay_idx + 1, flight_log.size(), float(rs2.get("t", 0.0)), (" | " + I18n.t("bb_alert") + ": " + rerr) if rerr != "" else ""]
	elif not guided_tips:
		coach_lbl.text = ""
	elif instructor_freeze:
		coach_lbl.text = I18n.t("c_freeze")
	elif flight_state == "crashed":
		coach_lbl.text = I18n.t("c_crash")
	elif flight_state == "grounded":
		coach_lbl.text = I18n.t("c_ground")
	elif agl < 3.0:
		coach_lbl.text = I18n.t("c_low")
	elif flight_mode == "atti":
		coach_lbl.text = I18n.t("c_atti")
	elif not active_mission.is_empty():
		coach_lbl.text = I18n.t("c_mission") % str(active_mission["code"])
	else:
		coach_lbl.text = ""

func _draw_radar() -> void:
	var c := Vector2(radar_ctrl.size.x * 0.5, 58.0)
	var rad := 35.0
	var font := ThemeDB.fallback_font
	# Floating U / D proximity pill STRICTLY ABOVE radar circle (zero overlap!)
	var u_txt := "--" if float(obs.get("u", 99.0)) > 30.0 else "%.1f" % float(obs["u"])
	var d_txt := "%.1fm" % maxf(0.0, pos.y - DroneData.ground_clearance(spec))
	radar_ctrl.draw_rect(Rect2(c.x - 42.0, 2.0, 84.0, 14.0), Color(0.10, 0.14, 0.20, 0.88))
	radar_ctrl.draw_rect(Rect2(c.x - 42.0, 2.0, 84.0, 14.0), Color(0.42, 0.56, 0.72, 0.35), false, 1.0)
	radar_ctrl.draw_string(font, Vector2(c.x - 35.0, 12.0), "U %s  D %s" % [u_txt, d_txt], HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.90, 0.94, 0.98))

	radar_ctrl.draw_circle(c, rad, Color(0.04, 0.07, 0.11, 0.92))
	radar_ctrl.draw_arc(c, rad * 0.36, 0, TAU, 24, Color(0.20, 0.32, 0.44, 0.45), 1.0)
	radar_ctrl.draw_arc(c, rad * 0.68, 0, TAU, 28, Color(0.20, 0.32, 0.44, 0.45), 1.0)
	radar_ctrl.draw_arc(c, rad, 0, TAU, 36, Color(0.18, 0.62, 0.84, 0.72), 1.4)
	# (label drawn once at bottom of function)
	# Color-coded labeled square landmarks matching screenshot (SOL, CRN, SUB, WH, SAR)
	var sc := rad / 95.0
	var marks := [
		{"n": "SOL", "p": Vector2(-38, -45), "c": Color(0.32, 0.60, 0.98)},
		{"n": "CRN", "p": Vector2(0, -68), "c": Color(0.98, 0.78, 0.12)},
		{"n": "SUB", "p": Vector2(42, -40), "c": Color(0.98, 0.54, 0.16)},
		{"n": "WH",  "p": Vector2(-40, 35), "c": Color(0.72, 0.78, 0.86)},
		{"n": "SAR", "p": Vector2(47, 43), "c": Color(0.22, 0.86, 0.48)},
	]
	for lm in marks:
		var lp: Vector2 = c + (lm["p"] as Vector2) * sc
		var col: Color = lm["c"]
		radar_ctrl.draw_rect(Rect2(lp - Vector2(2.6, 2.6), Vector2(5.2, 5.2)), col)
		radar_ctrl.draw_string(font, lp + Vector2(-9.0, -4.5), str(lm["n"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, col)
	var nfz: Vector2 = world["nfz_pos"]
	var np := c + nfz * (rad / 420.0)
	radar_ctrl.draw_circle(np, 3.0, Color(0.94, 0.27, 0.27, 0.55))
	for p in pins:
		radar_ctrl.draw_circle(c + Vector2(float(p["x"]), float(p["z"])) * (rad / 420.0), 2.4, Color(0.98, 0.45, 0.09))
	# Blue directional triangle drone icon
	var dp := c + Vector2(pos.x, pos.z) * (rad / 420.0)
	if (dp - c).length() > rad - 5.0: dp = c + (dp - c).normalized() * (rad - 5.0)
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var rgt := Vector2(cos(yaw), -sin(yaw))
	var tri := PackedVector2Array([dp + fwd * 5.8, dp - fwd * 4.2 + rgt * 4.2, dp - fwd * 4.2 - rgt * 4.2])
	radar_ctrl.draw_colored_polygon(tri, Color(0.22, 0.74, 0.97))
	# Live Wind Direction Vector Arrow in upper-right corner of radar
	var wx_p := Vector2(radar_ctrl.size.x - 14.0, 22.0)
	var w_len := 4.5 + minf(7.5, wind_live * 0.65)
	var wd := Vector2(cos(wind_dir), sin(wind_dir))
	var wn := Vector2(-wd.y, wd.x)
	radar_ctrl.draw_line(wx_p - wd * (w_len * 0.6), wx_p + wd * (w_len * 0.7), Color(0.49, 0.83, 0.99, 0.90), 1.5)
	radar_ctrl.draw_line(wx_p + wd * (w_len * 0.7), wx_p + wd * (w_len * 0.25) + wn * 2.8, Color(0.49, 0.83, 0.99, 0.90), 1.3)
	radar_ctrl.draw_line(wx_p + wd * (w_len * 0.7), wx_p + wd * (w_len * 0.25) - wn * 2.8, Color(0.49, 0.83, 0.99, 0.90), 1.3)
	radar_ctrl.draw_string(font, Vector2(c.x - 28.0, radar_ctrl.size.y - 6.0), "RADAR  %d WP" % waypoints.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 7, Color(0.62, 0.74, 0.86))

# -----------------------------------------------------------------------------
# Pilot Training Academy (L1-L12) + 3D Sky Gates
# -----------------------------------------------------------------------------
func _clear_gates() -> void:
	for ch in gate_group.get_children(): ch.queue_free()

func _start_mission(m: Dictionary) -> void:
	# Always require a named pilot profile before starting a training mission!
	if Database.active_pilot == "":
		pending_mission = m
		_show_modal("pilot_prompt")
		return
	if not prep_confirmed:
		pending_mission = m
		_show_modal("prep_mission")
		return
	prep_confirmed = false
	pending_mission = {}
	active_mission = m
	mission_time = float(m["time"])
	mission_done.clear()
	mission_hover = 0.0
	mission_photos_start = photo_count
	mission_rth_used = false
	flight_elapsed_sec = 0.0
	Database.record_mission_attempt(str(m["id"]))
	_load_drone(str(m["drone"]))
	_apply_tod(str(m["tod"]))
	_apply_weather(str(m["weather"]))
	wind_speed = float(m["wind"])
	flight_mode = str(m["mode"])
	_reset_drone(str(m["scenario"]))
	_clear_gates()
	for o in m["objs"]:
		if o["type"] == "visit":
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new(); tm.inner_radius = 3.8; tm.outer_radius = 4.3
			ring.mesh = tm
			var rm := StandardMaterial3D.new(); rm.albedo_color = Color(0.22, 0.74, 0.97); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ring.material_override = rm
			ring.position = Vector3(float(o["x"]), float(o["y"]), float(o["z"]))
			gate_group.add_child(ring)
	_close_modal()
	_show_banner("%s: %s" % [m["code"], AcademyData.mission_title(m, I18n.current_lang)], 4.0)

func _exit_active_challenge() -> void:
	active_mission = {}
	mission_done.clear()
	mission_hover = 0.0
	active_drill = {}
	drill_hits = {}
	active_school_ex = {}
	school_ex_gates_done.clear()
	demo_active = false
	if demo_marker != null: demo_marker.visible = false
	if demo_line != null: demo_line.visible = false
	intruder_active = false
	if intruder_node != null: intruder_node.visible = false
	VirtualInstructor.stop_voice()
	_clear_gates()
	_hide_mission_hud()
	AudioFx.click()

func _hide_mission_hud() -> void:
	if mission_panel != null:
		mission_panel.visible = false
	mission_hud_sig = ""
	if pid_dbg_panel != null:
		pid_dbg_panel.position = Vector2(12, 92)

func _update_mission_hud(sig_id: String, title_txt: String, time_sec: float, items: Array[Dictionary]) -> void:
	if mission_panel == null:
		return
	var sec_i := maxi(0, int(ceilf(time_sec)))
	mission_title_lbl.text = title_txt
	mission_timer_lbl.text = "%02d:%02d" % [sec_i / 60, sec_i % 60]
	var low_t := sec_i <= 15
	mission_timer_lbl.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36) if low_t else Color(0.98, 0.82, 0.24))
	var sig := sig_id + ":" + str(items.size())
	if sig != mission_hud_sig:
		mission_hud_sig = sig
		mission_obj_rows.clear()
		for ch in mission_objs_box.get_children():
			ch.queue_free()
		for i in range(items.size()):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 7)
			var box_wrap := CenterContainer.new()
			box_wrap.custom_minimum_size = Vector2(13, 13)
			var cb := Panel.new()
			cb.custom_minimum_size = Vector2(11, 11)
			var tick := Label.new()
			tick.text = "✓"
			tick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tick.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			tick.set_anchors_preset(Control.PRESET_FULL_RECT)
			tick.add_theme_font_size_override("font_size", 9)
			tick.add_theme_color_override("font_color", Color(0.03, 0.12, 0.06))
			cb.add_child(tick)
			box_wrap.add_child(cb)
			row.add_child(box_wrap)
			var lbl := Label.new()
			lbl.add_theme_font_size_override("font_size", 11)
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			row.add_child(lbl)
			mission_objs_box.add_child(row)
			mission_obj_rows.append({"cb": cb, "tick": tick, "lbl": lbl, "done": null})
	for i in range(items.size()):
		if i >= mission_obj_rows.size():
			break
		var it: Dictionary = items[i]
		var r: Dictionary = mission_obj_rows[i]
		var done := bool(it["done"])
		var lbl_n := r["lbl"] as Label
		lbl_n.text = str(it["text"])
		if r["done"] == null or bool(r["done"]) != done:
			r["done"] = done
			var cb_n := r["cb"] as Panel
			var tick_n := r["tick"] as Label
			if done:
				cb_n.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.24, 0.86, 0.48, 0.96), Color(0.24, 0.86, 0.48, 1.0), 2, 1, 0, 0))
				tick_n.visible = true
				lbl_n.add_theme_color_override("font_color", Color(0.32, 0.90, 0.54))
			else:
				cb_n.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.0, 0.0, 0.0, 0.0), Color(0.76, 0.81, 0.88, 0.88), 2, 1, 0, 0))
				tick_n.visible = false
				lbl_n.add_theme_color_override("font_color", Color(0.86, 0.89, 0.93))
	mission_panel.visible = true
	if pid_dbg_panel != null:
		pid_dbg_panel.position = Vector2(12, mission_panel.position.y + maxf(mission_panel.size.y, 120.0) + 8.0)

func _update_academy(dt: float) -> void:
	if active_mission.is_empty():
		if active_drill.is_empty() and active_school_ex.is_empty():
			_hide_mission_hud()
		return
	mission_time = maxf(0.0, mission_time - dt)
	if mission_time <= 0.0:
		_show_banner(I18n.t("b_m_timeup") + str(active_mission["code"]), 4.0)
		active_mission = {}; _clear_gates(); _hide_mission_hud(); return
	var agl := maxf(0.0, pos.y - DroneData.ground_clearance(spec))
	var dhome := Vector2(pos.x, pos.z).length()
	var items: Array[Dictionary] = []
	var all_ok := true
	for o in active_mission["objs"]:
		var oid: String = o["id"]
		if not mission_done.get(oid, false):
			var hit := false
			match str(o["type"]):
				"takeoff": hit = agl >= 3.0
				"hover":
					if Vector2(pos.x - float(o["x"]), pos.z - float(o["z"])).length() <= float(o["r"]) and agl >= 2.5 and flight_state != "grounded":
						mission_hover += dt
						hit = mission_hover >= float(o["sec"])
				"visit": hit = pos.distance_to(Vector3(float(o["x"]), float(o["y"]), float(o["z"]))) <= float(o["r"])
				"gimbal": hit = gimbal_pitch <= float(o["max_pitch"])
				"photo": hit = (photo_count - mission_photos_start) >= int(o["count"])
				"dist_min": hit = dhome >= float(o["dist"])
				"rth": hit = mission_rth_used
				"wp_count": hit = waypoints.size() >= int(o["count"])
				"poi": hit = poi_active
				"thermal": hit = (cam_mode in ["thermal", "split"])
				"lrf": hit = lrf_on
				"tf": hit = terrain_follow
				"spotlight": hit = (drone_model["spot"] as SpotLight3D).visible
				"lidar": hit = lidar_count >= int(o["count"])
				"pin":
					for p in pins:
						if Vector2(float(p["x"]) - float(o["x"]), float(p["z"]) - float(o["z"])).length() <= float(o["r"]):
							hit = true
				"land":
					if flight_state == "grounded" and dhome <= float(o["r"]):
						var prereq_ok := true
						for x in active_mission["objs"]:
							if str(x["id"]) != oid and not bool(mission_done.get(str(x["id"]), false)):
								prereq_ok = false
						hit = prereq_ok
			if hit:
				mission_done[oid] = true; AudioFx.click()
		var ok := bool(mission_done.get(oid, false))
		if not ok: all_ok = false
		var extra := (" (%.1f/%.0fs)" % [mission_hover, float(o["sec"])]) if (not ok and str(o["type"]) == "hover") else ""
		items.append({"done": ok, "text": "%s%s" % [AcademyData.obj_label(str(active_mission["id"]), oid, str(o["label"]), I18n.current_lang), extra]})
	_update_mission_hud(
		str(active_mission["id"]),
		"%s · %s" % [str(active_mission["code"]), AcademyData.mission_title(active_mission, I18n.current_lang).to_upper()],
		mission_time,
		items
	)
	if all_ok:
		var t_frac := mission_time / float(active_mission["time"])
		var stars := 3 if (t_frac > 0.45 and battery_pct > 65.0) else (2 if t_frac > 0.20 else 1)
		var score := int(mission_time * 6.0 + battery_pct * 12.0 + float(stars) * 250.0)
		AcademyData.record_result(str(active_mission["id"]), stars, score)
		Database.record_mission_pass(str(active_mission["id"]), stars, score, mission_time)
		Database.record_flight_event(str(spec["name"]), flight_mode, flight_elapsed_sec, I18n.t("db_status_pass"), str(active_mission["code"]), score, stars)
		flight_elapsed_sec = 0.0
		AudioFx.success()
		_show_banner(I18n.t("b_m_pass") % [active_mission["code"], Database.active_pilot, stars, score], 5.0)
		active_mission = {}; _clear_gates(); _hide_mission_hud()

# -----------------------------------------------------------------------------
# Exports (.CSV Excel / .KML Google Earth / HTML Report)
# -----------------------------------------------------------------------------
func _export_csv() -> void:
	var path := "user://flight_log_%d.csv" % Time.get_unix_time_from_system()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line("time_s,lat,lon,alt_m,hspd_ms,batt_pct,volt_v,mode")
	for s in flight_log:
		f.store_line("%.2f,%.6f,%.6f,%.2f,%.2f,%.1f,%.2f,%s" % [s["t"], s["lat"], s["lon"], s["alt"], s["hspd"], s["batt"], s["volt"], s["mode"]])
	f.close(); _show_banner(I18n.t("b_csv_exp") + path, 3.0)

func _export_kml() -> void:
	var coords: Array[String] = []
	for s in flight_log: coords.append("%.6f,%.6f,%.1f" % [s["lon"], s["lat"], maxf(1.0, float(s["alt"]))])
	var path := "user://flight_track_%d.kml" % Time.get_unix_time_from_system()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("<?xml version=\"1.0\"?><kml xmlns=\"http://www.opengis.net/kml/2.2\"><Document><Placemark><name>%s</name><LineString><altitudeMode>relativeToGround</altitudeMode><coordinates>%s</coordinates></LineString></Placemark></Document></kml>" % [spec["name"], " ".join(coords)])
	f.close(); _show_banner(I18n.t("b_kml_exp") + path, 3.0)

# -----------------------------------------------------------------------------
# Clean Built-in Modals (Menu, Calibration + Wizard, Survey, Logs, Check, Academy)
# -----------------------------------------------------------------------------
func _apply_dock_capability_gating() -> void:
	var has_ir := bool(spec.get("has_thermal", false))
	var has_lrf := bool(spec.get("has_lrf", false))
	var has_lidar := bool(spec.get("lidar_puck", false))
	var has_light := (drone_id in ["mavic3t", "m30t", "m350rtk"])
	if btn_ir_dock != null: btn_ir_dock.visible = has_ir
	if btn_split_dock != null: btn_split_dock.visible = has_ir
	if btn_lrf_hud != null: btn_lrf_hud.visible = has_lrf
	if btn_lidar_hud != null: btn_lidar_hud.visible = has_lidar
	if btn_light_hud != null: btn_light_hud.visible = has_light

func _cycle_rc_display_mode() -> void:
	if rc_display_mode == "off": _set_rc_display_mode("dock")
	elif rc_display_mode == "dock": _set_rc_display_mode("frame")
	else: _set_rc_display_mode("off")

func _set_rc_display_mode(mode: String) -> void:
	var m := mode if mode in ["off", "dock", "frame"] else "off"
	rc_display_mode = m
	var is_frm := (m == "frame")
	var is_dck := (m == "dock")
	rc_frame_mode = is_frm
	clean_cam_hud = false
	if flight_ui != null and flight_ui.root != null:
		flight_ui.root.visible = false
	# Strictly exclusive RC display: NEVER show dock & frame together!
	if rc_frame_ui != null:
		rc_frame_ui.visible = is_frm
	if rc_hud != null:
		rc_hud.visible = is_dck
		if is_dck: rc_hud.call("_fit_to_viewport")
	if btn_rc_cycle_dock != null:
		btn_rc_cycle_dock.text = "RC: " + m.to_upper()
	if top_bar_node != null:
		top_bar_node.visible = true
		top_bar_node.offset_left = 124.0 if is_frm else 0.0
		top_bar_node.offset_right = -124.0 if is_frm else 0.0
		top_bar_node.offset_top = 50.0 if is_frm else 0.0
		top_bar_node.offset_bottom = (86.0 if is_frm else 36.0)
		var th_c := top_bar_node.get_child(0) as HBoxContainer
		if th_c != null: th_c.add_theme_constant_override("separation", 3 if is_frm else 5)
	if pilot_btn != null: pilot_btn.visible = not is_frm
	if btn_inst_hud != null: btn_inst_hud.visible = not is_frm
	if btn_sec_hud != null: btn_sec_hud.visible = not is_frm
	if btn_vr_hud != null: btn_vr_hud.visible = not is_frm
	if right_dock_node != null:
		right_dock_node.visible = true
		right_dock_node.offset_left = -246.0 if is_frm else -124.0
		right_dock_node.offset_right = -128.0 if is_frm else -6.0
		right_dock_node.offset_top = 90.0 if is_frm else 40.0
		right_dock_node.offset_bottom = -168.0 if is_frm else -118.0
	if bot_bar_node != null:
		bot_bar_node.visible = true
		bot_bar_node.offset_left = 128.0 if is_frm else 4.0
		bot_bar_node.offset_right = -128.0 if is_frm else -4.0
		bot_bar_node.offset_top = -174.0 if is_frm else -124.0
		bot_bar_node.offset_bottom = -56.0 if is_frm else -6.0
	if mid_deck_node != null:
		mid_deck_node.visible = not is_dck
	if dock_spacer_node != null:
		dock_spacer_node.visible = is_dck
	if obs_arcs_ctrl != null:
		obs_arcs_ctrl.visible = true
		obs_arcs_ctrl.offset_left = 126.0 if is_frm else 8.0
		obs_arcs_ctrl.offset_right = -252.0 if is_frm else -130.0
		obs_arcs_ctrl.offset_top = 124.0 if is_frm else 74.0
		obs_arcs_ctrl.offset_bottom = -292.0 if is_dck else (-176.0 if is_frm else -126.0)
	if banner_lbl != null:
		banner_lbl.offset_top = 90.0 if is_frm else 40.0
		banner_lbl.offset_bottom = 114.0 if is_frm else 64.0
	if coach_lbl != null:
		coach_lbl.offset_top = 114.0 if is_frm else 64.0
		coach_lbl.offset_bottom = 136.0 if is_frm else 86.0
	if mission_panel != null:
		mission_panel.position = Vector2(134, 130) if is_frm else Vector2(12, 82)
	if motors_panel_node != null:
		motors_panel_node.visible = false
	if stick_dots_panel != null:
		stick_dots_panel.visible = true
	if fpv_overlay != null:
		fpv_overlay.visible = false
	_apply_dock_capability_gating()

func _set_rc_frame_mode(on: bool) -> void:
	_set_rc_display_mode("frame" if on else "off")

func _set_clean_cam_mode(on: bool) -> void:
	clean_cam_hud = on
	if on:
		rc_frame_mode = false
		if rc_frame_ui != null: rc_frame_ui.visible = false
	if flight_ui != null and flight_ui.root != null:
		flight_ui.root.visible = on
		flight_ui.apply_drone_profile(drone_id, spec, I18n.current_lang)
	if top_bar_node != null: top_bar_node.visible = not on
	if right_dock_node != null: right_dock_node.visible = not on
	if bot_bar_node != null: bot_bar_node.visible = not on
	if rc_hud != null and on: rc_hud.visible = false
	if fpv_overlay != null: fpv_overlay.visible = not on

func _close_modal() -> void:
	modal_open = false; current_modal = ""; modal_root.visible = false
	cal_axis_bars.clear(); cal_btn_pills.clear(); cal_raw_bars.clear(); cal_raw_vals.clear()
	cal_sticks_ctrl = null; cal_expo_ctrl = null; cal_dev_lbl = null; cal_guided_lbl = null; cal_guided_btn_row = null; rcp_status_lbl = null
	for ch in modal_root.get_children(): ch.queue_free()

func _show_modal(which: String) -> void:
	for ch in modal_root.get_children(): ch.queue_free()
	modal_open = true; current_modal = which; modal_root.visible = true

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.02, 0.03, 0.06, 0.78)
	modal_root.add_child(dim)
	var cc := CenterContainer.new(); cc.set_anchors_preset(Control.PRESET_FULL_RECT); modal_root.add_child(cc)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(920, 500)
	card.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.045, 0.07, 0.11, 0.98), Color(0.22, 0.34, 0.48, 0.72), 14, 1, 18, 14))
	cc.add_child(card)
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 10); card.add_child(vb)

	var hdr := HBoxContainer.new(); vb.add_child(hdr)
	var h_vb := VBoxContainer.new(); h_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h_vb.add_theme_constant_override("separation", 0); hdr.add_child(h_vb)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 18)
	var mtitle_key := "acad_title" if which == "academy" else (which + "_title")
	if which == "welcome":
		title.text = "ACCUEIL · DÉMARRAGE" if I18n.current_lang == "fr" else ("الترحيب · البدء" if I18n.current_lang == "ar" else "WELCOME · LAUNCH")
	elif which == "courses":
		title.text = _course_tr("PARCOURS D'OBSTACLES", "OBSTACLE COURSES", "مسارات العقبات")
	elif which == "course_result":
		title.text = _course_tr("RÉSULTAT DU PARCOURS", "COURSE RESULT", "نتيجة المسار")
	elif which == "settings":
		title.text = "PARAMÈTRES" if I18n.current_lang == "fr" else ("الإعدادات" if I18n.current_lang == "ar" else "SETTINGS")
	elif which == "sim_menu":
		title.text = "OUTILS SIMULATEUR" if I18n.current_lang == "fr" else ("أدوات المحاكي" if I18n.current_lang == "ar" else "SIMULATOR TOOLS")
	elif which == "playback":
		title.text = "LECTURE / MÉDIAS" if I18n.current_lang == "fr" else ("الوسائط وإعادة العرض" if I18n.current_lang == "ar" else "PLAYBACK / MEDIA")
	else:
		title.text = I18n.t(mtitle_key) if which in ["menu", "academy", "cal", "map", "drills", "survey", "logs", "calib_log", "prep_mission", "scenario_editor", "check", "pilot_prompt", "pilots", "instructor"] else which.to_upper()
	h_vb.add_child(title)
	var sub_l := Label.new()
	sub_l.add_theme_font_size_override("font_size", 10)
	sub_l.add_theme_color_override("font_color", Color(0.56, 0.68, 0.80))
	sub_l.text = I18n.t("menu_sub") if which == "menu" else ""
	h_vb.add_child(sub_l)
	hdr.add_child(PilotHud.style_btn(_mk_btn("✕", _close_modal), "default", 12))

	if which == "menu":
		var sec1 := Label.new(); sec1.text = I18n.t("m_sec1"); sec1.add_theme_font_size_override("font_size", 10); sec1.add_theme_color_override("font_color", Color(0.24, 0.76, 0.98)); vb.add_child(sec1)
		var dr := HBoxContainer.new(); dr.add_theme_constant_override("separation", 8); vb.add_child(dr)
		for did in DroneData.DRONE_ORDER:
			var idc: String = did
			var sp: Dictionary = DroneData.SPECS[idc]
			var active_d := (drone_id == idc)
			var card_p := PanelContainer.new(); card_p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var bg_d := Color(0.05, 0.14, 0.22, 0.96) if active_d else Color(0.07, 0.10, 0.15, 0.92)
			var bd_d := Color(0.22, 0.78, 1.0, 0.98) if active_d else Color(0.26, 0.34, 0.44, 0.55)
			card_p.add_theme_stylebox_override("panel", PilotHud.style_box(bg_d, bd_d, 9, 2 if active_d else 1, 10, 8))
			var cv := VBoxContainer.new(); cv.mouse_filter = Control.MOUSE_FILTER_IGNORE; cv.add_theme_constant_override("separation", 2); card_p.add_child(cv)
			var dn := Label.new(); dn.mouse_filter = Control.MOUSE_FILTER_IGNORE; dn.text = str(sp["name"]); dn.add_theme_font_size_override("font_size", 12); cv.add_child(dn)
			var dt_l := Label.new(); dt_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; dt_l.text = I18n.t("tag_" + idc); dt_l.add_theme_font_size_override("font_size", 10); dt_l.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97)); cv.add_child(dt_l)
			var cap_s := "IR+LRF+L2" if bool(sp.get("lidar_puck", false)) else ("IR+LRF" if (bool(sp["has_thermal"]) and bool(sp["has_lrf"])) else ("IR" if bool(sp["has_thermal"]) else ("RTK" if bool(sp["has_rtk"]) else "RGB")))
			var ds := Label.new(); ds.mouse_filter = Control.MOUSE_FILTER_IGNORE; ds.text = "%.3fkg · %dS · %.0fm · %d× · %s" % [float(sp["mass_kg"]), int(sp["cells"]), float(sp["battery_min"]), int(sp["max_zoom"]), cap_s]
			ds.add_theme_font_size_override("font_size", 9); ds.add_theme_color_override("font_color", Color(0.70, 0.78, 0.86)); cv.add_child(ds)
			card_p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			card_p.gui_input.connect(func(ev: InputEvent): if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT: _load_drone(idc); _show_modal("menu"); _show_banner(I18n.t("b_aircraft") + idc.to_upper(), 1.8))
			dr.add_child(card_p)

		# 2-Column Clean Layout matching Screenshot 1
		var cols := HBoxContainer.new(); cols.add_theme_constant_override("separation", 22); vb.add_child(cols)
		var lc_v := VBoxContainer.new(); lc_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; lc_v.add_theme_constant_override("separation", 7); cols.add_child(lc_v)
		var rc_v := VBoxContainer.new(); rc_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; rc_v.add_theme_constant_override("separation", 7); cols.add_child(rc_v)

		var l2 := Label.new(); l2.text = I18n.t("m_sec2"); l2.add_theme_font_size_override("font_size", 10); l2.add_theme_color_override("font_color", Color(0.24, 0.76, 0.98)); lc_v.add_child(l2)
		var qr := HBoxContainer.new(); qr.add_theme_constant_override("separation", 6); lc_v.add_child(qr)
		for q_pair in [["low", I18n.t("q_low")], ["med", I18n.t("q_med")], ["ultra", I18n.t("q_ultra")]]:
			var qkc: String = q_pair[0]
			qr.add_child(PilotHud.style_btn(_mk_btn(q_pair[1], func(): _apply_quality(qkc); _save_gfx_key("quality", qkc); _show_modal("menu")), "cyan" if graphics_quality == qkc else "default", 10))
		var exp_row := HBoxContainer.new(); exp_row.add_theme_constant_override("separation", 8); lc_v.add_child(exp_row)
		var exp_lbl := Label.new(); exp_lbl.text = "ACES EV"; exp_lbl.add_theme_font_size_override("font_size", 10); exp_lbl.add_theme_color_override("font_color", Color(0.72, 0.82, 0.92))
		var exp_sld := HSlider.new(); exp_sld.min_value = 0.50; exp_sld.max_value = 2.00; exp_sld.step = 0.05; exp_sld.value = exposure_scale; exp_sld.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var exp_val := Label.new(); exp_val.text = "%.2f×" % exposure_scale; exp_val.add_theme_font_size_override("font_size", 10)
		exp_sld.value_changed.connect(func(v: float): _apply_exposure(v); exp_val.text = "%.2f×" % v)
		exp_row.add_child(exp_lbl); exp_row.add_child(exp_sld); exp_row.add_child(exp_val)
		var tm_row := HBoxContainer.new(); tm_row.add_theme_constant_override("separation", 6); lc_v.add_child(tm_row)
		tm_row.add_child(PilotHud.style_btn(_mk_btn("ToneMap: ACES", func(): tonemap_mode_name = "aces"; _apply_tonemap(); _show_modal("menu")), "cyan" if tonemap_mode_name == "aces" else "default", 10))
		tm_row.add_child(PilotHud.style_btn(_mk_btn("ToneMap: FILMIC", func(): tonemap_mode_name = "filmic"; _apply_tonemap(); _show_modal("menu")), "cyan" if tonemap_mode_name == "filmic" else "default", 10))
		var rs_row := HBoxContainer.new(); rs_row.add_theme_constant_override("separation", 8); lc_v.add_child(rs_row)
		var rs_lbl := Label.new(); rs_lbl.text = "Scale"; rs_lbl.add_theme_font_size_override("font_size", 10); rs_lbl.add_theme_color_override("font_color", Color(0.72, 0.82, 0.92))
		var rs_sld := HSlider.new(); rs_sld.min_value = 0.50; rs_sld.max_value = 1.00; rs_sld.step = 0.05; rs_sld.value = render_scale; rs_sld.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rs_val := Label.new(); rs_val.text = "%d%%" % int(round(render_scale * 100.0)); rs_val.add_theme_font_size_override("font_size", 10)
		rs_sld.value_changed.connect(func(v: float): render_scale = v; _apply_render_scale(); _save_gfx_key("scale", v); rs_val.text = "%d%%" % int(round(v * 100.0)))
		rs_row.add_child(rs_lbl); rs_row.add_child(rs_sld); rs_row.add_child(rs_val)
		var fsr_row := HBoxContainer.new(); fsr_row.add_theme_constant_override("separation", 6); lc_v.add_child(fsr_row)
		for fm in [["off", "FSR: OFF"], ["fsr1", "FSR 1.0"], ["fsr2", "FSR 2.2"]]:
			var fmk: String = fm[0]
			fsr_row.add_child(PilotHud.style_btn(_mk_btn(fm[1], func(): fsr_mode = fmk; _apply_render_scale(); _show_modal("menu")), "cyan" if fsr_mode == fmk else "default", 10))
		var cfx_row := HBoxContainer.new(); cfx_row.add_theme_constant_override("separation", 4); lc_v.add_child(cfx_row)
		cfx_row.add_child(PilotHud.style_btn(_mk_btn("AE", func(): cam_auto_exp = not cam_auto_exp; _show_modal("menu")), "cyan" if cam_auto_exp else "default", 9))
		cfx_row.add_child(PilotHud.style_btn(_mk_btn("AF/DoF", func(): cam_dof_enabled = not cam_dof_enabled; _save_gfx_key("dof", cam_dof_enabled); _show_modal("menu")), "cyan" if cam_dof_enabled else "default", 9))
		cfx_row.add_child(PilotHud.style_btn(_mk_btn("Drops", func(): cam_lens_drops_enabled = not cam_lens_drops_enabled; _show_modal("menu")), "cyan" if cam_lens_drops_enabled else "default", 9))
		cfx_row.add_child(PilotHud.style_btn(_mk_btn("RF Noise", func(): cam_rf_noise_enabled = not cam_rf_noise_enabled; _show_modal("menu")), "cyan" if cam_rf_noise_enabled else "default", 9))
		lc_v.add_child(PilotHud.style_btn(_mk_btn("Motion Blur: %s" % [I18n.t("on") if motion_blur_user_enabled else I18n.t("off")], func(): motion_blur_user_enabled = not motion_blur_user_enabled; _sync_motion_blur(); _save_gfx_key("blur", motion_blur_user_enabled); _show_modal("menu")), "cyan" if motion_blur_user_enabled else "default", 10))

		var l4 := Label.new(); l4.text = I18n.t("m_sec4"); l4.add_theme_font_size_override("font_size", 10); l4.add_theme_color_override("font_color", Color(0.24, 0.76, 0.98)); lc_v.add_child(l4)
		var wr := HBoxContainer.new(); wr.add_theme_constant_override("separation", 6); lc_v.add_child(wr)
		for w in ["clear", "rain", "fog", "snow", "storm"]:
			var wc: String = w
			var w_lbl := I18n.t("w_" + w) if w in ["clear", "rain", "fog"] else ("Neige" if w == "snow" else "Orage")
			wr.add_child(PilotHud.style_btn(_mk_btn(w_lbl, func(): _apply_weather(wc); _show_modal("menu")), "cyan" if weather == wc else "default", 9))
		var w_row := HBoxContainer.new(); w_row.add_theme_constant_override("separation", 8); lc_v.add_child(w_row)
		var w_sld := HSlider.new(); w_sld.min_value = 0.0; w_sld.max_value = 14.0; w_sld.step = 0.5; w_sld.value = wind_speed; w_sld.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var w_val := Label.new(); w_val.text = "%.1f m/s" % wind_speed; w_val.add_theme_font_size_override("font_size", 11)
		w_sld.value_changed.connect(func(v: float): wind_speed = v; w_val.text = "%.1f m/s" % v)
		w_row.add_child(w_sld); w_row.add_child(w_val)

		var l6 := Label.new(); l6.text = I18n.t("m_sec6"); l6.add_theme_font_size_override("font_size", 10); l6.add_theme_color_override("font_color", Color(0.24, 0.76, 0.98)); lc_v.add_child(l6)
		var pr_pal := HBoxContainer.new(); pr_pal.add_theme_constant_override("separation", 6); lc_v.add_child(pr_pal)
		for p_pair in [["ironbow", I18n.t("pal_iron")], ["whitehot", I18n.t("pal_white")], ["blackhot", I18n.t("pal_black")]]:
			var pk: String = p_pair[0]
			pr_pal.add_child(PilotHud.style_btn(_mk_btn(p_pair[1], func(): palette = pk; if cam_mode == "thermal": WorldBuilder.apply_thermal(world, true, palette, emissivity); _show_modal("menu")), "cyan" if palette == pk else "default", 10))

		var l7 := Label.new(); l7.text = I18n.t("m_sec7"); l7.add_theme_font_size_override("font_size", 10); l7.add_theme_color_override("font_color", Color(0.24, 0.76, 0.98)); lc_v.add_child(l7)
		var g_row := HBoxContainer.new(); g_row.add_theme_constant_override("separation", 6); lc_v.add_child(g_row)
		g_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("import_glb"), func(): glb_dialog.popup_centered()), "default", 10))
		g_row.add_child(PilotHud.style_btn(_mk_btn("%s: %s" % [I18n.t("day_cycle"), I18n.t("on") if day_cycle_on else I18n.t("off")], func(): day_cycle_on = not day_cycle_on; _show_modal("menu")), "amber" if day_cycle_on else "default", 10))

		# Right Column: Lighting, Quick Jump (18 zones), RC & Payloads
		var l3 := Label.new(); l3.text = I18n.t("m_sec3"); l3.add_theme_font_size_override("font_size", 10); l3.add_theme_color_override("font_color", Color(0.24, 0.76, 0.98)); rc_v.add_child(l3)
		var tr := HBoxContainer.new(); tr.add_theme_constant_override("separation", 5); rc_v.add_child(tr)
		for t_pair in [["day", I18n.t("tod_day")], ["golden", I18n.t("tod_golden")], ["overcast", I18n.t("tod_overcast")], ["dusk", I18n.t("tod_dusk")], ["night", I18n.t("tod_night")]]:
			var tdc: String = t_pair[0]
			tr.add_child(PilotHud.style_btn(_mk_btn(t_pair[1], func(): _apply_tod(tdc); _show_modal("menu")), "cyan" if time_of_day == tdc else "default", 10))

		var l5 := Label.new(); l5.text = I18n.t("m_sec5"); l5.add_theme_font_size_override("font_size", 10); l5.add_theme_color_override("font_color", Color(0.24, 0.76, 0.98)); rc_v.add_child(l5)
		var zgrid := GridContainer.new(); zgrid.columns = 6; zgrid.add_theme_constant_override("h_separation", 4); zgrid.add_theme_constant_override("v_separation", 4); rc_v.add_child(zgrid)
		for sc_all in ["helipad", "solar", "substation", "sar", "windfarm", "bridge", "telecom", "wildfire", "agri", "urban", "port", "quarry", "airfield", "downtown", "refinery", "logistics", "alpine", "sports"]:
			var scc: String = sc_all
			zgrid.add_child(PilotHud.style_btn(_mk_btn(I18n.t("z_" + sc_all), func(): _reset_drone(scc); _close_modal()), "cyan" if sc_all == "helipad" else "default", 9))

		var l8 := Label.new(); l8.text = I18n.t("m_sec8"); l8.add_theme_font_size_override("font_size", 10); l8.add_theme_color_override("font_color", Color(0.24, 0.76, 0.98)); rc_v.add_child(l8)
		var m350r := HBoxContainer.new(); m350r.add_theme_constant_override("separation", 5); rc_v.add_child(m350r)
		m350r.add_child(PilotHud.style_btn(_mk_btn(I18n.t("cal_axis_btn"), func(): _show_modal("cal")), "default", 9))
		for pid in ["h20t", "h30t", "l2"]:
			var pidc: String = pid
			var pdata: Dictionary = DroneData.M350_PAYLOADS[pidc]
			m350r.add_child(PilotHud.style_btn(_mk_btn(str(pdata["id"]).to_upper(), func(): if drone_id != "m350rtk": _load_drone("m350rtk"); _apply_m350_payload(pidc); _show_modal("menu")), "cyan" if m350_payload_id == pidc else "default", 9))
		var rf_r := HBoxContainer.new(); rf_r.add_theme_constant_override("separation", 5); rc_v.add_child(rf_r)
		for rfk in ["rth", "hover", "land"]:
			var rfc: String = rfk
			rf_r.add_child(PilotHud.style_btn(_mk_btn("FS:" + rfk.to_upper(), func(): radio_failsafe = rfc; _show_modal("menu")), "amber" if radio_failsafe == rfc else "default", 9))
		var chk_ar := CheckBox.new(); chk_ar.text = I18n.t("auto_rth"); chk_ar.button_pressed = auto_rth_enabled
		chk_ar.toggled.connect(func(on: bool): auto_rth_enabled = on)
		rf_r.add_child(chk_ar)
		for tc in [-5.0, 20.0, 40.0]:
			var tcc: float = tc
			rf_r.add_child(PilotHud.style_btn(_mk_btn("%d°C" % int(tc), func(): ambient_temp_c = tcc; _show_modal("menu")), "cyan" if absf(ambient_temp_c - tcc) < 1.0 else "default", 9))

		var cta := HBoxContainer.new(); cta.add_theme_constant_override("separation", 12); vb.add_child(cta)
		var feat_l := Label.new(); feat_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; feat_l.add_theme_font_size_override("font_size", 10); feat_l.add_theme_color_override("font_color", Color(0.66, 0.74, 0.84))
		feat_l.text = I18n.t("m_features")
		cta.add_child(feat_l)
		cta.add_child(PilotHud.style_btn(_mk_btn(_course_tr("🏁 Parcours", "🏁 Courses", "🏁 المسارات"), func(): _show_modal("courses")), "green", 11))
		var b_go := Button.new(); b_go.text = I18n.t("launch"); b_go.custom_minimum_size = Vector2(210, 40)
		b_go.add_theme_font_size_override("font_size", 12)
		b_go.add_theme_stylebox_override("normal", PilotHud.style_box(Color(0.08, 0.50, 0.96), Color(0.36, 0.78, 1.0), 8, 1, 14, 6))
		b_go.add_theme_stylebox_override("hover", PilotHud.style_box(Color(0.16, 0.60, 1.0), Color(0.60, 0.88, 1.0), 8, 1, 14, 6))
		b_go.pressed.connect(_close_modal)
		cta.add_child(b_go)
		var b_qt := PilotHud.style_btn(_mk_btn("⏻ " + I18n.t("quit_app"), func(): _quit_app()), "red", 11)
		b_qt.custom_minimum_size = Vector2(118, 40)
		cta.add_child(b_qt)

	elif which == "choose_controller_profile":
		var pinfo := input_rc.pending_profile_choice
		var info_lbl := Label.new()
		info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_lbl.text = I18n.t("ctrl_indist_msg") % [str(pinfo.get("name", "")), str(pinfo.get("guid", ""))]
		vb.add_child(info_lbl)
		var matches: Array = pinfo.get("matches", [])
		for m in matches:
			var mp: Dictionary = m
			var ppath := str(mp.get("_path", ""))
			var pname := str(mp.get("profile_name", ppath.get_file()))
			var pmode := int(mp.get("mode", 2))
			var cal_tag := "✅" if bool(mp.get("calibrated", false)) else "⚠"
			vb.add_child(PilotHud.style_btn(_mk_btn("%s %s (Mode %d) — %s" % [cal_tag, pname, pmode, ppath.get_file()], func():
				input_rc.select_profile_for_device(ppath)
				_close_modal()
				_show_banner(I18n.t("ctrl_prof_selected") % pname, 3.0)
			), "cyan", 11))
		vb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("ctrl_create_new_prof"), func():
			var np := ControllerProfile.create_default_profile(str(pinfo.get("guid", "")), str(pinfo.get("name", "")), pinfo.get("info", {}), input_rc.connected_known, false)
			var npath := ControllerProfile.unique_profile_path(str(pinfo.get("guid", "")), str(pinfo.get("name", "")))
			ControllerProfile.save_profile(npath, np, false)
			input_rc.select_profile_for_device(npath)
			cal_tab = "calib"
			input_rc.start_guided_calibration()
			_show_modal("cal")
		), "amber", 11))

	elif which == "cal":
		cal_axis_bars.clear()
		cal_btn_pills.clear()
		cal_raw_bars.clear()
		cal_raw_vals.clear()

		var tab_row := HBoxContainer.new(); tab_row.add_theme_constant_override("separation", 6); vb.add_child(tab_row)
		for tp in [["calib", I18n.t("ctrl_tab_calib")], ["profiles", I18n.t("ctrl_tab_profiles")], ["diag", I18n.t("ctrl_tab_diag")]]:
			var tk: String = tp[0]
			tab_row.add_child(PilotHud.style_btn(_mk_btn(tp[1], func(): cal_tab = tk; _show_modal("cal")), "cyan" if cal_tab == tk else "default", 10))

		cal_dev_lbl = Label.new()
		cal_dev_lbl.add_theme_font_size_override("font_size", 11)
		cal_dev_lbl.add_theme_color_override("font_color", Color(0.55, 0.90, 0.65) if input_rc.connected_dev >= 0 else Color(0.95, 0.78, 0.35))
		cal_dev_lbl.text = (I18n.t("cal_connected") % [input_rc.connected_id, input_rc.mode]) if input_rc.connected_dev >= 0 else I18n.t("cal_waiting")
		vb.add_child(cal_dev_lbl)

		var rcp_row := HBoxContainer.new(); rcp_row.add_theme_constant_override("separation", 8); vb.add_child(rcp_row)
		rcp_status_lbl = Label.new()
		rcp_status_lbl.add_theme_font_size_override("font_size", 10)
		rcp_status_lbl.add_theme_color_override("font_color", Color(0.32, 0.88, 0.56) if rc_plus_bridge.status == RcPlusBridge.STATE_CONNECTED else (Color(1.0, 0.45, 0.35) if rc_plus_bridge.status in [RcPlusBridge.STATE_VIGEM_MISSING, RcPlusBridge.STATE_USB_AUTH] else Color(0.68, 0.78, 0.88)))
		rcp_status_lbl.text = "DJI RC Plus (Pont ADB) : " + rc_plus_bridge.status_label_fr() + ((" — " + rc_plus_bridge.last_error) if rc_plus_bridge.last_error != "" else "")
		rcp_row.add_child(rcp_status_lbl)
		if rc_plus_bridge.status == RcPlusBridge.STATE_VIGEM_MISSING:
			rcp_row.add_child(PilotHud.style_btn(_mk_btn("Réessayer", func(): rc_plus_bridge.retry_after_vigem(); _show_modal("cal")), "amber", 9))

		if input_rc.connected_dev >= 0 and input_rc.profile_unrecognized and not input_rc.profile_calibrated:
			var warn_l := Label.new()
			warn_l.add_theme_font_size_override("font_size", 11)
			warn_l.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
			warn_l.text = I18n.t("ctrl_unrecognized_warn")
			vb.add_child(warn_l)

		if cal_tab == "calib":
			var top_r := HBoxContainer.new(); top_r.add_theme_constant_override("separation", 10); vb.add_child(top_r)
			var m_lbl := Label.new(); m_lbl.text = I18n.t("cal_mode_lbl"); top_r.add_child(m_lbl)
			for mi in [1, 2, 3]:
				var mic: int = mi
				top_r.add_child(PilotHud.style_btn(_mk_btn("MODE %d" % mi, func():
					input_rc.mode = mic; input_rc.save_cfg()
					if rc_hud != null: rc_hud.set_stick_mode(mic)
					_show_modal("cal")
				), "cyan" if input_rc.mode == mi else "default", 10))
			var dz_l := Label.new(); dz_l.text = "   %s: %.2f" % [I18n.t("cal_dz_lbl"), input_rc.deadzone]; top_r.add_child(dz_l)
			var dz_s := HSlider.new(); dz_s.min_value = 0.0; dz_s.max_value = 0.25; dz_s.step = 0.01; dz_s.value = input_rc.deadzone; dz_s.custom_minimum_size = Vector2(90, 16)
			dz_s.value_changed.connect(func(v: float): input_rc.deadzone = v; dz_l.text = "   %s: %.2f" % [I18n.t("cal_dz_lbl"), v]; input_rc.save_cfg())
			top_r.add_child(dz_s)
			var ex_l := Label.new(); ex_l.text = "   %s: %.2f" % [I18n.t("cal_expo_lbl"), input_rc.expo]; top_r.add_child(ex_l)
			var ex_s := HSlider.new(); ex_s.min_value = 0.0; ex_s.max_value = 0.85; ex_s.step = 0.05; ex_s.value = input_rc.expo; ex_s.custom_minimum_size = Vector2(90, 16)
			ex_s.value_changed.connect(func(v: float): input_rc.expo = v; ex_l.text = "   %s: %.2f" % [I18n.t("cal_expo_lbl"), v]; input_rc.save_cfg())
			top_r.add_child(ex_s)

			# Guided calibration bar
			var g_box := PanelContainer.new()
			g_box.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.06, 0.11, 0.18, 0.95), Color(0.20, 0.65, 0.92, 0.65), 8, 1, 10, 6))
			vb.add_child(g_box)
			var g_vb := VBoxContainer.new(); g_vb.add_theme_constant_override("separation", 4); g_box.add_child(g_vb)
			var g_row := HBoxContainer.new(); g_row.add_theme_constant_override("separation", 6); g_vb.add_child(g_row)
			g_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("ctrl_guided_start"), func(): input_rc.start_guided_calibration(); _show_modal("cal")), "cyan", 10))
			if input_rc.guided_active:
				g_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("ctrl_skip_step"), func(): input_rc.skip_calibration_step(); _show_modal("cal")), "amber", 10))
				if input_rc.guided_phase == "test":
					g_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("ctrl_validate_save"), func():
						input_rc.confirm_guided_calibration()
						_show_banner(I18n.t("ctrl_calib_saved"), 2.5)
						_show_modal("cal")
					), "green", 10))
				g_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("ctrl_cancel"), func(): input_rc.cancel_guided_calibration(); _show_modal("cal")), "red", 10))
			cal_guided_lbl = Label.new()
			cal_guided_lbl.add_theme_font_size_override("font_size", 11)
			cal_guided_lbl.add_theme_color_override("font_color", Color(0.99, 0.86, 0.25))
			cal_guided_lbl.text = input_rc.guided_status if input_rc.guided_active else ""
			g_vb.add_child(cal_guided_lbl)

			var mid_r := HBoxContainer.new(); mid_r.add_theme_constant_override("separation", 14); vb.add_child(mid_r)
			var ax_col := VBoxContainer.new(); ax_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ax_col.add_theme_constant_override("separation", 5); mid_r.add_child(ax_col)
			for a_pair in [["yaw", "YAW"], ["thr", "THROTTLE"], ["roll", "ROLL"], ["pitch", "PITCH"], ["gimbal_wheel", "GIMBAL"], ["zoom_wheel", "ZOOM"]]:
				var ak: String = a_pair[0]
				var ar := HBoxContainer.new(); ar.add_theme_constant_override("separation", 6); ax_col.add_child(ar)
				var al := Label.new(); al.text = a_pair[1]; al.custom_minimum_size = Vector2(72, 0); al.add_theme_font_size_override("font_size", 10); ar.add_child(al)
				var opt := OptionButton.new(); opt.custom_minimum_size = Vector2(82, 22)
				opt.add_item("—", -1)
				for ai in range(InputRC.MAX_RAW_AXES): opt.add_item("%s %d" % [I18n.t("cal_axis"), ai], ai)
				var cur_ax := int(input_rc.axes.get(ak, -1))
				opt.selected = 0 if cur_ax < 0 else clampi(cur_ax + 1, 1, InputRC.MAX_RAW_AXES)
				opt.item_selected.connect(func(idx: int): input_rc.axes[ak] = -1 if idx == 0 else (idx - 1); input_rc.save_cfg())
				ar.add_child(opt)
				var inv_cb := CheckBox.new(); inv_cb.text = I18n.t("cal_inv"); inv_cb.button_pressed = bool(input_rc.inv.get(ak, false))
				inv_cb.toggled.connect(func(on: bool): input_rc.inv[ak] = on; input_rc.save_cfg())
				ar.add_child(inv_cb)
				var sn_s := HSlider.new(); sn_s.min_value = 0.4; sn_s.max_value = 1.5; sn_s.step = 0.05; sn_s.value = float(input_rc.sens_axis.get(ak, 1.0)); sn_s.custom_minimum_size = Vector2(48, 16); sn_s.tooltip_text = I18n.t("cal_sens") + " " + a_pair[1]
				sn_s.value_changed.connect(func(v: float): input_rc.sens_axis[ak] = v; input_rc.save_cfg())
				ar.add_child(sn_s)
				var ex_a := HSlider.new(); ex_a.min_value = 0.0; ex_a.max_value = 0.85; ex_a.step = 0.05; ex_a.value = float(input_rc.expo_axis.get(ak, input_rc.expo)); ex_a.custom_minimum_size = Vector2(48, 16); ex_a.tooltip_text = "Expo " + a_pair[1]
				ex_a.value_changed.connect(func(v: float): input_rc.expo_axis[ak] = v; input_rc.save_cfg())
				ar.add_child(ex_a)
				var bar := Control.new(); bar.custom_minimum_size = Vector2(105, 16); bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				bar.draw.connect(func():
					var mv := input_rc.get_mapped_axes_dict()
					var val: float = float(mv.get(ak, 0.0))
					bar.draw_rect(Rect2(Vector2.ZERO, bar.size), Color(0.08, 0.12, 0.18))
					bar.draw_line(Vector2(bar.size.x * 0.5, 0), Vector2(bar.size.x * 0.5, bar.size.y), Color(0.35, 0.45, 0.58), 1.0)
					var px := (bar.size.x * 0.5) + val * (bar.size.x * 0.45)
					bar.draw_rect(Rect2(px - 5.0, 2.0, 10.0, bar.size.y - 4.0), Color(0.22, 0.78, 1.0))
				)
				cal_axis_bars[ak] = bar
				ar.add_child(bar)

			# Right panel: Live 2-stick visualizer + Expo curve preview
			var vis_col := VBoxContainer.new(); vis_col.add_theme_constant_override("separation", 6); mid_r.add_child(vis_col)
			cal_sticks_ctrl = Control.new(); cal_sticks_ctrl.custom_minimum_size = Vector2(230, 118)
			cal_sticks_ctrl.draw.connect(func():
				var mv := input_rc.get_mapped_axes_dict()
				var lx_v: float = float(mv["yaw"]) if input_rc.mode != 3 else float(mv["roll"])
				var ly_v: float = float(mv["thr"]) if input_rc.mode == 2 else float(mv["pitch"])
				var rx_v: float = float(mv["roll"]) if input_rc.mode != 3 else float(mv["yaw"])
				var ry_v: float = float(mv["pitch"]) if input_rc.mode == 2 else float(mv["thr"])
				var font := ThemeDB.fallback_font
				for sp_i in [
					{"c": Vector2(56, 52), "v": Vector2(lx_v, -ly_v), "t": "%s: %.2f, %.2f" % [I18n.t("cal_stick_l"), lx_v, ly_v]},
					{"c": Vector2(174, 52), "v": Vector2(rx_v, -ry_v), "t": "%s: %.2f, %.2f" % [I18n.t("cal_stick_r"), rx_v, ry_v]},
				]:
					var sc_c: Vector2 = sp_i["c"]
					cal_sticks_ctrl.draw_circle(sc_c, 42.0, Color(0.04, 0.06, 0.10))
					cal_sticks_ctrl.draw_arc(sc_c, 42.0, 0, TAU, 32, Color(0.28, 0.42, 0.56), 1.6)
					cal_sticks_ctrl.draw_line(sc_c - Vector2(42, 0), sc_c + Vector2(42, 0), Color(0.20, 0.28, 0.36), 1.0)
					cal_sticks_ctrl.draw_line(sc_c - Vector2(0, 42), sc_c + Vector2(0, 42), Color(0.20, 0.28, 0.36), 1.0)
					var dp: Vector2 = sc_c + (sp_i["v"] as Vector2) * 34.0
					cal_sticks_ctrl.draw_circle(dp, 8.0, Color(0.22, 0.78, 1.0))
					cal_sticks_ctrl.draw_string(font, sc_c + Vector2(-34, 58), str(sp_i["t"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.75, 0.86, 0.96))
			)
			vis_col.add_child(cal_sticks_ctrl)

			cal_expo_ctrl = Control.new(); cal_expo_ctrl.custom_minimum_size = Vector2(230, 72)
			cal_expo_ctrl.draw.connect(func():
				var w := cal_expo_ctrl.size.x; var h := cal_expo_ctrl.size.y
				cal_expo_ctrl.draw_rect(Rect2(Vector2.ZERO, cal_expo_ctrl.size), Color(0.04, 0.06, 0.10))
				cal_expo_ctrl.draw_line(Vector2(0, h * 0.5), Vector2(w, h * 0.5), Color(0.20, 0.28, 0.36), 1.0)
				cal_expo_ctrl.draw_line(Vector2(w * 0.5, 0), Vector2(w * 0.5, h), Color(0.20, 0.28, 0.36), 1.0)
				var pts := PackedVector2Array()
				for i in range(41):
					var x := -1.0 + float(i) * 0.05
					var y := Analysis.shape_axis(x, input_rc.deadzone, input_rc.expo, 0.0, false)
					pts.append(Vector2((x * 0.5 + 0.5) * w, (0.5 - y * 0.45) * h))
				cal_expo_ctrl.draw_polyline(pts, Color(0.22, 0.78, 1.0), 2.0)
				var font := ThemeDB.fallback_font
				cal_expo_ctrl.draw_string(font, Vector2(6, 12), "EXPO %.2f / DZ %.2f" % [input_rc.expo, input_rc.deadzone], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.68, 0.82, 0.94))
			)
			vis_col.add_child(cal_expo_ctrl)

			var pr := HBoxContainer.new(); pr.add_theme_constant_override("separation", 6); vb.add_child(pr)
			pr.add_child(PilotHud.style_btn(_mk_btn(I18n.t("wiz4_btn"), func(): input_rc.start_full_wizard(); wiz_lbl.text = input_rc.wiz_status), "cyan", 10))
			pr.add_child(PilotHud.style_btn(_mk_btn(I18n.t("wiz_btn"), func(): input_rc.start_right_stick_wizard(); wiz_lbl.text = input_rc.wiz_status), "default", 10))
			pr.add_child(PilotHud.style_btn(_mk_btn("XBOX / STANDARD", func(): input_rc.apply_preset_xbox(); _show_modal("cal"); _show_banner("PRESET: XBOX (Ax0–3)", 1.8)), "default", 10))
			pr.add_child(PilotHud.style_btn(_mk_btn("USB 0810 (R=Ax5, P=Ax2)", func(): input_rc.apply_preset_0810(); _show_modal("cal"); _show_banner("PRESET: USB 0810", 2.0)), "default", 10))
			var fr := HBoxContainer.new(); fr.add_theme_constant_override("separation", 6); vb.add_child(fr)
			fr.add_child(_mk_btn(I18n.t("inv_pitch"), func(): input_rc.inv["pitch"] = not bool(input_rc.inv["pitch"]); input_rc.save_cfg(); _show_modal("cal")))
			fr.add_child(_mk_btn(I18n.t("inv_roll"), func(): input_rc.inv["roll"] = not bool(input_rc.inv["roll"]); input_rc.save_cfg(); _show_modal("cal")))
			fr.add_child(_mk_btn(I18n.t("swap_xy"), func(): input_rc.swap_right_stick(); _show_modal("cal"); _show_banner(I18n.t("cal_swapped") % [input_rc.axes["roll"], input_rc.axes["pitch"]], 1.8)))
			fr.add_child(_mk_btn(I18n.t("trim"), func(): _show_banner(I18n.t("cal_trim_ok") if input_rc.center_trim() else I18n.t("cal_trim_none"), 2.0)))

			var btn_sum := Label.new(); btn_sum.add_theme_font_size_override("font_size", 10); btn_sum.add_theme_color_override("font_color", Color(0.68, 0.82, 0.94))
			btn_sum.text = "Boutons : RTH=%s · Pause=%s · Photo=%s · REC=%s · Modes=%s" % [
				"B%d" % int(input_rc.buttons["rth"]) if int(input_rc.buttons["rth"]) >= 0 else "—",
				"B%d" % int(input_rc.buttons["pause"]) if int(input_rc.buttons["pause"]) >= 0 else "—",
				"B%d" % int(input_rc.buttons["photo"]) if int(input_rc.buttons["photo"]) >= 0 else "—",
				"B%d" % int(input_rc.buttons["rec"]) if int(input_rc.buttons["rec"]) >= 0 else "—",
				"B%d" % int(input_rc.buttons["modes"]) if int(input_rc.buttons["modes"]) >= 0 else "—",
			]
			vb.add_child(btn_sum)
			wiz_lbl = Label.new(); wiz_lbl.text = input_rc.wiz_status; wiz_lbl.add_theme_color_override("font_color", Color(0.99, 0.86, 0.25)); vb.add_child(wiz_lbl)

		elif cal_tab == "profiles":
			var fs_row := HBoxContainer.new(); fs_row.add_theme_constant_override("separation", 8); vb.add_child(fs_row)
			var fs_l := Label.new(); fs_l.text = I18n.t("ctrl_disc_fs_lbl"); fs_row.add_child(fs_l)
			for fsk in ["hover", "rth"]:
				var fsc: String = fsk
				fs_row.add_child(PilotHud.style_btn(_mk_btn(fsk.to_upper(), func():
					input_rc.disconnect_failsafe = fsc
					input_rc.save_cfg()
					_show_modal("cal")
				), "amber" if input_rc.disconnect_failsafe == fsk else "default", 10))
			fs_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("ctrl_import_btn"), func(): ctrl_import_dialog.popup_centered()), "cyan", 10))

			var sc_p := ScrollContainer.new(); sc_p.custom_minimum_size = Vector2(0, 260); vb.add_child(sc_p)
			var pv := VBoxContainer.new(); pv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; pv.add_theme_constant_override("separation", 6); sc_p.add_child(pv)
			var profs := ControllerProfile.list_profiles()
			if profs.is_empty():
				var emp := Label.new(); emp.text = I18n.t("ctrl_no_profiles"); pv.add_child(emp)
			for p in profs:
				var pd: Dictionary = p
				var ppath := str(pd.get("_path", ""))
				var is_act := (ppath == input_rc.active_profile_path and ppath != "")
				var row_p := PanelContainer.new()
				row_p.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.06, 0.14, 0.22, 0.94) if is_act else Color(0.06, 0.09, 0.14, 0.90), Color(0.22, 0.78, 1.0, 0.90) if is_act else Color(0.24, 0.34, 0.45, 0.5), 6, 1, 8, 6))
				pv.add_child(row_p)
				var pr_row := HBoxContainer.new(); pr_row.add_theme_constant_override("separation", 6); row_p.add_child(pr_row)
				var name_ed := LineEdit.new(); name_ed.text = str(pd.get("profile_name", "")); name_ed.custom_minimum_size = Vector2(180, 24)
				pr_row.add_child(name_ed)
				var meta_l := Label.new(); meta_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; meta_l.add_theme_font_size_override("font_size", 10)
				meta_l.text = "%s · Mode %d · %s" % [str(pd.get("guid", "")).substr(0, 12), int(pd.get("mode", 2)), "Calibré" if bool(pd.get("calibrated", false)) else "Non calibré"]
				pr_row.add_child(meta_l)
				pr_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("ctrl_rename_btn"), func():
					ControllerProfile.rename_profile(ppath, name_ed.text)
					if is_act: input_rc.apply_profile_dict(ControllerProfile.load_profile(ppath), ppath)
					_show_modal("cal")
				), "default", 9))
				pr_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("ctrl_recal_btn"), func():
					input_rc.select_profile_for_device(ppath)
					cal_tab = "calib"
					input_rc.start_guided_calibration()
					_show_modal("cal")
				), "cyan", 9))
				pr_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("ctrl_export_btn"), func():
					ctrl_export_src_path = ppath
					ctrl_export_dialog.current_file = ppath.get_file()
					ctrl_export_dialog.popup_centered()
				), "default", 9))
				pr_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("delete"), func():
					ControllerProfile.delete_profile(ppath)
					if is_act:
						input_rc.active_profile_path = ""
						input_rc.active_profile = {}
					_show_modal("cal")
				), "red", 9))

		else:
			# Diagnostic Brut tab
			var det := input_rc.get_device_details()
			var det_l := Label.new(); det_l.add_theme_font_size_override("font_size", 10); det_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			if bool(det.get("connected", false)):
				det_l.text = "Nom: %s  |  GUID: %s  |  Known: %s  |  Profil: %s  |  Info: %s" % [
					str(det["name"]), str(det["guid"]), str(det["known"]), str(det["profile_path"]).get_file(), JSON.stringify(det["info"])
				]
			else:
				det_l.text = I18n.t("cal_waiting")
			vb.add_child(det_l)

			raw_axes_lbl = Label.new(); raw_axes_lbl.text = input_rc.raw_axes_text(); raw_axes_lbl.add_theme_font_size_override("font_size", 10); vb.add_child(raw_axes_lbl)
			var rgrid := GridContainer.new(); rgrid.columns = 2; rgrid.add_theme_constant_override("h_separation", 14); rgrid.add_theme_constant_override("v_separation", 4); vb.add_child(rgrid)
			for ai in range(InputRC.MAX_RAW_AXES):
				var ax_i: int = ai
				var rr := HBoxContainer.new(); rr.add_theme_constant_override("separation", 6); rgrid.add_child(rr)
				var al := Label.new(); al.text = "Ax%d" % ax_i; al.custom_minimum_size = Vector2(36, 0); al.add_theme_font_size_override("font_size", 10); rr.add_child(al)
				var rb := Control.new(); rb.custom_minimum_size = Vector2(180, 14)
				rb.draw.connect(func():
					var arr := input_rc.get_raw_axes_array(InputRC.MAX_RAW_AXES)
					var val := arr[ax_i] if ax_i < arr.size() else 0.0
					rb.draw_rect(Rect2(Vector2.ZERO, rb.size), Color(0.08, 0.12, 0.18))
					rb.draw_line(Vector2(rb.size.x * 0.5, 0), Vector2(rb.size.x * 0.5, rb.size.y), Color(0.35, 0.45, 0.58), 1.0)
					var px := (rb.size.x * 0.5) + clampf(val, -1.0, 1.0) * (rb.size.x * 0.45)
					rb.draw_rect(Rect2(px - 4.0, 1.0, 8.0, rb.size.y - 2.0), Color(0.22, 0.78, 1.0))
				)
				cal_raw_bars.append(rb); rr.add_child(rb)
				var vl := Label.new(); vl.text = "0.00"; vl.custom_minimum_size = Vector2(44, 0); vl.add_theme_font_size_override("font_size", 10)
				cal_raw_vals.append(vl); rr.add_child(vl)

			var bl_hdr := Label.new(); bl_hdr.text = I18n.t("cal_btn_mon"); bl_hdr.add_theme_font_size_override("font_size", 9); vb.add_child(bl_hdr)
			var bgrid := GridContainer.new(); bgrid.columns = 16; bgrid.add_theme_constant_override("h_separation", 4); bgrid.add_theme_constant_override("v_separation", 4); vb.add_child(bgrid)
			for bi in range(InputRC.MAX_RAW_BTNS):
				var bp := Panel.new(); bp.custom_minimum_size = Vector2(42, 20)
				var bl := Label.new(); bl.text = "B%d" % bi; bl.set_anchors_preset(Control.PRESET_FULL_RECT); bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; bl.add_theme_font_size_override("font_size", 9)
				bp.add_child(bl); bgrid.add_child(bp); cal_btn_pills.append(bp)

	elif which == "map":
		var mp_sub := Label.new(); mp_sub.text = I18n.t("map_sub"); mp_sub.add_theme_font_size_override("font_size", 10); vb.add_child(mp_sub)
		var m_cv := Control.new(); m_cv.custom_minimum_size = Vector2(560, 320); m_cv.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var cnt_lbl := Label.new(); cnt_lbl.text = I18n.t("map_wp_count") % waypoints.size()
		var sc_m := 2.4
		m_cv.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed:
				if ev.button_index == MOUSE_BUTTON_LEFT:
					var ctr := m_cv.size * 0.5
					var mb := ev as InputEventMouseButton
					var wx: float = (mb.position.x - ctr.x) / sc_m
					var wz: float = (mb.position.y - ctr.y) / sc_m
					var wp := Vector3(wx, map_alt, wz)
					is_survey = false; waypoints.append(wp); _spawn_wp_marker(wp, Color(0.22, 0.74, 0.97)); _rebuild_route_line()
					var est := FlightPlan.estimate_mission(waypoints, 8.5, spec, battery_pct)
					cnt_lbl.text = "%d WP · %.0fm · ETA %s · Batt %.0f%% (%s)" % [waypoints.size(), float(est["dist_m"]), FlightPlan.fmt_mmss(float(est["eta_s"])), float(est["batt_need_pct"]), I18n.t("ok") if bool(est["safe"]) else I18n.t("low_reserve")]
					m_cv.queue_redraw()
				elif ev.button_index == MOUSE_BUTTON_RIGHT and waypoints.size() > 0:
					waypoints.pop_back(); _rebuild_route_line()
					cnt_lbl.text = I18n.t("map_wp_count") % waypoints.size(); m_cv.queue_redraw()
		)
		m_cv.draw.connect(func():
			var ctr := m_cv.size * 0.5
			var font := ThemeDB.fallback_font
			m_cv.draw_rect(Rect2(Vector2.ZERO, m_cv.size), Color(0.03, 0.07, 0.11))
			for gx in range(0, int(m_cv.size.x), 40): m_cv.draw_line(Vector2(gx, 0), Vector2(gx, m_cv.size.y), Color(0.5, 0.65, 0.8, 0.10))
			for gy in range(0, int(m_cv.size.y), 40): m_cv.draw_line(Vector2(0, gy), Vector2(m_cv.size.x, gy), Color(0.5, 0.65, 0.8, 0.10))
			m_cv.draw_rect(Rect2(0, ctr.y - 6, m_cv.size.x, 12), Color(0.14, 0.18, 0.24))
			m_cv.draw_rect(Rect2(ctr.x - 6, 0, 12, m_cv.size.y), Color(0.14, 0.18, 0.24))
			for z_d in [
				{"n": "SOLAR", "x": -38.0, "z": -45.0, "w": 44.0, "d": 36.0, "c": Color(0.23, 0.51, 0.96, 0.30)},
				{"n": "SUBST.", "x": 42.0, "z": -40.0, "w": 38.0, "d": 34.0, "c": Color(0.98, 0.45, 0.09, 0.30)},
				{"n": "WAREH.", "x": -40.0, "z": 35.0, "w": 30.0, "d": 20.0, "c": Color(0.58, 0.64, 0.72, 0.32)},
				{"n": "SAR", "x": 47.0, "z": 43.0, "w": 42.0, "d": 38.0, "c": Color(0.13, 0.77, 0.37, 0.26)},
			]:
				var rx := ctr.x + (float(z_d["x"]) - float(z_d["w"]) * 0.5) * sc_m
				var ry := ctr.y + (float(z_d["z"]) - float(z_d["d"]) * 0.5) * sc_m
				m_cv.draw_rect(Rect2(rx, ry, float(z_d["w"]) * sc_m, float(z_d["d"]) * sc_m), z_d["c"])
				m_cv.draw_string(font, Vector2(ctr.x + float(z_d["x"]) * sc_m - 18, ctr.y + float(z_d["z"]) * sc_m), str(z_d["n"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.92, 0.96, 1.0))
			if world.has("nfz_pos"):
				var nfz: Vector2 = world["nfz_pos"]
				m_cv.draw_circle(ctr + nfz * sc_m, float(world.get("nfz_r", 16.0)) * sc_m, Color(0.94, 0.27, 0.27, 0.24))
				m_cv.draw_arc(ctr + nfz * sc_m, float(world.get("nfz_r", 16.0)) * sc_m, 0, TAU, 32, Color(0.94, 0.27, 0.27, 0.85), 1.5)
			for i in range(waypoints.size()):
				var p := ctr + Vector2(waypoints[i].x, waypoints[i].z) * sc_m
				if i > 0:
					var pp := ctr + Vector2(waypoints[i - 1].x, waypoints[i - 1].z) * sc_m
					m_cv.draw_line(pp, p, Color(0.22, 0.78, 1.0), 2.0)
				m_cv.draw_circle(p, 5.0, Color(0.22, 0.78, 1.0))
				m_cv.draw_string(font, p + Vector2(-4, -8), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE)
			for pin in pins:
				m_cv.draw_circle(ctr + Vector2(float(pin["x"]), float(pin["z"])) * sc_m, 4.0, Color(0.98, 0.45, 0.09))
			m_cv.draw_circle(ctr + Vector2(pos.x, pos.z) * sc_m, 6.0, Color(0.16, 0.88, 0.44))
		)
		vb.add_child(m_cv)
		var mr := HBoxContainer.new(); mr.add_theme_constant_override("separation", 10); vb.add_child(mr)
		var alt_l := Label.new(); alt_l.text = I18n.t("map_alt_wp") % int(map_alt); mr.add_child(alt_l)
		var alt_s := HSlider.new(); alt_s.min_value = 6; alt_s.max_value = 80; alt_s.step = 2; alt_s.value = map_alt; alt_s.custom_minimum_size = Vector2(140, 18)
		alt_s.value_changed.connect(func(v: float): map_alt = v; alt_l.text = I18n.t("map_alt_wp") % int(v))
		mr.add_child(alt_s); mr.add_child(cnt_lbl)
		var mb := HBoxContainer.new(); mb.add_theme_constant_override("separation", 8); vb.add_child(mb)
		mb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("clear"), func(): waypoints.clear(); _rebuild_route_line(); for c in wp_group.get_children(): c.queue_free(); cnt_lbl.text = I18n.t("map_wp_count") % 0; m_cv.queue_redraw())))
		mb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("undo"), func(): if waypoints.size() > 0: waypoints.pop_back(); _rebuild_route_line(); cnt_lbl.text = I18n.t("map_wp_count") % waypoints.size(); m_cv.queue_redraw())))
		mb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("clear_lidar"), func(): lidar_count = 0; if lidar_mm != null: lidar_mm.multimesh.visible_instance_count = 0; _show_banner(I18n.t("map_lidar_clr"), 1.5))))
		mb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("map_run"), func(): _close_modal(); _toggle_mission_run()), "green", 11))

	elif which == "drills":
		var dr_sub := Label.new(); dr_sub.text = I18n.t("drills_sub"); vb.add_child(dr_sub)
		var dgrid := GridContainer.new(); dgrid.columns = 2; dgrid.add_theme_constant_override("h_separation", 12); dgrid.add_theme_constant_override("v_separation", 12); vb.add_child(dgrid)
		for dk in DRILLS.keys():
			var d: Dictionary = DRILLS[dk]
			var d_t := I18n.t(str(d.get("tkey", d["title"])))
			var d_d := I18n.t(str(d.get("dkey", d["desc"])))
			var dc := PanelContainer.new(); dc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; dc.custom_minimum_size = Vector2(360, 125)
			dc.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.05, 0.08, 0.13, 0.96), Color(0.98, 0.65, 0.14, 0.65), 10, 1, 14, 12))
			var dv := VBoxContainer.new(); dv.add_theme_constant_override("separation", 4); dc.add_child(dv)
			var dt := Label.new(); dt.text = "🏆 " + d_t; dt.add_theme_font_size_override("font_size", 14); dv.add_child(dt)
			var dm := Label.new(); dm.text = "%ds · %s · %s" % [int(d["time"]), I18n.t("tod_" + str(d["tod"])).to_upper(), I18n.t("w_" + str(d["weather"])).to_upper()]; dm.add_theme_font_size_override("font_size", 10); dm.add_theme_color_override("font_color", Color(0.98, 0.72, 0.24)); dv.add_child(dm)
			var dd := Label.new(); dd.text = d_d; dd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; dd.add_theme_font_size_override("font_size", 10); dd.add_theme_color_override("font_color", Color(0.72, 0.80, 0.88)); dv.add_child(dd)
			var d_ref := d
			var d_t_ref := d_t
			dv.add_child(PilotHud.style_btn(_mk_btn(I18n.t("drill_start"), func():
				active_drill = d_ref; drill_time = float(d_ref["time"]); drill_hits = {}
				_apply_tod(str(d_ref["tod"])); _apply_weather(str(d_ref["weather"]))
				wind_speed = float(d_ref["wind"])
				if bool(d_ref["spotlight"]): (drone_model["spot"] as SpotLight3D).visible = true
				_reset_drone(str(d_ref["scenario"]))
				_close_modal()
				_show_banner(I18n.t("drill_banner") + d_t_ref.to_upper(), 3.8)
			), "amber", 10))
			dgrid.add_child(dc)

	elif which == "survey":
		var sv_info := Label.new(); sv_info.add_theme_font_size_override("font_size", 10); sv_info.add_theme_color_override("font_color", Color(0.65, 0.80, 0.94))
		sv_info.text = I18n.t("survey_sub")
		vb.add_child(sv_info)
		var zr := GridContainer.new(); zr.columns = 4; vb.add_child(zr)
		for zk in DroneData.SURVEY_ZONES.keys():
			var zkc: String = zk
			zr.add_child(_mk_btn(I18n.t("z_" + zkc).to_upper() + " " + I18n.t("survey_grid"), func():
				survey_zone_key = zkc
				waypoints = DroneData.generate_grid_waypoints(zkc, 22.0, 10.0, false)
				for c in wp_group.get_children(): c.queue_free()
				for p in waypoints: _spawn_wp_marker(p, Color(0.13, 0.77, 0.37))
				wp_index = 0; is_survey = true; _rebuild_route_line(); flight_state = "mission"; gimbal_pitch = -90.0
				var se := FlightPlan.estimate_mission(waypoints, 6.8, spec, battery_pct)
				_show_banner("%s %s: %.0fm · ETA %s · Batt %.0f%%" % [I18n.t("survey_lbl"), I18n.t("z_" + zkc).to_upper(), float(se["dist_m"]), FlightPlan.fmt_mmss(float(se["eta_s"])), float(se["batt_need_pct"])], 3.8)
				_close_modal()
			))
			zr.add_child(_mk_btn(I18n.t("z_" + zkc).to_upper() + " " + I18n.t("survey_3dx"), func():
				survey_zone_key = zkc
				waypoints = DroneData.generate_grid_waypoints(zkc, 22.0, 10.0, true)
				for c in wp_group.get_children(): c.queue_free()
				for p in waypoints: _spawn_wp_marker(p, Color(0.13, 0.77, 0.37))
				wp_index = 0; is_survey = true; _rebuild_route_line(); flight_state = "mission"; gimbal_pitch = -90.0
				var se2 := FlightPlan.estimate_mission(waypoints, 6.8, spec, battery_pct)
				_show_banner("%s %s: %.0fm · ETA %s · Batt %.0f%%" % [I18n.t("crosshatch_lbl"), I18n.t("z_" + zkc).to_upper(), float(se2["dist_m"]), FlightPlan.fmt_mmss(float(se2["eta_s"])), float(se2["batt_need_pct"])], 3.8)
				_close_modal()
			))

	elif which == "logs":
		var prof_c := Database.get_profile()
		var crashes_cnt := int(prof_c.get("total_crashes", 0))
		var deb_msgs := {"empty": I18n.t("deb_empty"), "smooth": I18n.t("deb_smooth"), "safety": I18n.t("deb_safety"), "batt": I18n.t("deb_batt"), "good": I18n.t("deb_good")}
		var debrief := Analysis.compute_debriefing(flight_log, min_obs_seen, crashes_cnt, battery_pct, deb_msgs)
		var cov := Analysis.compute_overlap_grid(survey_zone_key, photo_footprints)
		var lr := Label.new()
		lr.text = I18n.t("logs_summary") % [
			flight_log.size(), pins.size(), photo_count, str(debrief["grade"]),
			int(debrief["precision"]), int(debrief["smoothness"]), int(debrief["safety"]), int(debrief["battery"]),
		]
		vb.add_child(lr)
		var adv_l := Label.new()
		adv_l.text = "\n".join(debrief["advice"])
		adv_l.add_theme_color_override("font_color", Color(0.49, 0.83, 0.99))
		vb.add_child(adv_l)

		# Multi-channel Black-Box Telemetry Chart + Overlap Grid side-by-side
		var viz_row := HBoxContainer.new(); viz_row.add_theme_constant_override("separation", 10); vb.add_child(viz_row)
		var tl_ctrl := Control.new(); tl_ctrl.custom_minimum_size = Vector2(490, 145)
		var flog_ref := flight_log
		tl_ctrl.draw.connect(func(): PilotHud.draw_blackbox_chart(tl_ctrl, flog_ref, I18n.t("bb_title"), I18n.t("bb_alert"), I18n.t("bb_empty")))
		viz_row.add_child(tl_ctrl)

		var ov_ctrl := Control.new(); ov_ctrl.custom_minimum_size = Vector2(320, 120)
		var grid_arr: Array = cov["grid"]
		var o_cols: int = int(cov["cols"])
		var o_rows: int = int(cov["rows"])
		var cov_pct: int = int(cov["coverage_pct"])
		var ov_pct: int = int(cov["overlap_pct"])
		var z_nm := I18n.t("z_" + survey_zone_key).to_upper()
		ov_ctrl.draw.connect(func():
			ov_ctrl.draw_rect(Rect2(Vector2.ZERO, ov_ctrl.size), Color(0.03, 0.05, 0.09, 0.95))
			ov_ctrl.draw_string(ThemeDB.fallback_font, Vector2(6, 15), I18n.t("ov_title") % [z_nm, cov_pct, ov_pct], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.92, 1.0))
			var cw: float = (ov_ctrl.size.x - 12.0) / float(o_cols)
			var ch_h: float = (ov_ctrl.size.y - 24.0) / float(o_rows)
			for r_i in range(o_rows):
				for c_i in range(o_cols):
					var h_cnt: int = int(grid_arr[r_i * o_cols + c_i])
					var col := Color(0.32, 0.16, 0.16) if h_cnt == 0 else (Color(0.16, 0.65, 0.34) if h_cnt == 1 else Color(0.15, 0.78, 0.95))
					ov_ctrl.draw_rect(Rect2(6.0 + float(c_i) * cw + 1.0, 20.0 + float(r_i) * ch_h + 1.0, cw - 2.0, ch_h - 2.0), col)
		)
		viz_row.add_child(ov_ctrl)

		var z_row := HBoxContainer.new(); vb.add_child(z_row)
		var zl := Label.new(); zl.text = I18n.t("zone_map_lbl"); z_row.add_child(zl)
		for zk in DroneData.SURVEY_ZONES.keys():
			var zkc: String = zk
			z_row.add_child(_mk_btn(I18n.t("z_" + zkc).to_upper(), func(): survey_zone_key = zkc; _show_modal("logs")))

		var br := HBoxContainer.new(); vb.add_child(br)
		br.add_child(_mk_btn(I18n.t("export_csv"), _export_csv))
		br.add_child(_mk_btn(I18n.t("export_kml"), _export_kml))
		br.add_child(_mk_btn(I18n.t("replay"), func():
			if flight_log.size() > 2:
				_build_replay_ribbon()
				replay_active = true; replay_playing = true; replay_idx = 0; replay_accum = 0.0
				_close_modal()
			else:
				_show_banner(I18n.t("replay_empty"), 2.8)
		))
		br.add_child(_mk_btn(I18n.t("export_html"), func():
			var pl_nm := flight_phys.payload_name if flight_phys.payload_name != "" else "Standard"
			var rp := Analysis.export_inspection_report(Database.active_pilot, str(spec["name"]), pl_nm, pins, photo_paths, cov, debrief)
			if rp != "":
				OS.shell_open(ProjectSettings.globalize_path(rp))
				_show_banner(I18n.t("report_ok") + rp.get_file(), 3.2)
		))

	elif which == "calib_log":
		var info_l := Label.new()
		info_l.text = I18n.t("calib_sub")
		vb.add_child(info_l)
		if cal_real_log.is_empty():
			cal_real_log = Analysis.get_sample_dji_log()
			var sim_src := flight_log if flight_log.size() >= 6 else cal_real_log
			cal_result = Analysis.calibrate_from_log(cal_real_log, sim_src)
		var res_l := Label.new()
		res_l.text = I18n.t("calib_res") % [
			float(cal_result.get("rmse_alt", 0.0)), float(cal_result.get("rmse_spd", 0.0)), flight_phys.drag_scale,
		]
		vb.add_child(res_l)

		var g_ctrl := Control.new(); g_ctrl.custom_minimum_size = Vector2(760, 175)
		var rlog_ref := cal_real_log
		var slog_ref := flight_log
		g_ctrl.draw.connect(func():
			g_ctrl.draw_rect(Rect2(Vector2.ZERO, g_ctrl.size), Color(0.03, 0.05, 0.09, 0.96))
			g_ctrl.draw_string(ThemeDB.fallback_font, Vector2(10, 16), I18n.t("calib_legend"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.9, 0.95, 1.0))
			if rlog_ref.size() >= 2:
				var prev_r := Vector2(12, 162)
				var prev_s := Vector2(12, 162)
				for idx in range(rlog_ref.size()):
					var r: Dictionary = rlog_ref[idx]
					var px: float = 12.0 + (float(idx) / float(maxi(1, rlog_ref.size() - 1))) * (g_ctrl.size.x - 24.0)
					var py_r: float = 162.0 - clampf(float(r.get("alt", 0.0)) / 35.0, 0.0, 1.0) * 130.0
					var pt_r := Vector2(px, py_r)
					var sim_alt: float = float(r.get("alt", 0.0)) * clampf(flight_phys.drag_scale, 0.75, 1.25)
					if idx < slog_ref.size():
						sim_alt = float(slog_ref[idx].get("alt", sim_alt))
					var pt_s := Vector2(px, 162.0 - clampf(sim_alt / 35.0, 0.0, 1.0) * 130.0)
					if idx > 0:
						g_ctrl.draw_line(prev_r, pt_r, Color(0.18, 0.80, 0.96), 2.5)
						g_ctrl.draw_line(prev_s, pt_s, Color(0.98, 0.56, 0.16), 2.0)
					prev_r = pt_r; prev_s = pt_s
		)
		vb.add_child(g_ctrl)
		var crow := HBoxContainer.new(); vb.add_child(crow)
		crow.add_child(_mk_btn(I18n.t("calib_load"), func(): csv_dialog.popup_centered()))
		crow.add_child(_mk_btn(I18n.t("calib_apply"), func():
			var sim_s := flight_log if flight_log.size() >= 6 else Analysis.get_sample_dji_log()
			cal_result = Analysis.calibrate_from_log(cal_real_log, sim_s)
			flight_phys.drag_scale = float(cal_result["drag_scale"])
			_show_modal("calib_log")
			_show_banner(I18n.t("calib_ok") % flight_phys.drag_scale, 2.5)
		))

	elif which == "prep_mission":
		var plbl := Label.new()
		plbl.text = I18n.t("prep_hdr") % [pending_mission.get("code", ""), AcademyData.mission_title(pending_mission, I18n.current_lang)]
		vb.add_child(plbl)
		var c1 := CheckBox.new(); c1.text = I18n.t("prep_c1"); vb.add_child(c1)
		var c2 := CheckBox.new(); c2.text = I18n.t("prep_c2") % [wind_speed, ambient_temp_c]; vb.add_child(c2)
		var c3 := CheckBox.new(); c3.text = I18n.t("prep_c3"); vb.add_child(c3)
		var rth_r := HBoxContainer.new(); vb.add_child(rth_r)
		var rl_l := Label.new(); rl_l.text = I18n.t("prep_rth_lbl"); rth_r.add_child(rl_l)
		for ra in [25.0, 35.0, 50.0]:
			var rac: float = ra
			rth_r.add_child(_mk_btn("%dm" % int(ra), func(): spec["rth_alt"] = rac; _show_banner(I18n.t("prep_rth_set") % int(rac), 1.8)))
		vb.add_child(_mk_btn(I18n.t("prep_go"), func():
			if not (c1.button_pressed and c2.button_pressed and c3.button_pressed):
				_show_banner(I18n.t("prep_missing"), 2.5)
				return
			prep_confirmed = true
			var pm := pending_mission
			pending_mission = {}
			if not pm.is_empty():
				_start_mission(pm)
			else:
				_close_modal()
		))

	elif which == "scenario_editor":
		var elbl := Label.new()
		elbl.text = I18n.t("ed_sub") % [pos.x, pos.z]
		vb.add_child(elbl)
		var er1 := HBoxContainer.new(); vb.add_child(er1)
		er1.add_child(_mk_btn(I18n.t("ed_obs"), func():
			_add_custom_item("obstacle", Vector3(pos.x + 8.0, 7.0, pos.z - 8.0))
			_show_banner(I18n.t("ed_obs_ok"), 2.0)
		))
		er1.add_child(_mk_btn(I18n.t("ed_th"), func():
			_add_custom_item("thermal", Vector3(pos.x + 6.0, maxf(1.2, pos.y - 2.0), pos.z - 6.0))
			_show_banner(I18n.t("ed_th_ok"), 2.0)
		))
		er1.add_child(_mk_btn(I18n.t("ed_wp"), func():
			_add_waypoint()
		))
		var er2 := HBoxContainer.new(); vb.add_child(er2)
		er2.add_child(_mk_btn(I18n.t("ed_ice"), func():
			ambient_temp_c = -3.0; _apply_weather("rain"); _show_banner(I18n.t("ed_ice_ok"), 2.5)
		))
		er2.add_child(_mk_btn(I18n.t("ed_gps"), func():
			gps_failed_sim = true; flight_mode = "atti"; _show_banner(I18n.t("ed_gps_ok"), 2.5)
		))
		var er3 := HBoxContainer.new(); vb.add_child(er3)
		er3.add_child(_mk_btn(I18n.t("ed_save"), func():
			_save_custom_scenarios()
			_show_banner(I18n.t("ed_save_ok") % custom_items.size(), 2.5)
		))
		er3.add_child(_mk_btn(I18n.t("ed_clr"), func():
			_clear_custom_items()
			_show_banner(I18n.t("ed_clr_ok"), 2.0)
		))

	elif which == "check":
		for ck in ["chk_1", "chk_2", "chk_3", "chk_4", "chk_5", "chk_6"]:
			var cb := CheckBox.new(); cb.text = I18n.t(ck); cb.button_pressed = true; vb.add_child(cb)
		vb.add_child(_mk_btn(I18n.t("takeoff"), func(): _close_modal(); _trigger_takeoff_land()))

	elif which == "pilot_prompt":
		var info_l := Label.new()
		info_l.text = I18n.t("pp_lbl") % [pending_mission.get("code", ""), AcademyData.mission_title(pending_mission, I18n.current_lang)]
		vb.add_child(info_l)
		var name_ed := LineEdit.new()
		name_ed.placeholder_text = I18n.t("pp_ph")
		name_ed.text = Database.active_pilot
		vb.add_child(name_ed)
		var start_btn := _mk_btn(I18n.t("pp_btn"), func():
			var nm := Database.select_or_create_pilot(name_ed.text)
			if nm == "":
				_show_banner(I18n.t("pp_err"), 2.5)
				return
			var pm := pending_mission
			pending_mission = {}
			if not pm.is_empty():
				_start_mission(pm)
			else:
				_show_modal("academy")
		)
		vb.add_child(start_btn)
		var existing := Database.list_pilots()
		if existing.size() > 0:
			var elbl := Label.new(); elbl.text = I18n.t("pp_existing"); vb.add_child(elbl)
			var erow := HBoxContainer.new(); vb.add_child(erow)
			for pnm in existing:
				var pnc: String = pnm
				erow.add_child(_mk_btn(pnc, func():
					Database.select_or_create_pilot(pnc)
					var pm := pending_mission
					pending_mission = {}
					if not pm.is_empty():
						_start_mission(pm)
					else:
						_show_modal("academy")
				))

	elif which == "pilots":
		var gs := Database.get_global_stats()
		var kpi_bar := HBoxContainer.new(); kpi_bar.add_theme_constant_override("separation", 8); vb.add_child(kpi_bar)
		for kp in [
			[I18n.t("kpi_pilots"), str(gs["pilots_count"])],
			[I18n.t("kpi_cert"), str(gs["certified_count"])],
			[I18n.t("kpi_flights"), str(gs["total_flights"])],
			[I18n.t("kpi_hours"), "%.2fh" % float(gs["total_hours"])],
			[I18n.t("kpi_crashes"), str(gs["total_crashes"])],
			[I18n.t("kpi_avg"), "%d%%" % int(gs["avg_readiness_pct"])],
		]:
			var kc := PilotHud.make_telem_card(kp[0], kp[1], 118.0)
			(kc["panel"] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			kpi_bar.add_child(kc["panel"])
		var p_in := HBoxContainer.new(); vb.add_child(p_in)
		var new_ed := LineEdit.new()
		new_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		new_ed.placeholder_text = I18n.t("p_ph")
		p_in.add_child(new_ed)
		p_in.add_child(_mk_btn(I18n.t("p_add"), func():
			if Database.select_or_create_pilot(new_ed.text) != "":
				_show_modal("pilots")
		))
		p_in.add_child(_mk_btn(I18n.t("p_exp_csv"), func():
			var ep := Database.export_all_csv()
			_show_banner(I18n.t("p_db_exp") + ep, 3.5)
		))
		var list := Database.list_pilots()
		if list.is_empty():
			var empty_l := Label.new(); empty_l.text = I18n.t("p_empty"); vb.add_child(empty_l)
		else:
			var scroll := ScrollContainer.new(); scroll.custom_minimum_size = Vector2(0, 170); vb.add_child(scroll)
			var list_v := VBoxContainer.new(); list_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(list_v)
			for pnm in list:
				var pnc: String = pnm
				var prof := Database.get_profile(pnc)
				var s := Database.get_pilot_summary(pnc)
				var row := HBoxContainer.new(); list_v.add_child(row)
				var lbl := Label.new(); lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var mark := "▶ " if pnc == Database.active_pilot else ""
				lbl.text = I18n.t("p_row_fmt") % [
					mark, pnc, int(prof.get("total_flights", 0)), int(prof.get("total_crashes", 0)),
					float(prof.get("total_flight_sec", 0.0)), int(s["passed"]), int(s["total"]),
					int(s["pct"]), int(s["stars"]), int(s["max_stars"]),
				]
				row.add_child(lbl)
				row.add_child(_mk_btn(I18n.t("select"), func(): Database.select_or_create_pilot(pnc); _show_modal("pilots")))
				row.add_child(_mk_btn(I18n.t("delete"), func(): Database.delete_pilot(pnc); _show_modal("pilots")))
		if Database.active_pilot != "":
			var aprof := Database.get_profile()
			var hist: Array = aprof.get("history", [])
			var hl := Label.new()
			hl.text = I18n.t("p_recent") % Database.active_pilot
			vb.add_child(hl)
			var htxt := ""
			for i in range(mini(5, hist.size())):
				var h: Dictionary = hist[i]
				htxt += "%s · %s · %s · %s · %.1fs · %d\n" % [h["date"], h["mission"], h["drone"], h["status"], float(h["duration_s"]), int(h["score"])]
			var hbody := Label.new()
			hbody.text = htxt if htxt != "" else I18n.t("p_no_hist")
			vb.add_child(hbody)
			# Instructor pedagogical notes + printable Certificate HTML
			var nlbl := Label.new(); nlbl.text = I18n.t("p_note_lbl"); vb.add_child(nlbl)
			var ned := LineEdit.new()
			ned.text = str(aprof.get("instructor_note", ""))
			ned.placeholder_text = I18n.t("p_note_ph")
			vb.add_child(ned)
			var arow := HBoxContainer.new(); vb.add_child(arow)
			arow.add_child(_mk_btn(I18n.t("p_save_note"), func():
				Database.set_pilot_note(Database.active_pilot, ned.text)
				_show_banner(I18n.t("p_note_ok"), 2.0)
			))
			arow.add_child(_mk_btn(I18n.t("p_cert_btn"), func():
				var cp := Database.export_pilot_certificate_html(Database.active_pilot)
				if cp != "":
					OS.shell_open(ProjectSettings.globalize_path(cp))
					_show_banner(I18n.t("p_cert_ok") + cp.get_file(), 3.5)
			))

	elif which == "instructor":
		var il := Label.new()
		il.text = I18n.t("inst_sub")
		vb.add_child(il)
		var r1 := HBoxContainer.new(); vb.add_child(r1)
		r1.add_child(_mk_btn(I18n.t("inst_gust"), func(): wind_speed = 8.0; _show_banner(I18n.t("inst_w8"), 2.5); _close_modal()))
		r1.add_child(_mk_btn(I18n.t("inst_wind12"), func(): wind_speed = 12.0; _show_banner(I18n.t("inst_w12"), 2.5); _close_modal()))
		r1.add_child(_mk_btn(I18n.t("inst_calm"), func(): wind_speed = 0.0; _show_banner(I18n.t("inst_w0"), 2.0); _close_modal()))
		var r2 := HBoxContainer.new(); vb.add_child(r2)
		r2.add_child(_mk_btn(I18n.t("inst_nogps"), func(): flight_mode = "atti"; AudioFx.low_batt(); _show_banner(I18n.t("inst_nogps_ok"), 3.5); _close_modal()))
		r2.add_child(_mk_btn(I18n.t("inst_b18"), func(): battery_pct = 18.0; AudioFx.low_batt(); _show_banner(I18n.t("inst_b18_ok"), 3.5); _close_modal()))
		r2.add_child(_mk_btn(I18n.t("inst_sig"), func(): _trigger_rth(); _close_modal()))
		var r3 := HBoxContainer.new(); vb.add_child(r3)
		r3.add_child(_mk_btn(I18n.t("inst_rain"), func(): _apply_weather("rain"); _close_modal()))
		r3.add_child(_mk_btn(I18n.t("inst_fog"), func(): _apply_weather("fog"); _close_modal()))
		r3.add_child(_mk_btn(I18n.t("inst_night"), func(): _apply_tod("night"); _close_modal()))
		r3.add_child(_mk_btn(I18n.t("inst_day"), func(): _apply_weather("clear"); _apply_tod("day"); _close_modal()))
		var r4 := HBoxContainer.new(); vb.add_child(r4)
		r4.add_child(_mk_btn(I18n.t("inst_unfreeze") if instructor_freeze else I18n.t("inst_freeze"), func():
			instructor_freeze = not instructor_freeze
			_show_banner(I18n.t("inst_frz_on") if instructor_freeze else I18n.t("inst_frz_off"), 2.0)
			_close_modal()
		))
		r4.add_child(_mk_btn("%s: %s" % [I18n.t("inst_guide"), I18n.t("on") if guided_tips else I18n.t("off")], func():
			guided_tips = not guided_tips
			_show_modal("instructor")
		))
		r4.add_child(_mk_btn(I18n.t("inst_data"), func():
			OS.shell_open(OS.get_user_data_dir())
		))
		var r5 := HBoxContainer.new(); vb.add_child(r5)
		for mi in range(4):
			var mic: int = mi
			r5.add_child(_mk_btn(I18n.t("inst_mf") % (mi + 1), func():
				dmg_sys.parts["prop_%d" % mic] = 0.0
				flight_phys.motor_health[mic] = 0.0
				AudioFx.low_batt()
				_show_banner(I18n.t("inst_mf_ok") % (mic + 1), 3.0)
				_close_modal()
			))
		r5.add_child(_mk_btn(I18n.t("inst_repair"), func():
			dmg_sys.reset()
			flight_phys.motor_health = [1.0, 1.0, 1.0, 1.0]
			_show_banner(I18n.t("inst_repair_ok"), 2.0)
		))

	elif which == "welcome":
		FlightScreenUI.build_welcome(vb, {
			"lang": I18n.current_lang,
			"db": Database,
			"step": welcome_step,
			"drone_id": drone_id,
			"refresh": func(): _show_modal("welcome"),
			"set_step": func(st: String): welcome_step = st; _show_modal("welcome"),
			"select_drone": func(did: String): _load_drone(did),
			"enter_camera": func():
				FlightScreenUI.save_last_prefs(Database.active_pilot, drone_id, true)
				_set_clean_cam_mode(true)
				view_mode = "fpv"
				_close_modal(),
		})

	elif which == "courses":
		var c_hdr := Label.new()
		c_hdr.text = _course_tr("Parcours d'obstacles", "Obstacle Courses", "مسارات العقبات")
		c_hdr.add_theme_font_size_override("font_size", 18)
		vb.add_child(c_hdr)
		var chk_apas := CheckBox.new()
		chk_apas.text = _course_tr("Activer APAS pendant le parcours", "Enable APAS during course", "تفعيل APAS أثناء المسار")
		chk_apas.button_pressed = course_apas_choice
		chk_apas.toggled.connect(func(on: bool): course_apas_choice = on)
		vb.add_child(chk_apas)
		for cd in CourseManager.list_courses():
			var cid := str(cd.get("id", ""))
			var best := Database.get_course_best(cid)
			var best_txt := ("%.2fs · %d★" % [float(best["best_time"]), int(best["best_stars"])]) if float(best.get("best_time", -1.0)) >= 0.0 else _course_tr("Aucun record", "No record", "لا يوجد رقم")
			var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10)
			var info := Label.new()
			var desc_d: Dictionary = cd.get("desc", {})
			info.text = "%s\n%s  |  %s: %s" % [CourseManager._course_name(cd, I18n.current_lang), str(desc_d.get(I18n.current_lang, desc_d.get("fr", ""))), _course_tr("Record", "Best", "الأفضل"), best_txt]
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(info)
			row.add_child(PilotHud.style_btn(_mk_btn(_course_tr("Démarrer", "Start", "بدء"), func(): _start_course(cid)), "cyan", 10))
			vb.add_child(row)
		vb.add_child(_mk_btn(_course_tr("Retour", "Back", "رجوع"), func(): _show_modal("menu")))

	elif which == "course_result":
		var res := course_last_result
		var cid_r := str(res.get("course_id", ""))
		var ok_r := (str(res.get("status", "")) == "finished")
		var t_lbl := Label.new()
		t_lbl.text = _course_tr("PARCOURS TERMINÉ", "COURSE COMPLETED", "اكتمل المسار") if ok_r else _course_tr("ÉCHEC (CRASH)", "FAILED (CRASH)", "فشل (تحطم)")
		t_lbl.add_theme_font_size_override("font_size", 20)
		vb.add_child(t_lbl)
		var best_r := Database.get_course_best(cid_r)
		var best_s := ("%.2fs" % float(best_r["best_time"])) if float(best_r.get("best_time", -1.0)) >= 0.0 else "—"
		var body_l := Label.new()
		body_l.text = "%s: %.2fs\n%s: +%.0fs (%s: %d, %s: %d)\n%s: %.2fs\n%s: %d / 3 ★\n%s: %s" % [
			_course_tr("Temps brut", "Raw time", "الوقت الخام"), float(res.get("raw_time", 0.0)),
			_course_tr("Pénalités", "Penalties", "العقوبات"), float(res.get("penalty_time", 0.0)),
			_course_tr("Chocs", "Hits", "الاصطدامات"), int(res.get("collisions", 0)),
			_course_tr("Manqués", "Missed", "الفائتة"), int(res.get("missed", 0)),
			_course_tr("Temps final", "Final time", "الوقت النهائي"), float(res.get("final_time", 0.0)),
			_course_tr("Étoiles", "Stars", "النجوم"), int(res.get("stars", 0)),
			_course_tr("Meilleur temps", "Best time", "أفضل وقت"), best_s,
		]
		vb.add_child(body_l)
		var btns_r := HBoxContainer.new(); btns_r.add_theme_constant_override("separation", 10)
		btns_r.add_child(PilotHud.style_btn(_mk_btn(_course_tr("Recommencer", "Retry", "إعادة"), func(): _restart_course()), "cyan", 10))
		btns_r.add_child(PilotHud.style_btn(_mk_btn(_course_tr("Autres parcours", "Other courses", "مسارات أخرى"), func(): _exit_course(); _show_modal("courses")), "default", 10))
		btns_r.add_child(PilotHud.style_btn(_mk_btn(_course_tr("Quitter", "Quit", "خروج"), func(): _exit_course(); _close_modal()), "red", 10))
		vb.add_child(btns_r)

	elif which == "settings":
		var st_tabs := HBoxContainer.new(); st_tabs.add_theme_constant_override("separation", 6); vb.add_child(st_tabs)
		for st_it in [["safety", "Sécurité / Safety"], ["control", "Contrôle / Control"], ["camera", "Caméra / Camera"], ["tx", "Transmission"]]:
			var sk: String = st_it[0]
			st_tabs.add_child(PilotHud.style_btn(_mk_btn(st_it[1], func(): settings_tab = sk; _show_modal("settings")), "cyan" if settings_tab == sk else "default", 10))
		if gfx_panel != null:
			var gfx_btn_lbl := "Graphismes" if I18n.current_lang == "fr" else ("الرسوميات" if I18n.current_lang == "ar" else "Graphics")
			st_tabs.add_child(PilotHud.style_btn(_mk_btn(gfx_btn_lbl, func():
				_close_modal()
				gfx_panel.open_panel()
			), "default", 10))
		if settings_tab == "safety":
			vb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("apas_on") if obs_brake_on else I18n.t("apas_off"), func(): _toggle_obs_brake(); _show_modal("settings")), "green" if obs_brake_on else "default", 10))
			var chk_ar := CheckBox.new(); chk_ar.text = I18n.t("auto_rth"); chk_ar.button_pressed = auto_rth_enabled
			chk_ar.toggled.connect(func(on: bool): auto_rth_enabled = on); vb.add_child(chk_ar)
			var rth_r := HBoxContainer.new(); vb.add_child(rth_r)
			for ra in [25.0, 35.0, 50.0, 80.0]:
				var rac: float = ra
				rth_r.add_child(PilotHud.style_btn(_mk_btn("RTH %dm" % int(ra), func(): spec["rth_alt"] = rac; _show_modal("settings")), "cyan" if absf(float(spec.get("rth_alt", 35.0)) - ra) < 1.0 else "default", 10))
			var fs_r := HBoxContainer.new(); vb.add_child(fs_r)
			for rfk in ["rth", "hover", "land"]:
				var rfc: String = rfk
				fs_r.add_child(PilotHud.style_btn(_mk_btn("FS: " + rfk.to_upper(), func(): radio_failsafe = rfc; _show_modal("settings")), "amber" if radio_failsafe == rfc else "default", 10))
		elif settings_tab == "control":
			var fm_r := HBoxContainer.new(); vb.add_child(fm_r)
			for m_k in MODES:
				var mkc: String = m_k
				fm_r.add_child(PilotHud.style_btn(_mk_btn(m_k.to_upper(), func(): flight_mode = mkc; AudioFx.mode_switch(); _show_modal("settings")), "orange" if flight_mode == mkc else "default", 10))
			var sm_r := HBoxContainer.new(); vb.add_child(sm_r)
			for mi in [1, 2, 3]:
				var mic: int = mi
				sm_r.add_child(PilotHud.style_btn(_mk_btn("Stick Mode %d" % mi, func(): input_rc.mode = mic; input_rc.save_cfg(); if rc_hud != null: rc_hud.set_stick_mode(mic); _show_modal("settings")), "cyan" if input_rc.mode == mi else "default", 10))
			vb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("cal_axis_btn"), func(): _show_modal("cal")), "cyan", 10))
			vb.add_child(PilotHud.style_btn(_mk_btn("RC physique (K): " + ("ON" if rc_hud.visible else "OFF"), func(): rc_hud.visible = not rc_hud.visible; _show_modal("settings")), "amber" if rc_hud.visible else "default", 10))
			var rx_row := HBoxContainer.new(); rx_row.add_theme_constant_override("separation", 6); vb.add_child(rx_row)
			var rx_l := Label.new(); rx_l.text = "RC Bridge UDP (5005): " + ("ACTIF" if rc_bridge_rx.active else "EN ATTENTE"); rx_row.add_child(rx_l)
			for rmi in [1, 2, 3]:
				var rmc: int = rmi
				rx_row.add_child(PilotHud.style_btn(_mk_btn("M%d" % rmi, func(): rc_bridge_rx.mode = rmc; rc_bridge_rx.save_cfg(); _show_modal("settings")), "cyan" if rc_bridge_rx.mode == rmi else "default", 9))
			var rx_ex_l := Label.new(); rx_ex_l.text = "Expo %.2f" % rc_bridge_rx.expo; rx_row.add_child(rx_ex_l)
			var rx_ex_s := HSlider.new(); rx_ex_s.min_value = 0.0; rx_ex_s.max_value = 0.85; rx_ex_s.step = 0.05; rx_ex_s.value = rc_bridge_rx.expo; rx_ex_s.custom_minimum_size = Vector2(85, 16)
			rx_ex_s.value_changed.connect(func(v: float): rc_bridge_rx.expo = v; rx_ex_l.text = "Expo %.2f" % v; rc_bridge_rx.save_cfg())
			rx_row.add_child(rx_ex_s)
		elif settings_tab == "camera":
			var cm_r := HBoxContainer.new(); vb.add_child(cm_r)
			cm_r.add_child(PilotHud.style_btn(_mk_btn(I18n.t("wide"), func(): _set_cam("wide"); _show_modal("settings")), "cyan" if cam_mode == "wide" else "default", 10))
			cm_r.add_child(PilotHud.style_btn(_mk_btn(I18n.t("zoom"), func(): _set_cam("zoom"); _show_modal("settings")), "cyan" if cam_mode == "zoom" else "default", 10))
			if bool(spec.get("has_thermal", false)):
				cm_r.add_child(PilotHud.style_btn(_mk_btn(I18n.t("thermal"), func(): _set_cam("thermal"); _show_modal("settings")), "amber" if cam_mode == "thermal" else "default", 10))
				cm_r.add_child(PilotHud.style_btn(_mk_btn(I18n.t("split"), func(): _set_cam("split"); _show_modal("settings")), "amber" if cam_mode == "split" else "default", 10))
				var pl_r := HBoxContainer.new(); vb.add_child(pl_r)
				for pk in PALETTES:
					var pkc: String = pk
					pl_r.add_child(PilotHud.style_btn(_mk_btn(pk.to_upper(), func(): palette = pkc; if cam_mode in ["thermal", "split"]: WorldBuilder.apply_thermal(world, true, palette, emissivity); _show_modal("settings")), "cyan" if palette == pkc else "default", 10))
			vb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("gmb_fpv") if gimbal_mode == "fpv" else I18n.t("gmb_follow"), func(): gimbal_mode = "fpv" if gimbal_mode == "follow" else "follow"; _show_modal("settings")), "default", 10))
			vb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("center"), func(): gimbal_pitch = 0.0), "default", 10))
			var sr_r := HBoxContainer.new(); sr_r.add_theme_constant_override("separation", 6); vb.add_child(sr_r)
			var sr_l := Label.new(); sr_l.text = "RC Stream:"; sr_r.add_child(sr_l)
			for rpair in [[Vector2i(1280, 720), "720p"], [Vector2i(960, 540), "540p"], [Vector2i(640, 360), "360p"]]:
				var rsz: Vector2i = rpair[0]
				sr_r.add_child(PilotHud.style_btn(_mk_btn(rpair[1], func():
					rc_stream_res = rsz
					if rc_vp != null: rc_vp.size = rsz
					_show_modal("settings")
				), "cyan" if rc_stream_res == rsz else "default", 9))
			for qpair in [[0.55, "Q55"], [0.72, "Q72"], [0.85, "Q85"]]:
				var qv: float = qpair[0]
				sr_r.add_child(PilotHud.style_btn(_mk_btn(qpair[1], func():
					rc_stream_quality = qv
					rc_stream_server.set_jpeg_quality(qv)
					_show_modal("settings")
				), "amber" if absf(rc_stream_quality - qv) < 0.02 else "default", 9))
		else:
			var tx_l := Label.new(); tx_l.text = "Signal: %d%% · Video: 1080p · GNSS: %d sats · %s" % [signal_pct, sensors.gps_sats, rtk_status]; vb.add_child(tx_l)
			var lg_r := HBoxContainer.new(); vb.add_child(lg_r)
			for lg in ["en", "fr", "ar"]:
				var lgc: String = lg
				lg_r.add_child(PilotHud.style_btn(_mk_btn(lg.to_upper(), func(): I18n.set_lang(lgc); _show_modal("settings")), "cyan" if I18n.current_lang == lg else "default", 10))
			vb.add_child(PilotHud.style_btn(_mk_btn("Plein écran / Fullscreen (F11)", func():
				_toggle_fullscreen_saved()
			), "default", 10))

	elif which == "sim_menu":
		var sg := GridContainer.new(); sg.columns = 3; sg.add_theme_constant_override("h_separation", 8); sg.add_theme_constant_override("v_separation", 8); vb.add_child(sg)
		for it in [
			["🎓 " + I18n.t("academy"), func(): _show_modal("academy"), "green"],
			["⚠ " + I18n.t("instructor"), func(): _show_modal("instructor"), "amber"],
			["👤 " + I18n.t("pilots_title"), func(): _show_modal("pilots"), "default"],
			["🗺 " + I18n.t("map"), func(): _show_modal("map"), "cyan"],
			["▦ " + I18n.t("survey"), func(): _show_modal("survey"), "cyan"],
			["📄 " + I18n.t("logs"), func(): _show_modal("logs"), "default"],
			["🛠 " + I18n.t("editor"), func(): _show_modal("scenario_editor"), "default"],
			["📈 " + I18n.t("calib_log"), func(): _show_modal("calib_log"), "default"],
			["🏆 " + I18n.t("drills"), func(): _show_modal("drills"), "amber"],
			["✓ " + I18n.t("check"), func(): _show_modal("check"), "default"],
			["PID DBG (F3)", func(): _close_modal(); if pid_dbg_panel != null: pid_dbg_panel.visible = not pid_dbg_panel.visible, "cyan"],
			["🎮 RC (K)", func(): _close_modal(); rc_hud.visible = not rc_hud.visible, "cyan"],
			[I18n.t("second_scr"), func(): _close_modal(); _toggle_second_screen(), "default"],
			[I18n.t("vr"), func(): _close_modal(); _toggle_vr_mode(), "default"],
			["HUD " + ("Classique" if clean_cam_hud else "Caméra"), func(): _close_modal(); _set_clean_cam_mode(not clean_cam_hud), "amber"],
			["☰ " + I18n.t("menu"), func(): _show_modal("menu"), "default"],
			["↺ " + I18n.t("reset"), func(): _close_modal(); _reset_drone("helipad"), "red"],
			["F11", func():
				_toggle_fullscreen_saved(), "default"],
			["⏻ " + I18n.t("quit_app"), func(): _quit_app(), "red"],
		]:
			sg.add_child(PilotHud.style_btn(_mk_btn(it[0], it[1]), it[2], 10))

	elif which == "playback":
		var pl := Label.new(); pl.text = "Photos: %d · Pins: %d" % [photo_count, pins.size()]; vb.add_child(pl)
		vb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("inst_data"), func(): OS.shell_open(OS.get_user_data_dir())), "cyan", 10))
		vb.add_child(PilotHud.style_btn(_mk_btn(I18n.t("replay"), func():
			if flight_log.size() > 2:
				_build_replay_ribbon(); replay_active = true; replay_playing = true; replay_idx = 0; replay_accum = 0.0; _close_modal()
		), "amber", 10))

	elif which == "academy":
		SchoolUI.build_academy(vb, {
			"lang": I18n.current_lang,
			"db": Database,
			"refresh": func(): _show_modal("academy"),
			"start_ex": func(ex: Dictionary): _start_school_exercise(ex),
			"start_demo": func(ex: Dictionary): _start_school_demo(ex),
			"build_l1_l12": func(target_vb: VBoxContainer): _build_l1_l12_cards(target_vb),
			"show_banner": func(txt: String, dur: float): _show_banner(txt, dur),
			"open_pilot_prompt": func(): pending_mission = {}; _show_modal("pilot_prompt"),
			"open_db": func(): _show_modal("pilots"),
			"close_modal": func(): _close_modal(),
		})

func _build_l1_l12_cards(vb: VBoxContainer) -> void:
	var sum := Database.get_pilot_summary()
	var p_row := HBoxContainer.new(); p_row.add_theme_constant_override("separation", 8); vb.add_child(p_row)
	var sl := Label.new(); sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; sl.add_theme_font_size_override("font_size", 11); sl.add_theme_color_override("font_color", Color(0.60, 0.72, 0.84))
	var p_disp := (" · " + Database.active_pilot) if Database.active_pilot != "" else ""
	sl.text = "%s%s · %d/%d · %d/%d ★ · %d%%" % [I18n.t("acad_sub"), p_disp, sum["passed"], sum["total"], sum["stars"], sum["max_stars"], sum["pct"]]
	p_row.add_child(sl)
	p_row.add_child(PilotHud.style_btn(_mk_btn(I18n.t("pilot_lbl") if Database.active_pilot == "" else Database.active_pilot, func(): pending_mission = {}; _show_modal("pilot_prompt")), "default", 9))

	var tabs := HBoxContainer.new(); tabs.add_theme_constant_override("separation", 6); vb.add_child(tabs)
	for ti in AcademyData.TIERS:
		var tic: String = ti["id"]
		var is_act := (acad_tab == tic)
		tabs.add_child(PilotHud.style_btn(_mk_btn(AcademyData.tier_label(tic, str(ti["label"]), I18n.current_lang), func(): acad_tab = tic; _show_modal("academy")), "cyan" if is_act else "default", 10))
	tabs.add_child(PilotHud.style_btn(_mk_btn("✈ " + I18n.t("real_tab"), func(): acad_tab = "real"; _show_modal("academy")), "cyan" if acad_tab == "real" else "default", 10))

	if acad_tab == "real":
		var real_card := PanelContainer.new()
		real_card.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.07, 0.10, 0.16, 0.96), Color(0.22, 0.74, 0.97, 0.45), 9, 1, 16, 14))
		var rv_real := VBoxContainer.new(); rv_real.add_theme_constant_override("separation", 8); real_card.add_child(rv_real)
		var rh := Label.new(); rh.text = I18n.t("real_hdr"); rh.add_theme_font_size_override("font_size", 11); rh.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97)); rv_real.add_child(rh)
		var rl := Label.new(); rl.text = I18n.t("real_text"); rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; rl.add_theme_font_size_override("font_size", 12); rl.add_theme_color_override("font_color", Color(0.86, 0.92, 0.99)); rv_real.add_child(rl)
		var r_btns := HBoxContainer.new(); r_btns.add_theme_constant_override("separation", 8); rv_real.add_child(r_btns)
		r_btns.add_child(PilotHud.style_btn(_mk_btn(I18n.t("export_practice_kml"), func():
			if flight_log.size() > 0: _export_kml()
			else: _show_banner(I18n.t("fly_first_kml"), 2.2)
		), "cyan", 10))
		r_btns.add_child(PilotHud.style_btn(_mk_btn(I18n.t("open_checklist"), func(): _show_modal("check")), "default", 10))
		vb.add_child(real_card)
	else:
		var mgrid := GridContainer.new(); mgrid.columns = 3; mgrid.add_theme_constant_override("h_separation", 10); mgrid.add_theme_constant_override("v_separation", 10); vb.add_child(mgrid)
		for m in AcademyData.MISSIONS:
			if str(m["tier"]) != acad_tab: continue
			var mc: Dictionary = m
			var st := Database.get_mission_state(str(m["id"]))
			var st_cnt := int(st.get("stars", 0))
			var passed_m := bool(st.get("passed", false))
			var card_m := PanelContainer.new(); card_m.size_flags_horizontal = Control.SIZE_EXPAND_FILL; card_m.custom_minimum_size = Vector2(276, 198)
			card_m.add_theme_stylebox_override("panel", PilotHud.style_box(Color(0.043, 0.071, 0.125, 0.96), Color(0.133, 0.773, 0.369, 0.72) if passed_m else Color(0.24, 0.36, 0.50, 0.55), 10, 1, 13, 11))
			var mv := VBoxContainer.new(); mv.add_theme_constant_override("separation", 5); card_m.add_child(mv)
			var top_m := HBoxContainer.new(); mv.add_child(top_m)
			var code_l := Label.new(); code_l.text = "%s · %ds" % [str(m["code"]), int(m["time"])]; code_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; code_l.add_theme_font_size_override("font_size", 10); code_l.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97)); top_m.add_child(code_l)
			var stars_l := Label.new(); stars_l.text = "★".repeat(st_cnt) + "☆".repeat(maxi(0, 3 - st_cnt)); stars_l.add_theme_color_override("font_color", Color(0.98, 0.80, 0.08)); stars_l.add_theme_font_size_override("font_size", 11); top_m.add_child(stars_l)
			var tit_l := Label.new(); tit_l.text = AcademyData.mission_title(m, I18n.current_lang); tit_l.add_theme_font_size_override("font_size", 13); tit_l.add_theme_color_override("font_color", Color(0.97, 0.98, 0.99)); mv.add_child(tit_l)
			var dsc_l := Label.new(); dsc_l.text = AcademyData.mission_desc(m, I18n.current_lang); dsc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; dsc_l.size_flags_vertical = Control.SIZE_EXPAND_FILL; dsc_l.add_theme_font_size_override("font_size", 10); dsc_l.add_theme_color_override("font_color", Color(0.62, 0.71, 0.82)); mv.add_child(dsc_l)
			var sk_l := Label.new(); sk_l.text = "🎯 " + AcademyData.mission_skill(m, I18n.current_lang); sk_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; sk_l.add_theme_font_size_override("font_size", 9); sk_l.add_theme_color_override("font_color", Color(0.49, 0.83, 0.99)); mv.add_child(sk_l)
			var go_m := Button.new(); go_m.text = (I18n.t("btn_replay") if passed_m else I18n.t("btn_start")) + str(m["code"]); go_m.custom_minimum_size = Vector2(0, 32)
			go_m.add_theme_stylebox_override("normal", PilotHud.style_box(Color(0.08, 0.56, 0.94), Color(0.32, 0.78, 1.0), 6, 1, 10, 5))
			go_m.add_theme_stylebox_override("hover", PilotHud.style_box(Color(0.16, 0.65, 1.0), Color(0.55, 0.88, 1.0), 6, 1, 10, 5))
			go_m.pressed.connect(func(): _start_mission(mc))
			mv.add_child(go_m)
			mgrid.add_child(card_m)

func _ensure_demo_nodes() -> void:
	if demo_line == null:
		demo_line = MeshInstance3D.new()
		var lm := StandardMaterial3D.new()
		lm.albedo_color = Color(0.98, 0.78, 0.16)
		lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		demo_line.material_override = lm
		demo_line.visible = false
		add_child(demo_line)
	if demo_marker == null:
		demo_marker = MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.75; sm.height = 1.5
		var mm := StandardMaterial3D.new()
		mm.albedo_color = Color(0.98, 0.78, 0.16, 0.82)
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		demo_marker.mesh = sm; demo_marker.material_override = mm; demo_marker.visible = false
		add_child(demo_marker)
	if intruder_node == null:
		intruder_node = Node3D.new()
		var body := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(2.2, 1.6, 5.4)
		var bmat := StandardMaterial3D.new(); bmat.albedo_color = Color(0.92, 0.22, 0.18); bmat.emission_enabled = true; bmat.emission = Color(0.95, 0.25, 0.12)
		body.mesh = bm; body.material_override = bmat; intruder_node.add_child(body)
		var rot := MeshInstance3D.new(); var rm := BoxMesh.new(); rm.size = Vector3(9.0, 0.12, 0.45)
		rot.mesh = rm; rot.position = Vector3(0, 1.0, 0); intruder_node.add_child(rot)
		intruder_node.visible = false
		add_child(intruder_node)

func _start_school_demo(ex: Dictionary) -> void:
	_ensure_demo_nodes()
	_close_modal()
	_reset_drone(str(ex.get("scenario", "helipad")))
	demo_pts = VirtualInstructor.demo_points(str(ex.get("demo", "hover")))
	demo_t = 0.0
	demo_active = demo_pts.size() >= 2
	if demo_active:
		var im := ImmediateMesh.new()
		im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for p in demo_pts: im.surface_add_vertex(p)
		im.surface_end()
		demo_line.mesh = im; demo_line.visible = true
		demo_marker.position = demo_pts[0]; demo_marker.visible = true
	var prof := Database.get_profile()
	var sc := SchoolEval.ensure_school_state(prof)
	var intro := SchoolData.tr_field(ex.get("voice_intro", {}), I18n.current_lang)
	VirtualInstructor.speak(intro, I18n.current_lang, int(sc.get("assist_level", 0)))
	_show_banner("▶ DEMO: " + SchoolData.tr_field(ex["title"], I18n.current_lang), 4.0)

func _start_school_exercise(ex: Dictionary) -> void:
	_ensure_demo_nodes()
	active_mission = {}
	active_drill = {}
	active_school_ex = ex
	school_ex_time = float(ex.get("time_sec", 120.0))
	school_ex_elapsed = 0.0
	school_ex_hover = 0.0
	school_ex_gates_done.clear()
	school_ex_faults.clear()
	school_ex_jerk_sum = 0.0
	school_ex_samples = 0
	school_ex_prev_spd = 0.0
	school_ex_photos_start = photo_count
	school_ex_pins_start = pins.size()
	school_ex_nfz_warned = false
	demo_active = false
	demo_line.visible = false
	demo_marker.visible = false
	_load_drone(str(ex.get("drone", "mavic3t")))
	_apply_tod(str(ex.get("tod", "day")))
	_apply_weather(str(ex.get("weather", "clear")))
	wind_speed = float(ex.get("wind", 2.0))
	flight_mode = str(ex.get("flight_mode", "normal"))
	_reset_drone(str(ex.get("scenario", "helipad")))
	view_mode = "fpv" if str(ex.get("mode", "vlos")) == "fpv" else "chase"
	_clear_gates()
	for g in ex.get("gates", []):
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new(); tm.inner_radius = maxf(2.6, float(g.get("r", 5.0)) - 1.2); tm.outer_radius = maxf(3.0, float(g.get("r", 5.0)) - 0.8)
		ring.mesh = tm
		var rm := StandardMaterial3D.new(); rm.albedo_color = Color(0.98, 0.72, 0.16); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = rm
		ring.position = Vector3(float(g["x"]), float(g["y"]), float(g["z"]))
		gate_group.add_child(ring)
	# Inject configured emergency scenario
	intruder_active = false
	intruder_node.visible = false
	intruder_yielded = false
	var em := str(ex.get("emergency", ""))
	if em == "gps_loss":
		flight_mode = "atti"; gps_failed_sim = true
	elif em == "link_loss":
		_trigger_rth()
	elif em == "low_batt":
		battery_pct = 18.0; pos = Vector3(0.0, 12.0, -34.0); flight_state = "flying"
	elif em == "motor_fault":
		dmg_sys.parts["prop_2"] = 0.45; flight_phys.motor_health[2] = 0.45; pos = Vector3(0.0, 10.0, -18.0); flight_state = "flying"
	elif em == "aircraft_intrusion":
		intruder_active = true; intruder_t = 0.0; intruder_node.visible = true; pos = Vector3(0.0, 18.0, -10.0); flight_state = "flying"
		AudioFx.low_batt()
	var prof := Database.get_profile()
	var sc := SchoolEval.ensure_school_state(prof)
	VirtualInstructor.speak(SchoolData.tr_field(ex.get("voice_intro", {}), I18n.current_lang), I18n.current_lang, int(sc.get("assist_level", 0)))
	_close_modal()
	_show_banner(SchoolData.tr_field(ex["title"], I18n.current_lang).to_upper(), 3.8)

func _update_school_exercise(dt: float) -> void:
	if demo_active and demo_pts.size() >= 2 and demo_marker != null:
		demo_t += dt * 0.42
		var seg := int(demo_t)
		if seg >= demo_pts.size() - 1:
			demo_active = false; demo_marker.visible = false; demo_line.visible = false
		else:
			var frac := demo_t - float(seg)
			demo_marker.position = demo_pts[seg].lerp(demo_pts[seg + 1], frac)
	if intruder_active and intruder_node != null:
		intruder_t += dt
		intruder_node.position = Vector3(lerpf(-90.0, 90.0, clampf(intruder_t / 14.0, 0.0, 1.0)), 18.0, -12.0)
		intruder_node.rotation.y = PI * 0.5
		if intruder_t > 14.5:
			intruder_active = false; intruder_node.visible = false
		elif pos.distance_to(intruder_node.position) < 16.0 and pos.y > float(active_school_ex.get("yield_alt_m", 6.0)):
			if not school_ex_faults.has("AIRCRAFT_CONFLICT"):
				school_ex_faults.append("AIRCRAFT_CONFLICT")
				AudioFx.low_batt()
	if active_school_ex.is_empty():
		return
	school_ex_time = maxf(0.0, school_ex_time - dt)
	school_ex_elapsed += dt
	var spd := Vector2(vel.x, vel.z).length()
	school_ex_jerk_sum += absf(spd - school_ex_prev_spd)
	school_ex_prev_spd = spd
	school_ex_samples += 1
	var agl := maxf(0.0, pos.y - DroneData.ground_clearance(spec))
	var dhome := Vector2(pos.x, pos.z).length()
	if flight_state == "crashed" and not school_ex_faults.has("CRASH"):
		school_ex_faults.append("CRASH")
	if battery_pct <= 1.0 and not school_ex_faults.has("BATT_DEPLETED"):
		school_ex_faults.append("BATT_DEPLETED")
	var pack := SchoolData.get_reg_pack(str(SchoolEval.ensure_school_state(Database.get_profile()).get("country", "EU")))
	if agl > float(pack.get("max_alt_m", 120)) and not school_ex_faults.has("ALT_EXCEED"):
		school_ex_faults.append("ALT_EXCEED")
	if world.has("nfz_pos"):
		var np: Vector2 = world["nfz_pos"]
		if Vector2(pos.x - np.x, pos.z - np.y).length() < float(world.get("nfz_r", 16.0)) and not school_ex_faults.has("NFZ_BREACH"):
			school_ex_faults.append("NFZ_BREACH")

	var gates: Array = active_school_ex.get("gates", [])
	var items: Array[Dictionary] = []
	var gates_ok := true
	for gi in range(gates.size()):
		var g: Dictionary = gates[gi]
		var gk := "g%d" % gi
		if not bool(school_ex_gates_done.get(gk, false)):
			var gp := Vector3(float(g["x"]), float(g["y"]), float(g["z"]))
			if pos.distance_to(gp) <= float(g.get("r", 5.5)):
				if g.has("hold_sec"):
					school_ex_hover += dt
					if school_ex_hover >= float(g["hold_sec"]):
						school_ex_gates_done[gk] = true; AudioFx.click()
				else:
					school_ex_gates_done[gk] = true; AudioFx.click()
		var ok_g := bool(school_ex_gates_done.get(gk, false))
		if not ok_g: gates_ok = false
		var lbl_g := ("Hold hover (%.1f/%.0fs)" % [school_ex_hover, float(g["hold_sec"])]) if g.has("hold_sec") else ("Gate #%d" % (gi + 1))
		items.append({"done": ok_g, "text": lbl_g})

	var req_ok := gates_ok
	if int(active_school_ex.get("req_photos", 0)) > 0:
		var ph_ok := (photo_count - school_ex_photos_start) >= int(active_school_ex["req_photos"])
		items.append({"done": ph_ok, "text": "Photos %d/%d" % [photo_count - school_ex_photos_start, int(active_school_ex["req_photos"])]})
		req_ok = req_ok and ph_ok
	if int(active_school_ex.get("req_pins", 0)) > 0:
		var pn_ok := (pins.size() - school_ex_pins_start) >= int(active_school_ex["req_pins"])
		items.append({"done": pn_ok, "text": "Pins %d/%d" % [pins.size() - school_ex_pins_start, int(active_school_ex["req_pins"])]})
		req_ok = req_ok and pn_ok
	if int(active_school_ex.get("req_wps", 0)) > 0:
		var wp_ok := waypoints.size() >= int(active_school_ex["req_wps"])
		items.append({"done": wp_ok, "text": "Waypoints %d/%d" % [waypoints.size(), int(active_school_ex["req_wps"])]})
		req_ok = req_ok and wp_ok
	if bool(active_school_ex.get("req_thermal", false)):
		var th_ok := (cam_mode in ["thermal", "split"])
		items.append({"done": th_ok, "text": "Thermal / Split (3/4)"})
		req_ok = req_ok and th_ok
	if bool(active_school_ex.get("req_spot", false)):
		var sp_ok := (drone_model["spot"] as SpotLight3D).visible
		items.append({"done": sp_ok, "text": "Spotlight (U)"})
		req_ok = req_ok and sp_ok
	if active_school_ex.has("yield_alt_m"):
		if agl <= float(active_school_ex["yield_alt_m"]) and not intruder_yielded:
			intruder_yielded = true; AudioFx.click()
		items.append({"done": intruder_yielded, "text": "Yield <%.0fm AGL" % float(active_school_ex["yield_alt_m"])})
		req_ok = req_ok and intruder_yielded
	if active_school_ex.has("land_r"):
		var ld_ok := (flight_state == "grounded" and dhome <= float(active_school_ex["land_r"]))
		items.append({"done": ld_ok, "text": "Land <%.1fm" % float(active_school_ex["land_r"])})
		req_ok = req_ok and ld_ok

	_update_mission_hud(str(active_school_ex["id"]), SchoolData.tr_field(active_school_ex["title"], I18n.current_lang).to_upper(), school_ex_time, items)

	var finished := req_ok or school_ex_time <= 0.0 or not school_ex_faults.is_empty()
	if finished:
		var prof := Database.get_profile()
		var sc := SchoolEval.ensure_school_state(prof)
		var chk_pct := clampf(float((sc.get("checks_before", []) as Array).size()) / 5.0, 0.2, 1.0)
		var pre_ok := (sc.get("inspected_parts", []) as Array).size() >= 7
		var g_hit := 0
		for gi2 in range(gates.size()):
			if bool(school_ex_gates_done.get("g%d" % gi2, false)): g_hit += 1
		var ev := SchoolEval.evaluate_exercise(active_school_ex, {
			"land_err_m": dhome,
			"gates_hit": g_hit,
			"gates_total": gates.size(),
			"avg_jerk": school_ex_jerk_sum / float(maxi(1, school_ex_samples)),
			"min_obs_m": min_obs_seen,
			"preflight_ok": pre_ok,
			"checklist_pct": chk_pct,
			"batt_end_pct": battery_pct,
			"time_left_frac": school_ex_time / maxf(1.0, float(active_school_ex.get("time_sec", 120.0))),
			"faults": school_ex_faults,
		}, I18n.current_lang)
		var new_badges := SchoolEval.record_exercise_result(sc, active_school_ex, ev, school_ex_elapsed, str(spec["name"]))
		Database.save_db()
		if bool(ev["passed"]): AudioFx.success()
		else: AudioFx.low_batt()
		active_school_ex = {}
		intruder_active = false
		if intruder_node != null: intruder_node.visible = false
		_clear_gates()
		_hide_mission_hud()
		SchoolUI.last_debrief = ev
		SchoolUI.school_tab = "debrief"
		if new_badges.size() > 0:
			_show_banner("🏅 " + str(new_badges[0]).to_upper(), 3.2)
		_show_modal("academy")

# -----------------------------------------------------------------------------
# 3D Replay Ribbon, No-Code Scenario Editor, VR & Second Screen Instructor
# -----------------------------------------------------------------------------
func _build_replay_ribbon() -> void:
	if replay_ribbon == null or flight_log.size() < 2:
		return
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for s in flight_log:
		var has_err := str(s.get("err", "")) != ""
		im.surface_set_color(Color(0.96, 0.25, 0.25) if has_err else Color(0.22, 0.74, 0.97))
		im.surface_add_vertex(Vector3(float(s["x"]), float(s["y"]), float(s["z"])))
	im.surface_end()
	replay_ribbon.mesh = im
	replay_ribbon.visible = true

func _update_second_and_vr(_dt: float) -> void:
	if second_win != null and is_instance_valid(second_win) and second_cam != null:
		var off := Vector3(-sin(yaw) * -9.0 + 4.0, 5.5, -cos(yaw) * -9.0 + 4.0)
		second_cam.global_position = pos + off
		second_cam.look_at(pos, Vector3.UP)
		if second_lbl != null:
			second_lbl.text = "%s | %s | ALT %.1fm | BATT %.0f%% | %s %d%% | M%d %s" % [
				I18n.t("sec_lbl"), spec["name"], maxf(0.0, pos.y - DroneData.ground_clearance(spec)), battery_pct, I18n.t("sig_lbl"), signal_pct,
				dmg_sys.overall_pct(), flight_mode.to_upper(),
			]
	if vr_active and vr_l_cam != null and vr_r_cam != null:
		var ipd_off := cam.global_transform.basis.x * 0.032
		vr_l_cam.global_position = cam.global_position - ipd_off
		vr_r_cam.global_position = cam.global_position + ipd_off
		vr_l_cam.global_rotation = cam.global_rotation
		vr_r_cam.global_rotation = cam.global_rotation
		vr_l_cam.fov = cam.fov; vr_r_cam.fov = cam.fov

func _toggle_second_screen() -> void:
	if second_win != null and is_instance_valid(second_win):
		second_win.queue_free(); second_win = null
		_show_banner(I18n.t("sec_win_close"), 1.8)
		return
	second_win = Window.new()
	second_win.title = I18n.t("sec_win_title")
	second_win.size = Vector2i(640, 400)
	second_win.close_requested.connect(func(): second_win.queue_free(); second_win = null)
	var svc := SubViewportContainer.new(); svc.stretch = true; svc.set_anchors_preset(Control.PRESET_FULL_RECT)
	second_win.add_child(svc)
	var svp := SubViewport.new(); svp.world_3d = get_viewport().world_3d
	svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	svc.add_child(svp)
	second_cam = Camera3D.new(); second_cam.far = 1050.0; second_cam.fov = 60.0
	svp.add_child(second_cam)
	second_lbl = Label.new(); second_lbl.position = Vector2(10, 8)
	second_lbl.add_theme_color_override("font_color", Color(0.22, 0.74, 0.97))
	second_win.add_child(second_lbl)
	add_child(second_win)
	_show_banner(I18n.t("sec_win_open"), 2.4)

func _toggle_vr_mode() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr != null and xr.initialize():
		get_viewport().use_xr = not get_viewport().use_xr
		vr_active = get_viewport().use_xr
		_show_banner(I18n.t("vr_xr") + (I18n.t("vr_on") if vr_active else I18n.t("vr_off")), 2.2)
		return
	vr_active = not vr_active
	if not vr_active:
		if vr_overlay != null: vr_overlay.queue_free(); vr_overlay = null
		_show_banner(I18n.t("vr_stereo_off"), 1.8)
		return
	vr_overlay = Control.new(); vr_overlay.set_anchors_preset(Control.PRESET_FULL_RECT); vr_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new(); hb.set_anchors_preset(Control.PRESET_FULL_RECT); hb.add_theme_constant_override("separation", 4)
	vr_overlay.add_child(hb)
	for eye in range(2):
		var svc := SubViewportContainer.new(); svc.stretch = true; svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		hb.add_child(svc)
		var svp := SubViewport.new(); svp.world_3d = get_viewport().world_3d; svp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		svc.add_child(svp)
		var ec := Camera3D.new(); ec.far = 420.0
		svp.add_child(ec)
		if eye == 0: vr_l_vp = svp; vr_l_cam = ec
		else: vr_r_vp = svp; vr_r_cam = ec
	canvas_layer.add_child(vr_overlay)
	canvas_layer.move_child(vr_overlay, 0)
	_show_banner(I18n.t("vr_stereo_on"), 2.8)

var custom_col_nodes: Array = []
var custom_obs_aabbs: Array = []
var col_debug_active := false
var col_debug_root: Node3D
var course_mgr := CourseManager.new()
var course_hud: PanelContainer
var course_hud_lbl: Label
var course_apas_choice := true
var course_saved_apas := true
var course_has_saved_apas := false
var course_last_result := {}

func _course_tr(fr: String, en: String, ar: String) -> String:
	if I18n.current_lang == "en": return en
	if I18n.current_lang == "ar": return ar
	return fr

func _ensure_course_hud() -> void:
	if course_hud != null and is_instance_valid(course_hud):
		return
	course_hud = PanelContainer.new()
	course_hud.name = "CourseHUD"
	course_hud.position = Vector2(20, 74)
	course_hud.visible = false
	var sb := PilotHud.style_box(Color(0.05, 0.08, 0.14, 0.88), Color(0.20, 0.86, 0.56), 8, 1, 12, 8)
	course_hud.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new(); hb.add_theme_constant_override("separation", 10)
	course_hud_lbl = Label.new()
	course_hud_lbl.add_theme_font_size_override("font_size", 12)
	course_hud_lbl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	hb.add_child(course_hud_lbl)
	hb.add_child(PilotHud.style_btn(_mk_btn(_course_tr("Recommencer (R)", "Restart (R)", "إعادة (R)"), func(): _restart_course()), "amber", 10))
	hb.add_child(PilotHud.style_btn(_mk_btn(_course_tr("Quitter", "Quit", "خروج"), func(): _exit_course()), "red", 10))
	course_hud.add_child(hb)
	canvas_layer.add_child(course_hud)

func _place_drone_at_course_spawn() -> void:
	var cdata: Dictionary = course_mgr.active_course
	if cdata.is_empty():
		return
	var sp_a: Array = cdata.get("spawn", [0.0, 3.0, 0.0])
	var sx := float(sp_a[0]); var sy := float(sp_a[1]); var sz := float(sp_a[2])
	var gy := WorldFx.terrain_height(sx, sz)
	_reset_drone("helipad")
	pos = Vector3(sx, gy + sy, sz)
	yaw = deg_to_rad(float(cdata.get("spawn_yaw_deg", 0.0)))
	flight_state = "flying"
	motors_armed_idle = true
	if drone_rb != null:
		var xf := Transform3D(Basis().rotated(Vector3.UP, yaw), pos)
		drone_rb.global_transform = xf
		PhysicsServer3D.body_set_state(drone_rb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
		PhysicsServer3D.body_set_state(drone_rb.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
		PhysicsServer3D.body_set_state(drone_rb.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	_update_drone_visuals(0.0)

func _start_course(cid: String) -> void:
	_exit_active_challenge()
	if not course_has_saved_apas:
		course_saved_apas = obs_brake_on
		course_has_saved_apas = true
	obs_brake_on = course_apas_choice
	if btn_obs_hud != null:
		btn_obs_hud.text = I18n.t("apas_on") if obs_brake_on else I18n.t("apas_off")
	var ok := course_mgr.build_course(self, cid, func(x: float, z: float) -> float: return WorldFx.terrain_height(x, z))
	if not ok:
		_show_banner(_course_tr("Impossible de charger le parcours.", "Failed to load course.", "تعذر تحميل المسار."), 2.5)
		return
	_ensure_course_hud()
	course_hud.visible = true
	_place_drone_at_course_spawn()
	_close_modal()
	_show_banner(_course_tr("Parcours démarré : ", "Course started: ", "بدأ المسار: ") + CourseManager._course_name(course_mgr.active_course, I18n.current_lang), 2.5)

func _restart_course() -> void:
	if course_mgr.active_course.is_empty():
		return
	course_mgr.reset_run()
	_place_drone_at_course_spawn()
	if modal_open:
		_close_modal()
	if course_hud != null:
		course_hud.visible = true

func _exit_course() -> void:
	course_mgr.clear()
	if course_hud != null:
		course_hud.visible = false
	if course_has_saved_apas:
		obs_brake_on = course_saved_apas
		course_has_saved_apas = false
		if btn_obs_hud != null:
			btn_obs_hud.text = I18n.t("apas_on") if obs_brake_on else I18n.t("apas_off")

func _on_course_finished() -> void:
	course_last_result = course_mgr.get_result()
	var cid := str(course_last_result.get("course_id", ""))
	var failed := (str(course_last_result.get("status", "")) == "failed")
	if cid != "":
		Database.record_course_result(cid, float(course_last_result.get("final_time", 0.0)), int(course_last_result.get("stars", 0)), failed)
	if course_hud != null:
		course_hud.visible = false
	_show_modal("course_result")

func _toggle_collision_debug() -> void:
	col_debug_active = not col_debug_active
	if not col_debug_active:
		if col_debug_root != null:
			col_debug_root.queue_free()
			col_debug_root = null
		_show_banner("Collision Debug: OFF", 1.5)
		return
	col_debug_root = Node3D.new()
	col_debug_root.name = "CollisionDebugRoot"
	add_child(col_debug_root)
	var dbg_mat := StandardMaterial3D.new()
	dbg_mat.albedo_color = Color(0.1, 0.95, 0.45, 0.28)
	dbg_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dbg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dbg_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dbg_anim_mat := StandardMaterial3D.new()
	dbg_anim_mat.albedo_color = Color(1.0, 0.45, 0.1, 0.35)
	dbg_anim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dbg_anim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dbg_anim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_build_col_debug_rec(self, dbg_mat, dbg_anim_mat)
	_show_banner("Collision Debug: ON (F10)", 1.8)

func _build_col_debug_rec(node: Node, stat_mat: StandardMaterial3D, anim_mat: StandardMaterial3D) -> void:
	if node == col_debug_root or node == drone_rb:
		return
	if node is CollisionShape3D:
		var cs := node as CollisionShape3D
		if cs.shape != null and not (cs.shape is HeightMapShape3D):
			var mi := MeshInstance3D.new()
			var parent_body := cs.get_parent()
			mi.material_override = anim_mat if parent_body is AnimatableBody3D else stat_mat
			if cs.shape is BoxShape3D:
				var bm := BoxMesh.new(); bm.size = (cs.shape as BoxShape3D).size; mi.mesh = bm
			elif cs.shape is CylinderShape3D:
				var cm := CylinderMesh.new(); cm.top_radius = (cs.shape as CylinderShape3D).radius; cm.bottom_radius = cm.top_radius; cm.height = (cs.shape as CylinderShape3D).height; cm.radial_segments = 10; mi.mesh = cm
			elif cs.shape is SphereShape3D:
				var sm := SphereMesh.new(); sm.radius = (cs.shape as SphereShape3D).radius; sm.height = sm.radius * 2.0; sm.radial_segments = 10; sm.rings = 6; mi.mesh = sm
			elif cs.shape is CapsuleShape3D:
				var pm := CapsuleMesh.new(); pm.radius = (cs.shape as CapsuleShape3D).radius; pm.height = (cs.shape as CapsuleShape3D).height; pm.radial_segments = 10; mi.mesh = pm
			if mi.mesh != null:
				mi.global_transform = cs.global_transform
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				col_debug_root.add_child(mi)
	for ch in node.get_children():
		_build_col_debug_rec(ch, stat_mat, anim_mat)

func _add_custom_item(kind: String, p: Vector3) -> void:
	custom_items.append({"kind": kind, "x": p.x, "y": p.y, "z": p.z})
	var root_n: Node3D = world["custom_root"]
	var col_n: StaticBody3D = world["col_root"]
	if kind == "obstacle":
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new(); bm.size = Vector3(2.2, 14.0, 2.2)
		var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.86, 0.24, 0.16)
		mi.mesh = bm; mi.material_override = mat; mi.position = p
		root_n.add_child(mi)
		var cs := CollisionShape3D.new(); var bs := BoxShape3D.new(); bs.size = Vector3(2.2, 14.0, 2.2)
		cs.shape = bs; cs.position = p; col_n.add_child(cs)
		custom_col_nodes.append(cs)
		var ob_box := AABB(p - Vector3(1.1, 7.0, 1.1), Vector3(2.2, 14.0, 2.2))
		(world["obstacles"] as Array).append(ob_box)
		custom_obs_aabbs.append(ob_box)
	elif kind == "thermal":
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new(); sm.radius = 0.85; sm.height = 1.7
		var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.98, 0.35, 0.10); mat.emission_enabled = true; mat.emission = Color(1.0, 0.3, 0.05)
		mi.mesh = sm; mi.material_override = mat; mi.position = p
		root_n.add_child(mi)
		(world["thermal_objs"] as Array).append({"node": mi, "mat": mat, "base_col": mat.albedo_color, "temp": 88.0, "label": I18n.t("scenario_fault_lbl")})

func _clear_custom_items() -> void:
	custom_items.clear()
	for ch in (world["custom_root"] as Node3D).get_children():
		ch.queue_free()
	for cnode in custom_col_nodes:
		if is_instance_valid(cnode):
			cnode.queue_free()
	custom_col_nodes.clear()
	var obs_arr: Array = world["obstacles"]
	for ob_box in custom_obs_aabbs:
		var idx := obs_arr.find(ob_box)
		if idx >= 0:
			obs_arr.remove_at(idx)
	custom_obs_aabbs.clear()
	var f := FileAccess.open("user://custom_scenarios.json", FileAccess.WRITE)
	if f != null: f.store_string("[]"); f.close()

func _save_custom_scenarios() -> void:
	var f := FileAccess.open("user://custom_scenarios.json", FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(custom_items))
		f.close()

func _load_custom_scenarios() -> void:
	if not FileAccess.file_exists("user://custom_scenarios.json"):
		return
	var f := FileAccess.open("user://custom_scenarios.json", FileAccess.READ)
	if f == null: return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Array:
		for it in parsed:
			if it is Dictionary:
				_add_custom_item(str(it.get("kind", "obstacle")), Vector3(float(it.get("x", 0.0)), float(it.get("y", 5.0)), float(it.get("z", 0.0))))

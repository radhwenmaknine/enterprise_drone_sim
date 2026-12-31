class_name FlightScreenUI
extends RefCounted
## Full-screen Flight Camera Ergonomics (Fly style for Mavic 3, Pilot 2 style for Enterprise)
## Original icons only (no DJI logos), responsive anchors, mouse/touch/keyboard/gamepad ready.
## Includes:
##  - Startup wizard: Welcome (Pilot + Drone memorized) -> Link sequence -> Pre-flight checklist -> Live Camera
##  - Minimalist full-screen HUD: Top status strip, Left T/O-Land-RTH, Bottom-left expandable mini-map,
##    Bottom-center H/D/H.S/V.S strip, Right Photo/Video + Shutter + Zoom + Playback + Camera + payload-gated IR/LRF/LiDAR
##  - 4-Tab Settings Drawer (Safety / Control / Camera / Transmission)
##  - Discreet Simulator Tools dropdown menu (Academy, Instructor, Faults, Map, Survey, Logs, PID, VR, 2nd Screen, Virtual RC)

const PilotHud := preload("res://scripts/pilot_hud.gd")
const FlightPlan := preload("res://scripts/flight_planner.gd")

const CFG_PATH := "user://settings.cfg"

# Pure helper: returns UI ergonomics profile strictly matching aircraft capabilities
static func profile_for_drone(drone_id: String, spec: Dictionary) -> Dictionary:
	var is_fly := (drone_id == "mavic3")
	return {
		"style": "fly" if is_fly else "pilot2",
		"app_tag": "FLY CAMERA" if is_fly else "PILOT 2 VIEW",
		"show_rtk": bool(spec.get("has_rtk", false)),
		"show_thermal": bool(spec.get("has_thermal", false)),
		"show_lrf": bool(spec.get("has_lrf", false)),
		"show_lidar": bool(spec.get("lidar_puck", false)),
		"show_spotlight": (drone_id in ["mavic3t", "m30t", "m350rtk"]),
		"max_zoom": int(spec.get("max_zoom", 28)),
		"rounded": 18 if is_fly else 6,
		"accent": Color(0.98, 0.99, 1.0) if is_fly else Color(0.22, 0.78, 1.0),
	}

static func load_last_prefs() -> Dictionary:
	var cfg := ConfigFile.new()
	var out := {"pilot": "", "drone": "mavic3t", "fullscreen": true}
	if cfg.load(CFG_PATH) == OK:
		out["pilot"] = str(cfg.get_value("launch", "last_pilot", ""))
		out["drone"] = str(cfg.get_value("launch", "last_drone", "mavic3t"))
		out["fullscreen"] = bool(cfg.get_value("launch", "fullscreen", true))
	return out

static func save_last_prefs(pilot: String, drone_id: String, fullscreen: bool = true) -> void:
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)
	cfg.set_value("launch", "last_pilot", pilot)
	cfg.set_value("launch", "last_drone", drone_id)
	cfg.set_value("launch", "fullscreen", fullscreen)
	cfg.save(CFG_PATH)

static func _tr(en: String, fr: String, ar: String, lang: String) -> String:
	return fr if lang == "fr" else (ar if lang == "ar" else en)

static func _sb(bg: Color, bd: Color, rad: int = 8, bw: int = 1, ph: int = 10, pv: int = 6) -> StyleBoxFlat:
	return PilotHud.style_box(bg, bd, rad, bw, ph, pv)

static func _btn(txt: String, cb: Callable, bg: Color, bd: Color, rad: int = 8, fsz: int = 11, min_sz: Vector2 = Vector2.ZERO) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = min_sz
	b.add_theme_font_size_override("font_size", fsz)
	b.add_theme_stylebox_override("normal", _sb(bg, bd, rad, 1, 10, 5))
	b.add_theme_stylebox_override("hover", _sb(bg.lightened(0.14), bd.lightened(0.20), rad, 1, 10, 5))
	b.add_theme_stylebox_override("pressed", _sb(bg.darkened(0.15), bd.lightened(0.30), rad, 1, 10, 5))
	b.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	b.pressed.connect(cb)
	return b

# -----------------------------------------------------------------------------
# Live Full-Screen Camera Flight HUD (built once, updated cleanly every frame)
# -----------------------------------------------------------------------------
var root: Control
var top_bar: PanelContainer
var st_lbl: Label
var mode_btn: Button
var app_lbl: Label
var batt_lbl: Label
var rc_sig_lbl: Label
var vid_sig_lbl: Label
var sat_lbl: Label
var alert_pill: PanelContainer
var alert_lbl: Label

var left_rail: VBoxContainer
var btn_to_l: Button
var btn_land_l: Button
var btn_rth_l: Button

var right_rail: VBoxContainer
var btn_pv_mode: Button
var btn_shutter: Button
var btn_zoom_cycle: Button
var btn_ir: Button
var btn_split: Button
var btn_lrf: Button
var btn_lidar: Button
var btn_spot: Button
var btn_playback: Button
var btn_cam_cfg: Button

var bot_telem: PanelContainer
var h_val: Label
var d_val: Label
var hs_val: Label
var vs_val: Label

var minimap_panel: PanelContainer
var minimap_ctrl: Control
var map_expanded := false

var capture_video_mode := false
var cur_profile := {}
var last_lang := "fr"

func build(canvas_layer: CanvasLayer, cb: Dictionary) -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_layer.add_child(root)

	# --- TOP BAR (State, Mode, App Tag | Batt+ETA, RC Sig, Video Link, Sats/RTK, Settings, SIM Menu) ---
	top_bar = PanelContainer.new()
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_bottom = 44.0
	top_bar.add_theme_stylebox_override("panel", _sb(Color(0.03, 0.05, 0.09, 0.78), Color(0.32, 0.48, 0.68, 0.32), 0, 1, 10, 4))
	root.add_child(top_bar)
	var th := HBoxContainer.new(); th.add_theme_constant_override("separation", 8); top_bar.add_child(th)

	th.add_child(_btn("‹", cb["open_welcome"], Color(0.08, 0.12, 0.18, 0.85), Color(0.36, 0.50, 0.68, 0.45), 6, 15, Vector2(32, 30)))
	var st_pc := PanelContainer.new(); st_pc.add_theme_stylebox_override("panel", _sb(Color(0.06, 0.32, 0.18, 0.90), Color(0.20, 0.86, 0.46, 0.75), 6, 1, 8, 2))
	st_lbl = Label.new(); st_lbl.add_theme_font_size_override("font_size", 11); st_lbl.text = "PRÊT"; st_pc.add_child(st_lbl); th.add_child(st_pc)
	mode_btn = _btn("N", cb["cycle_mode"], Color(0.10, 0.16, 0.24, 0.92), Color(0.98, 0.65, 0.16, 0.80), 6, 11, Vector2(54, 30))
	th.add_child(mode_btn)
	app_lbl = Label.new(); app_lbl.add_theme_font_size_override("font_size", 10); app_lbl.add_theme_color_override("font_color", Color(0.58, 0.78, 0.96)); app_lbl.text = "PILOT 2 VIEW"; th.add_child(app_lbl)

	var sp_l := Control.new(); sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; th.add_child(sp_l)
	alert_pill = PanelContainer.new(); alert_pill.visible = false
	alert_pill.add_theme_stylebox_override("panel", _sb(Color(0.58, 0.10, 0.12, 0.92), Color(1.0, 0.38, 0.38, 0.92), 6, 1, 10, 2))
	alert_lbl = Label.new(); alert_lbl.add_theme_font_size_override("font_size", 10); alert_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.92)); alert_pill.add_child(alert_lbl)
	th.add_child(alert_pill)
	var sp_r := Control.new(); sp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL; th.add_child(sp_r)

	batt_lbl = Label.new(); batt_lbl.add_theme_font_size_override("font_size", 11); batt_lbl.text = "🔋 100% · 42:00"; th.add_child(batt_lbl)
	rc_sig_lbl = Label.new(); rc_sig_lbl.add_theme_font_size_override("font_size", 10); rc_sig_lbl.text = "RC 100%"; th.add_child(rc_sig_lbl)
	vid_sig_lbl = Label.new(); vid_sig_lbl.add_theme_font_size_override("font_size", 10); vid_sig_lbl.text = "HD 1080p"; th.add_child(vid_sig_lbl)
	sat_lbl = Label.new(); sat_lbl.add_theme_font_size_override("font_size", 10); sat_lbl.text = "🛰 24 RTK"; th.add_child(sat_lbl)
	th.add_child(_btn("SIM ▾", cb["open_sim_menu"], Color(0.14, 0.18, 0.26, 0.88), Color(0.45, 0.58, 0.74, 0.55), 6, 10, Vector2(64, 30)))
	th.add_child(_btn("⋯", cb["open_settings"], Color(0.08, 0.14, 0.22, 0.92), Color(0.22, 0.74, 0.97, 0.72), 6, 15, Vector2(36, 30)))
	if cb.has("quit_app"):
		th.add_child(_btn("⏻", cb["quit_app"], Color(0.46, 0.08, 0.10, 0.92), Color(0.96, 0.30, 0.30, 0.88), 6, 12, Vector2(32, 30)))

	# --- LEFT FLOATING FLIGHT CONTROLS (Takeoff / Land / RTH) ---
	left_rail = VBoxContainer.new()
	left_rail.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	left_rail.offset_left = 14.0; left_rail.offset_right = 66.0
	left_rail.offset_top = -86.0; left_rail.offset_bottom = 86.0
	left_rail.add_theme_constant_override("separation", 12)
	root.add_child(left_rail)
	btn_to_l = _btn("▲", cb["takeoff"], Color(0.06, 0.34, 0.20, 0.86), Color(0.22, 0.88, 0.48, 0.85), 24, 16, Vector2(48, 48))
	btn_land_l = _btn("▼", cb["land"], Color(0.10, 0.16, 0.24, 0.86), Color(0.56, 0.72, 0.88, 0.65), 24, 16, Vector2(48, 48))
	btn_rth_l = _btn("⌂", cb["rth"], Color(0.46, 0.24, 0.04, 0.88), Color(0.98, 0.65, 0.14, 0.90), 24, 18, Vector2(48, 48))
	left_rail.add_child(btn_to_l)
	left_rail.add_child(btn_land_l)
	left_rail.add_child(btn_rth_l)

	# --- RIGHT FLOATING CAMERA & PAYLOAD RAIL ---
	right_rail = VBoxContainer.new()
	right_rail.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	right_rail.offset_left = -76.0; right_rail.offset_right = -12.0
	right_rail.offset_top = -188.0; right_rail.offset_bottom = 188.0
	right_rail.alignment = BoxContainer.ALIGNMENT_CENTER
	right_rail.add_theme_constant_override("separation", 8)
	root.add_child(right_rail)

	btn_pv_mode = _btn("PHOTO", func():
		capture_video_mode = not capture_video_mode
		btn_pv_mode.text = "VIDEO" if capture_video_mode else "PHOTO"
		_style_shutter()
	, Color(0.08, 0.12, 0.18, 0.86), Color(0.52, 0.68, 0.86, 0.55), 10, 9, Vector2(60, 28))
	right_rail.add_child(btn_pv_mode)

	btn_shutter = _btn("○", func():
		if capture_video_mode: cb["toggle_rec"].call()
		else: cb["take_photo"].call()
	, Color(0.92, 0.95, 0.99, 0.94), Color(0.96, 0.98, 1.0), 30, 22, Vector2(60, 60))
	btn_shutter.add_theme_color_override("font_color", Color(0.08, 0.10, 0.14))
	right_rail.add_child(btn_shutter)

	btn_zoom_cycle = _btn("1×", cb["cycle_zoom"], Color(0.08, 0.12, 0.18, 0.86), Color(0.52, 0.68, 0.86, 0.55), 14, 11, Vector2(60, 30))
	btn_playback = _btn("▶", cb["open_playback"], Color(0.08, 0.12, 0.18, 0.86), Color(0.52, 0.68, 0.86, 0.55), 14, 12, Vector2(60, 30))
	btn_cam_cfg = _btn("⚙", cb["open_cam_settings"], Color(0.08, 0.12, 0.18, 0.86), Color(0.52, 0.68, 0.86, 0.55), 14, 13, Vector2(60, 30))
	btn_ir = _btn("IR", cb["toggle_ir"], Color(0.28, 0.12, 0.04, 0.88), Color(0.98, 0.56, 0.16, 0.80), 8, 10, Vector2(60, 26))
	btn_split = _btn("SPLIT", cb["toggle_split"], Color(0.06, 0.20, 0.30, 0.88), Color(0.22, 0.78, 1.0, 0.75), 8, 9, Vector2(60, 24))
	btn_lrf = _btn("LRF", cb["toggle_lrf"], Color(0.08, 0.16, 0.26, 0.88), Color(0.22, 0.78, 1.0, 0.70), 8, 9, Vector2(60, 24))
	btn_lidar = _btn("L2", cb["toggle_lidar"], Color(0.06, 0.24, 0.18, 0.88), Color(0.20, 0.88, 0.52, 0.75), 8, 9, Vector2(60, 24))
	btn_spot = _btn("LED", cb["toggle_spot"], Color(0.18, 0.18, 0.08, 0.88), Color(0.98, 0.86, 0.24, 0.75), 8, 9, Vector2(60, 24))
	for b in [btn_zoom_cycle, btn_playback, btn_cam_cfg, btn_ir, btn_split, btn_lrf, btn_lidar, btn_spot]:
		right_rail.add_child(b)

	# --- BOTTOM-LEFT EXPANDABLE MINI-MAP ---
	minimap_panel = PanelContainer.new()
	minimap_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	minimap_panel.offset_left = 12.0; minimap_panel.offset_top = -124.0
	minimap_panel.offset_right = 158.0; minimap_panel.offset_bottom = -12.0
	minimap_panel.add_theme_stylebox_override("panel", _sb(Color(0.03, 0.06, 0.10, 0.84), Color(0.22, 0.74, 0.97, 0.55), 8, 1, 2, 2))
	minimap_ctrl = Control.new()
	minimap_ctrl.clip_contents = true
	minimap_ctrl.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	minimap_ctrl.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			map_expanded = not map_expanded
			if map_expanded:
				minimap_panel.offset_top = -272.0; minimap_panel.offset_right = 372.0
			else:
				minimap_panel.offset_top = -124.0; minimap_panel.offset_right = 158.0
			minimap_ctrl.queue_redraw()
	)
	minimap_panel.add_child(minimap_ctrl)
	root.add_child(minimap_panel)

	# --- BOTTOM-CENTER COMPACT TELEMETRY STRIP (H / D / H.S / V.S) ---
	bot_telem = PanelContainer.new()
	bot_telem.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bot_telem.offset_left = -205.0; bot_telem.offset_right = 205.0
	bot_telem.offset_top = -54.0; bot_telem.offset_bottom = -10.0
	bot_telem.add_theme_stylebox_override("panel", _sb(Color(0.03, 0.05, 0.09, 0.76), Color(0.32, 0.48, 0.68, 0.36), 10, 1, 14, 5))
	var bh := HBoxContainer.new(); bh.alignment = BoxContainer.ALIGNMENT_CENTER; bh.add_theme_constant_override("separation", 20); bot_telem.add_child(bh)
	h_val = _make_stat(bh, "H")
	d_val = _make_stat(bh, "D")
	hs_val = _make_stat(bh, "H.S")
	vs_val = _make_stat(bh, "V.S")
	root.add_child(bot_telem)

func _make_stat(parent: HBoxContainer, tag: String) -> Label:
	var vb := VBoxContainer.new(); vb.add_theme_constant_override("separation", 0); parent.add_child(vb)
	var tl := Label.new(); tl.text = tag; tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; tl.add_theme_font_size_override("font_size", 8); tl.add_theme_color_override("font_color", Color(0.62, 0.74, 0.86)); vb.add_child(tl)
	var vl := Label.new(); vl.text = "0.0"; vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vl.add_theme_font_size_override("font_size", 13); vl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0)); vb.add_child(vl)
	return vl

func _style_shutter(recording: bool = false) -> void:
	if btn_shutter == null: return
	if capture_video_mode:
		btn_shutter.text = "■" if recording else "●"
		btn_shutter.add_theme_stylebox_override("normal", _sb(Color(0.88, 0.16, 0.18, 0.95) if recording else Color(0.14, 0.18, 0.24, 0.92), Color(1.0, 0.36, 0.36, 0.95), 30, 2, 0, 0))
		btn_shutter.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0) if recording else Color(0.96, 0.22, 0.22))
	else:
		btn_shutter.text = "○"
		btn_shutter.add_theme_stylebox_override("normal", _sb(Color(0.92, 0.95, 0.99, 0.94), Color(1.0, 1.0, 1.0), 30, 2, 0, 0))
		btn_shutter.add_theme_color_override("font_color", Color(0.08, 0.10, 0.14))

func apply_drone_profile(drone_id: String, spec: Dictionary, lang: String) -> void:
	last_lang = lang
	cur_profile = profile_for_drone(drone_id, spec)
	if app_lbl != null: app_lbl.text = str(cur_profile["app_tag"])
	if btn_ir != null: btn_ir.visible = bool(cur_profile["show_thermal"])
	if btn_split != null: btn_split.visible = bool(cur_profile["show_thermal"])
	if btn_lrf != null: btn_lrf.visible = bool(cur_profile["show_lrf"])
	if btn_lidar != null: btn_lidar.visible = bool(cur_profile["show_lidar"])
	if btn_spot != null: btn_spot.visible = bool(cur_profile["show_spotlight"])
	var rad := int(cur_profile["rounded"])
	if bot_telem != null:
		bot_telem.add_theme_stylebox_override("panel", _sb(Color(0.03, 0.05, 0.09, 0.74), Color(cur_profile["accent"].r, cur_profile["accent"].g, cur_profile["accent"].b, 0.38), rad, 1, 16, 5))
	if btn_to_l != null:
		btn_to_l.tooltip_text = _tr("Takeoff", "Décoller", "إقلاع", lang)
		btn_land_l.tooltip_text = _tr("Land", "Atterrir", "هبوط", lang)
		btn_rth_l.tooltip_text = _tr("Return to Home", "Retour Home", "عودة", lang)

func update_state(info: Dictionary, lang: String, draw_map_data: Dictionary) -> void:
	if root == null or not root.visible: return
	last_lang = lang
	var st_raw := str(info.get("fstate", "grounded"))
	st_lbl.text = str(info.get("fstate_lbl", st_raw.to_upper()))
	mode_btn.text = str(info.get("mode", "n")).substr(0, 1).to_upper()
	var batt := float(info.get("batt", 100.0))
	var rem_s := float(info.get("rem_s", 1800.0))
	batt_lbl.text = "🔋 %.0f%% · %s" % [batt, FlightPlan.fmt_mmss(rem_s)]
	batt_lbl.add_theme_color_override("font_color", Color(1.0, 0.32, 0.32) if batt < 20.0 else (Color(0.98, 0.80, 0.24) if batt < 35.0 else Color(0.45, 0.96, 0.65)))
	var sig := int(info.get("sig", 100))
	rc_sig_lbl.text = "RC %d%%" % sig
	rc_sig_lbl.add_theme_color_override("font_color", Color(1.0, 0.38, 0.38) if sig < 25 else Color(0.84, 0.92, 0.98))
	vid_sig_lbl.text = "HD 1080p" if sig >= 55 else ("720p" if sig >= 25 else "LOW")
	var rtk_txt := (" " + str(info.get("rtk", ""))) if bool(cur_profile.get("show_rtk", false)) else ""
	sat_lbl.text = "🛰 %d%s" % [int(info.get("sats", 20)), rtk_txt]
	h_val.text = "%.1fm" % float(info.get("alt", 0.0))
	d_val.text = "%.1fm" % float(info.get("dist", 0.0))
	hs_val.text = "%.1f m/s" % float(info.get("hspd", 0.0))
	vs_val.text = "%+.1f m/s" % float(info.get("vspd", 0.0))
	btn_zoom_cycle.text = "%.0f×" % float(info.get("zoom", 1.0)) if float(info.get("zoom", 1.0)) >= 2.0 else "%.1f×" % float(info.get("zoom", 1.0))
	_style_shutter(bool(info.get("rec", false)))
	var alert_txt := str(info.get("alert", ""))
	alert_pill.visible = (alert_txt != "")
	if alert_pill.visible: alert_lbl.text = alert_txt
	_redraw_minimap(draw_map_data)

func _redraw_minimap(md: Dictionary) -> void:
	if minimap_ctrl == null: return
	# Ensure single lightweight redraw using stored state
	minimap_ctrl.set_meta("md", md)
	if not minimap_ctrl.draw.is_connected(_on_draw_minimap):
		minimap_ctrl.draw.connect(_on_draw_minimap)
	minimap_ctrl.queue_redraw()

func _on_draw_minimap() -> void:
	var md: Dictionary = minimap_ctrl.get_meta("md", {})
	var sz := minimap_ctrl.size
	var c := sz * 0.5
	var sc := 1.6 if map_expanded else 0.72
	minimap_ctrl.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.04, 0.08, 0.13))
	# Grid
	for gx in range(0, int(sz.x), 28): minimap_ctrl.draw_line(Vector2(gx, 0), Vector2(gx, sz.y), Color(0.45, 0.62, 0.80, 0.12))
	for gy in range(0, int(sz.y), 28): minimap_ctrl.draw_line(Vector2(0, gy), Vector2(sz.x, gy), Color(0.45, 0.62, 0.80, 0.12))
	# NFZ
	if md.has("nfz_pos"):
		var np: Vector2 = md["nfz_pos"]
		minimap_ctrl.draw_circle(c + np * sc, float(md.get("nfz_r", 16.0)) * sc, Color(0.96, 0.26, 0.26, 0.28))
		minimap_ctrl.draw_arc(c + np * sc, float(md.get("nfz_r", 16.0)) * sc, 0, TAU, 24, Color(0.96, 0.26, 0.26, 0.85), 1.2)
	# Home H
	minimap_ctrl.draw_circle(c, 5.0, Color(0.98, 0.80, 0.16))
	# Waypoints
	var wps: Array = md.get("wps", [])
	for i in range(wps.size()):
		var p: Vector3 = wps[i]
		var mp := c + Vector2(p.x, p.z) * sc
		if i > 0:
			var pp: Vector3 = wps[i - 1]
			minimap_ctrl.draw_line(c + Vector2(pp.x, pp.z) * sc, mp, Color(0.22, 0.78, 1.0), 1.4)
		minimap_ctrl.draw_circle(mp, 3.0, Color(0.22, 0.78, 1.0))
	# Pins
	for pin in md.get("pins", []):
		minimap_ctrl.draw_circle(c + Vector2(float(pin["x"]), float(pin["z"])) * sc, 3.0, Color(0.98, 0.50, 0.10))
	# Drone arrow
	var dp: Vector3 = md.get("pos", Vector3.ZERO)
	var yaw := float(md.get("yaw", 0.0))
	var dmp := c + Vector2(dp.x, dp.z) * sc
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var rgt := Vector2(-fwd.y, fwd.x)
	minimap_ctrl.draw_colored_polygon(PackedVector2Array([dmp + fwd * 8.0, dmp - fwd * 5.0 + rgt * 5.0, dmp - fwd * 5.0 - rgt * 5.0]), Color(0.22, 0.90, 0.48))
	minimap_ctrl.draw_string(ThemeDB.fallback_font, Vector2(6, 13), "MAP +" if not map_expanded else "MAP −", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.88, 1.0))

# -----------------------------------------------------------------------------
# Startup Flow Modal: Welcome (Pilot+Drone) -> Link Sequence -> Checklist -> Camera
# -----------------------------------------------------------------------------
static func build_welcome(vb: VBoxContainer, ctx: Dictionary) -> void:
	var lang: String = str(ctx["lang"])
	var db = ctx["db"]
	var step: String = str(ctx["step"])
	var cur_drone: String = str(ctx["drone_id"])
	var refresh: Callable = ctx["refresh"]
	var set_step: Callable = ctx["set_step"]
	var select_drone: Callable = ctx["select_drone"]
	var enter_camera: Callable = ctx["enter_camera"]

	if step == "link":
		var t := Label.new(); t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; t.add_theme_font_size_override("font_size", 16)
		t.text = _tr("Connecting to %s…", "Connexion à %s…", "جارٍ الاتصال بـ %s…", lang) % str(DroneData.SPECS[cur_drone]["name"])
		vb.add_child(t)
		var pb := ProgressBar.new(); pb.value = 100.0; pb.custom_minimum_size = Vector2(0, 18); vb.add_child(pb)
		for row in [
			_tr("✓ Radio link established", "✓ Liaison radio établie", "✓ تم الاتصال اللاسلكي", lang),
			_tr("✓ Video stream ready (1080p)", "✓ Retour vidéo prêt (1080p)", "✓ بث الفيديو جاهز", lang),
			_tr("✓ GNSS / IMU initialized", "✓ GNSS / IMU initialisés", "✓ تم تهيئة GNSS / IMU", lang),
		]:
			var l := Label.new(); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.add_theme_color_override("font_color", Color(0.28, 0.92, 0.54)); l.text = row; vb.add_child(l)
		var hr := HBoxContainer.new(); hr.alignment = BoxContainer.ALIGNMENT_CENTER; hr.add_theme_constant_override("separation", 10); vb.add_child(hr)
		hr.add_child(_btn(_tr("PRE-FLIGHT CHECKLIST →", "CHECK-LIST PRÉ-VOL →", "قائمة الفحص →", lang), func(): set_step.call("check"), Color(0.08, 0.44, 0.86), Color(0.32, 0.78, 1.0), 8, 12, Vector2(210, 38)))
		hr.add_child(_btn(_tr("SKIP TO CAMERA", "ALLER À LA CAMÉRA", "الدخول للكاميرا", lang), enter_camera, Color(0.12, 0.18, 0.26), Color(0.45, 0.60, 0.76), 8, 11, Vector2(160, 38)))
		return

	if step == "check":
		var th := Label.new(); th.add_theme_font_size_override("font_size", 14); th.text = _tr("Quick Pre-Flight Checklist", "Check-list pré-vol rapide", "قائمة الفحص السريعة قبل الإقلاع", lang); vb.add_child(th)
		for ck in [
			_tr("Props & airframe undamaged", "Hélices et châssis intacts", "المراوح والهيكل سليمان", lang),
			_tr("Battery latched (>85%)", "Batterie verrouillée (>85%)", "البطارية مثبتة (>85%)", lang),
			_tr("Area clear & wind safe", "Zone dégagée et vent sûr", "المنطقة خالية والرياح آمنة", lang),
			_tr("RTH altitude verified", "Altitude RTH vérifiée", "تم التحقق من ارتفاع RTH", lang),
		]:
			var cb := CheckBox.new(); cb.text = ck; cb.button_pressed = true; vb.add_child(cb)
		vb.add_child(_btn("▶ " + _tr("OPEN FULL-SCREEN CAMERA", "OUVRIR LA CAMÉRA PLEIN ÉCRAN", "فتح الكاميرا بملء الشاشة", lang), enter_camera, Color(0.08, 0.50, 0.28), Color(0.24, 0.90, 0.52), 8, 13, Vector2(260, 42)))
		return

	# Default: Welcome (Pilot + Drone memorized for quick launch)
	var ph := Label.new(); ph.add_theme_font_size_override("font_size", 12); ph.add_theme_color_override("font_color", Color(0.32, 0.80, 1.0))
	ph.text = _tr("1. PILOT PROFILE", "1. PROFIL PILOTE", "1. ملف الطيار", lang); vb.add_child(ph)
	var prow := HBoxContainer.new(); prow.add_theme_constant_override("separation", 8); vb.add_child(prow)
	var ped := LineEdit.new(); ped.text = str(db.active_pilot); ped.placeholder_text = _tr("Pilot name…", "Nom du pilote…", "اسم الطيار…", lang); ped.size_flags_horizontal = Control.SIZE_EXPAND_FILL; prow.add_child(ped)
	for pnm in db.list_pilots().slice(0, 4):
		var pnc: String = pnm
		prow.add_child(_btn(pnc, func(): db.select_or_create_pilot(pnc); refresh.call(), Color(0.08, 0.36, 0.52) if db.active_pilot == pnc else Color(0.10, 0.14, 0.20), Color(0.28, 0.78, 1.0) if db.active_pilot == pnc else Color(0.35, 0.48, 0.62), 6, 10))

	var dh := Label.new(); dh.add_theme_font_size_override("font_size", 12); dh.add_theme_color_override("font_color", Color(0.32, 0.80, 1.0))
	dh.text = _tr("2. SELECT AIRCRAFT (Ergonomics adapt automatically)", "2. CHOIX DU DRONE (l'ergonomie s'adapte automatiquement)", "2. اختيار الطائرة (تتكيف الواجهة تلقائياً)", lang); vb.add_child(dh)
	var drow := HBoxContainer.new(); drow.add_theme_constant_override("separation", 8); vb.add_child(drow)
	for did in DroneData.DRONE_ORDER:
		var idc: String = did
		var sp: Dictionary = DroneData.SPECS[idc]
		var act := (cur_drone == idc)
		var tag := "FLY" if idc == "mavic3" else "PILOT 2"
		var b := _btn("%s\n%s" % [str(sp["name"]), tag], func(): select_drone.call(idc); refresh.call(), Color(0.06, 0.22, 0.36) if act else Color(0.08, 0.12, 0.18), Color(0.24, 0.82, 1.0) if act else Color(0.30, 0.40, 0.54), 9, 11, Vector2(140, 62))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; drow.add_child(b)

	var cta := HBoxContainer.new(); cta.alignment = BoxContainer.ALIGNMENT_CENTER; cta.add_theme_constant_override("separation", 12); vb.add_child(cta)
	cta.add_child(_btn(_tr("CONNECT & CHECKLIST →", "CONNEXION & CHECK-LIST →", "اتصال وقائمة الفحص →", lang), func():
		if ped.text.strip_edges() != "": db.select_or_create_pilot(ped.text)
		elif db.active_pilot == "": db.select_or_create_pilot("Pilot")
		save_last_prefs(db.active_pilot, cur_drone, true)
		set_step.call("link")
	, Color(0.08, 0.48, 0.94), Color(0.36, 0.80, 1.0), 8, 12, Vector2(230, 42)))
	cta.add_child(_btn("⚡ " + _tr("QUICK LAUNCH CAMERA", "LANCEMENT RAPIDE CAMÉRA", "تشغيل سريع للكاميرا", lang), func():
		if ped.text.strip_edges() != "": db.select_or_create_pilot(ped.text)
		elif db.active_pilot == "": db.select_or_create_pilot("Pilot")
		save_last_prefs(db.active_pilot, cur_drone, true)
		enter_camera.call()
	, Color(0.08, 0.42, 0.24), Color(0.24, 0.88, 0.48), 8, 12, Vector2(220, 42)))
	cta.add_child(_btn("⏻ " + _tr("QUIT", "QUITTER", "خروج", lang), func():
		db.save_db()
		var ml := Engine.get_main_loop() as SceneTree
		if ml != null: ml.quit(0)
	, Color(0.46, 0.08, 0.10), Color(0.96, 0.30, 0.30), 8, 12, Vector2(110, 42)))

class_name DjiRcHud
extends Control
const RcProf := preload("res://scripts/rc_profile.gd")
const RcTex := preload("res://scripts/rc_textures.gd")
## Photorealistic sculpted DJI Smart Controller Deck (matching web edition screenshots)
## Backed by shared DjiRcController.tscn scene + 5 official .tres RcProfile resources.

signal action_triggered(act: String, arg: String)

const PROFILE_PATHS := {
	"dji_rc": "res://resources/rc/dji_rc.tres",
	"rc2": "res://resources/rc/dji_rc.tres",
	"rcn1": "res://resources/rc/dji_rc_n1.tres",
	"rcpro_fly": "res://resources/rc/dji_rc_pro.tres",
	"rcpro": "res://resources/rc/dji_rc_pro_e.tres",
	"rcplus": "res://resources/rc/dji_rc_plus.tres",
}

var _profiles := {}
var active_profile: RcProf
var rc_model := "rcpro"
var active_drone_id := "mavic3t"
var stick_mode := 2
var stick_l := Vector2.ZERO
var stick_r := Vector2.ZERO
var drag_side := ""
var rc_view := "dock" # "dock" | "frame"
var drone_caps := {"has_thermal": true, "has_lrf": false, "has_rtk": true, "has_lidar": false}

var _rth_holding := false
var _rth_hold_sec := 0.0
var _boot_timer := 0.0
var _boot_active := false
var _last_hud_info := {}
var _last_led_sig := ""
var _last_mode_key := ""
var _last_usb_flag := -1
var _tween: Tween

# Structural nodes
var _holder: CenterContainer
var _root_canvas: Control
var _panel: PanelContainer
var _chassis_shadow: Panel
var _chassis_tex_rect: TextureRect
var _bg_decor: Control
var _oled_glass: TextureRect
var _rec_btn: Button
var _shot_btn: Button
var _title_lbl: Label
var _link_lbl: Label
var _usb_pill: PanelContainer
var _usb_lbl: Label
var _sig_bars: Control
var _model_btns := {}
var _view_btns := {}
var _gimbal_wheel: Control
var _zoom_wheel: Control
var _gimbal_wheel_pos := 0.0
var _zoom_wheel_pos := 0.0

# Wings & Banks
var _l_bank: VBoxContainer
var _r_bank: VBoxContainer
var _l_bank_btns := {}
var _r_bank_btns := {}
var _l_wing_panel: PanelContainer
var _r_wing_panel: PanelContainer
var _stick_l_ctrl: Control
var _stick_r_ctrl: Control
var _stick_l_lbl: Label
var _stick_r_lbl: Label
var _l_readout: Label
var _r_readout: Label
var _rth_btn: Button
var _pause_btn: Button
var _btn_5d: Button
var _btn_c1: Button
var _btn_c2: Button
var _phone_clamp: PanelContainer

# Center OLED Screen (6 Pilot 2 telemetry cards + toggleable PiP camera feed)
var _oled_frame: PanelContainer
var _cam_feed: TextureRect
var _rc_vp: SubViewport
var _rc_cam: Camera3D
var _cam_sync_accum := 0.0
var _show_live_pip := false
var _scr_app_pill: Label
var _scr_drone_lbl: Label
var _scr_mode_pill: Label
var _scr_state_lbl: Label
var _scr_batt_lbl: Label
var _card_alt: Label
var _card_dist: Label
var _card_hspd: Label
var _card_vspd: Label
var _card_gmb: Label
var _card_zoom: Label
var _boot_overlay: PanelContainer
var _boot_lbl: Label

# Mode switch & LEDs
var _mode_btns := {}
var _status_led: Panel
var _batt_leds: Array[Panel] = []
var _gmb_lbl: Label
var _zm_lbl: Label
var _fm_lbl: Label
var _btn_to: Button
var _btn_cam: Button
var _btn_pwr: Button
var _shoulder_step_btns: Array[Button] = []
var _rec_dot: Panel
var _shot_ring: Panel

var _footer_lbl: Label
var _rth_progress: ProgressBar

func _ready() -> void:
	_load_profiles()
	set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	offset_top = -302.0
	offset_bottom = -8.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()
	resized.connect(_fit_to_viewport)
	set_model("rcpro", "mavic3t", false)

func _load_profiles() -> void:
	for k in PROFILE_PATHS.keys():
		var p: Resource = load(PROFILE_PATHS[k])
		if p != null:
			_profiles[k] = p
	if _profiles.has("rcpro"):
		active_profile = _profiles["rcpro"]

func get_active_profile() -> RcProf:
	return active_profile

static func expected_model_for_drone(did: String) -> String:
	match did:
		"mavic3": return "dji_rc"
		"mavic3e", "mavic3t": return "rcpro"
		"m30t", "m350rtk": return "rcplus"
		_: return "rcpro"

func _sb(bg: Color, border: Color, rad: int = 14, bw: int = 1, ph: int = 6, pv: int = 3, sh_sz: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = ph; sb.content_margin_right = ph
	sb.content_margin_top = pv; sb.content_margin_bottom = pv
	if sh_sz > 0:
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
		sb.shadow_size = sh_sz
		sb.shadow_offset = Vector2(0, 5)
	return sb

func _mk_btn(txt: String, tip: String, sz: Vector2, cb: Callable, fs: int = 10) -> Button:
	var b := Button.new()
	b.text = txt; b.tooltip_text = tip; b.custom_minimum_size = sz
	b.add_theme_font_size_override("font_size", fs)
	b.pressed.connect(cb)
	return b

func _style_hw_btn(b: Button, is_light: bool, active_col: Color = Color(0, 0, 0, 0), rad: int = 7, glow_col: Color = Color(0, 0, 0, 0)) -> void:
	var bg := Color(0.84, 0.87, 0.90) if is_light else Color(0.14, 0.17, 0.21)
	var bd := Color(0.55, 0.60, 0.66) if is_light else Color(0.32, 0.37, 0.44)
	var fg := Color(0.08, 0.11, 0.16) if is_light else Color(0.90, 0.94, 0.98)
	if active_col.a > 0.01:
		bg = active_col; bd = active_col.lightened(0.28); fg = Color.WHITE
	var sn := _sb(bg, bd, rad, 1, 5, 2)
	sn.border_width_top = 2
	sn.border_width_bottom = 2
	if glow_col.a > 0.01:
		sn.shadow_color = glow_col
		sn.shadow_size = 7
		sn.shadow_offset = Vector2(0, 0)
	else:
		sn.shadow_color = Color(0.0, 0.0, 0.0, 0.36 if is_light else 0.55)
		sn.shadow_size = 3
		sn.shadow_offset = Vector2(0, 2)
	var sh := _sb(bg.lightened(0.14), Color(0.28, 0.78, 1.0), rad, 1, 5, 2)
	sh.border_width_top = 2
	var sp := _sb(bg.darkened(0.14), Color(0.28, 0.78, 1.0), rad, 1, 5, 2)
	b.add_theme_stylebox_override("normal", sn)
	b.add_theme_stylebox_override("hover", sh)
	b.add_theme_stylebox_override("pressed", sp)
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", fg)

func _build_ui() -> void:
	_holder = CenterContainer.new()
	_holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)

	_root_canvas = Control.new()
	_root_canvas.custom_minimum_size = Vector2(780, 294)
	_root_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_holder.add_child(_root_canvas)

	# Background decor: dual angled paddle antennas protruding seamlessly from behind chassis
	_bg_decor = Control.new()
	_bg_decor.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_decor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_decor.draw.connect(_draw_chassis_decor)
	_root_canvas.add_child(_bg_decor)

	# Main sculpted controller chassis panel backed by procedural photorealistic brushed-metal RGBA texture
	_panel = PanelContainer.new()
	_panel.position = Vector2(0, 32)
	_panel.custom_minimum_size = Vector2(780, 262)
	_panel.size = Vector2(780, 262)
	_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_root_canvas.add_child(_panel)

	_chassis_shadow = Panel.new()
	_chassis_shadow.position = Vector2(0, 32)
	_chassis_shadow.size = Vector2(780, 262)
	_chassis_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh_sb := StyleBoxFlat.new()
	sh_sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	sh_sb.set_corner_radius_all(22)
	sh_sb.shadow_color = Color(0.0, 0.0, 0.0, 0.68)
	sh_sb.shadow_size = 18
	sh_sb.shadow_offset = Vector2(0, 8)
	_chassis_shadow.add_theme_stylebox_override("panel", sh_sb)
	_root_canvas.add_child(_chassis_shadow)
	_root_canvas.move_child(_chassis_shadow, 0)

	_chassis_tex_rect = TextureRect.new()
	_chassis_tex_rect.position = Vector2(0, 32)
	_chassis_tex_rect.size = Vector2(780, 262)
	_chassis_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_chassis_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_chassis_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_canvas.add_child(_chassis_tex_rect)
	_root_canvas.move_child(_chassis_tex_rect, 2)

	var margin_rv := MarginContainer.new()
	margin_rv.add_theme_constant_override("margin_left", 18)
	margin_rv.add_theme_constant_override("margin_right", 18)
	margin_rv.add_theme_constant_override("margin_top", 7)
	margin_rv.add_theme_constant_override("margin_bottom", 7)
	_panel.add_child(margin_rv)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 3)
	margin_rv.add_child(rv)

	# --- TOP SHOULDER BAR: REC | ▲[DIAL]▼ GIMBAL | DJI BADGE + SWITCHER | +[DIAL]- ZOOM | ○ SHOT ---
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", 6)
	top.custom_minimum_size = Vector2(0, 36)
	rv.add_child(top)

	_rec_btn = _mk_btn("    REC", "Enregistrement Vidéo (épaule gauche)", Vector2(62, 26), func(): action_triggered.emit("rec", ""), 10)
	_rec_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rec_dot = Panel.new()
	_rec_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rec_dot.position = Vector2(9, 8)
	_rec_dot.size = Vector2(10, 10)
	var rd_sb := StyleBoxFlat.new(); rd_sb.bg_color = Color(0.95, 0.16, 0.16); rd_sb.set_corner_radius_all(5)
	rd_sb.shadow_color = Color(0.95, 0.16, 0.16, 0.72); rd_sb.shadow_size = 5
	_rec_dot.add_theme_stylebox_override("panel", rd_sb)
	_rec_btn.add_child(_rec_dot)
	top.add_child(_rec_btn)

	var gw_box := HBoxContainer.new(); gw_box.add_theme_constant_override("separation", 2); gw_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER; top.add_child(gw_box)
	var gb_up := _mk_btn("▲", "Incliner nacelle vers le haut", Vector2(18, 18), func(): _gimbal_wheel_pos += 1.0; _gimbal_wheel.queue_redraw(); action_triggered.emit("gimbal", "10"), 8)
	gb_up.size_flags_vertical = Control.SIZE_SHRINK_CENTER; _shoulder_step_btns.append(gb_up); gw_box.add_child(gb_up)
	_gimbal_wheel = _make_knurled_wheel("gimbal")
	_gimbal_wheel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	gw_box.add_child(_gimbal_wheel)
	var gb_dn := _mk_btn("▼", "Incliner nacelle vers le bas", Vector2(18, 18), func(): _gimbal_wheel_pos -= 1.0; _gimbal_wheel.queue_redraw(); action_triggered.emit("gimbal", "-10"), 8)
	gb_dn.size_flags_vertical = Control.SIZE_SHRINK_CENTER; _shoulder_step_btns.append(gb_dn); gw_box.add_child(gb_dn)
	_gmb_lbl = Label.new(); _gmb_lbl.text = "GIMBAL"; _gmb_lbl.add_theme_font_size_override("font_size", 8); _gmb_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER; gw_box.add_child(_gmb_lbl)

	# Center Header Stack: Title/Signal/USB row + tightly shrunk Model/View pill strip
	var hdr_c := VBoxContainer.new(); hdr_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hdr_c.alignment = BoxContainer.ALIGNMENT_CENTER; hdr_c.add_theme_constant_override("separation", 2)
	top.add_child(hdr_c)

	var id_row := HBoxContainer.new(); id_row.alignment = BoxContainer.ALIGNMENT_CENTER; id_row.add_theme_constant_override("separation", 6)
	hdr_c.add_child(id_row)
	_title_lbl = Label.new(); _title_lbl.text = "DJI RC PRO E"; _title_lbl.add_theme_font_size_override("font_size", 11)
	id_row.add_child(_title_lbl)
	_sig_bars = Control.new(); _sig_bars.custom_minimum_size = Vector2(20, 12); _sig_bars.draw.connect(_draw_sig_bars); id_row.add_child(_sig_bars)
	_link_lbl = Label.new(); _link_lbl.text = "O3 ENT"; _link_lbl.add_theme_font_size_override("font_size", 9); _link_lbl.add_theme_color_override("font_color", Color(0.56, 0.66, 0.76))
	id_row.add_child(_link_lbl)
	_usb_pill = PanelContainer.new(); _usb_pill.add_theme_stylebox_override("panel", _sb(Color(0.08, 0.34, 0.16), Color(0.18, 0.80, 0.42), 8, 1, 6, 1))
	_usb_lbl = Label.new(); _usb_lbl.text = "SIM"; _usb_lbl.add_theme_font_size_override("font_size", 8); _usb_lbl.add_theme_color_override("font_color", Color(0.55, 0.96, 0.68))
	_usb_pill.add_child(_usb_lbl); id_row.add_child(_usb_pill)

	var sw_pill := PanelContainer.new()
	sw_pill.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sw_pill.add_theme_stylebox_override("panel", _sb(Color(0.06, 0.08, 0.11, 0.88), Color(0.32, 0.40, 0.50, 0.65), 6, 1, 4, 2))
	var sw_h := HBoxContainer.new(); sw_h.add_theme_constant_override("separation", 3); sw_pill.add_child(sw_h)
	for m_pair in [["dji_rc", "RC"], ["rcpro", "PRO"], ["rcplus", "PLUS"]]:
		var mk: String = m_pair[0]
		var mb := _mk_btn(m_pair[1], "Changer modèle radiocommande : " + m_pair[1], Vector2(36, 17), func(): set_model(mk, active_drone_id, true), 8)
		_model_btns[mk] = mb; sw_h.add_child(mb)
	var sep := Label.new(); sep.text = "|"; sep.add_theme_color_override("font_color", Color(0.4, 0.5, 0.6)); sep.add_theme_font_size_override("font_size", 9); sw_h.add_child(sep)
	for vw_pair in [["dock", "DOCK"], ["frame", "FRAME"]]:
		var vk: String = vw_pair[0]
		var vb_b := _mk_btn(vw_pair[1], "Disposition écran : " + vw_pair[1], Vector2(40, 17), func(): action_triggered.emit("set_rc_mode", vk), 8)
		_view_btns[vk] = vb_b; sw_h.add_child(vb_b)
	var x_btn := _mk_btn("✕", "Masquer la radiocommande (K)", Vector2(20, 17), func(): action_triggered.emit("set_rc_mode", "off"), 8)
	_shoulder_step_btns.append(x_btn)
	sw_h.add_child(x_btn)
	hdr_c.add_child(sw_pill)

	var zw_box := HBoxContainer.new(); zw_box.add_theme_constant_override("separation", 2); zw_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER; top.add_child(zw_box)
	var zb_up := _mk_btn("+", "Zoom avant caméra", Vector2(18, 18), func(): _zoom_wheel_pos += 1.0; _zoom_wheel.queue_redraw(); action_triggered.emit("zoom", "1.32"), 9)
	zb_up.size_flags_vertical = Control.SIZE_SHRINK_CENTER; _shoulder_step_btns.append(zb_up); zw_box.add_child(zb_up)
	_zoom_wheel = _make_knurled_wheel("zoom")
	_zoom_wheel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	zw_box.add_child(_zoom_wheel)
	var zb_dn := _mk_btn("−", "Zoom arrière caméra", Vector2(18, 18), func(): _zoom_wheel_pos -= 1.0; _zoom_wheel.queue_redraw(); action_triggered.emit("zoom", "0.76"), 9)
	zb_dn.size_flags_vertical = Control.SIZE_SHRINK_CENTER; _shoulder_step_btns.append(zb_dn); zw_box.add_child(zb_dn)
	_zm_lbl = Label.new(); _zm_lbl.text = "ZOOM"; _zm_lbl.add_theme_font_size_override("font_size", 8); _zm_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER; zw_box.add_child(_zm_lbl)

	_shot_btn = _mk_btn("    SHOT", "Déclencheur / Photo (F)", Vector2(64, 26), func(): action_triggered.emit("photo", ""), 10)
	_shot_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_shot_ring = Panel.new()
	_shot_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shot_ring.position = Vector2(9, 8)
	_shot_ring.size = Vector2(10, 10)
	_shot_btn.add_child(_shot_ring)
	top.add_child(_shot_btn)

	# --- RC-N1 Phone Clamp Banner (visible only on RC-N1) ---
	_phone_clamp = PanelContainer.new(); _phone_clamp.visible = false
	_phone_clamp.add_theme_stylebox_override("panel", _sb(Color(0.14, 0.17, 0.21), Color(0.38, 0.46, 0.56), 5, 1, 8, 1))
	var pcl := Label.new(); pcl.name = "ClampLbl"; pcl.text = _t("rc_clamp", "TELESCOPIC SMARTPHONE CLAMP (DJI RC-N1 · RC CABLE LINKED)"); pcl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; pcl.add_theme_font_size_override("font_size", 8)
	_phone_clamp.add_child(pcl); rv.add_child(_phone_clamp)

	# --- MAIN BODY: L1-L3 | LEFT WING | CENTER OLED SCREEN + MODE SWITCH + LEDS | RIGHT WING | R1-R3 ---
	var body := HBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 8)
	rv.add_child(body)

	# RC Plus L1 / L2 / L3 column
	_l_bank = VBoxContainer.new(); _l_bank.alignment = BoxContainer.ALIGNMENT_CENTER; _l_bank.add_theme_constant_override("separation", 8)
	_l_bank_btns["L1"] = _mk_btn("L1\nT/O", "L1 (RC Plus) : Décollage / Atterrissage", Vector2(40, 44), func(): action_triggered.emit("takeoff", ""), 9)
	_l_bank_btns["L2"] = _mk_btn("L2\nPAL", "L2 (RC Plus) : Palette Thermique", Vector2(40, 44), func(): action_triggered.emit("c1", ""), 9)
	_l_bank_btns["L3"] = _mk_btn("L3\nGRID", "L3 (RC Plus) : Ouvrir Survey", Vector2(40, 44), func(): action_triggered.emit("survey", ""), 9)
	for k in ["L1", "L2", "L3"]: _l_bank.add_child(_l_bank_btns[k])
	body.add_child(_l_bank)

	# Left Grip Well
	_l_wing_panel = PanelContainer.new(); _l_wing_panel.custom_minimum_size = Vector2(128, 174)
	body.add_child(_l_wing_panel)
	var lw := VBoxContainer.new(); lw.alignment = BoxContainer.ALIGNMENT_CENTER; lw.add_theme_constant_override("separation", 2)
	_l_wing_panel.add_child(lw)
	var lt := HBoxContainer.new(); lt.alignment = BoxContainer.ALIGNMENT_CENTER; lt.add_theme_constant_override("separation", 4); lw.add_child(lt)
	_btn_to = _mk_btn("T/O", "Décollage / Atterrissage (T)", Vector2(46, 17), func(): action_triggered.emit("takeoff", ""), 8)
	lt.add_child(_btn_to)
	_btn_c1 = _mk_btn("C1 · PAL", "Bouton personnalisable C1 : Palette IR", Vector2(58, 17), func(): action_triggered.emit("c1", ""), 8)
	lt.add_child(_btn_c1)
	_stick_l_lbl = Label.new(); _stick_l_lbl.text = "L · YAW / THR"; _stick_l_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _stick_l_lbl.add_theme_font_size_override("font_size", 8); lw.add_child(_stick_l_lbl)
	_stick_l_ctrl = _make_stick_pad("left"); _stick_l_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; lw.add_child(_stick_l_ctrl)
	_l_readout = Label.new(); _l_readout.text = "Y 0.00 · T 0.00"; _l_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _l_readout.add_theme_font_size_override("font_size", 9); lw.add_child(_l_readout)
	var lb := HBoxContainer.new(); lb.alignment = BoxContainer.ALIGNMENT_CENTER; lb.add_theme_constant_override("separation", 10); lw.add_child(lb)
	_rth_btn = _mk_btn("⌂", "Appui long (0.85s) : RTH · Appui court si actif : annuler", Vector2(32, 32), func(): pass, 14)
	_rth_btn.button_down.connect(_begin_rth_press); _rth_btn.button_up.connect(_end_rth_press)
	_pause_btn = _mk_btn("II", "Pause / Freinage d'urgence", Vector2(32, 32), func(): action_triggered.emit("pause", ""), 12)
	lb.add_child(_rth_btn); lb.add_child(_pause_btn)
	_rth_progress = ProgressBar.new(); _rth_progress.custom_minimum_size = Vector2(90, 4); _rth_progress.max_value = 1.0; _rth_progress.show_percentage = false; _rth_progress.visible = false
	lw.add_child(_rth_progress)

	# Center OLED Screen + Flight Mode Sliding Switch + Battery LEDs
	var cw := VBoxContainer.new(); cw.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cw.alignment = BoxContainer.ALIGNMENT_CENTER; cw.add_theme_constant_override("separation", 4)
	body.add_child(cw)

	_oled_frame = PanelContainer.new()
	_oled_frame.custom_minimum_size = Vector2(356, 122)
	_oled_frame.add_theme_stylebox_override("panel", _sb(Color(0.02, 0.04, 0.07), Color(0.18, 0.28, 0.38), 10, 3, 6, 5))
	cw.add_child(_oled_frame)

	var scr_stack := Control.new(); scr_stack.set_anchors_preset(Control.PRESET_FULL_RECT); scr_stack.clip_contents = true
	_oled_frame.add_child(scr_stack)
	_cam_feed = TextureRect.new(); _cam_feed.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cam_feed.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _cam_feed.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_cam_feed.visible = false; scr_stack.add_child(_cam_feed)

	var scr_v := VBoxContainer.new(); scr_v.set_anchors_preset(Control.PRESET_FULL_RECT); scr_v.add_theme_constant_override("separation", 4)
	scr_stack.add_child(scr_v)

	# Screen header row (matching exact screenshot: PILOT 2 | DRONE | MODE | STATE | BATT · VOLT)
	var sh_row := HBoxContainer.new(); sh_row.add_theme_constant_override("separation", 6); sh_row.alignment = BoxContainer.ALIGNMENT_CENTER
	scr_v.add_child(sh_row)
	var app_pc := PanelContainer.new(); app_pc.add_theme_stylebox_override("panel", _sb(Color(0.06, 0.22, 0.36), Color(0.22, 0.72, 0.96, 0.7), 4, 1, 5, 1))
	_scr_app_pill = Label.new(); _scr_app_pill.text = "PILOT 2"; _scr_app_pill.add_theme_font_size_override("font_size", 9); _scr_app_pill.add_theme_color_override("font_color", Color(0.36, 0.84, 1.0)); app_pc.add_child(_scr_app_pill)
	sh_row.add_child(app_pc)
	_scr_drone_lbl = Label.new(); _scr_drone_lbl.text = "MAVIC 3T"; _scr_drone_lbl.add_theme_font_size_override("font_size", 10); sh_row.add_child(_scr_drone_lbl)
	var mode_pc := PanelContainer.new(); mode_pc.add_theme_stylebox_override("panel", _sb(Color(0.06, 0.28, 0.44), Color(0.22, 0.74, 0.97, 0.8), 4, 1, 5, 1))
	_scr_mode_pill = Label.new(); _scr_mode_pill.text = "NORMAL-MODE"; _scr_mode_pill.add_theme_font_size_override("font_size", 9); _scr_mode_pill.add_theme_color_override("font_color", Color(0.55, 0.90, 1.0)); mode_pc.add_child(_scr_mode_pill)
	sh_row.add_child(mode_pc)
	_scr_state_lbl = Label.new(); _scr_state_lbl.text = "GROUNDED"; _scr_state_lbl.add_theme_font_size_override("font_size", 9); _scr_state_lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.90)); sh_row.add_child(_scr_state_lbl)
	_scr_batt_lbl = Label.new(); _scr_batt_lbl.text = "100% · 17.4V"; _scr_batt_lbl.add_theme_font_size_override("font_size", 9); _scr_batt_lbl.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0)); sh_row.add_child(_scr_batt_lbl)

	# 6 crisp telemetry cards (3x2 grid) inside the RC OLED screen!
	var cg := GridContainer.new(); cg.columns = 3; cg.add_theme_constant_override("h_separation", 6); cg.add_theme_constant_override("v_separation", 5)
	cg.size_flags_vertical = Control.SIZE_EXPAND_FILL; scr_v.add_child(cg)
	_card_alt = _make_oled_card(cg, "ALT AGL", "0.0m")
	_card_dist = _make_oled_card(cg, "DIST", "0.0m")
	_card_hspd = _make_oled_card(cg, "H.SPD", "0.0")
	_card_vspd = _make_oled_card(cg, "V.SPD", "0.0")
	_card_gmb = _make_oled_card(cg, "GIMBAL", "-15°")
	_card_zoom = _make_oled_card(cg, "ZOOM", "1.0×")

	_boot_overlay = PanelContainer.new(); _boot_overlay.visible = false; _boot_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boot_overlay.add_theme_stylebox_override("panel", _sb(Color(0.02, 0.04, 0.08, 0.95), Color(0.22, 0.74, 0.97), 6, 1, 6, 6))
	_boot_lbl = Label.new(); _boot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _boot_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; _boot_lbl.add_theme_font_size_override("font_size", 11); _boot_lbl.add_theme_color_override("font_color", Color(0.45, 0.86, 1.0))
	_boot_overlay.add_child(_boot_lbl); scr_stack.add_child(_boot_overlay)

	_oled_glass = TextureRect.new()
	_oled_glass.set_anchors_preset(Control.PRESET_FULL_RECT)
	_oled_glass.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_oled_glass.texture = RcTex.get_oled_glass_tex()
	_oled_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scr_stack.add_child(_oled_glass)

	# Flight mode recessed sliding toggle slot (C | [N] | S | A)
	_fm_lbl = Label.new(); _fm_lbl.text = "FLIGHT MODE"; _fm_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _fm_lbl.add_theme_font_size_override("font_size", 8); cw.add_child(_fm_lbl)
	var slot := PanelContainer.new(); slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.add_theme_stylebox_override("panel", _sb(Color(0.04, 0.05, 0.08), Color(0.26, 0.31, 0.38), 10, 1, 6, 2))
	var sh := HBoxContainer.new(); sh.add_theme_constant_override("separation", 6); slot.add_child(sh)
	for mk in ["cine", "normal", "sport", "atti"]:
		var mkc: String = mk
		var mb := _mk_btn(mk.substr(0, 1).to_upper(), "Mode de vol : " + mk.to_upper(), Vector2(36, 19), func(): action_triggered.emit("mode", mkc), 10)
		_mode_btns[mk] = mb; sh.add_child(mb)
	cw.add_child(slot)

	# 1 Glowing Red Status LED + 4 Glowing Green Capsule Battery LEDs
	var led_row := HBoxContainer.new(); led_row.alignment = BoxContainer.ALIGNMENT_CENTER; led_row.add_theme_constant_override("separation", 8); cw.add_child(led_row)
	_status_led = Panel.new(); _status_led.custom_minimum_size = Vector2(8, 8); _status_led.tooltip_text = _t("rc_tip_led", "System status LED")
	_set_led_style(_status_led, Color(0.95, 0.25, 0.25), 4)
	led_row.add_child(_status_led)
	for li in range(4):
		var bar := Panel.new(); bar.custom_minimum_size = Vector2(19, 5); bar.tooltip_text = _t("rc_tip_batt", "Battery LED #%d") % (li + 1)
		_set_led_style(bar, Color(0.16, 0.90, 0.44), 3)
		_batt_leds.append(bar); led_row.add_child(bar)

	# Right Grip Well
	_r_wing_panel = PanelContainer.new(); _r_wing_panel.custom_minimum_size = Vector2(128, 174)
	body.add_child(_r_wing_panel)
	var rw_v := VBoxContainer.new(); rw_v.alignment = BoxContainer.ALIGNMENT_CENTER; rw_v.add_theme_constant_override("separation", 2)
	_r_wing_panel.add_child(rw_v)
	var rt := HBoxContainer.new(); rt.alignment = BoxContainer.ALIGNMENT_CENTER; rt.add_theme_constant_override("separation", 4); rw_v.add_child(rt)
	_btn_cam = _mk_btn("CAM", "Changer vue caméra (Wide/Zoom/IR)", Vector2(44, 17), func(): action_triggered.emit("cam_cycle", ""), 8)
	rt.add_child(_btn_cam)
	_btn_c2 = _mk_btn("C2 · LRF", "Bouton personnalisable C2 : Télémètre LRF", Vector2(58, 17), func(): action_triggered.emit("c2", ""), 8)
	rt.add_child(_btn_c2)
	_stick_r_lbl = Label.new(); _stick_r_lbl.text = "R · ROLL / PITCH"; _stick_r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _stick_r_lbl.add_theme_font_size_override("font_size", 8); rw_v.add_child(_stick_r_lbl)
	_stick_r_ctrl = _make_stick_pad("right"); _stick_r_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; rw_v.add_child(_stick_r_ctrl)
	_r_readout = Label.new(); _r_readout.text = "R 0.00 · P 0.00"; _r_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _r_readout.add_theme_font_size_override("font_size", 9); rw_v.add_child(_r_readout)
	var rb := HBoxContainer.new(); rb.alignment = BoxContainer.ALIGNMENT_CENTER; rb.add_theme_constant_override("separation", 10); rw_v.add_child(rb)
	_btn_5d = _mk_btn("5D", "Bouton 5D : recentrer nacelle / basculer PiP caméra", Vector2(32, 32), func(): _show_live_pip = not _show_live_pip; _cam_feed.visible = _show_live_pip; action_triggered.emit("ctr_gmb", ""), 10)
	_btn_pwr = _mk_btn("⏻", "Power / séquence d'allumage", Vector2(32, 32), func(): start_boot_sequence(), 13)
	rb.add_child(_btn_5d); rb.add_child(_btn_pwr)

	# RC Plus R1 / R2 / R3 column
	_r_bank = VBoxContainer.new(); _r_bank.alignment = BoxContainer.ALIGNMENT_CENTER; _r_bank.add_theme_constant_override("separation", 8)
	_r_bank_btns["R1"] = _mk_btn("R1\nVIEW", "R1 (RC Plus) : Changer vue FPV/Chase/Orbit", Vector2(40, 44), func(): action_triggered.emit("view_cycle", ""), 9)
	_r_bank_btns["R2"] = _mk_btn("R2\nIR", "R2 (RC Plus) : Basculer Caméra Thermique", Vector2(40, 44), func(): action_triggered.emit("c1", "ir"), 9)
	_r_bank_btns["R3"] = _mk_btn("R3\n+WP", "R3 (RC Plus) : Ajouter un Waypoint", Vector2(40, 44), func(): action_triggered.emit("add_wp", ""), 9)
	for k in ["R1", "R2", "R3"]: _r_bank.add_child(_r_bank_btns[k])
	body.add_child(_r_bank)

	_footer_lbl = Label.new()
	_footer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_lbl.add_theme_font_size_override("font_size", 8)
	_footer_lbl.add_theme_color_override("font_color", Color(0.55, 0.62, 0.70))
	_footer_lbl.text = "ENTERPRISE CONTROLLER · DRAG STICKS TO FLY          MODE 2"
	rv.add_child(_footer_lbl)

	if get_viewport() != null and not DisplayServer.get_name().contains("headless"):
		_rc_vp = SubViewport.new(); _rc_vp.size = Vector2i(200, 112); _rc_vp.msaa_3d = Viewport.MSAA_DISABLED
		_rc_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_rc_cam = Camera3D.new(); _rc_cam.far = 950.0; _rc_vp.add_child(_rc_cam); add_child(_rc_vp)
		_cam_feed.texture = _rc_vp.get_texture()

func _make_oled_card(parent: GridContainer, title: String, val_init: String) -> Label:
	var pc := PanelContainer.new(); pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; pc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.08, 0.13, 0.88), Color(0.20, 0.30, 0.42, 0.55), 5, 1, 4, 2))
	var v := VBoxContainer.new(); v.alignment = BoxContainer.ALIGNMENT_CENTER; v.add_theme_constant_override("separation", 0); pc.add_child(v)
	var tl := Label.new(); tl.text = title; tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; tl.add_theme_font_size_override("font_size", 8); tl.add_theme_color_override("font_color", Color(0.52, 0.66, 0.80)); v.add_child(tl)
	var vl := Label.new(); vl.text = val_init; vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; vl.add_theme_font_size_override("font_size", 13); vl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0)); v.add_child(vl)
	parent.add_child(pc)
	return vl

func _make_knurled_wheel(kind: String) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(44, 18)
	c.tooltip_text = _t("rc_tip_gmb", "Knurled gimbal wheel (left)") if kind == "gimbal" else _t("rc_tip_zm", "Knurled zoom wheel (right)")
	c.clip_contents = true
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
				if kind == "gimbal": _gimbal_wheel_pos += 1.0; action_triggered.emit("gimbal", "5")
				else: _zoom_wheel_pos += 1.0; action_triggered.emit("zoom", "1.12")
				c.queue_redraw()
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if kind == "gimbal": _gimbal_wheel_pos -= 1.0; action_triggered.emit("gimbal", "-5")
				else: _zoom_wheel_pos -= 1.0; action_triggered.emit("zoom", "0.89")
				c.queue_redraw()
	)
	c.draw.connect(func():
		var ox: float = fmod((_gimbal_wheel_pos if kind == "gimbal" else _zoom_wheel_pos) * 5.0, 10.0)
		var wtex := RcTex.get_wheel_tex()
		c.draw_texture_rect(wtex, Rect2(Vector2(ox - 10.0, 0.0), Vector2(c.size.x + 20.0, c.size.y)), false)
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.32, 0.38, 0.44, 0.78), false, 1.0)
	)
	return c

func _draw_sig_bars() -> void:
	var sig := int(_last_hud_info.get("sig", 100))
	for i in range(4):
		var h := 3.0 + float(i) * 2.6
		var on := sig >= (i + 1) * 20
		_sig_bars.draw_rect(Rect2(float(i) * 5.0, 12.0 - h, 3.2, h), Color(0.18, 0.85, 0.44) if on else Color(0.22, 0.28, 0.34))

func _draw_chassis_decor() -> void:
	var w := _root_canvas.size.x
	var show_ant := (active_profile != null and active_profile.has_external_antennas)
	if show_ant:
		var accent := Color(0.22, 0.74, 0.97) if rc_model == "rcplus" else Color(0.98, 0.45, 0.09)
		var atex := RcTex.get_antenna_tex(accent)
		for side in [-1.0, 1.0]:
			var s_f: float = float(side)
			var pivot := Vector2(118.0 if s_f < 0.0 else w - 118.0, 40.0)
			_bg_decor.draw_set_transform(pivot, s_f * 0.20, Vector2.ONE)
			_bg_decor.draw_texture_rect(atex, Rect2(-14.0, -44.0, 28.0, 52.0), false)
		_bg_decor.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _make_stick_pad(side: String) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(82, 82)
	c.tooltip_text = _t("rc_tip_sl", "Left stick") if side == "left" else _t("rc_tip_sr", "Right stick")
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed: drag_side = side; _update_drag(c, side, ev.position)
			elif drag_side == side: drag_side = ""; action_triggered.emit("vstick", side + ":0,0")
		elif ev is InputEventMouseMotion and drag_side == side:
			_update_drag(c, side, ev.position)
	)
	c.draw.connect(func():
		var is_l := (rc_model == "dji_rc")
		var ctr := c.size * 0.5
		var rad := minf(c.size.x, c.size.y) * 0.45
		# Baked photorealistic deep gimbal well with brushed metallic bezel ring
		c.draw_texture_rect(RcTex.get_stick_well_tex(is_l), Rect2(Vector2.ZERO, c.size), false)
		var sv: Vector2 = stick_l if side == "left" else stick_r
		var kp := ctr + Vector2(sv.x, -sv.y) * (rad * 0.54)
		# Soft directional shadow + steel shaft + baked diamond-knurled metallic thumbstick cap
		c.draw_circle(kp + Vector2(3.5, 5.0), 16.0, Color(0, 0, 0, 0.55))
		c.draw_line(ctr, kp, Color(0.58, 0.65, 0.74), 6.0)
		c.draw_texture_rect(RcTex.get_stick_cap_tex(), Rect2(kp - Vector2(18.0, 18.0), Vector2(36.0, 36.0)), false)
	)
	return c

func _update_drag(c: Control, side: String, pos: Vector2) -> void:
	var ctr := c.size * 0.5
	var max_r := minf(c.size.x, c.size.y) * 0.30
	var v := (pos - ctr) / maxf(10.0, max_r)
	if v.length() > 1.0: v = v.normalized()
	action_triggered.emit("vstick", "%s:%.3f,%.3f" % [side, v.x, -v.y])

func _begin_rth_press() -> void:
	if str(_last_hud_info.get("fstate", "")) == "rth":
		action_triggered.emit("rth", ""); return
	_rth_holding = true; _rth_hold_sec = 0.0; _rth_progress.value = 0.0; _rth_progress.visible = true

func _end_rth_press() -> void:
	if _rth_holding and _rth_hold_sec < 0.85 and not bool(active_profile.get("separate_pause_rth")):
		action_triggered.emit("pause", "")
	_rth_holding = false; _rth_hold_sec = 0.0; _rth_progress.visible = false

func _set_rc_view(v: String) -> void:
	rc_view = v
	for k in _view_btns.keys():
		var col := Color(0.08, 0.56, 0.92) if (rc_model != "rcpro") else Color(0.92, 0.42, 0.06)
		_style_hw_btn(_view_btns[k], false, col if k == v else Color(0, 0, 0, 0), 4)
	offset_top = -280.0
	offset_bottom = -6.0
	_fit_to_viewport()

func _t(key: String, fallback: String) -> String:
	var node := get_node_or_null("/root/I18n")
	if node != null and node.has_method("t"):
		return str(node.call("t", key))
	return fallback

func apply_lang() -> void:
	if _gmb_lbl != null: _gmb_lbl.text = _t("rc_gmb", "GIMBAL")
	if _zm_lbl != null: _zm_lbl.text = _t("rc_zm", "ZOOM")
	if _fm_lbl != null: _fm_lbl.text = _t("rc_fm", "FLIGHT MODE")
	if _phone_clamp != null:
		var cl := _phone_clamp.get_node_or_null("ClampLbl") as Label
		if cl != null: cl.text = _t("rc_clamp", "RC-N1")
	if _status_led != null: _status_led.tooltip_text = _t("rc_tip_led", "LED")
	for li in range(_batt_leds.size()):
		_batt_leds[li].tooltip_text = _t("rc_tip_batt", "Battery LED #%d") % (li + 1)
	if _gimbal_wheel != null: _gimbal_wheel.tooltip_text = _t("rc_tip_gmb", "Gimbal")
	if _zoom_wheel != null: _zoom_wheel.tooltip_text = _t("rc_tip_zm", "Zoom")
	if _stick_l_ctrl != null: _stick_l_ctrl.tooltip_text = _t("rc_tip_sl", "Left stick")
	if _stick_r_ctrl != null: _stick_r_ctrl.tooltip_text = _t("rc_tip_sr", "Right stick")
	_last_usb_flag = -1
	set_stick_mode(stick_mode)

func set_stick_mode(m_idx: int) -> void:
	stick_mode = clampi(m_idx, 1, 3)
	if stick_mode == 1: _stick_l_lbl.text = "L · YAW / PITCH"; _stick_r_lbl.text = "R · ROLL / THR"
	elif stick_mode == 3: _stick_l_lbl.text = "L · ROLL / PITCH"; _stick_r_lbl.text = "R · YAW / THR"
	else: _stick_l_lbl.text = "L · YAW / THR"; _stick_r_lbl.text = "R · ROLL / PITCH"
	_footer_lbl.text = "%s          MODE %d" % [_t("rc_footer", "ENTERPRISE CONTROLLER · DRAG STICKS TO FLY"), stick_mode]

func _set_led_style(led: Panel, col: Color, rad: int, lit: bool = true) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(rad)
	if lit:
		sb.border_color = col.lightened(0.42)
		sb.set_border_width_all(1)
		sb.shadow_color = Color(col.r, col.g, col.b, 0.65)
		sb.shadow_size = 5
		sb.shadow_offset = Vector2.ZERO
	led.add_theme_stylebox_override("panel", sb)

func start_boot_sequence() -> void:
	_boot_active = true; _boot_timer = 0.0; _boot_overlay.visible = true
	_boot_lbl.text = _t("rc_boot_start", "POWERING %s (%s)...") % [active_profile.display_name, active_profile.model_code]
	_set_led_style(_status_led, Color(0.95, 0.25, 0.25), 4)

func sync_camera(main_cam: Camera3D, dt: float) -> void:
	if _rc_vp == null or _rc_cam == null or main_cam == null or not visible or not _show_live_pip:
		return
	if _rc_vp.world_3d != main_cam.get_viewport().world_3d:
		_rc_vp.world_3d = main_cam.get_viewport().world_3d
	_rc_cam.global_transform = main_cam.global_transform; _rc_cam.fov = main_cam.fov
	_cam_sync_accum += dt
	if _cam_sync_accum >= 0.065:
		_cam_sync_accum = 0.0
		_rc_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func set_drone_capabilities(did: String, spec: Dictionary) -> void:
	active_drone_id = did
	drone_caps = {
		"has_thermal": bool(spec.get("has_thermal", false)),
		"has_lrf": bool(spec.get("has_lrf", false)),
		"has_rtk": bool(spec.get("has_rtk", false)),
		"has_lidar": bool(spec.get("has_lidar", false)),
	}
	if _r_bank_btns.has("R2"): (_r_bank_btns["R2"] as Button).disabled = not bool(drone_caps["has_thermal"])
	if _btn_c2 != null: _btn_c2.disabled = not bool(drone_caps["has_lrf"])

func set_model(m: String, drone_id_in: String = "", animate: bool = true) -> void:
	var key := "dji_rc" if m == "rc2" else m
	if not _profiles.has(key): key = "rcpro"
	rc_model = key
	if drone_id_in != "": active_drone_id = drone_id_in
	active_profile = _profiles[key]
	if active_profile == null: return

	var is_light := (key == "dji_rc")
	var accent := Color(0.08, 0.56, 0.92) if key in ["dji_rc", "rcplus", "rcn1", "rcpro_fly"] else Color(0.95, 0.45, 0.08)
	var wing_bg := Color(0.68, 0.72, 0.77, 0.52) if is_light else Color(0.05, 0.07, 0.09, 0.62)
	var wing_bd := Color(0.45, 0.50, 0.58, 0.65) if is_light else Color(0.24, 0.30, 0.38, 0.65)

	var target_w := 856.0 if key == "rcplus" else 764.0
	_root_canvas.custom_minimum_size = Vector2(target_w, 294.0)
	_panel.size = Vector2(target_w, 262.0)
	_chassis_shadow.size = Vector2(target_w, 262.0)
	_chassis_tex_rect.size = Vector2(target_w, 262.0)
	_chassis_tex_rect.texture = RcTex.get_chassis_tex(key, int(target_w), 262)
	_l_wing_panel.add_theme_stylebox_override("panel", _sb(wing_bg, wing_bd, 12, 1, 6, 4))
	_r_wing_panel.add_theme_stylebox_override("panel", _sb(wing_bg, wing_bd, 12, 1, 6, 4))

	_title_lbl.text = "DJI RC PRO E" if key == "rcpro" else active_profile.display_name.to_upper()
	_title_lbl.add_theme_color_override("font_color", Color(0.08, 0.11, 0.16) if is_light else (Color(0.98, 0.58, 0.22) if key == "rcpro" else Color(0.28, 0.80, 1.0)))
	_link_lbl.text = "O3+" if is_light else ("O3 ENT · IP54" if key == "rcplus" else "O3 ENT")
	_link_lbl.add_theme_color_override("font_color", Color(0.05, 0.45, 0.24) if is_light else Color(0.58, 0.68, 0.78))
	var cap_col: Color = Color(0.20, 0.24, 0.30) if is_light else Color(0.62, 0.70, 0.78)
	var read_col: Color = Color(0.05, 0.38, 0.72) if is_light else Color(0.28, 0.78, 1.0)
	for lbl_c: Label in [_gmb_lbl, _zm_lbl, _fm_lbl, _stick_l_lbl, _stick_r_lbl, _footer_lbl]:
		if lbl_c != null: lbl_c.add_theme_color_override("font_color", cap_col)
	_l_readout.add_theme_color_override("font_color", read_col)
	_r_readout.add_theme_color_override("font_color", read_col)
	var sr_sb := StyleBoxFlat.new(); sr_sb.bg_color = Color(0, 0, 0, 0)
	sr_sb.border_color = Color(0.10, 0.13, 0.18) if is_light else Color(0.92, 0.96, 1.0)
	sr_sb.set_border_width_all(2); sr_sb.set_corner_radius_all(5)
	_shot_ring.add_theme_stylebox_override("panel", sr_sb)
	_scr_app_pill.text = "DJI FLY" if active_profile.app_style == "fly" else "PILOT 2"

	# Style metallic shoulder & face buttons
	_style_hw_btn(_rec_btn, is_light, Color(0, 0, 0, 0), 12)
	_style_hw_btn(_shot_btn, is_light, Color(0, 0, 0, 0), 12)
	_style_hw_btn(_btn_to, is_light, Color(0, 0, 0, 0), 6)
	_style_hw_btn(_btn_cam, is_light, Color(0, 0, 0, 0), 6)
	_style_hw_btn(_btn_c1, is_light, Color(0, 0, 0, 0), 6)
	_style_hw_btn(_btn_c2, is_light, Color(0, 0, 0, 0), 6)
	_style_hw_btn(_btn_5d, is_light, Color(0, 0, 0, 0), 10)
	_style_hw_btn(_btn_pwr, is_light, Color(0, 0, 0, 0), 16)
	for sb_b: Button in _shoulder_step_btns:
		_style_hw_btn(sb_b, is_light, Color(0, 0, 0, 0), 4)
	_style_hw_btn(_rth_btn, is_light, Color(0.84, 0.44, 0.05) if not is_light else Color(0.95, 0.56, 0.12), 16, Color(0.98, 0.56, 0.12, 0.62))
	_style_hw_btn(_pause_btn, is_light, Color(0, 0, 0, 0), 16)
	_last_led_sig = ""
	_last_mode_key = ""
	_last_usb_flag = -1
	for mk in _model_btns.keys():
		var is_cur: bool = (mk == key) or (mk == "dji_rc" and key in ["rcn1", "rcpro_fly"])
		_style_hw_btn(_model_btns[mk], false, accent if is_cur else Color(0, 0, 0, 0), 4)
	_set_rc_view(rc_view)

	_phone_clamp.visible = bool(active_profile.has_phone_clamp)
	_l_bank.visible = bool(active_profile.has_shoulder_bank_lr)
	_r_bank.visible = bool(active_profile.has_shoulder_bank_lr)
	for bk in _l_bank_btns.keys(): _style_hw_btn(_l_bank_btns[bk], false, Color(0, 0, 0, 0), 7)
	for bk in _r_bank_btns.keys(): _style_hw_btn(_r_bank_btns[bk], false, Color(0, 0, 0, 0), 7)
	_btn_5d.visible = bool(active_profile.has_5d_button)
	_btn_c1.visible = active_profile.rear_custom_buttons.size() > 0
	_btn_c2.visible = active_profile.rear_custom_buttons.size() > 0
	_zoom_wheel.visible = bool(active_profile.has_right_zoom_dial)

	_bg_decor.queue_redraw()
	_fit_to_viewport()
	if animate and is_inside_tree():
		if _tween != null and _tween.is_valid(): _tween.kill()
		_root_canvas.pivot_offset = _root_canvas.size * 0.5
		_root_canvas.modulate.a = 0.25; _root_canvas.scale = Vector2(0.94, 0.94)
		_tween = create_tween(); _tween.set_parallel(true)
		_tween.tween_property(_root_canvas, "modulate:a", 1.0, 0.22)
		_tween.tween_property(_root_canvas, "scale", Vector2.ONE, 0.22)

func _fit_to_viewport() -> void:
	if _root_canvas == null or not is_inside_tree(): return
	var vw := get_viewport_rect().size.x
	if vw < 100.0: return
	# Match ~600x260 px compact DOCK size at 1920x920 (shows FULL body, FLIGHT MODE & LEDs!)
	var target_w := clampf(vw * 0.34, 520.0, 620.0)
	var sc := clampf(target_w / maxf(760.0, _root_canvas.custom_minimum_size.x), 0.56, 0.72)
	_root_canvas.pivot_offset = Vector2(_root_canvas.custom_minimum_size.x * 0.5, _root_canvas.custom_minimum_size.y)
	_root_canvas.scale = Vector2.ONE * sc

func _process(delta: float) -> void:
	if _rth_holding:
		var ps := int(_rth_hold_sec / 0.25)
		_rth_hold_sec += delta
		if int(_rth_hold_sec / 0.25) > ps: action_triggered.emit("beep", "")
		_rth_progress.value = clampf(_rth_hold_sec / 0.85, 0.0, 1.0)
		if _rth_hold_sec >= 0.85:
			_rth_holding = false; _rth_progress.visible = false; action_triggered.emit("rth", "")
	if _boot_active:
		_boot_timer += delta
		if _boot_timer < 0.7: _set_led_style(_status_led, Color(0.95, 0.25, 0.25), 4); _boot_lbl.text = "%s\n%s" % [active_profile.display_name, _t("rc_boot_init", "INITIALIZING...")]
		elif _boot_timer < 1.5: _set_led_style(_status_led, Color(0.98, 0.80, 0.16), 4); _boot_lbl.text = _t("rc_boot_link", "LINKING %s...") % active_drone_id.to_upper()
		elif _boot_timer < 2.1: _set_led_style(_status_led, Color(0.13, 0.82, 0.39), 4); _boot_lbl.text = _t("rc_boot_ok", "%s · CONNECTED") % active_drone_id.to_upper()
		else: _boot_active = false; _boot_overlay.visible = false

func update_state(info: Dictionary, sl: Vector2, sr: Vector2) -> void:
	_last_hud_info = info
	if stick_mode == 1: stick_l = Vector2(sl.x, sr.y); stick_r = Vector2(sr.x, sl.y)
	elif stick_mode == 3: stick_l = sr; stick_r = sl
	else: stick_l = sl; stick_r = sr
	_stick_l_ctrl.queue_redraw(); _stick_r_ctrl.queue_redraw(); _sig_bars.queue_redraw()
	_l_readout.text = "Y %.2f · T %.2f" % [stick_l.x, stick_l.y]
	_r_readout.text = "R %.2f · P %.2f" % [stick_r.x, stick_r.y]

	var usb := bool(info.get("usb", false))
	var usb_i: int = 1 if usb else 0
	if usb_i != _last_usb_flag:
		_last_usb_flag = usb_i
		_usb_lbl.text = _t("rc_usb", "USB LINKED") if usb else _t("rc_sim", "SIM")
		_usb_pill.add_theme_stylebox_override("panel", _sb(Color(0.08, 0.36, 0.16) if usb else Color(0.14, 0.18, 0.24), Color(0.18, 0.80, 0.42) if usb else Color(0.4, 0.48, 0.56), 8, 1, 6, 1))

	_scr_drone_lbl.text = str(info.get("drone", ""))
	var i18n_n := get_node_or_null("/root/I18n")
	var m_sfx := str(i18n_n.call("t", "mode_suffix")) if i18n_n != null else "MODE"
	_scr_mode_pill.text = str(info.get("mode", "")).to_upper() + "-" + m_sfx
	var fst_raw := str(info.get("fstate", ""))
	_scr_state_lbl.text = str(i18n_n.call("state_label", fst_raw)) if i18n_n != null else fst_raw.to_upper()
	var batt := float(info.get("batt", 100.0))
	_scr_batt_lbl.text = "%.0f%% · %.1fV" % [batt, float(info.get("volt", 17.4))]
	_card_alt.text = "%.1fm" % float(info.get("alt", 0.0))
	_card_dist.text = "%.1fm" % float(info.get("dist", 0.0))
	_card_hspd.text = "%.1f" % float(info.get("hspd", 0.0))
	_card_vspd.text = "%.1f" % float(info.get("vspd", 0.0))
	_card_gmb.text = "%d°" % int(round(float(info.get("gmb", -15.0))))
	_card_zoom.text = "%.1f×" % float(info.get("zoom", 1.0))

	var led_sig: String = "%d_%d_%s" % [int(batt > 2.0) + int(batt > 26.0) + int(batt > 50.0) + int(batt > 74.0), int(batt <= 20.0), str(info.get("fstate", ""))]
	if led_sig != _last_led_sig:
		_last_led_sig = led_sig
		for i in range(_batt_leds.size()):
			var is_lit: bool = batt > float(i * 24 + 2)
			if batt <= 20.0 and i == 0:
				_set_led_style(_batt_leds[i], Color(0.95, 0.25, 0.25), 3, true)
			else:
				_set_led_style(_batt_leds[i], Color(0.16, 0.90, 0.44) if is_lit else Color(0.18, 0.22, 0.28), 3, is_lit)
		if not _boot_active:
			_set_led_style(_status_led, Color(0.98, 0.22, 0.22) if (batt <= 20.0 or str(info.get("fstate", "")) == "crashed") else Color(0.95, 0.28, 0.22), 4, true)
	var cur_mode: String = str(info.get("mode", ""))
	if cur_mode != _last_mode_key:
		_last_mode_key = cur_mode
		for mk in _mode_btns.keys():
			var is_m: bool = (mk == cur_mode)
			_style_hw_btn(_mode_btns[mk], false, Color(0.86, 0.89, 0.93) if is_m else Color(0, 0, 0, 0), 8, Color(0.90, 0.95, 1.0, 0.35) if is_m else Color(0, 0, 0, 0))
			if is_m:
				(_mode_btns[mk] as Button).add_theme_color_override("font_color", Color(0.06, 0.09, 0.14))
				(_mode_btns[mk] as Button).add_theme_color_override("font_hover_color", Color(0.06, 0.09, 0.14))

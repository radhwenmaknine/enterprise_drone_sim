class_name RcFrameOverlay
extends Control
## Full-screen sculpted RC FRAME bezel wrapping all 4 edges of the viewport
## Matches user reference screenshot:
##  - Top bar (50px): REC | ▲ [wheel] ▼ GIMBAL | title + O3 + USB LINKED + RC/PRO/PLUS/DOCK/FRAME/× | + [wheel] − ZOOM | SHOT
##  - Left grip (124px): T/O-LAND | C1·PAL | L·YAW/THR | draggable stick gimbal | readout | RTH | PAUSE
##  - Right grip (124px): CAM | C2·LRF | R·ROLL/PITCH | draggable stick gimbal | readout | 5D (CTR GMB) | RC VIEW
##  - Bottom bar (52px): FLIGHT MODE (C/N/S/A) | status LED + 4 capsule battery LEDs | caption + MODE
## Center area is 100% transparent so the live 3D drone camera shows inside a crisp rounded bezel!

signal action_triggered(act: String, arg: String)

const RcTex := preload("res://scripts/rc_textures.gd")

const TOP_H := 50.0
const BOT_H := 52.0
const SIDE_W := 124.0

var model_key := "rcpro" # dji_rc | rcpro | rcplus
var stick_mode := 2
var stick_l := Vector2.ZERO
var stick_r := Vector2.ZERO
var drag_side := ""
var _gmb_wheel_pos := 0.0
var _zm_wheel_pos := 0.0
var _last_info := {}

var _top_bg: Panel
var _bot_bg: Panel
var _left_bg: Panel
var _right_bg: Panel
var _frame_border: Control
var _title_lbl: Label
var _link_lbl: Label
var _usb_pill: PanelContainer
var _usb_lbl: Label
var _sig_bars: Control
var _model_btns := {}
var _mode_btns := {}
var _btn_to_l: Button
var _btn_c1_l: Button
var _btn_cam_r: Button
var _btn_c2_r: Button
var _btn_rth: Button
var _btn_pause: Button
var _btn_5d: Button
var _btn_pwr: Button
var _stick_l_lbl: Label
var _stick_r_lbl: Label
var _l_readout: Label
var _r_readout: Label
var _stick_l_ctrl: Control
var _stick_r_ctrl: Control
var _status_led: Panel
var _batt_leds: Array[Panel] = []
var _footer_l: Label
var _footer_r: Label
var _rec_btn: Button
var _shot_btn: Button
var _gmb_wheel: Control
var _zm_wheel: Control
var _last_mode := ""
var _last_usb := -1
var _last_led_sig := ""

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()

func _sb(bg: Color, bd: Color, rad: int = 6, bw: int = 1, ph: int = 6, pv: int = 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg; s.border_color = bd; s.set_border_width_all(bw); s.set_corner_radius_all(rad)
	s.content_margin_left = ph; s.content_margin_right = ph
	s.content_margin_top = pv; s.content_margin_bottom = pv
	return s

func _hw_btn(txt: String, sz: Vector2, cb: Callable, fsz: int = 9) -> Button:
	var b := Button.new()
	b.text = txt; b.custom_minimum_size = sz; b.add_theme_font_size_override("font_size", fsz)
	b.pressed.connect(cb)
	return b

func _style_btn(b: Button, bg: Color, bd: Color, fg: Color = Color(0.92, 0.96, 1.0), rad: int = 6) -> void:
	b.add_theme_stylebox_override("normal", _sb(bg, bd, rad, 1, 6, 2))
	b.add_theme_stylebox_override("hover", _sb(bg.lightened(0.16), bd.lightened(0.24), rad, 1, 6, 2))
	b.add_theme_stylebox_override("pressed", _sb(bg.darkened(0.18), bd.lightened(0.32), rad, 1, 6, 2))
	b.add_theme_color_override("font_color", fg)

func _build_ui() -> void:
	# 4 sculpted dark perimeter strips (center stays 100% transparent!)
	_top_bg = Panel.new()
	_top_bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_bg.offset_bottom = TOP_H
	add_child(_top_bg)

	_bot_bg = Panel.new()
	_bot_bg.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bot_bg.offset_top = -BOT_H
	add_child(_bot_bg)

	_left_bg = Panel.new()
	_left_bg.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_left_bg.offset_top = TOP_H; _left_bg.offset_bottom = -BOT_H; _left_bg.offset_right = SIDE_W
	add_child(_left_bg)

	_right_bg = Panel.new()
	_right_bg.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_right_bg.offset_top = TOP_H; _right_bg.offset_bottom = -BOT_H; _right_bg.offset_left = -SIDE_W
	add_child(_right_bg)

	# Crisp metallic inner bezel border & angled antennas drawn behind top strip buttons
	_frame_border = Control.new()
	_frame_border.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_border.draw.connect(_draw_bezel_decor)
	add_child(_frame_border)

	# --- TOP BAR ---
	var th := HBoxContainer.new()
	th.set_anchors_preset(Control.PRESET_TOP_WIDE)
	th.offset_left = 10; th.offset_right = -10; th.offset_top = 4; th.offset_bottom = TOP_H - 4
	th.alignment = BoxContainer.ALIGNMENT_CENTER
	th.add_theme_constant_override("separation", 6)
	add_child(th)

	_rec_btn = _hw_btn("● REC", Vector2(56, 26), func(): action_triggered.emit("rec", ""), 9)
	_rec_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(_rec_btn)
	th.add_child(_mk_step_btn("▲", func(): action_triggered.emit("gimbal", "6")))
	_gmb_wheel = _make_knurled_wheel("gimbal")
	_gmb_wheel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(_gmb_wheel)
	th.add_child(_mk_step_btn("▼", func(): action_triggered.emit("gimbal", "-6")))
	var gl := Label.new(); gl.text = "GIMBAL"; gl.add_theme_font_size_override("font_size", 8); gl.add_theme_color_override("font_color", Color(0.68, 0.76, 0.84)); th.add_child(gl)

	var sp1 := Control.new(); sp1.size_flags_horizontal = Control.SIZE_EXPAND_FILL; th.add_child(sp1)

	# Center branding + status + RC/PRO/PLUS/DOCK/FRAME/× pill
	var cv := VBoxContainer.new(); cv.alignment = BoxContainer.ALIGNMENT_CENTER; cv.add_theme_constant_override("separation", 1); th.add_child(cv)
	var ct := HBoxContainer.new(); ct.alignment = BoxContainer.ALIGNMENT_CENTER; ct.add_theme_constant_override("separation", 6); cv.add_child(ct)
	_title_lbl = Label.new(); _title_lbl.text = "RC PRO E"; _title_lbl.add_theme_font_size_override("font_size", 11); ct.add_child(_title_lbl)
	_sig_bars = Control.new(); _sig_bars.custom_minimum_size = Vector2(22, 12); _sig_bars.draw.connect(_draw_sig_bars); ct.add_child(_sig_bars)
	_link_lbl = Label.new(); _link_lbl.text = "O3 ENT"; _link_lbl.add_theme_font_size_override("font_size", 9); _link_lbl.add_theme_color_override("font_color", Color(0.62, 0.72, 0.82)); ct.add_child(_link_lbl)
	_usb_pill = PanelContainer.new(); _usb_pill.add_theme_stylebox_override("panel", _sb(Color(0.10, 0.36, 0.18), Color(0.20, 0.84, 0.44), 8, 1, 6, 1))
	_usb_lbl = Label.new(); _usb_lbl.text = "SIM"; _usb_lbl.add_theme_font_size_override("font_size", 8); _usb_lbl.add_theme_color_override("font_color", Color(0.68, 0.98, 0.76))
	_usb_pill.add_child(_usb_lbl); ct.add_child(_usb_pill)

	var sw_pc := PanelContainer.new(); sw_pc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sw_pc.add_theme_stylebox_override("panel", _sb(Color(0.05, 0.08, 0.12, 0.94), Color(0.32, 0.42, 0.52, 0.65), 6, 1, 4, 1))
	var swh := HBoxContainer.new(); swh.add_theme_constant_override("separation", 3); sw_pc.add_child(swh)
	for mp in [["dji_rc", "RC"], ["rcpro", "PRO"], ["rcplus", "PLUS"]]:
		var mk: String = mp[0]
		var mb := _hw_btn(mp[1], Vector2(30, 17), func(): action_triggered.emit("set_model", mk), 8)
		_model_btns[mk] = mb; swh.add_child(mb)
	var sep := Label.new(); sep.text = "|"; sep.add_theme_font_size_override("font_size", 8); sep.add_theme_color_override("font_color", Color(0.45, 0.55, 0.65)); swh.add_child(sep)
	var bdock := _hw_btn("DOCK", Vector2(38, 17), func(): action_triggered.emit("frame_dock", ""), 8)
	_style_btn(bdock, Color(0.10, 0.14, 0.20), Color(0.35, 0.45, 0.56), Color(0.84, 0.90, 0.96), 4); swh.add_child(bdock)
	var bfrm := _hw_btn("FRAME", Vector2(42, 17), func(): pass, 8)
	_style_btn(bfrm, Color(0.86, 0.44, 0.08), Color(1.0, 0.68, 0.28), Color(1.0, 1.0, 1.0), 4); swh.add_child(bfrm)
	var bx := _hw_btn("×", Vector2(18, 17), func(): action_triggered.emit("frame_close", ""), 9)
	_style_btn(bx, Color(0.14, 0.18, 0.24), Color(0.42, 0.50, 0.60), Color(0.92, 0.96, 1.0), 4); swh.add_child(bx)
	cv.add_child(sw_pc)

	var sp2 := Control.new(); sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL; th.add_child(sp2)

	th.add_child(_mk_step_btn("+", func(): action_triggered.emit("zoom", "1.25")))
	_zm_wheel = _make_knurled_wheel("zoom")
	_zm_wheel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(_zm_wheel)
	th.add_child(_mk_step_btn("−", func(): action_triggered.emit("zoom", "0.80")))
	var zl := Label.new(); zl.text = "ZOOM"; zl.add_theme_font_size_override("font_size", 8); zl.add_theme_color_override("font_color", Color(0.68, 0.76, 0.84)); th.add_child(zl)
	_shot_btn = _hw_btn("● SHOT", Vector2(60, 26), func(): action_triggered.emit("photo", ""), 9)
	_shot_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(_shot_btn)

	# --- LEFT GRIP ---
	var lv := VBoxContainer.new()
	lv.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	lv.offset_left = 8; lv.offset_right = SIDE_W - 8
	lv.offset_top = -125; lv.offset_bottom = 125
	lv.alignment = BoxContainer.ALIGNMENT_CENTER
	lv.add_theme_constant_override("separation", 6)
	add_child(lv)
	var lr1 := HBoxContainer.new(); lr1.alignment = BoxContainer.ALIGNMENT_CENTER; lr1.add_theme_constant_override("separation", 5); lv.add_child(lr1)
	_btn_to_l = _hw_btn("LAND", Vector2(50, 21), func(): action_triggered.emit("takeoff", ""), 8); lr1.add_child(_btn_to_l)
	_btn_c1_l = _hw_btn("C1·PAL", Vector2(50, 21), func(): action_triggered.emit("c1", "pal"), 8); lr1.add_child(_btn_c1_l)
	_stick_l_lbl = Label.new(); _stick_l_lbl.text = "L · YAW / THR"; _stick_l_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _stick_l_lbl.add_theme_font_size_override("font_size", 8); lv.add_child(_stick_l_lbl)
	_stick_l_ctrl = _make_stick_pad("left"); _stick_l_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; lv.add_child(_stick_l_ctrl)
	_l_readout = Label.new(); _l_readout.text = "Y 0.00 · T 0.00"; _l_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _l_readout.add_theme_font_size_override("font_size", 9); lv.add_child(_l_readout)
	var lr2 := HBoxContainer.new(); lr2.alignment = BoxContainer.ALIGNMENT_CENTER; lr2.add_theme_constant_override("separation", 10); lv.add_child(lr2)
	_btn_rth = _hw_btn("⌂", Vector2(36, 36), func(): action_triggered.emit("rth", ""), 16); lr2.add_child(_btn_rth)
	_btn_pause = _hw_btn("II", Vector2(36, 36), func(): action_triggered.emit("pause", ""), 12); lr2.add_child(_btn_pause)
	var lr3 := HBoxContainer.new(); lr3.alignment = BoxContainer.ALIGNMENT_CENTER; lr3.add_theme_constant_override("separation", 24); lv.add_child(lr3)
	for cap in ["RTH", "PAUSE"]:
		var cl := Label.new(); cl.text = cap; cl.add_theme_font_size_override("font_size", 7); cl.add_theme_color_override("font_color", Color(0.60, 0.68, 0.76)); lr3.add_child(cl)

	# --- RIGHT GRIP ---
	var rv := VBoxContainer.new()
	rv.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	rv.offset_left = -SIDE_W + 8; rv.offset_right = -8
	rv.offset_top = -125; rv.offset_bottom = 125
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.add_theme_constant_override("separation", 6)
	add_child(rv)
	var rr1 := HBoxContainer.new(); rr1.alignment = BoxContainer.ALIGNMENT_CENTER; rr1.add_theme_constant_override("separation", 5); rv.add_child(rr1)
	_btn_cam_r = _hw_btn("CAM", Vector2(50, 21), func(): action_triggered.emit("cam_cycle", ""), 8); rr1.add_child(_btn_cam_r)
	_btn_c2_r = _hw_btn("C2·LRF", Vector2(50, 21), func(): action_triggered.emit("c2", "lrf"), 8); rr1.add_child(_btn_c2_r)
	_stick_r_lbl = Label.new(); _stick_r_lbl.text = "R · ROLL / PITCH"; _stick_r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _stick_r_lbl.add_theme_font_size_override("font_size", 8); rv.add_child(_stick_r_lbl)
	_stick_r_ctrl = _make_stick_pad("right"); _stick_r_ctrl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER; rv.add_child(_stick_r_ctrl)
	_r_readout = Label.new(); _r_readout.text = "R 0.00 · P 0.00"; _r_readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _r_readout.add_theme_font_size_override("font_size", 9); rv.add_child(_r_readout)
	var rr2 := HBoxContainer.new(); rr2.alignment = BoxContainer.ALIGNMENT_CENTER; rr2.add_theme_constant_override("separation", 10); rv.add_child(rr2)
	_btn_5d = _hw_btn("5D", Vector2(36, 36), func(): action_triggered.emit("ctr_gmb", ""), 10); rr2.add_child(_btn_5d)
	_btn_pwr = _hw_btn("⏻", Vector2(36, 36), func(): action_triggered.emit("frame_close", ""), 14); rr2.add_child(_btn_pwr)
	var rr3 := HBoxContainer.new(); rr3.alignment = BoxContainer.ALIGNMENT_CENTER; rr3.add_theme_constant_override("separation", 12); rv.add_child(rr3)
	for cap in ["CTR GMB", "RC VIEW"]:
		var cl := Label.new(); cl.text = cap; cl.add_theme_font_size_override("font_size", 7); cl.add_theme_color_override("font_color", Color(0.60, 0.68, 0.76)); rr3.add_child(cl)

	# --- BOTTOM BAR ---
	var bv := VBoxContainer.new()
	bv.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bv.offset_top = -BOT_H + 3; bv.offset_bottom = -3; bv.offset_left = 124; bv.offset_right = -124
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", 3)
	add_child(bv)
	var bh := HBoxContainer.new(); bh.alignment = BoxContainer.ALIGNMENT_CENTER; bh.add_theme_constant_override("separation", 34); bv.add_child(bh)
	var fm_box := VBoxContainer.new(); fm_box.alignment = BoxContainer.ALIGNMENT_CENTER; fm_box.add_theme_constant_override("separation", 1); bh.add_child(fm_box)
	var fm_l := Label.new(); fm_l.text = "FLIGHT MODE"; fm_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; fm_l.add_theme_font_size_override("font_size", 7); fm_l.add_theme_color_override("font_color", Color(0.62, 0.70, 0.80)); fm_box.add_child(fm_l)
	var m_pc := PanelContainer.new(); m_pc.add_theme_stylebox_override("panel", _sb(Color(0.04, 0.06, 0.09, 0.96), Color(0.28, 0.38, 0.48, 0.72), 10, 1, 3, 2))
	var mh := HBoxContainer.new(); mh.add_theme_constant_override("separation", 2); m_pc.add_child(mh)
	for mp in [["cine", "C"], ["normal", "N"], ["sport", "S"], ["atti", "A"]]:
		var mk: String = mp[0]
		var mb := _hw_btn(mp[1], Vector2(28, 17), func(): action_triggered.emit("mode", mk), 9)
		_mode_btns[mk] = mb; mh.add_child(mb)
	fm_box.add_child(m_pc)

	var led_row := HBoxContainer.new(); led_row.alignment = BoxContainer.ALIGNMENT_CENTER; led_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER; led_row.add_theme_constant_override("separation", 8); bh.add_child(led_row)
	_status_led = Panel.new(); _status_led.custom_minimum_size = Vector2(9, 9); _status_led.size_flags_vertical = Control.SIZE_SHRINK_CENTER; led_row.add_child(_status_led)
	for _i in range(4):
		var bp := Panel.new(); bp.custom_minimum_size = Vector2(20, 6); bp.size_flags_vertical = Control.SIZE_SHRINK_CENTER; led_row.add_child(bp); _batt_leds.append(bp)

	var fr := HBoxContainer.new(); fr.alignment = BoxContainer.ALIGNMENT_CENTER; fr.add_theme_constant_override("separation", 24); bv.add_child(fr)
	_footer_l = Label.new(); _footer_l.text = "ENTERPRISE CONTROLLER · DRAG STICKS TO FLY"; _footer_l.add_theme_font_size_override("font_size", 8); _footer_l.add_theme_color_override("font_color", Color(0.56, 0.64, 0.74)); fr.add_child(_footer_l)
	_footer_r = Label.new(); _footer_r.text = "MODE 2"; _footer_r.add_theme_font_size_override("font_size", 8); _footer_r.add_theme_color_override("font_color", Color(0.56, 0.64, 0.74)); fr.add_child(_footer_r)

	set_model("rcpro")

func _mk_step_btn(txt: String, cb: Callable) -> Button:
	var b := _hw_btn(txt, Vector2(20, 20), cb, 9)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_btn(b, Color(0.14, 0.18, 0.24), Color(0.38, 0.48, 0.60), Color(0.92, 0.96, 1.0), 4)
	return b

func _make_knurled_wheel(kind: String) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(46, 18); c.clip_contents = true
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
				if kind == "gimbal": _gmb_wheel_pos += 1.0; action_triggered.emit("gimbal", "5")
				else: _zm_wheel_pos += 1.0; action_triggered.emit("zoom", "1.12")
				c.queue_redraw()
			elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				if kind == "gimbal": _gmb_wheel_pos -= 1.0; action_triggered.emit("gimbal", "-5")
				else: _zm_wheel_pos -= 1.0; action_triggered.emit("zoom", "0.89")
				c.queue_redraw()
	)
	c.draw.connect(func():
		var ox := fmod((_gmb_wheel_pos if kind == "gimbal" else _zm_wheel_pos) * 5.0, 10.0)
		c.draw_texture_rect(RcTex.get_wheel_tex(), Rect2(Vector2(ox - 10.0, 0.0), Vector2(c.size.x + 20.0, c.size.y)), false)
		c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.36, 0.44, 0.54, 0.78), false, 1.0)
	)
	return c

func _make_stick_pad(side: String) -> Control:
	var c := Control.new(); c.custom_minimum_size = Vector2(88, 88)
	c.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed: drag_side = side; _update_drag(c, side, ev.position)
			elif drag_side == side: drag_side = ""; action_triggered.emit("vstick", side + ":0,0")
		elif ev is InputEventMouseMotion and drag_side == side:
			_update_drag(c, side, ev.position)
	)
	c.draw.connect(func():
		var ctr := c.size * 0.5
		var v: Vector2 = stick_l if side == "left" else stick_r
		c.draw_circle(ctr, 42.0, Color(0.08, 0.10, 0.14))
		c.draw_arc(ctr, 41.0, 0, TAU, 36, Color(0.34, 0.42, 0.52, 0.72), 1.5)
		c.draw_circle(ctr, 34.0, Color(0.02, 0.03, 0.05))
		c.draw_arc(ctr, 26.0, 0, TAU, 28, Color(0.24, 0.30, 0.38, 0.50), 1.0)
		var kp := ctr + Vector2(v.x * 22.0, -v.y * 22.0)
		c.draw_circle(kp, 15.0, Color(0.18, 0.22, 0.28))
		c.draw_arc(kp, 15.0, 0, TAU, 24, Color(0.76, 0.82, 0.88, 0.85), 1.6)
		c.draw_circle(kp, 9.0, Color(0.09, 0.11, 0.15))
		c.draw_arc(kp, 9.0, 0, TAU, 20, Color(0.45, 0.52, 0.60, 0.75), 1.0)
	)
	return c

func _update_drag(c: Control, side: String, mp: Vector2) -> void:
	var ctr := c.size * 0.5
	var d := (mp - ctr) / 28.0
	if d.length() > 1.0: d = d.normalized()
	action_triggered.emit("vstick", "%s:%.3f,%.3f" % [side, d.x, -d.y])

func _draw_sig_bars() -> void:
	var sig := int(_last_info.get("sig", 100))
	for i in range(4):
		var h := 3.0 + float(i) * 2.6
		var on := sig >= (i + 1) * 20
		_sig_bars.draw_rect(Rect2(float(i) * 5.0, 12.0 - h, 3.2, h), Color(0.18, 0.88, 0.46) if on else Color(0.22, 0.28, 0.34))

func _draw_bezel_decor() -> void:
	var w := size.x; var h := size.y
	var accent := Color(0.98, 0.56, 0.14) if model_key == "rcpro" else (Color(0.22, 0.78, 1.0) if model_key == "rcplus" else Color(0.42, 0.62, 0.84))
	# Crisp inner screen frame border around live 3D viewport
	_frame_border.draw_rect(Rect2(SIDE_W, TOP_H, w - SIDE_W * 2.0, h - TOP_H - BOT_H), Color(0.05, 0.08, 0.12), false, 3.0)
	_frame_border.draw_rect(Rect2(SIDE_W + 1.0, TOP_H + 1.0, w - SIDE_W * 2.0 - 2.0, h - TOP_H - BOT_H - 2.0), Color(0.32, 0.42, 0.54, 0.58), false, 1.0)
	# Subtle angled external antennas on Pro / Plus
	if model_key in ["rcpro", "rcplus"]:
		var atex := RcTex.get_antenna_tex(accent)
		for side_x in [-1.0, 1.0]:
			var pivot := Vector2(214.0 if side_x < 0.0 else w - 214.0, 46.0)
			_frame_border.draw_set_transform(pivot, side_x * 0.28, Vector2.ONE)
			_frame_border.draw_texture_rect(atex, Rect2(-9.0, -34.0, 18.0, 38.0), false)
		_frame_border.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func set_model(mk: String) -> void:
	model_key = mk
	var is_light := (mk == "dji_rc")
	var bg := Color(0.84, 0.86, 0.89) if is_light else Color(0.11, 0.13, 0.16)
	var bd := Color(0.64, 0.68, 0.74) if is_light else Color(0.24, 0.30, 0.38)
	var accent := Color(0.96, 0.52, 0.12) if mk == "rcpro" else Color(0.12, 0.62, 0.96)
	var fg := Color(0.10, 0.13, 0.18) if is_light else Color(0.92, 0.96, 1.0)
	var bbg := Color(0.76, 0.79, 0.84) if is_light else Color(0.15, 0.18, 0.23)
	for p in [_top_bg, _bot_bg, _left_bg, _right_bg]:
		p.add_theme_stylebox_override("panel", _sb(bg, bd, 0, 1, 0, 0))
	_title_lbl.text = "RC PRO E" if mk == "rcpro" else ("RC PLUS" if mk == "rcplus" else "DJI RC")
	_title_lbl.add_theme_color_override("font_color", Color(0.08, 0.11, 0.16) if is_light else accent)
	_link_lbl.text = "O3+" if is_light else ("O3 ENT · IP54" if mk == "rcplus" else "O3 ENT")
	for l in [_stick_l_lbl, _stick_r_lbl, _l_readout, _r_readout, _footer_l, _footer_r]:
		l.add_theme_color_override("font_color", Color(0.18, 0.22, 0.28) if is_light else Color(0.62, 0.72, 0.82))
	for b in [_btn_to_l, _btn_c1_l, _btn_cam_r, _btn_c2_r, _btn_pause, _btn_5d, _btn_pwr]:
		_style_btn(b, bbg, bd, fg, 6 if b in [_btn_to_l, _btn_c1_l, _btn_cam_r, _btn_c2_r] else 18)
	_btn_c2_r.visible = (mk != "dji_rc") # Mavic 3 has no LRF!
	_style_btn(_btn_rth, Color(0.84, 0.44, 0.06), Color(1.0, 0.72, 0.28), Color.WHITE, 18)
	_style_btn(_rec_btn, Color(0.16, 0.19, 0.24) if not is_light else Color(0.90, 0.92, 0.95), Color(0.96, 0.28, 0.28, 0.75), Color(1.0, 0.42, 0.42), 12)
	_style_btn(_shot_btn, Color(0.16, 0.19, 0.24) if not is_light else Color(0.90, 0.92, 0.95), Color(0.75, 0.82, 0.90, 0.75), fg, 12)
	for k in _model_btns.keys():
		_style_btn(_model_btns[k], accent if k == mk else Color(0.10, 0.14, 0.20), accent if k == mk else Color(0.32, 0.42, 0.54), Color.WHITE, 4)
	_last_mode = ""; _last_led_sig = ""
	if _frame_border != null: _frame_border.queue_redraw()

func set_stick_mode(m_idx: int) -> void:
	stick_mode = clampi(m_idx, 1, 3)
	if stick_mode == 1: _stick_l_lbl.text = "L · YAW / PITCH"; _stick_r_lbl.text = "R · ROLL / THR"
	elif stick_mode == 3: _stick_l_lbl.text = "L · ROLL / PITCH"; _stick_r_lbl.text = "R · YAW / THR"
	else: _stick_l_lbl.text = "L · YAW / THR"; _stick_r_lbl.text = "R · ROLL / PITCH"
	_footer_r.text = "MODE %d" % stick_mode

func update_state(info: Dictionary, sl: Vector2, sr: Vector2) -> void:
	if not visible: return
	_last_info = info
	if stick_mode == 1: stick_l = Vector2(sl.x, sr.y); stick_r = Vector2(sr.x, sl.y)
	elif stick_mode == 3: stick_l = sr; stick_r = sl
	else: stick_l = sl; stick_r = sr
	_stick_l_ctrl.queue_redraw(); _stick_r_ctrl.queue_redraw(); _sig_bars.queue_redraw()
	_l_readout.text = "Y %.2f · T %.2f" % [stick_l.x, stick_l.y]
	_r_readout.text = "R %.2f · P %.2f" % [stick_r.x, stick_r.y]
	_btn_to_l.text = "T/O" if str(info.get("fstate", "")) == "grounded" else "LAND"

	var usb := 1 if bool(info.get("usb", false)) else 0
	if usb != _last_usb:
		_last_usb = usb
		_usb_lbl.text = "USB LINKED" if usb == 1 else "SIM"
		_usb_pill.add_theme_stylebox_override("panel", _sb(Color(0.08, 0.36, 0.18) if usb == 1 else Color(0.14, 0.18, 0.24), Color(0.20, 0.86, 0.44) if usb == 1 else Color(0.42, 0.50, 0.60), 8, 1, 6, 1))

	var cur_mode := str(info.get("mode", "normal"))
	if cur_mode != _last_mode:
		_last_mode = cur_mode
		for mk in _mode_btns.keys():
			_style_btn(_mode_btns[mk], Color(0.88, 0.92, 0.96) if mk == cur_mode else Color(0.08, 0.11, 0.15), Color(0.95, 0.98, 1.0) if mk == cur_mode else Color(0.24, 0.30, 0.38), Color(0.06, 0.08, 0.12) if mk == cur_mode else Color(0.75, 0.82, 0.90), 7)

	var batt := float(info.get("batt", 100.0))
	var sig_l := "%d_%d" % [int(batt > 2) + int(batt > 26) + int(batt > 50) + int(batt > 74), int(batt <= 20)]
	if sig_l != _last_led_sig:
		_last_led_sig = sig_l
		_status_led.add_theme_stylebox_override("panel", _sb(Color(0.98, 0.24, 0.24), Color(1.0, 0.56, 0.56), 5, 1, 0, 0))
		for i in range(_batt_leds.size()):
			var lit := batt > float(i * 24 + 2)
			var col := Color(0.98, 0.24, 0.24) if (batt <= 20.0 and i == 0) else (Color(0.16, 0.90, 0.44) if lit else Color(0.18, 0.22, 0.28))
			_batt_leds[i].add_theme_stylebox_override("panel", _sb(col, col.lightened(0.35) if lit else Color(0.28, 0.34, 0.42), 3, 1, 0, 0))

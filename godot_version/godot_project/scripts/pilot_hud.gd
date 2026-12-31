class_name PilotHud
extends RefCounted
## Sleek DJI Pilot 2 Glass UI Components for Godot 4.3:
## Styling helpers, Scrolling Heading Compass Tape, Curved Obstacle Radar Arcs,
## Live Artificial Horizon (PFD), Thermal Color-Bar Legend & Telemetry Deck Cards.

static func style_box(bg: Color, border: Color, rad: int = 8, bw: int = 1, pad_h: int = 8, pad_v: int = 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(rad)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb

static func make_theme() -> Theme:
	var t := Theme.new()
	t.set_stylebox("panel", "PanelContainer", style_box(Color(0.035, 0.055, 0.09, 0.84), Color(0.32, 0.52, 0.72, 0.34), 8, 1, 8, 5))
	var bn := style_box(Color(0.08, 0.13, 0.20, 0.90), Color(0.36, 0.54, 0.74, 0.36), 5, 1, 7, 3)
	var bh := style_box(Color(0.14, 0.24, 0.36, 0.96), Color(0.22, 0.74, 0.97, 0.90), 5, 1, 7, 3)
	t.set_stylebox("normal", "Button", bn)
	t.set_stylebox("hover", "Button", bh)
	t.set_stylebox("pressed", "Button", bh)
	t.set_color("font_color", "Label", Color(0.92, 0.96, 1.0))
	t.set_color("font_color", "Button", Color(0.90, 0.95, 1.0))
	return t

static func style_btn(b: Button, variant: String = "default", font_sz: int = 10) -> Button:
	b.add_theme_font_size_override("font_size", font_sz)
	match variant:
		"green":
			b.add_theme_stylebox_override("normal", style_box(Color(0.07, 0.38, 0.20, 0.92), Color(0.16, 0.82, 0.42, 0.85), 5, 1, 6, 3))
			b.add_theme_stylebox_override("hover", style_box(Color(0.10, 0.50, 0.26, 0.96), Color(0.32, 0.94, 0.56, 1.0), 5, 1, 6, 3))
		"amber":
			b.add_theme_stylebox_override("normal", style_box(Color(0.45, 0.26, 0.04, 0.92), Color(0.98, 0.65, 0.14, 0.85), 5, 1, 6, 3))
			b.add_theme_stylebox_override("hover", style_box(Color(0.58, 0.34, 0.06, 0.96), Color(1.0, 0.78, 0.28, 1.0), 5, 1, 6, 3))
		"red":
			b.add_theme_stylebox_override("normal", style_box(Color(0.42, 0.08, 0.10, 0.90), Color(0.96, 0.28, 0.28, 0.82), 5, 1, 6, 3))
			b.add_theme_stylebox_override("hover", style_box(Color(0.58, 0.12, 0.14, 0.96), Color(1.0, 0.44, 0.44, 1.0), 5, 1, 6, 3))
		"cyan":
			b.add_theme_stylebox_override("normal", style_box(Color(0.06, 0.20, 0.32, 0.92), Color(0.22, 0.74, 0.97, 0.82), 5, 1, 6, 3))
			b.add_theme_stylebox_override("hover", style_box(Color(0.10, 0.32, 0.48, 0.96), Color(0.46, 0.86, 1.0, 1.0), 5, 1, 6, 3))
		"orange":
			b.add_theme_stylebox_override("normal", style_box(Color(0.76, 0.32, 0.05, 0.96), Color(1.0, 0.64, 0.26, 0.95), 6, 1, 10, 5))
			b.add_theme_stylebox_override("hover", style_box(Color(0.92, 0.42, 0.08, 1.0), Color(1.0, 0.78, 0.42, 1.0), 6, 1, 10, 5))
	return b

static func make_pill(txt: String, bg: Color, fg: Color, border: Color, font_sz: int = 10) -> Dictionary:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", style_box(bg, border, 6, 1, 6, 2))
	var lbl := Label.new()
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", fg)
	pc.add_child(lbl)
	return {"panel": pc, "label": lbl}

static func make_section_hdr(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 9)
	l.add_theme_color_override("font_color", Color(0.50, 0.68, 0.86))
	return l

static func make_telem_card(title: String, val_init: String, min_w: float = 82.0) -> Dictionary:
	var pc := PanelContainer.new()
	pc.custom_minimum_size = Vector2(min_w, 46)
	pc.add_theme_stylebox_override("panel", style_box(Color(0.04, 0.07, 0.12, 0.86), Color(0.28, 0.48, 0.68, 0.38), 6, 1, 7, 3))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	pc.add_child(vb)
	var tl := Label.new()
	tl.text = title
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl.add_theme_font_size_override("font_size", 8)
	tl.add_theme_color_override("font_color", Color(0.56, 0.72, 0.88))
	vb.add_child(tl)
	var vl := Label.new()
	vl.text = val_init
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vl.add_theme_font_size_override("font_size", 13)
	vl.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	vb.add_child(vl)
	return {"panel": pc, "val": vl}

static func draw_compass(ctrl: Control, hdg_deg: float) -> void:
	var w := ctrl.size.x
	var h := ctrl.size.y
	ctrl.draw_rect(Rect2(Vector2.ZERO, ctrl.size), Color(0.02, 0.04, 0.08, 0.78))
	ctrl.draw_rect(Rect2(Vector2.ZERO, ctrl.size), Color(0.28, 0.46, 0.66, 0.45), false, 1.0)
	var font := ThemeDB.fallback_font
	var ppd := 2.0 # pixels per degree
	var center_x := w * 0.5
	var start_d := int(floor((hdg_deg - center_x / ppd) / 15.0)) * 15
	var end_d := int(ceil((hdg_deg + center_x / ppd) / 15.0)) * 15
	for d in range(start_d, end_d + 15, 15):
		var dx := center_x + (float(d) - hdg_deg) * ppd
		if dx < 6.0 or dx > w - 6.0: continue
		var nd := ((d % 360) + 360) % 360
		var is_major := (nd % 45 == 0)
		ctrl.draw_line(Vector2(dx, h - (9.0 if is_major else 5.0)), Vector2(dx, h - 1.0), Color(0.65, 0.80, 0.95, 0.75), 1.2 if is_major else 1.0)
		if nd % 30 == 0:
			var txt := "N" if nd == 0 else ("E" if nd == 90 else ("S" if nd == 180 else ("W" if nd == 270 else "%03d" % nd)))
			var col := Color(0.22, 0.74, 0.97) if nd in [0, 90, 180, 270] else Color(0.82, 0.90, 0.98)
			ctrl.draw_string(font, Vector2(dx - 8.0, 12.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, col)
	# Center heading caret ▼
	var caret := PackedVector2Array([Vector2(center_x - 5.0, 0.0), Vector2(center_x + 5.0, 0.0), Vector2(center_x, 6.0)])
	ctrl.draw_colored_polygon(caret, Color(0.98, 0.56, 0.16))

static func draw_obs_arcs(ctrl: Control, obs: Dictionary) -> void:
	var w := ctrl.size.x
	var h := ctrl.size.y
	var font := ThemeDB.fallback_font
	var badges := [
		{"k": "f", "lbl": "F", "pos": Vector2(w * 0.5 - 19.0, 4.0)},
		{"k": "b", "lbl": "B", "pos": Vector2(w * 0.5 - 19.0, h - 22.0)},
		{"k": "l", "lbl": "L", "pos": Vector2(6.0, h * 0.5 - 9.0)},
		{"k": "r", "lbl": "R", "pos": Vector2(w - 44.0, h * 0.5 - 9.0)},
	]
	for b in badges:
		var dist: float = float(obs.get(b["k"], 99.0))
		var bp: Vector2 = b["pos"]
		var is_warn := dist < 9.5
		var is_crit := dist < 4.5
		var bg := Color(0.45, 0.08, 0.10, 0.88) if is_crit else (Color(0.42, 0.24, 0.04, 0.85) if is_warn else Color(0.08, 0.12, 0.18, 0.68))
		var fg := Color(1.0, 0.45, 0.45) if is_crit else (Color(1.0, 0.78, 0.28) if is_warn else Color(0.84, 0.90, 0.96, 0.88))
		var bd := Color(0.96, 0.28, 0.28, 0.85) if is_crit else (Color(0.98, 0.65, 0.14, 0.80) if is_warn else Color(0.42, 0.56, 0.72, 0.35))
		var txt := "%s%.0f" % [b["lbl"], dist] if dist < 24.0 else ("%s--" % b["lbl"])
		ctrl.draw_rect(Rect2(bp, Vector2(38.0, 17.0)), bg)
		ctrl.draw_rect(Rect2(bp, Vector2(38.0, 17.0)), bd, false, 1.0)
		ctrl.draw_string(font, bp + Vector2(9.0, 12.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, fg)

static func draw_horizon(ctrl: Control, pitch_rad: float, roll_rad: float) -> void:
	var c := ctrl.size * 0.5
	var rad := minf(c.x, c.y) - 3.0
	ctrl.draw_circle(c, rad, Color(0.08, 0.20, 0.34, 0.92))
	# Ground half tilted by roll & shifted by pitch
	var py := clampf(pitch_rad * 42.0, -rad * 0.6, rad * 0.6)
	var right := Vector2(cos(-roll_rad), sin(-roll_rad))
	var down := Vector2(-right.y, right.x)
	var g0 := c + down * py - right * (rad * 0.92)
	var g1 := c + down * py + right * (rad * 0.92)
	var poly := PackedVector2Array([g0, g1, g1 + down * rad * 0.7, g0 + down * rad * 0.7])
	ctrl.draw_colored_polygon(poly, Color(0.32, 0.24, 0.16, 0.82))
	ctrl.draw_line(g0, g1, Color(0.95, 0.98, 1.0, 0.90), 1.6)
	# Pitch ladder ticks
	for deg in [-15, 15]:
		var off_y := -float(deg) * 0.72
		var p_mid := c + down * (py + off_y)
		ctrl.draw_line(p_mid - right * 12.0, p_mid + right * 12.0, Color(0.85, 0.92, 1.0, 0.65), 1.0)
	# Fixed yellow aircraft reference symbol
	ctrl.draw_line(c + Vector2(-20, 0), c + Vector2(-6, 0), Color(0.98, 0.78, 0.12), 2.2)
	ctrl.draw_line(c + Vector2(6, 0), c + Vector2(20, 0), Color(0.98, 0.78, 0.12), 2.2)
	ctrl.draw_circle(c, 2.2, Color(0.98, 0.78, 0.12))
	ctrl.draw_arc(c, rad, 0.0, TAU, 32, Color(0.28, 0.56, 0.82, 0.80), 2.0)

static func draw_thermal_bar(ctrl: Control, palette: String) -> void:
	var w := ctrl.size.x
	var h := ctrl.size.y
	var dd := ctrl.get_node_or_null("/root/DroneData") if ctrl != null and ctrl.is_inside_tree() else null
	var steps := 32
	for i in range(steps):
		var frac := 1.0 - float(i) / float(steps - 1)
		var temp := frac * 120.0
		var col: Color = dd.thermal_color(temp, palette) if dd != null else Color(frac, frac, frac)
		var y0 := float(i) / float(steps) * h
		ctrl.draw_rect(Rect2(0.0, y0, w, h / float(steps) + 1.0), col)
	ctrl.draw_rect(Rect2(0, 0, w, h), Color(0.85, 0.92, 1.0, 0.5), false, 1.0)

static func draw_blackbox_chart(ctrl: Control, flog: Array, bb_title: String = "BLACK-BOX  |  ", bb_alert: String = "ALERT", bb_empty: String = "Fly a mission to display telemetry curves") -> void:
	var w := ctrl.size.x
	var h := ctrl.size.y
	var font := ThemeDB.fallback_font
	ctrl.draw_rect(Rect2(Vector2.ZERO, ctrl.size), Color(0.025, 0.045, 0.08, 0.96))
	ctrl.draw_rect(Rect2(Vector2.ZERO, ctrl.size), Color(0.24, 0.38, 0.54, 0.55), false, 1.0)
	# Subtle horizontal reference grid
	for gi in range(1, 4):
		var gy: float = 24.0 + (h - 36.0) * (float(gi) / 4.0)
		ctrl.draw_line(Vector2(8, gy), Vector2(w - 8, gy), Color(0.28, 0.40, 0.54, 0.22), 1.0)
	ctrl.draw_string(font, Vector2(8, 15), bb_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.88, 0.94, 1.0))
	ctrl.draw_string(font, Vector2(96, 15), "ALT (m)", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.22, 0.78, 1.0))
	ctrl.draw_string(font, Vector2(150, 15), "SPD (m/s)", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.22, 0.88, 0.48))
	ctrl.draw_string(font, Vector2(212, 15), "BATT (%)", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.74, 0.22))
	ctrl.draw_string(font, Vector2(270, 15), bb_alert, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.96, 0.28, 0.28))
	if flog.size() < 2:
		ctrl.draw_string(font, Vector2(w * 0.5 - 92, h * 0.56), bb_empty, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.66, 0.78))
		return
	var max_alt := 30.0
	var max_spd := 12.0
	for s in flog:
		max_alt = maxf(max_alt, float(s.get("alt", 0.0)))
		max_spd = maxf(max_spd, float(s.get("hspd", 0.0)))
	var y_top := 24.0
	var y_bot := h - 12.0
	var span_y := y_bot - y_top
	var p_alt := Vector2.ZERO
	var p_spd := Vector2.ZERO
	var p_bat := Vector2.ZERO
	var denom := float(maxi(1, flog.size() - 1))
	for i in range(flog.size()):
		var s: Dictionary = flog[i]
		var px: float = 8.0 + (float(i) / denom) * (w - 16.0)
		var pt_a := Vector2(px, y_bot - clampf(float(s.get("alt", 0.0)) / max_alt, 0.0, 1.0) * span_y)
		var pt_s := Vector2(px, y_bot - clampf(float(s.get("hspd", 0.0)) / max_spd, 0.0, 1.0) * span_y)
		var pt_b := Vector2(px, y_bot - clampf(float(s.get("batt", 100.0)) / 100.0, 0.0, 1.0) * span_y)
		if i > 0:
			ctrl.draw_line(p_alt, pt_a, Color(0.22, 0.78, 1.0), 2.0)
			ctrl.draw_line(p_spd, pt_s, Color(0.22, 0.88, 0.48), 1.6)
			ctrl.draw_line(p_bat, pt_b, Color(0.98, 0.74, 0.22), 1.4)
		if str(s.get("err", "")) != "":
			ctrl.draw_line(Vector2(px, y_top), Vector2(px, y_bot), Color(0.96, 0.28, 0.28, 0.85), 2.0)
		p_alt = pt_a; p_spd = pt_s; p_bat = pt_b

static func draw_fpv_overlay(ctrl: Control, pitch_rad: float, roll_rad: float, home_rel_deg: float, home_dist_m: float, rem_text: String, nfz_dist_m: float, is_fpv: bool, home_lbl: String = "HOME", est_lbl: String = "EST", nfz_lbl: String = "⚠ NFZ PROXIMITY:") -> void:
	var c := ctrl.size * 0.5
	var font := ThemeDB.fallback_font
	if is_fpv:
		# Subtle enterprise pitch ladder ticks centered around reticle
		var right := Vector2(cos(-roll_rad), sin(-roll_rad))
		var down := Vector2(-right.y, right.x)
		var py := clampf(pitch_rad * 120.0, -90.0, 90.0)
		var hl_col := Color(0.85, 0.96, 1.0, 0.34)
		ctrl.draw_line(c + down * py - right * 110.0, c + down * py - right * 48.0, hl_col, 1.2)
		ctrl.draw_line(c + down * py + right * 48.0, c + down * py + right * 110.0, hl_col, 1.2)
		for deg in [-10, 10]:
			var tp := c + down * (py - float(deg) * 2.4)
			ctrl.draw_line(tp - right * 40.0, tp - right * 20.0, hl_col, 1.0)
			ctrl.draw_line(tp + right * 20.0, tp + right * 40.0, hl_col, 1.0)
	# Compact Home Bearing indicator pill + Remaining Flight Time (top-left below bar)
	if home_dist_m > 3.0:
		var ang_r := deg_to_rad(home_rel_deg - 90.0)
		var hc := Vector2(68.0, 86.0)
		ctrl.draw_rect(Rect2(12.0, 56.0, 126.0, 26.0), Color(0.03, 0.06, 0.10, 0.78))
		ctrl.draw_rect(Rect2(12.0, 56.0, 126.0, 26.0), Color(0.22, 0.74, 0.97, 0.50), false, 1.0)
		var d_v := Vector2(cos(ang_r), sin(ang_r))
		var n_v := Vector2(-d_v.y, d_v.x)
		var arrow_c := Vector2(28.0, 69.0)
		var tri := PackedVector2Array([arrow_c + d_v * 7.0, arrow_c - d_v * 5.0 + n_v * 4.5, arrow_c - d_v * 5.0 - n_v * 4.5])
		ctrl.draw_colored_polygon(tri, Color(0.98, 0.80, 0.16))
		ctrl.draw_string(font, Vector2(42.0, 73.0), "%s %.0fm" % [home_lbl, home_dist_m], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.98, 1.0))
		var _unused := hc
	# Remaining Flight Time pill right beside Home badge
	ctrl.draw_rect(Rect2(144.0, 56.0, 92.0, 26.0), Color(0.03, 0.06, 0.10, 0.78))
	ctrl.draw_rect(Rect2(144.0, 56.0, 92.0, 26.0), Color(0.18, 0.82, 0.44, 0.50), false, 1.0)
	ctrl.draw_string(font, Vector2(152.0, 73.0), "%s %s" % [est_lbl, rem_text], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.96, 0.68))
	# NFZ proximity warning badge when < 28m from restricted airspace
	if nfz_dist_m < 28.0:
		ctrl.draw_rect(Rect2(c.x - 110.0, 104.0, 220.0, 22.0), Color(0.55, 0.08, 0.08, 0.88))
		ctrl.draw_string(font, Vector2(c.x - 98.0, 119.0), "%s %.0fm" % [nfz_lbl, nfz_dist_m], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.86, 0.86))

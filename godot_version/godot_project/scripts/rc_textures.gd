class_name RcTextures
extends RefCounted
## High-craft procedural 2D photorealistic textures matching the web edition's CSS DJI RC hardware:
## Brushed metallic chassis, ribbed rubber grips, corner bumpers, Torx screws, speaker dot grilles,
## knuckle-hinged paddle antennas, deep recessed gimbal wells, diamond-knurled thumbstick caps & OLED glass sheen.

static var _cache: Dictionary = {}

static func _hash(x: int, y: int) -> float:
	var v: float = sin(float(x) * 127.1 + float(y) * 311.7) * 43758.5453123
	return v - floorf(v)

static func _rounded_sdf(px: float, py: float, hw: float, hh: float, r: float) -> float:
	var dx: float = maxf(absf(px) - (hw - r), 0.0)
	var dy: float = maxf(absf(py) - (hh - r), 0.0)
	return sqrt(dx * dx + dy * dy) - r

static func _mix3(c0: Color, c1: Color, c2: Color, t: float) -> Color:
	if t < 0.46:
		return c0.lerp(c1, t / 0.46)
	return c1.lerp(c2, clampf((t - 0.46) / 0.54, 0.0, 1.0))

static func _set_px(buf: PackedByteArray, idx: int, r: float, g: float, b: float, a: float) -> void:
	buf[idx] = clampi(int(r * 255.0 + 0.5), 0, 255)
	buf[idx + 1] = clampi(int(g * 255.0 + 0.5), 0, 255)
	buf[idx + 2] = clampi(int(b * 255.0 + 0.5), 0, 255)
	buf[idx + 3] = clampi(int(a * 255.0 + 0.5), 0, 255)

static func get_chassis_tex(model_key: String, w: int = 780, h: int = 262) -> ImageTexture:
	var ck: String = "chassis_%s_%d_%d" % [model_key, w, h]
	if _cache.has(ck):
		return _cache[ck] as ImageTexture
	var is_light: bool = (model_key == "dji_rc")
	var is_plus: bool = (model_key == "rcplus")
	# Exact hex colors from web styles.css
	var c_top: Color = Color(0.843, 0.863, 0.886) if is_light else (Color(0.137, 0.157, 0.188) if is_plus else Color(0.184, 0.208, 0.247))
	var c_mid: Color = Color(0.737, 0.765, 0.800) if is_light else (Color(0.086, 0.102, 0.125) if is_plus else Color(0.118, 0.137, 0.165))
	var c_bot: Color = Color(0.600, 0.631, 0.675) if is_light else (Color(0.043, 0.055, 0.071) if is_plus else Color(0.067, 0.078, 0.098))
	var edge_c: Color = Color(1.0, 1.0, 1.0, 0.78) if is_light else (Color(0.220, 0.741, 0.973, 0.42) if is_plus else Color(0.80, 0.88, 0.98, 0.22))
	var grip_a: Color = Color(0.32, 0.35, 0.39) if is_light else Color(0.09, 0.105, 0.125)
	var grip_b: Color = Color(0.17, 0.19, 0.22) if is_light else Color(0.035, 0.042, 0.055)
	var bumper_c: Color = Color(0.494, 0.529, 0.580) if is_light else (Color(0.028, 0.034, 0.046) if is_plus else Color(0.058, 0.068, 0.084))
	var screw_pos: Array[Vector2] = [
		Vector2(14.0, 14.0),
		Vector2(float(w) - 14.0, 14.0),
		Vector2(14.0, float(h) - 14.0),
		Vector2(float(w) - 14.0, float(h) - 14.0),
	]
	var sg_xs: Array[int] = [184, w - 244]
	var tick_xs: Array[int] = [28, w - 100]

	var buf := PackedByteArray()
	buf.resize(w * h * 4)
	var hw: float = float(w) * 0.5
	var hh: float = float(h) * 0.5
	var corner_r: float = 22.0
	var idx: int = 0
	for y in range(h):
		var fy: float = float(y) / float(maxi(1, h - 1))
		var base_col: Color = _mix3(c_top, c_mid, c_bot, fy)
		var ey: float = fy / 0.36
		var ey2: float = ey * ey
		for x in range(w):
			var d: float = _rounded_sdf(float(x) + 0.5 - hw, float(y) + 0.5 - hh, hw - 1.5, hh - 1.5, corner_r)
			if d > 1.0:
				buf[idx] = 0; buf[idx + 1] = 0; buf[idx + 2] = 0; buf[idx + 3] = 0
				idx += 4
				continue
			var alpha: float = clampf(1.0 - maxf(0.0, d), 0.0, 1.0)
			# Subtle horizontal brushed-aluminum micro grain
			var br: float = (_hash(int(x / 3), y) - 0.5) * (0.016 if is_light else 0.013)
			var r: float = clampf(base_col.r + br, 0.0, 1.0)
			var g: float = clampf(base_col.g + br, 0.0, 1.0)
			var b: float = clampf(base_col.b + br, 0.0, 1.0)
			# Top elliptical specular dome sheen
			var ex: float = (float(x) / float(w) - 0.5) / 0.44
			var sheen: float = maxf(0.0, 1.0 - (ex * ex + ey2)) * (0.15 if is_light else 0.11)
			r += (1.0 - r) * sheen
			g += (1.0 - g) * sheen
			b += (1.0 - b) * sheen
			# Molded subtle bevel shadow near left/right interior face edges
			if x >= 12 and x < 20:
				var ef: float = (1.0 - float(x - 12) / 8.0) * (0.12 if is_light else 0.22)
				r *= (1.0 - ef); g *= (1.0 - ef); b *= (1.0 - ef)
			elif x >= w - 20 and x < w - 12:
				var ef2: float = (float(x - (w - 20)) / 8.0) * (0.12 if is_light else 0.22)
				r *= (1.0 - ef2); g *= (1.0 - ef2); b *= (1.0 - ef2)
			# Ribbed ergonomic side rubber handgrips (12px wide)
			if (x < 12 or x >= w - 12) and y > 22 and y < h - 18:
				var gx: float = float(x) / 12.0 if x < 12 else float(w - 1 - x) / 12.0
				var gcol: Color = grip_b.lerp(grip_a, sin(gx * PI))
				if (y % 4) == 0:
					gcol = gcol.lightened(0.08)
				r = gcol.r; g = gcol.g; b = gcol.b
			# Rugged elastomer corner bumpers (RC Plus & RC Pro E)
			if not is_light:
				var in_corner: bool = ((x < 24 and y < 24) or (x >= w - 24 and y < 24) or (x < 24 and y >= h - 24) or (x >= w - 24 and y >= h - 24))
				if in_corner:
					var bm: float = 0.88 if is_plus else 0.50
					r = lerpf(r, bumper_c.r, bm)
					g = lerpf(g, bumper_c.g, bm)
					b = lerpf(b, bumper_c.b, bm)
			# Inner recessed bezel perimeter line, top chrome lip & bottom drop-shadow groove
			if d > -1.5:
				r = lerpf(r, edge_c.r, edge_c.a)
				g = lerpf(g, edge_c.g, edge_c.a)
				b = lerpf(b, edge_c.b, edge_c.a)
			elif y <= 4 and x > 22 and x < w - 22:
				var hl: float = 0.58 if is_light else 0.26
				r += (1.0 - r) * hl; g += (1.0 - g) * hl; b += (1.0 - b) * hl
			elif y >= h - 10:
				var dk: float = (float(y - (h - 10)) / 10.0) * 0.45
				r *= (1.0 - dk); g *= (1.0 - dk); b *= (1.0 - dk)
			# Subtle horizontal engraved trim groove framing top bar & footer bar
			if (y == 40 or y == h - 22) and x > 18 and x < w - 18:
				r *= 0.80; g *= 0.80; b *= 0.80
			elif (y == 41 or y == h - 21) and x > 18 and x < w - 18:
				var hl2: float = 0.24 if is_light else 0.08
				r += (1.0 - r) * hl2; g += (1.0 - g) * hl2; b += (1.0 - b) * hl2
			# Machined Torx / Hex bezel screws (4 corners, dark models)
			if not is_light:
				for sp: Vector2 in screw_pos:
					var dx_s: float = float(x) - sp.x
					var dy_s: float = float(y) - sp.y
					var sd: float = sqrt(dx_s * dx_s + dy_s * dy_s)
					if sd < 4.4:
						var s_grad: float = clampf(1.0 - Vector2(dx_s + 1.3, dy_s + 1.3).length() / 4.4, 0.0, 1.0)
						var sr_c: Color = Color(0.11, 0.14, 0.18).lerp(Color(0.58, 0.65, 0.74), s_grad)
						if sd < 1.9:
							sr_c = Color(0.03, 0.04, 0.06)
						r = sr_c.r; g = sr_c.g; b = sr_c.b
			# Recessed speaker dot grille matrices (2 rows × 8 dots, flanking FLIGHT MODE slot)
			if y >= h - 56 and y < h - 42:
				for sg_x: int in sg_xs:
					if x >= sg_x and x < sg_x + 56:
						var lx: int = (x - sg_x) % 7
						var ly: int = (y - (h - 56)) % 7
						var ddx: float = float(lx) - 3.0
						var ddy: float = float(ly) - 3.0
						var dot_d: float = sqrt(ddx * ddx + ddy * ddy)
						if dot_d < 1.85:
							var dc: Color = Color(0.03, 0.04, 0.06) if not is_light else Color(0.16, 0.19, 0.23)
							var da: float = clampf(1.85 - dot_d, 0.0, 1.0)
							r = lerpf(r, dc.r, da); g = lerpf(g, dc.g, da); b = lerpf(b, dc.b, da)
			# Bottom horizontal molded grip tick marks (matching screenshots)
			if y >= h - 16 and y < h - 10:
				for tx0: int in tick_xs:
					if x >= tx0 and x < tx0 + 72 and ((x - tx0) % 6) < 3:
						var tc: Color = Color(0.04, 0.05, 0.07) if not is_light else Color(0.22, 0.25, 0.29)
						r = tc.r; g = tc.g; b = tc.b
			_set_px(buf, idx, r, g, b, alpha)
			idx += 4
	var img: Image = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, buf)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[ck] = tex
	return tex

static func get_antenna_tex(accent: Color) -> ImageTexture:
	var ck: String = "ant_" + accent.to_html()
	if _cache.has(ck):
		return _cache[ck] as ImageTexture
	var w: int = 28
	var h: int = 50
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var col: Color = Color(0.0, 0.0, 0.0, 0.0)
			if y < 35 and x >= 4 and x < 24:
				# Tapered paddle blade with cylindrical metallic shading
				var fx: float = float(x - 4) / 20.0
				var shade: float = sin(fx * PI) * 0.88
				col = Color(0.04, 0.05, 0.07).lerp(Color(0.26, 0.30, 0.36), shade)
				if x == 4 or x == 23:
					col = col.lightened(0.16)
				if y == 0 and (x < 6 or x > 21):
					col.a = 0.0
				elif y >= 3 and y <= 6 and x >= 7 and x < 21:
					col = accent.lerp(Color.WHITE, 0.12 if y == 4 else 0.0)
				elif (x == 7 or x == 20) and y >= 10 and y <= 28:
					col = col.darkened(0.45)
			elif y >= 35 and y < 43 and x >= 6 and x < 22:
				# Machined silver knuckle hinge
				var fx2: float = float(x - 6) / 16.0
				col = Color(0.10, 0.12, 0.16).lerp(Color(0.72, 0.78, 0.86), sin(fx2 * PI))
			elif y >= 43 and x >= 3 and x < 25:
				col = Color(0.04, 0.05, 0.07)
			img.set_pixel(x, y, col)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[ck] = tex
	return tex

static func get_stick_well_tex(is_light: bool) -> ImageTexture:
	var ck: String = "well_" + str(is_light)
	if _cache.has(ck):
		return _cache[ck] as ImageTexture
	var sz: int = 112
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var ctr: Vector2 = Vector2(float(sz) * 0.5, float(sz) * 0.5)
	var max_r: float = float(sz) * 0.48
	for y in range(sz):
		for x in range(sz):
			var dx: float = float(x) - ctr.x
			var dy: float = float(y) - ctr.y
			var d: float = sqrt(dx * dx + dy * dy)
			if d > max_r + 1.0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			var alpha: float = clampf(max_r + 1.0 - d, 0.0, 1.0)
			var t: float = clampf(d / max_r, 0.0, 1.0)
			# Deep dark recessed gimbal bowl
			var col: Color = Color(0.008, 0.012, 0.020).lerp(Color(0.095, 0.115, 0.145), t * t)
			# Top-left inner drop shadow inside well
			var ang_sh: float = clampf(1.0 - Vector2(dx + 8.0, dy + 8.0).length() / (max_r * 1.15), 0.0, 1.0)
			col = col.darkened(ang_sh * 0.45)
			# Outer brushed metallic bezel ring
			if t > 0.87:
				var ring_sh: float = 0.5 + 0.5 * ((ctr.y - float(y)) / max_r)
				var base_ring: Color = Color(0.28, 0.32, 0.38) if not is_light else Color(0.46, 0.52, 0.60)
				col = base_ring.lerp(base_ring.lightened(0.42), ring_sh * 0.65)
				if t > 0.96:
					col = col.darkened(0.45)
			elif absf(t - 0.72) < 0.018 or absf(t - 0.48) < 0.014 or absf(t - 0.25) < 0.012:
				col = Color(0.22, 0.26, 0.32)
			elif (absf(dx) < 0.75 or absf(dy) < 0.75) and t > 0.20 and t < 0.84:
				col = col.lightened(0.11)
			col.a = alpha
			img.set_pixel(x, y, col)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[ck] = tex
	return tex

static func get_stick_cap_tex() -> ImageTexture:
	var ck: String = "stick_cap"
	if _cache.has(ck):
		return _cache[ck] as ImageTexture
	var sz: int = 56
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var ctr: Vector2 = Vector2(float(sz) * 0.5, float(sz) * 0.5)
	var max_r: float = float(sz) * 0.46
	for y in range(sz):
		for x in range(sz):
			var dx: float = float(x) - ctr.x
			var dy: float = float(y) - ctr.y
			var d: float = sqrt(dx * dx + dy * dy)
			if d > max_r + 1.0:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.0))
				continue
			var alpha: float = clampf(max_r + 1.0 - d, 0.0, 1.0)
			var t: float = d / max_r
			var hl: float = clampf(1.0 - Vector2(dx + 5.5, dy + 6.5).length() / (max_r * 1.15), 0.0, 1.0)
			var col: Color
			if t > 0.74:
				# Bright machined chrome outer bevel rim
				col = Color(0.42, 0.47, 0.54).lerp(Color(0.96, 0.98, 1.0), hl * 0.9 + 0.1)
			elif t > 0.58:
				# Dark recessed chamfer groove
				col = Color(0.06, 0.08, 0.11)
			else:
				# Diamond-knurled thumbstick dish!
				var knurl: float = 1.0 if ((x + y) % 4 == 0 or (x - y + 64) % 4 == 0) else 0.0
				col = Color(0.12, 0.15, 0.19).lerp(Color(0.68, 0.74, 0.82), knurl * 0.58 + hl * 0.34)
			col.a = alpha
			img.set_pixel(x, y, col)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[ck] = tex
	return tex

static func get_oled_glass_tex() -> ImageTexture:
	var ck: String = "oled_glass"
	if _cache.has(ck):
		return _cache[ck] as ImageTexture
	var w: int = 128
	var h: int = 64
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var u: float = float(x) / float(w)
			var v: float = float(y) / float(h)
			# Crisp diagonal specular glass sheen across upper-left of OLED display
			var band: float = maxf(0.0, 1.0 - absf((u * 0.72 + v * 0.86) - 0.32) / 0.24)
			var edge_hi: float = 0.08 if y < 2 else 0.0
			img.set_pixel(x, y, Color(0.84, 0.93, 1.0, minf(0.14, band * 0.10 + edge_hi)))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[ck] = tex
	return tex

static func get_wheel_tex() -> ImageTexture:
	var ck: String = "wheel"
	if _cache.has(ck):
		return _cache[ck] as ImageTexture
	var w: int = 46
	var h: int = 20
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		var vy: float = sin((float(y) / float(h)) * PI)
		for x in range(w):
			var fx: float = float(x) / float(w)
			var cyl: float = sin(fx * PI)
			var ridge: float = 0.30 if (x % 5) < 2 else -0.22
			var lum: float = clampf((0.10 + cyl * 0.44 + ridge * 0.24) * (0.62 + vy * 0.38), 0.025, 0.80)
			img.set_pixel(x, y, Color(lum * 0.94, lum, lum * 1.08, 1.0))
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_cache[ck] = tex
	return tex

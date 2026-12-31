class_name SchoolUI
extends RefCounted
## Modular Professional Remote Pilot School UI rendered inside the Academy modal.
## Uses editable JSON files from SchoolData, pure scoring from SchoolEval,
## and procedural 2D diagrams (100% offline, zero external assets).

const SD := preload("res://scripts/school_data.gd")
const SE := preload("res://scripts/school_eval.gd")
const VI := preload("res://scripts/virtual_instructor.gd")
const PilotHud := preload("res://scripts/pilot_hud.gd")

static var school_tab := "modules"       # modules | l1_l12 | theory | practice | logbook | instructor | placement | exam | debrief
static var selected_lesson := "regulation"
static var practice_cat := "basics"      # inspect | basics | mastery | emergency | special
static var exam_questions: Array = []
static var exam_answers: Array = []
static var exam_done := false
static var exam_result := {}
static var exam_started_s := 0.0
static var last_debrief := {}
static var placement_answers: Array = []
static var placement_hours := 0
static var placement_result := {}
static var inspect_selected := "chassis"

static func reset_transient_state() -> void:
	exam_questions = []
	exam_answers = []
	exam_done = false
	exam_result = {}
	exam_started_s = 0.0
	last_debrief = {}
	placement_answers = []
	placement_hours = 0
	placement_result = {}
	if school_tab in ["exam", "placement", "debrief"]:
		school_tab = "modules"

static func _tr(en: String, fr: String, ar: String, lang: String) -> String:
	return fr if lang == "fr" else (ar if lang == "ar" else en)

static func _btn(txt: String, cb: Callable, variant: String = "default", fsz: int = 10) -> Button:
	var b := Button.new()
	b.text = txt
	b.pressed.connect(cb)
	return PilotHud.style_btn(b, variant, fsz)

static func _card(bg: Color = Color(0.05, 0.08, 0.13, 0.96), bd: Color = Color(0.24, 0.36, 0.50, 0.55), rad: int = 9, pad_h: int = 12, pad_v: int = 10) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", PilotHud.style_box(bg, bd, rad, 1, pad_h, pad_v))
	return pc

static func build_academy(vb: VBoxContainer, ctx: Dictionary) -> void:
	SD.ensure_loaded()
	var lang: String = str(ctx["lang"])
	var db = ctx["db"]
	var refresh: Callable = ctx["refresh"]
	var start_ex: Callable = ctx["start_ex"]
	var start_demo: Callable = ctx["start_demo"]
	var build_l1_l12: Callable = ctx["build_l1_l12"]
	var show_banner: Callable = ctx["show_banner"]
	var open_pilot_prompt: Callable = ctx["open_pilot_prompt"]
	var close_modal: Callable = ctx["close_modal"]

	var prof: Dictionary = db.get_profile()
	if prof.is_empty():
		var existing_list: Array = db.list_pilots()
		if existing_list.size() > 0:
			db.select_or_create_pilot(str(existing_list[0]))
		else:
			db.select_or_create_pilot("Pilot")
		prof = db.get_profile()
	var school: Dictionary = SE.ensure_school_state(prof)
	var new_badges: Array = SE.refresh_badges(school)
	if new_badges.size() > 0:
		db.save_db()

	# --- Dedicated Trainee / User Selector Bar (isolated DB progression per user) ---
	var ubar_card := _card(Color(0.035, 0.065, 0.115, 0.96), Color(0.24, 0.56, 0.80, 0.55), 8, 10, 6)
	vb.add_child(ubar_card)
	var ubar := HBoxContainer.new(); ubar.add_theme_constant_override("separation", 6); ubar_card.add_child(ubar)
	var ulbl := Label.new()
	ulbl.text = "👤 " + _tr("TRAINEE:", "STAGIAIRE :", "المتدرب:", lang)
	ulbl.add_theme_font_size_override("font_size", 10)
	ulbl.add_theme_color_override("font_color", Color(0.42, 0.82, 1.0))
	ubar.add_child(ulbl)

	var p_opt := OptionButton.new()
	p_opt.custom_minimum_size = Vector2(260, 26)
	p_opt.add_theme_font_size_override("font_size", 10)
	var p_names: Array = db.list_pilots()
	var active_idx := 0
	for pi in range(p_names.size()):
		var pnm: String = str(p_names[pi])
		var pprof: Dictionary = db.get_profile(pnm)
		var psc: Dictionary = SE.ensure_school_state(pprof)
		var psum: Dictionary = db.get_pilot_summary(pnm)
		var mod_done := 0
		for mm in SD.modules:
			if SE.is_module_completed(str(mm.get("id", "")), psc):
				mod_done += 1
		p_opt.add_item("%s  ·  L1-12: %d/%d ★%d  ·  M: %d/5" % [pnm, int(psum["passed"]), int(psum["total"]), int(psum["stars"]), mod_done], pi)
		p_opt.set_item_metadata(pi, pnm)
		if pnm == str(db.active_pilot):
			active_idx = pi
	if p_names.size() > 0:
		p_opt.select(active_idx)
	p_opt.item_selected.connect(func(idx: int):
		var chosen := str(p_opt.get_item_metadata(idx))
		if chosen != "" and chosen != str(db.active_pilot):
			reset_transient_state()
			db.select_or_create_pilot(chosen)
			show_banner.call(_tr("Active trainee: %s (separate progress loaded)", "Stagiaire actif : %s (progression séparée chargée)", "المتدرب النشط: %s", lang) % chosen, 2.5)
			refresh.call()
	)
	ubar.add_child(p_opt)

	var new_ed := LineEdit.new()
	new_ed.placeholder_text = _tr("New trainee name…", "Nouveau stagiaire…", "اسم متدرب جديد…", lang)
	new_ed.custom_minimum_size = Vector2(160, 26)
	new_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_ed.add_theme_font_size_override("font_size", 10)
	ubar.add_child(new_ed)
	ubar.add_child(_btn(_tr("+ ADD", "+ AJOUTER", "+ إضافة", lang), func():
		var nm := new_ed.text.strip_edges()
		if nm == "":
			show_banner.call(_tr("Enter a trainee name first.", "Saisissez d'abord un nom.", "أدخل اسم المتدرب أولاً.", lang), 2.0)
			return
		reset_transient_state()
		db.select_or_create_pilot(nm)
		show_banner.call(_tr("Trainee selected: %s", "Stagiaire sélectionné : %s", "تم اختيار المتدرب: %s", lang) % str(db.active_pilot), 2.2)
		refresh.call()
	, "green", 9))
	if ctx.has("open_db"):
		ubar.add_child(_btn("🗄 " + _tr("DATABASE", "BASE DE DONNÉES", "قاعدة البيانات", lang), ctx["open_db"], "cyan", 9))
	else:
		ubar.add_child(_btn("🗄 " + str(db.active_pilot), open_pilot_prompt, "amber", 9))

	# --- Top Pilot + School Tab Strip ---
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 6); vb.add_child(top)
	var tabs := [
		["modules", _tr("5 Modules", "5 Modules", "5 وحدات", lang)],
		["l1_l12", _tr("Missions L1–L12", "Missions L1–L12", "مهام L1–L12", lang)],
		["theory", _tr("Theory & Exam", "Théorie & Examen", "النظرية والاختبار", lang)],
		["practice", _tr("Practice & Checks", "Pratique & Check-lists", "العملي وقوائم الفحص", lang)],
		["logbook", _tr("Logbook & Badges", "Carnet & Badges", "السجل والشارات", lang)],
		["instructor", _tr("Instructor Space", "Espace Moniteur", "مساحة المدرب", lang)],
	]
	for tb in tabs:
		var tid: String = tb[0]
		top.add_child(_btn(tb[1], func(): school_tab = tid; refresh.call(), "cyan" if school_tab == tid else "default", 10))
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(sp)
	top.add_child(_btn(("🔊 " if VI.voice_enabled else "🔇 ") + _tr("Voice", "Voix", "صوت", lang), func():
		VI.voice_enabled = not VI.voice_enabled
		if not VI.voice_enabled: VI.stop_voice()
		refresh.call()
	, "green" if VI.voice_enabled else "default", 9))
	top.add_child(_btn(str(db.active_pilot), open_pilot_prompt, "amber", 9))

	var body := ScrollContainer.new()
	body.custom_minimum_size = Vector2(880, 390)
	body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(body)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	body.add_child(content)

	match school_tab:
		"modules": _build_modules_tab(content, school, lang, db, refresh, show_banner)
		"l1_l12": build_l1_l12.call(content)
		"theory": _build_theory_tab(content, school, lang, db, refresh, show_banner)
		"exam": _build_exam_tab(content, school, lang, db, refresh, show_banner)
		"placement": _build_placement_tab(content, school, lang, db, refresh)
		"practice": _build_practice_tab(content, school, lang, db, refresh, start_ex, start_demo, show_banner)
		"logbook": _build_logbook_tab(content, school, lang, db, refresh, show_banner)
		"instructor": _build_instructor_tab(content, school, lang, db, refresh, show_banner)
		"debrief": _build_debrief_tab(content, school, lang, refresh, start_ex)

	var foot := HBoxContainer.new(); vb.add_child(foot)
	var assist_lbl := Label.new()
	assist_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	assist_lbl.add_theme_font_size_override("font_size", 10)
	assist_lbl.add_theme_color_override("font_color", Color(0.58, 0.72, 0.86))
	assist_lbl.text = "%s: %s · %s" % [
		_tr("Assistance", "Assistance", "المساعدة", lang),
		VI.assist_label(int(school.get("assist_level", 0)), lang),
		_tr("Editable offline JSON: res://data/school/", "JSON modifiables hors ligne : res://data/school/", "ملفات JSON قابلة للتعديل دون إنترنت", lang),
	]
	foot.add_child(assist_lbl)
	foot.add_child(_btn(_tr("Close", "Fermer", "إغلاق", lang), close_modal, "default", 10))

static func _build_modules_tab(parent: VBoxContainer, school: Dictionary, lang: String, _db, refresh: Callable, _show_banner: Callable) -> void:
	# Placement test prompt banner
	var pl_card := _card(Color(0.06, 0.14, 0.24, 0.96), Color(0.22, 0.74, 0.97, 0.70), 9, 12, 8)
	var pl_h := HBoxContainer.new(); pl_card.add_child(pl_h)
	var pl_l := Label.new(); pl_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; pl_l.add_theme_font_size_override("font_size", 11)
	if bool(school.get("placement_done", false)):
		pl_l.text = _tr("Assigned Level: %s (Retake placement test anytime)", "Niveau évalué : %s (test de niveau refaisable)", "المستوى المحدد: %s (يمكن إعادة الاختبار)", lang) % str(school.get("level", "beginner")).to_upper()
	else:
		pl_l.text = _tr("New student? Take the quick enrollment Placement Test to unlock your starting module!", "Nouvel élève ? Passez le test de niveau à l'inscription pour adapter votre parcours !", "متدرب جديد؟ أجرِ اختبار تحديد المستوى لتحديد وحدة البداية!", lang)
	pl_h.add_child(pl_l)
	pl_h.add_child(_btn(_tr("PLACEMENT TEST", "TEST DE NIVEAU", "اختبار المستوى", lang), func():
		placement_answers = [-1, -1, -1, -1]
		placement_hours = 0
		placement_result = {}
		school_tab = "placement"
		refresh.call()
	, "amber", 10))
	parent.add_child(pl_card)

	var grid := GridContainer.new(); grid.columns = 2; grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10)
	parent.add_child(grid)
	for m in SD.modules:
		var mid := str(m["id"])
		var unlocked := SE.is_module_unlocked(mid, school)
		var completed := SE.is_module_completed(mid, school)
		var bd := Color(0.16, 0.84, 0.44, 0.85) if completed else (Color(0.22, 0.74, 0.97, 0.70) if unlocked else Color(0.32, 0.36, 0.44, 0.55))
		var mc := _card(Color(0.045, 0.075, 0.125, 0.96), bd, 10, 12, 10)
		mc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mv := VBoxContainer.new(); mv.add_theme_constant_override("separation", 4); mc.add_child(mv)
		var hr := HBoxContainer.new(); mv.add_child(hr)
		var tl := Label.new(); tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tl.add_theme_font_size_override("font_size", 12)
		tl.text = "%s %s" % [str(m.get("icon", "")), SD.tr_field(m["title"], lang)]
		hr.add_child(tl)
		var st_l := Label.new(); st_l.add_theme_font_size_override("font_size", 10)
		st_l.text = _tr("DONE ✓", "VALIDÉ ✓", "مكتمل ✓", lang) if completed else (_tr("OPEN", "OUVERT", "مفتوح", lang) if unlocked else _tr("LOCKED 🔒", "VERROUILLÉ 🔒", "مقفل 🔒", lang))
		st_l.add_theme_color_override("font_color", Color(0.28, 0.90, 0.52) if completed else (Color(0.36, 0.80, 1.0) if unlocked else Color(0.60, 0.65, 0.72)))
		hr.add_child(st_l)
		var obj := Label.new(); obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; obj.add_theme_font_size_override("font_size", 10); obj.add_theme_color_override("font_color", Color(0.74, 0.82, 0.90))
		obj.text = SD.tr_field(m["objectives"], lang)
		mv.add_child(obj)
		var meta := Label.new(); meta.add_theme_font_size_override("font_size", 9); meta.add_theme_color_override("font_color", Color(0.98, 0.78, 0.28))
		meta.text = "⏱ %d min · %s" % [int(m.get("duration_min", 40)), SD.tr_field(m["criteria_text"], lang)]
		mv.add_child(meta)
		var open_btn := _btn(_tr("OPEN MODULE", "OUVRIR LE MODULE", "فتح الوحدة", lang), func():
			if mid == "m1_theory": school_tab = "theory"
			elif mid == "m2_basics": school_tab = "practice"; practice_cat = "basics"
			elif mid == "m3_mastery": school_tab = "practice"; practice_cat = "mastery"
			elif mid == "m4_emergency": school_tab = "practice"; practice_cat = "emergency"
			else: school_tab = "practice"; practice_cat = "special"
			refresh.call()
		, "cyan" if unlocked else "default", 9)
		open_btn.disabled = not unlocked
		mv.add_child(open_btn)
		grid.add_child(mc)

static func _build_placement_tab(parent: VBoxContainer, school: Dictionary, lang: String, db, refresh: Callable) -> void:
	var hdr := Label.new(); hdr.add_theme_font_size_override("font_size", 13)
	hdr.text = _tr("Enrollment Placement Test (4 quick questions + flight hours)", "Test de niveau à l'inscription (4 questions + heures de vol)", "اختبار تحديد المستوى (4 أسئلة + ساعات الطيران)", lang)
	parent.add_child(hdr)
	var qs: Array = (SD.theory.get("questions", []) as Array).slice(0, 4)
	for i in range(qs.size()):
		var q: Dictionary = qs[i]
		var qc := _card(Color(0.05, 0.08, 0.14, 0.96), Color(0.24, 0.38, 0.54, 0.55), 8, 10, 6); parent.add_child(qc)
		var qv := VBoxContainer.new(); qc.add_child(qv)
		var ql := Label.new(); ql.text = "%d. %s" % [i + 1, SD.tr_field(q["q"], lang)]; ql.add_theme_font_size_override("font_size", 11); qv.add_child(ql)
		var oh := HBoxContainer.new(); oh.add_theme_constant_override("separation", 6); qv.add_child(oh)
		var opts: Array = q.get("opts", [])
		for oi in range(opts.size()):
			var idx_q := i; var idx_o := oi
			var sel := (idx_q < placement_answers.size() and int(placement_answers[idx_q]) == idx_o)
			oh.add_child(_btn(SD.tr_field(opts[oi], lang), func():
				placement_answers[idx_q] = idx_o; refresh.call()
			, "cyan" if sel else "default", 9))
	var hr := HBoxContainer.new(); hr.add_theme_constant_override("separation", 6); parent.add_child(hr)
	var hl := Label.new(); hl.text = _tr("Prior real/sim drone hours: ", "Heures de vol préalables : ", "ساعات الطيران السابقة: ", lang); hr.add_child(hl)
	for hh in [0, 5, 20]:
		var hhc: int = hh
		hr.add_child(_btn("%dh+" % hh, func(): placement_hours = hhc; refresh.call(), "cyan" if placement_hours == hh else "default", 9))
	parent.add_child(_btn(_tr("EVALUATE MY LEVEL", "ÉVALUER MON NIVEAU", "تقييم مستواي", lang), func():
		var gr := SD.grade_quiz(qs, placement_answers)
		placement_result = SD.score_placement(int(gr["pct"]), placement_hours)
		school["placement_done"] = true
		school["level"] = str(placement_result["level"])
		school["assist_level"] = int(placement_result["assist_level"])
		db.save_db()
		school_tab = "modules"
		refresh.call()
	, "green", 10))

static func _build_theory_tab(parent: VBoxContainer, school: Dictionary, lang: String, db, refresh: Callable, show_banner: Callable) -> void:
	# Top action bar: Country regulation + Mock Exam
	var rbar := HBoxContainer.new(); rbar.add_theme_constant_override("separation", 6); parent.add_child(rbar)
	var rl := Label.new(); rl.text = _tr("Country:", "Pays :", "البلد:", lang); rbar.add_child(rl)
	var cur_cc := str(school.get("country", "EU"))
	for cc in SD.reg_packs.keys():
		var ccs := str(cc)
		rbar.add_child(_btn(ccs, func(): school["country"] = ccs; db.save_db(); refresh.call(), "cyan" if ccs == cur_cc else "default", 9))
	var sp := Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; rbar.add_child(sp)
	rbar.add_child(_btn("📝 " + _tr("TIMED MOCK EXAM (%d%%)", "EXAMEN BLANC (%d%%)", "اختبار تجريبي (%d%%)", lang) % int(school.get("best_exam_pct", 0)), func():
		exam_questions = SD.get_exam_questions(int(SD.theory.get("exam_questions_count", 10)))
		exam_answers = []; exam_answers.resize(exam_questions.size()); exam_answers.fill(-1)
		exam_done = false; exam_result = {}; exam_started_s = Time.get_unix_time_from_system()
		school_tab = "exam"; refresh.call()
	, "amber", 10))

	# Active Country Regulation Card (with source + last update date!)
	var pack := SD.get_reg_pack(cur_cc)
	if not pack.is_empty():
		var pc := _card(Color(0.06, 0.11, 0.18, 0.96), Color(0.96, 0.65, 0.14, 0.55), 8, 10, 7); parent.add_child(pc)
		var pv := VBoxContainer.new(); pv.add_theme_constant_override("separation", 2); pc.add_child(pv)
		var pt := Label.new(); pt.add_theme_font_size_override("font_size", 11); pt.add_theme_color_override("font_color", Color(0.98, 0.80, 0.28))
		pt.text = "⚖ %s · Max %dm AGL · %s · %s: %s" % [SD.tr_field(pack["name"], lang), int(pack.get("max_alt_m", 120)), str(pack.get("categories", "")), _tr("Updated", "MàJ", "تحديث", lang), str(pack.get("updated_at", ""))]
		pv.add_child(pt)
		var pn := Label.new(); pn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; pn.add_theme_font_size_override("font_size", 9); pn.add_theme_color_override("font_color", Color(0.76, 0.84, 0.92))
		pn.text = "%s\n%s: %s" % [SD.tr_field(pack["notes"], lang), _tr("Official source", "Source officielle", "المصدر الرسمي", lang), str(pack.get("source", ""))]
		pv.add_child(pn)
		var edit_r := HBoxContainer.new(); edit_r.add_theme_constant_override("separation", 6); pv.add_child(edit_r)
		var alt_sb := SpinBox.new(); alt_sb.min_value = 30; alt_sb.max_value = 200; alt_sb.value = float(pack.get("max_alt_m", 120)); alt_sb.suffix = "m"; edit_r.add_child(alt_sb)
		edit_r.add_child(_btn(_tr("Save ceiling override", "Sauver plafond pays", "حفظ الحد الأقصى", lang), func():
			var np := pack.duplicate(true); np["max_alt_m"] = int(alt_sb.value)
			SD.save_custom_reg_pack(cur_cc, np)
			show_banner.call(_tr("Saved to user://regulations_custom.json", "Sauvegardé dans user://regulations_custom.json", "تم الحفظ محلياً", lang), 2.5)
			refresh.call()
		, "default", 9))

	# 7 Lesson Selector + Illustrated Diagram + Content
	var lrow := HBoxContainer.new(); lrow.add_theme_constant_override("separation", 5); parent.add_child(lrow)
	var read_arr: Array = school.get("lessons_read", [])
	var active_lesson := {}
	for ls in SD.theory.get("lessons", []):
		var lid := str(ls["id"])
		if lid == selected_lesson: active_lesson = ls
		var is_r := read_arr.has(lid)
		var l_full := SD.tr_field(ls["title"], lang)
		var l_short := l_full.split("&")[0].strip_edges()
		if l_short.length() > 16: l_short = l_short.substr(0, 15) + "…"
		lrow.add_child(_btn(("✓ " if is_r else "") + l_short, func(): selected_lesson = lid; refresh.call(), "cyan" if lid == selected_lesson else ("green" if is_r else "default"), 9))

	if not active_lesson.is_empty():
		var lc := _card(Color(0.04, 0.07, 0.12, 0.96), Color(0.24, 0.42, 0.60, 0.65), 10, 14, 10); parent.add_child(lc)
		var lh := HBoxContainer.new(); lh.add_theme_constant_override("separation", 14); lc.add_child(lh)
		var diag := Control.new(); diag.custom_minimum_size = Vector2(210, 140)
		var dkind := str(active_lesson.get("diagram", "regulation"))
		diag.draw.connect(func(): _draw_theory_diagram(diag, dkind))
		lh.add_child(diag)
		var lv := VBoxContainer.new(); lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; lv.add_theme_constant_override("separation", 5); lh.add_child(lv)
		var lt := Label.new(); lt.text = SD.tr_field(active_lesson["title"], lang); lt.add_theme_font_size_override("font_size", 14); lt.add_theme_color_override("font_color", Color(0.28, 0.80, 1.0)); lv.add_child(lt)
		var ls_sum := Label.new(); ls_sum.text = SD.tr_field(active_lesson["summary"], lang); ls_sum.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; ls_sum.add_theme_font_size_override("font_size", 11); lv.add_child(ls_sum)
		for b_txt in SD.tr_list(active_lesson["bullets"], lang):
			var bl := Label.new(); bl.text = "• " + str(b_txt); bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; bl.add_theme_font_size_override("font_size", 10); bl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.96)); lv.add_child(bl)
		lv.add_child(_btn(_tr("MARK LESSON READ ✓", "MARQUER LEÇON LUE ✓", "تحديد الدرس كمقروء ✓", lang), func():
			var lid2 := str(active_lesson["id"])
			if not (school["lessons_read"] as Array).has(lid2):
				(school["lessons_read"] as Array).append(lid2)
			SE.refresh_badges(school); db.save_db(); refresh.call()
		, "green", 10))

static func _draw_theory_diagram(c: Control, kind: String) -> void:
	var w := c.size.x; var h := c.size.y; var f := ThemeDB.fallback_font
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.02, 0.04, 0.08))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.22, 0.56, 0.80, 0.55), false, 1.0)
	match kind:
		"airspace":
			c.draw_rect(Rect2(10, h - 22, w - 20, 14), Color(0.16, 0.48, 0.24))
			c.draw_line(Vector2(10, 44), Vector2(w - 10, 44), Color(0.98, 0.36, 0.36), 2.0)
			c.draw_string(f, Vector2(14, 38), "120m AGL MAX", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.55, 0.55))
			c.draw_circle(Vector2(w * 0.72, h - 42), 26.0, Color(0.96, 0.26, 0.26, 0.35))
			c.draw_string(f, Vector2(w * 0.62, h - 40), "CTR", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1, 0.75, 0.75))
		"weather":
			c.draw_rect(Rect2(60, h - 68, 34, 58), Color(0.32, 0.40, 0.52))
			for yi in [30, 52, 74]:
				c.draw_line(Vector2(10, yi), Vector2(56, yi), Color(0.28, 0.80, 1.0), 2.0)
			c.draw_arc(Vector2(130, 74), 22.0, 0, TAU, 18, Color(0.98, 0.65, 0.16), 2.0)
			c.draw_string(f, Vector2(104, 114), "TURBULENCE", HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color(0.98, 0.72, 0.24))
		"aerodynamics":
			var ctr := Vector2(w * 0.5, h * 0.5)
			for p in [[Vector2(-44, -30), "CW", Color(0.22, 0.80, 1.0)], [Vector2(44, -30), "CCW", Color(0.98, 0.56, 0.16)], [Vector2(-44, 30), "CCW", Color(0.98, 0.56, 0.16)], [Vector2(44, 30), "CW", Color(0.22, 0.80, 1.0)]]:
				c.draw_line(ctr, ctr + (p[0] as Vector2), Color(0.55, 0.65, 0.75), 3.0)
				c.draw_arc(ctr + (p[0] as Vector2), 18.0, 0, TAU, 20, p[2], 2.0)
				c.draw_string(f, ctr + (p[0] as Vector2) - Vector2(10, -4), str(p[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, p[2])
		"batteries":
			var pts := PackedVector2Array([Vector2(18, 28), Vector2(58, 42), Vector2(120, 56), Vector2(165, 78), Vector2(190, 114)])
			c.draw_polyline(pts, Color(0.24, 0.88, 0.48), 2.5)
			c.draw_line(Vector2(148, 20), Vector2(148, 120), Color(0.98, 0.36, 0.36), 1.5)
			c.draw_string(f, Vector2(118, 130), "RTH 25%", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.98, 0.60, 0.30))
		"human_factors":
			var items := ["I", "M", "S", "A", "F", "E"]
			for i in range(6):
				var bx := 18.0 + float(i) * 30.0
				c.draw_rect(Rect2(bx, 48, 24, 44), Color(0.14, 0.44, 0.72))
				c.draw_string(f, Vector2(bx + 8, 75), items[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
		"privacy":
			c.draw_circle(Vector2(w * 0.5, 28), 10.0, Color(0.22, 0.78, 1.0))
			c.draw_colored_polygon(PackedVector2Array([Vector2(w * 0.5, 36), Vector2(40, h - 18), Vector2(w - 40, h - 18)]), Color(0.22, 0.78, 1.0, 0.22))
			c.draw_string(f, Vector2(64, h - 24), "TARGET ONLY", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.65, 0.90, 1.0))
		_:
			c.draw_rect(Rect2(24, 30, w - 48, h - 60), Color(0.10, 0.24, 0.40))
			c.draw_string(f, Vector2(42, 68), "RULES · VLOS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.98, 0.80, 0.28))
			c.draw_string(f, Vector2(42, 88), "YIELD AIRCRAFT", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.84, 0.92, 1.0))

static func _build_exam_tab(parent: VBoxContainer, school: Dictionary, lang: String, db, refresh: Callable, _show_banner: Callable) -> void:
	var limit_s := int(SD.theory.get("exam_duration_sec", 600))
	var rem_s := maxi(0, limit_s - int(Time.get_unix_time_from_system() - exam_started_s))
	var hdr := HBoxContainer.new(); parent.add_child(hdr)
	var hl := Label.new(); hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hl.add_theme_font_size_override("font_size", 13)
	hl.text = _tr("Timed Mock Exam — %02d:%02d left", "Examen blanc chronométré — %02d:%02d", "الاختبار التجريبي — المتبقي %02d:%02d", lang) % [rem_s / 60, rem_s % 60]
	hdr.add_child(hl)
	hdr.add_child(_btn(_tr("Back to Theory", "Retour Théorie", "العودة للنظرية", lang), func(): school_tab = "theory"; refresh.call(), "default", 9))

	if exam_done:
		var passed := bool(exam_result.get("passed", false))
		var rc := _card(Color(0.05, 0.16, 0.10) if passed else Color(0.18, 0.06, 0.08), Color(0.22, 0.88, 0.48) if passed else Color(0.96, 0.28, 0.28), 9, 12, 8)
		var rl := Label.new(); rl.add_theme_font_size_override("font_size", 13)
		rl.text = "%s — %d/%d (%d%%)" % [_tr("PASSED!", "RÉUSSI !", "ناجح!", lang) if passed else _tr("FAILED (min 75%)", "ÉCHEC (min 75 %)", "راسب (الحد الأدنى 75%)", lang), int(exam_result.get("correct", 0)), int(exam_result.get("total", 0)), int(exam_result.get("pct", 0))]
		rc.add_child(rl); parent.add_child(rc)

	for i in range(exam_questions.size()):
		var q: Dictionary = exam_questions[i]
		var qc := _card(Color(0.05, 0.08, 0.13), Color(0.24, 0.36, 0.50, 0.55), 8, 10, 6); parent.add_child(qc)
		var qv := VBoxContainer.new(); qc.add_child(qv)
		var ql := Label.new(); ql.text = "%d. %s" % [i + 1, SD.tr_field(q["q"], lang)]; ql.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; ql.add_theme_font_size_override("font_size", 11); qv.add_child(ql)
		var oh := HBoxContainer.new(); oh.add_theme_constant_override("separation", 6); qv.add_child(oh)
		var opts: Array = q.get("opts", [])
		for oi in range(opts.size()):
			var idx_q := i; var idx_o := oi
			var var_s := "default"
			if exam_done:
				if idx_o == int(q["ans"]): var_s = "green"
				elif int(exam_answers[idx_q]) == idx_o: var_s = "red"
			elif int(exam_answers[idx_q]) == idx_o:
				var_s = "cyan"
			oh.add_child(_btn(SD.tr_field(opts[oi], lang), func():
				if not exam_done: exam_answers[idx_q] = idx_o; refresh.call()
			, var_s, 9))
		if exam_done:
			var exp_l := Label.new(); exp_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; exp_l.add_theme_font_size_override("font_size", 9); exp_l.add_theme_color_override("font_color", Color(0.49, 0.83, 0.99))
			exp_l.text = "ℹ " + SD.tr_field(q["exp"], lang); qv.add_child(exp_l)

	if not exam_done:
		parent.add_child(_btn(_tr("SUBMIT EXAM", "VALIDER L'EXAMEN", "إرسال الاختبار", lang), func():
			exam_result = SD.grade_quiz(exam_questions, exam_answers)
			exam_done = true
			school["exam_attempts"] = int(school.get("exam_attempts", 0)) + 1
			school["best_exam_pct"] = maxi(int(school.get("best_exam_pct", 0)), int(exam_result["pct"]))
			SE.refresh_badges(school); db.save_db(); refresh.call()
		, "green", 11))

static func _build_practice_tab(parent: VBoxContainer, school: Dictionary, lang: String, db, refresh: Callable, start_ex: Callable, start_demo: Callable, _show_banner: Callable) -> void:
	var crow := HBoxContainer.new(); crow.add_theme_constant_override("separation", 6); parent.add_child(crow)
	for c_it in [
		["inspect", _tr("Preflight & Checklists", "Pré-vol & Check-lists", "الفحص وقوائم التحقق", lang)],
		["basics", _tr("Basics", "Prise en main", "الأساسيات", lang)],
		["mastery", _tr("Mastery VLOS/FPV", "Maîtrise VLOS/FPV", "الإتقان", lang)],
		["emergency", _tr("Emergencies", "Urgences", "الطوارئ", lang)],
		["special", _tr("Specializations", "Spécialisations", "التخصصات", lang)],
	]:
		var ck: String = c_it[0]
		crow.add_child(_btn(c_it[1], func(): practice_cat = ck; refresh.call(), "cyan" if practice_cat == ck else "default", 9))

	if practice_cat == "inspect":
		var parts: Array = SD.checklists.get("inspection_parts", [])
		var insp: Array = school.get("inspected_parts", [])
		var ic := _card(Color(0.04, 0.07, 0.12), Color(0.22, 0.74, 0.97, 0.50), 9, 10, 8); parent.add_child(ic)
		var ih := HBoxContainer.new(); ih.add_theme_constant_override("separation", 12); ic.add_child(ih)
		var dcv := Control.new(); dcv.custom_minimum_size = Vector2(280, 175)
		dcv.draw.connect(func():
			var ctr := dcv.size * 0.5
			dcv.draw_rect(Rect2(Vector2.ZERO, dcv.size), Color(0.02, 0.04, 0.08))
			for arm in [Vector2(-75, -48), Vector2(75, -48), Vector2(-75, 48), Vector2(75, 48)]:
				dcv.draw_line(ctr, ctr + arm, Color(0.45, 0.55, 0.68), 6.0)
				dcv.draw_arc(ctr + arm, 26.0, 0, TAU, 24, Color(0.32, 0.42, 0.56), 2.0)
			dcv.draw_rect(Rect2(ctr - Vector2(24, 34), Vector2(48, 68)), Color(0.20, 0.26, 0.36))
			for pt in parts:
				var pid := str(pt["id"])
				var pos_p := Vector2(float(pt["x"]) * dcv.size.x, float(pt["y"]) * dcv.size.y)
				var ok_p := insp.has(pid)
				dcv.draw_circle(pos_p, 11.0, Color(0.18, 0.85, 0.44) if ok_p else (Color(0.98, 0.72, 0.16) if pid == inspect_selected else Color(0.22, 0.68, 0.96)))
				dcv.draw_string(ThemeDB.fallback_font, pos_p + Vector2(-4, 4), "✓" if ok_p else "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color.BLACK)
		)
		ih.add_child(dcv)
		var iv := VBoxContainer.new(); iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL; iv.add_theme_constant_override("separation", 4); ih.add_child(iv)
		var it := Label.new(); it.text = _tr("Interactive Pre-flight Inspection (%d/7)", "Inspection pré-vol interactive (%d/7)", "الفحص التفاعلي قبل الإقلاع (%d/7)", lang) % insp.size(); iv.add_child(it)
		for pt in parts:
			var pid := str(pt["id"]); var ok_p := insp.has(pid)
			var pr := HBoxContainer.new(); iv.add_child(pr)
			pr.add_child(_btn(("✓ " if ok_p else "○ ") + SD.tr_field(pt["name"], lang), func():
				inspect_selected = pid
				if not (school["inspected_parts"] as Array).has(pid):
					(school["inspected_parts"] as Array).append(pid)
				SE.refresh_badges(school); db.save_db(); refresh.call()
			, "green" if ok_p else "default", 9))
			var cl := Label.new(); cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL; cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; cl.add_theme_font_size_override("font_size", 9); cl.text = SD.tr_field(pt["check"], lang); pr.add_child(cl)

		# Before / During / After Flight Checklists
		var ch_grid := GridContainer.new(); ch_grid.columns = 3; ch_grid.add_theme_constant_override("h_separation", 8); parent.add_child(ch_grid)
		var phases: Dictionary = SD.checklists.get("phases", {})
		for ph_k in ["before", "during", "after"]:
			var ph: Dictionary = phases.get(ph_k, {})
			var pc := _card(Color(0.05, 0.08, 0.13), Color(0.24, 0.36, 0.50, 0.55), 8, 8, 7); pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ch_grid.add_child(pc)
			var pv := VBoxContainer.new(); pv.add_theme_constant_override("separation", 3); pc.add_child(pv)
			var pt_l := Label.new(); pt_l.text = SD.tr_field(ph.get("title", {}), lang); pt_l.add_theme_font_size_override("font_size", 10); pt_l.add_theme_color_override("font_color", Color(0.28, 0.80, 1.0)); pv.add_child(pt_l)
			var sk: String = "checks_" + str(ph_k)
			for cit in ph.get("items", []):
				var cid := str(cit["id"])
				var cb := CheckBox.new(); cb.text = SD.tr_field(cit, lang); cb.add_theme_font_size_override("font_size", 9)
				cb.button_pressed = (school.get(sk, []) as Array).has(cid)
				cb.toggled.connect(func(on: bool):
					var arr: Array = school.get(sk, [])
					if on and not arr.has(cid): arr.append(cid)
					elif not on: arr.erase(cid)
					school[sk] = arr; db.save_db()
				)
				pv.add_child(cb)
		return

	var ex_grid := GridContainer.new(); ex_grid.columns = 2; ex_grid.add_theme_constant_override("h_separation", 10); ex_grid.add_theme_constant_override("v_separation", 10); parent.add_child(ex_grid)
	var ex_map: Dictionary = school.get("exercises", {})
	var assigns: Array = school.get("assignments", [])
	for ex in SD.exercises:
		if str(ex.get("category", "")) != practice_cat: continue
		var eid := str(ex["id"])
		var est: Dictionary = ex_map.get(eid, {})
		var passed := bool(est.get("passed", false))
		var is_ass := assigns.has(eid)
		var ec := _card(Color(0.045, 0.075, 0.125), Color(0.16, 0.84, 0.44, 0.80) if passed else (Color(0.98, 0.65, 0.14, 0.85) if is_ass else Color(0.24, 0.36, 0.50, 0.55)), 9, 12, 9)
		ec.size_flags_horizontal = Control.SIZE_EXPAND_FILL; ex_grid.add_child(ec)
		var ev := VBoxContainer.new(); ev.add_theme_constant_override("separation", 4); ec.add_child(ev)
		var eh := HBoxContainer.new(); ev.add_child(eh)
		var et := Label.new(); et.size_flags_horizontal = Control.SIZE_EXPAND_FILL; et.add_theme_font_size_override("font_size", 12)
		et.text = ("★ " if is_ass else "") + SD.tr_field(ex["title"], lang); eh.add_child(et)
		var badge_m := Label.new(); badge_m.add_theme_font_size_override("font_size", 9); badge_m.add_theme_color_override("font_color", Color(0.45, 0.86, 1.0))
		badge_m.text = "%s · %d%%" % [str(ex.get("mode", "vlos")).to_upper(), int(est.get("best_score", 0))]
		eh.add_child(badge_m)
		var ed := Label.new(); ed.text = SD.tr_field(ex["desc"], lang); ed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; ed.add_theme_font_size_override("font_size", 10); ed.add_theme_color_override("font_color", Color(0.72, 0.80, 0.88)); ev.add_child(ed)
		var br := HBoxContainer.new(); br.add_theme_constant_override("separation", 6); ev.add_child(br)
		var ex_ref: Dictionary = ex
		br.add_child(_btn("▶ " + _tr("DEMO", "DÉMO", "عرض", lang), func(): start_demo.call(ex_ref), "amber", 9))
		br.add_child(_btn("🛫 " + _tr("FLY", "VOLER", "طيران", lang), func(): start_ex.call(ex_ref), "cyan", 9))

static func _build_logbook_tab(parent: VBoxContainer, school: Dictionary, lang: String, db, refresh: Callable, show_banner: Callable) -> void:
	# 5-Axis Competency Bars + Assistance Level
	var top := HBoxContainer.new(); top.add_theme_constant_override("separation", 12); parent.add_child(top)
	var cc := _card(Color(0.05, 0.08, 0.13), Color(0.22, 0.74, 0.97, 0.55), 9, 12, 8); cc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(cc)
	var cv := VBoxContainer.new(); cv.add_theme_constant_override("separation", 4); cc.add_child(cv)
	var ct := Label.new(); ct.text = _tr("Competency Mastery (5 axes)", "Progression par compétence (5 axes)", "إتقان الكفاءات (5 محاور)", lang); cv.add_child(ct)
	var comps: Dictionary = school.get("competencies", {})
	for ax in [
		["precision", _tr("Precision", "Précision", "الدقة", lang)],
		["smoothness", _tr("Smoothness", "Fluidité", "السلاسة", lang)],
		["safety", _tr("Safety", "Sécurité", "الأمان", lang)],
		["procedures", _tr("Procedures", "Procédures", "الإجراءات", lang)],
		["decisions", _tr("Decisions", "Décisions", "القرارات", lang)],
	]:
		var ah := HBoxContainer.new(); cv.add_child(ah)
		var al := Label.new(); al.text = ax[1]; al.custom_minimum_size = Vector2(92, 0); al.add_theme_font_size_override("font_size", 10); ah.add_child(al)
		var pb := ProgressBar.new(); pb.min_value = 0; pb.max_value = 100; pb.value = int(comps.get(ax[0], 0)); pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; pb.custom_minimum_size = Vector2(0, 14); ah.add_child(pb)

	var bc := _card(Color(0.05, 0.08, 0.13), Color(0.98, 0.65, 0.14, 0.55), 9, 12, 8); bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(bc)
	var bv := VBoxContainer.new(); bv.add_theme_constant_override("separation", 5); bc.add_child(bv)
	var bt := Label.new(); bt.text = _tr("Badges & Assistance Level", "Badges & Niveau d'assistance", "الشارات ومستوى المساعدة", lang); bv.add_child(bt)
	var bg := GridContainer.new(); bg.columns = 2; bg.add_theme_constant_override("h_separation", 8); bg.add_theme_constant_override("v_separation", 3); bv.add_child(bg)
	var earned: Array = school.get("badges", [])
	for b in SD.badges:
		var ok := earned.has(str(b["id"]))
		var bl := Label.new(); bl.add_theme_font_size_override("font_size", 9)
		bl.text = "%s %s" % [str(b["icon"]), SD.tr_field(b["name"], lang)]
		bl.modulate.a = 1.0 if ok else 0.35
		bg.add_child(bl)
	var ar := HBoxContainer.new(); ar.add_theme_constant_override("separation", 4); bv.add_child(ar)
	for alv in range(4):
		var ac := alv
		ar.add_child(_btn("A%d" % alv, func(): school["assist_level"] = ac; db.save_db(); refresh.call(), "cyan" if int(school.get("assist_level", 0)) == alv else "default", 9))
	bv.add_child(_btn("📜 " + _tr("EXPORT SIMULATOR ATTESTATION", "ATTESTATION D'ENTRAÎNEMENT (HTML)", "تصدير إفادة التدريب", lang), func():
		var path := SE.export_attestation_html(str(db.active_pilot), school, lang)
		if path != "":
			OS.shell_open(ProjectSettings.globalize_path(path))
			show_banner.call(path.get_file(), 3.2)
	, "green", 9))

	# Flight Logbook (Carnet de vol)
	var lbh := Label.new(); lbh.text = _tr("Flight Logbook (last 15 entries)", "Carnet de vol (15 dernières entrées)", "سجل الطيران (آخر 15 رحلة)", lang); parent.add_child(lbh)
	var lb: Array = school.get("logbook", [])
	if lb.is_empty():
		var el := Label.new(); el.text = _tr("No school flights logged yet.", "Aucun vol école enregistré pour le moment.", "لا توجد رحلات مسجلة بعد.", lang); el.add_theme_color_override("font_color", Color(0.58, 0.68, 0.80)); parent.add_child(el)
	else:
		for i in range(mini(15, lb.size())):
			var e: Dictionary = lb[i]
			var row := Label.new(); row.add_theme_font_size_override("font_size", 9)
			row.add_theme_color_override("font_color", Color(0.32, 0.90, 0.54) if bool(e.get("passed", false)) else Color(0.98, 0.52, 0.52))
			row.text = "%s · %s · %s · %s · %.1fs · %d/100 (%s) %s" % [str(e.get("date", "")), str(e.get("exercise", "")), str(e.get("mode", "")), str(e.get("drone", "")), float(e.get("duration_s", 0.0)), int(e.get("score", 0)), str(e.get("grade", "F")), str(e.get("faults", []))]
			parent.add_child(row)

static func _build_instructor_tab(parent: VBoxContainer, school: Dictionary, lang: String, db, refresh: Callable, show_banner: Callable) -> void:
	var ih := Label.new(); ih.add_theme_font_size_override("font_size", 12)
	ih.text = _tr("Instructor Space — Pilot: %s", "Espace Moniteur — Élève : %s", "مساحة المدرب — المتدرب: %s", lang) % str(db.active_pilot)
	parent.add_child(ih)
	var prof: Dictionary = db.get_profile()
	var nlbl := Label.new(); nlbl.text = _tr("Pedagogical observations:", "Observations pédagogiques :", "ملاحظات المدرب:", lang); parent.add_child(nlbl)
	var ned := LineEdit.new(); ned.text = str(prof.get("instructor_note", "")); parent.add_child(ned)
	parent.add_child(_btn(_tr("SAVE OBSERVATION", "SAUVER OBSERVATION", "حفظ الملاحظة", lang), func():
		db.set_pilot_note(str(db.active_pilot), ned.text)
		show_banner.call(_tr("Saved", "Observation sauvegardée", "تم الحفظ", lang), 2.0)
	, "green", 9))

	var al := Label.new(); al.text = _tr("Assign exercises to student:", "Affecter des exercices à l'élève :", "تعيين تمارين للمتدرب:", lang); parent.add_child(al)
	var ag := GridContainer.new(); ag.columns = 3; ag.add_theme_constant_override("h_separation", 6); ag.add_theme_constant_override("v_separation", 4); parent.add_child(ag)
	var assigns: Array = school.get("assignments", [])
	for ex in SD.exercises:
		var eid := str(ex["id"]); var is_a := assigns.has(eid)
		ag.add_child(_btn(("★ " if is_a else "+ ") + SD.tr_field(ex["title"], lang), func():
			if assigns.has(eid): assigns.erase(eid)
			else: assigns.append(eid)
			school["assignments"] = assigns; db.save_db(); refresh.call()
		, "amber" if is_a else "default", 9))

	var vl := Label.new(); vl.text = _tr("Manually validate modules:", "Valider des modules :", "اعتماد الوحدات يدوياً:", lang); parent.add_child(vl)
	var vg := HBoxContainer.new(); vg.add_theme_constant_override("separation", 6); parent.add_child(vg)
	var val_m: Array = school.get("modules_validated", [])
	for m in SD.modules:
		var mid := str(m["id"]); var ok := val_m.has(mid)
		vg.add_child(_btn(("✓ " if ok else "○ ") + str(m.get("order", "")), func():
			if val_m.has(mid): val_m.erase(mid)
			else: val_m.append(mid)
			school["modules_validated"] = val_m; SE.refresh_badges(school); db.save_db(); refresh.call()
		, "green" if ok else "default", 9))

static func _build_debrief_tab(parent: VBoxContainer, _school: Dictionary, lang: String, refresh: Callable, start_ex: Callable) -> void:
	if last_debrief.is_empty():
		school_tab = "modules"; refresh.call(); return
	var passed := bool(last_debrief.get("passed", false))
	var hc := _card(Color(0.05, 0.16, 0.10) if passed else Color(0.20, 0.06, 0.08), Color(0.24, 0.88, 0.48) if passed else Color(0.96, 0.28, 0.28), 10, 14, 10); parent.add_child(hc)
	var ht := Label.new(); ht.add_theme_font_size_override("font_size", 15)
	ht.text = "%s — %d/100 (%s)" % [_tr("PASSED ✓", "VALIDÉ ✓", "ناجح ✓", lang) if passed else _tr("FAILED ✗", "NON VALIDÉ ✗", "غير مجتاز ✗", lang), int(last_debrief.get("score", 0)), str(last_debrief.get("grade", "F"))]
	hc.add_child(ht)
	for ax in ["precision", "smoothness", "safety", "procedures", "decisions"]:
		var r := HBoxContainer.new(); parent.add_child(r)
		var l := Label.new(); l.text = ax.capitalize(); l.custom_minimum_size = Vector2(100, 0); r.add_child(l)
		var pb := ProgressBar.new(); pb.min_value = 0; pb.max_value = 100; pb.value = int(last_debrief.get(ax, 0)); pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL; r.add_child(pb)
	for fm in last_debrief.get("fault_msgs", []):
		var fl := Label.new(); fl.text = "⛔ " + str(fm); fl.add_theme_color_override("font_color", Color(1.0, 0.36, 0.36)); parent.add_child(fl)
	var rem_id := str(last_debrief.get("remedial", ""))
	if rem_id != "":
		var br := HBoxContainer.new(); parent.add_child(br)
		br.add_child(_btn(_tr("Remedial: ", "Exercice de rattrapage : ", "تمرين تصحيحي: ", lang) + rem_id, func():
			var rex := SD.get_exercise(rem_id)
			if not rex.is_empty(): start_ex.call(rex)
			else: school_tab = "practice"; refresh.call()
		, "amber", 10))
		br.add_child(_btn(_tr("Back to Modules", "Retour aux modules", "العودة للوحدات", lang), func(): school_tab = "modules"; refresh.call(), "default", 10))

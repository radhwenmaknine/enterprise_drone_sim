extends CanvasLayer
## Panneau de réglages graphiques : ouvert depuis le menu Paramètres.

const PATH := "user://graphics_panel.cfg"

var main: Node
var cfg := ConfigFile.new()
var box: VBoxContainer
var panel: PanelContainer
var fps_lbl: Label
var _settings_btn: Button
var _lang_items: Array[Dictionary] = []

func _tr(en: String, fr: String, ar: String) -> String:
	var lg: String = str(I18n.current_lang) if get_node_or_null("/root/I18n") != null else "fr"
	return fr if lg == "fr" else (ar if lg == "ar" else en)

func _init(main_node: Node = null) -> void:
	main = main_node
	layer = 100
	name = "GraphicsPanel"

func _ready() -> void:
	var err := cfg.load(PATH)
	if err != OK:
		cfg = ConfigFile.new()
	panel = PanelContainer.new()
	panel.position = Vector2(20, 70)
	panel.visible = false
	add_child(panel)
	box = VBoxContainer.new()
	box.custom_minimum_size = Vector2(340, 0)
	panel.add_child(box)
	fps_lbl = Label.new()
	box.add_child(fps_lbl)

	_option(_tr("Quality", "Qualité", "الجودة"), "quality", ["low", "med", "ultra"], [_tr("Low", "Bas", "منخفض"), _tr("Medium", "Moyen", "متوسط"), _tr("Ultra", "Ultra", "فائق")], main.graphics_quality, ["Quality", "Qualité", "الجودة"], [["Low", "Bas", "منخفض"], ["Medium", "Moyen", "متوسط"], ["Ultra", "Ultra", "فائق"]])
	_option(_tr("FPS Limit", "Limite FPS", "حد الإطارات"), "fps", [0, 30, 60, 90, 120], [_tr("Unlimited", "Illimité", "غير محدود"), "30", "60", "90", "120"], 0, ["FPS Limit", "Limite FPS", "حد الإطارات"], [["Unlimited", "Illimité", "غير محدود"], ["30", "30", "30"], ["60", "60", "60"], ["90", "90", "90"], ["120", "120", "120"]])
	_option(_tr("3D Resolution", "Résolution 3D", "دقة 3D"), "scale", [0.5, 0.67, 0.75, 0.85, 1.0], ["50 %", "67 %", "75 %", "85 %", "100 %"], 1.0, ["3D Resolution", "Résolution 3D", "دقة 3D"], [])
	_option(_tr("Window", "Fenêtre", "النافذة"), "window", ["full", "1280x720", "1600x900", "1920x1080"], [_tr("Fullscreen", "Plein écran", "ملء الشاشة"), "1280×720", "1600×900", "1920×1080"], "full", ["Window", "Fenêtre", "النافذة"], [["Fullscreen", "Plein écran", "ملء الشاشة"], ["1280×720", "1280×720", "1280×720"], ["1600×900", "1600×900", "1600×900"], ["1920×1080", "1920×1080", "1920×1080"]])
	_check(_tr("VSync", "VSync", "مزامنة عمودية"), "vsync", true, ["VSync", "VSync", "مزامنة عمودية"])
	_check(_tr("Motion Blur", "Flou de mouvement", "ضبابية الحركة"), "blur", main.motion_blur_user_enabled, ["Motion Blur", "Flou de mouvement", "ضبابية الحركة"])
	_check(_tr("Depth of Field", "Profondeur de champ", "عمق المجال"), "dof", main.cam_dof_enabled, ["Depth of Field", "Profondeur de champ", "عمق المجال"])

	var close := Button.new()
	close.text = _tr("Close", "Fermer", "إغلاق")
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(func(): panel.visible = false)
	box.add_child(close)
	_lang_items.append({"kind": "btn", "node": close, "tr": ["Close", "Fermer", "إغلاق"]})
	if get_node_or_null("/root/I18n") != null:
		I18n.lang_changed.connect(func(_l): _refresh_lang())

	# Réapplique les choix enregistrés (la qualité d'abord, elle modifie la résolution)
	for key in ["quality", "fps", "scale", "window", "vsync", "blur", "dof"]:
		if cfg.has_section_key("gfx", key):
			_apply(key, cfg.get_value("gfx", key))

func _option(title: String, key: String, values: Array, names: Array, current: Variant, tr_title: Array = [], tr_names: Array = []) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	for n in names:
		opt.add_item(n)
	opt.select(maxi(0, values.find(cfg.get_value("gfx", key, current))))
	opt.item_selected.connect(func(i: int): _change(key, values[i]))
	row.add_child(lbl)
	row.add_child(opt)
	box.add_child(row)
	if tr_title.size() == 3:
		_lang_items.append({"kind": "lbl", "node": lbl, "tr": tr_title})
	if tr_names.size() == names.size() and tr_names.size() > 0:
		_lang_items.append({"kind": "opt", "node": opt, "tr_names": tr_names})

func _check(title: String, key: String, current: bool, tr_title: Array = []) -> void:
	var c := CheckButton.new()
	c.text = title
	c.focus_mode = Control.FOCUS_NONE
	c.button_pressed = bool(cfg.get_value("gfx", key, current))
	c.toggled.connect(func(on: bool): _change(key, on))
	box.add_child(c)
	if tr_title.size() == 3:
		_lang_items.append({"kind": "btn", "node": c, "tr": tr_title})

func _refresh_lang() -> void:
	for it in _lang_items:
		var k := str(it["kind"])
		if k == "lbl" or k == "btn":
			var tr_a: Array = it["tr"]
			it["node"].text = _tr(str(tr_a[0]), str(tr_a[1]), str(tr_a[2]))
		elif k == "opt":
			var opt: OptionButton = it["node"]
			var tn: Array = it["tr_names"]
			for i in range(mini(opt.item_count, tn.size())):
				var row_t: Array = tn[i]
				opt.set_item_text(i, _tr(str(row_t[0]), str(row_t[1]), str(row_t[2])))
	if _settings_btn != null and is_instance_valid(_settings_btn):
		_settings_btn.text = _tr("Graphics", "Graphismes", "الرسوميات")

func save_setting(key: String, value: Variant) -> void:
	cfg.set_value("gfx", key, value)
	cfg.save(PATH)

func _change(key: String, value: Variant) -> void:
	save_setting(key, value)
	_apply(key, value)
	# Un nouveau préréglage ne doit pas effacer la résolution choisie
	if key == "quality" and cfg.has_section_key("gfx", "scale"):
		_apply("scale", cfg.get_value("gfx", "scale"))

func _apply(key: String, value: Variant) -> void:
	match key:
		"quality":
			main._apply_quality(str(value))
		"fps":
			Engine.max_fps = int(value)
		"scale":
			main.render_scale = float(value)
			main._apply_render_scale()
		"window":
			if str(value) == "full":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			else:
				var s := str(value).split("x")
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				DisplayServer.window_set_size(Vector2i(int(s[0]), int(s[1])))
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if value else DisplayServer.VSYNC_DISABLED)
		"blur":
			main.motion_blur_user_enabled = bool(value)
			main._sync_motion_blur()
		"dof":
			main.cam_dof_enabled = bool(value)

func _process(_delta: float) -> void:
	_add_settings_button()
	if panel.visible:
		fps_lbl.text = "%s — %d FPS" % [_tr("Graphics", "Graphismes", "الرسوميات"), Engine.get_frames_per_second()]

# Ajoute le bouton "Graphismes" dans le menu Paramètres (reconstruit à chaque ouverture)
func _add_settings_button() -> void:
	if main.current_modal != "settings" or not main.modal_root.visible:
		return
	for n in main.modal_root.find_children("*", "Button", true, false):
		if n.text != "Sécurité / Safety" or n.is_queued_for_deletion():
			continue
		var tabs: Node = n.get_parent()
		if tabs.has_meta("gfx_button"):
			return
		tabs.set_meta("gfx_button", true)
		var b := Button.new()
		b.text = _tr("Graphics", "Graphismes", "الرسوميات")
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			main._close_modal()
			panel.visible = true
		)
		_settings_btn = b
		tabs.add_child(b)
		return

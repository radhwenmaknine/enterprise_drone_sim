class_name InputRC
extends RefCounted
## Unified Keyboard + Xbox / Standard / USB VID_0810 / DJI RC input
## Supports per-controller JSON profiles (user://controllers/<guid>_<name>.json),
## hot-plug detection, guided calibration, stick-centering safety, and simulated devices.

const CFG_PATH := "user://rc_config.cfg"
const AnalysisRef := preload("res://scripts/analysis.gd")
const ProfileRef := preload("res://scripts/controller_profile.gd")
const BridgeRef := preload("res://scripts/rc_plus_bridge.gd")

const MAX_RAW_AXES := 10
const MAX_RAW_BTNS := 32

const GUIDED_STEPS := [
	{"id": "rest", "kind": "rest", "label": "Lâchez tous les sticks et molettes au neutre…"},
	{"id": "yaw", "kind": "axis", "label": "LACET (Yaw) : Poussez le stick GAUCHE tout à DROITE →"},
	{"id": "thr", "kind": "axis", "label": "GAZ (Throttle) : Poussez le stick GAUCHE tout en HAUT ↑"},
	{"id": "roll", "kind": "axis", "label": "ROULIS (Roll) : Poussez le stick DROIT tout à DROITE →"},
	{"id": "pitch", "kind": "axis", "label": "TANGAGE (Pitch) : Poussez le stick DROIT tout en HAUT ↑"},
	{"id": "gimbal_wheel", "kind": "axis", "label": "MOLETTE GIMBAL : Tournez la molette caméra (ou Passer)"},
	{"id": "zoom_wheel", "kind": "axis", "label": "MOLETTE ZOOM : Tournez la molette zoom (ou Passer)"},
	{"id": "rth", "kind": "button", "label": "BOUTON RTH : Appuyez sur le bouton RTH (ou Passer)"},
	{"id": "pause", "kind": "button", "label": "BOUTON PAUSE : Appuyez sur le bouton Pause (ou Passer)"},
	{"id": "photo", "kind": "button", "label": "BOUTON PHOTO : Appuyez sur le bouton Photo (ou Passer)"},
	{"id": "rec", "kind": "button", "label": "BOUTON REC : Appuyez sur le bouton REC (ou Passer)"},
	{"id": "modes", "kind": "button", "label": "BOUTON MODES : Appuyez sur le bouton Modes C/N/S (ou Passer)"},
	{"id": "live_test", "kind": "test", "label": "TEST EN DIRECT : Vérifiez les sticks, molettes, boutons et validez !"},
]

var mode := 2 # 1, 2, or 3
var deadzone := 0.08
var expo := 0.35 # Stick curve expo (0.0 = linear, 0.8 = very soft center)
# Per-axis tuning (deadzone, expo & sensitivity)
var dz_axis := {"yaw": 0.08, "thr": 0.08, "roll": 0.08, "pitch": 0.08, "gimbal_wheel": 0.10, "zoom_wheel": 0.10}
var expo_axis := {"yaw": 0.35, "thr": 0.25, "roll": 0.35, "pitch": 0.35, "gimbal_wheel": 0.0, "zoom_wheel": 0.0}
var sens_axis := {"yaw": 1.00, "thr": 1.00, "roll": 1.00, "pitch": 1.00, "gimbal_wheel": 1.00, "zoom_wheel": 1.00}
# Default to standard Xbox / XInput layout (NOT VID_0810 clone!)
var axes := {"yaw": 0, "thr": 1, "roll": 2, "pitch": 3, "gimbal_wheel": -1, "zoom_wheel": -1}
var inv := {"yaw": false, "thr": true, "roll": false, "pitch": true, "gimbal_wheel": false, "zoom_wheel": false}
var trim := {"yaw": 0.0, "thr": 0.0, "roll": 0.0, "pitch": 0.0, "gimbal_wheel": 0.0, "zoom_wheel": 0.0}
var axis_min := {"yaw": -1.0, "thr": -1.0, "roll": -1.0, "pitch": -1.0, "gimbal_wheel": -1.0, "zoom_wheel": -1.0}
var axis_max := {"yaw": 1.0, "thr": 1.0, "roll": 1.0, "pitch": 1.0, "gimbal_wheel": 1.0, "zoom_wheel": 1.0}
var buttons := {"rth": -1, "pause": -1, "photo": -1, "rec": -1, "modes": -1}
var virtual_stick := {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}

var connected_id := ""
var connected_dev := -1
var connected_guid := ""
var connected_info := {}
var connected_known := false
var auto_configured_id := ""
var has_saved_cfg := false

# Per-controller JSON profile state
var active_profile := {}
var active_profile_path := ""
var profile_calibrated := false
var profile_unrecognized := false
var disconnect_failsafe := "hover" # "hover" | "rth"
var pending_profile_choice := {} # {"dev": int, "name": String, "guid": String, "info": Dictionary, "matches": Array}

# Safety: sticks ignored until returned to center after connection
var waiting_for_center := false
var disconnect_failsafe_active := false
var last_flight_had_gamepad := false
var prefer_dji_rc_plus_profile := false

# Legacy 2-step / 4-step wizard
var wiz_mode := ""
var wiz_step := 0 # 0=idle
var wiz_status := ""
var prev_btns := {}

# Full guided calibration state
var guided_active := false
var guided_idx := 0
var guided_phase := "" # "rest" | "move" | "release" | "button" | "test"
var guided_baseline := []
var guided_noise_peak := []
var guided_rest_samples := 0
var guided_detected_ax := -1
var guided_detected_inv := false
var guided_min_seen := 0.0
var guided_max_seen := 0.0
var guided_btn_snapshot := {}
var guided_status := ""
var guided_draft := {}

# Simulated devices for deterministic unit testing
var sim_enabled := false
var sim_devices := {} # dev_id -> {"name": String, "guid": String, "info": Dictionary, "known": bool, "axes": Array[float], "buttons": Array[bool]}

func clear_sim_devices() -> void:
	sim_enabled = false
	sim_devices.clear()
	connected_dev = -1
	connected_id = ""
	connected_guid = ""
	connected_info = {}
	connected_known = false
	active_profile = {}
	active_profile_path = ""
	waiting_for_center = false

func sim_connect(dev_id: int, dev_name: String, guid: String, info: Dictionary = {}, known: bool = false, num_axes: int = 8, num_btns: int = 16) -> Dictionary:
	sim_enabled = true
	var ax_arr: Array[float] = []
	ax_arr.resize(maxi(MAX_RAW_AXES, num_axes))
	ax_arr.fill(0.0)
	var btn_arr: Array[bool] = []
	btn_arr.resize(maxi(MAX_RAW_BTNS, num_btns))
	btn_arr.fill(false)
	sim_devices[dev_id] = {
		"name": dev_name,
		"guid": guid,
		"info": info.duplicate(true),
		"known": known,
		"axes": ax_arr,
		"buttons": btn_arr,
	}
	return on_joy_connection_changed(dev_id, true)

func sim_disconnect(dev_id: int) -> Dictionary:
	if sim_devices.has(dev_id):
		sim_devices.erase(dev_id)
	return on_joy_connection_changed(dev_id, false)

func sim_set_axis(dev_id: int, ax: int, val: float) -> void:
	if sim_devices.has(dev_id):
		var arr: Array = sim_devices[dev_id]["axes"]
		if ax >= 0 and ax < arr.size():
			arr[ax] = clampf(val, -1.0, 1.0)

func sim_set_button(dev_id: int, btn: int, pressed: bool) -> void:
	if sim_devices.has(dev_id):
		var arr: Array = sim_devices[dev_id]["buttons"]
		if btn >= 0 and btn < arr.size():
			arr[btn] = pressed

func _get_connected_joypads() -> Array:
	if sim_enabled:
		var keys := sim_devices.keys()
		keys.sort()
		return keys
	return Input.get_connected_joypads()

func _get_joy_name(dev: int) -> String:
	if sim_enabled and sim_devices.has(dev):
		return str(sim_devices[dev]["name"])
	return Input.get_joy_name(dev)

func _get_joy_guid(dev: int) -> String:
	if sim_enabled and sim_devices.has(dev):
		return str(sim_devices[dev]["guid"])
	return Input.get_joy_guid(dev)

func _get_joy_info(dev: int) -> Dictionary:
	if sim_enabled and sim_devices.has(dev):
		return sim_devices[dev]["info"]
	return Input.get_joy_info(dev)

func _is_joy_known(dev: int) -> bool:
	if sim_enabled and sim_devices.has(dev):
		return bool(sim_devices[dev]["known"])
	return Input.is_joy_known(dev)

func _get_joy_axis(dev: int, ax: int) -> float:
	if ax < 0:
		return 0.0
	if sim_enabled and sim_devices.has(dev):
		var arr: Array = sim_devices[dev]["axes"]
		return float(arr[ax]) if ax < arr.size() else 0.0
	return Input.get_joy_axis(dev, ax)

func _is_joy_button_pressed(dev: int, btn: int) -> bool:
	if btn < 0:
		return false
	if sim_enabled and sim_devices.has(dev):
		var arr: Array = sim_devices[dev]["buttons"]
		return bool(arr[btn]) if btn < arr.size() else false
	return Input.is_joy_button_pressed(dev, btn)

func load_cfg() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		has_saved_cfg = true
		mode = clampi(int(cfg.get_value("rc", "mode", 2)), 1, 3)
		deadzone = float(cfg.get_value("rc", "deadzone", 0.08))
		expo = float(cfg.get_value("rc", "expo", 0.35))
		disconnect_failsafe = str(cfg.get_value("rc", "disconnect_failsafe", "hover"))
		for k in ["yaw", "thr", "roll", "pitch"]:
			axes[k] = int(cfg.get_value("axes", k, axes[k]))
			inv[k] = bool(cfg.get_value("inv", k, inv[k]))
			trim[k] = float(cfg.get_value("trim", k, 0.0))
			dz_axis[k] = float(cfg.get_value("dz_axis", k, deadzone))
			expo_axis[k] = float(cfg.get_value("expo_axis", k, expo))
			sens_axis[k] = float(cfg.get_value("sens_axis", k, 1.0))

func save_cfg() -> void:
	# If a per-controller profile is active, persist to its own JSON file (with backup) instead of overwriting another controller!
	if active_profile_path != "" and not active_profile.is_empty():
		save_active_profile(true)
		return
	var cfg := ConfigFile.new()
	cfg.set_value("rc", "mode", mode)
	cfg.set_value("rc", "deadzone", deadzone)
	cfg.set_value("rc", "expo", expo)
	cfg.set_value("rc", "disconnect_failsafe", disconnect_failsafe)
	for k in ["yaw", "thr", "roll", "pitch"]:
		cfg.set_value("axes", k, axes[k])
		cfg.set_value("inv", k, inv[k])
		cfg.set_value("trim", k, trim[k])
		cfg.set_value("dz_axis", k, dz_axis[k])
		cfg.set_value("expo_axis", k, expo_axis[k])
		cfg.set_value("sens_axis", k, sens_axis[k])
	cfg.save(CFG_PATH)
	has_saved_cfg = true

func apply_profile_dict(p: Dictionary, path: String = "") -> void:
	var norm := ProfileRef.normalize_profile(p)
	active_profile = norm
	active_profile_path = path if path != "" else str(p.get("_path", ""))
	profile_calibrated = bool(norm["calibrated"])
	profile_unrecognized = bool(norm["unrecognized"])
	mode = clampi(int(norm["mode"]), 1, 3)
	deadzone = float(norm["deadzone"])
	expo = float(norm["expo"])
	disconnect_failsafe = str(norm.get("disconnect_failsafe", "hover"))
	var ax_dict: Dictionary = norm["axes"]
	for ak in ax_dict.keys():
		var ac: Dictionary = ax_dict[ak]
		axes[ak] = int(ac.get("index", -1))
		inv[ak] = bool(ac.get("inverted", false))
		trim[ak] = float(ac.get("center", 0.0))
		axis_min[ak] = float(ac.get("min", -1.0))
		axis_max[ak] = float(ac.get("max", 1.0))
		dz_axis[ak] = float(ac.get("deadzone", deadzone))
		expo_axis[ak] = float(ac.get("expo", expo))
		sens_axis[ak] = float(ac.get("sens", 1.0))
	var btn_dict: Dictionary = norm["buttons"]
	for bk in buttons.keys():
		buttons[bk] = int(btn_dict.get(bk, -1))
	has_saved_cfg = true

func export_state_to_profile() -> Dictionary:
	var p := active_profile.duplicate(true) if not active_profile.is_empty() else ProfileRef.create_default_profile(connected_guid, connected_id, connected_info, connected_known, profile_unrecognized)
	p.erase("_path")
	p["mode"] = mode
	p["deadzone"] = deadzone
	p["expo"] = expo
	p["disconnect_failsafe"] = disconnect_failsafe
	p["calibrated"] = profile_calibrated
	p["unrecognized"] = profile_unrecognized
	var ax_dict: Dictionary = p.get("axes", {})
	for ak in ["yaw", "thr", "roll", "pitch", "gimbal_wheel", "zoom_wheel"]:
		ax_dict[ak] = {
			"index": int(axes.get(ak, -1)),
			"inverted": bool(inv.get(ak, false)),
			"center": float(trim.get(ak, 0.0)),
			"min": float(axis_min.get(ak, -1.0)),
			"max": float(axis_max.get(ak, 1.0)),
			"deadzone": float(dz_axis.get(ak, deadzone)),
			"expo": float(expo_axis.get(ak, expo)),
			"sens": float(sens_axis.get(ak, 1.0)),
		}
	p["axes"] = ax_dict
	p["buttons"] = buttons.duplicate(true)
	return p

func save_active_profile(create_backup: bool = true) -> bool:
	if active_profile_path.is_empty():
		return false
	var data := export_state_to_profile()
	var ok := ProfileRef.save_profile(active_profile_path, data, create_backup)
	if ok:
		active_profile = ProfileRef.load_profile(active_profile_path)
	return ok

func scan_connected_devices() -> Dictionary:
	var pads := _get_connected_joypads()
	if pads.is_empty():
		connected_dev = -1
		connected_id = ""
		connected_guid = ""
		connected_info = {}
		connected_known = false
		return {"status": "none"}
	return _attach_device(int(pads[0]))

func on_joy_connection_changed(dev: int, connected: bool) -> Dictionary:
	if connected:
		return _attach_device(dev)
	if dev == connected_dev:
		var had_gp := true
		connected_dev = -1
		connected_id = ""
		connected_guid = ""
		connected_info = {}
		connected_known = false
		auto_configured_id = ""
		waiting_for_center = false
		prev_btns.clear()
		# Check if another pad is still connected
		var pads := _get_connected_joypads()
		if not pads.is_empty():
			return _attach_device(int(pads[0]))
		return {"status": "disconnected", "had_gamepad": had_gp, "failsafe": disconnect_failsafe}
	return {"status": "other_disconnected", "dev": dev}

func _attach_device(dev: int) -> Dictionary:
	var nm := _get_joy_name(dev)
	var guid := _get_joy_guid(dev)
	var jinfo := _get_joy_info(dev)
	var known := _is_joy_known(dev)
	var cls := classify(nm, guid)

	connected_dev = dev
	connected_id = nm
	connected_guid = guid
	connected_info = jinfo.duplicate(true)
	connected_known = known
	auto_configured_id = nm
	prev_btns.clear()
	waiting_for_center = true
	pending_profile_choice = {}

	if prefer_dji_rc_plus_profile and bool(cls["is_xbox"]):
		var rcp_prof := BridgeRef.load_or_create_rc_plus_profile(guid, nm)
		apply_profile_dict(rcp_prof, BridgeRef.RC_PLUS_PROFILE_PATH)
		return {
			"status": "loaded",
			"dev": dev,
			"name": nm,
			"guid": guid,
			"profile_path": active_profile_path,
			"profile": active_profile,
			"calibrated": true,
			"unrecognized": false,
			"classify": cls,
		}

	var matches := ProfileRef.find_matching_profiles(guid, nm, jinfo)
	# Also check if two indistinguishable physical pads are connected simultaneously
	var pads := _get_connected_joypads()
	var same_hw_count := 0
	for pdev in pads:
		if _get_joy_guid(int(pdev)) == guid and _get_joy_name(int(pdev)) == nm:
			same_hw_count += 1

	if matches.size() > 1 or (same_hw_count > 1 and matches.size() >= 1):
		pending_profile_choice = {
			"dev": dev,
			"name": nm,
			"guid": guid,
			"info": jinfo.duplicate(true),
			"matches": matches,
			"indistinguishable": true,
		}
		# Temporarily hold sticks until user selects profile
		profile_calibrated = false
		return {"status": "choose_profile", "dev": dev, "name": nm, "guid": guid, "matches": matches, "classify": cls}

	if matches.size() == 1:
		var chosen: Dictionary = matches[0]
		apply_profile_dict(chosen, str(chosen.get("_path", "")))
		return {
			"status": "loaded",
			"dev": dev,
			"name": nm,
			"guid": guid,
			"profile_path": active_profile_path,
			"profile": active_profile,
			"calibrated": profile_calibrated,
			"unrecognized": profile_unrecognized,
			"classify": cls,
		}

	# New controller: create dedicated JSON profile and request calibration
	var is_unrecognized := (not known) and (not bool(cls["is_dji"])) and (not bool(cls["is_0810"])) and (not bool(cls["is_xbox"])) and (not bool(cls["is_radio"]))
	var new_prof := ProfileRef.create_default_profile(guid, nm, jinfo, known, is_unrecognized)
	if not is_unrecognized:
		# Pre-fill standard preset ONLY for recognized controller families, still mark calibrated=false so wizard confirms
		if bool(cls["is_0810"]) and not known:
			new_prof["axes"]["yaw"]["index"] = 0; new_prof["axes"]["yaw"]["inverted"] = false
			new_prof["axes"]["thr"]["index"] = 1; new_prof["axes"]["thr"]["inverted"] = true
			new_prof["axes"]["roll"]["index"] = 5; new_prof["axes"]["roll"]["inverted"] = false
			new_prof["axes"]["pitch"]["index"] = 2; new_prof["axes"]["pitch"]["inverted"] = true
		else:
			new_prof["axes"]["yaw"]["index"] = 0; new_prof["axes"]["yaw"]["inverted"] = false
			new_prof["axes"]["thr"]["index"] = 1; new_prof["axes"]["thr"]["inverted"] = true
			new_prof["axes"]["roll"]["index"] = 2; new_prof["axes"]["roll"]["inverted"] = false
			new_prof["axes"]["pitch"]["index"] = 3; new_prof["axes"]["pitch"]["inverted"] = true
	var new_path := ProfileRef.unique_profile_path(guid, nm)
	ProfileRef.save_profile(new_path, new_prof, false)
	apply_profile_dict(ProfileRef.load_profile(new_path), new_path)
	return {
		"status": "new_needs_calibration",
		"dev": dev,
		"name": nm,
		"guid": guid,
		"profile_path": new_path,
		"profile": active_profile,
		"unrecognized": is_unrecognized,
		"classify": cls,
	}

func select_profile_for_device(path: String) -> bool:
	var p := ProfileRef.load_profile(path)
	if p.is_empty():
		return false
	apply_profile_dict(p, path)
	pending_profile_choice = {}
	waiting_for_center = true
	return true

func ensure_dji_rc_plus_profile() -> bool:
	if connected_dev < 0:
		return false
	var cls := classify(connected_id, connected_guid)
	if not bool(cls["is_xbox"]):
		return false
	if active_profile_path == BridgeRef.RC_PLUS_PROFILE_PATH:
		return true
	var rcp_prof := BridgeRef.load_or_create_rc_plus_profile(connected_guid, connected_id)
	apply_profile_dict(rcp_prof, BridgeRef.RC_PLUS_PROFILE_PATH)
	return true

func apply_preset_xbox() -> void:
	mode = 2
	axes["yaw"] = 0; axes["thr"] = 1; axes["roll"] = 2; axes["pitch"] = 3
	inv["yaw"] = false; inv["thr"] = true; inv["roll"] = false; inv["pitch"] = true
	for k in ["yaw", "thr", "roll", "pitch"]:
		axis_min[k] = -1.0; axis_max[k] = 1.0; trim[k] = 0.0
	profile_unrecognized = false
	save_cfg()

func apply_preset_0810() -> void:
	# Fixed layout for VID_0810 USB gamepads where right stick is rotated 90 deg
	mode = 2
	axes["yaw"] = 0; axes["thr"] = 1; axes["roll"] = 5; axes["pitch"] = 2
	inv["yaw"] = false; inv["thr"] = true; inv["roll"] = false; inv["pitch"] = true
	for k in ["yaw", "thr", "roll", "pitch"]:
		axis_min[k] = -1.0; axis_max[k] = 1.0; trim[k] = 0.0
	profile_unrecognized = false
	save_cfg()

func swap_right_stick() -> void:
	var tmp_a: int = int(axes["roll"])
	axes["roll"] = int(axes["pitch"])
	axes["pitch"] = tmp_a
	var tmp_i: bool = bool(inv["roll"])
	inv["roll"] = bool(inv["pitch"])
	inv["pitch"] = tmp_i
	save_cfg()

func classify(name_str: String, guid_str: String = "") -> Dictionary:
	var s := name_str.to_lower()
	var g := guid_str.to_lower()
	var is_dji := s.contains("dji") or s.contains("2ca3") or g.contains("a32c") or s.contains("rc plus") or s.contains("rc pro") or s.contains("rc-n") or s.contains("fpv controller")
	var is_0810 := s.contains("0810") or g.contains("10080000") or s.contains("twin usb") or s.contains("microntek") or s.contains("ps1 controller")
	var is_xbox := s.contains("xbox") or s.contains("xinput") or s.contains("045e") or g.contains("5e040000") or s.contains("vigem") or s.contains("controller") or s.contains("gamepad")
	var is_radio := is_dji or s.contains("radiomaster") or s.contains("edgetx") or s.contains("opentx") or s.contains("frsky") or s.contains("tango") or s.contains("vjoy") or s.contains("tbs")
	var model := "rcpro"
	if s.contains("rc plus") or s.contains("m30") or s.contains("m350"):
		model = "rcplus"
	elif s.contains("rc 2") or s.contains("rc-n") or s.contains("dji rc"):
		model = "dji_rc"
	return {"is_dji": is_dji, "is_0810": is_0810, "is_xbox": is_xbox and not is_radio, "is_radio": is_radio, "model": model}

func auto_configure_device(dev: int) -> Dictionary:
	var nm := _get_joy_name(dev)
	var guid := _get_joy_guid(dev)
	var known := _is_joy_known(dev)
	var info := classify(nm, guid)
	if nm != auto_configured_id:
		auto_configured_id = nm
		if active_profile_path.is_empty():
			if known:
				if not has_saved_cfg or (int(axes["roll"]) == 5 and int(axes["pitch"]) == 2):
					apply_preset_xbox()
			elif info["is_0810"]:
				apply_preset_0810()
			elif info["is_xbox"] or info["is_radio"]:
				if not has_saved_cfg:
					apply_preset_xbox()
	return info

func start_right_stick_wizard() -> void:
	wiz_mode = "right"
	wiz_step = 1
	wiz_status = "Étape 1/2 : Poussez le stick DROIT tout à DROITE →"

func start_full_wizard() -> void:
	wiz_mode = "full"
	wiz_step = 1
	wiz_status = "Étape 1/4 : Poussez le stick GAUCHE tout à DROITE →"

func cancel_wizard() -> void:
	wiz_mode = ""
	wiz_step = 0
	wiz_status = ""

# --- Full Guided Calibration Wizard ---

func start_guided_calibration() -> void:
	guided_active = true
	guided_idx = 0
	guided_phase = "rest"
	guided_rest_samples = 0
	guided_baseline = []
	guided_noise_peak = []
	guided_baseline.resize(MAX_RAW_AXES)
	guided_noise_peak.resize(MAX_RAW_AXES)
	guided_baseline.fill(0.0)
	guided_noise_peak.fill(0.0)
	guided_detected_ax = -1
	guided_detected_inv = false
	guided_min_seen = 0.0
	guided_max_seen = 0.0
	guided_draft = export_state_to_profile()
	guided_status = "Étape 1/%d : %s" % [GUIDED_STEPS.size(), GUIDED_STEPS[0]["label"]]

func cancel_guided_calibration() -> void:
	guided_active = false
	guided_idx = 0
	guided_phase = ""
	guided_status = ""
	guided_draft = {}

func skip_calibration_step() -> void:
	if not guided_active or guided_idx >= GUIDED_STEPS.size():
		return
	var st: Dictionary = GUIDED_STEPS[guided_idx]
	var sid := str(st["id"])
	var kind := str(st["kind"])
	if kind == "axis":
		guided_draft["axes"][sid]["index"] = -1
	elif kind == "button":
		guided_draft["buttons"][sid] = -1
	_advance_guided_step()

func confirm_guided_calibration() -> bool:
	if not guided_active:
		return false
	guided_draft["calibrated"] = true
	guided_draft["unrecognized"] = false
	guided_draft["mode"] = mode
	guided_draft["deadzone"] = deadzone
	guided_draft["expo"] = expo
	if active_profile_path.is_empty():
		active_profile_path = ProfileRef.unique_profile_path(connected_guid, connected_id)
	var ok := ProfileRef.save_profile(active_profile_path, guided_draft, true)
	if ok:
		apply_profile_dict(ProfileRef.load_profile(active_profile_path), active_profile_path)
		waiting_for_center = true
	guided_active = false
	guided_phase = ""
	guided_status = "✅ Calibration enregistrée !" if ok else "❌ Erreur d'enregistrement"
	return ok

func current_guided_step() -> Dictionary:
	if not guided_active or guided_idx < 0 or guided_idx >= GUIDED_STEPS.size():
		return {}
	return GUIDED_STEPS[guided_idx]

func _advance_guided_step() -> void:
	guided_idx += 1
	guided_detected_ax = -1
	guided_detected_inv = false
	guided_min_seen = 0.0
	guided_max_seen = 0.0
	if guided_idx >= GUIDED_STEPS.size():
		guided_idx = GUIDED_STEPS.size() - 1
	var st: Dictionary = GUIDED_STEPS[guided_idx]
	var kind := str(st["kind"])
	if kind == "axis":
		guided_phase = "move"
	elif kind == "button":
		guided_phase = "button"
		guided_btn_snapshot.clear()
		if connected_dev >= 0:
			for b in range(MAX_RAW_BTNS):
				guided_btn_snapshot[b] = _is_joy_button_pressed(connected_dev, b)
	elif kind == "test":
		guided_phase = "test"
		# Apply draft live for immediate test before validation!
		apply_profile_dict(guided_draft, active_profile_path)
		waiting_for_center = false
	guided_status = "Étape %d/%d : %s" % [guided_idx + 1, GUIDED_STEPS.size(), str(st["label"])]

func _step_guided(dev: int) -> void:
	if not guided_active or dev < 0:
		return
	var st := current_guided_step()
	if st.is_empty():
		return
	var sid := str(st["id"])
	var kind := str(st["kind"])

	if kind == "rest":
		if guided_rest_samples == 0:
			for a in range(MAX_RAW_AXES):
				guided_baseline[a] = _get_joy_axis(dev, a)
				guided_noise_peak[a] = 0.0
		else:
			for a in range(MAX_RAW_AXES):
				var v := _get_joy_axis(dev, a)
				var base := float(guided_baseline[a])
				guided_baseline[a] = lerpf(base, v, 0.25)
				guided_noise_peak[a] = maxf(float(guided_noise_peak[a]), absf(v - base))
		guided_rest_samples += 1
		if guided_rest_samples >= 12:
			_advance_guided_step()
		return

	if kind == "axis":
		if guided_phase == "move":
			var best_ax := -1
			var best_delta := 0.0
			var best_raw := 0.0
			for a in range(MAX_RAW_AXES):
				var raw := _get_joy_axis(dev, a)
				var base := float(guided_baseline[a]) if a < guided_baseline.size() else 0.0
				var d := raw - base
				if absf(d) > absf(best_delta):
					best_delta = d
					best_ax = a
					best_raw = raw
			if best_ax >= 0 and absf(best_delta) > 0.55:
				guided_detected_ax = best_ax
				guided_detected_inv = best_delta < 0.0
				guided_min_seen = minf(float(guided_baseline[best_ax]), best_raw)
				guided_max_seen = maxf(float(guided_baseline[best_ax]), best_raw)
				guided_phase = "release"
				guided_status = "✓ %s = Ax%d%s — relâchez au centre (ou bougez au min/max)…" % [sid.to_upper(), best_ax, " (INV)" if guided_detected_inv else ""]
		elif guided_phase == "release":
			var cur := _get_joy_axis(dev, guided_detected_ax)
			var base := float(guided_baseline[guided_detected_ax]) if guided_detected_ax < guided_baseline.size() else 0.0
			guided_min_seen = minf(guided_min_seen, cur)
			guided_max_seen = maxf(guided_max_seen, cur)
			if absf(cur - base) < 0.22:
				var noise := float(guided_noise_peak[guided_detected_ax]) if guided_detected_ax < guided_noise_peak.size() else 0.02
				var auto_dz := clampf(maxf(0.05, noise + 0.03), 0.04, 0.20)
				# Ensure reasonable limits around center
				var mn := minf(guided_min_seen, base - 0.5) if absf(guided_min_seen - base) < 0.2 else guided_min_seen
				var mx := maxf(guided_max_seen, base + 0.5) if absf(guided_max_seen - base) < 0.2 else guided_max_seen
				var ac: Dictionary = guided_draft["axes"][sid]
				ac["index"] = guided_detected_ax
				ac["inverted"] = guided_detected_inv
				ac["center"] = clampf(base, -0.95, 0.95)
				ac["min"] = clampf(mn, -1.0, -0.1)
				ac["max"] = clampf(mx, 0.1, 1.0)
				ac["deadzone"] = auto_dz
				_advance_guided_step()
		return

	if kind == "button":
		for b in range(MAX_RAW_BTNS):
			var p := _is_joy_button_pressed(dev, b)
			var was := bool(guided_btn_snapshot.get(b, false))
			guided_btn_snapshot[b] = p
			if p and not was:
				guided_draft["buttons"][sid] = b
				_advance_guided_step()
				return

func center_trim() -> bool:
	if connected_dev < 0:
		return false
	for k in ["yaw", "thr", "roll", "pitch"]:
		var ax := int(axes.get(k, -1))
		if ax >= 0:
			trim[k] = _get_joy_axis(connected_dev, ax)
	save_cfg()
	return true

func rumble(weak: float = 0.35, strong: float = 0.25, dur: float = 0.12) -> void:
	if connected_dev >= 0 and not sim_enabled:
		Input.start_joy_vibration(connected_dev, weak, strong, dur)

func _step_wizard(dev: int) -> void:
	if wiz_step == 0:
		return
	var best_idx := -1
	var best_val := 0.0
	for a in range(MAX_RAW_AXES):
		var v := _get_joy_axis(dev, a)
		if absf(v) > absf(best_val):
			best_val = v
			best_idx = a
	if wiz_mode == "full":
		# 4-step calibration matching test_manette.html
		if wiz_step == 1 and absf(best_val) > 0.65:
			axes["yaw"] = best_idx; inv["yaw"] = best_val < 0.0; wiz_step = 2
			wiz_status = "✓ Yaw=Ax%d%s — relâchez le stick gauche…" % [best_idx, " (INV)" if inv["yaw"] else ""]
		elif wiz_step == 2 and absf(best_val) < 0.25:
			wiz_step = 3; wiz_status = "Étape 2/4 : Poussez le stick GAUCHE tout en HAUT ↑"
		elif wiz_step == 3 and absf(best_val) > 0.65 and best_idx != int(axes["yaw"]):
			axes["thr"] = best_idx; inv["thr"] = best_val < 0.0; wiz_step = 4
			wiz_status = "✓ Throttle=Ax%d%s — relâchez le stick gauche…" % [best_idx, " (INV)" if inv["thr"] else ""]
		elif wiz_step == 4 and absf(best_val) < 0.25:
			wiz_step = 5; wiz_status = "Étape 3/4 : Poussez le stick DROIT tout à DROITE →"
		elif wiz_step == 5 and absf(best_val) > 0.65:
			axes["roll"] = best_idx; inv["roll"] = best_val < 0.0; wiz_step = 6
			wiz_status = "✓ Roll=Ax%d%s — relâchez le stick droit…" % [best_idx, " (INV)" if inv["roll"] else ""]
		elif wiz_step == 6 and absf(best_val) < 0.25:
			wiz_step = 7; wiz_status = "Étape 4/4 : Poussez le stick DROIT tout en HAUT ↑"
		elif wiz_step == 7 and absf(best_val) > 0.65 and best_idx != int(axes["roll"]):
			axes["pitch"] = best_idx; inv["pitch"] = best_val < 0.0; wiz_step = 0; wiz_mode = ""
			profile_calibrated = true; profile_unrecognized = false
			save_cfg()
			wiz_status = "✅ Calibré ! Y=Ax%d%s · T=Ax%d%s · R=Ax%d%s · P=Ax%d%s" % [
				axes["yaw"], " INV" if inv["yaw"] else "",
				axes["thr"], " INV" if inv["thr"] else "",
				axes["roll"], " INV" if inv["roll"] else "",
				axes["pitch"], " INV" if inv["pitch"] else "",
			]
	else:
		# 2-step right-stick wizard matching src/app.js
		if wiz_step == 1 and absf(best_val) > 0.65:
			axes["roll"] = best_idx
			inv["roll"] = best_val < 0.0
			wiz_step = 2
			wiz_status = "✓ Droite détectée : Ax%d (inv=%s) — relâchez…" % [best_idx, str(inv["roll"])]
		elif wiz_step == 2 and absf(best_val) < 0.25:
			wiz_step = 3
			wiz_status = "Étape 2/2 : Poussez le stick DROIT tout en HAUT (avant) ↑"
		elif wiz_step == 3 and absf(best_val) > 0.65 and best_idx != int(axes["roll"]):
			axes["pitch"] = best_idx
			inv["pitch"] = best_val < 0.0
			wiz_step = 0; wiz_mode = ""
			profile_calibrated = true; profile_unrecognized = false
			save_cfg()
			wiz_status = "✅ Stick droit calibré ! R=Ax%d%s · P=Ax%d%s" % [
				axes["roll"], " INV" if inv["roll"] else "",
				axes["pitch"], " INV" if inv["pitch"] else "",
			]

func _check_sticks_centered(dev: int) -> bool:
	for k in ["yaw", "thr", "roll", "pitch"]:
		var ax := int(axes.get(k, -1))
		if ax < 0:
			continue
		var norm := _normalize_raw_axis(dev, k)
		if absf(norm) > 0.15:
			return false
	return true

func poll_sticks(modal_open: bool = false) -> Dictionary:
	var lx := 0.0; var ly := 0.0; var rx := 0.0; var ry := 0.0
	if not modal_open:
		if Input.is_physical_key_pressed(KEY_A): lx -= 1.0
		if Input.is_physical_key_pressed(KEY_D): lx += 1.0
		if Input.is_physical_key_pressed(KEY_W): ly += 1.0
		if Input.is_physical_key_pressed(KEY_S): ly -= 1.0
		if Input.is_physical_key_pressed(KEY_LEFT): rx -= 1.0
		if Input.is_physical_key_pressed(KEY_RIGHT): rx += 1.0
		if Input.is_physical_key_pressed(KEY_UP): ry += 1.0
		if Input.is_physical_key_pressed(KEY_DOWN): ry -= 1.0

	var pads := _get_connected_joypads()
	var gp_active := pads.size() > 0
	var gp_name := ""
	var yaw := 0.0; var thr := 0.0; var roll := 0.0; var pitch := 0.0
	if gp_active:
		if connected_dev < 0 or not (connected_dev in pads):
			_attach_device(int(pads[0]))
		gp_name = connected_id.substr(0, 18)
		if guided_active:
			_step_guided(connected_dev)
		else:
			_step_wizard(connected_dev)

		if waiting_for_center and pending_profile_choice.is_empty():
			if _check_sticks_centered(connected_dev):
				waiting_for_center = false

		var allow_gp := (not waiting_for_center) and pending_profile_choice.is_empty() and (not profile_unrecognized or profile_calibrated)
		if allow_gp:
			yaw = _read_ax(connected_dev, "yaw")
			thr = _read_ax(connected_dev, "thr")
			roll = _read_ax(connected_dev, "roll")
			pitch = _read_ax(connected_dev, "pitch")
			if mode == 1:
				if absf(yaw) > absf(lx): lx = yaw
				if absf(pitch) > absf(ly): ly = pitch
				if absf(roll) > absf(rx): rx = roll
				if absf(thr) > absf(ry): ry = thr
			elif mode == 3:
				if absf(roll) > absf(lx): lx = roll
				if absf(pitch) > absf(ly): ly = pitch
				if absf(yaw) > absf(rx): rx = yaw
				if absf(thr) > absf(ry): ry = thr
			else:
				if absf(yaw) > absf(lx): lx = yaw
				if absf(thr) > absf(ly): ly = thr
				if absf(roll) > absf(rx): rx = roll
				if absf(pitch) > absf(ry): ry = pitch
	else:
		connected_dev = -1
		connected_id = ""
		connected_guid = ""
		auto_configured_id = ""

	# Merge draggable on-screen DJI RC sticks according to Stick Mode (1, 2, or 3)
	var vlx := float(virtual_stick["lx"]); var vly := float(virtual_stick["ly"])
	var vrx := float(virtual_stick["rx"]); var vry := float(virtual_stick["ry"])
	if absf(vlx) + absf(vly) + absf(vrx) + absf(vry) > 0.001:
		if mode == 1:
			if absf(vlx) > absf(lx): lx = vlx
			if absf(vry) > absf(ly): ly = vry
			if absf(vrx) > absf(rx): rx = vrx
			if absf(vly) > absf(ry): ry = vly
		elif mode == 3:
			if absf(vrx) > absf(lx): lx = vrx
			if absf(vry) > absf(ly): ly = vry
			if absf(vlx) > absf(rx): rx = vlx
			if absf(vly) > absf(ry): ry = vly
		else:
			if absf(vlx) > absf(lx): lx = vlx
			if absf(vly) > absf(ly): ly = vly
			if absf(vrx) > absf(rx): rx = vrx
			if absf(vry) > absf(ry): ry = vry

	return {
		"lx": lx, "ly": ly, "rx": rx, "ry": ry,
		"yaw": yaw, "thr": thr, "roll": roll, "pitch": pitch,
		"gamepad": gp_active, "gp_name": gp_name,
		"waiting_center": waiting_for_center,
		"unrecognized": profile_unrecognized and not profile_calibrated,
	}

func _normalize_raw_axis(dev: int, key: String) -> float:
	var ax := int(axes.get(key, -1))
	if ax < 0:
		return 0.0
	var raw := _get_joy_axis(dev, ax)
	var ctr := float(trim.get(key, 0.0))
	var mn := float(axis_min.get(key, -1.0))
	var mx := float(axis_max.get(key, 1.0))
	if raw >= ctr:
		var span_hi := maxf(0.05, mx - ctr)
		return clampf((raw - ctr) / span_hi, 0.0, 1.0)
	var span_lo := maxf(0.05, ctr - mn)
	return clampf((raw - ctr) / span_lo, -1.0, 0.0)

func _read_ax(dev: int, key: String) -> float:
	var ax := int(axes.get(key, -1))
	if ax < 0:
		return 0.0
	var dz_k := float(dz_axis.get(key, deadzone))
	var ex_k := float(expo_axis.get(key, expo))
	var sn_k := clampf(float(sens_axis.get(key, 1.0)), 0.35, 1.60)
	var norm := _normalize_raw_axis(dev, key)
	return clampf(AnalysisRef.shape_axis(norm, dz_k, ex_k, 0.0, bool(inv.get(key, false))) * sn_k, -1.0, 1.0)

func get_calibrated_wheels() -> Dictionary:
	if connected_dev < 0 or waiting_for_center or not pending_profile_choice.is_empty():
		return {"gimbal": 0.0, "zoom": 0.0}
	return {
		"gimbal": _read_ax(connected_dev, "gimbal_wheel"),
		"zoom": _read_ax(connected_dev, "zoom_wheel"),
	}

func raw_axes_text() -> String:
	if connected_dev < 0:
		return "Aucune manette USB détectée — bougez un stick ou branchez votre manette."
	var parts: Array[String] = []
	for a in range(MAX_RAW_AXES):
		parts.append("Ax%d=%.2f" % [a, _get_joy_axis(connected_dev, a)])
	return "Axes bruts : " + "  ".join(parts)

func get_raw_axes_array(count: int = MAX_RAW_AXES) -> Array[float]:
	var out: Array[float] = []
	for a in range(count):
		out.append(_get_joy_axis(connected_dev, a) if connected_dev >= 0 else 0.0)
	return out

func get_raw_buttons_array(count: int = MAX_RAW_BTNS) -> Array[bool]:
	var out: Array[bool] = []
	for b in range(count):
		out.append(_is_joy_button_pressed(connected_dev, b) if connected_dev >= 0 else false)
	return out

func get_device_details() -> Dictionary:
	if connected_dev < 0:
		return {"connected": false}
	return {
		"connected": true,
		"dev": connected_dev,
		"name": connected_id,
		"guid": connected_guid,
		"known": connected_known,
		"info": connected_info.duplicate(true),
		"profile_path": active_profile_path,
		"profile_name": str(active_profile.get("profile_name", connected_id)),
		"calibrated": profile_calibrated,
		"unrecognized": profile_unrecognized,
		"waiting_center": waiting_for_center,
	}

func get_mapped_axes_dict() -> Dictionary:
	if connected_dev < 0:
		return {"yaw": 0.0, "thr": 0.0, "roll": 0.0, "pitch": 0.0, "gimbal_wheel": 0.0, "zoom_wheel": 0.0}
	return {
		"yaw": _read_ax(connected_dev, "yaw"),
		"thr": _read_ax(connected_dev, "thr"),
		"roll": _read_ax(connected_dev, "roll"),
		"pitch": _read_ax(connected_dev, "pitch"),
		"gimbal_wheel": _read_ax(connected_dev, "gimbal_wheel"),
		"zoom_wheel": _read_ax(connected_dev, "zoom_wheel"),
	}

func poll_pressed_buttons() -> Array[int]:
	var edges: Array[int] = []
	if connected_dev < 0:
		return edges
	for b in range(MAX_RAW_BTNS):
		var p := _is_joy_button_pressed(connected_dev, b)
		var was := bool(prev_btns.get(b, false))
		if p and not was:
			edges.append(b)
		prev_btns[b] = p
	return edges

func poll_mapped_actions(pressed_edges: Array[int]) -> Array[String]:
	var acts: Array[String] = []
	if not pending_profile_choice.is_empty():
		return acts
	for b in pressed_edges:
		for act_k in buttons.keys():
			if int(buttons[act_k]) == b:
				acts.append(str(act_k))
	return acts

func has_any_custom_button() -> bool:
	for act_k in buttons.keys():
		if int(buttons[act_k]) >= 0:
			return true
	return false

func is_button_down(b: int) -> bool:
	if connected_dev < 0:
		return false
	return _is_joy_button_pressed(connected_dev, b)

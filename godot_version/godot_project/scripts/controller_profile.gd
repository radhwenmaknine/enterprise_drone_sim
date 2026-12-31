class_name ControllerProfile
extends RefCounted
## Per-controller JSON profile storage, sanitization, backups, and import/export.
## Profiles are stored in user://controllers/<guid>_<clean_name>.json.

const PROFILES_DIR := "user://controllers"
const BACKUPS_DIR := "user://controllers/backups"
const SCHEMA_VERSION := 1

static func sanitize_name(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	var out := ""
	var prev_us := false
	for i in range(s.length()):
		var c := s.unicode_at(i)
		var is_alnum := (c >= 97 and c <= 122) or (c >= 48 and c <= 57)
		if is_alnum:
			out += char(c)
			prev_us = false
		elif not prev_us and out.length() > 0:
			out += "_"
			prev_us = true
	while out.ends_with("_"):
		out = out.substr(0, out.length() - 1)
	if out.is_empty():
		return "unknown"
	return out.substr(0, 48)

static func sanitize_guid(raw: String) -> String:
	var s := raw.strip_edges().to_lower()
	var out := ""
	for i in range(s.length()):
		var c := s.unicode_at(i)
		if (c >= 97 and c <= 122) or (c >= 48 and c <= 57):
			out += char(c)
	return "noguid" if out.is_empty() else out.substr(0, 32)

static func make_profile_id(guid: String, dev_name: String) -> String:
	return "%s_%s" % [sanitize_guid(guid), sanitize_name(dev_name)]

static func profile_path_for(guid: String, dev_name: String, suffix: String = "") -> String:
	var pid := make_profile_id(guid, dev_name)
	if suffix != "":
		pid += "_" + sanitize_name(suffix)
	return "%s/%s.json" % [PROFILES_DIR, pid]

static func ensure_dirs() -> void:
	DirAccess.make_dir_recursive_absolute(PROFILES_DIR)
	DirAccess.make_dir_recursive_absolute(BACKUPS_DIR)

static func default_axis_cfg(idx: int = -1, inverted: bool = false, dz: float = 0.08, expo_val: float = 0.35) -> Dictionary:
	return {
		"index": idx,
		"inverted": inverted,
		"center": 0.0,
		"min": -1.0,
		"max": 1.0,
		"deadzone": dz,
		"expo": expo_val,
		"sens": 1.0,
	}

static func create_default_profile(guid: String, dev_name: String, joy_info: Dictionary = {}, known: bool = false, unrecognized: bool = false) -> Dictionary:
	var pid := make_profile_id(guid, dev_name)
	return {
		"version": SCHEMA_VERSION,
		"profile_id": pid,
		"profile_name": dev_name if dev_name.strip_edges() != "" else "USB Controller",
		"guid": guid,
		"device_name": dev_name,
		"joy_info": joy_info.duplicate(true),
		"known": known,
		"calibrated": false,
		"unrecognized": unrecognized,
		"mode": 2,
		"deadzone": 0.08,
		"expo": 0.35,
		"disconnect_failsafe": "hover",
		"axes": {
			"yaw": default_axis_cfg(-1, false, 0.08, 0.35),
			"thr": default_axis_cfg(-1, false, 0.08, 0.25),
			"roll": default_axis_cfg(-1, false, 0.08, 0.35),
			"pitch": default_axis_cfg(-1, false, 0.08, 0.35),
			"gimbal_wheel": default_axis_cfg(-1, false, 0.10, 0.0),
			"zoom_wheel": default_axis_cfg(-1, false, 0.10, 0.0),
		},
		"buttons": {
			"rth": -1,
			"pause": -1,
			"photo": -1,
			"rec": -1,
			"modes": -1,
		},
		"updated_at": Time.get_datetime_string_from_system(false, true),
	}

static func normalize_profile(data: Dictionary) -> Dictionary:
	var guid := str(data.get("guid", ""))
	var dev_name := str(data.get("device_name", data.get("profile_name", "USB Controller")))
	var base := create_default_profile(guid, dev_name, data.get("joy_info", {}), bool(data.get("known", false)), bool(data.get("unrecognized", false)))
	base["version"] = int(data.get("version", SCHEMA_VERSION))
	base["profile_id"] = str(data.get("profile_id", base["profile_id"]))
	base["profile_name"] = str(data.get("profile_name", base["profile_name"]))
	base["calibrated"] = bool(data.get("calibrated", false))
	base["mode"] = clampi(int(data.get("mode", 2)), 1, 3)
	base["deadzone"] = clampf(float(data.get("deadzone", 0.08)), 0.0, 0.35)
	base["expo"] = clampf(float(data.get("expo", 0.35)), 0.0, 0.85)
	var fs := str(data.get("disconnect_failsafe", "hover"))
	base["disconnect_failsafe"] = fs if fs in ["hover", "rth"] else "hover"

	var src_axes: Dictionary = data.get("axes", {})
	var dst_axes: Dictionary = base["axes"]
	for ak in dst_axes.keys():
		if src_axes.has(ak) and src_axes[ak] is Dictionary:
			var sa: Dictionary = src_axes[ak]
			var da: Dictionary = dst_axes[ak]
			da["index"] = int(sa.get("index", da["index"]))
			da["inverted"] = bool(sa.get("inverted", da["inverted"]))
			da["center"] = clampf(float(sa.get("center", 0.0)), -0.95, 0.95)
			da["min"] = clampf(float(sa.get("min", -1.0)), -1.0, 0.0)
			da["max"] = clampf(float(sa.get("max", 1.0)), 0.0, 1.0)
			da["deadzone"] = clampf(float(sa.get("deadzone", base["deadzone"])), 0.0, 0.35)
			da["expo"] = clampf(float(sa.get("expo", base["expo"])), 0.0, 0.85)
			da["sens"] = clampf(float(sa.get("sens", 1.0)), 0.35, 1.60)
	var src_btns: Dictionary = data.get("buttons", {})
	var dst_btns: Dictionary = base["buttons"]
	for bk in dst_btns.keys():
		if src_btns.has(bk):
			dst_btns[bk] = int(src_btns[bk])
	base["updated_at"] = str(data.get("updated_at", base["updated_at"]))
	return base

static func backup_profile(path: String) -> String:
	if path.is_empty() or not FileAccess.file_exists(path):
		return ""
	ensure_dirs()
	var content := FileAccess.get_file_as_string(path)
	if content.is_empty():
		return ""
	var fname := path.get_file().get_basename()
	var ts := str(Time.get_unix_time_from_system()).replace(".", "_")
	var bak_path := "%s/%s_%s.bak.json" % [BACKUPS_DIR, fname, ts]
	var suffix := 1
	while FileAccess.file_exists(bak_path):
		bak_path = "%s/%s_%s_%d.bak.json" % [BACKUPS_DIR, fname, ts, suffix]
		suffix += 1
	var f := FileAccess.open(bak_path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(content)
	f.close()
	return bak_path

static func save_profile(path: String, data: Dictionary, create_backup: bool = true) -> bool:
	if path.is_empty():
		return false
	ensure_dirs()
	if create_backup and FileAccess.file_exists(path):
		backup_profile(path)
	var norm := normalize_profile(data)
	norm["updated_at"] = Time.get_datetime_string_from_system(false, true)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(norm, "\t"))
	f.close()
	return true

static func load_profile(path: String) -> Dictionary:
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var txt := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return {}
	var norm := normalize_profile(parsed as Dictionary)
	norm["_path"] = path
	return norm

static func list_profiles() -> Array[Dictionary]:
	ensure_dirs()
	var out: Array[Dictionary] = []
	var da := DirAccess.open(PROFILES_DIR)
	if da == null:
		return out
	da.list_dir_begin()
	var fname := da.get_next()
	while fname != "":
		if not da.current_is_dir() and fname.ends_with(".json"):
			var full := "%s/%s" % [PROFILES_DIR, fname]
			var p := load_profile(full)
			if not p.is_empty():
				out.append(p)
		fname = da.get_next()
	da.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("profile_name", "")) < str(b.get("profile_name", ""))
	)
	return out

static func find_matching_profiles(guid: String, dev_name: String, joy_info: Dictionary = {}) -> Array[Dictionary]:
	var all := list_profiles()
	var matches: Array[Dictionary] = []
	var clean_g := sanitize_guid(guid)
	var clean_n := sanitize_name(dev_name)
	for p in all:
		var pg := sanitize_guid(str(p.get("guid", "")))
		var pn := sanitize_name(str(p.get("device_name", "")))
		if pg == clean_g and pn == clean_n:
			# If joy_info has distinct serial/raw_name/product_id and both have it, check for mismatch
			var p_info: Dictionary = p.get("joy_info", {})
			if not joy_info.is_empty() and not p_info.is_empty():
				if joy_info.has("serial") and p_info.has("serial") and str(joy_info["serial"]) != str(p_info["serial"]):
					continue
			matches.append(p)
	return matches

static func unique_profile_path(guid: String, dev_name: String) -> String:
	ensure_dirs()
	var base := profile_path_for(guid, dev_name)
	if not FileAccess.file_exists(base):
		return base
	var idx := 2
	while true:
		var candidate := profile_path_for(guid, dev_name, str(idx))
		if not FileAccess.file_exists(candidate):
			return candidate
		idx += 1
	return base

static func rename_profile(path: String, new_name: String) -> Dictionary:
	var clean := new_name.strip_edges()
	if clean.is_empty() or not FileAccess.file_exists(path):
		return {}
	var p := load_profile(path)
	if p.is_empty():
		return {}
	p["profile_name"] = clean
	p.erase("_path")
	if save_profile(path, p, true):
		return load_profile(path)
	return {}

static func delete_profile(path: String) -> bool:
	if path.is_empty() or not FileAccess.file_exists(path):
		return false
	backup_profile(path)
	return DirAccess.remove_absolute(path) == OK

static func export_profile(path: String, dest_path: String) -> bool:
	if path.is_empty() or dest_path.is_empty() or not FileAccess.file_exists(path):
		return false
	var p := load_profile(path)
	if p.is_empty():
		return false
	p.erase("_path")
	var f := FileAccess.open(dest_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(p, "\t"))
	f.close()
	return true

static func import_profile(src_path: String) -> Dictionary:
	if src_path.is_empty() or not FileAccess.file_exists(src_path):
		return {}
	var txt := FileAccess.get_file_as_string(src_path)
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		return {}
	var d := parsed as Dictionary
	if not d.has("axes") or not d.has("guid"):
		return {}
	var norm := normalize_profile(d)
	var dest := unique_profile_path(str(norm["guid"]), str(norm["device_name"]))
	if save_profile(dest, norm, false):
		return load_profile(dest)
	return {}

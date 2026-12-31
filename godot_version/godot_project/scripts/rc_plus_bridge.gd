class_name RcPlusBridge
extends RefCounted
## Manages the DJI RC Plus -> Virtual Xbox 360 bridge (tools/rcplus_xbox.exe).
## Runs non-blocking background ADB detection, single-instance process lifecycle,
## user://logs/ error logging, and automatic dji_rc_plus.json profile selection.

const ProfileRef := preload("res://scripts/controller_profile.gd")

const LOGS_DIR := "user://logs"
const LOG_PATH := "user://logs/rcplus_bridge.log"
const PROC_LOG_PATH := "user://logs/rcplus_bridge_proc.log"
const RC_PLUS_PROFILE_PATH := "user://controllers/dji_rc_plus.json"

const STATE_NOT_DETECTED := "not_detected"
const STATE_USB_AUTH := "usb_auth_required"
const STATE_VIGEM_MISSING := "vigem_missing"
const STATE_CONNECTING := "connecting"
const STATE_CONNECTED := "connected"

var status := STATE_NOT_DETECTED
var last_error := ""
var bridge_pid := -1
var vigem_blocked := false
var stream_port := 8080
var _reverse_active := false

var _tools_dir := ""
var _exe_path := ""
var _adb_path := ""
var _enabled := true
var _stop_flag := false
var _probe_thread: Thread
var _mutex := Mutex.new()
var _pending_probe := "" # "", "ok", "no_device", "unauthorized", "adb_missing", "adb_error"
var _last_probe_detail := ""
var _connect_started_at := 0.0
var _sim_mode := false

func init_paths() -> bool:
	DirAccess.make_dir_recursive_absolute(LOGS_DIR)
	var candidates: Array[String] = []
	var exe_dir := OS.get_executable_path().get_base_dir()
	candidates.append(exe_dir.path_join("tools"))
	candidates.append(ProjectSettings.globalize_path("res://tools"))
	candidates.append(exe_dir.get_base_dir().path_join("godot_project/tools"))

	for c in candidates:
		var exe_c := c.path_join("rcplus_xbox.exe")
		if FileAccess.file_exists(exe_c):
			_tools_dir = c
			_exe_path = exe_c
			_adb_path = c.path_join("platform-tools/adb.exe")
			return true
	_tools_dir = ProjectSettings.globalize_path("res://tools")
	_exe_path = _tools_dir.path_join("rcplus_xbox.exe")
	_adb_path = _tools_dir.path_join("platform-tools/adb.exe")
	return false

func get_tools_dir() -> String:
	if _tools_dir.is_empty():
		init_paths()
	return _tools_dir

func log_event(msg: String) -> void:
	DirAccess.make_dir_recursive_absolute(LOGS_DIR)
	var ts := Time.get_datetime_string_from_system(false, true)
	var line := "[%s] %s" % [ts, msg]
	var existing := FileAccess.get_file_as_string(LOG_PATH) if FileAccess.file_exists(LOG_PATH) else ""
	var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f != null:
		# Keep log bounded to last ~40 KB
		if existing.length() > 40000:
			existing = existing.substr(existing.length() - 32000)
		f.store_string(existing + line + "\n")
		f.close()

func start() -> void:
	if _sim_mode:
		return
	init_paths()
	if not FileAccess.file_exists(_exe_path):
		last_error = "rcplus_xbox.exe introuvable dans " + _tools_dir
		log_event("ERROR: " + last_error)
		return
	_stop_flag = false
	if _probe_thread == null or not _probe_thread.is_started():
		_probe_thread = Thread.new()
		_probe_thread.start(_probe_loop)
	log_event("Bridge monitor started (tools=" + _tools_dir + ")")

func stop() -> void:
	_stop_flag = true
	if _probe_thread != null and _probe_thread.is_started():
		_probe_thread.wait_to_finish()
		_probe_thread = null
	_kill_bridge_process()
	remove_reverse()
	if status == STATE_CONNECTED or status == STATE_CONNECTING:
		status = STATE_NOT_DETECTED
	log_event("Bridge monitor stopped")

func setup_reverse_and_open() -> void:
	if _sim_mode or _exe_path.is_empty() or not FileAccess.file_exists(_exe_path):
		return
	_reverse_active = true
	OS.create_process(_exe_path, ["--reverse", str(stream_port)])
	log_event("adb reverse tcp:%d & opened http://localhost:%d on RC" % [stream_port, stream_port])

func remove_reverse() -> void:
	if _sim_mode or not _reverse_active:
		return
	_reverse_active = false
	if not _exe_path.is_empty() and FileAccess.file_exists(_exe_path):
		OS.execute(_exe_path, ["--unreverse", str(stream_port)], [], true)
		log_event("Removed adb reverse tcp:%d" % stream_port)

func _kill_bridge_process() -> void:
	if bridge_pid > 0:
		if OS.is_process_running(bridge_pid):
			OS.kill(bridge_pid)
			log_event("Killed bridge process PID=" + str(bridge_pid))
		bridge_pid = -1

func _probe_loop() -> void:
	while not _stop_flag:
		var should_probe := false
		_mutex.lock()
		should_probe = _enabled and bridge_pid <= 0 and not vigem_blocked
		_mutex.unlock()

		if should_probe and FileAccess.file_exists(_exe_path):
			var out: Array = []
			var code := OS.execute(_exe_path, ["--probe"], out, true)
			var txt := "\n".join(out).strip_edges() if out.size() > 0 else ""
			var res_tag := "no_device"
			if code == 0 or txt.contains("PROBE_OK"):
				res_tag = "ok"
			elif code == 4 or txt.contains("PROBE_UNAUTHORIZED"):
				res_tag = "unauthorized"
			elif code == 2 or txt.contains("PROBE_ADB_MISSING"):
				res_tag = "adb_missing"
			elif code == 3 or txt.contains("PROBE_ADB_ERROR"):
				res_tag = "adb_error"
			_mutex.lock()
			_pending_probe = res_tag
			_last_probe_detail = txt
			_mutex.unlock()

		# Sleep 1.8s in small increments so stop() exits promptly
		for _i in range(18):
			if _stop_flag:
				break
			OS.delay_msec(100)

func poll(has_xbox_pad: bool = false) -> Dictionary:
	## Non-blocking per-frame poll. Returns {"changed": bool, "status": String, "event": String}.
	var prev := status
	var evt := ""

	var probe_res := ""
	var probe_det := ""
	_mutex.lock()
	probe_res = _pending_probe
	probe_det = _last_probe_detail
	_pending_probe = ""
	_mutex.unlock()

	if bridge_pid > 0:
		if not OS.is_process_running(bridge_pid):
			var proc_log := FileAccess.get_file_as_string(PROC_LOG_PATH) if FileAccess.file_exists(PROC_LOG_PATH) else ""
			bridge_pid = -1
			if proc_log.contains("ERR_VIGEM_MISSING"):
				status = STATE_VIGEM_MISSING
				vigem_blocked = true
				last_error = "Pilote ViGEmBus absent (installez ViGEmBusSetup_x64.msi)"
				log_event("ERROR: " + last_error)
				evt = "vigem_missing"
			elif prev == STATE_CONNECTED:
				status = STATE_NOT_DETECTED
				last_error = "Câble DJI RC Plus débranché"
				log_event("WARN: " + last_error)
				evt = "cable_unplugged"
			else:
				status = STATE_NOT_DETECTED
				if proc_log.contains("ERR_JOYSTICK_NOT_FOUND"):
					last_error = "Joystick DJI introuvable sur la RC Plus"
					log_event("WARN: " + last_error)
				else:
					last_error = "Pont arrêté de façon inattendue"
					log_event("WARN: " + last_error)
				evt = "bridge_exited"
		else:
			var proc_log2 := FileAccess.get_file_as_string(PROC_LOG_PATH) if FileAccess.file_exists(PROC_LOG_PATH) else ""
			if has_xbox_pad or proc_log2.contains("STATUS_ACTIVE"):
				if status != STATE_CONNECTED:
					status = STATE_CONNECTED
					last_error = ""
					log_event("DJI RC Plus connected (PID=" + str(bridge_pid) + ")")
					setup_reverse_and_open()
					evt = "connected"
			elif Time.get_unix_time_from_system() - _connect_started_at > 10.0:
				status = STATE_NOT_DETECTED
				last_error = "Délai de connexion dépassé"
				log_event("WARN: " + last_error)
				_kill_bridge_process()
				evt = "connect_timeout"
	elif probe_res != "":
		if probe_res == "ok":
			_launch_bridge()
			evt = "connecting"
		elif probe_res == "unauthorized":
			if status != STATE_USB_AUTH:
				status = STATE_USB_AUTH
				last_error = "Autorisez le débogage USB sur l'écran de la RC Plus"
				log_event("INFO: USB authorization required")
				evt = "usb_auth"
		elif probe_res == "adb_missing":
			status = STATE_NOT_DETECTED
			last_error = "adb.exe introuvable dans tools/platform-tools/"
			log_event("ERROR: " + last_error)
		elif probe_res == "adb_error":
			status = STATE_NOT_DETECTED
			last_error = "Erreur ADB: " + probe_det
			log_event("ERROR: " + last_error)
		else:
			if not vigem_blocked:
				status = STATE_NOT_DETECTED

	return {
		"changed": status != prev,
		"status": status,
		"event": evt,
		"error": last_error,
	}

func _launch_bridge() -> void:
	if bridge_pid > 0 and OS.is_process_running(bridge_pid):
		return # Single instance guarantee
	if not FileAccess.file_exists(_exe_path):
		return
	DirAccess.make_dir_recursive_absolute(LOGS_DIR)
	# Clear previous process log before launch
	var f := FileAccess.open(PROC_LOG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("")
		f.close()
	var proc_global := ProjectSettings.globalize_path(PROC_LOG_PATH)
	bridge_pid = OS.create_process(_exe_path, ["--log", proc_global])
	if bridge_pid > 0:
		status = STATE_CONNECTING
		_connect_started_at = Time.get_unix_time_from_system()
		last_error = ""
		log_event("Launched rcplus_xbox.exe PID=" + str(bridge_pid))
	else:
		status = STATE_NOT_DETECTED
		last_error = "Impossible de démarrer rcplus_xbox.exe"
		log_event("ERROR: " + last_error)

func retry_after_vigem() -> void:
	vigem_blocked = false
	last_error = ""
	status = STATE_NOT_DETECTED

func is_bridge_active() -> bool:
	return status == STATE_CONNECTING or status == STATE_CONNECTED or (bridge_pid > 0 and OS.is_process_running(bridge_pid))

static func load_or_create_rc_plus_profile(guid: String = "xinput", dev_name: String = "Xbox 360 Controller") -> Dictionary:
	ProfileRef.ensure_dirs()
	if FileAccess.file_exists(RC_PLUS_PROFILE_PATH):
		var existing := ProfileRef.load_profile(RC_PLUS_PROFILE_PATH)
		if not existing.is_empty():
			return existing
	var p := ProfileRef.create_default_profile(guid, dev_name, {"bridge": "dji_rc_plus"}, true, false)
	p["profile_id"] = "dji_rc_plus"
	p["profile_name"] = "DJI RC Plus (Pont Xbox)"
	p["calibrated"] = true
	p["unrecognized"] = false
	p["mode"] = 2
	p["axes"]["yaw"]["index"] = 0; p["axes"]["yaw"]["inverted"] = false
	p["axes"]["thr"]["index"] = 1; p["axes"]["thr"]["inverted"] = true
	p["axes"]["roll"]["index"] = 2; p["axes"]["roll"]["inverted"] = false
	p["axes"]["pitch"]["index"] = 3; p["axes"]["pitch"]["inverted"] = true
	ProfileRef.save_profile(RC_PLUS_PROFILE_PATH, p, false)
	return ProfileRef.load_profile(RC_PLUS_PROFILE_PATH)

func status_label_fr() -> String:
	match status:
		STATE_NOT_DETECTED: return "RC non détectée"
		STATE_USB_AUTH: return "Autorisation USB requise"
		STATE_VIGEM_MISSING: return "Pilote ViGEmBus absent"
		STATE_CONNECTING: return "Connexion en cours…"
		STATE_CONNECTED: return "RC connectée"
	return "RC non détectée"

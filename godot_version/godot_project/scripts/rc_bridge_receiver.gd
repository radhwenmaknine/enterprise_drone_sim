class_name RcBridgeReceiver
extends RefCounted
## Standalone UDP JSON receiver for RC Bridge (127.0.0.1:5005, per rc_bridge/PROTOCOL.md).
## Does not modify keyboard or InputRC controllers.

const AnalysisRef := preload("res://scripts/analysis.gd")
const CFG_PATH := "user://rc_bridge_rx.cfg"
const BIND_HOST := "127.0.0.1"
const DEFAULT_PORT := 5005
const TIMEOUT_SEC := 0.5

var port := DEFAULT_PORT
var mode := 2 # 1, 2, or 3
var expo := 0.35
var deadzone := 0.04

var _udp := PacketPeerUDP.new()
var _listening := false

var active := false
var last_rx_age := 999.0
var last_seq := -1
var device_info := {}
var _failsafe_pending := false

var _raw_norm := {"yaw": 0.0, "throttle": 0.0, "roll": 0.0, "pitch": 0.0, "gimbal_wheel": 0.0, "zoom_wheel": 0.0}
var _buttons := {}
var _prev_buttons := {}
var _pending_actions: Array[String] = []

func load_cfg() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		mode = clampi(int(cfg.get_value("rc_bridge_rx", "mode", 2)), 1, 3)
		expo = clampf(float(cfg.get_value("rc_bridge_rx", "expo", 0.35)), 0.0, 0.85)
		deadzone = clampf(float(cfg.get_value("rc_bridge_rx", "deadzone", 0.04)), 0.0, 0.25)

func save_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("rc_bridge_rx", "mode", mode)
	cfg.set_value("rc_bridge_rx", "expo", expo)
	cfg.set_value("rc_bridge_rx", "deadzone", deadzone)
	cfg.save(CFG_PATH)

func start(listen_port: int = DEFAULT_PORT, host: String = BIND_HOST) -> bool:
	stop()
	port = listen_port
	var err := _udp.bind(port, host)
	_listening = (err == OK)
	last_rx_age = 999.0
	active = false
	return _listening

func stop() -> void:
	if _listening:
		_udp.close()
		_listening = false
	_reset_state()

func is_listening() -> bool:
	return _listening

func _reset_state(trigger_failsafe: bool = false) -> void:
	if active and trigger_failsafe:
		_failsafe_pending = true
	active = false
	for k in _raw_norm.keys():
		_raw_norm[k] = 0.0
	_buttons.clear()
	_prev_buttons.clear()
	_pending_actions.clear()

func pop_failsafe_triggered() -> bool:
	var f := _failsafe_pending
	_failsafe_pending = false
	return f

func poll(dt: float) -> void:
	last_rx_age += maxf(0.0, dt)
	var got_packet := false
	var latest_pkt := {}

	if _listening:
		while _udp.get_available_packet_count() > 0:
			var raw_bytes := _udp.get_packet()
			if raw_bytes.is_empty():
				continue
			var parsed: Variant = JSON.parse_string(raw_bytes.get_string_from_utf8())
			if parsed is Dictionary:
				latest_pkt = parsed as Dictionary
				got_packet = true

	if got_packet:
		ingest_packet(latest_pkt)
	elif last_rx_age >= TIMEOUT_SEC and active:
		_reset_state(true)

func ingest_packet(pkt: Dictionary) -> void:
	## Parses a PROTOCOL.md v1 JSON dictionary (also callable directly in tests).
	last_rx_age = 0.0
	last_seq = int(pkt.get("seq", last_seq))
	if pkt.has("device") and pkt["device"] is Dictionary:
		device_info = (pkt["device"] as Dictionary).duplicate(true)

	var conn := bool(pkt.get("connected", false))
	if not conn:
		_reset_state(true)
		return

	active = true
	var ax_dict: Dictionary = pkt.get("axes", {})
	for k in _raw_norm.keys():
		if ax_dict.has(k) and ax_dict[k] is Dictionary:
			_raw_norm[k] = clampf(float((ax_dict[k] as Dictionary).get("norm", 0.0)), -1.0, 1.0)

	var b_dict: Dictionary = pkt.get("buttons", {})
	for bk in b_dict.keys():
		var now_on := bool(b_dict[bk])
		var was_on := bool(_prev_buttons.get(bk, false))
		if now_on and not was_on:
			_pending_actions.append(str(bk))
		_prev_buttons[bk] = now_on
		_buttons[bk] = now_on

func _shape(val: float, use_expo: bool = true) -> float:
	var ex := expo if use_expo else 0.0
	return AnalysisRef.shape_axis(val, deadzone, ex, 0.0, false)

func get_sticks() -> Dictionary:
	if not active or last_rx_age >= TIMEOUT_SEC:
		return {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}
	var yaw := _shape(float(_raw_norm["yaw"]))
	var thr := _shape(float(_raw_norm["throttle"]))
	var roll := _shape(float(_raw_norm["roll"]))
	var pitch := _shape(float(_raw_norm["pitch"]))
	if mode == 1:
		return {"lx": yaw, "ly": pitch, "rx": roll, "ry": thr}
	elif mode == 3:
		return {"lx": roll, "ly": pitch, "rx": yaw, "ry": thr}
	return {"lx": yaw, "ly": thr, "rx": roll, "ry": pitch}

func get_wheels() -> Dictionary:
	if not active or last_rx_age >= TIMEOUT_SEC:
		return {"gimbal": 0.0, "zoom": 0.0}
	return {
		"gimbal": _shape(float(_raw_norm["gimbal_wheel"]), false),
		"zoom": _shape(float(_raw_norm["zoom_wheel"]), false),
	}

func pop_pressed_actions() -> Array[String]:
	if not active or last_rx_age >= TIMEOUT_SEC:
		_pending_actions.clear()
		return []
	var out := _pending_actions.duplicate()
	_pending_actions.clear()
	return out

class_name BackendClient
extends Node
## Asynchronous non-blocking Godot client for the Python FastAPI backend (HTTP + UDP).
## Godot 240 Hz physics remains 100% independent of backend availability.

signal health_checked(ok: bool, info: Dictionary)
signal session_started(session_id: int)
signal sync_failed(reason: String)

@export var base_url: String = "http://127.0.0.1:8000/api/v1"
@export var udp_host: String = "127.0.0.1"
@export var udp_port: int = 5006

var auth_token: String = ""
var active_session_id: int = 0
var backend_online: bool = false
var _http: HTTPRequest
var _udp := PacketPeerUDP.new()
var _pending_tag: String = ""

func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 3.0
	add_child(_http)
	_http.request_completed.connect(_on_http_completed)
	_udp.connect_to_host(udp_host, udp_port)

func check_health() -> void:
	if _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_pending_tag = "health"
	var err := _http.request(base_url + "/health")
	if err != OK:
		backend_online = false
		health_checked.emit(false, {})

func send_telemetry_udp(sim_time_s: float, pos: Vector3, hspd: float, batt_pct: float, voltage_v: float, mode: String) -> void:
	if active_session_id <= 0:
		return
	var pkt := JSON.stringify({
		"session_id": active_session_id,
		"sim_time_s": sim_time_s,
		"pos_x": pos.x, "pos_y": pos.y, "pos_z": pos.z,
		"hspd_mps": hspd, "batt_pct": batt_pct, "voltage_v": voltage_v,
		"flight_mode": mode,
	})
	_udp.put_packet(pkt.to_utf8_buffer())

func _on_http_completed(_result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var txt := body.get_string_from_utf8()
	var parsed = JSON.parse_string(txt)
	if response_code >= 200 and response_code < 300 and parsed is Dictionary:
		backend_online = true
		if _pending_tag == "health":
			health_checked.emit(true, parsed)
		elif _pending_tag == "session" and parsed.has("id"):
			active_session_id = int(parsed["id"])
			session_started.emit(active_session_id)
	else:
		backend_online = false
		if _pending_tag == "health":
			health_checked.emit(false, {})
		sync_failed.emit("HTTP %d" % response_code)
	_pending_tag = ""

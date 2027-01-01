class_name FlightRecorder
extends RefCounted
## Full-state 5 Hz Flight Telemetry Recorder & Replay System (bounded ring-buffer).
## Records timestamp, position, orientation, velocity, motor RPM, battery, sensors,
## estimated state, pilot inputs, flight mode, and events/warnings.

const DEFAULT_SAMPLE_HZ := 5.0
const DEFAULT_MAX_SAMPLES := 18000 # 1 hour @ 5 Hz

var samples: Array = []
var sample_hz: float = DEFAULT_SAMPLE_HZ
var max_samples: int = DEFAULT_MAX_SAMPLES
var log_time: float = 0.0
var _accum: float = 0.0

var replay_active: bool = false
var replay_playing: bool = false
var replay_idx: int = 0
var replay_accum: float = 0.0
var playback_speed: float = 1.0

func reset() -> void:
	samples.clear()
	log_time = 0.0
	_accum = 0.0
	replay_active = false
	replay_playing = false
	replay_idx = 0
	replay_accum = 0.0
	playback_speed = 1.0

func record_step(dt: float, sample_builder: Callable) -> bool:
	log_time += dt
	_accum += dt
	var interval := 1.0 / maxf(1.0, sample_hz)
	if _accum < interval:
		return false
	_accum -= interval
	var entry: Dictionary = sample_builder.call(log_time)
	samples.append(entry)
	if samples.size() > max_samples:
		samples.pop_front()
	return true

func build_full_sample(t_s: float, rb: RigidBody3D, fp, sens, sticks: Dictionary, mode: String, events: Array = []) -> Dictionary:
	var pos := rb.global_position if rb != null else Vector3.ZERO
	var vel := rb.linear_velocity if rb != null else Vector3.ZERO
	var eul := rb.global_transform.basis.get_euler(EULER_ORDER_YXZ) if rb != null else Vector3.ZERO
	return {
		"t": t_s,
		"x": pos.x, "y": pos.y, "z": pos.z,
		"yaw": eul.y, "pitch_deg": rad_to_deg(eul.x), "roll_deg": rad_to_deg(eul.z),
		"alt": pos.y, "hspd": Vector2(vel.x, vel.z).length(), "vy": vel.y,
		"rpm": fp.motor_rpm.duplicate() if fp != null else [0.0, 0.0, 0.0, 0.0],
		"batt": fp.battery_pct if fp != null else 100.0,
		"volt": fp.voltage_v if fp != null else 17.4,
		"amps": fp.current_a if fp != null else 0.0,
		"watts": fp.power_w if fp != null else 0.0,
		"meas_baro": sens.baro_alt if sens != null else pos.y,
		"meas_gps": sens.gps_pos if sens != null else Vector2(pos.x, pos.z),
		"est_alt": sens.est_alt if sens != null else pos.y,
		"est_pitch": rad_to_deg(sens.est_pitch) if sens != null else 0.0,
		"est_roll": rad_to_deg(sens.est_roll) if sens != null else 0.0,
		"sticks": sticks.duplicate(),
		"mode": mode,
		"events": events.duplicate(),
		"err": ",".join(events) if not events.is_empty() else "",
	}

func start_replay() -> bool:
	if samples.is_empty():
		return false
	replay_active = true
	replay_playing = true
	replay_idx = 0
	replay_accum = 0.0
	return true

func stop_replay() -> void:
	replay_active = false
	replay_playing = false

func pause_replay() -> void:
	replay_playing = false

func resume_replay() -> void:
	if replay_active:
		replay_playing = true

func set_playback_speed(speed: float) -> void:
	playback_speed = clampf(speed, 0.25, 4.0)

func seek_index(idx: int) -> Dictionary:
	if samples.is_empty():
		return {}
	replay_idx = clampi(idx, 0, samples.size() - 1)
	return samples[replay_idx]

func seek_time(target_t: float) -> Dictionary:
	if samples.is_empty():
		return {}
	var best_idx := 0
	var best_diff := INF
	for i in range(samples.size()):
		var d := absf(float(samples[i].get("t", 0.0)) - target_t)
		if d < best_diff:
			best_diff = d
			best_idx = i
	return seek_index(best_idx)

func step_replay(dt: float) -> Dictionary:
	if not replay_active or samples.is_empty():
		return {}
	if replay_playing:
		replay_accum += dt * playback_speed
		var interval := 1.0 / maxf(1.0, sample_hz)
		while replay_accum >= interval:
			replay_accum -= interval
			replay_idx += 1
			if replay_idx >= samples.size():
				replay_idx = samples.size() - 1
				replay_playing = false
				break
	replay_idx = clampi(replay_idx, 0, samples.size() - 1)
	return samples[replay_idx]

func get_trajectory_points() -> PackedVector3Array:
	var pts := PackedVector3Array()
	for s in samples:
		pts.append(Vector3(float(s.get("x", 0.0)), float(s.get("y", 0.0)), float(s.get("z", 0.0))))
	return pts

func get_chart_series(field: String) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for s in samples:
		out.append(Vector2(float(s.get("t", 0.0)), float(s.get(field, 0.0))))
	return out

func get_event_markers() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(samples.size()):
		var s: Dictionary = samples[i]
		var evs: Array = s.get("events", [])
		if not evs.is_empty() or str(s.get("err", "")) != "":
			out.append({"idx": i, "t": float(s.get("t", 0.0)), "events": evs, "err": str(s.get("err", ""))})
	return out

static func compare_flights(samples_a: Array, samples_b: Array) -> Dictionary:
	var sum_fn := func(arr: Array) -> Dictionary:
		var dur := (float(arr[arr.size() - 1].get("t", 0.0)) - float(arr[0].get("t", 0.0))) if arr.size() > 1 else 0.0
		var max_alt := 0.0; var max_spd := 0.0; var min_batt := 100.0
		for s in arr:
			max_alt = maxf(max_alt, float(s.get("alt", 0.0)))
			max_spd = maxf(max_spd, float(s.get("hspd", 0.0)))
			min_batt = minf(min_batt, float(s.get("batt", 100.0)))
		return {"duration_s": dur, "max_alt_m": max_alt, "max_hspd_mps": max_spd, "min_batt_pct": min_batt}
	var a: Dictionary = sum_fn.call(samples_a)
	var b: Dictionary = sum_fn.call(samples_b)
	return {
		"flight_a": a,
		"flight_b": b,
		"delta_duration_s": float(b["duration_s"]) - float(a["duration_s"]),
		"delta_max_alt_m": float(b["max_alt_m"]) - float(a["max_alt_m"]),
		"delta_min_batt_pct": float(b["min_batt_pct"]) - float(a["min_batt_pct"]),
	}

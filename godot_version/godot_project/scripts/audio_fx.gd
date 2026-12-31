extends Node
## Procedural offline sound effects w/ 4 independent RPM-linked motor oscillators (Autoload: AudioFx)

var enabled := false
var _player: AudioStreamPlayer
var _gen: AudioStreamGenerator
var _pb: AudioStreamGeneratorPlayback
var _sample_rate := 22050.0
var _tone_phase := 0.0
var _tone_freq := 0.0
var _tone_time := 0.0
var _tone_vol := 0.08

# 4 independent motor phase accumulators, normalized RPM (0..1) & health (0..1)
var _m_phase: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _m_cmd: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _m_health: Array[float] = [1.0, 1.0, 1.0, 1.0]
var _m_detune: Array[float] = [0.985, 1.008, 0.994, 1.016] # realistic subtle motor frequency spread
var _last_prox_ms := 0
var _wind_mps := 0.0
var _rain_amt := 0.0
var _thunder_env := 0.0
var _noise_lp := 0.0
var _rng_state := 1337

func _ready() -> void:
	_gen = AudioStreamGenerator.new()
	_gen.mix_rate = _sample_rate
	_gen.buffer_length = 0.1
	_player = AudioStreamPlayer.new()
	_player.stream = _gen
	add_child(_player)

func set_enabled(v: bool) -> void:
	enabled = v
	if enabled:
		if not _player.playing:
			_player.play()
			_pb = _player.get_stream_playback() as AudioStreamGeneratorPlayback
	else:
		_player.stop()
		_pb = null

## Legacy wrapper (keeps existing callers working)
func update_rotor(flying: bool, speed: float) -> void:
	var cmd := clampf(0.28 + speed * 0.025, 0.0, 1.0) if flying else 0.0
	_m_cmd = [cmd, cmd, cmd, cmd]

## Drive each of the 4 motors independently from its actual normalized RPM (0..1) & health (0..1)
func update_motors(cmds: Array, healths: Array) -> void:
	for i in range(4):
		_m_cmd[i] = clampf(float(cmds[i]), 0.0, 1.0) if i < cmds.size() else 0.0
		_m_health[i] = clampf(float(healths[i]), 0.0, 1.0) if i < healths.size() else 1.0

func _beep(freq: float, dur: float, vol: float = 0.10) -> void:
	if not enabled:
		return
	_tone_freq = freq
	_tone_time = dur
	_tone_vol = vol

func click() -> void: _beep(920.0, 0.045, 0.06)
func mode_switch() -> void: _beep(820.0, 0.075, 0.07)
func shutter() -> void: _beep(1380.0, 0.04, 0.09)
func pin_drop() -> void: _beep(1120.0, 0.09, 0.08)
func rth_chime() -> void: _beep(740.0, 0.14, 0.09)
func low_batt() -> void: _beep(510.0, 0.18, 0.11)
func success() -> void: _beep(1046.0, 0.22, 0.10)

func set_weather_audio(wind_mps: float, rain_amt: float) -> void:
	_wind_mps = clampf(wind_mps, 0.0, 20.0)
	_rain_amt = clampf(rain_amt, 0.0, 1.0)

func thunder() -> void:
	_thunder_env = 1.0

func tick_proximity(min_dist: float) -> void:
	if not enabled or min_dist > 8.5:
		return
	var now := Time.get_ticks_msec()
	var interval := 220 if min_dist < 3.0 else (480 if min_dist < 5.5 else 900)
	if now - _last_prox_ms >= interval:
		_last_prox_ms = now
		_beep(1560.0 if min_dist < 3.0 else 1080.0, 0.055, 0.07 if min_dist < 3.0 else 0.04)

func _process(_delta: float) -> void:
	if not enabled or _pb == null:
		return
	var frames := _pb.get_frames_available()
	var inv_sr := 1.0 / _sample_rate
	for _i in range(frames):
		var left := 0.0
		var right := 0.0
		if _tone_time > 0.0:
			var ts := sin(_tone_phase * TAU) * _tone_vol
			left += ts; right += ts
			_tone_phase = fmod(_tone_phase + _tone_freq * inv_sr, 1.0)
			_tone_time -= inv_sr
		# Mix 4 independent RPM-linked rotor harmonic voices with subtle stereo L/R panning
		for m in range(4):
			var c := _m_cmd[m]
			if c > 0.02:
				var base_f := (62.0 + c * 225.0) * _m_detune[m]
				var ph := _m_phase[m]
				var sig := sin(ph * TAU) * 0.50 + sin(ph * 2.0 * TAU) * 0.28 + sin(ph * 3.0 * TAU) * 0.12
				# Damaged prop adds rough sub-harmonic chatter
				if _m_health[m] < 0.85:
					sig += sin(ph * 0.5 * TAU) * (1.0 - _m_health[m]) * 0.9
				var amp := clampf(c * 0.022, 0.0, 0.024)
				var pan_r := 0.65 if (m == 1 or m == 2) else 0.35
				left += sig * amp * (1.0 - pan_r)
				right += sig * amp * pan_r
				_m_phase[m] = fmod(ph + base_f * inv_sr, 1.0)
		# Procedural wind rush, rain patter & thunder rumble
		if _wind_mps > 0.5 or _rain_amt > 0.02 or _thunder_env > 0.01:
			_rng_state = (_rng_state * 1664525 + 1013904223) & 0x7FFFFFFF
			var wn := (float(_rng_state) / 1073741824.0) - 1.0
			_noise_lp = lerpf(_noise_lp, wn, clampf(0.03 + _wind_mps * 0.008, 0.03, 0.22))
			var wind_sig := _noise_lp * clampf(_wind_mps * 0.0035, 0.0, 0.055)
			var rain_sig := wn * _rain_amt * 0.018
			var th_sig := _noise_lp * _thunder_env * 0.12
			_thunder_env = maxf(0.0, _thunder_env - inv_sr * 0.55)
			left += wind_sig + rain_sig + th_sig
			right += wind_sig + rain_sig + th_sig
		_pb.push_frame(Vector2(clampf(left, -0.5, 0.5), clampf(right, -0.5, 0.5)))

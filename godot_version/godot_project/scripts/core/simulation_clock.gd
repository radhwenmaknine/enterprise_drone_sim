class_name SimulationClock
extends RefCounted
## Deterministic fixed-timestep simulation clock with accumulator, frame-delay clamping,
## pause/resume, time-scale control, interpolation alpha, and timing diagnostics.

const DEFAULT_FIXED_HZ := 240.0
const STEP_EPSILON := 1e-6

var fixed_hz: float = DEFAULT_FIXED_HZ
var fixed_dt: float = 1.0 / DEFAULT_FIXED_HZ
var max_frame_dt: float = 0.10
var max_substeps_per_frame: int = 32

var elapsed_sec: float = 0.0
var tick_count: int = 0
var paused: bool = false
var time_scale: float = 1.0
var accumulator_sec: float = 0.0
var alpha: float = 0.0

# Timing diagnostics
var last_frame_dt: float = 0.0
var last_substeps: int = 0
var max_substeps_hit: int = 0
var clamped_frames: int = 0
var dropped_time_sec: float = 0.0

func configure(hz: float = DEFAULT_FIXED_HZ, p_max_frame_dt: float = 0.10, p_max_substeps: int = 32) -> void:
	fixed_hz = maxf(30.0, hz)
	fixed_dt = 1.0 / fixed_hz
	max_frame_dt = maxf(fixed_dt, p_max_frame_dt)
	max_substeps_per_frame = maxi(1, p_max_substeps)

func reset(hz: float = DEFAULT_FIXED_HZ) -> void:
	configure(hz, max_frame_dt, max_substeps_per_frame)
	elapsed_sec = 0.0
	tick_count = 0
	paused = false
	time_scale = 1.0
	accumulator_sec = 0.0
	alpha = 0.0
	last_frame_dt = 0.0
	last_substeps = 0
	max_substeps_hit = 0
	clamped_frames = 0
	dropped_time_sec = 0.0

func pause() -> void:
	paused = true

func resume() -> void:
	paused = false

func set_time_scale(scale: float) -> void:
	time_scale = clampf(scale, 0.0, 8.0)

## Accumulate raw frame delta safely (prevents spiral of death on long frames).
func accumulate(raw_frame_dt: float) -> void:
	last_frame_dt = maxf(0.0, raw_frame_dt)
	last_substeps = 0
	if paused or time_scale <= 0.0:
		return
	var clamped_dt := last_frame_dt
	if clamped_dt > max_frame_dt:
		dropped_time_sec += (clamped_dt - max_frame_dt) * time_scale
		clamped_dt = max_frame_dt
		clamped_frames += 1
	accumulator_sec += clamped_dt * time_scale

## Consume one fixed_dt substep from the accumulator; returns false when done or capped.
func consume_step() -> bool:
	if paused or last_substeps >= max_substeps_per_frame:
		if last_substeps >= max_substeps_per_frame and accumulator_sec >= fixed_dt:
			max_substeps_hit += 1
			accumulator_sec = fmod(accumulator_sec, fixed_dt)
		alpha = clampf(accumulator_sec / fixed_dt, 0.0, 1.0)
		return false
	if accumulator_sec + STEP_EPSILON >= fixed_dt:
		accumulator_sec = maxf(0.0, accumulator_sec - fixed_dt)
		elapsed_sec += fixed_dt
		tick_count += 1
		last_substeps += 1
		alpha = clampf(accumulator_sec / fixed_dt, 0.0, 1.0)
		return true
	alpha = clampf(accumulator_sec / fixed_dt, 0.0, 1.0)
	return false

## Backward-compatible single-step helper returning fixed_dt (or 0.0 when paused).
func advance(dt: float) -> float:
	if paused or time_scale <= 0.0:
		return 0.0
	accumulate(dt)
	if consume_step():
		return fixed_dt
	return 0.0

func get_diagnostics() -> Dictionary:
	return {
		"fixed_hz": fixed_hz,
		"fixed_dt": fixed_dt,
		"elapsed_sec": elapsed_sec,
		"tick_count": tick_count,
		"accumulator_sec": accumulator_sec,
		"alpha": alpha,
		"paused": paused,
		"time_scale": time_scale,
		"last_frame_dt": last_frame_dt,
		"last_substeps": last_substeps,
		"max_substeps_hit": max_substeps_hit,
		"clamped_frames": clamped_frames,
		"dropped_time_sec": dropped_time_sec,
	}

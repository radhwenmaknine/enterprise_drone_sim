class_name PidController
extends RefCounted
## Standalone Configurable Cascaded PID Controller (Anti-Windup, Output Saturation, D-LPF)
## + FlightPhysics facade compatibility.

const FlightPhysicsRes := preload("res://scripts/flight_physics.gd")

const TUNING_PROFILES := {
	"smooth_cinema": {"kp": 1.65, "ki": 0.12, "kd": 0.22, "out_limit": 0.45, "d_lpf_hz": 14.0},
	"nominal_gps":   {"kp": 2.45, "ki": 0.18, "kd": 0.18, "out_limit": 0.65, "d_lpf_hz": 18.0},
	"agile_sport":   {"kp": 3.45, "ki": 0.24, "kd": 0.14, "out_limit": 0.85, "d_lpf_hz": 24.0},
}

var _phys: FlightPhysicsRes
var kp: float = 2.45
var ki: float = 0.18
var kd: float = 0.18
var out_limit: float = 0.65
var int_limit: float = 1.5
var d_lpf_hz: float = 18.0

var _integral: float = 0.0
var _prev_err: float = 0.0
var _d_filt: float = 0.0

func bind(phys: FlightPhysicsRes) -> void:
	_phys = phys

func apply_tuning_profile(profile_name: String) -> void:
	var p: Dictionary = TUNING_PROFILES.get(profile_name, TUNING_PROFILES["nominal_gps"])
	kp = float(p["kp"])
	ki = float(p["ki"])
	kd = float(p["kd"])
	out_limit = float(p["out_limit"])
	d_lpf_hz = float(p["d_lpf_hz"])
	reset()

func reset() -> void:
	_integral = 0.0
	_prev_err = 0.0
	_d_filt = 0.0

func step_pid(setpoint: float, measurement: float, dt: float, external_saturated: bool = false) -> float:
	var safe_dt := clampf(dt, 0.0002, 0.05)
	var err := setpoint - measurement
	var raw_d := (err - _prev_err) / safe_dt
	_prev_err = err
	var alpha := clampf((TAU * d_lpf_hz * safe_dt) / (1.0 + TAU * d_lpf_hz * safe_dt), 0.02, 0.92)
	_d_filt = lerpf(_d_filt, raw_d, alpha)

	var unsat := kp * err + ki * _integral + kd * _d_filt
	var sat := clampf(unsat, -out_limit, out_limit)
	# Conditional anti-windup: only integrate when output is not saturated against the error sign
	if not external_saturated and (absf(unsat) <= out_limit or err * unsat <= 0.0):
		_integral = clampf(_integral + err * safe_dt, -int_limit, int_limit)
		sat = clampf(kp * err + ki * _integral + kd * _d_filt, -out_limit, out_limit)
	return sat

func get_profile() -> Resource:
	return _phys.pid_profile if _phys != null else null

func get_debug_state() -> Dictionary:
	return _phys.dbg_state if _phys != null else {}

func get_mixer_saturation() -> float:
	return _phys.mixer_saturation if _phys != null else 0.0

class_name PidController
extends RefCounted
## Modular facade exposing active cascaded PID profile & live controller debug telemetry.

const FlightPhysicsRes := preload("res://scripts/flight_physics.gd")

var _phys: FlightPhysicsRes

func bind(phys: FlightPhysicsRes) -> void:
	_phys = phys

func get_profile() -> Resource:
	return _phys.pid_profile if _phys != null else null

func get_debug_state() -> Dictionary:
	return _phys.dbg_state if _phys != null else {}

func get_mixer_saturation() -> float:
	return _phys.mixer_saturation if _phys != null else 0.0

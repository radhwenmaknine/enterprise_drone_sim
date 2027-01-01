class_name FlightController
extends RefCounted
## Modular facade for flight mode state, Position/Altitude Hold status & PidController.

const FlightPhysicsRes := preload("res://scripts/flight_physics.gd")
const PidCtrlRes := preload("res://scripts/control/pid_controller.gd")

var _phys: FlightPhysicsRes
var pid := PidCtrlRes.new()

func bind(phys: FlightPhysicsRes) -> void:
	_phys = phys
	pid.bind(phys)

func is_pos_hold_active() -> bool:
	return _phys.pos_hold_active if _phys != null else false

func is_alt_hold_active() -> bool:
	return _phys.alt_hold_active if _phys != null else false

func get_effective_mode() -> String:
	return _phys.effective_mode if _phys != null else "normal"

func get_hold_errors() -> Vector2:
	return Vector2(_phys.pos_error_m, _phys.alt_error_m) if _phys != null else Vector2.ZERO

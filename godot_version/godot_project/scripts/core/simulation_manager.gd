class_name SimulationManager
extends RefCounted
## Central simulation coordinator owning clock, event bus, dynamics, control, sensors, damage, and recorder.

const SimClockRes := preload("res://scripts/core/simulation_clock.gd")
const EventBusRes := preload("res://scripts/core/event_bus.gd")
const FlightPhysicsRes := preload("res://scripts/flight_physics.gd")
const SensorsRes := preload("res://scripts/sensors.gd")
const DamageSysRes := preload("res://scripts/damage_system.gd")
const RecorderRes := preload("res://scripts/recorder/flight_recorder.gd")
const DynamicsFacadeRes := preload("res://scripts/physics/flight_dynamics.gd")
const ControllerFacadeRes := preload("res://scripts/control/flight_controller.gd")
const SensorMgrRes := preload("res://scripts/sensors/sensor_manager.gd")

var clock := SimClockRes.new()
var events := EventBusRes.new()
var physics: FlightPhysicsRes
var sensors: SensorsRes
var damage: DamageSysRes
var recorder := RecorderRes.new()

var dynamics := DynamicsFacadeRes.new()
var controller := ControllerFacadeRes.new()
var sensor_mgr := SensorMgrRes.new()

var _prev_batt_lvl: int = 1
var _prev_therm_lvl: int = 0
var _prev_gps_deg: bool = false
var _prev_baro_deg: bool = false

func bind_subsystems(p_phys: FlightPhysicsRes, p_sens: SensorsRes, p_dmg: DamageSysRes) -> void:
	physics = p_phys
	sensors = p_sens
	damage = p_dmg
	if physics != null and sensors != null:
		physics.imu_sensors = sensors
	dynamics.bind(physics)
	controller.bind(physics)
	sensor_mgr.bind(sensors)

func reset_session(spec: Dictionary) -> void:
	clock.reset(240.0)
	recorder.reset()
	if physics != null:
		physics.reset(spec)
	if sensors != null:
		sensors.reset()
	if damage != null:
		damage.reset()
	_prev_batt_lvl = 1
	_prev_therm_lvl = 0
	_prev_gps_deg = false
	_prev_baro_deg = false

func step(body: RigidBody3D, dt: float, spec: Dictionary, mode: String, sticks: Dictionary, agl: float, base_wind: float, wind_dir: float, motors_armed: bool, target_vel_override: Vector3 = Vector3(999, 999, 999)) -> int:
	if physics == null or body == null:
		return 0
	clock.accumulate(dt)
	var steps_run := 0
	while clock.consume_step():
		dynamics.step(body, clock.fixed_dt, spec, mode, sticks, agl, clock.elapsed_sec, base_wind, wind_dir, motors_armed, target_vel_override)
		steps_run += 1
	if steps_run > 0:
		_emit_health_events()
	return steps_run

func set_paused(p: bool) -> void:
	if p:
		clock.pause()
	else:
		clock.resume()

func set_time_scale(scale: float) -> void:
	clock.set_time_scale(scale)

func get_timing_diagnostics() -> Dictionary:
	return clock.get_diagnostics()

func _emit_health_events() -> void:
	if physics == null:
		return
	if physics.batt_alert_level != _prev_batt_lvl:
		_prev_batt_lvl = physics.batt_alert_level
		events.battery_alert_changed.emit(_prev_batt_lvl, physics.battery_pct, physics.cell_voltage_v)
	if physics.thermal_alert_level != _prev_therm_lvl:
		_prev_therm_lvl = physics.thermal_alert_level
		events.thermal_alert_changed.emit(_prev_therm_lvl, physics.battery_temp_c, physics.esc_temp_c)
	if physics.gps_degraded_alert != _prev_gps_deg:
		_prev_gps_deg = physics.gps_degraded_alert
		events.sensor_degraded.emit("gps", _prev_gps_deg)
	if physics.baro_degraded_alert != _prev_baro_deg:
		_prev_baro_deg = physics.baro_degraded_alert
		events.sensor_degraded.emit("baro", _prev_baro_deg)

func snapshot() -> Dictionary:
	if physics == null:
		return {}
	return {
		"tick": clock.tick_count,
		"elapsed_s": clock.elapsed_sec,
		"mode": physics.dbg_state.get("mode", "normal"),
		"effective_mode": physics.effective_mode,
		"pos_hold": physics.pos_hold_active,
		"alt_hold": physics.alt_hold_active,
		"batt_pct": physics.battery_pct,
		"voltage_v": physics.voltage_v,
		"cell_v": physics.cell_voltage_v,
		"current_a": physics.current_a,
		"power_w": physics.power_w,
		"batt_lvl": physics.batt_alert_level,
		"therm_lvl": physics.thermal_alert_level,
		"gps_valid": sensors.gps_valid if sensors != null else false,
		"baro_valid": sensors.baro_valid if sensors != null else false,
	}

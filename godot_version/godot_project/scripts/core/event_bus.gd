class_name SimEventBus
extends RefCounted
## Decoupled event bus for simulation, flight, battery, sensor, and training notifications.

signal flight_state_changed(old_state: String, new_state: String)
signal flight_mode_changed(old_mode: String, new_mode: String)
signal battery_alert_changed(level: int, soc_pct: float, cell_v: float)
signal thermal_alert_changed(level: int, batt_c: float, esc_c: float)
signal sensor_degraded(sensor_name: String, active: bool)
signal impact_recorded(part: String, energy_j: float, crashed: bool)
signal recording_toggled(active: bool)
signal training_event(event_id: String, payload: Dictionary)

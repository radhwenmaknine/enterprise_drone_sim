class_name NavHoldConfig
extends Resource
## Configurable GPS, Barometer, Position Hold & Altitude Hold parameters [CALIBRATION].

@export_group("GPS Sensor Model")
@export var gps_hz: float = 10.0
@export var gps_delay_s: float = 0.12
@export var gps_noise_m: float = 0.18
@export var gps_vert_noise_m: float = 0.35
@export var gps_drift_mps: float = 0.04
@export var gps_max_eph_ok_m: float = 3.5
@export var gps_timeout_s: float = 1.2

@export_group("Barometer Sensor Model")
@export var baro_hz: float = 50.0
@export var baro_delay_s: float = 0.04
@export var baro_noise_m: float = 0.04
@export var baro_drift_mps: float = 0.012
@export var baro_alt_fusion_alpha: float = 0.96

@export_group("GPS Position Hold")
@export var kp_pos: float = 0.85
@export var ki_pos: float = 0.06
@export var kd_pos: float = 0.25
@export var pos_tolerance_m: float = 0.12
@export var max_pos_speed: float = 4.5
@export var max_pos_accel: float = 4.0
@export var gps_loss_fallback: String = "alt_hold" # "alt_hold" or "atti"

@export_group("Altitude Hold")
@export var kp_alt: float = 1.45
@export var ki_alt: float = 0.12
@export var kd_alt: float = 0.28
@export var alt_tolerance_m: float = 0.08
@export var max_climb_rate: float = 8.0
@export var max_descent_rate: float = 7.0
@export var throttle_deadzone: float = 0.06
@export var max_tilt_rad: float = 0.74

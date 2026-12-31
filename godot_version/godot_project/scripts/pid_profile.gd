class_name PidProfile
extends Resource
## Per-aircraft & per-payload Cascaded PID gains & motor dynamics (.tres Resource)

@export var profile_id: String = "mavic3t"
@export var display_name: String = "Mavic 3T"

# Level 0: GPS Position Hold PID
@export var kp_pos: float = 0.72
@export var ki_pos: float = 0.08
@export var kd_pos: float = 0.28

# Level 1: Velocity -> Desired Attitude PID
@export var kp_vel: float = 2.40
@export var ki_vel: float = 0.35
@export var kd_vel: float = 0.18
@export var brake_gain: float = 3.20

# Altitude / Vertical Velocity PID
@export var kp_alt_pos: float = 1.15
@export var kp_alt_vel: float = 4.60
@export var ki_alt_vel: float = 1.05
@export var kd_alt_vel: float = 0.22

# Level 2: Attitude -> Desired Angular Rate (shared fallback)
@export var kp_att: float = 6.20
@export var kd_att: float = 0.12

# Level 3: Angular Rate -> Mixer Moments (shared fallback)
@export var kp_rate: float = 2.75
@export var ki_rate: float = 0.22
@export var kd_rate: float = 0.09

@export_group("Independent Per-Axis Attitude & Rate PID [CALIBRATION]")
@export var kp_roll_att: float = 6.20
@export var kd_roll_att: float = 0.14
@export var kp_roll_rate: float = 2.75
@export var ki_roll_rate: float = 0.22
@export var kd_roll_rate: float = 0.09

@export var kp_pitch_att: float = 6.20
@export var kd_pitch_att: float = 0.14
@export var kp_pitch_rate: float = 2.75
@export var ki_pitch_rate: float = 0.22
@export var kd_pitch_rate: float = 0.09

@export var kp_yaw_rate: float = 3.10
@export var ki_yaw_rate: float = 0.28
@export var kd_yaw_rate: float = 0.08

@export_group("Controller Timing & Setpoint Shaping")
@export var controller_hz: float = 240.0
@export var setpoint_smooth_hz: float = 14.0
@export var max_moment_ratio_rp: float = 0.50
@export var max_moment_ratio_yaw: float = 0.45

@export_group("IMU Sensor Simulation & Complementary Filter")
@export var imu_enabled: bool = true
@export var imu_hz: float = 240.0
@export var imu_gyro_noise: float = 0.0035
@export var imu_accel_noise: float = 0.035
@export var imu_gyro_bias_std: float = 0.0018
@export var imu_comp_alpha: float = 0.985

# Derivative low-pass filter cutoff (Hz)
@export var d_lpf_hz: float = 18.0

# Motor lag (asymmetric acceleration vs deceleration / coast-down) & idle
@export var tau_motor_up: float = 0.030
@export var tau_motor_down: float = 0.052
@export var idle_omega_ratio: float = 0.16
@export var max_omega: float = 1250.0

# Mode envelope scales (Cine / Normal / Sport)
@export var cine_scale: float = 0.65
@export var normal_scale: float = 1.00
@export var sport_scale: float = 1.32

@export_group("Per-Mode Speed & Tilt Envelopes (m/s, deg)")
@export var max_h_cine: float = 5.0
@export var max_ascent_cine: float = 2.0
@export var max_descent_cine: float = 2.0
@export var max_tilt_cine_deg: float = 15.0
@export var max_h_normal: float = 15.0
@export var max_ascent_normal: float = 6.0
@export var max_descent_normal: float = 6.0
@export var max_tilt_normal_deg: float = 30.0
@export var max_h_sport: float = 21.0
@export var max_ascent_sport: float = 8.0
@export var max_descent_sport: float = 6.0
@export var max_tilt_sport_deg: float = 40.0

# X-Quad rotation note (top view): FL=CW(-1), FR=CCW(+1), RR=CW(-1), RL=CCW(+1)
@export var manual_verified: bool = false
@export var notes: String = "Gains estimés / calibrables par drone et charge utile."

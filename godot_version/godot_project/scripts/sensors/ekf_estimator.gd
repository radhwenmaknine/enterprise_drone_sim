class_name EkfEstimator
extends RefCounted
## Lightweight 15-State Error-State Extended Kalman Filter (ES-EKF) for UAV Navigation.
## States: pos (3), vel (3), attitude quaternion (4 / 3-error), gyro_bias (3), accel_bias (3).
## Includes innovation gating (measurement rejection) for GPS, Barometer, and Magnetometer.

const G := 9.81

# Estimated states
var est_pos := Vector3.ZERO
var est_vel := Vector3.ZERO
var est_quat := Quaternion.IDENTITY
var est_gyro_bias := Vector3.ZERO
var est_accel_bias := Vector3.ZERO

# Diagonal covariance variances (pos, vel, att, gyro_bias, accel_bias)
var p_pos := Vector3(1.0, 1.0, 1.0)
var p_vel := Vector3(0.5, 0.5, 0.5)
var p_att := Vector3(0.05, 0.05, 0.05)
var p_bg := Vector3(0.001, 0.001, 0.001)
var p_ba := Vector3(0.01, 0.01, 0.01)

# Process noise (Q) & rejection diagnostics
var q_acc := 0.15
var q_gyro := 0.005
var q_bg := 1e-6
var q_ba := 1e-5
var rejected_gps: int = 0
var rejected_baro: int = 0
var rejected_mag: int = 0

func reset(init_pos: Vector3 = Vector3.ZERO, init_quat: Quaternion = Quaternion.IDENTITY) -> void:
	est_pos = init_pos
	est_vel = Vector3.ZERO
	est_quat = init_quat.normalized()
	est_gyro_bias = Vector3.ZERO
	est_accel_bias = Vector3.ZERO
	p_pos = Vector3(1.0, 1.0, 1.0)
	p_vel = Vector3(0.5, 0.5, 0.5)
	p_att = Vector3(0.05, 0.05, 0.05)
	p_bg = Vector3(0.001, 0.001, 0.001)
	p_ba = Vector3(0.01, 0.01, 0.01)
	rejected_gps = 0
	rejected_baro = 0
	rejected_mag = 0

func predict(accel_meas: Vector3, gyro_meas: Vector3, dt: float, imu_valid: bool = true) -> void:
	var safe_dt := clampf(dt, 0.0002, 0.05)
	if imu_valid:
		var w_corr := gyro_meas - est_gyro_bias
		var w_mag := w_corr.length()
		if w_mag > 1e-8:
			var dq := Quaternion(w_corr / w_mag, w_mag * safe_dt)
			est_quat = (est_quat * dq).normalized()

		var acc_corr := accel_meas - est_accel_bias
		var acc_world := (Basis(est_quat) * acc_corr) - Vector3(0.0, G, 0.0)
		est_vel += acc_world * safe_dt
		est_pos += est_vel * safe_dt + acc_world * (0.5 * safe_dt * safe_dt)
	else:
		# Coasting without IMU: gentle velocity damping & covariance growth
		est_pos += est_vel * safe_dt
		p_att += Vector3.ONE * (0.05 * safe_dt)

	# Propagate diagonal state variances
	p_pos += p_vel * (safe_dt * safe_dt) + Vector3.ONE * (0.02 * safe_dt)
	p_vel += Vector3.ONE * (q_acc * safe_dt)
	p_att += Vector3.ONE * (q_gyro * safe_dt)
	p_bg += Vector3.ONE * (q_bg * safe_dt)
	p_ba += Vector3.ONE * (q_ba * safe_dt)

	# Accelerometer gravity-alignment tilt correction (when near 1g)
	if imu_valid:
		var a_corr := accel_meas - est_accel_bias
		var a_len := a_corr.length()
		if a_len > 7.5 and a_len < 12.2:
			var a_n := a_corr / a_len
			var acc_p := atan2(-a_n.z, maxf(0.15, sqrt(a_n.x * a_n.x + a_n.y * a_n.y)))
			var acc_r := atan2(a_n.x, maxf(0.15, a_n.y))
			var e := est_quat.get_euler(EULER_ORDER_YXZ)
			var k_tilt := clampf(p_att.x / (p_att.x + 0.35), 0.008, 0.05)
			est_quat = Quaternion.from_euler(Vector3(lerpf(e.x, acc_p, k_tilt), e.y, lerpf(e.z, acc_r, k_tilt)))
			p_att.x *= (1.0 - k_tilt * 0.5)
			p_att.z *= (1.0 - k_tilt * 0.5)

func update_gps(gps_xz: Vector2, gps_alt: float, eph_m: float, valid: bool) -> bool:
	if not valid or eph_m > 6.0:
		return false
	var r_h := maxf(0.04, eph_m * eph_m)
	var innov_x := gps_xz.x - est_pos.x
	var innov_z := gps_xz.y - est_pos.z
	# Innovation gating (reject massive multipath jumps > 12m once converged)
	var s_h := p_pos.x + r_h
	if (innov_x * innov_x + innov_z * innov_z) > maxf(144.0, 36.0 * s_h):
		rejected_gps += 1
		return false

	var kx := p_pos.x / (p_pos.x + r_h)
	var kz := p_pos.z / (p_pos.z + r_h)
	est_pos.x += kx * innov_x
	est_pos.z += kz * innov_z
	est_vel.x += clampf(kx * 1.4, 0.0, 0.45) * innov_x
	est_vel.z += clampf(kz * 1.4, 0.0, 0.45) * innov_z
	p_pos.x *= (1.0 - kx)
	p_pos.z *= (1.0 - kz)
	p_vel.x = maxf(0.02, p_vel.x * (1.0 - kx * 0.35))
	p_vel.z = maxf(0.02, p_vel.z * (1.0 - kz * 0.35))
	# Slow accel bias observability from horizontal innovation
	est_accel_bias.x = clampf(est_accel_bias.x - innov_x * 0.002, -0.3, 0.3)
	est_accel_bias.z = clampf(est_accel_bias.z - innov_z * 0.002, -0.3, 0.3)
	return true

func update_baro(baro_alt_m: float, valid: bool, r_baro: float = 0.08) -> bool:
	if not valid:
		return false
	var innov := baro_alt_m - est_pos.y
	if absf(innov) > maxf(12.0, 6.0 * sqrt(p_pos.y + r_baro)):
		rejected_baro += 1
		return false
	var ky := p_pos.y / (p_pos.y + r_baro)
	est_pos.y += ky * innov
	est_vel.y += clampf(ky * 1.6, 0.0, 0.4) * innov
	p_pos.y *= (1.0 - ky)
	p_vel.y = maxf(0.02, p_vel.y * (1.0 - ky * 0.35))
	est_accel_bias.y = clampf(est_accel_bias.y - innov * 0.003, -0.3, 0.3)
	return true

func update_mag(mag_yaw_rad: float, valid: bool, r_mag: float = 0.06) -> bool:
	if not valid:
		return false
	var e := est_quat.get_euler(EULER_ORDER_YXZ)
	var innov := wrapf(mag_yaw_rad - e.y, -PI, PI)
	if absf(innov) > deg_to_rad(55.0) and p_att.y < 0.08:
		rejected_mag += 1
		return false
	var ky := clampf(p_att.y / (p_att.y + r_mag), 0.02, 0.35)
	var new_yaw := wrapf(e.y + ky * innov, -PI, PI)
	est_quat = Quaternion.from_euler(Vector3(e.x, new_yaw, e.z))
	p_att.y *= (1.0 - ky * 0.5)
	est_gyro_bias.y = clampf(est_gyro_bias.y - innov * 0.001, -0.05, 0.05)
	return true

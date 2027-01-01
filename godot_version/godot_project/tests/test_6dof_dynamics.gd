extends SceneTree
## Analytical & Dynamic 6-DOF Newton-Euler Rigid-Body Tests
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_6dof_dynamics.gd

var passed := 0
var failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _initialize() -> void:
	var fd_s: GDScript = load("res://scripts/physics/flight_dynamics.gd")
	var fd = fd_s.new()
	var m := 1.0
	var g := 9.81
	var dt := 1.0 / 240.0
	fd.set_mass_inertia(m, Vector3(0.10, 0.20, 0.12), 0.50, Vector3.ZERO)

	# 1. Analytical Free Fall: y(t) = y0 - 0.5*g*t^2, vy(t) = -g*t
	fd.reset_state(Vector3(0.0, 50.0, 0.0), Vector3.ZERO, Quaternion.IDENTITY, Vector3.ZERO)
	for _k in range(240): # 1.0s
		fd.step_6dof(dt, [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], Vector3.ZERO, Vector3.ZERO, true)
	var exp_vy := -g * 1.0
	var exp_y := 50.0 - 0.5 * g * 1.0 * 1.0
	_assert(absf(fd.vel_world.y - exp_vy) < 1e-4, "Free fall velocity matches -g*t (got %.5f, exp %.5f)" % [fd.vel_world.y, exp_vy])
	_assert(absf(fd.pos_world.y - exp_y) < 0.025, "Free fall position matches y0 - 0.5*g*t^2 (got %.4f, exp %.4f)" % [fd.pos_world.y, exp_y])

	# 2. Hover Equilibrium: T_total = m*g -> zero net acceleration
	fd.reset_state(Vector3(0.0, 10.0, 0.0), Vector3.ZERO, Quaternion.IDENTITY, Vector3.ZERO)
	var f_hov := (m * g) * 0.25
	for _k in range(240):
		fd.step_6dof(dt, [f_hov, f_hov, f_hov, f_hov], [0.1, 0.1, 0.1, 0.1], Vector3.ZERO, Vector3.ZERO, true)
	_assert(absf(fd.pos_world.y - 10.0) < 1e-5 and fd.vel_world.length() < 1e-5, "Hover equilibrium preserves position & zero velocity (dy=%.6f)" % absf(fd.pos_world.y - 10.0))

	# 3. Analytical Vertical Acceleration: T = 1.5*m*g -> a_y = 0.5*g
	fd.reset_state(Vector3(0.0, 0.0, 0.0), Vector3.ZERO, Quaternion.IDENTITY, Vector3.ZERO)
	var f_climb := (1.5 * m * g) * 0.25
	for _k in range(240): # 1.0s
		fd.step_6dof(dt, [f_climb, f_climb, f_climb, f_climb], [0.0, 0.0, 0.0, 0.0], Vector3.ZERO, Vector3.ZERO, true)
	_assert(absf(fd.accel_world.y - 0.5 * g) < 1e-4 and absf(fd.vel_world.y - 0.5 * g) < 1e-4, "Vertical acceleration matches 0.5*g (a=%.4f, v=%.4f)" % [fd.accel_world.y, fd.vel_world.y])

	# 4. Roll response (left motors 0,3 > right motors 1,2 -> roll right = negative Z torque)
	fd.reset_state(Vector3.ZERO, Vector3.ZERO, Quaternion.IDENTITY, Vector3.ZERO)
	fd.step_6dof(dt, [f_hov + 0.5, f_hov - 0.5, f_hov - 0.5, f_hov + 0.5], [0.0, 0.0, 0.0, 0.0], Vector3.ZERO, Vector3.ZERO, true)
	_assert(fd.alpha_body.z < -1.0 and absf(fd.alpha_body.x) < 1e-5, "Roll differential produces pure Z-axis angular acceleration (az=%.3f)" % fd.alpha_body.z)

	# 5. Pitch response (front motors 0,1 > rear motors 2,3 -> nose up = positive X torque)
	fd.reset_state(Vector3.ZERO, Vector3.ZERO, Quaternion.IDENTITY, Vector3.ZERO)
	fd.step_6dof(dt, [f_hov + 0.5, f_hov + 0.5, f_hov - 0.5, f_hov - 0.5], [0.0, 0.0, 0.0, 0.0], Vector3.ZERO, Vector3.ZERO, true)
	_assert(fd.alpha_body.x > 1.0 and absf(fd.alpha_body.z) < 1e-5, "Pitch differential produces pure X-axis angular acceleration (ax=%.3f)" % fd.alpha_body.x)

	# 6. Yaw response (CW motors 0,2 reaction +Y > CCW motors 1,3 reaction -Y)
	fd.reset_state(Vector3.ZERO, Vector3.ZERO, Quaternion.IDENTITY, Vector3.ZERO)
	fd.step_6dof(dt, [f_hov, f_hov, f_hov, f_hov], [0.4, 0.1, 0.4, 0.1], Vector3.ZERO, Vector3.ZERO, true)
	_assert(fd.alpha_body.y > 1.0 and absf(fd.alpha_body.x) < 1e-5 and absf(fd.alpha_body.z) < 1e-5, "Yaw torque produces pure Y-axis angular acceleration (ay=%.3f)" % fd.alpha_body.y)

	# 7. Torque-free rotational conservation (Energy & Angular Momentum magnitude)
	fd.reset_state(Vector3.ZERO, Vector3.ZERO, Quaternion.IDENTITY, Vector3(0.0, 5.0, 0.0))
	var ke0: float = fd.rotational_kinetic_energy_j()
	var L0: float = fd.angular_momentum_body().length()
	for _k in range(480):
		fd.step_6dof(dt, [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], Vector3.ZERO, Vector3.ZERO, false)
	var ke1: float = fd.rotational_kinetic_energy_j()
	var L1: float = fd.angular_momentum_body().length()
	_assert(absf(ke1 - ke0) < 1e-6 and absf(L1 - L0) < 1e-6, "Torque-free rotational energy & angular momentum conserved (dE=%.6f, dL=%.6f)" % [absf(ke1 - ke0), absf(L1 - L0)])

	# 8. Singularity-free quaternion rotation past +/-90 deg pitch
	fd.reset_state(Vector3.ZERO, Vector3.ZERO, Quaternion.IDENTITY, Vector3(PI, 0.0, 0.0))
	for _k in range(240): # 180 deg pitch flip
		fd.step_6dof(dt, [0.0, 0.0, 0.0, 0.0], [0.0, 0.0, 0.0, 0.0], Vector3.ZERO, Vector3.ZERO, false)
	_assert(absf(fd.quat.length() - 1.0) < 1e-5 and not is_nan(fd.quat.w), "Quaternion crosses 90/180 deg pitch smoothly without singularity (|q|=%.6f)" % fd.quat.length())

	print("=== TEST 6DOF DYNAMICS SUMMARY: %d passed, %d failed ===" % [passed, failed])
	quit(1 if failed > 0 else 0)

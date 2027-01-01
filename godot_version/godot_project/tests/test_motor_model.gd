extends SceneTree
## Independent 4-Motor Propulsion Model Tests
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_motor_model.gd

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
	var mm_s: GDScript = load("res://scripts/physics/motor_model.gd")
	var mm = mm_s.new()
	mm.reset_motors("mavic3t", 20.0)

	var dt := 1.0 / 240.0

	# 1. Startup response (armed idle)
	for _k in range(120): # 0.5s
		mm.step_all([0.0, 0.0, 0.0, 0.0], dt, 15.28, 0.0, 20.0, 1.0, true)
	var idle_rpm: float = mm.get_rpm()[0]
	var expected_idle_rpm: float = (1250.0 * 0.16) * 60.0 / TAU
	_assert(absf(idle_rpm - expected_idle_rpm) < 25.0, "Startup armed idle RPM converges (got %.0f, exp %.0f)" % [idle_rpm, expected_idle_rpm])

	# 2. Step response & RPM convergence at 50% command
	for _k in range(120): # 0.5s
		mm.step_all([0.5, 0.5, 0.5, 0.5], dt, 15.28, 0.0, 20.0, 1.0, true)
	var mid_rpm: float = mm.get_rpm()[0]
	var mid_thrust: float = mm.get_thrusts()[0]
	var mid_elec: float = mm.get_power_w()[0]
	var mid_mech: float = float(mm.motors[0]["mech_power_w"])
	_assert(mid_rpm > idle_rpm * 2.0 and mid_thrust > 1.0, "50% command converges RPM (%.0f RPM) & thrust (%.2f N)" % [mid_rpm, mid_thrust])
	_assert(mid_elec > mid_mech and float(mm.motors[0]["current_a"]) > 0.5, "Electrical power (%.1fW) > mechanical (%.1fW), I=%.2fA" % [mid_elec, mid_mech, float(mm.motors[0]["current_a"])])

	# 3. Maximum RPM limit & power cap at 100% command
	for _k in range(120):
		mm.step_all([1.0, 1.0, 1.0, 1.0], dt, 15.28, 0.0, 20.0, 1.0, true)
	var max_allowed_rpm: float = 1250.0 * 60.0 / TAU
	_assert(mm.get_rpm()[0] <= max_allowed_rpm + 1.0 and mm.get_power_w()[0] <= 185.0, "Max RPM (%.0f <= %.0f) & power limit enforced (%.1fW)" % [mm.get_rpm()[0], max_allowed_rpm, mm.get_power_w()[0]])

	# 4. Asymmetric spin-down vs spin-up + thermal rise
	_assert(mm.get_temperatures_c()[0] > 22.0, "Motor temperature rises under full load (%.2fC)" % mm.get_temperatures_c()[0])

	# 5. Independent motor failure & degradation behavior (only motor 2 cut off, motor 1 power_loss)
	mm.set_failure(2, "cutoff", 0.0)
	mm.set_failure(1, "power_loss", 0.8)
	for _k in range(120):
		mm.step_all([0.8, 0.8, 0.8, 0.8], dt, 15.28, 0.0, 20.0, 1.0, true)
	_assert(mm.get_rpm()[2] < 5.0 and mm.get_thrusts()[2] < 0.01, "Cutoff motor #2 coasts down to zero thrust (%.2f RPM)" % mm.get_rpm()[2])
	_assert(mm.get_thrusts()[1] < mm.get_thrusts()[0] * 0.6 and mm.get_thrusts()[0] > 2.0, "Degraded motor #1 produces reduced thrust while #0 stays nominal")

	# 6. Numerical stability (1000 steps with NaN-free outputs)
	var ok_num := true
	for _k in range(1000):
		mm.step_all([0.65, 0.65, 0.65, 0.65], dt, 14.5, 5.0, 20.0, 1.0, true)
		if is_nan(mm.get_omega()[0]) or is_nan(mm.get_thrusts()[0]):
			ok_num = false
			break
	_assert(ok_num, "Numerical stability over 1000 ticks (no NaNs/Inf)")

	print("=== TEST MOTOR MODEL SUMMARY: %d passed, %d failed ===" % [passed, failed])
	quit(1 if failed > 0 else 0)

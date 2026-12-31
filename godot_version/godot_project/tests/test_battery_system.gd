extends SceneTree
## Electrical & LiPo Battery System Tests (Real Jolt 240 Hz Space)
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_battery_system.gd

var passed := 0
var failed := 0
var rb: RigidBody3D
var fp
var dd
var fp_plan
var spec: Dictionary
var t := 0.0
var phase := 1
var phase_t := 0.0

var hover_amps := 0.0
var hover_v := 0.0
var climb_amps := 0.0
var climb_v := 0.0
var descent_amps := 0.0
var recovery_v := 0.0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _initialize() -> void:
	var dd_s: GDScript = load("res://scripts/drone_data.gd")
	dd = dd_s.new()
	var fp_s: GDScript = load("res://scripts/flight_physics.gd")
	var bc_s: GDScript = load("res://scripts/battery_config.gd")
	fp_plan = load("res://scripts/flight_planner.gd")
	spec = dd.SPECS["mavic3t"].duplicate(true)

	# 1. BatteryConfig initialization across all 5 drones
	for k in dd.DRONE_ORDER:
		var bc = bc_s.from_spec(dd.SPECS[k])
		_assert(bc.cells == int(dd.SPECS[k]["cells"]) and bc.capacity_mah > 1500.0, "BatteryConfig init valid for %s (%dS, %.0fmAh)" % [k, bc.cells, bc.capacity_mah])

	var world_root := Node3D.new()
	get_root().add_child(world_root)
	rb = RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs
	rb.add_child(cs)
	world_root.add_child(rb)
	rb.global_position = Vector3(0.0, 15.0, 0.0)

	fp = fp_s.new()
	fp.reset(spec)
	fp.apply_body_properties(rb, spec)

func _physics_process(delta: float) -> bool:
	t += delta
	phase_t += delta
	var sticks := {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}

	match phase:
		1:
			# Hover baseline (3.0s so initial motor spinup settles cleanly)
			if phase_t >= 3.0:
				hover_amps = fp.current_a
				hover_v = fp.voltage_v
				var sum_mech: float = fp.motor_mech_power_w[0] + fp.motor_mech_power_w[1] + fp.motor_mech_power_w[2] + fp.motor_mech_power_w[3]
				var sum_elec: float = fp.motor_power_w[0] + fp.motor_power_w[1] + fp.motor_power_w[2] + fp.motor_power_w[3]
				_assert(hover_amps > 2.0 and fp.power_w > sum_mech, "Hover electrical power (%.1fW) > mechanical (%.1fW), I=%.2fA" % [fp.power_w, sum_mech, hover_amps])
				_assert(sum_elec > sum_mech and fp.remaining_mah < fp.effective_capacity_mah, "Efficiency & Coulomb counting active (rem=%.2fmAh)" % fp.remaining_mah)
				phase = 2; phase_t = 0.0
		2:
			# Aggressive climb (1.2s) -> higher current & voltage sag
			sticks["ly"] = 0.9
			if phase_t >= 1.2:
				climb_amps = fp.current_a
				climb_v = fp.voltage_v
				_assert(climb_amps > hover_amps * 1.15, "Climb draws more current than hover (%.2fA vs %.2fA)" % [climb_amps, hover_amps])
				_assert(climb_v < hover_v and climb_v < fp.ocv_v, "Voltage sag under load (V=%.3fV < OCV=%.3fV)" % [climb_v, fp.ocv_v])
				phase = 3; phase_t = 0.0
		3:
			# Descent (1.5s) -> lower current & voltage recovery
			sticks["ly"] = -0.6
			if phase_t >= 1.5:
				descent_amps = fp.current_a
				recovery_v = fp.voltage_v
				_assert(descent_amps < climb_amps * 0.8, "Descent draws less current than climb (%.2fA vs %.2fA)" % [descent_amps, climb_amps])
				_assert(recovery_v > climb_v, "Voltage recovers when load drops (%.3fV > %.3fV)" % [recovery_v, climb_v])
				# Trigger Level 4 & thermal checks
				fp.remaining_mah = fp.effective_capacity_mah * 0.04
				phase = 4; phase_t = 0.0
		4:
			# Level 4 protection + voltage->thrust coupling + SOH swap
			if phase_t >= 0.8:
				_assert(fp.batt_alert_level == 4, "Level 4 protection triggered at 4%% SOC (lvl=%d)" % fp.batt_alert_level)
				_assert(fp.voltage_thrust_scale < 0.99, "Low voltage reduces motor ceiling naturally (scale=%.3f)" % fp.voltage_thrust_scale)
				_assert(fp.motor_omega[0] > 100.0, "No abrupt motor cutoff at Level 4 (omega0=%.1f)" % fp.motor_omega[0])
				var rem_s: float = fp_plan.remaining_flight_sec(fp.battery_pct, spec, fp.current_a, fp.remaining_wh, fp.avg_power_w)
				_assert(rem_s >= 0.0 and rem_s < 300.0, "Dynamic remaining flight time coherent (%.1fs)" % rem_s)

				# Thermal rise check
				_assert(fp.esc_temp_c > fp.ambient_temp_c + 2.0 and fp.motor_temps_c[0] > fp.ambient_temp_c + 2.0, "ESC (%.1fC) & Motor (%.1fC) heat under load" % [fp.esc_temp_c, fp.motor_temps_c[0]])

				# SOH aging on battery swap after deep discharge
				var prev_soh: float = fp.soh_pct
				fp.swap_battery(spec, true)
				_assert(fp.cycle_count == 1 and fp.soh_pct < prev_soh and fp.battery_pct == 100.0, "SOH ages on deep cycle swap (C%d, SOH=%.2f%%, SOC=%.0f%%)" % [fp.cycle_count, fp.soh_pct, fp.battery_pct])
				print("=== TEST BATTERY SYSTEM SUMMARY: %d passed, %d failed ===" % [passed, failed])
				if dd != null: dd.free()
				return true

	fp.step_body(rb, delta, spec, "pos_hold", sticks, maxf(0.0, rb.global_position.y), t, 0.0, 0.0, true)
	return false

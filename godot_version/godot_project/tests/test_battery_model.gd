extends SceneTree
## Standalone Thevenin 1-RC BatteryModel Verification Suite
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_battery_model.gd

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
	var dd_s: GDScript = load("res://scripts/drone_data.gd")
	var dd = dd_s.new()
	var spec: Dictionary = dd.SPECS["mavic3t"].duplicate(true)
	var bm_s: GDScript = load("res://scripts/physics/battery_model.gd")
	var bm = bm_s.new()
	bm.reset_from_spec(spec, 20.0)
	var dt := 1.0 / 60.0

	# 1. Discharge under different loads (hover 110W vs climb 320W)
	for _k in range(600): # 10s @ 110W
		bm.step_from_motors([24.0, 24.0, 24.0, 24.0], dt, 20.0, 0.0)
	var i_hov: float = bm.current_a
	var v_hov: float = bm.voltage_v
	var soc_after_hov: float = bm.soc_pct

	for _k in range(600): # 10s @ ~320W
		bm.step_from_motors([76.5, 76.5, 76.5, 76.5], dt, 20.0, 2.0)
	var i_climb: float = bm.current_a
	var v_climb: float = bm.voltage_v
	_assert(i_climb > i_hov * 2.2 and v_climb < v_hov, "High load draws higher current (%.2fA vs %.2fA) & induces voltage sag (%.3fV < %.3fV)" % [i_climb, i_hov, v_climb, v_hov])
	_assert(bm.soc_pct < soc_after_hov, "SOC decreases continuously via Coulomb counting (%.3f%% -> %.3f%%)" % [soc_after_hov, bm.soc_pct])

	# 2. Voltage recovery when load drops back
	for _k in range(180): # 3s low load
		bm.step_from_motors([10.0, 10.0, 10.0, 10.0], dt, 20.0, 0.0)
	_assert(bm.voltage_v > v_climb, "Voltage recovers on load reduction (%.3fV > %.3fV)" % [bm.voltage_v, v_climb])

	# 3. Temperature variation (-5C cold increases internal resistance & reduces effective capacity)
	var bm_cold = bm_s.new()
	bm_cold.reset_from_spec(spec, -5.0)
	bm_cold.step_load(120.0, dt, -5.0, 0.0)
	_assert(bm_cold.effective_r0_ohm > bm.effective_r0_ohm * 1.4 and bm_cold.effective_capacity_mah < bm.effective_capacity_mah, "Cold (-5C) increases R0 (%.3f > %.3f) & cuts capacity (%.0f < %.0f mAh)" % [bm_cold.effective_r0_ohm, bm.effective_r0_ohm, bm_cold.effective_capacity_mah, bm.effective_capacity_mah])

	# 4. Energy conservation & numerical consistency
	var e_balance := absf(bm.initial_wh - (bm.energy_used_wh + bm.remaining_wh))
	_assert(e_balance < 2.0, "Energy balance consistent within OCV-to-nominal spread (dE=%.3fWh, used=%.3fWh)" % [e_balance, bm.energy_used_wh])

	# 5. Low-voltage warning thresholds (Levels 2, 3, 4) & degradation on cycle swap
	bm.remaining_mah = bm.effective_capacity_mah * 0.22
	bm.step_load(110.0, dt, 20.0, 0.0)
	var lvl2: int = bm.alert_level
	bm.remaining_mah = bm.effective_capacity_mah * 0.12
	bm.step_load(110.0, dt, 20.0, 0.0)
	var lvl3: int = bm.alert_level
	bm.remaining_mah = bm.effective_capacity_mah * 0.04
	bm.step_load(110.0, dt, 20.0, 0.0)
	var lvl4: int = bm.alert_level
	_assert(lvl2 == 2 and lvl3 == 3 and lvl4 == 4, "Alert thresholds escalate cleanly (L%d -> L%d -> L%d)" % [lvl2, lvl3, lvl4])

	var prev_soh: float = bm.soh_pct
	bm.reset_state(20.0, true)
	_assert(bm.cycle_count == 1 and bm.soh_pct < prev_soh and bm.soc_pct == 100.0, "Battery SOH degrades on deep cycle (C%d, SOH=%.2f%%)" % [bm.cycle_count, bm.soh_pct])

	print("=== TEST BATTERY MODEL SUMMARY: %d passed, %d failed ===" % [passed, failed])
	quit(1 if failed > 0 else 0)

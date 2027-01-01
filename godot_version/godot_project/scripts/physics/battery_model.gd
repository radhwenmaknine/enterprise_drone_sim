class_name BatteryModel
extends RefCounted
## Thevenin 1-RC Equivalent-Circuit LiPo Battery & Electrical Distribution Model.
## Connects directly to 4-motor electrical power demand + avionics load.
## V_load = V_OCV(SOC) - I * R0(T, SOH) - V_pol, with dV_pol/dt = (I*R1 - V_pol) / tau_pol.

const BattCfgRes := preload("res://scripts/battery_config.gd")

var config: Resource
var soc_pct: float = 100.0
var soh_pct: float = 100.0
var cycle_count: int = 0
var temp_c: float = 22.0
var current_a: float = 0.0
var ocv_v: float = 17.4
var voltage_v: float = 17.4
var cell_voltage_v: float = 4.35
var power_w: float = 0.0
var avg_power_w: float = 100.0
var energy_used_wh: float = 0.0
var initial_wh: float = 80.0
var remaining_wh: float = 80.0
var remaining_mah: float = 5000.0
var effective_capacity_mah: float = 5000.0
var effective_r0_ohm: float = 0.045
var alert_level: int = 1
var _pol_drop_v: float = 0.0
var _cycle_depth: float = 0.0

func reset_from_spec(spec: Dictionary, p_ambient_c: float = 20.0) -> void:
	config = BattCfgRes.from_spec(spec)
	reset_state(p_ambient_c, false)

func reset_state(p_ambient_c: float = 20.0, increment_cycle: bool = true) -> void:
	if config == null:
		config = BattCfgRes.new()
	var bc := config as BattCfgRes
	if increment_cycle and bc.aging_enabled and _cycle_depth > 0.15:
		bc.cycle_count += 1
		bc.soh_pct = maxf(65.0, bc.soh_pct - bc.aging_per_cycle_pct * _cycle_depth)
	soh_pct = bc.soh_pct
	cycle_count = bc.cycle_count
	temp_c = p_ambient_c + 2.0
	var temp_cap := 1.0 - clampf((15.0 - temp_c) * 0.015, 0.0, 0.35)
	effective_capacity_mah = bc.capacity_mah * (soh_pct / 100.0) * temp_cap
	remaining_mah = effective_capacity_mah
	soc_pct = 100.0
	_cycle_depth = 0.0
	_pol_drop_v = 0.0
	current_a = 0.4
	ocv_v = float(bc.cells) * bc.full_cell_v
	voltage_v = ocv_v
	cell_voltage_v = bc.full_cell_v
	power_w = voltage_v * current_a
	avg_power_w = maxf(bc.avionics_power_w, 90.0)
	energy_used_wh = 0.0
	initial_wh = (effective_capacity_mah / 1000.0) * float(bc.cells) * bc.nominal_cell_v
	remaining_wh = initial_wh
	effective_r0_ohm = bc.internal_res_ohm
	alert_level = 1

func _ocv_per_cell(s_pct: float) -> float:
	var bc := config as BattCfgRes
	var s := clampf(s_pct / 100.0, 0.0, 1.0)
	var v0 := bc.min_cell_v
	var vk := minf(bc.full_cell_v - 0.15, v0 + 0.30)
	var vp := minf(bc.full_cell_v - 0.05, v0 + 0.72)
	if s < 0.12:
		return lerpf(v0, vk, s / 0.12)
	elif s < 0.82:
		return lerpf(vk, vp, (s - 0.12) / 0.70)
	return lerpf(vp, bc.full_cell_v, (s - 0.82) / 0.18)

func step_from_motors(motor_elec_power_w: Array, dt: float, ambient_temp_c: float = 20.0, air_speed_mps: float = 0.0) -> Dictionary:
	var sum_m := 0.0
	for p in motor_elec_power_w:
		sum_m += maxf(0.0, float(p))
	var bc := config as BattCfgRes
	return step_load(sum_m + bc.avionics_power_w, dt, ambient_temp_c, air_speed_mps)

func step_load(total_load_w: float, dt: float, ambient_temp_c: float = 20.0, air_speed_mps: float = 0.0) -> Dictionary:
	var bc := config as BattCfgRes
	var safe_dt := clampf(dt, 0.0002, 0.05)
	var cells := float(bc.cells)

	var soh_factor := clampf(soh_pct / 100.0, 0.65, 1.0)
	var temp_res_k := 1.0 + clampf((20.0 - temp_c) * 0.030, -0.15, 0.95)
	var temp_cap_k := 1.0 - clampf((15.0 - temp_c) * 0.015, 0.0, 0.35)
	effective_capacity_mah = maxf(200.0, bc.capacity_mah * soh_factor * temp_cap_k)
	effective_r0_ohm = bc.internal_res_ohm * temp_res_k * (1.0 + (1.0 - soh_factor) * bc.soh_res_growth)

	var target_i := maxf(0.0, total_load_w) / maxf(cells * 2.95, voltage_v)
	current_a = lerpf(current_a, target_i, minf(1.0, safe_dt * 6.0))

	# Coulomb counting
	var d_mah := (current_a * 1000.0 * safe_dt) / 3600.0
	remaining_mah = clampf(remaining_mah - d_mah, 0.0, effective_capacity_mah)
	soc_pct = clampf((remaining_mah / effective_capacity_mah) * 100.0, 0.0, 100.0)
	_cycle_depth = maxf(_cycle_depth, (100.0 - soc_pct) / 100.0)

	# Thermal balance (I^2*R0 Joule heating + airspeed cooling)
	var heat_w := current_a * current_a * effective_r0_ohm
	var cool_k := 0.035 + minf(0.06, air_speed_mps * 0.004)
	temp_c = clampf(temp_c + (heat_w * 0.075 - (temp_c - ambient_temp_c) * cool_k) * safe_dt, -20.0, 75.0)

	# Thevenin 1-RC terminal voltage
	ocv_v = cells * _ocv_per_cell(soc_pct)
	var r1 := effective_r0_ohm * bc.polarization_res_ratio
	_pol_drop_v += ((current_a * r1) - _pol_drop_v) * minf(1.0, safe_dt / maxf(0.2, bc.polarization_tau_s))
	var v_target := maxf(cells * 2.95, ocv_v - current_a * effective_r0_ohm - _pol_drop_v)
	voltage_v = lerpf(voltage_v, v_target, minf(1.0, safe_dt / maxf(0.05, bc.sag_tau_s)))
	cell_voltage_v = voltage_v / maxf(1.0, cells)

	power_w = voltage_v * current_a
	avg_power_w = lerpf(maxf(bc.avionics_power_w, avg_power_w), maxf(bc.avionics_power_w, power_w), minf(1.0, safe_dt * 0.35))
	energy_used_wh += (power_w * safe_dt) / 3600.0
	remaining_wh = (remaining_mah / 1000.0) * cells * bc.nominal_cell_v

	if soc_pct <= bc.danger_soc_pct or cell_voltage_v <= bc.danger_cell_v:
		alert_level = 4
	elif soc_pct <= bc.critical_soc_pct or cell_voltage_v <= bc.critical_cell_v:
		alert_level = 3
	elif soc_pct <= bc.low_soc_pct:
		alert_level = 2
	else:
		alert_level = 1

	return {
		"soc_pct": soc_pct,
		"soh_pct": soh_pct,
		"voltage_v": voltage_v,
		"cell_v": cell_voltage_v,
		"current_a": current_a,
		"power_w": power_w,
		"temp_c": temp_c,
		"alert_level": alert_level,
		"rem_s": remaining_flight_sec(),
	}

func remaining_flight_sec() -> float:
	var usable_wh := maxf(0.0, remaining_wh * 0.90) if soc_pct > 10.0 else maxf(0.0, remaining_wh)
	return (usable_wh / maxf(5.0, avg_power_w)) * 3600.0

class_name BatteryConfig
extends Resource
## Configurable LiPo battery, ESC/motor efficiency, aging (SOH), thermal & 4-level protection parameters [CALIBRATION].

@export_group("LiPo Cell & Capacity")
@export var cells: int = 4
@export var nominal_cell_v: float = 3.82
@export var full_cell_v: float = 4.35
@export var min_cell_v: float = 3.35
@export var critical_cell_v: float = 3.20
@export var danger_cell_v: float = 3.08
@export var capacity_mah: float = 5000.0
@export var internal_res_ohm: float = 0.045
@export var avionics_power_w: float = 14.0

@export_group("Motor & ESC Efficiency")
@export var motor_efficiency: float = 0.84
@export var esc_efficiency: float = 0.95
@export var kv_voltage_coupling: float = 0.65
@export var min_voltage_throttle_scale: float = 0.72

@export_group("Voltage Dynamics")
@export var sag_tau_s: float = 0.35
@export var polarization_tau_s: float = 2.8
@export var polarization_res_ratio: float = 0.35

@export_group("Aging & Health (SOH)")
@export var soh_pct: float = 100.0
@export var cycle_count: int = 0
@export var aging_enabled: bool = true
@export var aging_per_cycle_pct: float = 0.04
@export var soh_res_growth: float = 0.85

@export_group("Thermal Limits")
@export var batt_temp_elevated_c: float = 45.0
@export var batt_temp_critical_c: float = 58.0
@export var esc_temp_elevated_c: float = 70.0
@export var esc_temp_critical_c: float = 90.0
@export var motor_temp_elevated_c: float = 75.0
@export var motor_temp_critical_c: float = 98.0

@export_group("Low-Battery Protection (Levels 1-4)")
@export var low_soc_pct: float = 25.0
@export var critical_soc_pct: float = 15.0
@export var danger_soc_pct: float = 6.0
@export var danger_power_cap_ratio: float = 0.68
@export var danger_auto_descend: bool = true

static func from_spec(spec: Dictionary) -> Resource:
	var cfg := new()
	cfg.cells = int(spec.get("cells", 4))
	cfg.full_cell_v = float(spec.get("full_cell_v", 4.35))
	cfg.min_cell_v = float(spec.get("empty_cell_v", 3.35))
	cfg.critical_cell_v = maxf(3.05, cfg.min_cell_v - 0.15)
	cfg.danger_cell_v = maxf(2.95, cfg.min_cell_v - 0.27)
	cfg.internal_res_ohm = float(spec.get("internal_res", 0.045))
	# Derive default capacity_mah from nominal hover energy & battery_min so baseline flight time matches spec
	var mass_kg := float(spec.get("mass_kg", 1.0))
	var batt_min := maxf(10.0, float(spec.get("battery_min", 45.0)))
	var est_hover_w := mass_kg * 9.81 * 12.5 + cfg.avionics_power_w
	var v_nom := float(cfg.cells) * cfg.nominal_cell_v
	var est_wh := est_hover_w * (batt_min / 60.0)
	cfg.capacity_mah = clampf((est_wh / maxf(10.0, v_nom)) * 1000.0, 1500.0, 45000.0)
	return cfg

# Realistic UAV Battery & Electrical Model (`BatteryModel` + `BatteryConfig`)

## 1. Thevenin 1-RC Equivalent Circuit
- **Open-Circuit Voltage (`V_OCV(SOC)`):** Piecewise-linear LiPo discharge curve (`min_cell_v` to `full_cell_v`).
- **Terminal Voltage:** `V_load = V_OCV(SOC) - I * R0(T, SOH) - V_pol`, with RC polarization relaxation `dV_pol/dt = (I * R1 - V_pol) / polarization_tau_s`.
- **Coulomb Counting:** `remaining_mah -= I * 1000 * dt / 3600`, `SOC = remaining_mah / effective_capacity_mah`.
- **Remaining Flight Time:** `remaining_wh * 0.90 / avg_power_w * 3600`.

## 2. Parameters Requiring Manufacturer Specs or Experimental Calibration
- `capacity_mah`, `full_cell_v`, `min_cell_v`: Manufacturer LiPo datasheet.
- `internal_res_ohm` (`R0`), `polarization_res_ratio` (`R1/R0`), `polarization_tau_s`: Pulse-discharge / EIS bench test.
- `aging_per_cycle_pct`, `soh_res_growth`: Cycle-life empirical curve.

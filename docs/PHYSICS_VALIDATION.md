# Physics Calibration and Validation Report — Enterprise Drone Simulator

## 1. Verification Classification
- **Mathematically Verified:** Analytical closed-form checks (free fall, hover equilibrium, vertical acceleration $0.5g$, rotational energy/momentum conservation, singularity-free quaternion kinematics) in `tests/test_6dof_dynamics.gd` (**9 passed, 0 failed**).
- **Numerically Verified:** 240 Hz Jolt RigidBody3D + sensor/battery/controller integration in `tests/validation_lab.gd` (**9 passed, 1 failed** — see deviations below).
- **Experimental Data Validation:** `PENDING_BENCH_FLIGHT_DATA` — this simulator is **not** claimed to be experimentally validated against physical flight logs or thrust-stand measurements until bench/flight data are collected.

## 2. Reproducible Validation Procedure
```powershell
.\godot_version\tools\godot\Godot_v4.3-stable_win64_console.exe --headless --path .\godot_version\godot_project --script res://tests/validation_lab.gd
```
- **Aircraft:** `mavic3t` | **Timestep:** `240 Hz` (`1/240 s`) | **Deterministic RNG Seed:** `42`
- **Configuration:** `godot_version/godot_project/data/calibration_lab.json`
- **Exported Artifacts:** `docs/validation_results.json`, `docs/validation_results.csv` (and `user://validation_results.*`)

## 3. Standardized 10-Test Results

| Test ID | Initial Conditions | Expected Envelope | Measured | Reference | Deviation | Status |
|---|---|---|---|---|---|---|
| `01_hover_stability` | `pos=(0,15,0)`, `wind=0`, `pos_hold`, `2.0 s` | `drift <= 0.50 m` | `0.0253 m` | `0.0000 m` | `0.0253 m` | **PASS** |
| `02_vertical_accel` | `pos=(0,10,0)`, `ly=0.8`, `1.5 s` | `vy >= 2.50 m/s` | `4.5718 m/s` | `4.8000 m/s` | `0.2282 m/s` | **PASS** |
| `03_horizontal_translation` | `pos=(0,15,0)`, `ry=0.7`, `1.5 s` | `vh >= 4.00 m/s` | `5.9243 m/s` | `10.5000 m/s` | `4.5757 m/s` | **PASS** |
| `04_roll_response` | `atti`, `rx=0.8`, `0.8 s` | `18..38 deg` | `27.7069 deg` | `28.0000 deg` | `0.2931 deg` | **PASS** |
| `05_pitch_response` | `atti`, `ry=0.8`, `0.8 s` | `18..38 deg` | `27.6234 deg` | `28.0000 deg` | `0.3766 deg` | **PASS** |
| `06_yaw_response` | `normal`, `lx=0.8`, `0.8 s` | `\|wy\| >= 0.50 rad/s` | `0.4056 rad/s` | `1.2500 rad/s` | `0.8444 rad/s` | **FAIL** |
| `07_wind_rejection` | `pos_hold`, `wind=6.0 m/s`, `2.5 s` | `drift <= 1.20 m` | `1.1328 m` | `0.0000 m` | `1.1328 m` | **PASS** |
| `08_gps_degradation` | `pos_hold`, `gps_failed=true`, `0.5 s` | `fallback=alt_hold` | `1.0000` | `1.0000` | `0.0000` | **PASS** |
| `09_battery_discharge` | `pos_hold`, `2.0 s` hover | `soc_drop >= 0.01%` | `0.0480%` | `0.0550%` | `0.0070%` | **PASS** |
| `10_controlled_landing` | `y0=2.5 m`, `ly=-0.35`, `2.0 s` | `\|vy\| <= 2.50 m/s` | `2.0421 m/s` | `1.8000 m/s` | `0.2421 m/s` | **PASS** |

## 4. Diagnostic Note on `06_yaw_response`
At `0.8 s` of `lx=0.8` in `normal` mode, yaw angular rate reached `0.4056 rad/s` (`23.2°/s`), below the `0.50 rad/s` threshold because `torque_coeff_kq` (`4.88e-7`) + yaw inertia (`0.241 * ratio`) + `max_moment_ratio_yaw` (`0.45`) produces a slower yaw ramp than roll/pitch. Per validation rules, model parameters were **not** altered to force a pass; this deviation is logged for experimental yaw-rate bench calibration.

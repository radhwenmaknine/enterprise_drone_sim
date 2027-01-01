# Quadcopter Motor & ESC Model (`MotorModel`)

## 1. Signal Chain
1. **Command Input (`cmd ∈ [0, 1]`):** Normalized motor demand.
2. **ESC 1st-Order Lag:** `esc_cmd += (cmd - esc_cmd) * min(1, dt / tau_esc_s)`.
3. **Voltage & Health Envelope:** `eff_max_w = max_omega_rad_s * lerp(1.0, bus_v / nominal_bus_v, 0.65)`. Power cap limits `target_w` if estimated electrical power exceeds `power_limit_w`.
4. **Asymmetric Rotor Dynamics:** 1st-order response using `tau_up_s` when accelerating and `tau_down_s` when coasting down.
5. **Thrust & Torque:** `T = k_t * omega^2 * env_mult`, `Q = k_q * omega^2 * env_mult`.
6. **Electrical Power & Thermal:** `P_elec = P_mech / (eta_motor * eta_esc)`, `I = P_elec / bus_v`, feeding motor/ESC thermal balance with airspeed cooling.

## 2. Parameters Requiring Experimental Measurements
Configured in `data/motor_config.json` (currently initial `[CALIBRATION]` estimates):
- `k_t`, `k_q`: static thrust & torque stand measurements per propeller/motor pair.
- `tau_esc_s`, `tau_up_s`, `tau_down_s`: optical tachometer step-response measurements.
- `eta_motor`, `eta_esc`: dynamometer + power analyzer efficiency curve.

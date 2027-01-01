# UAV Aerodynamic, Wind & Ground-Effect Model

## 1. Components
- `WindModel` (`scripts/physics/wind_model.gd`): mean wind (`base_speed_mps`, `direction_rad`), periodic gusts, 1/7 power-law altitude shear, and seeded Gauss-Markov/Dryden-style turbulence.
- `GroundEffectModel` (`scripts/physics/ground_effect.gd`): Cheeseman-Bennett thrust augmentation factor `1 / (1 - (R / 4h)^2)` with airspeed cushion washout.
- `AerodynamicModel` (`scripts/physics/aerodynamic_model.gd`): ISA barometric air density `rho(h, T)`, relative air velocity `V_air = V_body - V_wind`, 3-axis linear + quadratic drag, angular damping, and VRS descent envelope.

## 2. Known Model Limitations (Non-CFD)
- Does not solve full Navier-Stokes / CFD rotor wake or fuselage-rotor interference.
- Drag and VRS envelopes use calibrated lumped-parameter approximations rather than wind-tunnel lookup tables.
- Ground effect is modeled quasi-statically as a scalar thrust multiplier without sloped-terrain reflection.

# Deterministic Simulation Clock Design — Enterprise Drone Simulator

## 1. Purpose
Decouples render frame timing from the `240 Hz` (`fixed_dt = 1/240 s`) physics and flight-control loop via `SimulationClock` (`scripts/core/simulation_clock.gd`) and `SimulationManager` (`scripts/core/simulation_manager.gd`).

## 2. Accumulator Loop & Safeguards
- **Fixed Timestep:** `fixed_hz = 240.0`, `fixed_dt = 0.00416667 s`. Every `SimulationManager.step(...)` executes `0..N` substeps strictly of duration `fixed_dt` — never uncontrolled variable `dt`.
- **Frame-Delay Clamping:** Raw frame delta is clamped to `max_frame_dt = 0.10 s` and substeps per frame are capped at `max_substeps_per_frame = 32` to prevent spiral-of-death stalls.
- **Controls:** `pause()`, `resume()`, and `set_time_scale(0.0..8.0)` govern time progression cleanly without altering physics equations.
- **Interpolation & Diagnostics:** `alpha = accumulator_sec / fixed_dt` supports smooth render interpolation; `get_diagnostics()` exposes `tick_count`, `elapsed_sec`, `last_frame_dt`, `last_substeps`, `max_substeps_hit`, `clamped_frames`, and `dropped_time_sec`.

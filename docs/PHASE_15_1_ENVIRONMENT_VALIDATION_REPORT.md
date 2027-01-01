# Phase 15.1 — Environment Validation & Physical Consistency Report

## 1. Hardening Changes
- **`scripts/environment/environment_manager.gd`:**
  - Added `VegetationColliders` (`StaticBody3D` + `CylinderShape3D` trunk colliders) synchronized with `VegetationMultiMesh` tree transforms.
  - Added `colliding_object_count`, `multimesh_instance_count`, and `query_line_of_sight()` separating physical raycast occlusion from visual fog visibility range (`weather.visibility_m`).
- **`tests/test_phase15_1_environment.gd`:** Replaced weak assertions with 25-point heightmap sync checks, independent drop-collision tests, bidirectional weather transitions, spatial wind shear/seed determinism, and generation performance benchmarks.

## 2. Exact Test Results (`test_phase15_1_environment.gd` — 12 passed, 0 failed)
- **TASK 1 (Terrain — 25 samples):** `max_err = 0.000000 m` between `sample_height()` and `HeightMapShape3D` `heights` (`4225` cells); mountain relief range `24.08 m`; flat helipad normal `Y = 1.0000`.
- **TASK 2 (Independent Collisions):**
  - `LandingPad_0`: `y = 0.300 m` (`exp = 0.300 m`, `vy = 0.000 m/s`)
  - `Building_0`: `y = 16.082 m` (`exp = 16.082 m`, `vy = 0.000 m/s`)
  - `Tree_0`: `y = 6.218 m` (`exp = 6.218 m`, `vy = 0.000 m/s`)
  - `Terrain_Slope`: `y = 1.608 m` (`exp = 1.638 m`, `vy = 0.000 m/s`)
- **TASK 3 (Weather Transitions):** Clear → Adverse → Clear visibility `3000 -> 165 -> 2886 m`, `rain = 0.81`.
- **TASK 4 (Spatial Wind & Determinism):** Altitude shear `2 m = 8.07 m/s < 40 m = 12.26 m/s`; identical deterministic seed (`77`) produces `0.0000 m/s` difference.
- **TASK 5 (Environment Generation Metrics — Headless):**
  - `open_field`: `64.84 ms` | `9` objs | `28` colliders | `18` MultiMesh | `19.79 -> 19.72 MB`
  - `urban_navigation`: `65.99 ms` | `40` objs | `65` colliders | `24` MultiMesh | `19.72 -> 20.14 MB`
  - `industrial_inspection`: `67.98 ms` | `31` objs | `42` colliders | `10` MultiMesh | `20.14 -> 19.98 MB`
- **TASK 6 (LOS vs Visibility):** Raycast detects `Building_0` obstruction vs clear sky.

## 3. Headless vs Graphical Rendering Distinction
- **GPU / Rendering Metrics (Avg FPS, Min FPS, Frame Time P95, Draw Calls, GPU VRAM):** `NOT_MEASURED_IN_HEADLESS` (no GPU metrics are fabricated from `--headless` dummy-renderer runs).

## 4. Regression & Limitations
- [test_environment_simulation.gd](file:///d:/Application/enterprise_drone_sim/godot_version/godot_project/tests/test_environment_simulation.gd): **9 passed, 0 failed**.
- Graphical FPS/VRAM profiling must be run in windowed Forward+ mode on target GPU hardware.

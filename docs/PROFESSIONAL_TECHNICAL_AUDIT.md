# Professional Technical Audit — Enterprise Drone Simulator

**Audit Scope:** Full repository (`godot_version/`, `rc_bridge/`, tests, resources, configuration)  
**Mode:** Read-only Technical Audit (no source files modified, deleted, or renamed)  
**Engine:** Godot 4.3 (`Forward Plus`, Jolt Physics 3D @ `240 Hz`) + Python 3 (`rc_bridge` Tkinter/ADB/UDP)

---

## 1. Executive Summary

Enterprise Drone Simulator already delivers a rich, functional offline UAV training prototype: 5 airframes (`mavic3`, `mavic3e`, `mavic3t`, `m30t`, `m350rtk`), a `240 Hz` Jolt `RigidBody3D` cascaded flight controller (`FlightPhysics`), IMU/Baro/GPS/RTK simulation (`Sensors`), a LiPo electrical/thermal model (`BatteryConfig` + `FlightPhysics`), a multi-pilot Academy (`AcademyData`, `SchoolData`, `SchoolEval`, `Database`), procedural world & weather, and a standalone Python DJI RC Plus ADB-to-UDP bridge (`rc_bridge/`).

However, transforming this prototype into an **enterprise-grade, deterministic, multi-service UAV training platform (Godot + Python + FastAPI)** faces three primary structural blockers:
1. **Extreme God Object (`main.gd`, 5,210 lines, 107 functions):** mixes simulation orchestration, HUD construction, camera rigs, weather/graphics, survey planning, Academy modal flows, replay, and telemetry logging in one file.
2. **Physics Calibration vs. First-Principles Gaps:** while rigid-body dynamics (`T = kT * w^2`), inertia, and cascaded PIDs are solid, several physical parameters are empirical calibration values (`DronePhysicsConfig` `[CALIBRATION]`, simplified induced-power factor `7.8`, sinusoidal deterministic wind instead of Dryden/von Kármán turbulence, and absence of blade-flapping/translational lift).
3. **Python/FastAPI Target Architecture Missing:** `rc_bridge/` is a standalone Tkinter + ADB + UDP (`127.0.0.1:5005`) utility; there is currently **no FastAPI backend**, no centralized telemetry/session API, and no automated CI test runner gating `rc_bridge` + Godot together.

---

## 2. Existing Architecture

- **Entry Point:** `godot_version/godot_project/scenes/Main.tscn` (4 lines) → `scripts/main.gd` (5,210 lines).
- **Autoload Singletons (`project.godot`):** `DroneData`, `I18n`, `AcademyData`, `Database`, `AudioFx`.
- **Simulation Core (`RefCounted` + `Resource`):** `FlightPhysics`, `Sensors`, `DamageSystem`, `DronePhysicsConfig`, `PidProfile` (`.tres` per drone/payload), `NavHoldConfig`, `BatteryConfig`, `WeatherPreset` (`.tres`).
- **World & Rendering:** `WorldBuilder`, `WorldInstancing`, `WorldZones`, `WorldExpansion`, `WorldPropsCatalog`, `WorldFx`, `WeatherSystem`, `MotionBlurCompositor`, `HumanIkBuilder`, `DroneBuilder`.
- **UI & Training:** `PilotHud`, `FlightScreenUI`, `DjiRcHud`, `RcFrameOverlay`, `GraphicsPanel`, `SchoolUI`, `SchoolData`, `SchoolEval`, `VirtualInstructor`, `FlightPlan`, `Analysis`, `CourseManager`.
- **Hardware & Streaming I/O:** `InputRC`, `ControllerProfile`, `RcPlusBridge`, `RcBridgeReceiver` (UDP `5005`), `RcStreamServer` (TCP/HTTP MJPEG `8080`).
- **Python Layer (`rc_bridge/`):** `rc_bridge.py` (Tkinter GUI), `bridge_core.py` (UDP sender + optional ViGEm Xbox), `adb_reader.py`, `logcat_reader.py`, `profiles.py`, `wizard.py`.

---

## 3. Complete Module Inventory

| Layer | Module / File | Lines | Status | Role |
|---|---|---|---|---|
| **Core** | `scripts/main.gd` | 5,210 | Verified (God Object) | Main loop, scene, HUD, flight state, Academy, replay |
| **Core** | `scripts/drone_data.gd` | 304 | Verified | Specs (`SPECS`, `M350_PAYLOADS`), geodetic origin |
| **Core** | `scripts/database.gd` | 341 | Verified | Offline JSON DB (`user://drone_sim_db.json`) + backup |
| **Physics** | `scripts/flight_physics.gd` | 881 | Verified | 240 Hz `RigidBody3D`, 4-stage PID, mixer, battery, thermal |
| **Physics** | `scripts/drone_physics_config.gd` | 50 | Verified | `[CALIBRATION]` mass, inertia, `kT`, `kQ`, drag |
| **Physics** | `scripts/pid_profile.gd` | 79 | Verified | Per-axis PID gains & IMU params (`.tres`) |
| **Physics** | `scripts/nav_hold_config.gd` | 34 | Verified | GPS/Baro/PosHold/AltHold parameters |
| **Physics** | `scripts/battery_config.gd` | 57 | Verified | LiPo cells, OCV/sag, SOH aging, thermal, 4-level alerts |
| **Physics** | `scripts/damage_system.gd` | 60 | Verified | Impact energy `0.5*m*v^2` & per-part motor health |
| **Sensors** | `scripts/sensors.gd` | 219 | Verified | IMU complementary filter, Baro, GPS/RTK, compass |
| **World** | `scripts/world_builder.gd` (+ `world_*`) | 2,126 | Verified | Terrain, MultiMesh instancing, props, FX |
| **Weather** | `scripts/weather_system.gd` (+ `.tres`) | 209 | Verified | Time-of-day, rain/fog/snow/storm transitions |
| **UI** | `scripts/pilot_hud.gd`, `flight_screen_ui.gd`, `dji_rc_hud.gd` | 1,358 | Verified | In-flight HUD, minimap, RC overlay |
| **Training** | `scripts/academy_data.gd`, `school_*.gd`, `course_manager.gd`, `virtual_instructor.gd` | 1,703 | Verified | L1–L12 lessons, exams, obstacle courses, scoring |
| **RC/Net** | `scripts/input_rc.gd`, `rc_bridge_receiver.gd`, `rc_stream_server.gd` | 1,423 | Verified | HID/Xbox, UDP JSON Rx (`5005`), HTTP MJPEG Tx (`8080`) |
| **Python** | `rc_bridge/*.py` | 1,845 | Verified | ADB event/logcat reader, profile manager, UDP bridge |
| **Python** | FastAPI Service | 0 | **Not Implemented** | Planned target backend; absent from repository |

---

## 4. Physics Engine Assessment

1. **Update Frequency & Timestep:** `common/physics_ticks_per_second=240` (`dt ≈ 4.167 ms`) using `JoltPhysics3D`. Deterministic inside `_physics_process`, though `main.gd` also runs sensor/camera/HUD updates in `_process(delta)` (variable frame time).
2. **Mass & Inertia:** `RigidBody3D.mass = base_mass + payload_kg`, `CENTER_OF_MASS_MODE_CUSTOM`, diagonal `inertia_diagonal` scaled by mass ratio. Missing: off-diagonal products of inertia and payload CoM offset vector (only a hardcoded `0.02` Z-shift when `payload_kg > 0`).
3. **Coordinate System:** Godot right-handed (`-Z` forward, `+Y` up, `+X` right, `EULER_ORDER_YXZ`). X-Quad motor layout: `0=FL (CW)`, `1=FR (CCW)`, `2=RR (CW)`, `3=RL (CCW)`, `MOTOR_DIR = [1, -1, 1, -1]`.
4. **Motor Thrust & Dynamics:** `T_i = kT * w_i^2 * ige_factor * env_thrust_mult * (1 - 0.28*vrs)`. Asymmetric 1st-order lag (`tau_motor_up = 0.030 s`, `tau_motor_down = 0.052 s`). **Weakness:** static `kT`, `kQ` without advance-ratio / inflow-velocity thrust degradation at high climb/forward speeds, and no blade flapping moments.
5. **PID Architecture & Mixing:** 4-level cascade: Level 0 (`NavHoldConfig` PosHold/AltHold) → Level 1 (Velocity → Attitude) → Level 2 (Attitude → Rate, bypassed in `manual`) → Level 3 (Rate → Moments). Conditional anti-windup + 1st-order LPF on all D-terms (`18 Hz`). `mix_x_quad` prioritizes Roll/Pitch over Yaw under saturation. **Weakness:** Level 2 uses Euler angles (`est_pitch`, `est_roll`) rather than quaternion/SO(3) attitude error, which degrades near large tilt angles (>60°).
6. **Aerodynamics, Wind & Ground Effect:** Quadratic + linear 3-axis drag (`drag_quad_coeff`, `drag_linear_coeff`), Cheeseman-Bennett IGE (`agl < 5*prop_r`, capped at `1.28`), VRS (`vy ∈ [-7.2, -1.8]`, `h_spd < 2.8`), air density vs. altitude/temp, and rain icing. **Weakness:** `compute_wind` uses deterministic sums of `sin`/`cos` rather than stochastic Dryden turbulence; translational lift is not modeled.
7. **Numerical Stability:** `inv_dt` guarded (`maxf(0.0005, dt)`), `cos_tilt` clamped at `>= 0.45`, anti-windup active. Stable at `240 Hz`.

---

## 5. Sensor System Assessment (`scripts/sensors.gd`)

- **IMU:** `240 Hz` complementary filter (`comp_alpha = 0.985`) with gyro random-walk bias, Gaussian gyro/accel noise, and quaternion integration (`_est_quat`). **Weakness:** no 3-axis magnetometer fusion in attitude yaw, no vibration-induced accel bias clipping.
- **Barometer:** `50 Hz` (`baro_delay_s = 0.04 s`), Gaussian noise, random-walk drift (`±0.35 m`), fused with vertical velocity (`alpha = 0.96`). **Weakness:** no temperature-dependent pressure offset or rotor-wash ground-effect pressure spike near ground.
- **GPS / RTK:** `10 Hz` (`gps_delay_s = 0.12 s` queue), RTK FIX / RTK FLOAT / GPS 3D / NO GPS states with `gps_eph`, `gps_epv`, `gps_age_s`, and occlusion check. **Weakness:** occlusion is a single hardcoded bounding box (`x < -20, z > 20, y < 14`) in `main.gd` rather than raycasted skyline/multipath masking.

---

## 6. Battery System Assessment (`scripts/battery_config.gd`, `scripts/flight_physics.gd`)

- **Implemented:** Per-motor mechanical/electrical power with `motor_efficiency` (`0.84`) and `esc_efficiency` (`0.95`), Coulomb counting (`remaining_mah`), piecewise-linear LiPo OCV curve, ohmic + RC polarization voltage sag, `kv_voltage_coupling` limiting `max_w_eff`, thermal model (battery, ESC, 4 motors), SOH cycle aging (`swap_battery`), and 4-level protection (Level 4 progressive power cap + controlled descent without motor cutoff).
- **Weaknesses:** Induced mechanical power uses a calibrated linear multiplier (`f_i * 7.8 * (...)`) rather than full momentum-theory induced velocity + profile drag; temperature/aging curves are simplified 1st-order models without empirical LiPo lookup tables.

---

## 7. Training System Assessment

- **Implemented:** Offline Academy (`AcademyData`, `SchoolData`, `SchoolEval`, `SchoolUI`, `VirtualInstructor`), JSON curriculum (`modules.json`, `theory.json`, `exercises.json`, `checklists.json`, `regulations.json`, `badges.json`), obstacle courses (`CourseManager` + `beginner/intermediate/expert.json`), automatic debriefing (`Analysis`), HTML/CSV/KML export, and `Database` with rolling `.backup.json`.
- **Weaknesses:** Training state, UI modals, and instructor fault injections are tightly coupled inside `main.gd` (lines `4000–5210`). No multi-student network sync or server-side exam proctoring/audit trail.

---

## 8. Python Integration Assessment (`rc_bridge/`)

- **Implemented:** Robust standalone Tkinter app (`rc_bridge.py`) reading Android `getevent` (`adb_reader.py`) + KeyCodeListener (`logcat_reader.py`), mapping sticks/wheels/buttons via `profiles.py` (with serial/model matching and `.bak.json` backups), sending `20 Hz+` UDP JSON packets to `127.0.0.1:5005` (`bridge_core.py`), and covered by `test_rc_bridge.py` (484 lines).
- **Weaknesses:** Only covers physical RC input; no FastAPI REST/WebSocket control plane, no Python-side telemetry ingestion, no automated process supervision/health endpoint between Godot and Python, and fragile `adb` subprocess dependency on Windows PATH.

---

## 9. Performance Assessment

- **Physics (`240 Hz`):** Lightweight per-step math (`FlightPhysics` + single `RigidBody3D` + Jolt), well within `4.16 ms` budget on desktop.
- **Rendering:** Procedural world (`world_builder.gd` + `world_instancing.gd`) uses `MultiMeshInstance3D` + quality presets (`low`/`med`/`ultra`) + optional `MotionBlurCompositor`. **Risk:** `main.gd` `_process` updates UI strings/labels every frame unconditionally instead of throttling HUD text formatting to `10–20 Hz`.
- **Streaming & Logging:** `RcStreamServer` offloads JPEG encoding to a worker `Thread` + `Semaphore` (verified ~`6.2 ms` per 720p frame in `run_tests.gd`). `flight_log` appends dictionaries at `5 Hz` in memory — long flights (>1 hour) allocate unbounded arrays in `main.gd`.
- **Blocking Operations:** Synchronous `FileAccess` JSON saves in `Database.save_db()` and HTML report exports run on the main thread.

---

## 10. Security and Reliability Assessment

- **Network Exposure:** `RcBridgeReceiver` (`127.0.0.1:5005`) and `RcStreamServer` (`127.0.0.1:8080`) bind strictly to localhost (`127.0.0.1`) — good default isolation. However, UDP packets on `5005` are unauthenticated JSON (`seq` checked, no HMAC/schema strictness), and HTTP `/cmd?...` on `8080` has no auth token (safe only while bound to loopback).
- **Data Persistence:** `Database` protects against JSON corruption via rolling `.backup.json`. However, `user://` JSON files are unencrypted/unsigned, allowing local tampering with pilot exam scores/certificates.
- **Error Handling:** Several `load()` calls and external tool invocations (`rcplus_xbox.exe`, `adb.exe`) log warnings or silently fall back without structured telemetry error codes.

---

## 11. Technical Debt Inventory

1. **`main.gd` Monolith (5,210 lines):** Single largest maintainability and regression risk.
2. **Hardcoded Scene & World Constants:** Occlusion bounds (`x < -20, z > 20, y < 14`), RTK base pos (`Vector2(-7.6, -4.8)`), GPS origin (`48.856613, 2.352222`), and mode envelopes duplicated between `DroneData.SPECS`, `PidProfile`, and `FlightPhysics.MODE_GAINS`.
3. **Class Cache vs. Headless CLI Fragility:** `--headless --script` tests fail if scripts reference new `class_name`s globally without `preload()` (observed with `BatteryConfig`, `NavHoldConfig`, `DroneData`).
4. **Uncommitted Working Tree Deletions:** `web_version/` and `START_WEB_LEGACY.bat` remain deleted in git working tree on `feature/parcours`.
5. **Temporary Test Artifact:** `tests/_tmp_spd_matrix.gd` present in `tests/`.

---

## 12. Dependency Map

```text
Main.tscn -> main.gd (God Object)
  ├── Autoloads: DroneData, I18n, AcademyData, Database, AudioFx
  ├── Physics:   FlightPhysics -> PidProfile, DronePhysicsConfig, NavHoldConfig, BatteryConfig, Sensors, DroneData
  ├── Damage:    DamageSystem -> FlightPhysics.motor_health
  ├── World:     WorldBuilder -> WorldZones, WorldExpansion, WorldPropsCatalog, WorldInstancing, WorldFx, WeatherSystem
  ├── UI/School: PilotHud, FlightScreenUI, DjiRcHud, SchoolUI, SchoolData, SchoolEval, VirtualInstructor, CourseManager, FlightPlan, Analysis
  └── I/O:       InputRC, RcBridgeReceiver (UDP 5005 <- rc_bridge.py), RcStreamServer (HTTP 8080)
```

---

## 13. Recommended Target Architecture

1. **Decouple `main.gd` into Focused Subsystems (Godot Scene Tree):**
   - `SimulationController` (owns `FlightPhysics`, `Sensors`, `DamageSystem`, deterministic `240 Hz` loop & replay ring-buffer).
   - `CameraRigController` (`fpv`, `chase`, `orbit`, gimbal quaternion slerp, lens/thermal shaders).
   - `HudPresenter` (subscribes to throttled `15 Hz` telemetry snapshots; zero physics logic).
   - `TrainingDirector` (owns `CourseManager`, `SchoolEval`, `VirtualInstructor`, exam/drill state machines).
   - `BridgeGateway` (owns `RcBridgeReceiver`, `RcStreamServer`, and future FastAPI WebSocket/REST client).
2. **Godot + Python + FastAPI Hybrid Platform:**
   - **Godot:** Real-time 240 Hz physics, rendering, sensor simulation, and local control loops.
   - **FastAPI Backend (`backend/`):** REST + WebSocket API for multi-student/instructor management, signed exam records (SQLite/PostgreSQL), telemetry ingestion, weather/scenario presets, and `rc_bridge` process orchestration.

---

## 14. File-by-File Refactoring Recommendations

| Recommendation | Priority | Complexity | Affected Files | Technical Justification | Dependencies | Expected Outcome |
|---|---|---|---|---|---|---|
| Extract `SimulationController` & `TelemetrySnapshot` from `main.gd` | **Critical** | High | `scripts/main.gd`, new `scripts/sim_controller.gd` | Removes physics/state coupling from UI monolith | None | Clean 240 Hz headless-testable sim core |
| Extract `HudPresenter` & `CameraRigController` | **High** | Medium | `scripts/main.gd`, `pilot_hud.gd`, `flight_screen_ui.gd` | Eliminates per-frame UI string allocations | `SimulationController` | Lower frame-time jitter, modular UI |
| Unify Mode Envelopes (`DroneData` vs `PidProfile` vs `MODE_GAINS`) | **High** | Low | `drone_data.gd`, `pid_profile.gd`, `flight_physics.gd` | Prevents silent divergence when tuning modes | None | Single source of truth per aircraft |
| Upgrade Wind to Dryden Turbulence + Raycast GPS Occlusion | **Medium** | Medium | `flight_physics.gd`, `sensors.gd`, `main.gd` | Replaces sinusoidal wind & hardcoded occlusion box | `SimulationController` | Realistic gust spectra & urban canyon GPS loss |
| Implement SO(3) / Quaternion Attitude Error in Level 2 | **Medium** | Medium | `flight_physics.gd` | Eliminates Euler singularities in `manual`/acro | `SimulationController` | Gimbal-lock-free attitude control |
| Add FastAPI Backend (`backend/`) & Auth/DB | **Medium** | High | new `backend/` (Python), `database.gd` | Enables instructor/student platform & signed exams | `SimulationController` | Multi-user training & persistent audit logs |
| Throttle `flight_log` with Ring Buffer / Async Flush | **Low** | Low | `main.gd`, `database.gd` | Prevents unbounded memory growth & I/O hitches | `SimulationController` | Safe >1h training sessions |

---

## 15. Missing Tests

Current automated coverage: `run_tests.gd` (122 checks), `test_nav_hold.gd` (50 checks), `test_battery_system.gd` (17 checks), `test_stability_controller.gd` (8 checks), `test_flight_dynamics.gd` (10 checks), `test_rc_bridge.py`.

**Missing Tests & Measurable Acceptance Criteria:**
1. **Motor & Propulsion Envelope Test:** Verify step response rise time (`63.2%` within `tau_motor_up ± 5 ms`), coast-down asymmetry, and power cap clamping across all 5 drones.
2. **Wind Disturbance & Gust Rejection Test:** Apply `10 m/s` crosswind in `pos_hold`; steady-state position error `< 0.6 m`, no divergence over `30 s`.
3. **Landing & Ground-Effect Bounce Test:** Descend at `-0.8 m/s` to ground; verify `ige_factor > 1.05` below `1.5 m`, smooth touchdown without Jolt bounce (`vy < 0.3 m/s` within `0.5 s`).
4. **Full 240 Hz Determinism Test:** Identical seed + identical stick script over `2,400` ticks (`10 s`) yields `< 1e-4 m` position delta across two runs.
5. **UDP / Bridge Packet Loss & Timeout Stress Test (Godot + Python E2E):** Drop 30% packets + kill bridge; verify `RcBridgeReceiver` enters failsafe within `0.55 s` with zero stuck sticks.
6. **Manual Acro / Large-Angle Attitude Test:** `90°` pitch/roll maneuvers in `manual` mode without NaN or Euler flip spikes.

---

## 16. Prioritized Development Roadmap

1. **Phase 1 (Critical — Stabilization & Decoupling):** Extract `SimulationController` and `HudPresenter` from `main.gd`; unify `MODE_GAINS`/`SPECS`/`PidProfile`; remove `tests/_tmp_*.gd` and resolve `web_version/` git state.
2. **Phase 2 (High — Physics & Sensor Fidelity):** Implement Dryden turbulence wind model, raycasted GPS/RTK occlusion, SO(3) quaternion Level-2 attitude error, and add the missing determinism/landing/wind tests.
3. **Phase 3 (Medium — FastAPI Hybrid Backend):** Build `backend/` (FastAPI + SQLite/Postgres) for student/instructor management, signed exam logs, telemetry WebSocket streaming, and `rc_bridge` integration.
4. **Phase 4 (Low — Performance & Packaging):** Throttle HUD updates to `15 Hz`, async DB/report export, and unified Godot + Python CI test runner.

# Modular Architecture Migration Report — Enterprise Drone Simulator

## 1. Architecture Overview

The simulator has been incrementally refactored to decouple core simulation orchestration, timekeeping, event broadcasting, telemetry recording, and training coordination from `main.gd`, while preserving 100% of existing public interfaces, scenes, and physics equations.

```text
Main.tscn -> main.gd (Scene, Camera, HUD, Input Wiring)
  ├── core/simulation_manager.gd (SimulationManager)
  │     ├── core/simulation_clock.gd (SimulationClock — 240 Hz tick/time)
  │     ├── core/event_bus.gd (SimEventBus — decoupled signals)
  │     ├── recorder/flight_recorder.gd (FlightRecorder — 5 Hz ring-buffer)
  │     ├── physics/flight_dynamics.gd -> motor_model.gd + aerodynamic_model.gd -> FlightPhysics
  │     ├── control/flight_controller.gd -> pid_controller.gd -> FlightPhysics
  │     ├── sensors/sensor_manager.gd -> Sensors
  │     └── damage_system.gd (DamageSystem)
  └── training/training_manager.gd (TrainingManager -> SchoolEval + Analysis)
```

## 2. Extracted Modules

| Module | Path | Responsibility |
|---|---|---|
| `SimulationClock` | `scripts/core/simulation_clock.gd` | Fixed-step `240 Hz` tick counter, elapsed sim time, pause & time-scale |
| `SimEventBus` | `scripts/core/event_bus.gd` | Signals for flight state/mode, battery/thermal alerts, sensor degradation, impacts, recording, training |
| `SimulationManager` | `scripts/core/simulation_manager.gd` | Owns clock, event bus, recorder, and binds physics/control/sensors/damage; provides `step()` & `snapshot()` |
| `FlightDynamics` | `scripts/physics/flight_dynamics.gd` | Facade coordinating `MotorModel`, `AerodynamicModel`, and `FlightPhysics.step_body()` |
| `MotorModel` | `scripts/physics/motor_model.gd` | Facade exposing motor $\omega$, RPM, thrust, electrical power, and temperatures |
| `AerodynamicModel` | `scripts/physics/aerodynamic_model.gd` | Facade exposing wind, IGE, VRS, air density, and icing |
| `FlightController` | `scripts/control/flight_controller.gd` | Facade exposing PosHold/AltHold states, effective mode, and `PidController` |
| `PidController` | `scripts/control/pid_controller.gd` | Facade exposing `PidProfile`, debug telemetry, and mixer saturation |
| `SensorManager` | `scripts/sensors/sensor_manager.gd` | Facade managing `Sensors` updates and GPS/Baro validity |
| `FlightRecorder` | `scripts/recorder/flight_recorder.gd` | Extracted 5 Hz bounded ring-buffer (`18,000` samples = 1h) and replay stepper |
| `TrainingManager` | `scripts/training/training_manager.gd` | Coordinator for drills, instructor freeze, `SchoolEval`, and `Analysis` debriefing |

## 3. Compatibility & Incremental Migration Notes

- No physics equations were altered.
- `main.gd` preserves `flight_phys`, `sensors`, `dmg_sys`, and `flight_log` (bound to `sim_mgr.recorder.samples`) so all existing UI, RC Bridge, weather, and test scripts remain 100% compatible.

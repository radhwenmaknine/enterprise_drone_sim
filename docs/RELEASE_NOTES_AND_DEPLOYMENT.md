# Release Candidate `1.0.0-rc1` — Installation, Deployment & Final Checklist

> **Disclaimer:** Enterprise Drone Simulator is a training and engineering simulation platform. It does **not** hold regulatory aviation certification or claim real-world flight safety validation.

## 1. Installation & Startup
- **Godot Client:** Open `godot_version/godot_project/project.godot` in Godot 4.3 (`Forward Plus`, Jolt 240 Hz) or run `START_SIMULATOR.bat`.
- **RC Bridge (optional):** Run `rc_bridge/START_RC_BRIDGE.bat` for DJI RC Plus ADB-to-UDP (`127.0.0.1:5005`).
- **Python FastAPI Backend:**
  ```bash
  cd backend
  docker compose up --build
  ```
- **Database Backup:** `python backend/scripts/backup_db.py` (supports PostgreSQL `pg_dump` and SQLite with 7-file rotation).

## 2. Reproducible Test Suite
- Godot headless tests: `test_simulation_clock`, `test_motor_model`, `test_6dof_dynamics`, `test_aerodynamics`, `test_sensor_suite`, `test_battery_model`, `test_training_engine`, `test_e2e_release`, `test_modular_architecture`, `test_nav_hold`, `test_stability_controller`, `run_tests`.
- Python tests: `pytest backend/tests/test_backend_api.py -v` and `rc_bridge/tests/test_rc_bridge.py`.
- CI/CD pipeline: `.github/workflows/ci.yml`.

## 3. Final Release Checklist
- [x] Versioned manifest (`godot_version/godot_project/data/release_manifest.json`)
- [x] Deterministic 240 Hz clock & modular architecture
- [x] 6-DOF dynamics, 4-motor propulsion, aerodynamics, sensors, Thevenin RC battery
- [x] Full-state FlightRecorder, replay timeline/speed/3D trajectory/charts/comparison
- [x] Reproducible Training & Evaluation Engine + HTML/JSON report export
- [x] FastAPI + PostgreSQL + Alembic + RBAC + WebSocket + UDP backend
- [x] Automated Godot + Python CI/CD workflow & DB backup script

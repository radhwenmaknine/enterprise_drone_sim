# Professional UAV Training Engine (`TrainingManager` + `EvaluationEngine`)

## 1. Progressive Levels (`data/training_curriculum.json`)
1. `beginner` (`BEG_HOVER_01`)
2. `intermediate` (`INT_TRANS_01`)
3. `advanced` (`ADV_COURSE_01`)
4. `degraded` (`DEG_ATTI_01`)
5. `professional` (`PRO_SAR_01`)

## 2. Reproducible Evaluation Architecture
`EvaluationEngine.evaluate_from_telemetry(...)` separates:
- **Technical Metrics:** `duration_s`, `max_alt_m`, `max_hspd_mps`, `avg_pos_err_m`, `min_batt_pct`, `max_tilt_deg`.
- **Training Objectives:** Scenario duration, altitude envelope, and precision targets.
- **Safety Criteria:** Critical violations (`CRASH`, `NFZ_BREACH`, `BATTERY_CRITICAL`, `EXCESSIVE_TILT`, `ALTITUDE_CEILING_BREACH`).
- **Instructor Assessment:** `instructor_id` and qualitative comments.

**Disclaimer:** Simulation training tool only — does **not** issue real aviation licenses or claim regulatory certification.

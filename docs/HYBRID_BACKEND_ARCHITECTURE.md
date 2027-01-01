# Hybrid Backend Architecture — Enterprise Drone Simulator

## 1. Overview
- **Physics Independence:** Godot's `240 Hz` Jolt physics runs locally; `BackendClient` (`scripts/net/backend_client.gd`) uses non-blocking `HTTPRequest` and fire-and-forget `PacketPeerUDP` (`127.0.0.1:5006`).
- **Backend Stack:** Python 3.12, FastAPI (`/api/v1`), Pydantic v2, SQLAlchemy 2.0, PostgreSQL 16 (with Alembic migrations `001_initial_schema.py`), WebSockets, and UDP telemetry ingestion (`UdpTelemetryIngestor`).

## 2. API v1 Contracts (`/api/v1`)
- `GET /health` — DB connectivity & version check.
- `POST /auth/register`, `POST /auth/login` — PBKDF2-SHA256 + HS256 JWT role-based auth (`student`, `instructor`, `admin`).
- `GET /students`, `GET /instructors` — Role-filtered user directory.
- `POST /scenarios`, `GET /scenarios` — Training scenario management (instructor/admin write).
- `POST /sessions`, `POST /sessions/{id}/complete` — Training session lifecycle.
- `POST /flights`, `GET /flights` — Flight summary history.
- `POST /telemetry`, `WS /ws/telemetry/{session_id}`, UDP `:5006` — Asynchronous telemetry ingestion & live WebSocket fan-out.
- `POST /evaluations`, `GET /reports/{session_id}` — Instructor evaluations & session reports.

## 3. Deployment
```bash
cd backend
docker compose up --build
```

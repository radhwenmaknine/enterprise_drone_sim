import os
import sys
import tempfile

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

# Configure SQLite temp DB & disable UDP socket bind before importing app
_tmp_db = os.path.join(tempfile.gettempdir(), "eds_integration_test.sqlite3")
if os.path.exists(_tmp_db):
    os.remove(_tmp_db)
os.environ["EDS_DATABASE_URL"] = f"sqlite:///{_tmp_db}"
os.environ["EDS_ENABLE_UDP"] = "0"

from fastapi.testclient import TestClient  # noqa: E402
from app.main import app  # noqa: E402


def test_full_training_workflow_and_rbac():
    with TestClient(app) as client:
        # 1. Health check
        r = client.get("/api/v1/health")
        assert r.status_code == 200
        assert r.json()["status"] == "ok"

        # 2. Register student & instructor
        assert client.post("/api/v1/auth/register", json={
            "email": "student1@eds.local", "full_name": "Student One", "password": "secret123", "role": "student"
        }).status_code == 201
        assert client.post("/api/v1/auth/register", json={
            "email": "inst1@eds.local", "full_name": "Instructor One", "password": "secret123", "role": "instructor"
        }).status_code == 201

        st_tok = client.post("/api/v1/auth/login", json={"email": "student1@eds.local", "password": "secret123"}).json()["access_token"]
        in_tok = client.post("/api/v1/auth/login", json={"email": "inst1@eds.local", "password": "secret123"}).json()["access_token"]
        st_hdr = {"Authorization": f"Bearer {st_tok}"}
        in_hdr = {"Authorization": f"Bearer {in_tok}"}

        # 3. RBAC check: student cannot create scenario or evaluation
        assert client.post("/api/v1/scenarios", json={"code": "WIND_01", "title": "Crosswind Hover"}, headers=st_hdr).status_code == 403

        # 4. Instructor creates scenario
        sc = client.post("/api/v1/scenarios", json={"code": "WIND_01", "title": "Crosswind Hover", "wind_mps": 6.0}, headers=in_hdr)
        assert sc.status_code == 201
        sc_id = sc.json()["id"]

        # 5. Start session, ingest telemetry, record flight, evaluate & generate report
        students = client.get("/api/v1/students", headers=in_hdr).json()
        assert len(students) == 1
        sess = client.post("/api/v1/sessions", json={"student_id": students[0]["id"], "scenario_id": sc_id}, headers=st_hdr)
        assert sess.status_code == 201
        sess_id = sess.json()["id"]

        tel = client.post("/api/v1/telemetry", json={
            "session_id": sess_id, "sim_time_s": 1.5, "pos_x": 0.2, "pos_y": 15.0, "pos_z": -0.1, "hspd_mps": 0.3, "batt_pct": 98.5
        }, headers=st_hdr)
        assert tel.status_code == 202

        flt = client.post("/api/v1/flights", json={
            "session_id": sess_id, "aircraft_id": "mavic3t", "duration_sec": 120.0, "max_alt_m": 25.0, "min_batt_pct": 82.0, "crashes_count": 0
        }, headers=st_hdr)
        assert flt.status_code == 201

        ev = client.post("/api/v1/evaluations", json={
            "session_id": sess_id, "score_pct": 94.0, "grade": "A", "passed": True, "notes": "Stable hover"
        }, headers=in_hdr)
        assert ev.status_code == 201

        assert client.post(f"/api/v1/sessions/{sess_id}/complete", headers=in_hdr).status_code == 200
        rep = client.get(f"/api/v1/reports/{sess_id}", headers=st_hdr)
        assert rep.status_code == 200
        body = rep.json()
        assert body["status"] == "completed" and body["flight_count"] == 1 and body["telemetry_samples"] == 1 and body["evaluations"][0]["grade"] == "A"

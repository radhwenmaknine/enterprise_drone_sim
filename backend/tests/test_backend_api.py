import os
import sys
import tempfile
import pytest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

_tmp_db = os.path.join(tempfile.gettempdir(), "eds_integration_test.sqlite3")
if os.path.exists(_tmp_db):
    os.remove(_tmp_db)
os.environ["EDS_DATABASE_URL"] = f"sqlite:///{_tmp_db}"
os.environ["EDS_ENABLE_UDP"] = "0"

from fastapi.testclient import TestClient  # noqa: E402
from app.auth import create_access_token, hash_password  # noqa: E402
from app.config import DEFAULT_DEV_JWT_SECRET, Settings  # noqa: E402
from app.database import Base, SessionLocal, engine  # noqa: E402
from app.main import app  # noqa: E402
from app.models import User  # noqa: E402


def _seed_user(email: str, full_name: str, password: str, role: str) -> int:
    Base.metadata.create_all(bind=engine)
    db = SessionLocal()
    try:
        u = User(email=email, full_name=full_name, role=role, password_hash=hash_password(password))
        db.add(u)
        db.commit()
        db.refresh(u)
        return u.id
    finally:
        db.close()


def test_production_jwt_secret_enforced():
    s_bad = Settings(environment="production", jwt_secret=DEFAULT_DEV_JWT_SECRET)
    with pytest.raises(RuntimeError):
        s_bad.validate_security()
    s_short = Settings(environment="production", jwt_secret="short-secret")
    with pytest.raises(RuntimeError):
        s_short.validate_security()
    s_ok = Settings(environment="production", jwt_secret="x" * 40)
    s_ok.validate_security()


def test_public_registration_blocks_privilege_escalation_and_admin_provisions():
    with TestClient(app) as client:
        # Public registration blocked for instructor/admin
        assert client.post("/api/v1/auth/register", json={
            "email": "esc_inst@eds.local", "full_name": "Attacker", "password": "secret123", "role": "instructor"
        }).status_code == 403
        assert client.post("/api/v1/auth/register", json={
            "email": "esc_adm@eds.local", "full_name": "Attacker", "password": "secret123", "role": "admin"
        }).status_code == 403

        # Student public registration succeeds
        r_stu = client.post("/api/v1/auth/register", json={
            "email": "student1@eds.local", "full_name": "Student One", "password": "secret123"
        })
        assert r_stu.status_code == 201
        assert r_stu.json()["role"] == "student"

        stu_tok = client.post("/api/v1/auth/login", json={"email": "student1@eds.local", "password": "secret123"}).json()["access_token"]
        # Student cannot call admin provisioning
        assert client.post("/api/v1/admin/users", json={
            "email": "inst_via_stu@eds.local", "full_name": "Bad", "password": "secret123", "role": "instructor"
        }, headers={"Authorization": f"Bearer {stu_tok}"}).status_code == 403

        # Seeded admin can provision instructor
        _seed_user("admin@eds.local", "Admin Root", "adminpass123", "admin")
        adm_tok = client.post("/api/v1/auth/login", json={"email": "admin@eds.local", "password": "adminpass123"}).json()["access_token"]
        r_inst = client.post("/api/v1/admin/users", json={
            "email": "inst1@eds.local", "full_name": "Instructor One", "password": "secret123", "role": "instructor"
        }, headers={"Authorization": f"Bearer {adm_tok}"})
        assert r_inst.status_code == 201
        assert r_inst.json()["role"] == "instructor"


def test_jwt_validation_ownership_and_websocket_auth():
    with TestClient(app) as client:
        # Create second student & second instructor
        client.post("/api/v1/auth/register", json={"email": "student2@eds.local", "full_name": "Student Two", "password": "secret123"})
        adm_tok = client.post("/api/v1/auth/login", json={"email": "admin@eds.local", "password": "adminpass123"}).json()["access_token"]
        client.post("/api/v1/admin/users", json={
            "email": "inst2@eds.local", "full_name": "Instructor Two", "password": "secret123", "role": "instructor"
        }, headers={"Authorization": f"Bearer {adm_tok}"})

        st1_tok = client.post("/api/v1/auth/login", json={"email": "student1@eds.local", "password": "secret123"}).json()["access_token"]
        st2_tok = client.post("/api/v1/auth/login", json={"email": "student2@eds.local", "password": "secret123"}).json()["access_token"]
        in1_tok = client.post("/api/v1/auth/login", json={"email": "inst1@eds.local", "password": "secret123"}).json()["access_token"]
        in2_tok = client.post("/api/v1/auth/login", json={"email": "inst2@eds.local", "password": "secret123"}).json()["access_token"]

        st1_hdr = {"Authorization": f"Bearer {st1_tok}"}
        st2_hdr = {"Authorization": f"Bearer {st2_tok}"}
        in1_hdr = {"Authorization": f"Bearer {in1_tok}"}
        in2_hdr = {"Authorization": f"Bearer {in2_tok}"}

        # Expired & invalid tokens rejected
        expired_tok = create_access_token(1, "student", ttl_sec=-10)
        assert client.get("/api/v1/scenarios", headers={"Authorization": f"Bearer {expired_tok}"}).status_code == 401
        assert client.get("/api/v1/scenarios", headers={"Authorization": "Bearer invalid.jwt.token"}).status_code == 401

        # Instructor 1 creates scenario; Student 1 creates session assigned to Instructor 1
        sc = client.post("/api/v1/scenarios", json={"code": "WIND_01", "title": "Crosswind Hover", "wind_mps": 6.0}, headers=in1_hdr)
        assert sc.status_code == 201
        students = client.get("/api/v1/students", headers=in1_hdr).json()
        instructors = client.get("/api/v1/instructors", headers=in1_hdr).json()
        st1_id = [s["id"] for s in students if s["email"] == "student1@eds.local"][0]
        in1_id = [i["id"] for i in instructors if i["email"] == "inst1@eds.local"][0]

        # Student 2 cannot create a session for Student 1
        assert client.post("/api/v1/sessions", json={"student_id": st1_id, "instructor_id": in1_id}, headers=st2_hdr).status_code == 403

        sess = client.post("/api/v1/sessions", json={"student_id": st1_id, "instructor_id": in1_id, "scenario_id": sc.json()["id"]}, headers=st1_hdr)
        assert sess.status_code == 201
        sess_id = sess.json()["id"]

        # Student 2 & unauthorized Instructor 2 blocked from Student 1's session, flights, telemetry, completion, evaluation & report
        assert client.get(f"/api/v1/reports/{sess_id}", headers=st2_hdr).status_code == 403
        assert client.get(f"/api/v1/reports/{sess_id}", headers=in2_hdr).status_code == 403
        assert client.post(f"/api/v1/sessions/{sess_id}/complete", headers=st2_hdr).status_code == 403
        assert client.post("/api/v1/evaluations", json={"session_id": sess_id, "score_pct": 50.0, "grade": "F", "passed": False}, headers=in2_hdr).status_code == 403

        # WebSocket rejects unauthenticated and Student 2, accepts Student 1
        with pytest.raises(Exception):
            with client.websocket_connect(f"/api/v1/ws/telemetry/{sess_id}"):
                pass
        with pytest.raises(Exception):
            with client.websocket_connect(f"/api/v1/ws/telemetry/{sess_id}?token={st2_tok}"):
                pass
        with client.websocket_connect(f"/api/v1/ws/telemetry/{sess_id}?token={st1_tok}"):
            pass

        # Authorized workflow succeeds
        assert client.post("/api/v1/telemetry", json={"session_id": sess_id, "sim_time_s": 1.5, "pos_x": 0.2, "pos_y": 15.0, "pos_z": -0.1}, headers=st1_hdr).status_code == 202
        assert client.post("/api/v1/flights", json={"session_id": sess_id, "aircraft_id": "mavic3t", "duration_sec": 120.0, "max_alt_m": 25.0, "min_batt_pct": 82.0}, headers=st1_hdr).status_code == 201
        assert client.post("/api/v1/evaluations", json={"session_id": sess_id, "score_pct": 94.0, "grade": "A", "passed": True, "notes": "Good"}, headers=in1_hdr).status_code == 201
        assert client.post(f"/api/v1/sessions/{sess_id}/complete", headers=in1_hdr).status_code == 200
        rep = client.get(f"/api/v1/reports/{sess_id}", headers=st1_hdr)
        assert rep.status_code == 200 and rep.json()["evaluations"][0]["grade"] == "A"

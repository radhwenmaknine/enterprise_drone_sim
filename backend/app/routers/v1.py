from datetime import datetime, timezone
from typing import Dict, List

from fastapi import APIRouter, Depends, HTTPException, WebSocket, WebSocketDisconnect, status
from sqlalchemy import text
from sqlalchemy.orm import Session

from ..auth import create_access_token, get_current_user, hash_password, require_roles, verify_password
from ..database import get_db
from ..models import Evaluation, FlightRecord, Scenario, TelemetrySample, TrainingSession, User
from ..schemas import (
    EvaluationCreate,
    EvaluationOut,
    FlightCreate,
    FlightOut,
    LoginRequest,
    ScenarioCreate,
    ScenarioOut,
    SessionCreate,
    SessionOut,
    TelemetryIn,
    TokenOut,
    UserCreate,
    UserOut,
)

router = APIRouter(prefix="/api/v1")
_ws_clients: Dict[int, List[WebSocket]] = {}


@router.get("/health")
def health_check(db: Session = Depends(get_db)):
    db.execute(text("SELECT 1"))
    return {"status": "ok", "database": "connected", "version": "1.0.0"}


@router.post("/auth/register", response_model=UserOut, status_code=status.HTTP_201_CREATED)
def register_user(payload: UserCreate, db: Session = Depends(get_db)):
    if db.query(User).filter(User.email == payload.email).first():
        raise HTTPException(status_code=409, detail="Email already registered")
    user = User(
        email=payload.email,
        full_name=payload.full_name,
        role=payload.role,
        password_hash=hash_password(payload.password),
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


@router.post("/auth/login", response_model=TokenOut)
def login(payload: LoginRequest, db: Session = Depends(get_db)):
    user = db.query(User).filter(User.email == payload.email, User.is_active == True).first()
    if user is None or not verify_password(payload.password, user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid credentials")
    return TokenOut(access_token=create_access_token(user.id, user.role), role=user.role)


@router.get("/students", response_model=List[UserOut])
def list_students(db: Session = Depends(get_db), _u: User = Depends(require_roles(["instructor", "admin"]))):
    return db.query(User).filter(User.role == "student").all()


@router.get("/instructors", response_model=List[UserOut])
def list_instructors(db: Session = Depends(get_db), _u: User = Depends(get_current_user)):
    return db.query(User).filter(User.role == "instructor").all()


@router.post("/scenarios", response_model=ScenarioOut, status_code=status.HTTP_201_CREATED)
def create_scenario(payload: ScenarioCreate, db: Session = Depends(get_db), user: User = Depends(require_roles(["instructor", "admin"]))):
    if db.query(Scenario).filter(Scenario.code == payload.code).first():
        raise HTTPException(status_code=409, detail="Scenario code exists")
    sc = Scenario(**payload.model_dump(), created_by_id=user.id)
    db.add(sc)
    db.commit()
    db.refresh(sc)
    return sc


@router.get("/scenarios", response_model=List[ScenarioOut])
def list_scenarios(db: Session = Depends(get_db), _u: User = Depends(get_current_user)):
    return db.query(Scenario).all()


@router.post("/sessions", response_model=SessionOut, status_code=status.HTTP_201_CREATED)
def create_session(payload: SessionCreate, db: Session = Depends(get_db), _u: User = Depends(get_current_user)):
    sess = TrainingSession(**payload.model_dump())
    db.add(sess)
    db.commit()
    db.refresh(sess)
    return sess


@router.post("/sessions/{session_id}/complete", response_model=SessionOut)
def complete_session(session_id: int, db: Session = Depends(get_db), _u: User = Depends(get_current_user)):
    sess = db.query(TrainingSession).filter(TrainingSession.id == session_id).first()
    if sess is None:
        raise HTTPException(status_code=404, detail="Session not found")
    sess.status = "completed"
    sess.ended_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(sess)
    return sess


@router.post("/flights", response_model=FlightOut, status_code=status.HTTP_201_CREATED)
def record_flight(payload: FlightCreate, db: Session = Depends(get_db), _u: User = Depends(get_current_user)):
    rec = FlightRecord(**payload.model_dump())
    db.add(rec)
    db.commit()
    db.refresh(rec)
    return rec


@router.get("/flights", response_model=List[FlightOut])
def list_flights(session_id: int = 0, db: Session = Depends(get_db), _u: User = Depends(get_current_user)):
    q = db.query(FlightRecord)
    if session_id > 0:
        q = q.filter(FlightRecord.session_id == session_id)
    return q.all()


@router.post("/telemetry", status_code=status.HTTP_202_ACCEPTED)
async def ingest_telemetry(payload: TelemetryIn, db: Session = Depends(get_db), _u: User = Depends(get_current_user)):
    row = TelemetrySample(**payload.model_dump())
    db.add(row)
    db.commit()
    for ws in list(_ws_clients.get(payload.session_id, [])):
        try:
            await ws.send_json(payload.model_dump())
        except Exception:
            pass
    return {"accepted": True}


@router.post("/evaluations", response_model=EvaluationOut, status_code=status.HTTP_201_CREATED)
def create_evaluation(payload: EvaluationCreate, db: Session = Depends(get_db), user: User = Depends(require_roles(["instructor", "admin"]))):
    ev = Evaluation(**payload.model_dump(), evaluator_id=user.id)
    db.add(ev)
    db.commit()
    db.refresh(ev)
    return ev


@router.get("/reports/{session_id}")
def generate_session_report(session_id: int, db: Session = Depends(get_db), _u: User = Depends(get_current_user)):
    sess = db.query(TrainingSession).filter(TrainingSession.id == session_id).first()
    if sess is None:
        raise HTTPException(status_code=404, detail="Session not found")
    flights = db.query(FlightRecord).filter(FlightRecord.session_id == session_id).all()
    evals = db.query(Evaluation).filter(Evaluation.session_id == session_id).all()
    telem_count = db.query(TelemetrySample).filter(TelemetrySample.session_id == session_id).count()
    return {
        "session_id": session_id,
        "status": sess.status,
        "student_id": sess.student_id,
        "flight_count": len(flights),
        "telemetry_samples": telem_count,
        "evaluations": [{"score_pct": e.score_pct, "grade": e.grade, "passed": e.passed} for e in evals],
    }


@router.websocket("/ws/telemetry/{session_id}")
async def ws_telemetry(websocket: WebSocket, session_id: int):
    await websocket.accept()
    _ws_clients.setdefault(session_id, []).append(websocket)
    try:
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        if session_id in _ws_clients and websocket in _ws_clients[session_id]:
            _ws_clients[session_id].remove(websocket)

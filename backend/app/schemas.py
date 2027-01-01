from datetime import datetime
from typing import Literal, Optional
from pydantic import BaseModel, Field


class UserCreate(BaseModel):
    email: str = Field(min_length=5, max_length=255)
    full_name: str = Field(min_length=2, max_length=255)
    password: str = Field(min_length=6, max_length=128)
    role: Literal["student", "instructor", "admin"] = "student"


class UserOut(BaseModel):
    id: int
    email: str
    full_name: str
    role: str
    is_active: bool
    model_config = {"from_attributes": True}


class LoginRequest(BaseModel):
    email: str
    password: str


class TokenOut(BaseModel):
    access_token: str
    token_type: str = "bearer"
    role: str


class ScenarioCreate(BaseModel):
    code: str = Field(min_length=2, max_length=64)
    title: str = Field(min_length=2, max_length=255)
    aircraft_id: str = "mavic3t"
    weather_preset: str = "day"
    wind_mps: float = Field(default=2.5, ge=0.0, le=30.0)
    description: str = ""


class ScenarioOut(ScenarioCreate):
    id: int
    model_config = {"from_attributes": True}


class SessionCreate(BaseModel):
    student_id: int
    instructor_id: Optional[int] = None
    scenario_id: Optional[int] = None


class SessionOut(BaseModel):
    id: int
    student_id: int
    instructor_id: Optional[int]
    scenario_id: Optional[int]
    status: str
    started_at: datetime
    model_config = {"from_attributes": True}


class FlightCreate(BaseModel):
    session_id: int
    aircraft_id: str = "mavic3t"
    duration_sec: float = Field(ge=0.0)
    max_alt_m: float = Field(ge=0.0)
    min_batt_pct: float = Field(ge=0.0, le=100.0)
    crashes_count: int = Field(default=0, ge=0)


class FlightOut(FlightCreate):
    id: int
    model_config = {"from_attributes": True}


class TelemetryIn(BaseModel):
    session_id: int
    sim_time_s: float = Field(ge=0.0)
    pos_x: float
    pos_y: float
    pos_z: float
    hspd_mps: float = Field(default=0.0, ge=0.0)
    batt_pct: float = Field(default=100.0, ge=0.0, le=100.0)
    voltage_v: float = Field(default=17.4, ge=0.0)
    flight_mode: str = "normal"


class EvaluationCreate(BaseModel):
    session_id: int
    score_pct: float = Field(ge=0.0, le=100.0)
    grade: str = Field(min_length=1, max_length=8)
    passed: bool
    notes: str = ""


class EvaluationOut(EvaluationCreate):
    id: int
    evaluator_id: Optional[int]
    model_config = {"from_attributes": True}

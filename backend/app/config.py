import json
import logging
import os
from dataclasses import dataclass

DEFAULT_DEV_JWT_SECRET = "dev-change-in-production-secret-key"


@dataclass
class Settings:
    app_name: str = "Enterprise Drone Simulator Backend"
    api_v1_prefix: str = "/api/v1"
    environment: str = os.getenv("EDS_ENV", "development")
    database_url: str = os.getenv(
        "EDS_DATABASE_URL",
        "postgresql+psycopg://eds_user:eds_pass@localhost:5432/enterprise_drone_sim",
    )
    jwt_secret: str = os.getenv("EDS_JWT_SECRET", DEFAULT_DEV_JWT_SECRET)
    token_ttl_sec: int = int(os.getenv("EDS_TOKEN_TTL_SEC", "43200"))
    udp_host: str = os.getenv("EDS_UDP_HOST", "127.0.0.1")
    udp_port: int = int(os.getenv("EDS_UDP_PORT", "5006"))
    enable_udp: bool = os.getenv("EDS_ENABLE_UDP", "1") == "1"

    def validate_security(self) -> None:
        if self.environment.lower() in ("production", "prod"):
            if self.jwt_secret == DEFAULT_DEV_JWT_SECRET or len(self.jwt_secret) < 32:
                raise RuntimeError("EDS_JWT_SECRET must be set to a >=32-char random secret in production")


class JsonFormatter(logging.Formatter):
    def format(self, record: logging.LogRecord) -> str:
        payload = {
            "ts": self.formatTime(record, "%Y-%m-%dT%H:%M:%S"),
            "level": record.levelname,
            "logger": record.name,
            "msg": record.getMessage(),
        }
        return json.dumps(payload)


def configure_logging() -> logging.Logger:
    logger = logging.getLogger("eds_backend")
    if not logger.handlers:
        handler = logging.StreamHandler()
        handler.setFormatter(JsonFormatter())
        logger.addHandler(handler)
        logger.setLevel(logging.INFO)
    return logger


settings = Settings()
settings.validate_security()
logger = configure_logging()

from contextlib import asynccontextmanager
from fastapi import FastAPI

from .config import logger, settings
from .database import Base, engine
from .routers.v1 import router as v1_router
from .udp_ingest import UdpTelemetryIngestor

udp_ingestor = UdpTelemetryIngestor()


@asynccontextmanager
async def lifespan(app: FastAPI):
    Base.metadata.create_all(bind=engine)
    if settings.enable_udp:
        udp_ingestor.start()
    logger.info("FastAPI backend started")
    yield
    if settings.enable_udp:
        udp_ingestor.stop()
    logger.info("FastAPI backend stopped")


app = FastAPI(title=settings.app_name, version="1.0.0", lifespan=lifespan)
app.include_router(v1_router)

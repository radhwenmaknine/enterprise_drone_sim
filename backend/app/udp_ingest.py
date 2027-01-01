import json
import socket
import threading
from typing import Optional

from .config import logger, settings
from .database import SessionLocal
from .models import TelemetrySample


class UdpTelemetryIngestor:
    """Non-blocking background UDP JSON telemetry receiver (127.0.0.1:5006)."""

    def __init__(self, host: str = settings.udp_host, port: int = settings.udp_port):
        self.host = host
        self.port = port
        self._sock: Optional[socket.socket] = None
        self._stop_evt = threading.Event()
        self._thread: Optional[threading.Thread] = None
        self.packets_rx = 0

    def start(self) -> None:
        if self._thread is not None:
            return
        self._stop_evt.clear()
        self._sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self._sock.bind((self.host, self.port))
        self._sock.settimeout(0.25)
        self._thread = threading.Thread(target=self._run, daemon=True)
        self._thread.start()
        logger.info(f"UDP telemetry ingestor listening on {self.host}:{self.port}")

    def stop(self) -> None:
        self._stop_evt.set()
        if self._thread is not None:
            self._thread.join(timeout=1.5)
            self._thread = None
        if self._sock is not None:
            self._sock.close()
            self._sock = None

    def _run(self) -> None:
        while not self._stop_evt.is_set() and self._sock is not None:
            try:
                data, _ = self._sock.recvfrom(4096)
                pkt = json.loads(data.decode("utf-8"))
                if not isinstance(pkt, dict) or "session_id" not in pkt:
                    continue
                self.packets_rx += 1
                db = SessionLocal()
                try:
                    db.add(TelemetrySample(
                        session_id=int(pkt["session_id"]),
                        sim_time_s=float(pkt.get("sim_time_s", 0.0)),
                        pos_x=float(pkt.get("pos_x", 0.0)),
                        pos_y=float(pkt.get("pos_y", 0.0)),
                        pos_z=float(pkt.get("pos_z", 0.0)),
                        hspd_mps=float(pkt.get("hspd_mps", 0.0)),
                        batt_pct=float(pkt.get("batt_pct", 100.0)),
                        voltage_v=float(pkt.get("voltage_v", 17.4)),
                        flight_mode=str(pkt.get("flight_mode", "normal")),
                    ))
                    db.commit()
                finally:
                    db.close()
            except socket.timeout:
                continue
            except Exception as exc:
                logger.warning(f"UDP packet ignored: {exc}")

"""ADB logcat reader for DJI RC Plus KeyCodeListener buttons (without modifying getevent)."""
import os
import re
import subprocess
import threading
import time
from typing import Callable, Optional

from adb_reader import resolve_adb

_CREATE_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0) if os.name == "nt" else 0

_ACTION_RE = re.compile(r"send key action\s*>>\s*dpad-service\.keys\.(ACTION_KEY_[A-Z0-9_]+)")
_TIME_RE = re.compile(r"^(\d{2}-\d{2}\s+\d{2}:\d{2}:\d{2}\.\d{3})")

DEFAULT_LOGCAT_MAP = {
    "ACTION_KEY_GOHOME": "rth",
    "ACTION_KEY_PAUSE": "pause",
    "ACTION_KEY_C1": "c1",
    "ACTION_KEY_C2": "c2",
    "ACTION_KEY_FOCUS": "photo",
    "ACTION_KEY_RECORD": "rec",
    "ACTION_KEY_C3": "c3",
    "ACTION_KEY_FN": "fn",
}


def parse_logcat_line(line: str) -> dict:
    """Parses one line from `adb logcat -T 1 -v time KeyCodeListener:D *:S`.
    Only triggers an action on `send key action >> dpad-service.keys.ACTION_KEY_xxx`.
    Also flags `button >> true` lines for diagnostic verification.
    """
    s = line.strip()
    m_time = _TIME_RE.match(s)
    log_time = m_time.group(1) if m_time else ""
    m_act = _ACTION_RE.search(s)
    action_code = m_act.group(1) if m_act else ""
    is_button_true = ("button >> true" in s.lower())
    return {
        "raw": s,
        "log_time": log_time,
        "action_code": action_code,
        "is_button_true": is_button_true,
    }


class AdbLogcatReader:
    """Runs `adb logcat -T 1 -v time KeyCodeListener:D *:S` and restarts automatically on reconnect."""

    def __init__(self, adb_path: Optional[str] = None, debounce_ms: float = 180.0):
        self.adb = adb_path or resolve_adb()
        self.debounce_sec = debounce_ms / 1000.0
        self._proc: Optional[subprocess.Popen] = None
        self._thread: Optional[threading.Thread] = None
        self._stop = False
        self._serial = ""
        self._connected = False
        self._wake_evt = threading.Event()
        self._last_trigger_ts: dict[str, float] = {}

    def set_device(self, connected: bool, serial: str = "") -> None:
        self._connected = connected
        self._serial = serial
        if not connected:
            self._terminate_proc()
        self._wake_evt.set()

    def start(self, on_action: Callable[[str, dict], None], on_diag: Optional[Callable[[dict], None]] = None) -> None:
        self._stop = False
        self._thread = threading.Thread(target=self._run_loop, args=(on_action, on_diag), daemon=True)
        self._thread.start()

    def stop(self) -> None:
        self._stop = True
        self._wake_evt.set()
        self._terminate_proc()

    def _terminate_proc(self) -> None:
        if self._proc is not None:
            try:
                self._proc.terminate()
            except Exception:
                pass
            self._proc = None

    def should_accept_action(self, action_code: str, now: Optional[float] = None) -> bool:
        """Anti-rebond (debounce) per ACTION_KEY_xxx."""
        t = now if now is not None else time.monotonic()
        last = self._last_trigger_ts.get(action_code, -999.0)
        if (t - last) < self.debounce_sec:
            return False
        self._last_trigger_ts[action_code] = t
        return True

    def _run_loop(self, on_action: Callable[[str, dict], None], on_diag: Optional[Callable[[dict], None]]) -> None:
        while not self._stop:
            if not self._connected:
                self._wake_evt.wait(1.0)
                self._wake_evt.clear()
                continue

            cmd = [self.adb]
            if self._serial:
                cmd += ["-s", self._serial]
            cmd += ["logcat", "-T", "1", "-v", "time", "KeyCodeListener:D", "*:S"]
            try:
                self._proc = subprocess.Popen(
                    cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                    text=True, errors="replace", bufsize=1,
                    creationflags=_CREATE_NO_WINDOW
                )
                assert self._proc.stdout is not None
                for line in self._proc.stdout:
                    if self._stop or not self._connected:
                        break
                    parsed = parse_logcat_line(line)
                    if not parsed["raw"]:
                        continue
                    if on_diag is not None:
                        on_diag(parsed)
                    code = parsed["action_code"]
                    if code and self.should_accept_action(code):
                        on_action(code, parsed)
            except Exception:
                pass
            finally:
                self._terminate_proc()
                if not self._stop and self._connected:
                    time.sleep(1.0)

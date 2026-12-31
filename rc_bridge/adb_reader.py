"""ADB discovery and multi-device getevent reader for DJI RC Plus (joystick + gpio-keys)."""
import os
import re
import shutil
import subprocess
import threading
from dataclasses import dataclass, field
from typing import Callable, Optional

_CREATE_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0) if os.name == "nt" else 0

JOYSTICK_KEYWORDS = ("dji embedded joystick", "dji", "joystick", "gamepad")
GPIO_KEYWORDS = ("gpio-keys", "gpio_keys", "gpio")


def resolve_adb() -> str:
    here = os.path.dirname(os.path.abspath(__file__))
    local_adb = os.path.join(here, "platform-tools", "adb.exe" if os.name == "nt" else "adb")
    if os.path.isfile(local_adb):
        return local_adb
    sibling_adb = os.path.abspath(os.path.join(here, "..", "godot_version", "godot_project", "tools", "platform-tools", "adb.exe" if os.name == "nt" else "adb"))
    if os.path.isfile(sibling_adb):
        return sibling_adb
    return shutil.which("adb") or (r"C:\platform-tools\adb.exe" if os.name == "nt" else "adb")


def signed_hex32(hexa: str) -> int:
    val = int(hexa, 16)
    return val - 0x100000000 if (val & 0x80000000) else val


@dataclass
class InputDeviceInfo:
    path: str
    name: str
    source_kind: str  # "joystick" | "gpio-keys"
    abs_ranges: dict[str, tuple[int, int]] = field(default_factory=dict)


def parse_adb_devices(output: str) -> list[dict]:
    devices = []
    for line in output.splitlines()[1:]:
        line = line.strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) < 2:
            continue
        serial, state = parts[0], parts[1]
        model = ""
        for p in parts[2:]:
            if p.startswith("model:"):
                model = p.split(":", 1)[1]
        devices.append({"serial": serial, "state": state, "model": model})
    return devices


def parse_getevent_lp(output: str, include_all: bool = False) -> dict[str, InputDeviceInfo]:
    """Parses `adb shell getevent -lp` to locate input devices + ABS ranges."""
    found: dict[str, InputDeviceInfo] = {}
    cur_path = ""
    cur_name = ""
    cur_ranges: dict[str, tuple[int, int]] = {}
    cur_has_events = False

    def _flush():
        if not cur_path:
            return
        nl = cur_name.lower()
        kind = ""
        if "dji embedded joystick" in nl or any(k in nl for k in JOYSTICK_KEYWORDS):
            kind = "joystick"
        elif any(k in nl for k in GPIO_KEYWORDS):
            kind = "gpio-keys"
        elif include_all and cur_has_events:
            kind = "joystick" if cur_ranges else "gpio-keys"
        if kind:
            found[cur_path] = InputDeviceInfo(
                path=cur_path,
                name=cur_name,
                source_kind=kind,
                abs_ranges=dict(cur_ranges),
            )

    for line in output.splitlines():
        m_dev = re.search(r"add device \d+:\s*(/dev/input/event\d+)", line)
        if m_dev:
            _flush()
            cur_path = m_dev.group(1)
            cur_name = ""
            cur_ranges = {}
            cur_has_events = False
            continue
        m_name = re.search(r'name:\s*"([^"]+)"', line)
        if m_name:
            cur_name = m_name.group(1)
            continue
        if "ABS (" in line or "KEY (" in line:
            cur_has_events = True
        m_abs = re.search(r"(ABS_[A-Z0-9_]+)\s*:.*?\bmin\s+(-?\d+),\s*max\s+(-?\d+)", line)
        if m_abs:
            cur_ranges[m_abs.group(1)] = (int(m_abs.group(2)), int(m_abs.group(3)))
            cur_has_events = True
    _flush()
    return found


def parse_getevent_line(line: str, device_map: dict[str, InputDeviceInfo], default_device: str = "") -> Optional[dict]:
    """Parses one line of `adb shell getevent -l`.
    Supports both multi-device (`/dev/input/event4: EV_KEY KEY_A DOWN`) and single-device (`EV_ABS ABS_X 00001000`).
    """
    s = line.strip()
    if not s:
        return None
    dev_path = default_device
    if s.startswith("/dev/input/event"):
        colon_idx = s.find(":")
        if colon_idx < 0:
            return None
        dev_path = s[:colon_idx].strip()
        s = s[colon_idx + 1:].strip()

    if device_map and dev_path not in device_map:
        return None

    parts = s.split()
    if len(parts) < 3:
        return None
    ev_type, ev_code, ev_val = parts[-3], parts[-2], parts[-1]
    if not ev_type.startswith("EV_"):
        return None

    info = device_map.get(dev_path)
    source = info.source_kind if info else "joystick"
    parsed_val = ev_val
    if ev_type == "EV_ABS":
        try:
            parsed_val = signed_hex32(ev_val)
        except ValueError:
            return None

    return {
        "device": dev_path,
        "source": source,
        "type": ev_type,
        "code": ev_code,
        "value": parsed_val,
    }


class AdbEventReader:
    """Background reader that monitors ADB connection and streams getevent -l for joystick + gpio-keys."""

    def __init__(self, adb_path: Optional[str] = None):
        self.adb = adb_path or resolve_adb()
        self._proc: Optional[subprocess.Popen] = None
        self._thread: Optional[threading.Thread] = None
        self._stop = False
        self.device_map: dict[str, InputDeviceInfo] = {}
        self.serial = ""
        self.model = ""
        self.status = "disconnected"  # disconnected | unauthorized | connected | error
        self.last_error = ""
        self.read_all_devices = False

    def set_read_all_devices(self, enabled: bool) -> None:
        self.read_all_devices = enabled
        if self._proc is not None:
            try:
                self._proc.terminate()
            except Exception:
                pass

    def probe_device(self) -> tuple[str, str, str]:
        """Returns (status, serial, model)."""
        try:
            res = subprocess.run(
                [self.adb, "devices", "-l"],
                capture_output=True, text=True, errors="replace",
                timeout=5, creationflags=_CREATE_NO_WINDOW
            )
        except Exception as exc:
            self.status = "error"
            self.last_error = str(exc)
            return "error", "", ""
        devs = parse_adb_devices(res.stdout)
        for d in devs:
            if d["state"] == "device":
                return "device", d["serial"], d["model"]
        for d in devs:
            if d["state"] == "unauthorized":
                return "unauthorized", d["serial"], d["model"]
        return "disconnected", "", ""

    def discover_input_devices(self, serial: str = "", include_all: Optional[bool] = None) -> dict[str, InputDeviceInfo]:
        cmd = [self.adb]
        if serial:
            cmd += ["-s", serial]
        cmd += ["shell", "getevent", "-lp"]
        res = subprocess.run(
            cmd, capture_output=True, text=True, errors="replace",
            timeout=5, creationflags=_CREATE_NO_WINDOW
        )
        use_all = self.read_all_devices if include_all is None else include_all
        return parse_getevent_lp(res.stdout, include_all=use_all)

    def start(self, on_event: Callable[[dict], None], on_status: Callable[[str, str, str], None]) -> None:
        self._stop = False
        self._thread = threading.Thread(target=self._run_loop, args=(on_event, on_status), daemon=True)
        self._thread.start()

    def stop(self) -> None:
        self._stop = True
        if self._proc is not None:
            try:
                self._proc.terminate()
            except Exception:
                pass
            self._proc = None

    def _run_loop(self, on_event: Callable[[dict], None], on_status: Callable[[str, str, str], None]) -> None:
        while not self._stop:
            st, serial, model = self.probe_device()
            if st != "device":
                if st != self.status:
                    self.status = st
                    self.serial = serial
                    self.model = model
                    on_status(st, serial, model)
                threading.Event().wait(1.5)
                continue

            self.serial = serial
            self.model = model
            self.device_map = self.discover_input_devices(serial)
            if not self.device_map:
                self.status = "error"
                self.last_error = "Aucun périphérique DJI joystick / gpio-keys détecté"
                on_status("error", serial, model)
                threading.Event().wait(2.0)
                continue

            self.status = "connected"
            on_status("connected", serial, model)

            cmd = [self.adb]
            if serial:
                cmd += ["-s", serial]
            cmd += ["shell", "-t", "-t", "getevent", "-l"]
            try:
                self._proc = subprocess.Popen(
                    cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                    text=True, errors="replace", bufsize=1,
                    creationflags=_CREATE_NO_WINDOW
                )
                assert self._proc.stdout is not None
                for line in self._proc.stdout:
                    if self._stop:
                        break
                    ev = parse_getevent_line(line, self.device_map)
                    if ev is not None:
                        on_event(ev)
            except Exception as exc:
                self.last_error = str(exc)
            finally:
                if self._proc is not None:
                    try:
                        self._proc.terminate()
                    except Exception:
                        pass
                    self._proc = None
                if not self._stop:
                    self.status = "disconnected"
                    on_status("disconnected", serial, model)
                    threading.Event().wait(1.0)

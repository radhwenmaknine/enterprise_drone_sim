"""Core RC Bridge engine: full-resolution axis mapping (no curves), UDP JSON sender, optional ViGEm Xbox 360."""
import json
import socket
import threading
import time
from typing import Optional

try:
    import vgamepad as vg
except ImportError:
    vg = None

from logcat_reader import DEFAULT_LOGCAT_MAP


def normalize_full_res(raw: int, min_val: int = -32768, max_val: int = 32767, invert: bool = False) -> float:
    """Linearly maps raw integer to [-1.0, 1.0] at full resolution with NO deadzone and NO curve."""
    if max_val <= min_val:
        return 0.0
    center = 0.5 * (min_val + max_val)
    half_span = 0.5 * (max_val - min_val)
    # For standard signed 16-bit [-32768, 32767], center near 0 gives exact linear scale
    if min_val == -32768 and max_val == 32767:
        val = raw / 32767.0 if raw >= 0 else raw / 32768.0
    else:
        val = (raw - center) / half_span
    if invert:
        val = -val
    return max(-1.0, min(1.0, val))


def _to_xbox_int16(norm: float) -> int:
    return max(-32768, min(32767, int(round(norm * 32767.0))))


class RcBridgeCore:
    """Processes input events, updates state, sends UDP JSON to 127.0.0.1:5005, and optionally drives VX360Gamepad."""

    def __init__(self, udp_host: str = "127.0.0.1", udp_port: int = 5005):
        self.udp_host = udp_host
        self.udp_port = udp_port
        self._sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self._lock = threading.Lock()

        self.profile: dict = {}
        self.profile_path: str = ""
        self.connected: bool = False
        self.serial: str = ""
        self.model: str = ""

        self.raw_axes: dict[str, int] = {}
        self.raw_keys: dict[str, bool] = {}
        self.mapped_axes: dict[str, dict] = {}
        self.mapped_buttons: dict[str, bool] = {}
        self._wheel_btn_held: dict[str, bool] = {"gimbal_up": False, "gimbal_down": False, "zoom_in": False, "zoom_out": False}
        self.wheel_speed: float = 0.65
        self.recent_events: list[dict] = []
        self._last_getevent_cmd_ts: dict[str, float] = {}
        self._getevent_dedup_sec: float = 0.35
        self._logcat_pulse_until: dict[str, float] = {}
        self.last_button_info: dict[str, str] = {"source": "", "code": "", "cmd": ""}
        self._hb_stop = False
        self._hb_thread: Optional[threading.Thread] = None

        self.seq: int = 0
        self.packets_sent: int = 0
        self.last_packet: dict = {}

        self.xbox_enabled: bool = False
        self.xbox_status: str = "Désactivée"
        self._gamepad = None

    def start_heartbeat(self, hz: float = 20.0) -> None:
        if self._hb_thread is not None and self._hb_thread.is_alive():
            return
        self._hb_stop = False
        interval = 1.0 / max(1.0, hz)

        def _loop() -> None:
            while not self._hb_stop:
                if self.connected:
                    self.send_udp_snapshot([])
                time.sleep(interval)

        self._hb_thread = threading.Thread(target=_loop, daemon=True)
        self._hb_thread.start()

    def stop_heartbeat(self) -> None:
        self._hb_stop = True
        if self._hb_thread is not None and self._hb_thread.is_alive():
            self._hb_thread.join(timeout=0.5)
        self._hb_thread = None

        self.seq: int = 0
        self.packets_sent: int = 0
        self.last_packet: dict = {}

        self.xbox_enabled: bool = False
        self.xbox_status: str = "Désactivée"
        self._gamepad = None

    def set_profile(self, profile: dict, path: str = "") -> None:
        with self._lock:
            self.profile = profile
            self.profile_path = path
            self.udp_host = str(profile.get("udp_host", "127.0.0.1"))
            self.udp_port = int(profile.get("udp_port", 5005))
            self.wheel_speed = max(0.1, min(1.0, float(profile.get("wheel_speed", 0.65))))
            self._init_mapped_state()
        self.set_xbox_enabled(bool(profile.get("xbox_enabled", False)))

    def set_wheel_speed(self, speed: float) -> None:
        with self._lock:
            self.wheel_speed = max(0.1, min(1.0, float(speed)))
            self._recompute_wheel_axes_locked()

    def _init_mapped_state(self) -> None:
        axes_cfg: dict = self.profile.get("axes", {})
        for k in axes_cfg.keys():
            self.mapped_axes.setdefault(k, {"raw": 0, "norm": 0.0})
        btns_cfg: dict = self.profile.get("buttons", {})
        for b in btns_cfg.keys():
            self.mapped_buttons.setdefault(b, False)

    def set_xbox_enabled(self, enabled: bool) -> bool:
        with self._lock:
            self.xbox_enabled = enabled
            if not enabled:
                if self._gamepad is not None:
                    try:
                        self._gamepad.reset()
                        self._gamepad.update()
                    except Exception:
                        pass
                    self._gamepad = None
                self.xbox_status = "Désactivée"
                return True

            if vg is None:
                self.xbox_status = "Module vgamepad absent"
                self.xbox_enabled = False
                return False
            if self._gamepad is None:
                try:
                    self._gamepad = vg.VX360Gamepad()
                    self.xbox_status = "Active (Xbox 360 virtuelle)"
                except Exception as exc:
                    self._gamepad = None
                    self.xbox_enabled = False
                    self.xbox_status = f"ViGEmBus absent ({exc})"
                    return False
            return True

    def set_connection(self, connected: bool, serial: str = "", model: str = "") -> None:
        with self._lock:
            self.connected = connected
            if serial:
                self.serial = serial
            if model:
                self.model = model
            if not connected:
                for k in list(self.mapped_axes.keys()):
                    self.mapped_axes[k] = {"raw": 0, "norm": 0.0}
                for b in list(self.mapped_buttons.keys()):
                    self.mapped_buttons[b] = False
                for wk in list(self._wheel_btn_held.keys()):
                    self._wheel_btn_held[wk] = False
                self._logcat_pulse_until.clear()
                if self._gamepad is not None:
                    try:
                        self._gamepad.reset()
                        self._gamepad.update()
                    except Exception:
                        pass
        self.send_udp_snapshot([])

    def handle_event(self, ev: dict, send_now: bool = True) -> None:
        ev_type = ev.get("type", "")
        ev_code = ev.get("code", "")
        ev_val = ev.get("value")
        ev_src = ev.get("source", "joystick")

        with self._lock:
            if ev_type == "EV_ABS":
                raw = int(ev_val)
                self.raw_axes[ev_code] = raw
                self._update_mapped_axis_locked(ev_src, ev_code, raw)
            elif ev_type == "EV_KEY":
                pressed = str(ev_val).upper() in ("DOWN", "1", "TRUE")
                self.raw_keys[f"{ev_src}:{ev_code}"] = pressed
                self._update_mapped_button_locked(ev_src, ev_code, pressed)

            if ev_type in ("EV_ABS", "EV_KEY"):
                self.recent_events.append(ev)
                if len(self.recent_events) > 40:
                    self.recent_events = self.recent_events[-40:]

        if ev_type == "EV_SYN" or (ev_type == "EV_KEY" and send_now):
            self._update_xbox()
            self.send_udp_snapshot([ev] if ev_type == "EV_KEY" else [])

    def _update_mapped_axis_locked(self, source: str, code: str, raw: int) -> None:
        axes_cfg: dict = self.profile.get("axes", {})
        for cmd, cfg in axes_cfg.items():
            if not isinstance(cfg, dict):
                continue
            if cmd in ("yaw", "throttle", "roll", "pitch") and code in ("ABS_Z", "ABS_RZ"):
                continue
            if cfg.get("code") == code and cfg.get("source", "joystick") == source:
                mn = int(cfg.get("min", -32768))
                mx = int(cfg.get("max", 32767))
                inv = bool(cfg.get("invert", False))
                self.mapped_axes[cmd] = {
                    "raw": raw,
                    "norm": round(normalize_full_res(raw, mn, mx, inv), 6),
                }

    def _recompute_wheel_axes_locked(self) -> None:
        g_dir = (1.0 if self._wheel_btn_held.get("gimbal_up") else 0.0) - (1.0 if self._wheel_btn_held.get("gimbal_down") else 0.0)
        z_dir = (1.0 if self._wheel_btn_held.get("zoom_in") else 0.0) - (1.0 if self._wheel_btn_held.get("zoom_out") else 0.0)
        if g_dir != 0.0 or any(self._wheel_btn_held.get(k) is not None for k in ("gimbal_up", "gimbal_down")):
            # Only overwrite gimbal_wheel if a wheel button is configured
            wb = self.profile.get("wheel_buttons", {})
            if isinstance(wb, dict) and (wb.get("gimbal_up") or wb.get("gimbal_down")):
                gv = g_dir * self.wheel_speed
                self.mapped_axes["gimbal_wheel"] = {"raw": int(round(gv * 32767.0)), "norm": round(gv, 6)}
            if isinstance(wb, dict) and (wb.get("zoom_in") or wb.get("zoom_out")):
                zv = z_dir * self.wheel_speed
                self.mapped_axes["zoom_wheel"] = {"raw": int(round(zv * 32767.0)), "norm": round(zv, 6)}

    def _update_mapped_button_locked(self, source: str, code: str, pressed: bool) -> None:
        btns_cfg: dict = self.profile.get("buttons", {})
        matched_cmd = ""
        for cmd, cfg in btns_cfg.items():
            if not isinstance(cfg, dict):
                continue
            if cfg.get("source") == source and cfg.get("code") == code:
                self.mapped_buttons[cmd] = pressed
                matched_cmd = str(cmd)
                if pressed and source != "logcat":
                    self._last_getevent_cmd_ts[cmd] = time.monotonic()
        wb_cfg: dict = self.profile.get("wheel_buttons", {})
        if isinstance(wb_cfg, dict):
            wb_hit = False
            for wcmd, wcfg in wb_cfg.items():
                if isinstance(wcfg, dict) and wcfg.get("source") == source and wcfg.get("code") == code:
                    self._wheel_btn_held[wcmd] = pressed
                    wb_hit = True
            if wb_hit:
                self._recompute_wheel_axes_locked()
        if pressed:
            self.last_button_info = {"source": source, "code": code, "cmd": matched_cmd}

    def _resolve_logcat_cmd_locked(self, code: str) -> str:
        # Canonical logcat codes always map to their own indicator
        if code in DEFAULT_LOGCAT_MAP:
            return DEFAULT_LOGCAT_MAP[code]
        btns_cfg: dict = self.profile.get("buttons", {})
        for cmd, cfg in btns_cfg.items():
            if isinstance(cfg, dict) and cfg.get("source") == "logcat" and cfg.get("code") == code:
                return str(cmd)
        return ""

    def handle_logcat_action(self, code: str, now: Optional[float] = None) -> bool:
        """Handles `ACTION_KEY_xxx` from logcat without assuming release or hold duration.
        Lights up the UI indicator for 300 ms and ignores duplicates already detected by getevent.
        """
        t = now if now is not None else time.monotonic()
        ev = {"device": "logcat", "source": "logcat", "type": "EV_KEY", "code": code, "value": "DOWN"}
        with self._lock:
            self.recent_events.append(ev)
            if len(self.recent_events) > 40:
                self.recent_events = self.recent_events[-40:]
            cmd = self._resolve_logcat_cmd_locked(code)
            self.last_button_info = {"source": "logcat", "code": code, "cmd": cmd}
            if not cmd:
                return False
            # Deduplicate if getevent already detected this button
            if bool(self.mapped_buttons.get(cmd, False)):
                return False
            if (t - self._last_getevent_cmd_ts.get(cmd, -999.0)) < self._getevent_dedup_sec:
                return False
            # Light indicator for 300 ms in UI snapshot
            self._logcat_pulse_until[cmd] = t + 0.30
            prev_val = bool(self.mapped_buttons.get(cmd, False))
            self.mapped_buttons[cmd] = True

        pkt = self.send_udp_snapshot([ev])
        with self._lock:
            self.mapped_buttons[cmd] = prev_val
        return bool(pkt)

    def _update_xbox(self) -> None:
        with self._lock:
            gp = self._gamepad
            if gp is None or not self.xbox_enabled:
                return
            yaw = float(self.mapped_axes.get("yaw", {}).get("norm", 0.0))
            thr = float(self.mapped_axes.get("throttle", {}).get("norm", 0.0))
            roll = float(self.mapped_axes.get("roll", {}).get("norm", 0.0))
            pitch = float(self.mapped_axes.get("pitch", {}).get("norm", 0.0))
            gp.left_joystick(x_value=_to_xbox_int16(yaw), y_value=_to_xbox_int16(thr))
            gp.right_joystick(x_value=_to_xbox_int16(roll), y_value=_to_xbox_int16(pitch))

            if vg is not None:
                bmap = {
                    "rth": vg.XUSB_BUTTON.XUSB_GAMEPAD_B,
                    "pause": vg.XUSB_BUTTON.XUSB_GAMEPAD_START,
                    "photo": vg.XUSB_BUTTON.XUSB_GAMEPAD_X,
                    "rec": vg.XUSB_BUTTON.XUSB_GAMEPAD_Y,
                    "mode_switch": vg.XUSB_BUTTON.XUSB_GAMEPAD_RIGHT_SHOULDER,
                }
                for cmd, xb_btn in bmap.items():
                    if bool(self.mapped_buttons.get(cmd, False)):
                        gp.press_button(button=xb_btn)
                    else:
                        gp.release_button(button=xb_btn)
            gp.update()

    def build_packet(self, raw_events: Optional[list[dict]] = None) -> dict:
        with self._lock:
            self.seq += 1
            pkt = {
                "v": 1,
                "ts_ms": int(time.time() * 1000),
                "seq": self.seq,
                "device": {
                    "serial": self.serial,
                    "model": self.model,
                    "profile": self.profile.get("profile_name", ""),
                },
                "connected": self.connected,
                "axes": {k: dict(v) for k, v in self.mapped_axes.items()},
                "raw_axes": dict(self.raw_axes),
                "buttons": dict(self.mapped_buttons),
                "raw_events": list(raw_events or []),
            }
            self.last_packet = pkt
            return pkt

    def send_udp_snapshot(self, raw_events: Optional[list[dict]] = None) -> dict:
        pkt = self.build_packet(raw_events)
        payload = json.dumps(pkt, separators=(",", ":")).encode("utf-8")
        try:
            self._sock.sendto(payload, (self.udp_host, self.udp_port))
            with self._lock:
                self.packets_sent += 1
        except OSError:
            pass
        return pkt

    def get_snapshot(self, now: Optional[float] = None) -> dict:
        t = now if now is not None else time.monotonic()
        with self._lock:
            vis_buttons = {}
            for cmd, on in self.mapped_buttons.items():
                pulse = t < self._logcat_pulse_until.get(cmd, 0.0)
                vis_buttons[cmd] = bool(on) or pulse
            return {
                "connected": self.connected,
                "serial": self.serial,
                "model": self.model,
                "packets_sent": self.packets_sent,
                "xbox_enabled": self.xbox_enabled,
                "xbox_status": self.xbox_status,
                "axes": {k: dict(v) for k, v in self.mapped_axes.items()},
                "raw_axes": dict(self.raw_axes),
                "buttons": vis_buttons,
                "last_button": dict(self.last_button_info),
                "recent_events": list(self.recent_events[-12:]),
                "last_packet": dict(self.last_packet),
            }

    def close(self) -> None:
        self.stop_heartbeat()
        self.set_xbox_enabled(False)
        try:
            self._sock.close()
        except OSError:
            pass

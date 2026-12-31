"""Interactive assignment wizard for DJI RC Plus (joystick + gpio-keys)."""
from dataclasses import dataclass
import time
from typing import Optional


@dataclass(frozen=True)
class WizardStep:
    cmd: str
    kind: str  # "axis" | "button"
    prompt: str


WIZARD_STEPS: list[WizardStep] = [
    WizardStep("yaw", "axis", "Actionnez LACET (stick gauche droite/gauche)…"),
    WizardStep("throttle", "axis", "Actionnez GAZ (stick gauche haut/bas)…"),
    WizardStep("roll", "axis", "Actionnez ROULIS (stick droit droite/gauche)…"),
    WizardStep("pitch", "axis", "Actionnez TANGAGE (stick droit haut/bas)…"),
    WizardStep("gimbal_wheel", "axis", "Actionnez MOLETTE NACELLE (ou Passer)…"),
    WizardStep("zoom_wheel", "axis", "Actionnez MOLETTE ZOOM (ou Passer)…"),
    WizardStep("rth", "button", "Actionnez RTH…"),
    WizardStep("pause", "button", "Actionnez PAUSE…"),
    WizardStep("photo", "button", "Actionnez PHOTO…"),
    WizardStep("rec", "button", "Actionnez REC…"),
    WizardStep("mode_switch", "button", "Actionnez MODES (C/N/S ou F/N/S)…"),
    WizardStep("c1", "button", "Actionnez C1…"),
    WizardStep("c2", "button", "Actionnez C2…"),
    WizardStep("c3", "button", "Actionnez C3…"),
    WizardStep("fn", "button", "Actionnez Fn…"),
    WizardStep("l1", "button", "Actionnez L1…"),
    WizardStep("l2", "button", "Actionnez L2…"),
    WizardStep("l3", "button", "Actionnez L3…"),
    WizardStep("r1", "button", "Actionnez R1…"),
    WizardStep("r2", "button", "Actionnez R2…"),
    WizardStep("r3", "button", "Actionnez R3…"),
    WizardStep("gimbal_up", "wheel_button", "Actionnez bouton NACELLE HAUT (ex: L1)…"),
    WizardStep("gimbal_down", "wheel_button", "Actionnez bouton NACELLE BAS (ex: L2)…"),
    WizardStep("zoom_in", "wheel_button", "Actionnez bouton ZOOM AVANT (ex: R1)…"),
    WizardStep("zoom_out", "wheel_button", "Actionnez bouton ZOOM ARRIÈRE (ex: R2)…"),
]


class AssignmentWizard:
    """Captures EV_ABS / EV_KEY codes from any connected RC device and flags no-signal commands."""

    def __init__(self, steps: Optional[list[WizardStep]] = None, cooldown_sec: float = 0.50):
        self.steps = steps or list(WIZARD_STEPS)
        self.cooldown_sec = cooldown_sec
        self.active = False
        self.index = 0
        self.assigned: dict[str, dict] = {}
        self.no_signal: list[str] = []
        self._baseline_abs: dict[str, int] = {}
        self._waiting_release: Optional[tuple[str, str]] = None
        self._cooldown_until: float = 0.0

    def start(self, current_raw_axes: Optional[dict[str, int]] = None) -> None:
        self.active = True
        self.index = 0
        self.assigned = {}
        self.no_signal = []
        self._baseline_abs = dict(current_raw_axes or {})
        self._waiting_release = None
        self._cooldown_until = 0.0

    def cancel(self) -> None:
        self.active = False
        self._waiting_release = None
        self._cooldown_until = 0.0

    def is_waiting_cooldown(self, now: Optional[float] = None) -> bool:
        t = now if now is not None else time.monotonic()
        return self._waiting_release is not None or t < self._cooldown_until

    def current_step(self) -> Optional[WizardStep]:
        if not self.active or self.index >= len(self.steps):
            return None
        return self.steps[self.index]

    def skip_no_signal(self) -> Optional[str]:
        """Marks current command as having no signal and advances."""
        st = self.current_step()
        if st is None:
            return None
        self._waiting_release = None
        self._cooldown_until = 0.0
        self.no_signal.append(st.cmd)
        self._advance()
        return st.cmd

    def feed_event(self, ev: dict, abs_ranges: Optional[dict[str, tuple[int, int]]] = None, now: Optional[float] = None) -> Optional[dict]:
        """Feeds a parsed getevent/logcat dict. Waits for release (UP) + 500ms before next step."""
        st = self.current_step()
        if st is None:
            return None
        t = now if now is not None else time.monotonic()
        ev_type = ev.get("type", "")
        ev_code = ev.get("code", "")
        ev_src = ev.get("source", "joystick")
        ev_val = ev.get("value")

        if self._waiting_release is not None:
            if ev_type == "EV_KEY" and (ev_src, ev_code) == self._waiting_release and str(ev_val).upper() in ("UP", "0", "FALSE"):
                self._waiting_release = None
                self._cooldown_until = t + self.cooldown_sec
            return None

        if t < self._cooldown_until:
            return None

        if st.kind == "axis" and ev_type == "EV_ABS":
            if st.cmd in ("yaw", "throttle", "roll", "pitch") and ev_code in ("ABS_Z", "ABS_RZ"):
                return None
            # Prevent one axis code from feeding two sticks/axes
            for prev_cmd, prev_rec in self.assigned.items():
                if prev_cmd != st.cmd and prev_rec.get("code") == ev_code:
                    return None
            raw = int(ev_val)
            base = int(self._baseline_abs.get(ev_code, 0))
            mn, mx = (abs_ranges or {}).get(ev_code, (-32768, 32767))
            span = max(1, mx - mn)
            thresh = max(16, int(0.06 * span)) if st.cmd in ("gimbal_wheel", "zoom_wheel") else 12000
            if abs(raw - base) >= thresh:
                rec = {
                    "cmd": st.cmd,
                    "source": ev_src,
                    "code": ev_code,
                    "min": mn,
                    "max": mx,
                    "invert": (st.cmd in ("throttle", "pitch")) if ev_code in ("ABS_Y", "ABS_RY") else (raw < base),
                }
                self.assigned[st.cmd] = rec
                self._baseline_abs[ev_code] = raw
                self._cooldown_until = t + self.cooldown_sec
                self._advance()
                return rec

        elif st.kind in ("button", "wheel_button") and ev_type == "EV_KEY":
            if str(ev_val).upper() in ("DOWN", "1", "TRUE"):
                # Prevent one (source, code) from belonging to two commands of the same kind
                for prev_cmd, prev_rec in self.assigned.items():
                    prev_st = next((s for s in self.steps if s.cmd == prev_cmd), None)
                    if prev_cmd != st.cmd and prev_st is not None and prev_st.kind == st.kind and prev_rec.get("source") == ev_src and prev_rec.get("code") == ev_code:
                        return None
                rec = {
                    "cmd": st.cmd,
                    "source": ev_src,
                    "code": ev_code,
                }
                self.assigned[st.cmd] = rec
                if ev_src == "logcat":
                    self._cooldown_until = t + self.cooldown_sec
                else:
                    self._waiting_release = (ev_src, ev_code)
                self._advance()
                return rec
        return None

    def _advance(self) -> None:
        self.index += 1
        if self.index >= len(self.steps):
            self.active = False

    def apply_to_profile(self, profile: dict) -> dict:
        axes = profile.setdefault("axes", {})
        buttons = profile.setdefault("buttons", {})
        wbuttons = profile.setdefault("wheel_buttons", {})
        for st in self.steps:
            if st.cmd in self.assigned:
                rec = self.assigned[st.cmd]
                if st.kind == "axis":
                    axes[st.cmd] = {
                        "source": rec["source"],
                        "code": rec["code"],
                        "min": rec.get("min", -32768),
                        "max": rec.get("max", 32767),
                        "invert": bool(rec.get("invert", False)),
                    }
                elif st.kind == "wheel_button":
                    wbuttons[st.cmd] = {
                        "source": rec["source"],
                        "code": rec["code"],
                    }
                else:
                    new_pair = (rec["source"], rec["code"])
                    for other_k, other_v in list(buttons.items()):
                        if other_k != st.cmd and isinstance(other_v, dict) and (other_v.get("source"), other_v.get("code")) == new_pair:
                            buttons[other_k] = None
                    buttons[st.cmd] = {
                        "source": rec["source"],
                        "code": rec["code"],
                    }
            elif st.cmd in self.no_signal:
                if st.kind == "axis":
                    axes[st.cmd] = None
                elif st.kind == "wheel_button":
                    wbuttons[st.cmd] = None
                else:
                    buttons[st.cmd] = None
        profile["no_signal_commands"] = list(self.no_signal)
        return profile

    def summary_text(self) -> str:
        lines = [f"Attribuées : {len(self.assigned)}/{len(self.steps)}"]
        if self.no_signal:
            lines.append("⚠ Commandes sans signal : " + ", ".join(self.no_signal))
        else:
            lines.append("Toutes les commandes ont répondu.")
        return "\n".join(lines)

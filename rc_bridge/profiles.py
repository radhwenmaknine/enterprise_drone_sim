"""Per-device JSON profile management for RC Bridge."""
import json
import os
import re
import time
from typing import Optional

PROFILES_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "profiles")

DEFAULT_AXES_MAP = {
    "yaw": {"source": "joystick", "code": "ABS_X", "min": -32768, "max": 32767, "invert": False},
    "throttle": {"source": "joystick", "code": "ABS_Y", "min": -32768, "max": 32767, "invert": True},
    "roll": {"source": "joystick", "code": "ABS_RX", "min": -32768, "max": 32767, "invert": False},
    "pitch": {"source": "joystick", "code": "ABS_RY", "min": -32768, "max": 32767, "invert": True},
    "gimbal_wheel": None,
    "zoom_wheel": None,
}

DEFAULT_BUTTONS_MAP = {
    "rth": {"source": "logcat", "code": "ACTION_KEY_GOHOME"},
    "pause": {"source": "logcat", "code": "ACTION_KEY_PAUSE"},
    "photo": {"source": "logcat", "code": "ACTION_KEY_FOCUS"},
    "rec": {"source": "logcat", "code": "ACTION_KEY_RECORD"},
    "mode_switch": None,
    "c1": {"source": "logcat", "code": "ACTION_KEY_C1"},
    "c2": {"source": "logcat", "code": "ACTION_KEY_C2"},
    "c3": {"source": "logcat", "code": "ACTION_KEY_C3"},
    "fn": {"source": "logcat", "code": "ACTION_KEY_FN"},
    "l1": {"source": "gpio-keys", "code": "KEY_F1"},
    "l2": {"source": "gpio-keys", "code": "KEY_F2"},
    "l3": {"source": "gpio-keys", "code": "KEY_F3"},
    "r1": {"source": "gpio-keys", "code": "KEY_F4"},
    "r2": {"source": "gpio-keys", "code": "KEY_F5"},
    "r3": {"source": "gpio-keys", "code": "KEY_F6"},
}


DEFAULT_WHEEL_BUTTONS_MAP = {
    "gimbal_up": None,
    "gimbal_down": None,
    "zoom_in": None,
    "zoom_out": None,
}


def sanitize_token(raw: str, fallback: str = "unknown") -> str:
    cleaned = re.sub(r"[^a-z0-9]+", "_", (raw or "").strip().lower()).strip("_")
    return cleaned[:48] if cleaned else fallback


def profile_path_for(serial: str, model: str, base_dir: str = PROFILES_DIR) -> str:
    os.makedirs(base_dir, exist_ok=True)
    s_tok = sanitize_token(serial, "noserial")
    m_tok = sanitize_token(model, "dji_rc")
    return os.path.join(base_dir, f"{s_tok}_{m_tok}.json")


def create_default_profile(serial: str, model: str) -> dict:
    return {
        "version": 6,
        "locked": False,
        "serial": serial,
        "model": model,
        "profile_name": f"{model} ({serial})" if serial else (model or "RC"),
        "udp_host": "127.0.0.1",
        "udp_port": 5005,
        "xbox_enabled": False,
        "wheel_speed": 0.65,
        "axes": {k: (dict(v) if v is not None else None) for k, v in DEFAULT_AXES_MAP.items()},
        "buttons": {k: (dict(v) if v is not None else None) for k, v in DEFAULT_BUTTONS_MAP.items()},
        "wheel_buttons": {k: (dict(v) if v is not None else None) for k, v in DEFAULT_WHEEL_BUTTONS_MAP.items()},
        "no_signal_commands": [],
        "updated_at": time.strftime("%Y-%m-%dT%H:%M:%S"),
    }


def create_blank_profile(serial: str, model: str, profile_name: str = "") -> dict:
    """Creates a completely empty profile for an unknown RC without copying RC Plus codes."""
    disp = profile_name.strip() or (f"{model} ({serial})" if (model and serial) else (serial or model or "Nouvelle RC"))
    return {
        "version": 6,
        "locked": False,
        "serial": serial,
        "model": model,
        "profile_name": disp,
        "udp_host": "127.0.0.1",
        "udp_port": 5005,
        "xbox_enabled": False,
        "wheel_speed": 0.65,
        "axes": {k: None for k in DEFAULT_AXES_MAP.keys()},
        "buttons": {k: None for k in DEFAULT_BUTTONS_MAP.keys()},
        "wheel_buttons": {k: None for k in DEFAULT_WHEEL_BUTTONS_MAP.keys()},
        "no_signal_commands": [],
        "updated_at": time.strftime("%Y-%m-%dT%H:%M:%S"),
    }


def backup_profile(path: str) -> str:
    """Creates a timestamped backup copy in profiles/backups/ before modifying/migrating."""
    if not path or not os.path.isfile(path):
        return ""
    bdir = os.path.join(os.path.dirname(os.path.abspath(path)), "backups")
    os.makedirs(bdir, exist_ok=True)
    stem = os.path.splitext(os.path.basename(path))[0]
    ts = str(int(time.time() * 1000))
    bpath = os.path.join(bdir, f"{stem}_{ts}.bak.json")
    with open(path, "r", encoding="utf-8") as src, open(bpath, "w", encoding="utf-8") as dst:
        dst.write(src.read())
    return bpath


def migrate_profile_axes(data: dict) -> tuple[dict, bool]:
    """Ensures left stick = ABS_X/ABS_Y, right stick = ABS_RX/ABS_RY, ABS_Y/ABS_RY negative=up,
    no axis feeds two sticks, and ABS_Z/ABS_RZ never move the sticks.
    """
    changed = False
    axes = data.get("axes")
    if not isinstance(axes, dict):
        data["axes"] = {k: (dict(v) if v is not None else None) for k, v in DEFAULT_AXES_MAP.items()}
        return data, True

    expected_sticks = {
        "yaw": dict(DEFAULT_AXES_MAP["yaw"]),
        "throttle": dict(DEFAULT_AXES_MAP["throttle"]),
        "roll": dict(DEFAULT_AXES_MAP["roll"]),
        "pitch": dict(DEFAULT_AXES_MAP["pitch"]),
    }
    for sk, exp in expected_sticks.items():
        if axes.get(sk) != exp:
            axes[sk] = exp
            changed = True

    used_codes = {"ABS_X", "ABS_Y", "ABS_RX", "ABS_RY"}
    for wk in ("gimbal_wheel", "zoom_wheel"):
        wcfg = axes.get(wk)
        if wcfg is None:
            continue
        if not isinstance(wcfg, dict) or wcfg.get("code") in used_codes:
            axes[wk] = None
            changed = True
        else:
            used_codes.add(str(wcfg.get("code")))

    data["axes"] = axes
    return data, changed


def migrate_profile_buttons(data: dict) -> tuple[dict, bool]:
    """Validates and migrates legacy/wrong button attributions.
    Upgrades < v4 profiles to canonical RC Plus button mappings after backup, enforcing 1-to-1 (source, code).
    """
    changed = False
    ver = int(data.get("version", 1))
    btns = data.get("buttons")
    if not isinstance(btns, dict):
        data["buttons"] = {k: (dict(v) if v is not None else None) for k, v in DEFAULT_BUTTONS_MAP.items()}
        data["version"] = 4
        return data, True

    canonical_logcat = {
        "ACTION_KEY_GOHOME": "rth",
        "ACTION_KEY_PAUSE": "pause",
        "ACTION_KEY_C1": "c1",
        "ACTION_KEY_C2": "c2",
        "ACTION_KEY_FOCUS": "photo",
        "ACTION_KEY_RECORD": "rec",
        "ACTION_KEY_C3": "c3",
        "ACTION_KEY_FN": "fn",
    }
    seen_pairs: set[tuple[str, str]] = set()
    cleaned: dict[str, dict | None] = {k: (dict(v) if v is not None else None) for k, v in DEFAULT_BUTTONS_MAP.items()}
    for dcfg in cleaned.values():
        if isinstance(dcfg, dict):
            seen_pairs.add((dcfg["source"], dcfg["code"]))

    if ver >= 6:
        # Preserve user's explicit v6+ assignments while enforcing uniqueness
        cleaned = {k: None for k in DEFAULT_BUTTONS_MAP.keys()}
        seen_pairs.clear()
        for cmd, cfg in btns.items():
            if cmd not in cleaned or cfg is None:
                continue
            if not isinstance(cfg, dict):
                changed = True
                continue
            src = str(cfg.get("source", "")).strip()
            code = str(cfg.get("code", "")).strip()
            if src not in ("joystick", "gpio-keys", "logcat") or not code:
                changed = True
                continue
            if src == "logcat" and code in canonical_logcat and canonical_logcat[code] != cmd:
                target_cmd = canonical_logcat[code]
                cleaned[target_cmd] = {"source": "logcat", "code": code}
                seen_pairs.add(("logcat", code))
                changed = True
                continue
            pair = (src, code)
            if pair in seen_pairs:
                changed = True
                continue
            seen_pairs.add(pair)
            cleaned[cmd] = {"source": src, "code": code}
    else:
        # Upgrading < v6: REPLACE all button attributions with the fixed 14-button RM700 table
        # and clear any old attributions from other sources (e.g. joystick)
        data["version"] = 6
        changed = True

    data["buttons"] = cleaned
    if "wheel_speed" not in data:
        data["wheel_speed"] = 0.65
        changed = True
    if not isinstance(data.get("wheel_buttons"), dict):
        data["wheel_buttons"] = {k: (dict(v) if v is not None else None) for k, v in DEFAULT_WHEEL_BUTTONS_MAP.items()}
        changed = True
    else:
        # Enforce uniqueness across buttons and wheel_buttons: one (source, code) -> one command
        wb_clean: dict[str, dict | None] = {k: None for k in DEFAULT_WHEEL_BUTTONS_MAP.keys()}
        for wcmd, wcfg in data["wheel_buttons"].items():
            if wcmd not in wb_clean or wcfg is None:
                continue
            if not isinstance(wcfg, dict):
                changed = True
                continue
            src = str(wcfg.get("source", "")).strip()
            code = str(wcfg.get("code", "")).strip()
            if src not in ("joystick", "gpio-keys", "logcat") or not code:
                changed = True
                continue
            pair = (src, code)
            if pair in seen_pairs:
                changed = True
                continue
            seen_pairs.add(pair)
            wb_clean[wcmd] = {"source": src, "code": code}
        if wb_clean != data["wheel_buttons"]:
            data["wheel_buttons"] = wb_clean
            changed = True
    return data, changed


def load_profile_raw(path: str) -> Optional[dict]:
    if not path or not os.path.isfile(path):
        return None
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def find_profile_by_serial(serial: str, base_dir: str = PROFILES_DIR) -> tuple[Optional[dict], str]:
    """Finds an existing profile matching serial (never creates or migrates locked profiles)."""
    if not serial:
        return None, ""
    s_tok = sanitize_token(serial, "")
    for ppath, pdata in list_profiles(base_dir):
        if sanitize_token(str(pdata.get("serial", "")), "") == s_tok:
            if bool(pdata.get("locked", False)):
                return pdata, ppath
            # Unlocked existing profile: normalize/migrate if needed
            loaded, _, _ = load_or_create_profile(str(pdata.get("serial", serial)), str(pdata.get("model", "")), base_dir)
            return loaded, ppath
    return None, ""


def load_or_create_profile(serial: str, model: str, base_dir: str = PROFILES_DIR) -> tuple[dict, str, bool]:
    """Returns (profile_dict, path, is_new). Locked profiles are NEVER modified or migrated."""
    path = profile_path_for(serial, model, base_dir)
    if os.path.isfile(path):
        data = load_profile_raw(path)
        if data is not None:
            if bool(data.get("locked", False)):
                return data, path, False
            base = create_default_profile(serial, model)
            base.update({k: v for k, v in data.items() if k not in ("axes", "buttons", "wheel_buttons")})
            if isinstance(data.get("axes"), dict):
                base["axes"].update(data["axes"])
            if isinstance(data.get("buttons"), dict):
                base["buttons"].update(data["buttons"])
            if isinstance(data.get("wheel_buttons"), dict):
                base["wheel_buttons"].update(data["wheel_buttons"])
            base, mig_ax = migrate_profile_axes(base)
            base, mig_bt = migrate_profile_buttons(base)
            if mig_ax or mig_bt:
                backup_profile(path)
                save_profile(path, base, allow_locked=True)
            return base, path, False
    prof = create_default_profile(serial, model)
    save_profile(path, prof, allow_locked=True)
    return prof, path, True


def save_profile(path: str, profile: dict, allow_locked: bool = False) -> bool:
    """Saves profile to disk. Refuses to overwrite a locked profile unless allow_locked=True."""
    if not path:
        return False
    existing = load_profile_raw(path)
    if existing is not None and bool(existing.get("locked", False)) and not allow_locked:
        return False
    os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
    profile["updated_at"] = time.strftime("%Y-%m-%dT%H:%M:%S")
    with open(path, "w", encoding="utf-8") as f:
        json.dump(profile, f, indent=2, ensure_ascii=False)
    return True


def set_profile_locked(path: str, locked: bool) -> Optional[dict]:
    data = load_profile_raw(path)
    if data is None:
        return None
    backup_profile(path)
    data["locked"] = bool(locked)
    save_profile(path, data, allow_locked=True)
    return data


def rename_profile(path: str, new_name: str) -> Optional[dict]:
    clean = new_name.strip()
    data = load_profile_raw(path)
    if not clean or data is None or bool(data.get("locked", False)):
        return None
    backup_profile(path)
    data["profile_name"] = clean
    save_profile(path, data)
    return data


def _unique_path_for(serial: str, model: str, base_dir: str = PROFILES_DIR) -> str:
    os.makedirs(base_dir, exist_ok=True)
    base = profile_path_for(serial, model, base_dir)
    if not os.path.isfile(base):
        return base
    stem = os.path.splitext(base)[0]
    idx = 2
    while os.path.isfile(f"{stem}_{idx}.json"):
        idx += 1
    return f"{stem}_{idx}.json"


def duplicate_profile(path: str, base_dir: str = PROFILES_DIR) -> tuple[Optional[dict], str]:
    data = load_profile_raw(path)
    if data is None:
        return None, ""
    copy_d = json.loads(json.dumps(data))
    copy_d["locked"] = False
    copy_d["profile_name"] = str(data.get("profile_name", "RC")) + " (copie)"
    new_path = _unique_path_for(str(copy_d.get("serial", "")), str(copy_d.get("model", "")), base_dir)
    save_profile(new_path, copy_d, allow_locked=True)
    return copy_d, new_path


def delete_profile(path: str) -> bool:
    data = load_profile_raw(path)
    if data is None or bool(data.get("locked", False)):
        return False
    backup_profile(path)
    os.remove(path)
    return True


def export_profile(path: str, dest_path: str) -> bool:
    data = load_profile_raw(path)
    if data is None or not dest_path:
        return False
    with open(dest_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    return True


def import_profile(src_path: str, base_dir: str = PROFILES_DIR) -> tuple[Optional[dict], str]:
    data = load_profile_raw(src_path)
    if data is None or "axes" not in data or "buttons" not in data:
        return None, ""
    data["locked"] = False
    new_path = _unique_path_for(str(data.get("serial", "")), str(data.get("model", "")), base_dir)
    save_profile(new_path, data, allow_locked=True)
    return data, new_path


def list_profiles(base_dir: str = PROFILES_DIR) -> list[tuple[str, dict]]:
    if not os.path.isdir(base_dir):
        return []
    out = []
    for fname in sorted(os.listdir(base_dir)):
        if fname.endswith(".json"):
            p = os.path.join(base_dir, fname)
            try:
                with open(p, "r", encoding="utf-8") as f:
                    out.append((p, json.load(f)))
            except (OSError, json.JSONDecodeError):
                pass
    return out

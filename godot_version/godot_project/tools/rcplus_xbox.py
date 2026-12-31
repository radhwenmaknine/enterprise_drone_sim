"""DJI RC Plus -> manette Xbox 360 virtuelle (lecture seule via ADB).

Installation :  py -m pip install vgamepad
Lancement    :  py rcplus_xbox.py        (arrêt : Ctrl + C)
"""
import argparse
import os
import re
import shutil
import signal
import subprocess
import sys

NOM_JOYSTICK = "DJI embedded joystick"
ZONE_MORTE = 800  # sur 32767

_CREATE_NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0) if os.name == "nt" else 0


def _resolve_adb():
    bases = []
    if getattr(sys, "frozen", False):
        bases.append(os.path.dirname(os.path.abspath(sys.executable)))
    bases.append(os.path.dirname(os.path.abspath(__file__)))
    for b in bases:
        cand = os.path.join(b, "platform-tools", "adb.exe" if os.name == "nt" else "adb")
        if os.path.isfile(cand):
            return cand
    return shutil.which("adb") or r"C:\platform-tools\adb.exe"


ADB = _resolve_adb()


def _load_vgamepad(log_path=None):
    try:
        import vgamepad as vg
    except Exception as exc:
        _log(f"ERR_VIGEM_MISSING:{exc}", log_path)
        sys.exit(10)
    b = vg.XUSB_BUTTON
    boutons = {
        "BTN_GAMEPAD": b.XUSB_GAMEPAD_A,
        "BTN_SOUTH": b.XUSB_GAMEPAD_A,
        "BTN_A": b.XUSB_GAMEPAD_A,
        "BTN_EAST": b.XUSB_GAMEPAD_B,
        "BTN_B": b.XUSB_GAMEPAD_B,
        "BTN_NORTH": b.XUSB_GAMEPAD_X,
        "BTN_X": b.XUSB_GAMEPAD_X,
        "BTN_WEST": b.XUSB_GAMEPAD_Y,
        "BTN_Y": b.XUSB_GAMEPAD_Y,
        "BTN_TL": b.XUSB_GAMEPAD_LEFT_SHOULDER,
        "BTN_TR": b.XUSB_GAMEPAD_RIGHT_SHOULDER,
        "BTN_SELECT": b.XUSB_GAMEPAD_BACK,
        "BTN_START": b.XUSB_GAMEPAD_START,
        "BTN_THUMBL": b.XUSB_GAMEPAD_LEFT_THUMB,
        "BTN_THUMBR": b.XUSB_GAMEPAD_RIGHT_THUMB,
        "BTN_DPAD_UP": b.XUSB_GAMEPAD_DPAD_UP,
        "BTN_DPAD_DOWN": b.XUSB_GAMEPAD_DPAD_DOWN,
        "BTN_DPAD_LEFT": b.XUSB_GAMEPAD_DPAD_LEFT,
        "BTN_DPAD_RIGHT": b.XUSB_GAMEPAD_DPAD_RIGHT,
    }
    return vg, b, boutons


def _log(msg, log_path=None):
    print(msg, flush=True)
    if log_path:
        try:
            with open(log_path, "a", encoding="utf-8") as f:
                f.write(msg + "\n")
        except OSError:
            pass


def probe_adb():
    if not os.path.isfile(ADB) and not shutil.which(ADB):
        print("PROBE_ADB_MISSING", flush=True)
        return 2
    try:
        res = subprocess.run(
            [ADB, "devices", "-l"],
            capture_output=True, text=True, errors="replace",
            timeout=5, creationflags=_CREATE_NO_WINDOW
        )
    except Exception as exc:
        print(f"PROBE_ADB_ERROR:{exc}", flush=True)
        return 3
    lines = [ln.strip() for ln in res.stdout.splitlines()[1:] if ln.strip()]
    has_unauthorized = False
    for ln in lines:
        parts = ln.split()
        if len(parts) >= 2:
            state = parts[1]
            if state == "device":
                print(f"PROBE_OK:{ln}", flush=True)
                return 0
            elif state == "unauthorized":
                has_unauthorized = True
    if has_unauthorized:
        print("PROBE_UNAUTHORIZED", flush=True)
        return 4
    print("PROBE_NO_DEVICE", flush=True)
    return 1


def trouver_joystick(log_path=None):
    sortie = subprocess.run(
        [ADB, "shell", "getevent", "-lp"],
        capture_output=True, text=True, errors="replace",
        creationflags=_CREATE_NO_WINDOW
    )
    appareil = None
    for ligne in sortie.stdout.splitlines():
        trouve = re.search(r"(/dev/input/event\d+)", ligne)
        if trouve:
            appareil = trouve.group(1)
        if NOM_JOYSTICK in ligne and appareil:
            return appareil
    _log("ERR_JOYSTICK_NOT_FOUND: Joystick DJI introuvable. Vérifiez avec : adb devices\n" + sortie.stderr, log_path)
    sys.exit(11)


def signe(hexa):
    valeur = int(hexa, 16)
    return valeur - 0x100000000 if valeur & 0x80000000 else valeur


def axe(valeur, inverser=False):
    if abs(valeur) < ZONE_MORTE:
        return 0
    if inverser:
        valeur = -valeur
    return max(-32768, min(32767, valeur))


def main():
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("--probe", action="store_true")
    parser.add_argument("--reverse", type=int, default=0)
    parser.add_argument("--unreverse", type=int, default=0)
    parser.add_argument("--log", default=None)
    args, _ = parser.parse_known_args()

    if args.probe:
        sys.exit(probe_adb())

    if args.reverse > 0:
        p = str(args.reverse)
        r1 = subprocess.run([ADB, "reverse", f"tcp:{p}", f"tcp:{p}"], capture_output=True, text=True, creationflags=_CREATE_NO_WINDOW)
        subprocess.run([ADB, "shell", "am", "start", "-a", "android.intent.action.VIEW", "-d", f"http://localhost:{p}"], capture_output=True, text=True, creationflags=_CREATE_NO_WINDOW)
        sys.exit(r1.returncode)

    if args.unreverse > 0:
        p = str(args.unreverse)
        r2 = subprocess.run([ADB, "reverse", "--remove", f"tcp:{p}"], capture_output=True, text=True, creationflags=_CREATE_NO_WINDOW)
        sys.exit(r2.returncode)

    log_path = args.log
    appareil = trouver_joystick(log_path)

    vg, B, BOUTONS = _load_vgamepad(log_path)
    try:
        manette = vg.VX360Gamepad()
    except Exception as exc:
        _log(f"ERR_VIGEM_MISSING:{exc}", log_path)
        sys.exit(10)

    axes = {"ABS_X": 0, "ABS_Y": 0, "ABS_RX": 0, "ABS_RY": 0}
    croix = {
        "ABS_HAT0X": (B.XUSB_GAMEPAD_DPAD_LEFT, B.XUSB_GAMEPAD_DPAD_RIGHT),
        "ABS_HAT0Y": (B.XUSB_GAMEPAD_DPAD_UP, B.XUSB_GAMEPAD_DPAD_DOWN),
    }
    flux = subprocess.Popen(
        [ADB, "shell", "-t", "-t", "getevent", "-l", appareil],
        stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
        text=True, errors="replace", bufsize=1,
        creationflags=_CREATE_NO_WINDOW
    )
    _log(f"STATUS_ACTIVE: Pont actif sur {appareil}. Ctrl + C pour arrêter.", log_path)

    stop_requested = False

    def _on_sig(_signum, _frame):
        nonlocal stop_requested
        stop_requested = True
        try:
            flux.terminate()
        except Exception:
            pass

    signal.signal(signal.SIGTERM, _on_sig)
    signal.signal(signal.SIGINT, _on_sig)

    try:
        for ligne in flux.stdout:
            if stop_requested:
                break
            mots = ligne.split()
            if len(mots) < 3:
                continue
            genre, code, valeur = mots[-3:]

            if genre == "EV_ABS":
                if code in axes:
                    axes[code] = signe(valeur)
                elif code in croix:
                    v = signe(valeur)
                    for bouton, actif in zip(croix[code], (v < 0, v > 0)):
                        (manette.press_button if actif else manette.release_button)(button=bouton)
                else:
                    print(f"Non utilisé : {code} = {signe(valeur)}")
            elif genre == "EV_KEY":
                if code in BOUTONS:
                    action = manette.press_button if valeur == "DOWN" else manette.release_button
                    action(button=BOUTONS[code])
                print(f"Bouton : {code} {valeur}")
            elif genre == "EV_SYN":
                manette.left_joystick(x_value=axe(axes["ABS_X"]),
                                      y_value=axe(axes["ABS_Y"], inverser=True))
                manette.right_joystick(x_value=axe(axes["ABS_RX"]),
                                       y_value=axe(axes["ABS_RY"], inverser=True))
                manette.update()
    except KeyboardInterrupt:
        pass
    finally:
        manette.reset()  # sticks au neutre si le câble est débranché ou à l'arrêt
        manette.update()
        try:
            flux.terminate()
        except Exception:
            pass
        _log("STATUS_DISCONNECTED: Pont arrêté.", log_path)


if __name__ == "__main__":
    main()

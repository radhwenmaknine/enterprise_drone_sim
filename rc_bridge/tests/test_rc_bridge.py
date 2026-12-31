"""Automated unit tests for standalone RC Bridge."""
import json
import os
import shutil
import socket
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from adb_reader import parse_adb_devices, parse_getevent_line, parse_getevent_lp
from bridge_core import RcBridgeCore, normalize_full_res
from logcat_reader import AdbLogcatReader, parse_logcat_line
from profiles import (
    create_blank_profile,
    delete_profile,
    duplicate_profile,
    export_profile,
    find_profile_by_serial,
    import_profile,
    load_or_create_profile,
    rename_profile,
    save_profile,
    set_profile_locked,
)
from wizard import AssignmentWizard, WizardStep


SAMPLE_LP = """add device 1: /dev/input/event3
  name:     "DJI embedded joystick"
  events:
    ABS (0003): ABS_X                 : value 0, min -32768, max 32767, fuzz 0, flat 0, resolution 0
                ABS_Y                 : value 0, min -32768, max 32767, fuzz 0, flat 0, resolution 0
                ABS_RX                : value 0, min -32768, max 32767, fuzz 0, flat 0, resolution 0
                ABS_RY                : value 0, min -32768, max 32767, fuzz 0, flat 0, resolution 0
add device 2: /dev/input/event4
  name:     "gpio-keys"
  events:
    KEY (0001): KEY_F1                KEY_F2                KEY_CAMERA
"""


class TestRcBridge(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp_dir = tempfile.mkdtemp(prefix="rcb_test_")

    def tearDown(self) -> None:
        shutil.rmtree(self.tmp_dir, ignore_errors=True)

    def test_adb_discovery_joystick_and_gpio(self) -> None:
        devs = parse_adb_devices(
            "List of devices attached\nSERIAL_TEST_01        device product:rm700 model:DJI_RC_Plus\n"
        )
        self.assertEqual(len(devs), 1)
        self.assertEqual(devs[0]["serial"], "SERIAL_TEST_01")
        self.assertEqual(devs[0]["model"], "DJI_RC_Plus")

        dmap = parse_getevent_lp(SAMPLE_LP)
        self.assertIn("/dev/input/event3", dmap)
        self.assertIn("/dev/input/event4", dmap)
        self.assertEqual(dmap["/dev/input/event3"].source_kind, "joystick")
        self.assertEqual(dmap["/dev/input/event4"].source_kind, "gpio-keys")
        self.assertEqual(dmap["/dev/input/event3"].abs_ranges["ABS_X"], (-32768, 32767))

        ev_abs = parse_getevent_line("/dev/input/event3: EV_ABS       ABS_X                ffff8000", dmap)
        self.assertIsNotNone(ev_abs)
        self.assertEqual(ev_abs["source"], "joystick")
        self.assertEqual(ev_abs["value"], -32768)

        ev_gpio = parse_getevent_line("/dev/input/event4: EV_KEY       KEY_F1               DOWN", dmap)
        self.assertIsNotNone(ev_gpio)
        self.assertEqual(ev_gpio["source"], "gpio-keys")
        self.assertEqual(ev_gpio["code"], "KEY_F1")

    def test_full_resolution_no_curve_no_deadzone(self) -> None:
        v1 = normalize_full_res(1, -32768, 32767, invert=False)
        self.assertAlmostEqual(v1, 1.0 / 32767.0, places=7)
        v_mid = normalize_full_res(16384, -32768, 32767, invert=False)
        self.assertAlmostEqual(v_mid, 16384.0 / 32767.0, places=6)
        self.assertEqual(normalize_full_res(-32768, -32768, 32767, invert=False), -1.0)
        self.assertEqual(normalize_full_res(-32768, -32768, 32767, invert=True), 1.0)

    def test_wizard_assigns_gpio_and_reports_no_signal(self) -> None:
        wiz = AssignmentWizard([
            WizardStep("yaw", "axis", "Actionnez LACET…"),
            WizardStep("rth", "button", "Actionnez RTH…"),
            WizardStep("zoom_wheel", "axis", "Actionnez MOLETTE ZOOM…"),
        ], cooldown_sec=0.0)
        wiz.start({"ABS_X": 0})
        self.assertEqual(wiz.current_step().cmd, "yaw")
        rec1 = wiz.feed_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_X", "value": 25000})
        self.assertIsNotNone(rec1)
        self.assertEqual(wiz.current_step().cmd, "rth")

        rec2 = wiz.feed_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F1", "value": "DOWN"})
        self.assertIsNotNone(rec2)
        self.assertEqual(rec2["source"], "gpio-keys")
        self.assertEqual(wiz.current_step().cmd, "zoom_wheel")

        skipped = wiz.skip_no_signal()
        self.assertEqual(skipped, "zoom_wheel")
        self.assertFalse(wiz.active)
        self.assertIn("zoom_wheel", wiz.no_signal)
        self.assertIn("zoom_wheel", wiz.summary_text())

    def test_separate_profiles_and_udp_json_output(self) -> None:
        p1, path1, new1 = load_or_create_profile("SER_A", "DJI_RC_Plus", self.tmp_dir)
        _, path2, new2 = load_or_create_profile("SER_B", "DJI_RC_Plus", self.tmp_dir)
        self.assertTrue(new1 and new2)
        self.assertNotEqual(path1, path2)

        p1["buttons"]["rth"] = {"source": "gpio-keys", "code": "KEY_F1"}
        save_profile(path1, p1)
        p2_reloaded, _, _ = load_or_create_profile("SER_B", "DJI_RC_Plus", self.tmp_dir)
        self.assertEqual(p2_reloaded["buttons"]["rth"], {"source": "logcat", "code": "ACTION_KEY_GOHOME"})

        rx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        rx.bind(("127.0.0.1", 0))
        rx.settimeout(1.0)
        port = rx.getsockname()[1]

        p1["udp_port"] = port
        p1["xbox_enabled"] = False
        core = RcBridgeCore("127.0.0.1", port)
        core.set_profile(p1, path1)
        core.set_connection(True, "SER_A", "DJI_RC_Plus")
        core.handle_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_X", "value": 16384})
        core.handle_event({"source": "joystick", "type": "EV_SYN", "code": "SYN_REPORT", "value": 0})
        core.handle_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F1", "value": "DOWN"})

        packets = []
        for _ in range(3):
            data, _ = rx.recvfrom(8192)
            packets.append(json.loads(data.decode("utf-8")))
        rx.close()
        core.close()

        last = packets[-1]
        self.assertTrue(last["connected"])
        self.assertEqual(last["device"]["serial"], "SER_A")
        self.assertAlmostEqual(last["axes"]["yaw"]["norm"], 16384.0 / 32767.0, places=5)
        self.assertTrue(last["buttons"]["rth"])

    def test_logcat_parsing_debounce_mapping_and_getevent_dedup(self) -> None:
        p_btn = parse_logcat_line("12-29 09:40:01.123 D/KeyCodeListener( 1234): button >> true")
        self.assertTrue(p_btn["is_button_true"])
        self.assertEqual(p_btn["action_code"], "")
        self.assertEqual(p_btn["log_time"], "12-29 09:40:01.123")

        p_act = parse_logcat_line("12-29 09:40:01.150 D/KeyCodeListener( 1234): send key action >> dpad-service.keys.ACTION_KEY_GOHOME")
        self.assertEqual(p_act["action_code"], "ACTION_KEY_GOHOME")

        lr = AdbLogcatReader(debounce_ms=180.0)
        self.assertTrue(lr.should_accept_action("ACTION_KEY_GOHOME", now=10.000))
        self.assertFalse(lr.should_accept_action("ACTION_KEY_GOHOME", now=10.050))
        self.assertTrue(lr.should_accept_action("ACTION_KEY_GOHOME", now=10.250))

        rx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        rx.bind(("127.0.0.1", 0))
        rx.settimeout(1.0)
        port = rx.getsockname()[1]

        prof, path, _ = load_or_create_profile("SER_LC", "DJI_RC_Plus", self.tmp_dir)
        prof["udp_port"] = port
        prof["xbox_enabled"] = False
        prof["buttons"]["rth"] = {"source": "gpio-keys", "code": "KEY_F9"}

        core = RcBridgeCore("127.0.0.1", port)
        core.set_profile(prof, path)
        core.set_connection(True, "SER_LC", "DJI_RC_Plus")
        rx.recvfrom(8192)

        self.assertTrue(core.handle_logcat_action("ACTION_KEY_PAUSE", now=20.0))
        pkt_pause = json.loads(rx.recvfrom(8192)[0].decode("utf-8"))
        self.assertTrue(pkt_pause["buttons"]["pause"])
        self.assertEqual(pkt_pause["raw_events"][0]["code"], "ACTION_KEY_PAUSE")

        core.handle_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F9", "value": "DOWN"})
        rx.recvfrom(8192)
        self.assertFalse(core.handle_logcat_action("ACTION_KEY_GOHOME"))

        rx.close()
        core.close()

    def test_all_logcat_correspondences_300ms_pulse_source_isolation(self) -> None:
        prof, legacy_path, _ = load_or_create_profile("SER_MIG", "DJI_RC_Plus", self.tmp_dir)
        rx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        rx.bind(("127.0.0.1", 0))
        rx.settimeout(1.0)
        port = rx.getsockname()[1]

        prof["udp_port"] = port
        prof["xbox_enabled"] = False
        prof["buttons"]["c3"] = {"source": "gpio-keys", "code": "BTN_NORTH"}
        core = RcBridgeCore("127.0.0.1", port)
        core.set_profile(prof, legacy_path)
        core.set_connection(True, "SER_MIG", "DJI_RC_Plus")
        rx.recvfrom(8192)

        t0 = 100.0
        for idx, (lc_code, expected_cmd) in enumerate([
            ("ACTION_KEY_GOHOME", "rth"),
            ("ACTION_KEY_PAUSE", "pause"),
            ("ACTION_KEY_C1", "c1"),
            ("ACTION_KEY_C2", "c2"),
        ]):
            t_ev = t0 + idx * 1.0
            self.assertTrue(core.handle_logcat_action(lc_code, now=t_ev))
            pkt = json.loads(rx.recvfrom(8192)[0].decode("utf-8"))
            self.assertTrue(pkt["buttons"][expected_cmd])

            snap_on = core.get_snapshot(now=t_ev + 0.10)
            self.assertTrue(snap_on["buttons"][expected_cmd])
            self.assertEqual(snap_on["last_button"]["source"], "logcat")
            self.assertEqual(snap_on["last_button"]["code"], lc_code)
            self.assertEqual(snap_on["last_button"]["cmd"], expected_cmd)

            snap_off = core.get_snapshot(now=t_ev + 0.35)
            self.assertFalse(snap_off["buttons"][expected_cmd])

        core.handle_event({"source": "joystick", "type": "EV_KEY", "code": "BTN_NORTH", "value": "DOWN"})
        snap_iso = core.get_snapshot()
        self.assertFalse(snap_iso["buttons"]["c3"])
        self.assertEqual(snap_iso["last_button"]["cmd"], "")

        rx.close()
        core.close()

    def test_stick_isolation_abs_z_rz_and_l1_r3_buttons(self) -> None:
        p_path = os.path.join(self.tmp_dir, "ser_stk_dji_rc_plus.json")
        with open(p_path, "w", encoding="utf-8") as f:
            json.dump({
                "version": 2,
                "serial": "SER_STK",
                "model": "DJI_RC_Plus",
                "axes": {
                    "yaw": {"source": "joystick", "code": "ABS_X", "min": -32768, "max": 32767, "invert": False},
                    "throttle": {"source": "joystick", "code": "ABS_Y", "min": -32768, "max": 32767, "invert": False},
                    "roll": {"source": "joystick", "code": "ABS_X", "min": -32768, "max": 32767, "invert": False},
                    "pitch": {"source": "joystick", "code": "ABS_Z", "min": -32768, "max": 32767, "invert": True},
                },
                "buttons": {},
            }, f)

        prof, _, _ = load_or_create_profile("SER_STK", "DJI_RC_Plus", self.tmp_dir)
        self.assertEqual(prof["axes"]["yaw"]["code"], "ABS_X")
        self.assertEqual(prof["axes"]["throttle"]["code"], "ABS_Y")
        self.assertTrue(prof["axes"]["throttle"]["invert"])
        self.assertEqual(prof["axes"]["roll"]["code"], "ABS_RX")
        self.assertEqual(prof["axes"]["pitch"]["code"], "ABS_RY")
        self.assertTrue(prof["axes"]["pitch"]["invert"])

        core = RcBridgeCore("127.0.0.1", 5005)
        core.set_profile(prof, p_path)
        core.set_connection(True, "SER_STK", "DJI_RC_Plus")

        core.handle_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_X", "value": 16384}, send_now=False)
        core.handle_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_Y", "value": -32768}, send_now=False)
        core.handle_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_Z", "value": 32767}, send_now=False)
        core.handle_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_RZ", "value": -32768}, send_now=False)
        snap_l = core.get_snapshot()
        self.assertGreater(snap_l["axes"]["yaw"]["norm"], 0.49)
        self.assertEqual(snap_l["axes"]["throttle"]["norm"], 1.0)
        self.assertEqual(snap_l["axes"]["roll"]["norm"], 0.0)
        self.assertEqual(snap_l["axes"]["pitch"]["norm"], 0.0)

        core.handle_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_X", "value": 0}, send_now=False)
        core.handle_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_Y", "value": 0}, send_now=False)
        core.handle_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_RX", "value": -16384}, send_now=False)
        core.handle_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_RY", "value": -32768}, send_now=False)
        snap_r = core.get_snapshot()
        self.assertEqual(snap_r["axes"]["yaw"]["norm"], 0.0)
        self.assertEqual(snap_r["axes"]["throttle"]["norm"], 0.0)
        self.assertLess(snap_r["axes"]["roll"]["norm"], -0.49)
        self.assertEqual(snap_r["axes"]["pitch"]["norm"], 1.0)
        core.close()

    def test_all_14_rc_plus_buttons_persistence_and_wheel_detection(self) -> None:
        prof, ppath, _ = load_or_create_profile("SER_14", "DJI_RC_Plus", self.tmp_dir)
        prof2, _, is_new2 = load_or_create_profile("SER_14", "DJI_RC_Plus", self.tmp_dir)
        self.assertFalse(is_new2)

        rx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        rx.bind(("127.0.0.1", 0))
        rx.settimeout(1.0)
        port = rx.getsockname()[1]
        prof2["udp_port"] = port
        prof2["xbox_enabled"] = False

        core = RcBridgeCore("127.0.0.1", port)
        core.set_profile(prof2, ppath)
        core.set_connection(True, "SER_14", "DJI_RC_Plus")
        rx.recvfrom(8192)

        logcat_cases = [
            ("ACTION_KEY_GOHOME", "rth"),
            ("ACTION_KEY_PAUSE", "pause"),
            ("ACTION_KEY_C1", "c1"),
            ("ACTION_KEY_C2", "c2"),
            ("ACTION_KEY_FOCUS", "photo"),
            ("ACTION_KEY_RECORD", "rec"),
            ("ACTION_KEY_C3", "c3"),
            ("ACTION_KEY_FN", "fn"),
        ]
        all_cmds = ["rth", "pause", "c1", "c2", "photo", "rec", "c3", "fn", "l1", "l2", "l3", "r1", "r2", "r3"]
        for idx, (code, expected) in enumerate(logcat_cases):
            t_ev = 500.0 + idx
            self.assertTrue(core.handle_logcat_action(code, now=t_ev))
            pkt = json.loads(rx.recvfrom(8192)[0].decode("utf-8"))
            for c in all_cmds:
                self.assertEqual(bool(pkt["buttons"][c]), c == expected)
            snap = core.get_snapshot(now=t_ev + 0.05)
            for c in all_cmds:
                self.assertEqual(bool(snap["buttons"][c]), c == expected)

        gpio_cases = [
            ("KEY_F1", "l1"), ("KEY_F2", "l2"), ("KEY_F3", "l3"),
            ("KEY_F4", "r1"), ("KEY_F5", "r2"), ("KEY_F6", "r3"),
        ]
        for code, expected in gpio_cases:
            core.handle_event({"source": "gpio-keys", "type": "EV_KEY", "code": code, "value": "DOWN"})
            pkt = json.loads(rx.recvfrom(8192)[0].decode("utf-8"))
            snap = core.get_snapshot()
            for c in all_cmds:
                self.assertEqual(bool(pkt["buttons"][c]), c == expected)
                self.assertEqual(bool(snap["buttons"][c]), c == expected)
            # Ensure NO wheel axis is triggered by L1/L2/R1/R2 GPIO keys
            self.assertEqual(pkt["axes"]["gimbal_wheel"]["norm"], 0.0)
            self.assertEqual(pkt["axes"]["zoom_wheel"]["norm"], 0.0)
            core.handle_event({"source": "gpio-keys", "type": "EV_KEY", "code": code, "value": "UP"})
            rx.recvfrom(8192)

        wiz = AssignmentWizard([
            WizardStep("gimbal_wheel", "axis", "Actionnez MOLETTE NACELLE…"),
            WizardStep("zoom_wheel", "axis", "Actionnez MOLETTE ZOOM…"),
        ], cooldown_sec=0.0)
        wiz.start({"ABS_Z": 0, "ABS_RZ": 0})
        r_g = wiz.feed_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_Z", "value": 80}, {"ABS_Z": (0, 255)})
        self.assertIsNotNone(r_g)
        self.assertEqual(r_g["code"], "ABS_Z")
        r_z = wiz.feed_event({"source": "joystick", "type": "EV_ABS", "code": "ABS_RZ", "value": 6000}, {"ABS_RZ": (-32768, 32767)})
        self.assertIsNotNone(r_z)
        self.assertEqual(r_z["code"], "ABS_RZ")

        rx.close()
        core.close()

    def test_wheel_buttons_hold_speed_udp_and_disconnect_reset(self) -> None:
        prof, ppath, _ = load_or_create_profile("SER_WB", "DJI_RC_Plus", self.tmp_dir)
        rx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        rx.bind(("127.0.0.1", 0))
        rx.settimeout(1.0)
        port = rx.getsockname()[1]
        prof["udp_port"] = port
        prof["xbox_enabled"] = False
        prof["wheel_speed"] = 0.80
        # Assign a dedicated, non-conflicting key to gimbal_up
        prof["wheel_buttons"]["gimbal_up"] = {"source": "gpio-keys", "code": "KEY_F7"}

        core = RcBridgeCore("127.0.0.1", port)
        core.set_profile(prof, ppath)
        core.set_connection(True, "SER_WB", "DJI_RC_Plus")
        rx.recvfrom(8192)

        core.handle_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F7", "value": "DOWN"})
        pkt_u = json.loads(rx.recvfrom(8192)[0].decode("utf-8"))
        self.assertAlmostEqual(pkt_u["axes"]["gimbal_wheel"]["norm"], 0.80, places=5)
        # Ensure L1 is NOT triggered when gimbal_up uses its own key
        self.assertFalse(pkt_u["buttons"]["l1"])

        core.set_wheel_speed(0.40)
        self.assertAlmostEqual(core.get_snapshot()["axes"]["gimbal_wheel"]["norm"], 0.40, places=5)

        core.handle_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F7", "value": "UP"})
        pkt_rel = json.loads(rx.recvfrom(8192)[0].decode("utf-8"))
        self.assertEqual(pkt_rel["axes"]["gimbal_wheel"]["norm"], 0.0)

        core.set_connection(False)
        pkt_disc = json.loads(rx.recvfrom(8192)[0].decode("utf-8"))
        self.assertEqual(pkt_disc["axes"]["gimbal_wheel"]["norm"], 0.0)
        self.assertEqual(pkt_disc["axes"]["zoom_wheel"]["norm"], 0.0)

        rx.close()
        core.close()

    def test_fixed_14_button_table_replaces_other_sources_and_wizard_500ms(self) -> None:
        p_path = os.path.join(self.tmp_dir, "ser_rm700_dji_rc_plus.json")
        with open(p_path, "w", encoding="utf-8") as f:
            json.dump({
                "version": 5,
                "serial": "SER_RM700",
                "model": "DJI_RC_Plus",
                "buttons": {
                    "rth": {"source": "joystick", "code": "BTN_NORTH"},
                    "l1": {"source": "joystick", "code": "BTN_TL"},
                    "mode_switch": {"source": "joystick", "code": "BTN_START"},
                },
            }, f)

        prof, _, _ = load_or_create_profile("SER_RM700", "DJI_RC_Plus", self.tmp_dir)
        self.assertEqual(prof["version"], 6)
        self.assertIsNone(prof["buttons"]["mode_switch"])
        bdir = os.path.join(self.tmp_dir, "backups")
        self.assertTrue(os.path.isdir(bdir) and len(os.listdir(bdir)) >= 1)

        core = RcBridgeCore("127.0.0.1", 5005)
        core.set_profile(prof, p_path)
        core.set_connection(True, "SER_RM700", "DJI_RC_Plus")
        core.handle_event({"source": "joystick", "type": "EV_KEY", "code": "BTN_NORTH", "value": "DOWN"}, send_now=False)
        self.assertFalse(any(core.get_snapshot()["buttons"].values()))
        core.close()

        wiz = AssignmentWizard([
            WizardStep("l1", "button", "Actionnez L1…"),
            WizardStep("l2", "button", "Actionnez L2…"),
        ], cooldown_sec=0.50)
        wiz.start()
        self.assertIsNotNone(wiz.feed_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F1", "value": "DOWN"}, now=10.0))
        self.assertIsNone(wiz.feed_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F2", "value": "DOWN"}, now=10.2))
        self.assertIsNone(wiz.feed_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F1", "value": "UP"}, now=10.3))
        self.assertIsNone(wiz.feed_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F2", "value": "DOWN"}, now=10.6))
        rec2 = wiz.feed_event({"source": "gpio-keys", "type": "EV_KEY", "code": "KEY_F2", "value": "DOWN"}, now=10.85)
        self.assertIsNotNone(rec2)
        self.assertEqual(rec2["code"], "KEY_F2")

    def test_rc_manager_lock_blank_unknown_and_profile_isolation(self) -> None:
        # 1. Existing RC Plus profile locked -> never modified or migrated at startup
        rcp, rcp_path, _ = load_or_create_profile("SERIAL_TEST_01", "DJI_RC_Plus", self.tmp_dir)
        set_profile_locked(rcp_path, True)
        with open(rcp_path, "r", encoding="utf-8") as f:
            rcp_bytes_before = f.read()

        # Attempted overwrite without unlock must be refused
        tampered = dict(rcp)
        tampered["profile_name"] = "TAMPERED"
        self.assertFalse(save_profile(rcp_path, tampered))
        found_p, found_path = find_profile_by_serial("SERIAL_TEST_01", self.tmp_dir)
        self.assertEqual(found_path, rcp_path)
        self.assertEqual(found_p["profile_name"], rcp["profile_name"])

        # 2. Unknown RC: ADB without model reports empty string, find_profile_by_serial returns None
        devs_nomodel = parse_adb_devices("List of devices attached\nNEW_RC_999         device product:custom\n")
        self.assertEqual(devs_nomodel[0]["model"], "")
        unk_p, _ = find_profile_by_serial("NEW_RC_999", self.tmp_dir)
        self.assertIsNone(unk_p)

        # 3. Create blank profile for unknown RC (no RC Plus codes copied!) and calibrate from getevent -lp
        blank = create_blank_profile("NEW_RC_999", "", "Custom Radio")
        self.assertIsNone(blank["axes"]["yaw"])
        self.assertIsNone(blank["buttons"]["rth"])
        self.assertIsNone(blank["buttons"]["l1"])

        all_devs = parse_getevent_lp(
            'add device 1: /dev/input/event7\n  name:     "Generic USB Radio"\n  events:\n    ABS (0003): ABS_X : value 0, min -1024, max 1024\n    KEY (0001): BTN_A\n',
            include_all=True,
        )
        self.assertIn("/dev/input/event7", all_devs)
        self.assertEqual(all_devs["/dev/input/event7"].abs_ranges["ABS_X"], (-1024, 1024))

        new_path = os.path.join(self.tmp_dir, "new_rc_999_unknown.json")
        save_profile(new_path, blank, allow_locked=True)

        # Duplicate, rename, export, import, delete on new RC
        dup_d, dup_path = duplicate_profile(new_path, self.tmp_dir)
        self.assertIsNotNone(dup_d)
        ren_d = rename_profile(dup_path, "Custom Radio V2")
        self.assertEqual(ren_d["profile_name"], "Custom Radio V2")
        exp_file = os.path.join(self.tmp_dir, "export_custom.json")
        self.assertTrue(export_profile(dup_path, exp_file))
        imp_d, imp_path = import_profile(exp_file, self.tmp_dir)
        self.assertIsNotNone(imp_d)
        self.assertTrue(delete_profile(dup_path))
        self.assertTrue(delete_profile(imp_path))

        # 4. Verify locked RC Plus profile was NEVER modified byte-for-byte!
        with open(rcp_path, "r", encoding="utf-8") as f:
            rcp_bytes_after = f.read()
        self.assertEqual(rcp_bytes_before, rcp_bytes_after)

        # 5. Legacy v5 locked profile must NOT be migrated on load
        legacy_locked_path = os.path.join(self.tmp_dir, "ser_old_lock_dji_rc_plus.json")
        legacy_payload = json.dumps({
            "version": 5,
            "locked": True,
            "serial": "SER_OLD_LOCK",
            "model": "DJI_RC_Plus",
            "axes": {},
            "buttons": {"rth": {"source": "gpio-keys", "code": "KEY_F9"}},
            "wheel_buttons": {"gimbal_up": {"source": "gpio-keys", "code": "KEY_F1"}},
        }, indent=2)
        with open(legacy_locked_path, "w", encoding="utf-8") as f:
            f.write(legacy_payload)
        loaded_lock, _, _ = load_or_create_profile("SER_OLD_LOCK", "DJI_RC_Plus", self.tmp_dir)
        self.assertEqual(loaded_lock["version"], 5)
        with open(legacy_locked_path, "r", encoding="utf-8") as f:
            self.assertEqual(f.read(), legacy_payload)
        found_lock, _ = find_profile_by_serial("SER_OLD_LOCK", self.tmp_dir)
        self.assertEqual(found_lock["version"], 5)
        with open(legacy_locked_path, "r", encoding="utf-8") as f:
            self.assertEqual(f.read(), legacy_payload)

    def test_heartbeat_20hz_sends_packets_when_connected(self) -> None:
        import time as _t
        rx = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        rx.bind(("127.0.0.1", 0))
        rx.settimeout(0.5)
        port = rx.getsockname()[1]

        prof, ppath, _ = load_or_create_profile("SER_HB", "DJI_RC_Plus", self.tmp_dir)
        prof["udp_port"] = port
        prof["xbox_enabled"] = False

        core = RcBridgeCore("127.0.0.1", port)
        core.set_profile(prof, ppath)
        core.set_connection(True, "SER_HB", "DJI_RC_Plus")
        rx.recvfrom(8192) # drain initial connect packet

        core.start_heartbeat(20.0)
        _t.sleep(0.26)
        core.stop_heartbeat()

        count = 0
        while True:
            try:
                rx.recvfrom(8192)
                count += 1
            except socket.timeout:
                break
        rx.close()
        core.close()
        self.assertGreaterEqual(count, 3, f"Expected >=3 heartbeat packets in 0.26s at 20Hz, got {count}")

    def test_no_duplicate_codes_in_default_profile_and_migration(self) -> None:
        prof, ppath, _ = load_or_create_profile("SER_UNIQ", "DJI_RC_Plus", self.tmp_dir)
        seen = {}
        for section in ("buttons", "wheel_buttons"):
            for cmd, cfg in prof[section].items():
                if isinstance(cfg, dict):
                    pair = (cfg["source"], cfg["code"])
                    self.assertNotIn(pair, seen, f"Duplicate binding {pair} for {cmd} and {seen.get(pair)}")
                    seen[pair] = f"{section}.{cmd}"
        # Legacy unlocked profile with KEY_F1 duplicated in wheel_buttons gets deduplicated
        dup_path = os.path.join(self.tmp_dir, "ser_dup_dji_rc_plus.json")
        with open(dup_path, "w", encoding="utf-8") as f:
            json.dump({
                "version": 6,
                "locked": False,
                "serial": "SER_DUP",
                "model": "DJI_RC_Plus",
                "buttons": {"l1": {"source": "gpio-keys", "code": "KEY_F1"}},
                "wheel_buttons": {"gimbal_up": {"source": "gpio-keys", "code": "KEY_F1"}, "zoom_in": {"source": "gpio-keys", "code": "KEY_F8"}},
            }, f)
        migrated, _, _ = load_or_create_profile("SER_DUP", "DJI_RC_Plus", self.tmp_dir)
        self.assertEqual(migrated["buttons"]["l1"], {"source": "gpio-keys", "code": "KEY_F1"})
        self.assertIsNone(migrated["wheel_buttons"]["gimbal_up"])
        self.assertEqual(migrated["wheel_buttons"]["zoom_in"], {"source": "gpio-keys", "code": "KEY_F8"})


if __name__ == "__main__":
    unittest.main(verbosity=2)

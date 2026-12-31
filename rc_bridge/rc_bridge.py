"""RC Bridge — Standalone DJI RC Plus (joystick + gpio-keys) -> UDP JSON (127.0.0.1:5005) + optional Xbox 360."""
import argparse
import json
import sys
import threading
import time
import tkinter as tk
from tkinter import filedialog, messagebox, simpledialog, ttk

from adb_reader import AdbEventReader
from bridge_core import RcBridgeCore
from logcat_reader import AdbLogcatReader
from profiles import (
    create_blank_profile,
    create_default_profile,
    delete_profile,
    duplicate_profile,
    export_profile,
    find_profile_by_serial,
    import_profile,
    list_profiles,
    load_or_create_profile,
    profile_path_for,
    rename_profile,
    save_profile,
    set_profile_locked,
)
from wizard import AssignmentWizard


class RcBridgeApp:
    def __init__(self, root: tk.Tk, xbox_default: bool = False):
        self.root = root
        self.root.title("RC Bridge — DJI RC Plus (UDP 127.0.0.1:5005)")
        self.root.geometry("980x680")
        self.root.configure(bg="#0b121b")

        self.core = RcBridgeCore("127.0.0.1", 5005)
        self.reader = AdbEventReader()
        self.logcat = AdbLogcatReader()
        self.wizard = AssignmentWizard()
        self._xbox_default = xbox_default
        self._ui_lock = threading.Lock()
        self._status_msg = "En attente d'une radiocommande (ADB)…"
        self._wizard_done_msg = ""
        self._logcat_diag_lines: list[str] = []
        self._connected_serial = ""
        self._connected_model = ""
        self._pending_unknown_rc: Optional[tuple[str, str]] = None
        self._adding_new_rc = False
        self._mgr_win: Optional[tk.Toplevel] = None
        self._mgr_tree: Optional[ttk.Treeview] = None

        # Load a fallback profile at startup
        prof = create_default_profile("", "DJI_RC_Plus")
        prof["xbox_enabled"] = xbox_default
        self.core.set_profile(prof, "")

        self._build_ui()
        self.core.start_heartbeat(20.0)
        self.reader.start(self._on_adb_event, self._on_adb_status)
        self.logcat.start(self._on_logcat_action, self._on_logcat_diag)
        self.root.protocol("WM_DELETE_WINDOW", self.on_close)
        self._tick_ui()

    def _build_ui(self) -> None:
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("TFrame", background="#0b121b")
        style.configure("TLabel", background="#0b121b", foreground="#e6f1ff", font=("Segoe UI", 10))
        style.configure("Header.TLabel", background="#0b121b", foreground="#38bdf8", font=("Segoe UI", 11, "bold"))
        style.configure("TCheckbutton", background="#0b121b", foreground="#e6f1ff", font=("Segoe UI", 10))

        top = ttk.Frame(self.root, padding=10)
        top.pack(fill=tk.X)
        tk.Button(top, text="✕ Fermer", command=self.on_close, bg="#b91c1c", fg="white",
                  relief=tk.FLAT, padx=12, pady=4).pack(side=tk.RIGHT, padx=(10, 0))
        self.lbl_status = ttk.Label(top, text=self._status_msg, style="Header.TLabel")
        self.lbl_status.pack(side=tk.LEFT)
        self.lbl_udp = ttk.Label(top, text="UDP 127.0.0.1:5005 · 0 pkts")
        self.lbl_udp.pack(side=tk.RIGHT)

        ctrl_bar = ttk.Frame(self.root, padding=(10, 4))
        ctrl_bar.pack(fill=tk.X)
        self.var_xbox = tk.BooleanVar(value=self._xbox_default)
        self.chk_xbox = ttk.Checkbutton(ctrl_bar, text="Manette Xbox virtuelle (optionnel)", variable=self.var_xbox, command=self._toggle_xbox)
        self.chk_xbox.pack(side=tk.LEFT, padx=(0, 14))
        self.var_diag = tk.BooleanVar(value=True)
        ttk.Checkbutton(ctrl_bar, text="Diagnostic Logcat (KeyCodeListener)", variable=self.var_diag).pack(side=tk.LEFT, padx=(0, 14))
        ttk.Label(ctrl_bar, text="Vitesse nacelle/zoom:").pack(side=tk.LEFT, padx=(0, 4))
        self.var_wspeed = tk.DoubleVar(value=0.65)
        tk.Scale(ctrl_bar, from_=0.10, to=1.00, resolution=0.05, orient=tk.HORIZONTAL, variable=self.var_wspeed, command=self._on_wheel_speed, length=110, bg="#0b121b", fg="#e6f1ff", highlightthickness=0, troughcolor="#162231").pack(side=tk.LEFT, padx=(0, 12))
        self.lbl_xbox = ttk.Label(ctrl_bar, text="Xbox: Désactivée")
        self.lbl_xbox.pack(side=tk.LEFT, padx=(0, 16))
        self.lbl_profile = ttk.Label(ctrl_bar, text="Profil: (par défaut)")
        self.lbl_profile.pack(side=tk.RIGHT)
        tk.Button(ctrl_bar, text="Gestionnaire RC", command=self._open_rc_manager, bg="#0369a1", fg="white", relief=tk.FLAT, padx=10, pady=3).pack(side=tk.RIGHT, padx=(0, 10))

        # Wizard bar
        wiz_frame = tk.LabelFrame(self.root, text="Assistant d'attribution (joystick + gpio-keys)", bg="#101a27", fg="#38bdf8", padx=10, pady=8)
        wiz_frame.pack(fill=tk.X, padx=10, pady=6)
        self.lbl_wiz = tk.Label(wiz_frame, text="Cliquez sur « Démarrer l'assistant » pour attribuer sticks, molettes et boutons (RTH, Pause, Photo, REC, Modes, C1-C3, Fn).", bg="#101a27", fg="#fde047", font=("Segoe UI", 10, "bold"), anchor="w")
        self.lbl_wiz.pack(fill=tk.X)
        wbtns = tk.Frame(wiz_frame, bg="#101a27")
        wbtns.pack(fill=tk.X, pady=(6, 0))
        tk.Button(wbtns, text="Démarrer l'assistant", command=self._start_wizard, bg="#0284c7", fg="white", relief=tk.FLAT, padx=10, pady=4).pack(side=tk.LEFT, padx=(0, 8))
        self.btn_skip = tk.Button(wbtns, text="Passer (Sans signal)", command=self._skip_wizard_step, bg="#d97706", fg="white", relief=tk.FLAT, padx=10, pady=4, state=tk.DISABLED)
        self.btn_skip.pack(side=tk.LEFT, padx=(0, 8))
        self.btn_cancel = tk.Button(wbtns, text="Annuler", command=self._cancel_wizard, bg="#b91c1c", fg="white", relief=tk.FLAT, padx=10, pady=4, state=tk.DISABLED)
        self.btn_cancel.pack(side=tk.LEFT, padx=(0, 8))
        self.btn_save_lock = tk.Button(wbtns, text="Enregistrer et verrouiller", command=self._save_and_lock_rc, bg="#16a34a", fg="white", relief=tk.FLAT, padx=10, pady=4, state=tk.DISABLED)
        self.btn_save_lock.pack(side=tk.LEFT)

        # Middle: Live Sticks + Buttons + Raw Axes
        mid = ttk.Frame(self.root, padding=10)
        mid.pack(fill=tk.BOTH, expand=True)

        left = ttk.Frame(mid)
        left.pack(side=tk.LEFT, fill=tk.Y, padx=(0, 12))
        self.canvas = tk.Canvas(left, width=320, height=180, bg="#070d14", highlightthickness=1, highlightbackground="#1e3a5f")
        self.canvas.pack()
        self.lbl_axes_num = tk.Label(left, text="", bg="#0b121b", fg="#cbd5e1", font=("Consolas", 9), justify=tk.LEFT, anchor="w")
        self.lbl_axes_num.pack(fill=tk.X, pady=(6, 0))

        right = ttk.Frame(mid)
        right.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        ttk.Label(right, text="Boutons attribués (test en direct)", style="Header.TLabel").pack(anchor="w")
        btn_grid = tk.Frame(right, bg="#0b121b")
        btn_grid.pack(fill=tk.X, pady=6)
        self.btn_pills: dict[str, tk.Label] = {}
        for idx, bname in enumerate(["rth", "pause", "photo", "rec", "mode_switch", "c1", "c2", "c3", "fn", "l1", "l2", "l3", "r1", "r2", "r3"]):
            lbl = tk.Label(btn_grid, text=bname.upper(), width=12, pady=5, bg="#162231", fg="#94a3b8", font=("Segoe UI", 9, "bold"))
            lbl.grid(row=idx // 5, column=idx % 5, padx=4, pady=4)
            self.btn_pills[bname] = lbl

        self.lbl_last_btn = tk.Label(right, text="Dernier bouton reçu : (aucun)", bg="#0b121b", fg="#38bdf8", font=("Consolas", 9), anchor="w")
        self.lbl_last_btn.pack(fill=tk.X, pady=(0, 4))

        ttk.Label(right, text="Événements bruts getevent (joystick & gpio-keys)", style="Header.TLabel").pack(anchor="w", pady=(8, 2))
        self.txt_events = tk.Text(right, height=5, bg="#070d14", fg="#7dd3fc", font=("Consolas", 9), state=tk.DISABLED, relief=tk.FLAT)
        self.txt_events.pack(fill=tk.BOTH, expand=True)

        ttk.Label(right, text="Diagnostic Logcat — KeyCodeListener (heure + button >> true / ACTION_KEY_xxx)", style="Header.TLabel").pack(anchor="w", pady=(6, 2))
        self.txt_logcat = tk.Text(right, height=5, bg="#070d14", fg="#fde047", font=("Consolas", 8), state=tk.DISABLED, relief=tk.FLAT)
        self.txt_logcat.pack(fill=tk.BOTH, expand=True)

        ttk.Label(self.root, text="Dernier paquet UDP JSON (127.0.0.1:5005)", style="Header.TLabel").pack(anchor="w", padx=10)
        self.lbl_json = tk.Label(self.root, text="{}", bg="#070d14", fg="#86efac", font=("Consolas", 8), anchor="w", justify=tk.LEFT, wraplength=950, padx=8, pady=6)
        self.lbl_json.pack(fill=tk.X, padx=10, pady=(2, 10))

    def _on_adb_status(self, status: str, serial: str, model: str) -> None:
        if status == "connected":
            self._connected_serial = serial
            self._connected_model = model
            model_txt = model if model else "Modèle non lisible par ADB"
            prof, ppath = find_profile_by_serial(serial)
            if prof is not None:
                self.core.set_profile(prof, ppath)
                self.var_wspeed.set(float(prof.get("wheel_speed", 0.65)))
                self.core.set_connection(True, serial, model_txt)
                self.logcat.set_device(True, serial)
                devs = ", ".join(f"{d.source_kind}:{d.path}" for d in self.reader.device_map.values())
                lock_tag = "🔒" if bool(prof.get("locked", False)) else "🔓"
                msg = f"RC connectée : {model_txt} ({serial}) {lock_tag} [{devs}]"
            else:
                # Unknown RC: do NOT copy RC Plus codes; propose blank profile addition on UI thread
                blank = create_blank_profile(serial, model)
                self.core.set_profile(blank, "")
                self.core.set_connection(True, serial, model_txt)
                self.logcat.set_device(True, serial)
                with self._ui_lock:
                    self._pending_unknown_rc = (serial, model)
                msg = f"RC inconnue détectée : {model_txt} ({serial}) — profil vide (ajout requis)"
        elif status == "unauthorized":
            self._connected_serial = ""
            self._connected_model = ""
            self.core.set_connection(False)
            self.logcat.set_device(False)
            msg = "Autorisation USB requise sur l'écran de la RC"
        elif status == "error":
            self._connected_serial = ""
            self._connected_model = ""
            self.core.set_connection(False)
            self.logcat.set_device(False)
            msg = f"Erreur ADB : {self.reader.last_error}"
        else:
            self._connected_serial = ""
            self._connected_model = ""
            self.core.set_connection(False)
            self.logcat.set_device(False)
            msg = "RC non détectée — branchez une radiocommande en USB (ADB)"
        with self._ui_lock:
            self._status_msg = msg

    def _on_adb_event(self, ev: dict) -> None:
        if self.wizard.active:
            ranges = {}
            dev_info = self.reader.device_map.get(ev.get("device", ""))
            if dev_info:
                ranges = dev_info.abs_ranges
            rec = self.wizard.feed_event(ev, ranges)
            if rec is not None and not self.wizard.active:
                prof = self.wizard.apply_to_profile(dict(self.core.profile))
                if self.core.profile_path:
                    save_profile(self.core.profile_path, prof)
                self.core.set_profile(prof, self.core.profile_path)
                with self._ui_lock:
                    self._wizard_done_msg = self.wizard.summary_text()
        self.core.handle_event(ev)

    def _on_logcat_diag(self, parsed: dict) -> None:
        if not self.var_diag.get():
            return
        now_s = time.strftime("%H:%M:%S") + f".{int((time.time() % 1.0) * 1000):03d}"
        tag = "[BTN=true] " if parsed.get("is_button_true") else ("[ACTION]   " if parsed.get("action_code") else "           ")
        entry = f"[{now_s}] {tag}{parsed.get('raw', '')}"
        with self._ui_lock:
            self._logcat_diag_lines.append(entry)
            if len(self._logcat_diag_lines) > 30:
                self._logcat_diag_lines = self._logcat_diag_lines[-30:]

    def _on_logcat_action(self, code: str, _parsed: dict) -> None:
        if self.wizard.active:
            ev = {"source": "logcat", "type": "EV_KEY", "code": code, "value": "DOWN"}
            rec = self.wizard.feed_event(ev)
            if rec is not None and not self.wizard.active:
                prof = self.wizard.apply_to_profile(dict(self.core.profile))
                if self.core.profile_path:
                    save_profile(self.core.profile_path, prof)
                self.core.set_profile(prof, self.core.profile_path)
                with self._ui_lock:
                    self._wizard_done_msg = self.wizard.summary_text()
        self.core.handle_logcat_action(code)

    def _on_wheel_speed(self, val: str) -> None:
        sp = float(val)
        self.core.set_wheel_speed(sp)
        if self.core.profile_path:
            self.core.profile["wheel_speed"] = sp
            save_profile(self.core.profile_path, self.core.profile)

    def _toggle_xbox(self) -> None:
        want = bool(self.var_xbox.get())
        ok = self.core.set_xbox_enabled(want)
        if not ok:
            self.var_xbox.set(False)
        if self.core.profile_path:
            self.core.profile["xbox_enabled"] = bool(self.var_xbox.get())
            save_profile(self.core.profile_path, self.core.profile)

    def _start_wizard(self) -> None:
        if bool(self.core.profile.get("locked", False)):
            messagebox.showwarning("Profil verrouillé", "Ce profil est verrouillé. Déverrouillez-le dans le Gestionnaire RC avant de le recalibrer.")
            return
        self._wizard_done_msg = ""
        self.wizard.start(self.core.raw_axes)

    def _skip_wizard_step(self) -> None:
        self.wizard.skip_no_signal()
        if not self.wizard.active:
            prof = self.wizard.apply_to_profile(dict(self.core.profile))
            if self.core.profile_path:
                save_profile(self.core.profile_path, prof)
            self.core.set_profile(prof, self.core.profile_path)
            self._wizard_done_msg = self.wizard.summary_text() + " — Testez en direct puis cliquez « Enregistrer et verrouiller »."

    def _cancel_wizard(self) -> None:
        self.wizard.cancel()
        self._adding_new_rc = False
        self.reader.set_read_all_devices(False)
        self._wizard_done_msg = "Assistant annulé."

    def _save_and_lock_rc(self) -> None:
        prof = dict(self.core.profile)
        ppath = self.core.profile_path
        if not ppath:
            ppath = profile_path_for(str(prof.get("serial", self._connected_serial)), str(prof.get("model", self._connected_model)))
        prof["locked"] = True
        save_profile(ppath, prof, allow_locked=True)
        self.core.set_profile(prof, ppath)
        self._adding_new_rc = False
        self.reader.set_read_all_devices(False)
        self.btn_save_lock.config(state=tk.DISABLED)
        self._wizard_done_msg = f"🔒 Profil enregistré et verrouillé : {ppath}"
        self._refresh_mgr_tree()

    def _start_add_new_rc(self, serial: str = "", model: str = "") -> None:
        ser = serial or self._connected_serial or f"rc_{int(time.time())}"
        mod = model or self._connected_model
        mod_disp = mod if mod else "Modèle non lisible par ADB"
        name = simpledialog.askstring("Nouvelle radiocommande", f"Nom du profil (Série: {ser}, {mod_disp}) :", initialvalue=f"{mod or 'RC'} ({ser})")
        if not name:
            return
        blank = create_blank_profile(ser, mod, name)
        ppath = profile_path_for(ser, mod)
        save_profile(ppath, blank, allow_locked=True)
        self._adding_new_rc = True
        self.reader.set_read_all_devices(True)
        self.core.set_profile(blank, ppath)
        self._wizard_done_msg = ""
        self.wizard.start(self.core.raw_axes)
        self.btn_save_lock.config(state=tk.NORMAL)
        self._refresh_mgr_tree()

    def _open_rc_manager(self) -> None:
        if self._mgr_win is not None and self._mgr_win.winfo_exists():
            self._mgr_win.lift()
            self._refresh_mgr_tree()
            return
        win = tk.Toplevel(self.root)
        win.title("Gestionnaire de radiocommandes")
        win.geometry("760x380")
        win.configure(bg="#0b121b")
        self._mgr_win = win

        cols = ("name", "model", "serial", "state", "lock")
        tree = ttk.Treeview(win, columns=cols, show="headings", height=10)
        for c, h, w in [("name", "Nom", 200), ("model", "Modèle", 140), ("serial", "N° de série", 150), ("state", "État", 110), ("lock", "Verrouillage", 110)]:
            tree.heading(c, text=h)
            tree.column(c, width=w)
        tree.pack(fill=tk.BOTH, expand=True, padx=10, pady=10)
        self._mgr_tree = tree

        bf = tk.Frame(win, bg="#0b121b")
        bf.pack(fill=tk.X, padx=10, pady=(0, 10))
        for txt, cmd, bg in [
            ("Choisir", self._mgr_choose, "#0284c7"),
            ("Ajouter une nouvelle RC", lambda: self._start_add_new_rc(), "#16a34a"),
            ("Verrouiller / Déverrouiller", self._mgr_toggle_lock, "#d97706"),
            ("Renommer", self._mgr_rename, "#334155"),
            ("Recalibrer", self._mgr_recal, "#0369a1"),
            ("Dupliquer", self._mgr_duplicate, "#334155"),
            ("Supprimer", self._mgr_delete, "#b91c1c"),
            ("Exporter", self._mgr_export, "#334155"),
            ("Importer", self._mgr_import, "#334155"),
        ]:
            tk.Button(bf, text=txt, command=cmd, bg=bg, fg="white", relief=tk.FLAT, padx=8, pady=4).pack(side=tk.LEFT, padx=3)
        self._refresh_mgr_tree()

    def _refresh_mgr_tree(self) -> None:
        if self._mgr_tree is None or not self._mgr_tree.winfo_exists():
            return
        for item in self._mgr_tree.get_children():
            self._mgr_tree.delete(item)
        for ppath, pd in list_profiles():
            ser = str(pd.get("serial", ""))
            mod = str(pd.get("model", "")) or "Modèle non lisible par ADB"
            conn = "Connectée" if (self.core.connected and ser and ser == self._connected_serial) else "Déconnectée"
            lock_s = "🔒 Verrouillé" if bool(pd.get("locked", False)) else "🔓 Déverrouillé"
            self._mgr_tree.insert("", tk.END, iid=ppath, values=(pd.get("profile_name", ""), mod, ser, conn, lock_s))

    def _mgr_selected_path(self) -> str:
        if self._mgr_tree is None:
            return ""
        sel = self._mgr_tree.selection()
        return sel[0] if sel else ""

    def _mgr_choose(self) -> None:
        ppath = self._mgr_selected_path()
        if not ppath:
            return
        for p, pd in list_profiles():
            if p == ppath:
                self.core.set_profile(pd, p)
                self.var_wspeed.set(float(pd.get("wheel_speed", 0.65)))
                self._refresh_mgr_tree()
                return

    def _mgr_toggle_lock(self) -> None:
        ppath = self._mgr_selected_path()
        if not ppath:
            return
        for p, pd in list_profiles():
            if p == ppath:
                was_locked = bool(pd.get("locked", False))
                if was_locked:
                    if not messagebox.askyesno("Déverrouiller le profil", f"Déverrouiller « {pd.get('profile_name', '')} » ?\nCela autorise la modification et la recalibration."):
                        return
                updated = set_profile_locked(ppath, not was_locked)
                if updated and ppath == self.core.profile_path:
                    self.core.set_profile(updated, ppath)
                self._refresh_mgr_tree()
                return

    def _mgr_rename(self) -> None:
        ppath = self._mgr_selected_path()
        if not ppath:
            return
        nn = simpledialog.askstring("Renommer le profil", "Nouveau nom :")
        if not nn:
            return
        res = rename_profile(ppath, nn)
        if res is None:
            messagebox.showwarning("Profil verrouillé", "Déverrouillez d'abord ce profil pour le renommer.")
            return
        if ppath == self.core.profile_path:
            self.core.set_profile(res, ppath)
        self._refresh_mgr_tree()

    def _mgr_recal(self) -> None:
        self._mgr_choose()
        self._start_wizard()

    def _mgr_duplicate(self) -> None:
        ppath = self._mgr_selected_path()
        if not ppath:
            return
        duplicate_profile(ppath)
        self._refresh_mgr_tree()

    def _mgr_delete(self) -> None:
        ppath = self._mgr_selected_path()
        if not ppath:
            return
        if not messagebox.askyesno("Supprimer le profil", "Supprimer ce profil de radiocommande (une copie de sauvegarde sera conservée) ?"):
            return
        if not delete_profile(ppath):
            messagebox.showwarning("Profil verrouillé", "Déverrouillez d'abord ce profil avant de le supprimer.")
            return
        self._refresh_mgr_tree()

    def _mgr_export(self) -> None:
        ppath = self._mgr_selected_path()
        if not ppath:
            return
        dest = filedialog.asksaveasfilename(defaultextension=".json", filetypes=[("JSON", "*.json")], initialfile=ppath.split("\\")[-1])
        if dest:
            export_profile(ppath, dest)

    def _mgr_import(self) -> None:
        src = filedialog.askopenfilename(filetypes=[("JSON", "*.json")])
        if src:
            imp, _ = import_profile(src)
            if imp is None:
                messagebox.showerror("Import invalide", "Fichier de profil radiocommande invalide.")
            self._refresh_mgr_tree()

    def _tick_ui(self) -> None:
        snap = self.core.get_snapshot()
        with self._ui_lock:
            st_msg = self._status_msg
            wdone = self._wizard_done_msg
            unk = self._pending_unknown_rc
            self._pending_unknown_rc = None
        if unk is not None:
            u_ser, u_mod = unk
            u_mod_lbl = u_mod if u_mod else "Modèle non lisible par ADB"
            if messagebox.askyesno("Nouvelle radiocommande", f"Radiocommande inconnue détectée :\nSérie : {u_ser}\nModèle : {u_mod_lbl}\n\nCréer un profil vierge et lancer l'assistant ?"):
                self._start_add_new_rc(u_ser, u_mod)
        if not self.wizard.active and self._adding_new_rc:
            self.btn_save_lock.config(state=tk.NORMAL)
        self.lbl_status.config(text=st_msg)
        self.lbl_udp.config(text=f"UDP 127.0.0.1:5005 · {snap['packets_sent']} pkts")
        self.lbl_xbox.config(text=f"Xbox: {snap['xbox_status']}")
        self.var_xbox.set(bool(snap["xbox_enabled"]))
        self.lbl_profile.config(text=f"Profil: {self.core.profile_path or '(aucun)'}")

        st = self.wizard.current_step()
        if st is not None:
            if self.wizard.is_waiting_cooldown():
                self.lbl_wiz.config(text=f"Étape {self.wizard.index + 1}/{len(self.wizard.steps)} — Relâchez et patientez 500 ms…")
            else:
                self.lbl_wiz.config(text=f"Étape {self.wizard.index + 1}/{len(self.wizard.steps)} — {st.prompt}")
            self.btn_skip.config(state=tk.NORMAL)
            self.btn_cancel.config(state=tk.NORMAL)
        else:
            self.btn_skip.config(state=tk.DISABLED)
            self.btn_cancel.config(state=tk.DISABLED)
            if wdone:
                self.lbl_wiz.config(text=wdone)

        self._draw_sticks(snap["axes"])
        ax_lines = [f"{k:12s}: raw={v.get('raw', 0):6d}  norm={v.get('norm', 0.0):+.5f}" for k, v in snap["axes"].items()]
        raw_str = "  ".join(f"{rk}={rv}" for rk, rv in sorted(snap["raw_axes"].items()))
        self.lbl_axes_num.config(text="\n".join(ax_lines) + ("\nBruts: " + raw_str if raw_str else ""))

        for bname, lbl in self.btn_pills.items():
            on = bool(snap["buttons"].get(bname, False))
            lbl.config(bg="#16a34a" if on else "#162231", fg="#ffffff" if on else "#94a3b8")

        lb = snap.get("last_button", {})
        if lb.get("code"):
            tgt = lb.get("cmd") or "(non attribué)"
            self.lbl_last_btn.config(text=f"Dernier bouton reçu : [{lb.get('source')}] {lb.get('code')}  →  {tgt}")
        else:
            self.lbl_last_btn.config(text="Dernier bouton reçu : (aucun)")

        ev_lines = [f"[{e.get('source')}] {e.get('type')} {e.get('code')} = {e.get('value')}" for e in snap["recent_events"]]
        self.txt_events.config(state=tk.NORMAL)
        self.txt_events.delete("1.0", tk.END)
        self.txt_events.insert(tk.END, "\n".join(ev_lines))
        self.txt_events.config(state=tk.DISABLED)

        with self._ui_lock:
            lc_lines = list(self._logcat_diag_lines)
        self.txt_logcat.config(state=tk.NORMAL)
        self.txt_logcat.delete("1.0", tk.END)
        self.txt_logcat.insert(tk.END, "\n".join(lc_lines))
        self.txt_logcat.see(tk.END)
        self.txt_logcat.config(state=tk.DISABLED)

        if snap["last_packet"]:
            self.lbl_json.config(text=json.dumps(snap["last_packet"], ensure_ascii=False)[:320])

        self.root.after(40, self._tick_ui)

    def _draw_sticks(self, axes: dict) -> None:
        self.canvas.delete("all")
        lx = float(axes.get("yaw", {}).get("norm", 0.0))
        ly = float(axes.get("throttle", {}).get("norm", 0.0))
        rx = float(axes.get("roll", {}).get("norm", 0.0))
        ry = float(axes.get("pitch", {}).get("norm", 0.0))
        for cx, cy, vx, vy, title in [(85, 85, lx, ly, "GAUCHE (Yaw/Gaz)"), (235, 85, rx, ry, "DROIT (Roll/Pitch)")]:
            r = 58
            self.canvas.create_oval(cx - r, cy - r, cx + r, cy + r, outline="#334155", width=2)
            self.canvas.create_line(cx - r, cy, cx + r, cy, fill="#1e293b")
            self.canvas.create_line(cx, cy - r, cx, cy + r, fill="#1e293b")
            px = cx + vx * (r - 8)
            py = cy - vy * (r - 8)
            self.canvas.create_oval(px - 7, py - 7, px + 7, py + 7, fill="#38bdf8", outline="")
            self.canvas.create_text(cx, cy + r + 16, text=title, fill="#94a3b8", font=("Segoe UI", 8))

    def on_close(self) -> None:
        self.logcat.stop()
        self.reader.stop()
        self.core.close()
        self.root.destroy()


def run_headless(xbox_default: bool = False) -> None:
    core = RcBridgeCore("127.0.0.1", 5005)
    reader = AdbEventReader()
    logcat = AdbLogcatReader()
    prof = create_default_profile("", "DJI_RC_Plus")
    prof["xbox_enabled"] = xbox_default
    core.set_profile(prof, "")

    def on_status(st: str, serial: str, model: str) -> None:
        if st == "connected":
            p, path, _ = load_or_create_profile(serial, model)
            p["xbox_enabled"] = xbox_default
            core.set_profile(p, path)
            core.set_connection(True, serial, model)
            logcat.set_device(True, serial)
            print(f"[RC Bridge] Connecté: {model} ({serial}) -> {path}", flush=True)
        else:
            core.set_connection(False)
            logcat.set_device(False)
            print(f"[RC Bridge] Statut: {st}", flush=True)

    reader.start(core.handle_event, on_status)
    logcat.start(lambda code, _p: core.handle_logcat_action(code))
    core.start_heartbeat(20.0)
    print("[RC Bridge] Mode headless actif -> UDP 127.0.0.1:5005 (Ctrl+C pour arrêter)", flush=True)
    try:
        while True:
            time.sleep(0.5)
    except KeyboardInterrupt:
        pass
    finally:
        logcat.stop()
        reader.stop()
        core.close()


def main() -> None:
    parser = argparse.ArgumentParser(description="RC Bridge — DJI RC Plus -> UDP JSON (127.0.0.1:5005)")
    parser.add_argument("--headless", action="store_true", help="Lancer sans interface graphique")
    parser.add_argument("--xbox", action="store_true", help="Activer la manette Xbox 360 virtuelle")
    args = parser.parse_args()

    if args.headless:
        run_headless(xbox_default=args.xbox)
        return

    root = tk.Tk()
    RcBridgeApp(root, xbox_default=args.xbox)
    root.attributes("-fullscreen", True)
    root.bind("<Escape>", lambda e: root.attributes("-fullscreen", False))
    root.mainloop()


if __name__ == "__main__":
    main()

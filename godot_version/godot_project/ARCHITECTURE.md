# Architecture Technique — Enterprise Drone Simulator (Godot 4.3)

## Moteur & Rendu
- **Physique** : **Jolt Physics (`addons/godot-jolt`)** à **240 Hz** (`physics_ticks_per_second = 240`).
- **Rendu** : **Forward+** avec préréglages **`Bas` / `Moyen` / `Ultra`**, occlusion culling et panneau **`graphics_panel.gd`** (persistance `user://graphics_panel.cfg`, traduit `EN / FR / AR`, ouvert directement depuis **Paramètres** dans `main.gd`).

## Modules principaux (`godot_version/godot_project/scripts/`)
| Module | Rôle |
|---|---|
| `drone_data.gd` | Fiches techniques drones (`Mavic 3 / 3E / 3T / M30T / M350 RTK`), conversion GPS, grilles de mission, palettes thermiques |
| `flight_physics.gd` | Dynamique quadrotor 240 Hz (`M1–M4`, latence `tau_m`, masse + charge utile, traînée 3 axes, `IGE`, `VRS`, vent/turbulences, batterie thermique) et PID en cascade (`resources/pid/*.tres`) |
| `pid_profile.gd` / `nav_hold_config.gd` / `drone_physics_config.gd` / `battery_config.gd` | Ressources de configuration PID, maintien position/altitude, physique et batterie |
| `sensors.gd` | Modèles IMU, baromètre, GPS/GNSS, RTK, compas |
| `damage_system.gd` | Santé par pièce, énergie d’impact, dégradation moteurs et crash |
| `drone_builder.gd` | Modèles 3D des drones, formes composées `CollisionShape3D`, import `.GLB/.GLTF` |
| `world_builder.gd` / `world_zones.gd` / `world_expansion.gd` / `world_instancing.gd` / `world_props_catalog.gd` / `world_fx.gd` | Monde 1200 m × 1200 m, terrain `HeightMapShape3D`, obstacles statiques/animés (`AnimatableBody3D` y compris pales d’éoliennes, véhicules, bus, cycliste), végétation `MultiMesh` avec collisions partagées (arbres/rochers/panneaux), câbles caténaires segmentés, tunnels franchissables |
| `graphics_panel.gd` | Panneau de réglages graphiques (`quality`, `fps`, `scale`, `window`, `vsync`, `blur`, `dof`), persistance `user://graphics_panel.cfg`, `EN / FR / AR` |
| `input_rc.gd` / `rc_profile.gd` / `rc_plus_bridge.gd` / `rc_bridge_receiver.gd` / `rc_stream_server.gd` | Clavier/souris, manettes, pont RC Plus (`tools/rcplus_xbox.py`), récepteur UDP `127.0.0.1:5005` et serveur HTTP `127.0.0.1:8080` *(fonctions matérielles RC : **non testées avec matériel**)* |
| `dji_rc_hud.gd` / `rc_frame_overlay.gd` / `flight_screen_ui.gd` / `pilot_hud.gd` | Interface DJI Pilot 2 et radiocommande interactive |
| `school_data.gd` / `school_eval.gd` / `school_ui.gd` / `virtual_instructor.gd` | École de pilotage (`data/school/*.json`) et évaluations |
| `database.gd` | Base JSON multi-pilotes (`user://drone_sim_db.json`) |
| `i18n.gd` | Traductions `EN / FR / AR` |
| `audio_fx.gd` | Synthèse audio procédurale hors ligne |
| `main.gd` | Orchestrateur principal, raccourcis (`F3` PID, `F10` debug collisions, `F11` plein écran), éditeur de scénarios |

## Dossier `rc_bridge/` (Python)
- `adb_reader.py`, `logcat_reader.py`, `bridge_core.py`, `profiles.py`, `wizard.py`, `rc_bridge.py` — protocole documenté dans `rc_bridge/PROTOCOL.md`.
- `rc_bridge/profiles/` est exclu du dépôt (profils privés et numéros de série).

## Tests automatisés
- **Godot** (`godot_version/godot_project/tests/`) : `run_tests.gd`, `test_collisions.gd`, `test_flight_dynamics.gd`, `test_nav_hold.gd`, `test_stability_controller.gd`, `test_battery_system.gd`.
- **Python** (`rc_bridge/tests/`) : `test_rc_bridge.py` (événements simulés en dossier temporaire).

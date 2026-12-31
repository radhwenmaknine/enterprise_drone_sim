# Architecture Technique — Enterprise Drone Simulator (Godot 4.3)

## Moteur & Rendu
- **Physique** : **Jolt Physics (`godot-jolt v0.14.0-stable`)** à **240 Hz** (`physics_ticks_per_second = 240`, `max_physics_steps_per_frame = 8`).
- **Rendu** : **Forward+** avec **occlusion culling**, préréglages **`BAS` / `MOYEN` / `ULTRA`** (SDFGI, SSAO, brouillard volumétrique, glow, MSAA 2×/4×).

## Modules (`scripts/`)
| Module | Rôle |
|---|---|
| `drone_data.gd` | Fiches techniques officielles DJI (`Mavic 3 / 3E / 3T / M30T / M350 RTK`), conversion GPS, générateur grille / double-grille Crosshatch, palettes thermiques |
| `flight_physics.gd` | Dynamique quadrotor : poussée/couple moteur par moteur (`M1–M4`), latence `tau_m`, saturation RPM, masse + charge utile, inertie, traînée 3 axes, effet de sol (`IGE`), `VRS`, vent/rafales/turbulences 3D, batterie thermique (`R_int(T)` + chute de tension + échauffement `I²R`), PID en cascade (`Cine` / `Normal` / `Sport` / `ATTI`) |
| `sensors.gd` | Capteurs réalistes bruités et dérivants : **IMU**, **Baromètre**, **GPS/GNSS**, **RTK** (`FIX/FLOAT/GPS 3D`), **Compas** (interférence magnétique près du poste HT) |
| `damage_system.gd` | Santé par pièce (`body`, `gimbal`, `arm_0..3`, `prop_0..3`), énergie d'impact `E = ½ m v²`, dégradation moteur → crash |
| `drone_builder.gd` | Modèles 3D + formes composées `CollisionShape3D` (corps, 4 bras, 4 hélices, nacelle) + import `.GLB/.GLTF` |
| `world_builder.gd` | Terrain texturé, `StaticBody3D` colliders, végétation instanciée `MultiMeshInstance3D` (LOD `visibility_range_end`), câbles caténaires, éoliennes, SUV, D-RTK 2, NFZ, Thermique IR |
| `input_rc.gd` | Clavier, Xbox, **`VID_0810` (`R=Ax5, P=Ax2 INV`)**, wizard auto-calibration 2 étapes, vibrations haptiques |
| `dji_rc_hud.gd` | DJI RC interactive (`RC` / `PRO` / `PLUS`) |
| `database.gd` | Base JSON multi-pilotes (`user://drone_sim_db.json`), historique, notes moniteur, certificat HTML/PDF, export CSV |
| `academy_data.gd` | Parcours `L1–L12` Débutant → Pro |
| `audio_fx.gd` | Synthé audio procédural hors ligne |
| `i18n.gd` | Traductions `EN / FR / AR` |
| `main.gd` | Orchestrateur principal, HUD DJI Pilot 2, mode `MONITEUR` (`I`) |

## Valeurs Officielles DJI vs Estimées
- **Officielles DJI** : masse à vide (`mass_kg`), tension cellules (`4S/6S/12S`), autonomie max (`battery_min`), vitesse max `C/N/S`, zoom max, portée LRF (`M30T: 1200m`, `M350: 1800m`), résistance au vent.
- **`[ESTIMÉ]`** *(signalé dans `flight_physics.gd`)* : moments d'inertie `Ixx/Iyy/Izz`, coefficients `k_T` / `k_Q`, constante moteur `tau_m`, traînée `cd_xy / cd_z`, résistance interne `R_int`, puissance `W/N`.

## Tests Automatisés
Lancer en ligne de commande :
```bat
tools\godot\Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/run_tests.gd
```

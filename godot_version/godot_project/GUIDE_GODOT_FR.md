# Guide Complet Godot 4.3 (Français) — Enterprise Drone Simulator

Le projet principal **Godot 4.3 (Forward+ / Jolt 240 Hz)** se trouve dans le dossier relatif :
`godot_version/godot_project/`

Il fonctionne hors ligne (sans connexion Internet ni serveur externe) et comprend :
- **5 drones** (`Mavic 3`, `Mavic 3E`, `Mavic 3T`, `Matrice 30T`, `Matrice 350 RTK` avec charges utiles `H20T` / `H30T` / `L2`) + **import `.GLB`/`.GLTF`**.
- **DJI RC interactive** à l’écran (`RC` / `PRO` / `PLUS`) + **clavier/souris** + **manettes Xbox / USB** *(prise en charge matérielle DJI RC réelle : **non testée avec matériel** dans cette révision)*.
- **Monde 3D multi-zones (1200 m × 1200 m)** : ferme solaire, poste HT, entrepôt et cheminée, grue, forêt SAR, éoliennes (pales animées), pont viaduc, zone urbaine, port, carrière, feu de forêt, aérodrome, centre-ville, raffinerie, hub logistique, barrage alpin, stade, végétation `MultiMeshInstance3D` et tunnels franchissables.
- **Capteurs & environnement** : Thermique IR (`Ironbow` / `White Hot` / `Black Hot`), LRF, LiDAR L2, phare, pluie, nuit/heure dorée/brouillard, POI Orbit, GPS/baro/compas/IMU.
- **École de pilotage & missions** : modules théoriques, exercices pratiques, check-lists, badges, réglementation (`data/school/*.json`), mode Moniteur (`I`), grilles de survol, exports `.CSV` / `.KML` / rapport HTML, replay.
- **Langues** : `EN / FR / AR` (y compris le panneau **Graphismes** accessible directement depuis **Paramètres → Graphismes**).

---

## 1. Lancement rapide
- Depuis la racine du dépôt, double-cliquez sur `START_SIMULATOR.bat`, **ou**
- Ouvrez `godot_version/godot_project/project.godot` dans **Godot 4.3 (Standard)** puis appuyez sur **`F5`**.

> Les binaires portables (`godot_version/tools/godot/`, `web_version/tools/node/`, `godot_version/redist/`, `tools/rcplus_xbox.exe`) ne sont **pas** inclus dans le dépôt GitHub. Installez Godot 4.3 localement après un `git clone`.

## 2. Moteur de rendu & physique
- **Rendu** : **Forward+** avec préréglages **`Bas` / `Moyen` / `Ultra`**.
- **Physique** : **Jolt Physics (`addons/godot-jolt`)** à **240 Hz** (`physics_ticks_per_second = 240`).
- **Réglages graphiques** : enregistrés dans `user://graphics_panel.cfg` (qualité, limite FPS, résolution 3D, fenêtre/plein écran, VSync, flou de mouvement, profondeur de champ). Un fichier absent ou corrompu revient aux valeurs par défaut sans plantage.

## 3. RC Bridge & `rcplus_xbox.exe` *(non testé avec matériel)*
- **RC Bridge Python** (`rc_bridge/`) : lit `getevent` / `logcat` via ADB et envoie un flux UDP JSON sur `127.0.0.1:5005` (reçu par `scripts/rc_bridge_receiver.gd`, format décrit dans `rc_bridge/PROTOCOL.md`).
- **Flux HTTP DJI Pilot 2** (`scripts/rc_stream_server.gd`) : écoute sur `127.0.0.1:8080` *(la version Web legacy utilise désormais le port `8081` pour éviter tout conflit)*.
- **Profils matériels** : `rc_bridge/profiles/` est exclu du dépôt (aucun numéro de série réel). Un profil verrouillé n’est jamais migré ni modifié automatiquement.
- **`rcplus_xbox.exe`** : ce binaire n’est **pas** suivi dans le dépôt. Pour le régénérer à partir de `godot_version/godot_project/tools/rcplus_xbox.py` (sous Windows, avec `vgamepad` et `pyinstaller` installés) :
  ```bat
  pip install vgamepad pyinstaller
  pyinstaller --onefile --noconsole godot_version/godot_project/tools/rcplus_xbox.py
  copy dist\rcplus_xbox.exe godot_version\godot_project\tools\rcplus_xbox.exe
  ```
  *(Fonctionnement du pont Xbox / ViGEmBus : **non testé avec matériel**.)*

## 4. Emplacement des données utilisateur (`user://`)
Sous Windows : `%APPDATA%\Godot\app_userdata\Enterprise Drone Simulator\`
- `graphics_panel.cfg` (réglages graphiques)
- `drone_sim_db.json` (pilotes, missions, historique)
- `rc_config.cfg` (calibration manette)
- `snap_*.png`, `flight_log_*.csv`, `flight_track_*.kml`

## 5. Raccourcis clavier principaux
| Touche | Action |
|---|---|
| `W / S` | Monter / Descendre (Gaz) |
| `A / D` | Lacet (Yaw) |
| `Flèches` | Avant / Arrière / Gauche / Droite (Tangage / Roulis) |
| `T` | Décoller / Atterrir |
| `H` | RTH (Retour maison) |
| `R` | Réinitialiser le drone sur l’hélipad |
| `M` | Mode de vol (`Cine / Normal / Sport / ATTI`) |
| `C` | Vue (`FPV / Chase / Orbit`) |
| `1 / 2 / 3 / 4` | Caméra (`Large / Zoom / Thermique / Split`) |
| `V` | Palette thermique |
| `Q / E` | Incliner la nacelle (Gimbal) |
| `Z / X` | Zoom − / + |
| `L` | Télémètre laser (LRF) |
| `B` | Marqueur AR PinPoint |
| `U` | Phare Spotlight |
| `O` | Scanner LiDAR L2 |
| `J` | Orbite POI |
| `F` | Photo PNG |
| `K` | Mode d’affichage de la DJI RC |
| `N` | Académie / École de pilotage |
| `I` | Mode Moniteur |
| `F3` | Panneau debug PID & moteurs |
| `F10` | Affichage debug des collisions (désactivé par défaut) |
| `F11` | Plein écran |
| `P / Esc` | Menu principal |

## 6. Tests automatisés
Depuis la racine du dépôt (remplacez le chemin par votre exécutable Godot 4.3) :
```bat
Godot_v4.3-stable_win64_console.exe --headless --path godot_version/godot_project --script res://tests/run_tests.gd
Godot_v4.3-stable_win64_console.exe --headless --path godot_version/godot_project --script res://tests/test_collisions.gd
Godot_v4.3-stable_win64_console.exe --headless --path godot_version/godot_project --script res://tests/test_flight_dynamics.gd
Godot_v4.3-stable_win64_console.exe --headless --path godot_version/godot_project --script res://tests/test_nav_hold.gd
Godot_v4.3-stable_win64_console.exe --headless --path godot_version/godot_project --script res://tests/test_stability_controller.gd
Godot_v4.3-stable_win64_console.exe --headless --path godot_version/godot_project --script res://tests/test_battery_system.gd
python -m unittest discover -s rc_bridge/tests -v
```

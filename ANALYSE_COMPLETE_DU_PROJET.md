# Analyse complète du projet — Enterprise Drone Simulator (Version Godot 4.3)

> **Date d’analyse** : 31 décembre 2026  
> **Portée et méthode** : Analyse statique 100 % locale, en lecture seule (aucune modification du code, des configurations, des données ou des dépendances). Aucune source externe ni dépôt GitHub n’a été consulté.

---

## Clarification sur la racine du projet

Le prompt mentionne l’espace de travail **`'godot version'`**, tandis que l’espace de travail effectivement ouvert dans Antigravity est **`d:\enterprise_drone_sim`**.

Ce dossier racine contient **trois sous-ensembles distincts** :

| Dossier | Rôle observé | Relation avec l’analyse |
|---|---|---|
| `godot_version/` | **Projet principal Godot 4.3** (`godot_project/`) accompagné de Godot portable Windows x64 (`tools/godot/`), des installeurs hors ligne (`redist/vc_redist.x64.exe`, `redist/ViGEmBusSetup_x64.msi`) et du lanceur `START_GODOT.bat`. | **Cœur de cette analyse** (correspond à `'godot version'`). |
| `rc_bridge/` | Pont Python autonome (interface Tkinter) qui lit une radiocommande DJI (ex. DJI RC Plus) via ADB (`getevent` + `logcat`), diffuse en **UDP JSON sur `127.0.0.1:5005`** et propose en option une manette Xbox 360 virtuelle (`vgamepad`). | Analysé comme **composant intégré**, car `godot_version/godot_project/scripts/rc_bridge_receiver.gd` consomme directement ce protocole. |
| `web_version/` | Ancienne/seconde version Web locale en Three.js + Node.js portable (`server.js` sur `http://127.0.0.1:8080/`). | Mentionné uniquement pour le contexte global de l’espace de travail. |

La racine du dépôt principal analysé est donc **`d:\enterprise_drone_sim\godot_version\godot_project\`**, et le fichier de sortie est enregistré à la racine de l’espace de travail ouvert : `d:\enterprise_drone_sim\ANALYSE_COMPLETE_DU_PROJET.md`.

---

## Résumé exécutif

**Enterprise Drone Simulator** est un **simulateur de vol de drones professionnels DJI Enterprise fonctionnant 100 % hors ligne sous Windows x64**, développé avec **Godot Engine 4.3 (Forward+)** et le moteur physique **Jolt Physics 3D (`godot-jolt v0.14.0-stable`) à 240 Hz**.

- **Objectif observable** : Permettre l’entraînement au pilotage, l’inspection thermique/LiDAR/cartographique, la gestion multi-stagiaires et la préparation pratique sur des drones de gamme professionnelle (**Mavic 3, Mavic 3E, Mavic 3T, Matrice 30T, Matrice 350 RTK** avec charges utiles interchangeables **Zenmuse H20T / H30T / L2**), sans dépendre d’une connexion Internet.
- **Public visé (déduction étayée par le code)** : Centres de formation drone, moniteurs/instructeurs, élèves pilotes débutants à avancés, et opérateurs d’inspection technique. Cela est corroboré par la présence d’un mode Moniteur (`I`), d’une base multi-élèves (`user://drone_sim_db.json`), d’un carnet de vol, d’une école structurée en 5 modules et d’attestations HTML imprimables.
- **État d’avancement observable** : **Application en développement avancé / fonctionnelle** (au-delà d’un simple prototype ou MVP sur le plan de la richesse fonctionnelle). Les sous-systèmes majeurs (physique 240 Hz, batterie thermique, capteurs bruités, monde 3D 1200×1200 m, UI complète, école 5 modules + missions L1–L12, calibration multi-manettes, streaming MJPEG local, pont RC Plus ADB/UDP) sont tous présents en code et couverts par de nombreux tests headless — mais certains paramètres physiques/PID restent explicitement **non vérifiés sur matériel réel** (`manual_verified = false`), la documentation contient des dérives, et aucune exécution des tests n’a été faite durant cet audit (voir section 9).
- **Points de vigilance majeurs** :
  1. **Aucune authentification** : la sélection de pilote et l’Espace Moniteur fonctionnent par simple nom local (adapté à un poste hors ligne, mais sans contrôle d’accès).
  2. **Orchestrateur monolithique** : `godot_version/godot_project/scripts/main.gd` compte **5 202 lignes**.
  3. **Valeurs physiques/PID estimées** : les 7 fichiers `.tres` de `resources/pid/` portent `manual_verified = false`.
  4. **Dérives documentaires** : `GUIDE_GODOT_FR.md` décrit encore `GL Compatibility` et un ancien chemin alors que `project.godot` configure `Forward Plus` + `JoltPhysics3D`.
  5. **Couplage UI fragile** : `graphics_panel.gd` injecte le bouton « Graphismes » en cherchant un bouton au texte exact `"Sécurité / Safety"`.

---

## 1. Résumé du projet

### Ce que fait le projet et le problème auquel il répond
D’après la configuration et le code source (`godot_version/godot_project/project.godot — lignes 13-16`, `scripts/drone_data.gd`, `scripts/flight_physics.gd`, `scripts/school_ui.gd`), le projet répond au besoin de **former des pilotes de drones professionnels hors ligne** avec un réalisme supérieur aux mini-simulateurs basiques :
- reproduction des contraintes de vol (masse + charge utile, latence moteur asymétrique, effet de sol, état de vortex `VRS`, vent/rafales/turbulences, givrage, bruit capteurs IMU/baro/GPS/RTK/compas, dégradation batterie LiPo thermique et vieillissement `SOH`) ;
- apprentissage des procédures métier (pré-vol, check-lists, inspection solaire/poste HT/toiture LiDAR/SAR nocturne, gestion de pannes et d’urgences, réglementation par pays) ;
- compatibilité avec des radiocommandes réelles (clavier, manettes Xbox/USB `VID_0810`, et pont ADB vers une **DJI RC Plus** avec retour caméra MJPEG et télémétrie en direct).

### Qui semble l’utiliser
- **Élèves / Stagiaires** (`scripts/school_ui.gd`, `scripts/academy_data.gd`, `scripts/database.gd`) : passent un test de niveau, lisent les leçons, réalisent les exercices/missions et consultent leur carnet de vol et badges.
- **Moniteurs / Formateurs** (`scripts/main.gd — modal "instructor"`, `scripts/school_ui.gd — onglet "instructor"`) : injectent des pannes (vent, perte GPS, batterie faible, panne moteur M1–M4, pluie/brouillard/nuit), gèlent la simulation, rédigent des observations pédagogiques, assignent des exercices et exportent les attestations/CSV.
- **Opérateurs / Développeurs techniques** (`scripts/flight_physics.gd`, `scripts/analysis.gd`, `tests/`) : calibrent la traînée à partir de logs CSV DJI, ajustent les profils PID `.tres` et surveillent le panneau `F3` (PID & RPM M1–M4).

### Capacités principales
1. **Simulation physique quadrotor 240 Hz sous Jolt 3D** avec PID en cascade à 4 niveaux et mixeur X-Quad priorisant la stabilité (roulis/tangage avant lacet).
2. **Flotte de 5 drones DJI** (+ import personnalisé `.GLB/.GLTF` hors ligne) et **3 charges utiles M350 RTK** (`H20T`, `H30T`, `L2`).
3. **Monde 3D procédural de 1200×1200 m** (zone initiale + extensions : ferme solaire, poste HT, entrepôt, SAR forêt, urbain, port, télécom/HT, agriculture, carrière, feu de forêt, aérodrome, centre-ville, raffinerie, pôle logistique, barrage alpin, stade).
4. **Capteurs entreprise simulés** : caméras Large/Zoom/Thermique IR (`Ironbow`, `White Hot`, `Black Hot`)/Split, télémètre laser (`LRF`), nuage de points `LiDAR L2`, phare `SpotLight`, `PinPoints AR`, `Suivi terrain (TF)`, `Orbite POI`, `APAS`, `NFZ`.
5. **Deux parcours de formation** : **Académie L1–L12** (4 niveaux) et **École Pilote Professionnel** (5 modules JSON, test de niveau, 7 leçons illustrées, examen blanc chronométré, inspection pré-vol 7 points, 17+ exercices notés sur 5 axes avec fautes éliminatoires, instructeur virtuel TTS hors ligne).
6. **Écosystème radiocommandes complet** : clavier, manettes USB/Xbox/VID_0810 avec profils JSON isolés par GUID/nom, assistant guidé 13 étapes, pont `rcplus_xbox.exe` (ADB → ViGEmBus Xbox 360), récepteur **UDP JSON `127.0.0.1:5005`** (`rc_bridge`), et serveur **HTTP/MJPEG `127.0.0.1:8080`** pour afficher le flux caméra + HUD Pilot 2 sur l’écran de la DJI RC Plus.
7. **Persistance, exports et multilingue** : base multi-pilotes JSON avec backup, export `.CSV`, `.KML`, photos `.PNG`, fiches/attestations et rapports d’inspection `.HTML`, interface **EN / FR / AR**.

### Niveau d’avancement observable
**Application en développement avancé (fonctionnelle selon le code, non exécutée durant l’audit)**. La richesse du code (~20 000+ lignes de GDScript hors addons, plus `rc_bridge/` en Python) et la présence de 6 scripts de test Godot et d’une suite Python dédiée dépassent nettement le stade du prototype/MVP. En revanche, certains éléments restent calibrables ou non vérifiés matériellement (`manual_verified = false` sur les profils PID, modèles réglementaires `TN`/`MA` marqués « à vérifier »).

---

## 2. Technologies et architecture

### Stack technique confirmée

| Couche | Technologie / Outil | Preuve dans l’espace de travail |
|---|---|---|
| Moteur 3D & langage | **Godot Engine 4.3** (exécutable portable Windows x64 inclus), **GDScript** | `godot_version/START_GODOT.bat`, `godot_version/godot_project/project.godot — lignes 15-16` |
| Moteur physique | **Jolt Physics 3D (`godot-jolt v0.14.0-stable`)** à **240 Hz** | `project.godot — lignes 34-36`, `addons/godot-jolt/godot-jolt.gdextension — lignes 1-8` |
| Rendu graphique | **Forward+** (desktop) avec occlusion culling, MSAA 3D (`1`), compute shader GLSL 450 (motion blur) ; fallback mobile `gl_compatibility` | `project.godot — lignes 16, 39-43`, `scripts/motion_blur_compositor.gd` |
| Données & persistance | Fichiers locaux JSON, CFG (`ConfigFile`), ressources Godot `.tres`, exports CSV / KML / HTML / PNG | `scripts/database.gd`, `scripts/controller_profile.gd`, `scripts/school_data.gd`, `resources/` |
| Audio | Synthèse procédurale hors ligne via `AudioStreamGenerator` (22 050 Hz) + TTS système (`DisplayServer.tts_speak`) | `scripts/audio_fx.gd — lignes 1-125`, `scripts/virtual_instructor.gd — lignes 22-35` |
| Réseau local (loopback) | Serveur HTTP/MJPEG natif `TCPServer` (`127.0.0.1:8080`) + récepteur `PacketPeerUDP` (`127.0.0.1:5005`) | `scripts/rc_stream_server.gd — lignes 6-38`, `scripts/rc_bridge_receiver.gd — lignes 8-51` |
| Pont matériel DJI RC Plus | **Python** (`rc_bridge/`, `tools/rcplus_xbox.py`), binaire compilé `tools/rcplus_xbox.exe`, **`adb.exe`** (`tools/platform-tools/`), **`vgamepad>=0.2.0`** + pilote **`ViGEmBusSetup_x64.msi`**, UI **Tkinter** | `godot_version/godot_project/tools/rcplus_xbox.py`, `rc_bridge/requirements.txt`, `rc_bridge/rc_bridge.py`, `godot_version/redist/` |
| Version Web héritée (hors périmètre principal) | Node.js portable (`web_version/tools/node/node.exe`), Three.js `r128`, Draco WASM/JS, HTML/CSS/JS | `web_version/server.js`, `web_version/README_OFFLINE.md` |

> **Dépendances système hors ligne fournies** : `godot_version/redist/vc_redist.x64.exe` (Visual C++ runtime) et `godot_version/redist/ViGEmBusSetup_x64.msi` (pilote manette Xbox 360 virtuelle).

### Organisation des dossiers principaux

```text
d:\enterprise_drone_sim\
├── START_SIMULATOR.bat                 # Lance godot_version\START_GODOT.bat
├── START_WEB_LEGACY.bat                # Lance web_version\START_WEB.bat
├── LIRE_EN_PREMIER_OFFLINE.txt         # Instructions d'usage hors ligne Windows
├── godot_version\
│   ├── START_GODOT.bat                 # Lance Godot 4.3 portable sur godot_project\
│   ├── tools\godot\                    # Godot_v4.3-stable_win64(.exe / _console.exe)
│   ├── redist\                         # vc_redist.x64.exe, ViGEmBusSetup_x64.msi
│   └── godot_project\
│       ├── project.godot               # Config moteur, Autoloads, Jolt 240Hz, Forward+
│       ├── ARCHITECTURE.md / GUIDE_GODOT_FR.md
│       ├── addons\godot-jolt\          # Extension native GDExtension multi-plateformes
│       ├── data\school\                # 6 fichiers JSON éditables (modules, theory, exercises, regulations, checklists, badges)
│       ├── resources\
│       │   ├── pid\                    # 7 profils .tres (mavic3, 3e, 3t, m30t, m350rtk_h20t/h30t/l2)
│       │   ├── rc\                     # 5 profils .tres (dji_rc, rc_n1, rc_plus, rc_pro, rc_pro_e)
│       │   └── weather\                # 9 presets .tres (day, golden, overcast, dusk, night, rain, fog, snow, storm)
│       ├── scenes\                     # Main.tscn, DjiRcController.tscn + 13 scènes props\
│       ├── scripts\                    # 42 scripts GDScript (autoloads, physique, monde, HUD, école, RC, streaming)
│       ├── tests\                      # 5 suites de tests + 1 diagnostic live
│       └── tools\                      # rcplus_xbox.py/.exe, platform-tools\adb.exe, COPY_TOOLS_TO_EXPORT.bat
├── rc_bridge\                          # Pont Python ADB/Logcat -> UDP 5005 + UI Tkinter + tests unittest
└── web_version\                        # Version Web locale (Node.js portable + Three.js r128)
```

### Autoloads (singletons globaux déclarés dans `project.godot — lignes 18-24`)
- `DroneData` (`scripts/drone_data.gd`) : fiches drones, charges utiles M350, conversion GPS (`lat/lon ↔ monde`), génération de grille/crosshatch, palettes thermiques.
- `I18n` (`scripts/i18n.gd`) : dictionnaire complet **EN / FR / AR** avec signal `lang_changed` et sauvegarde dans `user://settings.cfg`.
- `AcademyData` (`scripts/academy_data.gd`) : définition et traductions des 4 paliers / 12 missions `L1–L12` (`user://academy.cfg`).
- `Database` (`scripts/database.gd`) : base JSON multi-pilotes (`user://drone_sim_db.json` + backup), stats globales, notes moniteur, export HTML/CSV.
- `AudioFx` (`scripts/audio_fx.gd`) : synthèse procédurale 4 moteurs + vent/pluie/tonnerre + bips UI/proximité.

### Schéma d’architecture textuel (composants confirmés)

```text
Utilisateur (Clavier / Souris / Manette USB-Xbox-0810)
    └──► InputRC (+ ControllerProfile JSON)
             │
Radiocommande physique DJI RC Plus (USB / ADB)
    ├──► [Voie A] tools\rcplus_xbox.exe (via RcPlusBridge) ──► ViGEmBus (Xbox 360 virtuelle) ──► InputRC
    └──► [Voie B] rc_bridge\ (Python ADB+Logcat) ──► UDP JSON 127.0.0.1:5005 ──► RcBridgeReceiver (prioritaire, coupe Voie A)
             │
             ▼
       main.gd (Orchestrateur, 5 202 lignes)
        ├──► FlightPhysics (240 Hz Jolt RigidBody3D, PID 4 niveaux, Batterie thermique)
        ├──► Sensors (IMU, Baro, GPS/RTK, Compas) & DamageSystem (santé par pièce)
        ├──► WorldBuilder / WorldZones / WorldExpansion / WorldInstancing / WeatherSystem
        ├──► DroneBuilder (.GLB/.GLTF + procédural) & HumanIkBuilder (SkeletonIK3D)
        ├──► UI : FlightScreenUI / PilotHud / DjiRcHud / RcFrameOverlay / SchoolUI / GraphicsPanel
        ├──► Persistance locale : user:// (JSON, CFG, PNG, CSV, KML, HTML) + res://data/school/*.json
        └──► RcStreamServer (TCPServer 127.0.0.1:8080 : HTTP + MJPEG + /telemetry.json + /cmd)
                    └──► Navigateur de la DJI RC Plus (via `adb reverse tcp:8080`)
```

> **Note de cohérence confirmée** : Lorsque `rc_bridge_rx.active` devient vrai, `main.gd — lignes 2220-2222` arrête automatiquement `rc_plus_bridge` pour éviter la double entrée.

---

## 3. Inventaire des fonctionnalités

Classification appliquée :
- **Implémentée et vérifiable** : code source complet et cohérent (et/ou tests unitaires/intégration dédiés présents).
- **Partiellement implémentée** : éléments concrets présents, mais couplage incomplet, calibration non finalisée ou limitations visibles.
- **Mentionnée, non vérifiée** : citée en documentation/commentaire sans preuve d’implémentation confirmable.
- **Absente ou à faire** : aucun élément concret ne montre sa mise en œuvre.

### Domaine A — Physique de vol, propulsion et batterie

| Fonctionnalité | Utilité & action utilisateur | Règles / validations / données | Fichiers & références | État | Limites / risques |
|---|---|---|---|---|---|
| **Dynamique quadrotor 240 Hz (Jolt 3D)** | Piloter le drone via forces/couples moteur `M1–M4` (`T = k_T ω²`, `Q = k_Q ω²`), inertie, masse + charge utile, traînée 3 axes, effet de sol (`IGE`), vortex (`VRS`), vent/rafales/givrage | `physics_ticks_per_second = 240` ; moteurs `0=FL(CW), 1=FR(CCW), 2=RR(CW), 3=RL(CCW)` ; latence asymétrique `tau_motor_up/down` | `project.godot — l.34-36` ; `scripts/flight_physics.gd — step_body (l.461-824)` ; `scripts/drone_physics_config.gd` ; `tests/test_flight_dynamics.gd` | **Implémentée et vérifiable** | Constantes physiques marquées `[CALIBRATION]` / estimées (non mesurées en usine). |
| **Contrôleur PID en cascade (4 niveaux) & mixeur X-Quad** | Stabiliser automatiquement position GPS (L0), vitesse→attitude (L1), attitude→taux (L2), taux→moments (L3) ; choisir modes `C/N/S/ATTI/ALT_HOLD/STABILIZE/MANUAL` | Anti-windup conditionnel, filtre passe-bas dérivé (`d_lpf_hz`), mixeur `mix_x_quad` priorisant roulis/tangage sur le lacet en saturation ; armement/désarmement CSC (0,6 s) | `scripts/flight_physics.gd — mix_x_quad (l.369-413), check_csc (l.352-366), MODE_GAINS (l.151-160)` ; `resources/pid/*.tres` ; `tests/test_stability_controller.gd`, `tests/test_nav_hold.gd` | **Implémentée et vérifiable** | Les 7 profils `.tres` ont `manual_verified = false`. |
| **Batterie LiPo électrique, thermique & vieillissement (SOH)** | Simuler décharge coulombienne (`mAh`/`Wh`), chute ohmique + polarisation, échauffement batterie/ESC/moteurs, 4 niveaux d’alerte, couplage tension→poussée et échange batterie (`SWAP BATT`) | Niveau 4 (`<=6 %` ou tension critique) : plafonne la puissance et déclenche descente contrôlée auto (`danger_auto_descend`) sans coupure brutale ; incrémente `cycle_count` et réduit `soh_pct` si profondeur `>15 %` | `scripts/flight_physics.gd — _update_battery (l.847-928), swap_battery (l.269-294)` ; `scripts/battery_config.gd` ; `tests/test_battery_system.gd` | **Implémentée et vérifiable** | Paramètres `R_int`, rendements ESC/moteur et `aging_per_cycle_pct` marqués `[CALIBRATION]`. |
| **Capteurs bruités & dérivants** | Simuler IMU (biais/bruit + filtre complémentaire), Baromètre (50 Hz + délai), GPS/GNSS (10 Hz + délai), RTK (`RTK FIX`/`FLOAT`/`GPS 3D`/`NO GPS`), Compas (interférence près du poste HT `+42,-40`) | Repli automatique GPS perdu → `alt_hold` (`gps_loss_fallback`) ; occlusion GPS simulée dans la zone entrepôt basse altitude | `scripts/sensors.gd — update_nav (l.71-147), update_imu (l.155-182), update (l.184-224)` ; `scripts/nav_hold_config.gd` ; `scripts/main.gd — l.2610-2615` | **Implémentée et vérifiable** | Coexistence de `update_nav`/`update_imu` et d’une méthode héritée `update`. |
| **Système de dégâts structurels par pièce** | Modéliser la santé de 10 pièces (`body`, `gimbal`, `arm_0..3`, `prop_0..3`) selon l’énergie d’impact `E = ½ m v²` | Crash si `body <= 15 %`, `E >= 24 J` ou `>= 2` hélices cassées (`<=10 %`) ; dégradation moteur → vibrations cohérentes et perte RPM | `scripts/damage_system.gd — l.1-71` ; `scripts/main.gd — _trigger_crash (l.1859)` ; `tests/run_tests.gd — test 4` | **Implémentée et vérifiable** | Modèle énergétique simplifié (pas de rupture mécanique animée des bras). |

### Domaine B — Drones, monde 3D, météo et capteurs métier

| Fonctionnalité | Utilité & action utilisateur | Règles / validations / données | Fichiers & références | État | Limites / risques |
|---|---|---|---|---|---|
| **5 drones DJI + 3 charges utiles M350 RTK** | Sélectionner `Mavic 3`, `Mavic 3E`, `Mavic 3T`, `Matrice 30T`, `Matrice 350 RTK` ; sur M350, choisir `H20T` (0,828 kg), `H30T` (0,920 kg), `L2` (0,905 kg) | L’UI et les capacités (thermique, LRF, LiDAR, RTK, zoom, profil RC par défaut) s’adaptent automatiquement aux specs du drone | `scripts/drone_data.gd — SPECS (l.11-235), M350_PAYLOADS (l.237-253)` ; `scripts/drone_builder.gd` ; `scripts/flight_screen_ui.gd — profile_for_drone (l.18-32)` | **Implémentée et vérifiable** | Modèles 3D procéduraux (fidélité visuelle ≠ CAO constructeur). |
| **Import de drone 3D personnalisé (`.GLB/.GLTF`)** | Importer un fichier 3D local hors ligne depuis le menu principal | Boîte de dialogue `FileDialog` (`glb_dialog`) | `scripts/main.gd — l.411, l.3765+` ; `scripts/drone_builder.gd` ; `GUIDE_GODOT_FR.md — l.9` | **Partiellement implémentée** | Non inspecté en profondeur dans le corps du modal `menu` (l.3765-3889 non lu intégralement) ; gestion des collisions/échelle d’un `.glb` arbitraire **à confirmer**. |
| **Monde 3D 1200×1200 m (18 zones)** | Explorer et inspecter ferme solaire, poste HT, entrepôt, forêt SAR, urbain, port, télécom/HT, ferme agri, carrière, feu de forêt, aérodrome, centre-ville, raffinerie, pôle logistique, barrage alpin, stade, héliport, éoliennes | Colliders `StaticBody3D`, signatures thermiques (`thermal_objs`), obstacles (`obstacles`), véhicules/personnages animés (`HumanIkBuilder` avec `SkeletonIK3D`) | `scripts/world_builder.gd`, `scripts/world_zones.gd`, `scripts/world_expansion.gd`, `scripts/world_instancing.gd`, `scripts/world_fx.gd`, `scripts/human_ik_builder.gd`, `scenes/props/*.tscn` | **Implémentée et vérifiable** | `world_props_catalog.gd` présent (251 lignes) non inspecté en détail. |
| **Météo & cycle jour/nuit dynamiques** | Choisir heure (`day`, `golden`, `overcast`, `dusk`, `night`), météo (`clear`, `rain`, `fog`, `snow`, `storm`), vent et cycle jour/nuit auto | Transitions douces via 9 `WeatherPreset (.tres)`, mouillage/séchage du sol, éclairs + tonnerre procédural, pluie/neige `MultiMeshInstance3D` | `scripts/weather_system.gd`, `scripts/weather_preset.gd`, `resources/weather/*.tres`, `scripts/main.gd — l.2290+` | **Implémentée et vérifiable** | Le texte I18n du menu (`m_sec4`) ne liste en clair que `Clear/Rain/Fog` bien que `snow` et `storm` existent dans `resources/weather/`. |
| **Caméras, Thermique IR, Split, LRF, LiDAR L2, Phare, PinPoints** | Basculer `1` Wide / `2` Zoom / `3` Thermal / `4` Split, palette `V` (`Ironbow`, `White Hot`, `Black Hot`), `L` LRF, `O` LiDAR L2 (2 500 pts max), `U` phare, `B` PinPoint AR, `F` photo PNG, REC | Capacités filtrées par drone (`has_thermal`, `has_lrf`, `lidar_puck`) ; `apply_thermal` recolorise les matériaux enregistrés | `scripts/world_builder.gd — apply_thermal (l.857)` ; `scripts/main.gd — _set_cam (l.1803), _toggle_lrf (l.1827), _toggle_lidar (l.1838), _drop_pin (l.1986), _take_snapshot (l.1959)` | **Implémentée et vérifiable** | Mode « REC » incrémente `rec_sec` et change l’UI, mais n’enregistre **pas** de fichier vidéo MP4/AVI sur disque (**à confirmer** si voulu uniquement simulé). |
| **Automatisation de vol (T/O, Land, RTH, POI, TF, APAS, NFZ)** | Décoller/atterrir (`T`), retour maison 3 phases (`H`), orbite POI (`J`), suivi de terrain (`TF`), freinage d’obstacle (`APAS`), géofence rouge (`NFZ`) | `RTH` : montée à `rth_alt` → croisière → descente ; `NFZ` : repousse le drone hors du rayon `nr + 1.2` et freine | `scripts/main.gd — _physics_process (l.2565-2645), _trigger_rth (l.1900), _toggle_poi (l.1911)` | **Implémentée et vérifiable** | `APAS` applique un freinage (`*= 0.65`) plutôt qu’un contournement complet de trajectoire. |
| **Planification de mission, grille/crosshatch & recouvrement** | Générer grilles simple/double (`Crosshatch`), estimer distance/ETA/budget batterie (+18 % réserve vent), visualiser emprise caméra (`swath`), calculer couverture/recouvrement photo | `FlightPlanner.estimate_mission` marque `safe = (margin >= 20 %)`; grille `12×10` pour recouvrement photo | `scripts/flight_planner.gd — l.1-70` ; `scripts/drone_data.gd — generate_grid_waypoints (l.269-299)` ; `scripts/analysis.gd — compute_overlap_grid (l.129-158)` | **Implémentée et vérifiable** | L’ordre/édition de mission est orienté zones prédéfinies (`SURVEY_ZONES`) et ajout manuel de waypoints (`G` / carte). |
| **Éditeur de scénario personnalisé** | Ajouter/supprimer des obstacles ou points chauds thermiques et les sauvegarder | Persistance JSON dans `user://custom_scenarios.json` | `scripts/main.gd — _add_custom_item (l.5158), _clear_custom_items (l.5179), _save/load_custom_scenarios (l.5186-5202)` | **Implémentée et vérifiable** | Types supportés limités à `obstacle` et `thermal`. |
| **Rejeu (Replay), débriefing & calibration sur log DJI CSV** | Rejouer le vol enregistré à 5 Hz avec ruban 3D, noter le vol (précision, fluidité, sécurité, batterie), importer un CSV DJI réel et ajuster `drag_scale` | Parse CSV (`time_s`, `alt_m`, `hspd_ms`, `batt_pct`), calcule RMSE altitude/vitesse, exporte rapport HTML avec photos/défauts/recommandations | `scripts/main.gd — l.2506-2520, l.2656-2684, _build_replay_ribbon (l.5077)` ; `scripts/analysis.gd — l.22-213` | **Implémentée et vérifiable** | `calibrate_from_log` laisse `thrust_scale = 1.0` fixe et n’ajuste que `drag_scale` (borné `[0.72, 1.38]`). |
| **Réglages graphiques avancés & Motion Blur** | Ajuster qualité (`low`/`med`/`ultra`), limite FPS, résolution 3D (50–100 %), fenêtre, VSync, flou de mouvement (compute shader), profondeur de champ | Sauvegardé dans `user://graphics_panel.cfg` ; mode benchmark `--bench` intégré | `scripts/graphics_panel.gd — l.1-127` ; `scripts/motion_blur_compositor.gd` ; `scripts/main.gd — l.424-456, l.2123-2160` | **Implémentée et vérifiable** | Injection du bouton dans le modal `settings` fragile (détecte le libellé `"Sécurité / Safety"`). |
| **2e écran & mode VR (OpenXR / stéréo côte à côte)** | Ouvrir une fenêtre secondaire d’observation (`Window`) ou activer OpenXR / rendu stéréo dual-`SubViewport` | Si OpenXR absent, bascule en stéréo côte à côte avec écart IPD `±0.032 m` | `scripts/main.gd — _toggle_second_screen (l.5108), _toggle_vr_mode (l.5130), _update_second_and_vr (l.5090)` | **Partiellement implémentée** | Le mode OpenXR réel dépend d’un casque/runtime non vérifié ; pas de suivi de tête spécifique ni de contrôleurs VR. |

### Domaine C — Formation (Académie L1–L12, École Pro & Instructeur)

| Fonctionnalité | Utilité & action utilisateur | Règles / validations / données | Fichiers & références | État | Limites / risques |
|---|---|---|---|---|---|
| **Académie Pilote `L1–L12` (4 paliers)** | Suivre 12 missions progressives (Débutant → Pro) avec portes 3D, minuteur, étoiles (1–3 ★), score et traductions EN/FR/AR | `user://drone_sim_db.json` (par pilote) et `user://academy.cfg` (global) ; attestation « prêt » exige `l1_hover`, `l2_box`, `l3_camera`, `l4_rth`, `l10_atti` | `scripts/academy_data.gd — l.1-343` ; `scripts/database.gd — is_ready_for_real_flight (l.237-244)` ; `scripts/main.gd — _start_mission (l.3404), _update_academy (l.3529)` | **Implémentée et vérifiable** | Double persistance (`academy.cfg` + `drone_sim_db.json`) pouvant diverger selon le contexte d’usage (**à confirmer**). |
| **École Pilote Professionnel (5 modules JSON)** | Parcours structuré : Test de niveau → Module 1 (7 leçons illustrées + réglementation pays + examen blanc chronométré) → Modules 2–5 (pré-vol interactif 7 points, check-lists avant/pendant/après, 17+ exercices pratiques, urgences dont intrusion aéronef, spécialisations) | Prérequis verrouillant M2..M5 (contournables par le test de niveau) ; notation 5 axes (`precision`, `smoothness`, `safety`, `procedures`, `decisions`) + 6 fautes éliminatoires (`CRASH`, `NFZ_BREACH`, `NO_PREFLIGHT`, `ALT_EXCEED`, `AIRCRAFT_CONFLICT`, `BATT_DEPLETED`) ; 10 badges ; carnet de vol (150 entrées max) | `data/school/*.json` ; `scripts/school_data.gd`, `scripts/school_eval.gd`, `scripts/school_ui.gd`, `scripts/main.gd — _start_school_exercise (l.4887), _update_school_exercise (l.4944)` ; `tests/run_tests.gd — test 22` | **Implémentée et vérifiable** | Les packs réglementaires `TN` et `MA` sont explicitement marqués « TEMPLATE / Modèle à vérifier ». L’attestation HTML précise clairement qu’elle **ne remplace PAS** une licence officielle. |
| **Instructeur virtuel (démos 3D + voix TTS hors ligne)** | Lancer une démonstration 3D de la trajectoire d’un exercice et entendre des conseils vocaux en FR/AR/EN | `assist_level` (`0` complet → `3` examen autonome) réduit automatiquement l’aide après réussite ≥82/100 ; TTS désactivé en headless | `scripts/virtual_instructor.gd — l.1-71` ; `scripts/school_eval.gd — l.185-189` | **Implémentée et vérifiable** | Dépend de la présence de voix TTS installées dans Windows pour la langue choisie. |
| **Console Moniteur (`I`) & Espace Moniteur École** | Injecter vent (0/8/12 m/s), perte GPS (ATTI), batterie 18 %, RTH forcé, pluie/brouillard/nuit, gel (`freeze`), panne moteur M1–M4, réparation ; noter/affecter exercices et valider modules | Actions immédiates sans authentification ni journalisation d’audit séparée des actions moniteur | `scripts/main.gd — modal "instructor" (l.4598-4642)` ; `scripts/school_ui.gd — _build_instructor_tab (l.582-615)` | **Implémentée et vérifiable** | Aucune séparation de compte élève / moniteur (accès libre par `I` ou menu). |
| **Défis chronométrés (`DRILLS`)** | 4 défis rapides : chasse thermique solaire, audit poste HT, sauvetage SAR nocturne, atterrissage vent traversier | Définis en constante `DRILLS` dans `main.gd` | `scripts/main.gd — DRILLS (l.365-403), _check_drill_progress (l.2021)` | **Implémentée et vérifiable** | Définition figée en dur dans `main.gd`. |

### Domaine D — Radiocommandes, calibration et streaming local

| Fonctionnalité | Utilité & action utilisateur | Règles / validations / données | Fichiers & références | État | Limites / risques |
|---|---|---|---|---|---|
| **DJI RC virtuelle interactive (`DOCK` / `FRAME` / `OFF`)** | Manipuler les sticks virtuels à la souris, molettes gimbal/zoom, switches `C/N/S/A`, `RTH` (appui long 0,85 s), `Pause`, `C1/C2`, `L1–L3/R1–R3` (`RC Plus`), PiP caméra OLED | 5 profils `.tres` (`dji_rc`, `rc_n1`, `rc_pro`, `rc_pro_e`, `rc_plus`) + textures procédurales brossées ; raccourci `K` | `scenes/DjiRcController.tscn`, `scripts/dji_rc_hud.gd`, `scripts/rc_frame_overlay.gd`, `scripts/rc_textures.gd`, `resources/rc/*.tres` | **Implémentée et vérifiable** | Les modes `F/N/S` du `.tres` `RC Plus` ne correspondent pas tous à des étiquettes identiques dans le deck (`C/N/S/A`). |
| **Support multi-manettes USB/Xbox/`VID_0810` + profils JSON isolés** | Brancher à chaud n’importe quelle manette, auto-charger son profil, lancer l’assistant 2/4 étapes ou l’assistant complet 13 étapes, régler Mode 1/2/3, deadzone, expo, sensibilité, trim, renommer/exporter/importer/supprimer | Profils isolés `user://controllers/<guid>_<nom>.json` + backups auto ; sécurité *retour au centre* (`waiting_for_center`) ; détection d’appareils non reconnus (pas de mapping inventé) et choix manuel si appareils indiscernables | `scripts/input_rc.gd — l.1-946`, `scripts/controller_profile.gd — l.1-278`, `tests/run_tests.gd — test 25` | **Implémentée et vérifiable** | L’assistant guidé gère `MAX_RAW_AXES = 10` et `MAX_RAW_BTNS = 32`. |
| **Pont DJI RC Plus → Xbox 360 virtuelle (ADB/ViGEmBus)** | Détecter en arrière-plan une RC Plus branchée en USB, lancer `tools/rcplus_xbox.exe`, activer le profil `dji_rc_plus.json` et configurer `adb reverse tcp:8080` | Thread de probe non bloquant (toutes les 1,8 s), instance unique, arrêt propre à la fermeture, logs dans `user://logs/` | `scripts/rc_plus_bridge.gd`, `tools/rcplus_xbox.py/.exe`, `redist/ViGEmBusSetup_x64.msi`, `tests/run_tests.gd — test 26` | **Implémentée et vérifiable** | Nécessite le débogage USB autorisé sur la RC Plus et le pilote ViGEmBus installé sur Windows. |
| **Récepteur UDP JSON `rc_bridge` (`127.0.0.1:5005`)** | Recevoir en pleine résolution les sticks, molettes et boutons (GPIO + Logcat) depuis `rc_bridge/` Python | Timeout failsafe de `0.5 s` (remise à zéro + stationnaire), fronts montants uniquement pour les boutons, coupe `rc_plus_bridge` si actif ; config `user://rc_bridge_rx.cfg` | `scripts/rc_bridge_receiver.gd`, `rc_bridge/PROTOCOL.md`, `rc_bridge/rc_bridge.py`, `scripts/main.gd — l.2212-2248`, `tests/run_tests.gd — test 28` | **Implémentée et vérifiable** | Lancement du bridge Python **manuel** (via `rc_bridge/START_RC_BRIDGE.bat`) ; non auto-lancé par Godot. |
| **Serveur de flux HTTP/MJPEG `RcStreamServer` (`127.0.0.1:8080`)** | Diffuser le flux caméra gimbal + HUD HTML Pilot 2 vers l’écran de la DJI RC Plus via `adb reverse` | Encodage JPEG sur thread dédié (`Semaphore`), baisse de trame automatique si encodeur occupé, routes `/`, `/stream.mjpg`, `/telemetry.json`, `/health`, `/cmd`, `/frame.jpg` | `scripts/rc_stream_server.gd — l.1-446`, `scripts/main.gd — _setup_rc_stream_viewport (l.3037), _update_rc_stream (l.3050)`, `tests/run_tests.gd — test 27` | **Implémentée et vérifiable** | Collision de port possible si `web_version/server.js` tourne simultanément (les deux écoutent par défaut sur `127.0.0.1:8080` !). |

### Domaine E — Données, internationalisation et audio

| Fonctionnalité | Utilité & action utilisateur | Règles / validations / données | Fichiers & références | État | Limites / risques |
|---|---|---|---|---|---|
| **Base multi-pilotes & attestations** | Créer/sélectionner/supprimer des pilotes avec progression isolée, stats globales, notes moniteur, export fiche HTML et CSV global | `user://drone_sim_db.json` avec récupération automatique depuis `drone_sim_db.backup.json` ; historique plafonné à 80 vols par pilote | `scripts/database.gd — l.1-332`, `scripts/school_ui.gd — l.69-135`, `tests/run_tests.gd — test 24` | **Implémentée et vérifiable** | Aucun mot de passe ni chiffrement (stockage JSON en clair). |
| **Multilingue EN / FR / AR** | Basculer dynamiquement la langue de l’interface, des missions et de l’école | Parité stricte de toutes les clés vérifiée par `run_tests.gd` (test 21) ; persistance `user://settings.cfg` | `scripts/i18n.gd`, `scripts/academy_data.gd`, `data/school/*.json` | **Implémentée et vérifiable** | Quelques chaînes codées en dur en français/anglais dans `main.gd` (`settings`, `rc_stream`), `graphics_panel.gd` et `rc_frame_overlay.gd`. |
| **Audio procédural hors ligne** | Générer le son de 4 moteurs indépendants liés au RPM et à la santé, vent, pluie, tonnerre et bips UI/proximité | 4 oscillateurs harmoniques panoramiqués L/R, bruit filtré pour vent/pluie | `scripts/audio_fx.gd — l.1-125` | **Implémentée et vérifiable** | Désactivé par défaut (`enabled := false`, l.4) jusqu’à activation par l’utilisateur. |

---

## 4. Écrans et parcours utilisateur

### Vues et écrans principaux

| Écran / Fenêtre | Fichier(s) | Rôle & informations affichées | Actions principales & navigation |
|---|---|---|---|
| **Vue de vol plein écran (`FlightScreenUI`)** | `scripts/flight_screen_ui.gd`, `scripts/main.gd — l.449-456` | HUD caméra minimaliste adaptatif (`FLY CAMERA` pour Mavic 3, `PILOT 2 VIEW` pour Enterprise) : bandeau haut (état, mode, alerte, batterie+ETA, RC, vidéo, sats/RTK), barre gauche (`▲/▼/⌂`), rail droit (`PHOTO/VIDEO`, déclencheur, zoom, playback, cam, `IR/SPLIT/LRF/L2/LED`), mini-carte extensible, ruban `H/D/H.S/V.S`. | Décoller/atterrir, RTH, capture, zoom, basculer capteurs, ouvrir `welcome` (`‹`), `SIM ▾`, `settings` (`⋯`), quitter (`⏻`). |
| **Cadre RC plein écran (`RcFrameOverlay`) / Dock (`DjiRcHud`)** | `scripts/rc_frame_overlay.gd`, `scripts/dji_rc_hud.gd` | Au démarrage normal (`main.gd — l.451`), le simulateur ouvre directement **`rc_frame_mode = true`** et **`view_mode = "fpv"`**. Modes mutuellement exclusifs : `FRAME` / `DOCK` / `OFF` (`K`). | Glisser sticks virtuels, changer modèle `RC/PRO/PLUS`, modes `C/N/S/A`, molettes, `RTH`, `Pause`, `C1/C2`, `5D`, `T/O`, `CAM`, `L1–L3/R1–R3`. |
| **HUD classique & panneaux debug** | `scripts/main.gd — _build_hud (l.683)`, `scripts/pilot_hud.gd` | Compas défilant, horizon artificiel (PFD), arcs radar obstacles, légende thermique, overlay FPV (cap Home, temps restant, alerte NFZ), panneau **`F3` PID & Moteurs M1–M4**. | Pilotage avancé et diagnostic dynamique temps réel. |
| **Modale `welcome`** | `scripts/flight_screen_ui.gd — build_welcome (l.341-417)` | Assistant de démarrage en 3 étapes : Choix pilote + drone → Liaison radio/GNSS → Check-list pré-vol rapide. | Sélectionner/mémoriser pilote & drone, lancement rapide caméra, quitter. |
| **Modale `menu` (Menu principal, `P` / `Esc`)** | `scripts/main.gd — l.3765` | Sélection drone, qualité, éclairage, météo, saut de zone, palette thermique, import `.GLB`, cycle jour/nuit, accès calibration/académie. | Lancer / reconfigurer la simulation. |
| **Modale `sim_menu` (`SIM ▾`)** | `scripts/main.gd — l.4737-4762` | Grille de 19 raccourcis vers tous les outils simulateur. | Académie, Moniteur, Pilotes, Carte, Survey, Logs, Éditeur, Calibration log, Défis, Check-list, PID F3, RC, 2e écran, VR, HUD Classique/Caméra, Menu, Reset, F11, Quitter. |
| **Modale `settings` (`⋯`)** | `scripts/main.gd — l.4660-4735` + `scripts/graphics_panel.gd` | 4 onglets (`Sécurité / Safety`, `Contrôle / Control`, `Caméra / Camera`, `Transmission`) + bouton **Graphismes** injecté dynamiquement. | APAS, Auto-RTH, altitude RTH, failsafe, mode de vol, stick mode, calibration, RC Bridge UDP (5005) mode/expo, caméras/palettes, résolution/qualité RC Stream, langue EN/FR/AR, plein écran. |
| **Modale `cal` (Calibration manettes)** | `scripts/main.gd — l.3918` | État appareil, axes bruts (`Ax0..Ax9`), boutons (`B0..B31`), barres temps réel, courbes expo, statut pont RC Plus ADB. | Presets Xbox / USB 0810, inversion/trim/sensibilité/deadzone/expo, assistant 2/4/13 étapes, gestion profils JSON. |
| **Modale `choose_controller_profile`** | `scripts/main.gd — l.3890` | Choix manuel lorsque deux profils/manettes sont indiscernables par GUID+nom. | Sélectionner le profil approprié. |
| **Modale `academy` (École Pro + L1–L12)** | `scripts/school_ui.gd`, `scripts/main.gd — l.4772, l.4786` | Barre stagiaire isolé, 6 onglets (`5 Modules`, `Missions L1–L12`, `Théorie & Examen`, `Pratique & Check-lists`, `Carnet & Badges`, `Espace Moniteur`) + sous-vues `exam`, `placement`, `debrief`. | Test de niveau, leçons, QCM chronométré, inspection 7 points, démo 3D + vol évalué, attestation HTML. |
| **Autres modales métier** | `scripts/main.gd — l.4182-4642, l.4764` | `map`, `drills`, `survey`, `logs`, `calib_log`, `prep_mission`, `scenario_editor`, `check`, `pilot_prompt`, `pilots`, `instructor`, `playback`. | Édition carte/waypoints, défis chronométrés, photogrammétrie, graphiques boîte noire & exports, calibration log DJI, scénarios custom, base pilotes, injection pannes, replay. |
| **Panneau `GraphicsPanel` (overlay)** | `scripts/graphics_panel.gd` | Fenêtre flottante affichant FPS live, qualité, limite FPS, échelle 3D, mode fenêtre, VSync, motion blur, DoF. | Réglages persistés dans `user://graphics_panel.cfg`. |
| **Fenêtre `2ND SCR` & HUD Web RC Plus** | `scripts/main.gd — l.5108` ; `scripts/rc_stream_server.gd — _PILOT2_HTML (l.307-446)` | Fenêtre secondaire externe avec caméra chase + télémétrie ; page HTML servie à la RC Plus (flux `/stream.mjpg`, radar, gimbal, cam btns `WIDE/ZOOM/THERMAL`, alertes). | Supervision multi-écrans et retour déporté sur la radiocommande. |

### Principaux parcours utilisateur confirmés par le code

1. **Démarrage et premier vol** :
   `START_SIMULATOR.bat` → `godot_version/START_GODOT.bat` → `Main.tscn` (`main.gd:_ready`) → chargement `input_rc`, `rc_plus_bridge`, `rc_stream_server` (`:8080`), `rc_bridge_rx` (`:5005`), préférences (`settings.cfg`) → chargement du dernier drone (défaut `mavic3t`), qualité `med`, mode `RC FRAME`, vue `fpv`, plein écran → vol immédiat (décollage `T` ou gaz `W` > 0,5 / CSC).
2. **Parcours École Pilote Professionnel** :
   `SIM ▾` ou `N` → Modale `academy` → sélection/création du stagiaire → *Test de niveau* (`placement`) ou Module 1 (`theory`: 7 leçons + pays + examen blanc `≥75 %`) → pré-vol interactif 7 points (`practice/inspect`) → *DÉMO* 3D (`_start_school_demo`) ou *VOLER* (`_start_school_exercise`) → notation 5 axes (`SchoolEval.evaluate_exercise`) + débriefing → mise à jour `competencies`, `logbook`, `badges`, baisse progressive de `assist_level` → export HTML *Attestation d'entraînement sur simulateur*.
3. **Parcours Inspection Thermique / Rapport client** :
   Sélection `mavic3t` / `m30t` / `m350rtk` → zone `solar` ou `substation` → caméra `3` (Thermique) ou `4` (Split), palette `V` → repérage défauts chauds + marquage `B` (`PinPoint AR`) + captures `F` (`PNG`) → `SIM ▾` → `LOGS` → export rapport d’inspection HTML (`Analysis.export_inspection_report`) et/ou `.CSV` / `.KML`.
4. **Parcours DJI RC Plus (double voie)** :
   - *Voie 1 (auto via Godot)* : branchement USB → `RcPlusBridge` détecte via `adb devices -l` → lance `rcplus_xbox.exe` → crée/charge `user://controllers/dji_rc_plus.json` → exécute `adb reverse tcp:8080` → la RC affiche `http://127.0.0.1:8080/`.
   - *Voie 2 (manuelle haute résolution via `rc_bridge`)* : `rc_bridge\START_RC_BRIDGE.bat` → assistant Tkinter (sticks, molettes, 14 boutons GPIO/Logcat) → envoi UDP JSON `127.0.0.1:5005` → `RcBridgeReceiver` prend la priorité et stoppe `rc_plus_bridge`.

---

## 5. Utilisateurs, authentification et permissions

- **Authentification** : **Absente**. Il n’existe ni écran de connexion, ni mot de passe, ni hachage, ni jeton de session, ni backend d’identité.
- **Types de profils / usages observables** :
  - **Pilote / Stagiaire** : identifié par une chaîne nettoyée (`_clean_name`, max 32 caractères) dans `scripts/database.gd — l.92-93`. Chaque stagiaire dispose de ses propres missions, historique, compteurs, état `school` (leçons, examen, badges, carnet de vol) isolés dans `user://drone_sim_db.json`. Lors d’un changement de pilote, `SchoolUI.reset_transient_state()` évite la fuite d’un examen ou débriefing vers le stagiaire suivant (`main.gd — l.458-462`).
  - **Moniteur / Instructeur** : ce n’est **pas** un compte distinct protégé. N’importe quel utilisateur présent devant le poste peut ouvrir la Console Moniteur (`I` ou menu `SIM ▾`) et l’onglet *Espace Moniteur* de l’académie pour modifier les observations, affecter des exercices, valider manuellement des modules ou injecter des pannes (`main.gd — l.4598`, `school_ui.gd — l.582`).
- **Contrôles d’accès réseau local** :
  - `RcStreamServer` écoute uniquement sur `127.0.0.1:8080` mais sans authentification, et renvoie l’en-tête `Access-Control-Allow-Origin: *` (`scripts/rc_stream_server.gd — l.6, 226, 286`). La route `/cmd` accepte ainsi toute requête locale pour changer de caméra.
  - `RcBridgeReceiver` écoute en UDP uniquement sur `127.0.0.1:5005` sans authentification ni signature de paquet (`scripts/rc_bridge_receiver.gd — l.8-9`).
- **Données sensibles** : Aucun secret, mot de passe, clé API, certificat ou fichier `.env` n’a été détecté dans l’espace de travail. Les seuls identifiants persistés localement sont les noms de pilotes saisis, les GUID USB des manettes et (dans `rc_bridge/profiles/`) les numéros de série ADB des radiocommandes déjà appairées (ex. fichiers `rc_bridge/profiles/*.json`, dont les noms incluent un identifiant matériel — contenu non reproduit ici par prudence).

---

## 6. Données et règles métier

### Fichiers de données embarqués (lecture seule dans `res://`)
- **`data/school/modules.json`** : 5 modules (`m1_theory` à `m5_special`), durée, prérequis, critères de réussite, libellés EN/FR/AR.
- **`data/school/theory.json`** : 7 leçons + banque de questions d’examen blanc (`pass_pct = 75`, durée 600 s).
- **`data/school/exercises.json`** : exercices pratiques répartis en `basics`, `mastery`, `emergency`, `special` (191 lignes).
- **`data/school/regulations.json`** : 6 packs pays (`EU`, `FR`, `TN`, `MA`, `US`, `CA`) avec `max_alt_m`, `vlos_required`, `night_allowed`, `registration_threshold_g`, `source` et `updated_at`.
- **`data/school/checklists.json`** : 7 points d’inspection pré-vol + listes avant/pendant/après vol.
- **`data/school/badges.json`** : 10 badges et leur condition (`ex_hover`, `m1_theory`, `preflight`, etc.).
- **`resources/pid/*.tres` (7)**, **`resources/rc/*.tres` (5)**, **`resources/weather/*.tres` (9)** : ressources Godot typées.

### Fichiers persistés localement (`user://` = `%APPDATA%\Godot\app_userdata\Enterprise Drone Simulator\`)

| Fichier / Dossier | Producteur | Contenu / schéma principal | Règles métier visibles |
|---|---|---|---|
| `drone_sim_db.json` (+ `.backup.json`) | `scripts/database.gd` | `{version:1, last_pilot, pilots:{<nom>:{created_at, last_active, total_flights, total_flight_sec, total_crashes, total_photos, total_pins, missions:{...}, history:[<=80], instructor_note, school:{...}}}}` | Backup automatique avant chaque écriture et restauration auto si JSON corrompu ; `history` borné à 80 entrées ; `school.logbook` borné à 150. |
| `academy.cfg` | `scripts/academy_data.gd` | Sections par ID de mission (`stars`, `best`, `passed`) | Meilleurs scores/étoiles conservés via `maxi`. |
| `settings.cfg` | `scripts/i18n.gd`, `scripts/flight_screen_ui.gd` | Langue active (`en/fr/ar`), `last_pilot`, `last_drone`, `fullscreen` | Rechargé au lancement pour mémoriser pilote et appareil. |
| `graphics_panel.cfg` | `scripts/graphics_panel.gd` | Qualité, limite FPS, échelle 3D, fenêtre, VSync, motion blur, DoF | Réappliqué automatiquement au `_ready` du panneau. |
| `rc_config.cfg` | `scripts/input_rc.gd` | Config fallback si aucun profil JSON par manette n’est actif | Mode 1–3, deadzone, expo, `disconnect_failsafe`, axes/inv/trim/sens. |
| `rc_bridge_rx.cfg` | `scripts/rc_bridge_receiver.gd` | `mode` (1–3), `expo` (0–0,85), `deadzone` (0–0,25) | Chargé au démarrage du récepteur UDP. |
| `controllers/<guid>_<nom>.json` (+ `backups/`) | `scripts/controller_profile.gd` | Profil complet par manette (version 1, axes + min/max/center/dz/expo/sens, boutons, `calibrated`, `unrecognized`) | Backup horodaté avant écrasement/suppression/renommage ; `import_profile` crée un chemin unique pour éviter d’écraser. |
| `controllers/dji_rc_plus.json` | `scripts/rc_plus_bridge.gd` | Profil dédié pont Xbox 360 (`axes` Xbox 0,1,2,3) | Sélectionné automatiquement quand le pont est actif et une manette Xbox détectée. |
| `regulations_custom.json` | `scripts/school_data.gd` | Surcharges utilisateur des plafonds/packs pays | Fusionné par-dessus `res://data/school/regulations.json`. |
| `custom_scenarios.json` | `scripts/main.gd` | Tableau d’objets `{kind, x, y, z}` (`obstacle` ou `thermal`) | Chargé automatiquement au démarrage. |
| `logs/rcplus_bridge.log` & `rcplus_bridge_proc.log` | `scripts/rc_plus_bridge.gd` | Journaux d’état et erreurs ADB/ViGEmBus | `rcplus_bridge.log` tronqué vers ~32–40 Ko max. |
| Exports générés à la demande | `main.gd`, `database.gd`, `analysis.gd`, `school_eval.gd` | `snap_*.png`, `flight_log_*.csv`, `flight_track_*.kml`, `pilots_database_*.csv`, `fiche_pilote_*.html`, `rapport_inspection_*.html`, `attestation_ecole_*.html` | Horodatés UNIX pour éviter les collisions (sauf `attestation_ecole_<nom>.html`). |

### Règles métier remarquables
- **Évaluation École 5 axes** (`scripts/school_eval.gd — l.107-166`) : score pondéré `precision*0.24 + smoothness*0.16 + safety*0.26 + procedures*0.18 + decisions*0.16`. Une faute éliminatoire force **`passed = false`** et **`grade = "F"`** indépendamment du score.
- **Adaptation automatique d’assistance** (`scripts/school_eval.gd — l.185-189`) : chaque réussite propre (`>=82`) incrémente `assist_level` de `0` jusqu’à `3` (mode examen autonome).
- **Attestation d’entraînement** (`scripts/database.gd — l.252`, `scripts/school_eval.gd — l.271-278`) : mention explicite *« Attestation d'entraînement sur simulateur »* et avertissement qu’elle ne remplace pas une licence officielle.
- **Réserve mission** (`scripts/flight_planner.gd — l.24-31`) : marge batterie `>=20 %` après ajout de `+18 %` de réserve vent pour juger une mission `safe`.
- **Sécurité manette** (`scripts/input_rc.gd — l.738-743`) : axes ignorés à la connexion tant que tous les sticks ne sont pas revenus sous `0.15` du centre.

---

## 7. API et intégrations

Le projet n’expose **aucune API cloud/Internet**. Toutes les communications réseau sont strictement **locales (`127.0.0.1`)**.

### A. Serveur HTTP / MJPEG intégré à Godot (`scripts/rc_stream_server.gd`)
- **Bind** : `127.0.0.1:8080` (`DEFAULT_PORT := 8080`), démarré dans `main.gd:3048` (hors `--bench`).
- **Authentification** : aucune. En-tête CORS `Access-Control-Allow-Origin: *`.

| Route | Méthode | Rôle | Données / Réponse | Limites / erreurs visibles |
|---|---|---|---|---|
| `/` (ou autre chemin non reconnu) | `GET` | Sert le HUD Web DJI Pilot 2 embarqué (`_PILOT2_HTML`) | `200 OK`, `text/html; charset=utf-8` | Toute route inconnue renvoie la page HTML (pas de 404). |
| `/stream.mjpg` | `GET` | Flux vidéo caméra gimbal en continu | `200 OK`, `multipart/x-mixed-replace; boundary=rcplusframe` | Envoie la dernière JPEG dès que `seq` change ; abandonne les frames intermédiaires. |
| `/frame.jpg` | `GET` | Dernière image JPEG encodée | `200 OK` (`image/jpeg`) ou `503 Service Unavailable` (`No frame yet`) | — |
| `/telemetry.json` | `GET` | Instantané télémétrie JSON (`drone`, `mode`, `state`, `rec`, `rtk`, `sats`, `sig`, `batt`, `volt`, `alt`, `dist`, `hspd`, `vspd`, `gimbal`, `x`, `z`, `yaw`, `cam_mode`, `has_thermal`, `alert`) | `200 OK`, `application/json; charset=utf-8` | — |
| `/health` | `GET` | État et performances d’encodage (`ok`, `fps`, `encode_ms`, `latency_ms`, `seq`, `clients`) | `200 OK`, `application/json; charset=utf-8` | — |
| `/cmd` | `GET` | File de commandes depuis la RC (ex. `/cmd?cam=thermal`) | `200 OK`, `{"ok":true}` | Sans validation d’auth ; seul le paramètre `cam` (`wide`/`zoom`/`thermal` filtré par `has_thermal`) est traité dans `main.gd:3055-3061`. |

### B. Récepteur UDP JSON (`scripts/rc_bridge_receiver.gd` ↔ `rc_bridge/PROTOCOL.md`)
- **Transport** : UDP unicast IPv4, `127.0.0.1:5005`, JSON UTF-8, protocole `v: 1`.
- **Échange** : `seq`, `ts_ms`, `device.{serial,model,profile}`, `connected`, `axes.<cmd>.{raw,norm}` (`yaw`, `throttle`, `roll`, `pitch`, `gimbal_wheel`, `zoom_wheel`, normalisés linéairement sans courbe ni zone morte), `buttons` (`rth`, `pause`, `photo`, `rec`, `mode_switch`, `c1`, `c2`, `c3`, `fn`).
- **Sécurité / résilience** : pas d’auth ; timeout de `0.5 s` déclenchant remise à zéro et maintien stationnaire. Heartbeat 20 Hz côté `rc_bridge`.

### C. Intégration système / processus externes locaux
- **`tools/rcplus_xbox.exe`** (compilé depuis `tools/rcplus_xbox.py`) invoqué par `RcPlusBridge` (`scripts/rc_plus_bridge.gd`) :
  - `--probe` : sonde ADB (`adb devices -l`), codes retour `0` (`PROBE_OK`), `1` (`PROBE_NO_DEVICE`), `2` (`PROBE_ADB_MISSING`), `3` (`PROBE_ADB_ERROR`), `4` (`PROBE_UNAUTHORIZED`).
  - `--log <chemin>` : lance le pont `DJI embedded joystick` → manette Xbox 360 virtuelle (`vgamepad` / ViGEmBus).
  - `--reverse <port>` / `--unreverse <port>` : configure/retire `adb reverse tcp:<port>` et ouvre `http://localhost:<port>` sur la RC.
- **`OS.shell_open(...)`** : ouvre les fichiers HTML générés et le dossier `user://` dans le navigateur / explorateur Windows (`main.gd:4367, 4594, 4626, 4766`, `school_ui.gd:568`).
- **TTS système** : `DisplayServer.tts_get_voices_for_language` / `tts_speak` (`virtual_instructor.gd:26-34`).

---

## 8. Installation et exécution

Aucune installation Internet n’est requise pour lancer le package Windows x64 fourni.

| Action | Commande / Fichier | Fichier justificatif | Statut |
|---|---|---|---|
| **Prérequis Windows** | Pilote GPU compatible **Vulkan** (Godot 4.3 Forward+). Si erreur `VCRUNTIME140.dll`, exécuter `godot_version\redist\vc_redist.x64.exe`. Pour DJI RC Plus (voie Xbox), installer `godot_version\redist\ViGEmBusSetup_x64.msi`. | `LIRE_EN_PREMIER_OFFLINE.txt — l.16-24`, `godot_version/redist/` | Confirmé |
| **Lancer Godot (recommandé)** | Double-cliquer `START_SIMULATOR.bat` (appelle `godot_version\START_GODOT.bat`) qui exécute : `godot_version\tools\godot\Godot_v4.3-stable_win64.exe --path godot_version\godot_project` | `START_SIMULATOR.bat`, `godot_version/START_GODOT.bat` | Confirmé |
| **Lancer le pont `rc_bridge` (optionnel)** | `rc_bridge\START_RC_BRIDGE.bat` (exécute `python rc_bridge.py %*`) — prérequis Python : `pip install -r rc_bridge\requirements.txt` (`vgamepad>=0.2.0` si mode Xbox optionnel) | `rc_bridge/START_RC_BRIDGE.bat`, `rc_bridge/requirements.txt` | Confirmé (*dépend de Python sur la machine*) |
| **Copier `tools\` vers un export `.exe`** | `godot_version\godot_project\tools\COPY_TOOLS_TO_EXPORT.bat "C:\chemin\export"` | `godot_version/godot_project/tools/COPY_TOOLS_TO_EXPORT.bat` | Confirmé |
| **Lancer la version Web héritée** | `START_WEB_LEGACY.bat` (appelle `web_version\START_WEB.bat` → `web_version\tools\node\node.exe server.js`) | `START_WEB_LEGACY.bat`, `web_version/START_WEB.bat` | Confirmé |
| **Tests headless Godot (suite principale)** | `godot_version\tools\godot\Godot_v4.3-stable_win64_console.exe --headless --path godot_version\godot_project --script res://tests/run_tests.gd` | `ARCHITECTURE.md — l.31`, `tests/run_tests.gd — l.3` | Confirmé (non exécuté, voir §9) |
| **Autres tests Godot** | Mêmes options avec `--script res://tests/test_flight_dynamics.gd`, `test_stability_controller.gd`, `test_nav_hold.gd`, `test_battery_system.gd`, `diag_main_flight.gd` | En-têtes des fichiers `tests/test_*.gd` | Confirmé (non exécutés) |
| **Tests Python `rc_bridge`** | `python -m unittest discover -s rc_bridge\tests -v` | `rc_bridge/tests/test_rc_bridge.py` | **À confirmer** (commande déduite, non listée dans un script) |
| **Mode benchmark Godot** | Ajouter `-- --bench --cap=<dir> --cap-prefix=<pref>` | `scripts/main.gd — l.424, 439-447` | **À confirmer** (déduit des arguments `OS.get_cmdline_user_args()`) |
| **Variables d’environnement** | `PORT` (uniquement pour `web_version/server.js`, défaut `8080`). Aucune variable d’environnement requise identifiée dans les scripts Godot. | `web_version/server.js — l.11` | Confirmé |

---

## 9. Tests et état technique

### Suites de tests présentes dans le projet

| Fichier | Type | Couverture observable |
|---|---|---|
| `godot_version/godot_project/tests/run_tests.gd` (669 lignes, 28 blocs) | Unitaire + intégration headless | Specs 5 drones & charges utiles M350, effet de sol, dégâts, capteurs/RTK, crosshatch, expo RC, batterie froid, calibration log DJI, débriefing/recouvrement/rapport HTML, wording attestation, `WorldFx`, `WorldZones`, profils `.tres` RC & textures, `WorldExpansion`, `InputRC`, `FlightPlanner`, PID/mixeur/CSC/panne moteur, `AcademyData`, parité exacte **EN/FR/AR**, École Pro (5 modules, placement, rubrique 5 axes, fautes éliminatoires, badges, TTS, attestation), ergonomie `FlightScreenUI`, isolation multi-pilotes DB, simulation multi-manettes USB (backup/rename/export/import/indiscernables), `RcPlusBridge` (`--probe` & lifecycle), `RcStreamServer` (JPEG <150 ms, `/`, `/frame.jpg`, `/cmd`), `RcBridgeReceiver` (UDP, modes 1/2/3, expo, timeout 0,5 s, fronts montants). |
| `tests/test_flight_dynamics.gd` (101 lignes) | Intégration Jolt 240 Hz | Masse/inertie/CoM, décollage, stationnaire, vol horizontal, lacet, décélération, atterrissage, consommation Wh. |
| `tests/test_stability_controller.gd` (111 lignes) | Intégration Jolt 240 Hz | Maintien horizontal avec IMU, roulis, tangage av/ar, lacet, retour neutre, récupération perturbation couple, inversions rapides. |
| `tests/test_nav_hold.gd` (160 lignes) | Intégration Jolt 240 Hz | Roundtrip géodésique, Pos Hold / Alt Hold, dérive, perturbations H/V, priorité stick pilote, transitions de mode, repli perte GPS → `alt_hold` et reprise. |
| `tests/test_battery_system.gd` (114 lignes) | Intégration Jolt 240 Hz | Init 5 drones, puissance élec > méca, coulomb counting, sag montée vs récupération descente, protection niveau 4, échauffement ESC/moteurs, vieillissement `SOH` au swap. |
| `tests/diag_main_flight.gd` (64 lignes) | Diagnostic live `Main.tscn` | Trace la chaîne complète entrées → sticks → PID → mixeur → moteurs → `RigidBody3D`. |
| `rc_bridge/tests/test_rc_bridge.py` (507 lignes) | Unittest Python | Parsing `adb devices` et `getevent -lp`, normalisation pleine résolution, wizard GPIO + `no_signal`, profils séparés + UDP JSON, parsing/debounce logcat, isolation des 14 boutons RC Plus, molettes, verrouillage/backup/duplication/import/export, heartbeat 20 Hz. |

### Pourquoi les tests n’ont pas été exécutés
Conformément aux limites d’action strictes (*« Ne lance le projet ou ses tests que si l’environnement le permet sans risque de modifier des données ni de déclencher une action extérieure »*) :
- **`tests/run_tests.gd`** écrit et/ou modifie des fichiers dans `%APPDATA%\Godot\app_userdata\Enterprise Drone Simulator\` (tests 11, 22, 23, 24, 25, 26 : rapports HTML, attestations, `settings.cfg`, `drone_sim_db.json`, profils et backups `controllers/`, `logs/rcplus_bridge.log`) et exécute `rcplus_xbox.exe --probe` qui interroge `adb devices -l` (interaction matérielle/processus externe).
- **`test_rc_bridge.py`** et les autres tests Godot n’ont pas été lancés afin de maintenir un audit strictement sans effet de bord ni création de caches/fichiers temporaires. **Aucun test n’est donc déclaré « réussi » à l’exécution dans cette analyse.**

### Parties sans tests automatisés visibles
- Rendu visuel réel **Forward+**, shaders eau/ciel/nuages, `MotionBlurCompositor` (GLSL compute).
- Comportement physique des 18 zones 3D et collisions `StaticBody3D` en scène complète (les tests Jolt 240 Hz utilisent un sol box simple).
- Mode VR (`OpenXR` / stéréo), fenêtre secondaire (`2ND SCR`).
- Import réel d’un modèle `.GLB/.GLTF` externe et comportement de `graphics_panel.gd`.
- Boutons/flux interactifs complets de `main.gd` (`map`, `survey`, `scenario_editor`, `replay`) et de l’UI Tkinter `rc_bridge/rc_bridge.py`.

### Constats techniques vérifiés vs risques supposés
- **Constat vérifié** : `main.gd` fait **5 202 lignes** (forte centralisation).
- **Constat vérifié** : `graphics_panel.gd:113` recherche un bouton nommé exactement `"Sécurité / Safety"` pour s’accrocher au menu Paramètres (fragile si le libellé est traduit ou modifié).
- **Constat vérifié** : `rc_stream_server.gd` et `web_version/server.js` utilisent tous deux le port `8080` sur `127.0.0.1` par défaut (conflit si lancés en parallèle).
- **Risque supposé** : sous PC modeste sans pilote Vulkan récent, Forward+ peut ne pas démarrer ou subir de fortes chutes de FPS (d’où l’intérêt du préréglage `LOW` et de `graphics_panel.gd`).
- **Risque supposé** : absence de synchronisation/verrouillage explicite entre `user://academy.cfg` et `user://drone_sim_db.json` pouvant créer des écarts d’affichage ou de progression.

---

## 10. Éléments incomplets et questions ouvertes

| Point / Incohérence | Observation concrète | Référence |
|---|---|---|
| **Dérive doc ↔ code (`GUIDE_GODOT_FR.md`)** | Annonce `GL Compatibility (OpenGL ES3)` et un ancien chemin `D:\Application\enterprise_drone_sim\godot_project\`, alors que le projet tourne en `Forward Plus` + `JoltPhysics3D 240 Hz` et ne mentionne ni l’École 5 modules, ni `RcStreamServer`, ni `rc_bridge`. | `GUIDE_GODOT_FR.md — l.4, 31, 41`, `project.godot — l.16, 35-36` |
| **Dérive doc ↔ code (`web_version/README_OFFLINE.md`)** | Indique de lancer `START_SIMULATOR.bat` pour la version Web, alors qu’à la racine ce `.bat` lance Godot (il faut `START_WEB_LEGACY.bat` ou `web_version\START_WEB.bat`). | `web_version/README_OFFLINE.md — l.6`, `START_SIMULATOR.bat` |
| **Profils PID non validés** | Les 7 `.tres` de `resources/pid/` ont `manual_verified = false` ; `ARCHITECTURE.md` signale les inerties, `k_T`, `k_Q`, `tau_m`, traînée et `R_int` comme `[ESTIMÉ]`. | `resources/pid/*.tres`, `ARCHITECTURE.md — l.26`, `scripts/drone_physics_config.gd — l.4` |
| **Textes mixtes / codés en dur** | Bien que `I18n` ait une parité EN/FR/AR vérifiée par test, plusieurs chaînes de `main.gd` (`settings` : `"Sécurité / Safety"`, `"RC Bridge UDP (5005): "`, `"Video: 1080p"` alors que `rc_stream_res` vaut `1280×720`), `graphics_panel.gd` et `rc_frame_overlay.gd` sont codées en dur. | `scripts/main.gd — l.308, 4661, 4684, 4731`, `scripts/graphics_panel.gd — l.29-37, 113` |
| **Règlements pays `TN` et `MA`** | Explicitement marqués comme *« Template / Modèle à vérifier »* — les seuils exacts restent **à confirmer** auprès de l’OACA / DGAC. | `data/school/regulations.json — l.39-70` |
| **Mode `REC` (vidéo)** | Met à jour `recording` et `rec_sec` mais ne semble pas enregistrer de flux vidéo sur disque (**à confirmer**). | `scripts/main.gd — _toggle_rec (l.1981), l.2165` |
| **Étiquettes mode `RC Plus` (`F/N/S`) vs HUD (`C/N/S/A`)** | `dji_rc_plus.tres` définit `flight_mode_labels = ["F", "N", "S"]` mais le bandeau de switching dans `dji_rc_hud.gd` et `rc_frame_overlay.gd` affiche toujours `C / N / S / A`. | `resources/rc/dji_rc_plus.tres — l.19`, `scripts/dji_rc_hud.gd`, `scripts/rc_frame_overlay.gd` |
| **Double persistance `academy.cfg` / `drone_sim_db.json`** | **À confirmer** : quelle source doit faire autorité si elles divergent ? | `scripts/academy_data.gd — l.4`, `scripts/database.gd — l.7` |
| **Import `.GLB/.GLTF` personnalisé** | Non vérifié sur fichier réel (collision, échelle, texture, orientation des axes). **À confirmer**. | `scripts/main.gd — l.411`, `scripts/drone_builder.gd` |
| **Statut de `rc_bridge/` et `web_version/`** | **À confirmer** : `web_version/` est-il destiné à être archivé ou maintenu en parallèle ? Et `rc_bridge/` est-il destiné à remplacer `tools/rcplus_xbox.exe` à terme ? | `START_WEB_LEGACY.bat`, `rc_bridge/rc_bridge.py`, `scripts/rc_bridge_receiver.gd` |
| **Conflit potentiel sur le bouton `Sécurité / Safety`** | `graphics_panel.gd` cessera d’afficher le bouton « Graphismes » si le libellé est modifié ou traduit. | `scripts/graphics_panel.gd — l.113` |
| **Sécurité / confidentialité des logs** | `rc_bridge/profiles/` contient des fichiers nommés avec des numéros de série matériels réels (dont un backup dossier). **À confirmer** si ces profils personnels doivent rester dans un package distribué. | `rc_bridge/profiles/` |

---

## 11. Conclusion

### Description précise du projet
**Enterprise Drone Simulator (Godot 4.3)** est un simulateur de drones professionnels **100 % hors ligne sous Windows x64**, propulsé par **Jolt Physics 3D à 240 Hz** et **Forward+**. Il combine une simulation physique quadrotor détaillée (5 drones DJI + 3 charges utiles M350 RTK), un environnement 3D procédural de 1200×1200 m, une suite de capteurs entreprise (IR, Split, LRF, LiDAR L2), un double système de formation (Académie L1–L12 + École Pro 5 modules JSON), une gestion multi-stagiaires locale et une intégration avancée de radiocommandes physiques (USB/Xbox/`VID_0810`, DJI RC Plus via ADB/ViGEmBus, pont UDP 5005, flux caméra MJPEG sur HTTP 8080).

### Fonctionnalités confirmées majeures
- Dynamique quadrotor Jolt 240 Hz, PID en cascade 4 niveaux, mixeur X-Quad priorisant la stabilité, CSC.
- Batterie LiPo électrique/thermique avec 4 niveaux de protection et vieillissement `SOH`.
- Capteurs bruités (IMU, Baro, GPS/RTK, Compas avec interférence HT) et dégâts structurels par pièce.
- 5 drones (`Mavic 3 / 3E / 3T / M30T / M350 RTK`), charges utiles `H20T / H30T / L2`, 18 zones 3D, météo dynamique (9 `.tres`).
- Thermique IR (3 palettes) + Split + LRF + LiDAR L2 + PinPoints + Photo PNG + grille Crosshatch + exports CSV/KML/HTML.
- Académie L1–L12 + École Pilote Pro (5 modules JSON, test de niveau, examen blanc, pré-vol 7 points, notation 5 axes, fautes éliminatoires, carnet de vol, badges, TTS, attestation HTML).
- Base multi-pilotes JSON isolée avec backup, Console Moniteur (`I`), interface EN/FR/AR, audio procédural.
- DJI RC interactive (`DOCK`/`FRAME`/`OFF`), profils manettes JSON isolés + wizard 13 étapes, `RcPlusBridge`, `RcBridgeReceiver` (`127.0.0.1:5005`), `RcStreamServer` (`127.0.0.1:8080`).

### Limites et incertitudes les plus importantes
- Paramètres physiques et PID **non vérifiés sur matériel réel** (`manual_verified = false`).
- Tests non exécutés durant cet audit (écriture dans `user://` et invocation de `adb`).
- Absence d’authentification (poste mono-usage/formation hors ligne).
- Forte centralisation dans `main.gd` (5 202 lignes) et documentation partiellement obsolète (`GUIDE_GODOT_FR.md`).
- Règlements `TN`/`MA` à valider ; enregistrement vidéo réel (`REC`) absent ; conflit de port `8080` avec `web_version`.

### Fichiers à lire en priorité pour comprendre le projet
1. `godot_version/godot_project/project.godot` — configuration moteur, Jolt 240 Hz, Forward+, autoloads.
2. `godot_version/godot_project/scripts/drone_data.gd` — référentiel drones, charges utiles, GPS et grilles.
3. `godot_version/godot_project/scripts/flight_physics.gd` — dynamique quadrotor, PID 4 niveaux, mixeur et batterie thermique.
4. `godot_version/godot_project/scripts/input_rc.gd` & `controller_profile.gd` — gestion complète des manettes et wizards.
5. `godot_version/godot_project/scripts/rc_bridge_receiver.gd`, `rc_plus_bridge.gd`, `rc_stream_server.gd` & `rc_bridge/PROTOCOL.md` — intégration matérielle DJI RC Plus.
6. `godot_version/godot_project/scripts/school_data.gd`, `school_eval.gd`, `school_ui.gd` & `database.gd` — école pro 5 modules et persistance multi-pilotes.
7. `godot_version/godot_project/scripts/main.gd` — orchestration centrale (commencer par `_ready`, `_physics_process`, `_process`, `_show_modal`).
8. `godot_version/godot_project/tests/run_tests.gd` — meilleure spécification vivante des contrats fonctionnels du projet.

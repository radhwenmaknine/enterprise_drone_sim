# Guide Complet Godot 4 (Français) — Enterprise Drone Simulator

Votre projet complet **Godot 4 (GL Compatibility / PC faible)** est prêt dans :
`D:\Application\enterprise_drone_sim\godot_project\`

Il conserve **toutes les fonctionnalités** de la version Web :
- **5 drones** (`Mavic 3`, `Mavic 3E`, `Mavic 3T`, `Matrice 30T`, `Matrice 350 RTK`) + **import natif `.GLB`/`.GLTF`** (100 % hors ligne !)
- **DJI RC interactive** à l'écran (`RC` / `PRO` / `PLUS`) avec sticks glissables + OLED + modes `C/N/S/A` + LEDs batterie + badge **`USB LINKED`**
- **Support Manette Xbox & USB `VID_0810`** corrigé (`R=Ax5, P=Ax2 INV`) + **Assistant auto-calibration stick droit (2 étapes)** + vibrations haptiques + `Auto-Trim`
- **Monde 3D vivant** : Ferme solaire (`92°C` / `78°C`), Poste HT (`86°C` / `98°C`), Entrepôt + cheminée (`115°C`), Grue, Forêt SAR (2 randonneurs `37°C` + feu `145°C` + SUV gyrophare), 4 éoliennes rotatives, voiture sur route, station **D-RTK 2**, **NFZ** rouge, nuages, collines
- **Capteurs Pro** : **Thermique IR** (`Ironbow` / `White Hot` / `Black Hot`), **LRF faisceau 3D**, **LiDAR L2 (`MultiMeshInstance3D`)**, **Phare SpotLight**, **Pluie**, **Nuit / Heure Dorée / Brouillard**, **POI Orbit**, **Terrain Follow (`TF`)**, **GSD cm/px**, **Arrière-plan audio procédural**
- **Missions & Exports** : **Grille / Double-Grille 3D Crosshatch**, **PinPoints AR (`B`)**, **Export `.CSV` & `.KML`**, **Replay de vol**, **Académie Pilote `L1–L12` (Débutant → Pro)** + **Guide Vol Réel**, **EN / FR / AR**

---

## Étape 1 — Télécharger & installer Godot 4 (gratuit, léger, hors ligne)
1. Allez sur le site officiel : `https://godotengine.org/download/windows/`
2. Téléchargez **Godot Engine 4.x (Standard)** *(pas besoin de la version .NET / C#)*. (~60 Mo, zip portable !)
3. Extrayez `Godot_v4.x_win64.exe` dans un dossier (ex. `D:\Tools\Godot\`). **Aucune installation complexe requise.**

---

## Étape 2 — Ouvrir et lancer le simulateur
1. Double-cliquez sur **`Godot_v4.x_win64.exe`**.
2. Cliquez sur **`Import`** → sélectionnez :
   `D:\Application\enterprise_drone_sim\godot_project\project.godot`
3. Cliquez sur **`Import & Edit`**.
4. Une fois ouvert, appuyez sur **`F5`** (ou le bouton **▶ Play** en haut à droite) pour lancer immédiatement le simulateur !

> **Astuce PC faible :** le projet est déjà configuré en **`GL Compatibility` (OpenGL ES3)** — le mode le plus fluide et le moins gourmand en GPU/RAM dans Godot 4.

---

## Étape 3 — Configurer votre manette Xbox / USB `VID_0810`
1. Branchez votre manette USB avant ou pendant l'exécution.
2. Appuyez sur **`CAL`** dans la barre supérieure du simulateur.
3. Cliquez sur **`AUTO-CALIBRER STICK DROIT`** :
   - **Étape 1/2** : poussez le stick droit tout à **DROITE** (`→`), puis relâchez.
   - **Étape 2/2** : poussez le stick droit tout en **HAUT / AVANT** (`↑`).
4. Ou cliquez directement sur **`USB 0810 (R=Ax5, P=Ax2)`** / **`XBOX / STANDARD`**.
5. Si le drone dérive légèrement au neutre, cliquez sur **`CENTRER STICKS (TRIM)`**. Tout est sauvegardé dans `user://rc_config.cfg`.

---

## Étape 4 — Exporter en véritable `.exe` Windows (100 % autonome & hors ligne)
1. Dans Godot : menu **`Editor` → `Manage Export Templates…`** → téléchargez le template correspondant à votre version de Godot (une seule fois).
2. Menu **`Project` → `Export…`** → **`Add…` → `Windows Desktop`**.
3. Choisissez un chemin de sortie, ex. `D:\Builds\EnterpriseDroneSim.exe`.
4. Cliquez sur **`Export Project…`** (décochez *Export With Debug* pour un fichier plus léger et plus rapide).
5. Vous obtenez un **vrai exécutable Windows portable** (sans navigateur, sans Node.js, sans serveur local) !

---

## Étape 5 — Emplacement des fichiers exportés (Photos / CSV / KML / Sauvegardes)
Godot sauvegarde automatiquement les données utilisateur dans `user://` :
- Windows : `%APPDATA%\Godot\app_userdata\Enterprise Drone Simulator\`
  - `snap_*.png` (photos capturées avec `F` / `X`)
  - `flight_log_*.csv` (télémétrie Excel)
  - `flight_track_*.kml` (trajectoire Google Earth)
  - `academy.cfg` (étoiles et progression `L1–L12`)
  - `rc_config.cfg` (calibration manette)
  - `settings.cfg` (langue `EN/FR/AR`)

---

## Étape 6 — Raccourcis Clavier
| Touche | Action |
|---|---|
| `W / S` | Monter / Descendre (Throttle) |
| `A / D` | Rotation (Yaw) |
| `Flèches` | Avant / Arrière / Gauche / Droite (Pitch / Roll) |
| `T` | Décoller / Atterrir |
| `H` | RTH (Retour maison) |
| `M` | Mode de vol (`C / N / S / A`) |
| `C` | Vue (`FPV / Chase / Orbit` + clic droit souris) |
| `1 / 2 / 3` | Caméra (`Large / Zoom / Thermique`) |
| `V` | Palette Thermique (`Ironbow / White / Black Hot`) |
| `Q / E` | Incliner la nacelle (Gimbal) |
| `Z / X` | Zoom − / + |
| `L` | Laser Rangefinder (LRF faisceau 3D) |
| `B` | Poser un marqueur AR PinPoint |
| `U` | Phare Spotlight (Nuit) |
| `O` | Scanner LiDAR L2 (nuage de points) |
| `J` | Orbite POI automatique |
| `F` | Prendre une photo PNG |
| `K` | Afficher / masquer la DJI RC |
| `N` | Ouvrir l'Académie (`L1–L12`) |
| `P / Esc` | Menu principal |

---

## Étape 7 — Transition vers un Vrai Drone
1. Validez **L1 → L2 → L3 → L4** dans l'Académie (`N`) avec **≥ 2 étoiles** et votre manette.
2. Entraînez-vous au **L10 (dérive `ATTI` sans GPS)** pour savoir réagir si le signal GPS baisse près d'un bâtiment.
3. Ouvrez l'onglet **`GUIDE VOL RÉEL`** dans l'Académie pour la check-list finale (espace aérien, vent `< 7 m/s`, RTH `+15m`, batteries `>85%`, hélices).

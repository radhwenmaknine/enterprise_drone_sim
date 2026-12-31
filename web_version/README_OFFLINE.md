# Enterprise Drone Simulator — Version Web Legacy (Hors Ligne)

Cette version **Three.js** est conservée à titre *legacy*. La version principale du projet se trouve dans `godot_version/godot_project/` (Godot 4.3, Forward+, Jolt 240 Hz).

## Lancement hors ligne
- **Recommandé (double-clic)** : `START_WEB.bat` (ou `START_WEB_LEGACY.bat` à la racine)
  - Démarre le serveur HTTP local sans dépendance (`server.js`) sur **`http://127.0.0.1:8081`** *(port modifié de `8080` à `8081` pour éviter tout conflit avec `rc_stream_server.gd` de la version Godot)*.
  - Vous pouvez surcharger le port via la variable d’environnement `PORT` (ex. `set PORT=8082`).
  - Si le port est déjà occupé, `server.js` affiche un message explicite et s’arrête proprement sans plantage.
- **Mode direct** : double-cliquez sur `index.html` (fonctionne hors ligne sans Node.js ; les imports `.GLB` Draco et WebHID nécessitent toutefois le serveur HTTP local).

> Note : le binaire portable `web_version/tools/node/node.exe` n’est **pas** inclus dans le dépôt GitHub ; installez Node.js localement pour utiliser `server.js`.

## Bibliothèques locales (`vendor/`)
- `three.min.js` (Three.js `r128`)
- `GLTFLoader.js`, `DRACOLoader.js` & `draco/`
- `OrbitControls.js`, `Sky.js`, `RoomEnvironment.js`, `RoundedBoxGeometry.js`

## Raccourcis rapides
- **Vol** : `W/S` Gaz · `A/D` Lacet · `Flèches` Tangage/Roulis · `T` Décoller/Atterrir · `H` RTH · `M` Mode (`C/N/S/A`)
- **Caméra & capteurs** : `1–4` Wide/Zoom/Thermal/Split · `Q/E` Nacelle · `Z/X` Zoom · `C` Vue · `V` Palette · `L` LRF · `U` Phare · `O` LiDAR · `B` PinPoint · `F` Photo
- **Interface** : `K` DJI RC *(fonctions matérielles RC : non testées avec matériel)* · `N` Académie · `P` Menu · sélecteur `EN / FR / AR`

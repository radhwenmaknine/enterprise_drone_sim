# Enterprise Drone Simulator — 100% Offline Setup

Everything required to run this simulator offline is already downloaded locally in this folder. No internet connection or CDN is required.

## How to Launch Offline
- **Recommended (double-click):** `START_SIMULATOR.bat`
  - Starts the zero-dependency local server (`server.js`) at `http://127.0.0.1:8080` and opens your browser automatically.
  - Recommended because it enables **Draco-compressed `.GLB` drone imports**, **WebHID USB DJI RC pairing**, and consistent **`localStorage`** progress saving.
- **Direct mode:** Double-click `index.html` (works completely offline without Node.js; all core simulation, DJI RC, thermal, LiDAR, Academy, EN/FR/AR, and exports work directly).

## Downloaded Local Libraries (`vendor/`)
- `three.min.js` (Three.js `r128`)
- `GLTFLoader.js` & `DRACOLoader.js`
- `draco/draco_decoder.js`, `draco/draco_decoder.wasm`, `draco/draco_wasm_wrapper.js`
- `OrbitControls.js`
- `Sky.js`
- `RoomEnvironment.js`
- `RoundedBoxGeometry.js`

## Quick Shortcuts
- **Flight:** `W/S` Throttle · `A/D` Yaw · `Arrows` Pitch/Roll · `T` Takeoff/Land · `H` RTH · `M` Mode (`C/N/S/A`)
- **Camera & Sensors:** `1–4` Wide/Zoom/Thermal/Split · `Q/E` Gimbal · `Z/X` Zoom · `C` View (`FPV`/`Chase`/`Orbit`) · `V` Palette · `L` LRF · `U` Spotlight · `O` LiDAR L2 · `B` AR PinPoint · `F` Photo
- **Interface:** `K` DJI RC (`DOCK`/`FRAME`/`OFF`) · `N` Pilot Academy (`L1–L12` Beginner → Pro) · `P` Menu · Top-right `EN / FR / AR` language switcher

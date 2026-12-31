(function () {
  "use strict";

  const $ = (id) => document.getElementById(id);

  // Renderer & Scene (preserveDrawingBuffer enables clean PNG photo snapshots!)
  const canvas = $("gl-canvas");
  const renderer = new THREE.WebGLRenderer({
    canvas,
    antialias: true,
    powerPreference: "high-performance",
    preserveDrawingBuffer: true
  });
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  if (THREE.ACESFilmicToneMapping) {
    renderer.toneMapping = THREE.ACESFilmicToneMapping;
    renderer.toneMappingExposure = 1.08;
  }
  if (THREE.sRGBEncoding) renderer.outputEncoding = THREE.sRGBEncoding;

  const scene = new THREE.Scene();
  const skyColor = new THREE.Color(0x9ec5e8);
  const thermalBg = new THREE.Color(0x0b0422);
  scene.background = skyColor;
  scene.fog = new THREE.FogExp2(0xb7d4ec, 0.0029);

  const hemiLight = new THREE.HemisphereLight(0xdbeafe, 0x3b4e38, 0.85);
  scene.add(hemiLight);

  const sunLight = new THREE.DirectionalLight(0xfff5e4, 1.35);
  sunLight.position.set(75, 118, 52);
  sunLight.castShadow = true;
  sunLight.shadow.mapSize.width = 1024;
  sunLight.shadow.mapSize.height = 1024;
  sunLight.shadow.bias = -0.00045;
  sunLight.shadow.normalBias = 0.03;
  sunLight.shadow.camera.near = 15;
  sunLight.shadow.camera.far = 290;
  sunLight.shadow.camera.left = -105;
  sunLight.shadow.camera.right = 105;
  sunLight.shadow.camera.top = 105;
  sunLight.shadow.camera.bottom = -105;
  scene.add(sunLight);

  // Subtle cool rim light so dark Matrice drone hulls pop crisply
  const rimLight = new THREE.DirectionalLight(0x93c5fd, 0.32);
  rimLight.position.set(-70, 55, -80);
  scene.add(rimLight);

  const TIME_PRESETS = {
    day: {
      sunPos: [75, 118, 52], sunColor: 0xfff5e4, sunInt: 1.35,
      hemiSky: 0xdbeafe, hemiGnd: 0x3d5139, hemiInt: 0.85,
      rimColor: 0x93c5fd, rimInt: 0.32,
      fogColor: 0xb7d4ec, fogDens: 0.0028,
      turbidity: 6.0, rayleigh: 1.7, mie: 0.005, mieG: 0.78,
      exposure: 1.06
    },
    golden: {
      sunPos: [145, 28, -95], sunColor: 0xffb36b, sunInt: 1.65,
      hemiSky: 0xfde2c4, hemiGnd: 0x42352b, hemiInt: 0.65,
      rimColor: 0x7dd3fc, rimInt: 0.42,
      fogColor: 0xe6b892, fogDens: 0.0036,
      turbidity: 10.0, rayleigh: 2.8, mie: 0.012, mieG: 0.86,
      exposure: 1.02
    },
    overcast: {
      sunPos: [40, 140, 30], sunColor: 0xe2e8f0, sunInt: 0.72,
      hemiSky: 0xcbd5e1, hemiGnd: 0x475569, hemiInt: 1.05,
      rimColor: 0xcbd5e1, rimInt: 0.25,
      fogColor: 0xb6c2ce, fogDens: 0.0046,
      turbidity: 14.0, rayleigh: 0.7, mie: 0.018, mieG: 0.7,
      exposure: 1.04
    },
    dusk: {
      sunPos: [-140, 10, 80], sunColor: 0xf97316, sunInt: 0.82,
      hemiSky: 0x64748b, hemiGnd: 0x1e293b, hemiInt: 0.48,
      rimColor: 0x38bdf8, rimInt: 0.55,
      fogColor: 0x3b4863, fogDens: 0.0044,
      turbidity: 8.5, rayleigh: 3.4, mie: 0.015, mieG: 0.88,
      exposure: 0.96, nightLevel: 0.52
    },
    night: {
      sunPos: [-90, 62, 110], sunColor: 0x93c5fd, sunInt: 0.28,
      hemiSky: 0x1e293b, hemiGnd: 0x090d14, hemiInt: 0.28,
      rimColor: 0x38bdf8, rimInt: 0.35,
      fogColor: 0x0a1220, fogDens: 0.0052,
      turbidity: 2.0, rayleigh: 0.25, mie: 0.002, mieG: 0.7,
      exposure: 0.86, nightLevel: 1.0
    }
  };

  const world = window.buildWorld(scene);
  const EF = window.ENT_FEATURES || null;
  const sfx = EF ? EF.createSoundFx() : null;
  if (sfx) sfx.setEnabled(false);
  const rainSys = EF ? EF.createRainSystem(scene) : null;
  const propDust = EF ? EF.createPropWashDust(scene) : null;
  const spotlight = EF ? EF.createSpotlight(scene) : null;
  const lidar = EF ? EF.createLidarScanner(scene, world.thermalMeshes) : null;
  const pinGroup = new THREE.Group();
  scene.add(pinGroup);
  const gateGroup = new THREE.Group();
  scene.add(gateGroup);
  const ACAD = window.ENT_ACADEMY || null;
  const I18N = window.ENT_I18N || null;

  // 3D Laser Rangefinder (LRF) Beam + Pulsing Target Dot
  const lrfLineGeo = new THREE.BufferGeometry().setFromPoints([new THREE.Vector3(), new THREE.Vector3()]);
  const lrfLine = new THREE.Line(
    lrfLineGeo,
    new THREE.LineBasicMaterial({ color: 0x38bdf8, transparent: true, opacity: 0.9 })
  );
  lrfLine.visible = false;
  lrfLine.frustumCulled = false;
  scene.add(lrfLine);
  const lrfDot = new THREE.Mesh(
    new THREE.SphereGeometry(0.32, 10, 10),
    new THREE.MeshBasicMaterial({ color: 0x7dd3fc })
  );
  lrfDot.visible = false;
  scene.add(lrfDot);

  // 3D Camera Ground Footprint Rectangle (live mapping swath!)
  const fpGeo = new THREE.BufferGeometry().setFromPoints([
    new THREE.Vector3(), new THREE.Vector3(), new THREE.Vector3(), new THREE.Vector3(), new THREE.Vector3()
  ]);
  const footprintLine = new THREE.Line(
    fpGeo,
    new THREE.LineBasicMaterial({ color: 0x22c55e, transparent: true, opacity: 0.72 })
  );
  footprintLine.visible = false;
  footprintLine.frustumCulled = false;
  scene.add(footprintLine);

  const chaseCam = new THREE.PerspectiveCamera(58, 16 / 9, 0.2, 420);
  const gimbalCam = new THREE.PerspectiveCamera(60, 16 / 9, 0.15, 420);

  // OrbitControls for 3rd camera view ("orbit")
  let orbitControls = null;
  if (THREE.OrbitControls) {
    orbitControls = new THREE.OrbitControls(chaseCam, canvas);
    orbitControls.enableDamping = true;
    orbitControls.dampingFactor = 0.08;
    orbitControls.minDistance = 1.4;
    orbitControls.maxDistance = 55;
    orbitControls.maxPolarAngle = Math.PI * 0.49;
    orbitControls.enabled = false;
  }

  // Procedural Atmospheric Sky Dome (vendor/Sky.js)
  let skyMesh = null;
  if (THREE.Sky) {
    skyMesh = new THREE.Sky();
    skyMesh.scale.setScalar(650);
    const skyUniforms = skyMesh.material.uniforms;
    skyUniforms["turbidity"].value = 6.5;
    skyUniforms["rayleigh"].value = 1.8;
    skyUniforms["mieCoefficient"].value = 0.005;
    skyUniforms["mieDirectionalG"].value = 0.8;
    const sunDir = new THREE.Vector3(60, 110, 45).normalize();
    skyUniforms["sunPosition"].value.copy(sunDir);
    scene.add(skyMesh);
  }

  // Offline PBR Environment Reflections (vendor/RoomEnvironment.js)
  let envRT = null;
  if (THREE.RoomEnvironment && THREE.PMREMGenerator) {
    try {
      const pmrem = new THREE.PMREMGenerator(renderer);
      envRT = pmrem.fromScene(new THREE.RoomEnvironment(), 0.04);
      pmrem.dispose();
    } catch (_) {
      envRT = null;
    }
  }

  // Optional Draco decoder for compressed .glb drone models
  let dracoLoader = null;
  if (THREE.DRACOLoader) {
    try {
      dracoLoader = new THREE.DRACOLoader();
      dracoLoader.setDecoderPath("./vendor/draco/");
    } catch (_) {
      dracoLoader = null;
    }
  }

  // ---------------------------------------------------------------------------
  // RC Calibration (persisted in localStorage)
  // ---------------------------------------------------------------------------
  const DEFAULT_RC = {
    mode: 2,
    deadzone: 0.08,
    axes: { yaw: 0, thr: 1, roll: 2, pitch: 3 },
    inv: { yaw: false, thr: true, roll: false, pitch: true },
    trim: { yaw: 0, thr: 0, roll: 0, pitch: 0 }
  };

  function loadRcConfig() {
    try {
      const raw = localStorage.getItem("ent_drone_rc_v2");
      if (raw) {
        const parsed = JSON.parse(raw);
        return {
          mode: parsed.mode === 1 ? 1 : 2,
          deadzone: typeof parsed.deadzone === "number" ? parsed.deadzone : 0.08,
          axes: Object.assign({}, DEFAULT_RC.axes, parsed.axes || {}),
          inv: Object.assign({}, DEFAULT_RC.inv, parsed.inv || {}),
          trim: Object.assign({}, DEFAULT_RC.trim, parsed.trim || {})
        };
      }
    } catch (_) {}
    return JSON.parse(JSON.stringify(DEFAULT_RC));
  }
  function saveRcConfig() {
    try { localStorage.setItem("ent_drone_rc_v2", JSON.stringify(state.rc)); } catch (_) {}
  }

  // ---------------------------------------------------------------------------
  // Simulation State
  // ---------------------------------------------------------------------------
  const MODES = ["cine", "normal", "sport", "atti"];
  const PALETTES = ["ironbow", "whitehot", "blackhot"];

  const state = {
    droneId: "mavic3t",
    spec: window.DRONE_SPECS.mavic3t,
    model: null,
    customGlbName: "",

    quality: "med",
    timeOfDay: "day",
    weather: "clear",
    menuOpen: true,
    gridOpen: false,
    rcOpen: false,
    mapOpen: false,
    logOpen: false,
    checkOpen: false,
    chalOpen: false,
    acadOpen: false,
    acadTab: "beginner",
    activeMission: null,
    missionTimeLeft: 0,
    missionObjDone: {},
    missionHoverSec: 0,
    missionPhotoStart: 0,
    missionRthUsed: false,
    missionWarnCount: 0,

    isoTemp: 70,
    emissivity: 0.95,
    autoRthEnabled: true,
    failsafeTriggered: false,
    crosshatch: false,
    gimbalRollLag: 0,
    gimbalMode: "follow",
    terrainFollow: false,
    rtkStatus: "RTK FIX",
    nfzWarned: false,
    savedWpIndex: 0,
    poiActive: false,
    poiTarget: null,
    poiAngle: 0,
    pins: [],
    photos: [],
    flightLog: [],
    logAccum: 0,
    logTime: 0,
    replayActive: false,
    replayPlaying: false,
    replayIdx: 0,
    replayAccum: 0,
    activeChallenge: null,
    challengeTimeLeft: 0,
    challengeHits: {},
    signalPct: 100,
    mapAlt: 22,

    viewMode: "fpv",
    camMode: "wide",
    palette: "ironbow",
    lrfOn: false,

    flightMode: "normal",
    flightState: "grounded",

    pos: new THREE.Vector3(0, 0.16, 0),
    vel: new THREE.Vector3(0, 0, 0),
    yaw: 0,
    pitch: 0,
    roll: 0,
    gimbalPitch: -15,
    zoom: 1.0,

    // Battery with realistic voltage sag
    batteryPct: 100,
    currentA: 0,
    voltageV: 17.4,

    // Dynamic wind gusts
    windSpeed: 2.5,
    windLive: 2.5,
    windDir: 0.9,

    // Missions & Survey
    waypoints: [],
    wpIndex: 0,
    isSurveyMission: false,
    surveyZone: "solar",
    surveyAlt: 22,
    surveySpacing: 10,
    surveyPhotos: 0,
    lastSurveyPhotoPos: new THREE.Vector3(999, 999, 999),
    rthPhase: "climb",

    // Sensors
    obsDist: { f: 99, b: 99, l: 99, r: 99, u: 99, d: 0 },
    spotTempText: "",
    lrfText: "",
    lastStick: { lx: 0, ly: 0, rx: 0, ry: 0, gamepad: false, gpName: "" },
    rc: loadRcConfig(),

    // Capture
    recording: false,
    recStartTime: 0,
    mediaRecorder: null,
    recChunks: [],

    // Audio
    audioEnabled: false,
    audioCtx: null,
    osc1: null,
    osc2: null,
    gainNode: null,

    bannerTimer: 0,
    elapsed: 0
  };

  function showBanner(msg, type, duration) {
    const el = $("status-banner");
    el.textContent = msg;
    el.className = type || "info";
    el.classList.remove("hidden");
    state.bannerTimer = duration || 2.8;
  }

  function groundClearance() {
    return state.spec.skids ? (state.spec.id === "m30t" ? 0.34 : 0.48) : 0.16;
  }

  function loadDrone(id) {
    if (state.model) scene.remove(state.model.root);
    state.droneId = id;
    state.spec = window.DRONE_SPECS[id];
    state.model = window.buildDroneModel(state.spec);
    scene.add(state.model.root);

    if (!state.spec.hasThermal && (state.camMode === "thermal" || state.camMode === "split")) {
      state.camMode = "wide";
    }
    if (!state.spec.hasLrf) state.lrfOn = false;
    state.zoom = Math.min(state.zoom, state.spec.maxZoom);
    state.customGlbName = "";
    $("glb-status").textContent = "Built-in model";
    if (djiRc) djiRc.onDroneChanged(id);
    resetDrone("helipad");
    syncUI();
  }

  function resetDrone(scenario) {
    state.vel.set(0, 0, 0);
    state.pitch = 0;
    state.roll = 0;
    state.flightState = "grounded";
    state.batteryPct = 100;
    state.voltageV = state.spec.cells * state.spec.fullCellV;
    state.currentA = 0;
    state.zoom = 1.0;

    if (scenario === "solar") {
      state.pos.set(-38, 18, -22);
      state.yaw = 0;
      state.gimbalPitch = -35;
      state.flightState = "flying";
      showBanner("SOLAR INSPECTION — PRESS (3) THERMAL OR (4) SPLIT", "info", 4.0);
    } else if (scenario === "substation") {
      state.pos.set(42, 16, -20);
      state.yaw = 0;
      state.gimbalPitch = -30;
      state.flightState = "flying";
      showBanner("SUBSTATION INSPECTION — HOT TRANSFORMER (86°C) & BUSHING (98°C)", "info", 4.0);
    } else if (scenario === "sar") {
      state.pos.set(42, 22, 62);
      state.yaw = Math.PI;
      state.gimbalPitch = -40;
      state.flightState = "flying";
      showBanner("SEARCH & RESCUE — LOCATE 2 HIKERS (37°C) & FIRE (145°C)", "info", 4.5);
    } else {
      state.pos.set(0, groundClearance(), 0);
      state.yaw = 0;
      state.gimbalPitch = -15;
    }
    updateModelTransform(0);
    syncUI();
  }

  function applyTimeOfDay(presetKey) {
    const p = TIME_PRESETS[presetKey] || TIME_PRESETS.day;
    state.timeOfDay = presetKey;
    sunLight.position.set(p.sunPos[0], p.sunPos[1], p.sunPos[2]);
    sunLight.color.setHex(p.sunColor);
    sunLight.intensity = p.sunInt;
    hemiLight.color.setHex(p.hemiSky);
    hemiLight.groundColor.setHex(p.hemiGnd);
    hemiLight.intensity = p.hemiInt;
    rimLight.color.setHex(p.rimColor);
    rimLight.intensity = p.rimInt;
    skyColor.setHex(p.fogColor);
    scene.fog.color.setHex(p.fogColor);
    scene.fog.density = p.fogDens;
    if (THREE.ACESFilmicToneMapping) renderer.toneMappingExposure = p.exposure;
    if (skyMesh) {
      skyMesh.visible = (presetKey !== "night");
      const u = skyMesh.material.uniforms;
      u["turbidity"].value = p.turbidity;
      u["rayleigh"].value = p.rayleigh;
      u["mieCoefficient"].value = p.mie;
      u["mieDirectionalG"].value = p.mieG;
      u["sunPosition"].value.set(p.sunPos[0], p.sunPos[1], p.sunPos[2]).normalize();
    }
    if (world.setNightLevel) world.setNightLevel(p.nightLevel || 0);
    if (state.weather === "fog") scene.fog.density = 0.017;
    document.querySelectorAll("#time-selector .seg-btn").forEach((b) => {
      b.classList.toggle("active", b.dataset.time === presetKey);
    });
  }

  function applyWeather(w) {
    state.weather = w;
    const p = TIME_PRESETS[state.timeOfDay] || TIME_PRESETS.day;
    if (rainSys) rainSys.setActive(w === "rain");
    if (w === "fog") scene.fog.density = 0.017;
    else if (w === "rain") scene.fog.density = Math.max(p.fogDens * 1.9, 0.0082);
    else scene.fog.density = p.fogDens;
    document.querySelectorAll("#weather-selector .seg-btn").forEach((b) => {
      b.classList.toggle("active", b.dataset.weather === w);
    });
    if (sfx) sfx.click();
  }

  function applyQuality(q) {
    state.quality = q;
    const p = TIME_PRESETS[state.timeOfDay] || TIME_PRESETS.day;
    if (q === "low") {
      renderer.setPixelRatio(1);
      renderer.shadowMap.enabled = false;
      sunLight.castShadow = false;
      scene.environment = null;
      scene.fog.density = p.fogDens * 1.15;
    } else if (q === "med") {
      renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5));
      renderer.shadowMap.enabled = true;
      sunLight.castShadow = true;
      sunLight.shadow.mapSize.set(1024, 1024);
      if (sunLight.shadow.map) { sunLight.shadow.map.dispose(); sunLight.shadow.map = null; }
      scene.environment = envRT ? envRT.texture : null;
      scene.fog.density = p.fogDens;
    } else {
      renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2.0));
      renderer.shadowMap.enabled = true;
      sunLight.castShadow = true;
      sunLight.shadow.mapSize.set(2048, 2048);
      if (sunLight.shadow.map) { sunLight.shadow.map.dispose(); sunLight.shadow.map = null; }
      scene.environment = envRT ? envRT.texture : null;
      scene.fog.density = p.fogDens * 0.85;
    }
    resize();
  }

  function getViewportSize() {
    const vp = $("viewport");
    if (vp) {
      const r = vp.getBoundingClientRect();
      if (r.width >= 100 && r.height >= 100) {
        return { w: Math.round(r.width), h: Math.round(r.height) };
      }
    }
    return { w: window.innerWidth, h: window.innerHeight };
  }

  function resize() {
    const { w, h } = getViewportSize();
    renderer.setSize(w, h, false);
    chaseCam.aspect = w / h;
    chaseCam.updateProjectionMatrix();
    gimbalCam.aspect = w / h;
    gimbalCam.updateProjectionMatrix();
  }
  window.addEventListener("resize", resize);

  // ---------------------------------------------------------------------------
  // Audio (optional rotor hum)
  // ---------------------------------------------------------------------------
  function toggleAudio() {
    state.audioEnabled = !state.audioEnabled;
    if (sfx) sfx.setEnabled(state.audioEnabled);
    $("btn-audio").textContent = state.audioEnabled ? "🔊" : "🔇";
    if (state.audioEnabled && !state.audioCtx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return;
      state.audioCtx = new AC();
      state.osc1 = state.audioCtx.createOscillator();
      state.osc2 = state.audioCtx.createOscillator();
      state.gainNode = state.audioCtx.createGain();
      state.osc1.type = "triangle";
      state.osc2.type = "sine";
      state.osc1.frequency.value = 110;
      state.osc2.frequency.value = 165;
      state.gainNode.gain.value = 0.0;
      state.osc1.connect(state.gainNode);
      state.osc2.connect(state.gainNode);
      state.gainNode.connect(state.audioCtx.destination);
      state.osc1.start();
      state.osc2.start();
    }
    if (state.audioCtx && state.audioEnabled && state.audioCtx.state === "suspended") {
      state.audioCtx.resume();
    }
    if (state.gainNode && !state.audioEnabled) state.gainNode.gain.value = 0;
  }

  // ---------------------------------------------------------------------------
  // Photo Snapshot & Video Recording
  // ---------------------------------------------------------------------------
  function takeSnapshot() {
    const flash = $("shutter-flash");
    flash.classList.add("flash");
    setTimeout(() => flash.classList.remove("flash"), 140);

    try {
      const dataUrl = canvas.toDataURL("image/png");
      const a = document.createElement("a");
      const ts = new Date().toISOString().replace(/[:.]/g, "-").slice(0, 19);
      a.download = `${state.spec.id}_${state.camMode}_${ts}.png`;
      a.href = dataUrl;
      a.click();
      const gps = window.worldToLatLon(state.pos.x, state.pos.z);
      state.photos.push({ dataUrl, cam: state.camMode, spot: state.spotTempText, lat: gps.lat, lon: gps.lon });
      if (state.photos.length > 16) state.photos.shift();
      if (sfx) sfx.shutter();
      checkChallengeProgress(state.pos.x, state.pos.z);
      showBanner("PHOTO SAVED (" + state.camMode.toUpperCase() + ")", "info", 1.8);
    } catch (_) {
      showBanner("SNAPSHOT FAILED", "danger", 2.0);
    }
    world.addPhotoMarker(new THREE.Vector3(state.pos.x, 0.2, state.pos.z));
  }

  function toggleRecording() {
    if (state.recording) {
      state.recording = false;
      if (state.mediaRecorder && state.mediaRecorder.state !== "inactive") {
        try { state.mediaRecorder.stop(); } catch (_) {}
      }
      showBanner("VIDEO RECORDING STOPPED", "info", 2.2);
      syncUI();
      return;
    }
    state.recording = true;
    state.recStartTime = performance.now();
    state.recChunks = [];
    if (canvas.captureStream && window.MediaRecorder) {
      try {
        const stream = canvas.captureStream(30);
        const rec = new MediaRecorder(stream, { mimeType: "video/webm" });
        rec.ondataavailable = (ev) => { if (ev.data && ev.data.size > 0) state.recChunks.push(ev.data); };
        rec.onstop = () => {
          if (state.recChunks.length === 0) return;
          const blob = new Blob(state.recChunks, { type: "video/webm" });
          const url = URL.createObjectURL(blob);
          const a = document.createElement("a");
          a.href = url;
          a.download = `${state.spec.id}_flight_${Date.now()}.webm`;
          a.click();
          setTimeout(() => URL.revokeObjectURL(url), 5000);
        };
        rec.start();
        state.mediaRecorder = rec;
        showBanner("RECORDING WEBM VIDEO…", "danger", 2.2);
      } catch (_) {
        state.mediaRecorder = null;
        showBanner("REC TIMER ACTIVE (MediaRecorder unavailable)", "warn", 2.5);
      }
    }
    syncUI();
  }

  // ---------------------------------------------------------------------------
  // Custom .GLB Model Import (works offline via FileReader + GLTFLoader.parse)
  // ---------------------------------------------------------------------------
  function saveGlbHistory(name) {
    try {
      const list = JSON.parse(localStorage.getItem("ent_drone_glb_hist") || "[]");
      const next = [name, ...list.filter((n) => n !== name)].slice(0, 4);
      localStorage.setItem("ent_drone_glb_hist", JSON.stringify(next));
      renderGlbHistory();
    } catch (_) {}
  }
  function renderGlbHistory() {
    const el = $("glb-history");
    if (!el) return;
    try {
      const list = JSON.parse(localStorage.getItem("ent_drone_glb_hist") || "[]");
      el.textContent = list.length ? "Recent .GLB: " + list.join(" · ") : "";
    } catch (_) {}
  }

  function handleGlbFile(file) {
    if (!file || !THREE.GLTFLoader) {
      showBanner("GLTFLoader NOT AVAILABLE", "danger", 2.5);
      return;
    }
    const reader = new FileReader();
    reader.onload = (ev) => {
      try {
        const loader = new THREE.GLTFLoader();
        if (dracoLoader && loader.setDRACOLoader) loader.setDRACOLoader(dracoLoader);
        loader.parse(
          ev.target.result,
          "",
          (gltf) => {
            window.attachCustomGlb(state.model, gltf.scene, state.spec);
            state.customGlbName = file.name;
            saveGlbHistory(file.name);
            $("glb-status").textContent = file.name;
            showBanner("CUSTOM MODEL LOADED: " + file.name, "info", 3.0);
          },
          () => showBanner("FAILED TO PARSE .GLB (Draco needs local HTTP server)", "danger", 3.4)
        );
      } catch (_) {
        showBanner("ERROR READING .GLB FILE", "danger", 3.0);
      }
    };
    reader.readAsArrayBuffer(file);
  }

  // ---------------------------------------------------------------------------
  // Keyboard + Calibrated Gamepad / USB RC Radio
  // ---------------------------------------------------------------------------
  const keys = {};
  window.addEventListener("keydown", (e) => {
    const code = e.code;
    if (["ArrowUp", "ArrowDown", "ArrowLeft", "ArrowRight", "Space"].includes(code)) e.preventDefault();
    if (keys[code]) return;
    keys[code] = true;

    if (code === "KeyP" || code === "Escape") {
      if (state.gridOpen) toggleModal("grid", false);
      else if (state.rcOpen) toggleModal("rc", false);
      else if (state.mapOpen) toggleModal("map", false);
      else if (state.logOpen) toggleModal("log", false);
      else if (state.checkOpen) toggleModal("check", false);
      else if (state.chalOpen) toggleModal("chal", false);
      else if (state.acadOpen) toggleModal("acad", false);
      else toggleModal("menu");
    } else if (!state.menuOpen && !state.gridOpen && !state.rcOpen && !state.mapOpen && !state.logOpen && !state.checkOpen && !state.chalOpen && !state.acadOpen) {
      if (code === "KeyM") cycleMode();
      else if (code === "KeyC") toggleViewMode();
      else if (code === "KeyT") triggerTakeoffLand();
      else if (code === "KeyH") triggerRTH();
      else if (code === "KeyR") resetDrone("helipad");
      else if (code === "KeyG") addWaypoint();
      else if (code === "KeyV") cyclePalette();
      else if (code === "KeyL") toggleLrf();
      else if (code === "KeyF") takeSnapshot();
      else if (code === "KeyB") dropPinPoint();
      else if (code === "KeyU") toggleSpotlight();
      else if (code === "KeyO") toggleLidar();
      else if (code === "KeyJ") togglePoiOrbit();
      else if (code === "KeyN") toggleModal("acad");
      else if (code === "KeyK" && djiRc) djiRc.cycleView();
      else if (code === "Digit1") setCamMode("wide");
      else if (code === "Digit2") setCamMode("zoom");
      else if (code === "Digit3") setCamMode("thermal");
      else if (code === "Digit4") setCamMode("split");
    }
  });
  window.addEventListener("keyup", (e) => { keys[e.code] = false; });

  // ---------------------------------------------------------------------------
  // Automatic USB DJI RC / Gamepad Connection, Axis/Wheel & Button Mapping
  // ---------------------------------------------------------------------------
  const prevGpButtons = {};
  let lastConnectedGpId = "";
  let wheelAccumDt = 0.016;
  let lastRumbleAt = 0;

  function rumbleGp(durationMs, weak, strong) {
    const now = performance.now();
    if (now - lastRumbleAt < 180) return;
    lastRumbleAt = now;
    const gps = navigator.getGamepads ? navigator.getGamepads() : [];
    for (let i = 0; i < gps.length; i++) {
      const gp = gps[i];
      if (gp && gp.vibrationActuator && gp.vibrationActuator.playEffect) {
        try {
          gp.vibrationActuator.playEffect("dual-rumble", {
            startDelay: 0,
            duration: durationMs || 120,
            weakMagnitude: weak != null ? weak : 0.35,
            strongMagnitude: strong != null ? strong : 0.25
          }).catch(() => {});
        } catch (_) {}
        break;
      }
    }
  }

  function classifyController(gpOrId) {
    const id = typeof gpOrId === "string" ? gpOrId : (gpOrId && gpOrId.id) || "";
    const mapping = typeof gpOrId === "object" && gpOrId ? gpOrId.mapping : "";
    const s = String(id).toLowerCase();
    const isDji = s.includes("dji") || s.includes("2ca3") || s.includes("rc plus") || s.includes("rc pro") || s.includes("rc-n") || s.includes("fpv controller");
    const isXbox = mapping === "standard" || s.includes("xbox") || s.includes("xinput") || s.includes("045e") || s.includes("vigem");
    const is0810 = s.includes("0810") || s.includes("twin usb") || s.includes("microntek");
    const isRadio = isDji || s.includes("radiomaster") || s.includes("edgetx") || s.includes("opentx") || s.includes("frsky") || s.includes("tango") || s.includes("vjoy") || s.includes("tbs");
    let model = null;
    if (s.includes("rc plus") || s.includes("m30") || s.includes("m350")) model = "rcplus";
    else if (s.includes("rc pro") || s.includes("mavic 3")) model = "rcpro";
    else if (s.includes("rc-n") || s.includes("rc 2") || s.includes("rc2") || s.includes("dji rc")) model = "rc2";
    return { isDji, isXbox, is0810, isRadio, model };
  }

  function onGamepadConnected(gp) {
    if (!gp) return;
    lastConnectedGpId = gp.id;
    const info = classifyController(gp);
    if (info.model && djiRc) djiRc.setModel(info.model);
    if (info.is0810 && gp.axes && gp.axes.length >= 6) {
      // Tested VID_0810 USB gamepad layout: Ax2 = Right Stick Y (Pitch), Ax5 = Right Stick X (Roll)
      state.rc.mode = 2;
      state.rc.axes = { yaw: 0, thr: 1, roll: 5, pitch: 2 };
      state.rc.inv = { yaw: false, thr: true, roll: false, pitch: true };
      saveRcConfig();
    } else if (info.isRadio || info.isXbox) {
      state.rc.mode = 2;
      state.rc.axes = { yaw: 0, thr: 1, roll: 2, pitch: 3 };
      state.rc.inv = { yaw: false, thr: true, roll: false, pitch: true };
      saveRcConfig();
    }
    if ($("rc-device-name")) $("rc-device-name").textContent = "USB Connected: " + gp.id;
    if (sfx) sfx.success();
    rumbleGp(140, 0.35, 0.25);
    const label = info.isDji
      ? `DJI RC CONNECTED: ${gp.id.slice(0, 28)}`
      : (info.isXbox ? "XBOX CONTROLLER CONNECTED · MODE 2 READY (A=T/O, B=RTH, X=PHOTO)" : `GAMEPAD CONNECTED: ${gp.id.slice(0, 28)}`);
    showBanner(label, "info", 4.5);
  }

  window.addEventListener("gamepadconnected", (e) => {
    onGamepadConnected(e.gamepad);
  });
  window.addEventListener("gamepaddisconnected", (e) => {
    if (e.gamepad && e.gamepad.id === lastConnectedGpId) {
      lastConnectedGpId = "";
      if ($("rc-device-name")) $("rc-device-name").textContent = "No USB gamepad detected — plug in DJI RC or move a stick";
      showBanner("USB CONTROLLER DISCONNECTED", "warn", 2.8);
    }
  });

  // Render B0..B15 button monitor pills inside RC Calibration modal
  function updateButtonMonitor(gp) {
    const box = $("rc-live-btns");
    if (!box) return;
    if (box.children.length === 0) {
      let h = "";
      for (let i = 0; i < 16; i++) h += `<span id="rc-b-led-${i}">B${i}</span>`;
      box.innerHTML = h;
    }
    for (let i = 0; i < 16; i++) {
      const el = $("rc-b-led-" + i);
      if (!el) continue;
      const pressed = !!(gp && gp.buttons && gp.buttons[i] && gp.buttons[i].pressed);
      el.classList.toggle("on", pressed);
    }
  }

  function handleGamepadButtons(gp) {
    if (!gp || !gp.buttons) return;
    const info = classifyController(gp);
    const anyModalOpen = state.menuOpen || state.gridOpen || state.rcOpen || state.mapOpen || state.logOpen || state.checkOpen || state.chalOpen || state.acadOpen;

    // Smooth analog LT (B6) / RT (B7) gimbal control for Xbox / Standard controllers
    if (!anyModalOpen && (info.isXbox || info.is0810)) {
      const lt = gp.buttons[6] ? (typeof gp.buttons[6].value === "number" ? gp.buttons[6].value : (gp.buttons[6].pressed ? 1 : 0)) : 0;
      const rt = gp.buttons[7] ? (typeof gp.buttons[7].value === "number" ? gp.buttons[7].value : (gp.buttons[7].pressed ? 1 : 0)) : 0;
      if (lt > 0.12) state.gimbalPitch = Math.max(-90, state.gimbalPitch - lt * 55 * wheelAccumDt);
      if (rt > 0.12) state.gimbalPitch = Math.min(30, state.gimbalPitch + rt * 55 * wheelAccumDt);
    }

    const key = gp.index;
    const prev = prevGpButtons[key] || [];
    const cur = [];
    for (let i = 0; i < gp.buttons.length; i++) {
      const p = !!(gp.buttons[i] && (gp.buttons[i].pressed || gp.buttons[i].value > 0.65));
      cur[i] = p;
      // Rising-edge trigger only while actively flying/in-sim
      if (p && !prev[i] && !anyModalOpen) {
        if (info.isXbox || info.is0810) {
          // Ergonomic Xbox / Gamepad layout for drone testing
          if (i === 0) { triggerTakeoffLand(); rumbleGp(95, 0.35, 0.2); }
          else if (i === 1) { triggerRTH(); rumbleGp(150, 0.5, 0.35); }
          else if (i === 2) { takeSnapshot(); rumbleGp(60, 0.25, 0.1); }
          else if (i === 3) { toggleRecording(); rumbleGp(80, 0.3, 0.15); }
          else if (i === 4) {
            const cams = state.spec.hasThermal ? ["wide", "zoom", "thermal", "split"] : ["wide", "zoom"];
            setCamMode(cams[(cams.indexOf(state.camMode) + 1) % cams.length]);
          }
          else if (i === 5) cycleMode();
          else if (i === 8) toggleViewMode();
          else if (i === 9) {
            if (state.flightState === "rth" || state.flightState === "mission") state.flightState = "flying";
            state.vel.set(0, 0, 0);
            showBanner("PAUSE / HOVER HOLD", "info", 1.4);
            syncUI();
          }
          else if (i === 10) { state.gimbalPitch = 0; showBanner("GIMBAL CENTERED (0°)", "info", 1.2); }
          else if (i === 11) dropPinPoint();
          else if (i === 12) {
            state.zoom = Math.min(state.spec.maxZoom, state.zoom * 1.35);
            if (state.camMode === "wide") state.camMode = "zoom";
            syncUI();
          }
          else if (i === 13) { state.zoom = Math.max(1.0, state.zoom / 1.35); syncUI(); }
          else if (i === 14) cyclePalette();
          else if (i === 15) { if (state.spec.hasLrf) toggleLrf(); else toggleSpotlight(); }
        } else {
          // DJI / Radio RC mapping
          if (i === 0) takeSnapshot();
          else if (i === 1) toggleRecording();
          else if (i === 2) cyclePalette();
          else if (i === 3) toggleLrf();
          else if (i === 4 || i === 8) triggerRTH();
          else if (i === 5 || i === 9) {
            if (state.flightState === "rth" || state.flightState === "mission") state.flightState = "flying";
            state.vel.set(0, 0, 0);
            showBanner("RC PAUSE / HOVER HOLD", "info", 1.4);
            syncUI();
          }
          else if (i === 6) {
            const idx = (MODES.indexOf(state.flightMode) + MODES.length - 1) % MODES.length;
            state.flightMode = MODES[idx];
            if (sfx) sfx.modeSwitch();
            syncUI();
          }
          else if (i === 7) cycleMode();
          else if (i === 10) { state.gimbalPitch = 0; showBanner("GIMBAL CENTERED (0°)", "info", 1.2); }
          else if (i === 11) triggerTakeoffLand();
          else if (i === 12) {
            const cams = state.spec.hasThermal ? ["wide", "zoom", "thermal", "split"] : ["wide", "zoom"];
            setCamMode(cams[(cams.indexOf(state.camMode) + 1) % cams.length]);
          }
          else if (i === 13) dropPinPoint();
          else if (i === 14) toggleSpotlight();
        }
      }
    }
    prevGpButtons[key] = cur;
    if (state.rcOpen) updateButtonMonitor(gp);
  }

  function readSticks() {
    let lx = 0, ly = 0, rx = 0, ry = 0;
    let gpActive = false, gpName = "";

    if (keys["KeyA"]) lx -= 1;
    if (keys["KeyD"]) lx += 1;
    if (keys["KeyW"]) ly += 1;
    if (keys["KeyS"]) ly -= 1;
    if (keys["ArrowLeft"]) rx -= 1;
    if (keys["ArrowRight"]) rx += 1;
    if (keys["ArrowUp"]) ry += 1;
    if (keys["ArrowDown"]) ry -= 1;

    const gps = navigator.getGamepads ? navigator.getGamepads() : [];
    for (let i = 0; i < gps.length; i++) {
      const gp = gps[i];
      if (!gp || !gp.connected) continue;
      if (gp.id !== lastConnectedGpId) onGamepadConnected(gp);
      gpActive = true;
      gpName = gp.id.length > 18 ? gp.id.slice(0, 18) + "…" : gp.id;

      const dz = state.rc.deadzone;
      const trim = state.rc.trim || { yaw: 0, thr: 0, roll: 0, pitch: 0 };
      const readAx = (key) => {
        const raw = (gp.axes[state.rc.axes[key]] || 0) - (trim[key] || 0);
        const val = state.rc.inv[key] ? -raw : raw;
        const clamped = Math.max(-1, Math.min(1, val));
        return Math.abs(clamped) < dz ? 0 : clamped;
      };
      const yaw = readAx("yaw");
      const thr = readAx("thr");
      const roll = readAx("roll");
      const pitch = readAx("pitch");

      // Auto-read hardware Gimbal Pitch wheel (Axis 4) & Zoom wheel (Axis 5) ONLY for radio controllers
      const gpInfo = classifyController(gp);
      if (!state.menuOpen && !state.rcOpen && gpInfo.isRadio) {
        if (gp.axes.length > 4 && Math.abs(gp.axes[4]) > 0.14) {
          state.gimbalPitch = Math.max(-90, Math.min(30, state.gimbalPitch - gp.axes[4] * 55 * wheelAccumDt));
        }
        if (gp.axes.length > 5 && Math.abs(gp.axes[5]) > 0.14) {
          const factor = 1 + gp.axes[5] * 1.15 * wheelAccumDt;
          state.zoom = Math.max(1.0, Math.min(state.spec.maxZoom, state.zoom * factor));
          if (gp.axes[5] > 0.25 && state.camMode === "wide") { state.camMode = "zoom"; syncUI(); }
        }
      }

      handleGamepadButtons(gp);

      // Update calibration bars + live raw axes readout + 2-step auto-wizard
      if (state.rcOpen) {
        $("rc-device-name").textContent = "USB Connected: " + gp.id;
        if ($("rc-raw-axes")) {
          $("rc-raw-axes").textContent = "Raw axes: " + gp.axes.map((v, idx) => `Ax${idx}=${v.toFixed(2)}`).join("  ");
        }
        stepRightStickWizard(gp);
        const setBar = (id, v) => { $(id).style.left = `calc(${50 + v * 46}% - 5px)`; };
        setBar("rc-bar-yaw", yaw);
        setBar("rc-bar-thr", thr);
        setBar("rc-bar-roll", roll);
        setBar("rc-bar-pitch", pitch);
      }

      if (state.rc.mode === 2) {
        if (Math.abs(yaw) > Math.abs(lx)) lx = yaw;
        if (Math.abs(thr) > Math.abs(ly)) ly = thr;
        if (Math.abs(roll) > Math.abs(rx)) rx = roll;
        if (Math.abs(pitch) > Math.abs(ry)) ry = pitch;
      } else {
        // Mode 1: Left stick (yaw / pitch), Right stick (roll / throttle)
        if (Math.abs(yaw) > Math.abs(lx)) lx = yaw;
        if (Math.abs(pitch) > Math.abs(ly)) ly = pitch;
        if (Math.abs(roll) > Math.abs(rx)) rx = roll;
        if (Math.abs(thr) > Math.abs(ry)) ry = thr;
      }
      break;
    }

    // Merge draggable virtual DJI RC sticks
    if (djiRc) {
      const vs = djiRc.getVirtualStick();
      if (Math.abs(vs.lx) > Math.abs(lx)) lx = vs.lx;
      if (Math.abs(vs.ly) > Math.abs(ly)) ly = vs.ly;
      if (Math.abs(vs.rx) > Math.abs(rx)) rx = vs.rx;
      if (Math.abs(vs.ry) > Math.abs(ry)) ry = vs.ry;
    }

    state.lastStick = { lx, ly, rx, ry, gamepad: gpActive, gpName };
    return state.lastStick;
  }

  // ---------------------------------------------------------------------------
  // Modals & Actions
  // ---------------------------------------------------------------------------
  function toggleModal(which, force) {
    const map = {
      menu: "menuOpen", grid: "gridOpen", rc: "rcOpen",
      map: "mapOpen", log: "logOpen", check: "checkOpen", chal: "chalOpen", acad: "acadOpen"
    };
    const key = map[which];
    if (!key) return;
    const next = typeof force === "boolean" ? force : !state[key];
    Object.values(map).forEach((k) => { state[k] = false; });
    state[key] = next;
    if (which === "rc" && next) syncRcModal();
    if (which === "map" && next) drawMissionMap();
    if (which === "acad" && next) renderAcademyModal();
    if (which === "log" && next) {
      $("log-stats").textContent =
        `Recording 5 Hz telemetry · ${state.flightLog.length} samples · ${state.pins.length} PinPoints · ${state.photos.length} Photos`;
    }
    $("menu-overlay").classList.toggle("hidden", !state.menuOpen);
    $("grid-overlay").classList.toggle("hidden", !state.gridOpen);
    $("rc-overlay").classList.toggle("hidden", !state.rcOpen);
    $("map-overlay").classList.toggle("hidden", !state.mapOpen);
    $("log-overlay").classList.toggle("hidden", !state.logOpen);
    $("check-overlay").classList.toggle("hidden", !state.checkOpen);
    $("challenge-overlay").classList.toggle("hidden", !state.chalOpen);
    $("academy-overlay").classList.toggle("hidden", !state.acadOpen);
  }

  function syncRcModal() {
    $("rc-dz-slider").value = state.rc.deadzone;
    $("rc-dz-val").textContent = state.rc.deadzone.toFixed(2);
    $("rc-ax-yaw").value = String(state.rc.axes.yaw);
    $("rc-ax-thr").value = String(state.rc.axes.thr);
    $("rc-ax-roll").value = String(state.rc.axes.roll);
    $("rc-ax-pitch").value = String(state.rc.axes.pitch);
    $("rc-inv-yaw").checked = !!state.rc.inv.yaw;
    $("rc-inv-thr").checked = !!state.rc.inv.thr;
    $("rc-inv-roll").checked = !!state.rc.inv.roll;
    $("rc-inv-pitch").checked = !!state.rc.inv.pitch;
    document.querySelectorAll("#rc-mode-selector .seg-btn").forEach((b) => {
      b.classList.toggle("active", Number(b.dataset.rcmode) === state.rc.mode);
    });
  }

  function cycleMode() {
    const idx = MODES.indexOf(state.flightMode);
    state.flightMode = MODES[(idx + 1) % MODES.length];
    if (sfx) sfx.modeSwitch();
    showBanner(
      state.flightMode === "atti" ? "ATTI MODE — GPS OFF (WIND DRIFT ACTIVE)" : state.flightMode.toUpperCase() + " MODE",
      state.flightMode === "atti" ? "danger" : "info",
      2.2
    );
    syncUI();
  }

  function toggleViewMode() {
    const views = orbitControls ? ["fpv", "chase", "orbit"] : ["fpv", "chase"];
    const next = views[(views.indexOf(state.viewMode) + 1) % views.length];
    state.viewMode = next;
    if (orbitControls) {
      orbitControls.enabled = (next === "orbit");
      if (next === "orbit") {
        const offset = state.spec.chaseOffset.clone();
        offset.applyAxisAngle(new THREE.Vector3(0, 1, 0), state.yaw);
        chaseCam.position.copy(state.pos).add(offset);
        orbitControls.target.copy(state.pos);
        orbitControls.update();
        showBanner("ORBIT CAM — DRAG TO ROTATE, SCROLL TO ZOOM", "info", 2.6);
      }
    }
    syncUI();
  }

  function setCamMode(mode) {
    if ((mode === "thermal" || mode === "split") && !state.spec.hasThermal) {
      showBanner(state.spec.name + " HAS NO THERMAL SENSOR — PICK MAVIC 3T / M30T / M350 RTK", "warn", 3.2);
      return;
    }
    state.camMode = mode;
    if (mode === "wide") state.zoom = 1.0;
    else if (mode === "zoom" && state.zoom < 2.0) state.zoom = 4.0;
    syncUI();
  }

  function toggleLrf() {
    if (!state.spec.hasLrf) {
      showBanner(state.spec.name + " HAS NO LASER RANGEFINDER (USE M30T OR M350 RTK)", "warn", 3.0);
      return;
    }
    state.lrfOn = !state.lrfOn;
    syncUI();
  }

  function cyclePalette() {
    const idx = PALETTES.indexOf(state.palette);
    state.palette = PALETTES[(idx + 1) % PALETTES.length];
    syncUI();
  }

  function triggerTakeoffLand() {
    if (state.flightState === "grounded") {
      state.flightState = "taking_off";
      if (sfx) sfx.speak("Takeoff");
      showBanner("AUTO TAKEOFF TO 4.0m", "info", 2.0);
    } else if (state.flightState === "rth" || state.flightState === "mission") {
      state.flightState = "flying";
      showBanner("AUTO MODE CANCELLED — MANUAL CONTROL", "info", 2.0);
    } else {
      state.flightState = "landing";
      if (sfx) sfx.speak("Landing");
      showBanner("AUTO LANDING", "info", 2.0);
    }
    syncUI();
  }

  function triggerRTH() {
    if (state.flightState === "grounded") return;
    if (state.flightState === "rth") {
      state.flightState = "flying";
      showBanner("RTH CANCELLED", "info", 1.8);
    } else {
      state.flightState = "rth";
      state.rthPhase = state.pos.y < state.spec.rthAlt - 1 ? "climb" : "cruise";
      state.missionRthUsed = true;
      if (sfx) { sfx.rthChime(); sfx.speak("Returning to home"); }
      showBanner("RETURN TO HOME ACTIVE (RTH ALT " + state.spec.rthAlt + "m)", "warn", 3.2);
    }
    syncUI();
  }

  function addWaypoint() {
    state.isSurveyMission = false;
    const wp = state.pos.clone();
    wp.y = Math.max(3, wp.y);
    state.waypoints.push(wp);
    world.addWaypointMarker(wp, false);
    world.updateRouteLine(state.waypoints);
    showBanner("WAYPOINT #" + state.waypoints.length + " SAVED", "info", 1.5);
    syncUI();
  }

  function generateSurvey() {
    world.clearWaypointMarkers();
    const pts = window.generateGridWaypoints(state.surveyZone, state.surveyAlt, state.surveySpacing, state.crosshatch);
    state.waypoints = pts;
    state.isSurveyMission = true;
    state.surveyPhotos = 0;
    state.lastSurveyPhotoPos.set(999, 999, 999);
    pts.forEach((p) => world.addWaypointMarker(p, true));
    world.updateRouteLine(pts);
    const zName = window.SURVEY_ZONES[state.surveyZone].name;
    $("grid-summary").textContent =
      `${zName}${state.crosshatch ? " (3D Crosshatch)" : ""}: ${pts.length} waypoints @ ${state.surveyAlt}m AGL (${state.surveySpacing}m spacing).`;
    syncUI();
  }

  function toggleMission() {
    if (state.flightState === "mission") {
      state.flightState = "flying";
      showBanner("MISSION PAUSED", "info", 1.8);
    } else if (state.waypoints.length > 0) {
      if (state.flightState === "grounded") state.pos.y = Math.max(state.pos.y, 6);
      state.wpIndex = 0;
      state.flightState = "mission";
      if (state.isSurveyMission) {
        state.gimbalPitch = -90;
        state.surveyPhotos = 0;
        state.lastSurveyPhotoPos.copy(state.pos);
        showBanner("SURVEY STARTED — NADIR GIMBAL (-90°) & AUTO-SHUTTER", "info", 3.2);
      } else {
        showBanner("EXECUTING WAYPOINT MISSION (" + state.waypoints.length + " WP)", "info", 2.5);
      }
    } else {
      showBanner("PRESS (▦ SURVEY) OR (G) TO ADD WAYPOINTS", "warn", 2.5);
    }
    syncUI();
  }

  // ---------------------------------------------------------------------------
  // Physics, Obstacles, Wind Gusts & Battery Voltage Sag
  // ---------------------------------------------------------------------------
  const raycaster = new THREE.Raycaster();

  function updateObstacleDistances() {
    const p = state.pos;
    let f = 99, b = 99, l = 99, r = 99, u = 99;
    const d = Math.max(0, p.y - groundClearance());
    const fwdX = -Math.sin(state.yaw), fwdZ = -Math.cos(state.yaw);
    const rightX = Math.cos(state.yaw), rightZ = -Math.sin(state.yaw);

    for (let i = 0; i < world.obstacles.length; i++) {
      const box = world.obstacles[i];
      if (p.y > box.max.y + 0.8 || p.y < box.min.y - 0.8) {
        if (p.x >= box.min.x && p.x <= box.max.x && p.z >= box.min.z && p.z <= box.max.z && box.min.y > p.y) {
          u = Math.min(u, box.min.y - p.y);
        }
        continue;
      }
      const cx = Math.max(box.min.x, Math.min(p.x, box.max.x));
      const cz = Math.max(box.min.z, Math.min(p.z, box.max.z));
      const dx = cx - p.x, dz = cz - p.z;
      const dist = Math.hypot(dx, dz);
      if (dist > 30) continue;

      const dotF = (dx * fwdX + dz * fwdZ) / (dist || 1);
      const dotR = (dx * rightX + dz * rightZ) / (dist || 1);
      if (dotF > 0.55) f = Math.min(f, dist);
      else if (dotF < -0.55) b = Math.min(b, dist);
      if (dotR > 0.55) r = Math.min(r, dist);
      else if (dotR < -0.55) l = Math.min(l, dist);
    }
    state.obsDist = { f, b, l, r, u, d };
  }

  function resolveCollisions() {
    const rad = state.spec.radius;
    for (let i = 0; i < world.obstacles.length; i++) {
      const box = world.obstacles[i];
      const cx = Math.max(box.min.x, Math.min(state.pos.x, box.max.x));
      const cy = Math.max(box.min.y, Math.min(state.pos.y, box.max.y));
      const cz = Math.max(box.min.z, Math.min(state.pos.z, box.max.z));
      const dx = state.pos.x - cx, dy = state.pos.y - cy, dz = state.pos.z - cz;
      const dist = Math.hypot(dx, dy, dz);
      if (dist < rad && dist > 0.0001) {
        const push = (rad - dist) / dist;
        state.pos.x += dx * push;
        state.pos.y += dy * push;
        state.pos.z += dz * push;
        state.vel.multiplyScalar(0.35);
      }
    }
  }

  function stepPhysics(dt) {
    state.elapsed += dt;
    if (state.bannerTimer > 0) {
      state.bannerTimer -= dt;
      if (state.bannerTimer <= 0) $("status-banner").classList.add("hidden");
    }

    // Dynamic wind gust model (mean + slow wave + sharp gust)
    const turb = 0.25 * Math.sin(state.elapsed * 0.7) + 0.18 * Math.sin(state.elapsed * 2.1);
    const gustSpike = Math.max(0, Math.sin(state.elapsed * 0.23)) * 0.35;
    state.windLive = Math.max(0, state.windSpeed * (1 + turb + gustSpike));

    world.windSock.rotation.y = -state.windDir + Math.sin(state.elapsed * 3.1) * 0.1 * (state.windLive / 5);
    world.windSock.scale.x = 0.35 + Math.min(0.9, state.windLive / 11);

    // Poll sticks even in RC modal for live calibration preview
    const sticks = readSticks();
    if (state.menuOpen || state.gridOpen || state.rcOpen || state.mapOpen || state.logOpen || state.checkOpen || state.chalOpen || state.acadOpen) return;

    // Flight replay mode
    if (state.replayActive) {
      if (state.replayPlaying && state.flightLog.length > 0) {
        state.replayAccum += dt;
        if (state.replayAccum >= 0.2) {
          state.replayAccum = 0;
          state.replayIdx = Math.min(state.flightLog.length - 1, state.replayIdx + 1);
          if (state.replayIdx >= state.flightLog.length - 1) state.replayPlaying = false;
        }
      }
      const s = state.flightLog[state.replayIdx];
      if (s) {
        state.pos.set(s.x, Math.max(groundClearance(), s.y), s.z);
        state.yaw = s.yaw;
        $("rep-scrubber").value = String(state.replayIdx);
        $("rep-time").textContent = s.t.toFixed(1) + "s";
      }
      updateModelTransform(dt);
      return;
    }

    // Active training challenge countdown
    if (state.activeChallenge) {
      state.challengeTimeLeft = Math.max(0, state.challengeTimeLeft - dt);
      updateChallengeHud();
      if (state.challengeTimeLeft <= 0) {
        showBanner("DRILL TIME UP — " + state.activeChallenge.title, "danger", 4.0);
        state.activeChallenge = null;
        $("challenge-hud").classList.add("hidden");
      }
    }

    // Active Academy Mission (Beginner -> Pro) progression check
    if (state.activeMission) {
      updateActiveMission(dt);
    }

    // POI Orbit mode
    if (state.poiActive && state.poiTarget) {
      state.poiAngle += dt * 0.42;
      const rad = 16;
      const tx = state.poiTarget.x + Math.cos(state.poiAngle) * rad;
      const tz = state.poiTarget.z + Math.sin(state.poiAngle) * rad;
      const ty = Math.max(10, state.poiTarget.y + 8);
      state.vel.set((tx - state.pos.x) * 2.2, (ty - state.pos.y) * 2.0, (tz - state.pos.z) * 2.2);
      state.pos.addScaledVector(state.vel, dt);
      state.yaw = Math.atan2(-(state.poiTarget.x - state.pos.x), -(state.poiTarget.z - state.pos.z));
      const d = Math.hypot(state.poiTarget.x - state.pos.x, state.poiTarget.z - state.pos.z);
      state.gimbalPitch = Math.max(-90, Math.min(20, (Math.atan2(state.poiTarget.y - state.pos.y, d) * 180) / Math.PI));
      updateModelTransform(dt);
      resolveCollisions();
      updateObstacleDistances();
      return;
    }

    const spec = state.spec;
    const mode = state.flightMode;

    if (keys["KeyQ"]) state.gimbalPitch = Math.min(30, state.gimbalPitch + 55 * dt);
    if (keys["KeyE"]) state.gimbalPitch = Math.max(-90, state.gimbalPitch - 55 * dt);
    if (keys["KeyX"]) state.zoom = Math.min(spec.maxZoom, state.zoom * (1 + 1.2 * dt));
    if (keys["KeyZ"]) state.zoom = Math.max(1.0, state.zoom / (1 + 1.2 * dt));

    if ((state.flightState === "rth" || state.flightState === "mission") &&
        (Math.abs(sticks.rx) > 0.2 || Math.abs(sticks.ry) > 0.2 || Math.abs(sticks.ly) > 0.2)) {
      state.flightState = "flying";
      showBanner("MANUAL OVERRIDE", "info", 1.8);
    }

    const groundY = groundClearance();
    let thrustFactor = 0;

    if (state.flightState === "grounded") {
      state.vel.set(0, 0, 0);
      state.pos.y = groundY;
      state.pitch *= 0.85;
      state.roll *= 0.85;
      if (sticks.ly > 0.5) state.flightState = "flying";
    } else if (state.flightState === "taking_off") {
      thrustFactor = 1.25;
      if (state.pos.y < 4.0) {
        state.vel.y = 2.6;
        state.pos.y += state.vel.y * dt;
      } else {
        state.vel.y = 0;
        state.flightState = "flying";
      }
    } else if (state.flightState === "landing") {
      thrustFactor = 0.78;
      state.vel.x *= 0.85;
      state.vel.z *= 0.85;
      state.vel.y = state.pos.y > 2.5 ? -2.2 : -0.9;
      state.pos.addScaledVector(state.vel, dt);
      if (state.pos.y <= groundY) {
        state.pos.y = groundY;
        state.vel.set(0, 0, 0);
        state.flightState = "grounded";
        showBanner("TOUCHDOWN — MOTORS IDLE", "info", 2.0);
        if (state.activeChallenge && state.activeChallenge.precisionLanding) {
          const padErr = Math.hypot(state.pos.x, state.pos.z);
          if (padErr <= 2.8) {
            state.challengeHits["land_pad"] = true;
            if (sfx) sfx.success();
            const score = Math.round(state.challengeTimeLeft * 8 + (2.8 - padErr) * 180 + state.batteryPct * 5);
            showBanner(`PRECISION LANDING! ERR ${padErr.toFixed(2)}m · SCORE ${score}`, "info", 5.0);
            state.activeChallenge = null;
            $("challenge-hud").classList.add("hidden");
          } else {
            showBanner(`OFF-PAD (${padErr.toFixed(1)}m) — NEED <2.8m`, "warn", 3.0);
          }
        }
      }
    } else if (state.flightState === "rth") {
      thrustFactor = 1.15;
      const distHome = Math.hypot(state.pos.x, state.pos.z);
      if (state.rthPhase === "climb") {
        state.vel.set(0, Math.min(4.5, (spec.rthAlt - state.pos.y) * 1.2 + 0.8), 0);
        if (state.pos.y >= spec.rthAlt - 0.5) state.rthPhase = "cruise";
      } else if (state.rthPhase === "cruise") {
        if (distHome < 0.8) {
          state.rthPhase = "descend";
          state.vel.set(0, 0, 0);
        } else {
          state.yaw = lerpAngle(state.yaw, Math.atan2(-state.pos.x, -state.pos.z), dt * 2.4);
          const spd = Math.min(10.0, distHome * 0.9 + 1.5);
          state.vel.x = (-state.pos.x / distHome) * spd;
          state.vel.z = (-state.pos.z / distHome) * spd;
          // Smart RTH obstacle climb avoidance
          if (state.obsDist.f < 10 && state.pos.y < 65) {
            state.vel.y = 4.2;
          } else {
            state.vel.y = (spec.rthAlt - state.pos.y) * 1.2;
          }
        }
      } else {
        state.vel.x = -state.pos.x * 1.5;
        state.vel.z = -state.pos.z * 1.5;
        state.vel.y = state.pos.y > 3 ? -2.8 : -1.0;
        if (state.pos.y <= groundY) {
          state.pos.y = groundY;
          state.vel.set(0, 0, 0);
          state.flightState = "grounded";
          showBanner("RTH COMPLETE — LANDED ON HELIPAD", "info", 3.0);
        }
      }
      state.pos.addScaledVector(state.vel, dt);
    } else if (state.flightState === "mission") {
      thrustFactor = 1.12;
      const wp = state.waypoints[state.wpIndex];
      if (!wp) {
        state.flightState = "flying";
      } else {
        const dx = wp.x - state.pos.x, dy = wp.y - state.pos.y, dz = wp.z - state.pos.z;
        const dist = Math.hypot(dx, dy, dz);
        if (dist < 1.2) {
          state.wpIndex++;
          if (state.wpIndex >= state.waypoints.length) {
            state.flightState = "flying";
            showBanner(
              state.isSurveyMission
                ? `SURVEY COMPLETE (${state.surveyPhotos} PHOTOS CAPTURED)`
                : "MISSION COMPLETE — HOVERING",
              "info",
              3.5
            );
          }
        } else {
          const spd = Math.min(state.isSurveyMission ? 6.8 : 8.5, dist * 0.8 + 1.5);
          state.vel.set((dx / dist) * spd, (dy / dist) * spd, (dz / dist) * spd);
          const dHoriz = Math.hypot(dx, dz);
          if (dHoriz > 1.5) state.yaw = lerpAngle(state.yaw, Math.atan2(-dx, -dz), dt * 2.2);
          state.pos.addScaledVector(state.vel, dt);

          // Auto-shutter photo marker every 8 m during survey
          if (state.isSurveyMission && state.pos.distanceTo(state.lastSurveyPhotoPos) >= 8.0) {
            state.surveyPhotos++;
            state.lastSurveyPhotoPos.copy(state.pos);
            world.addPhotoMarker(new THREE.Vector3(state.pos.x, 0.22, state.pos.z));
          }
        }
      }
    } else {
      // Manual flight
      const yawRateRad = (spec.maxYawRate[mode] * Math.PI) / 180;
      state.yaw -= sticks.lx * yawRateRad * dt;

      const fwdX = -Math.sin(state.yaw), fwdZ = -Math.cos(state.yaw);
      const rightX = Math.cos(state.yaw), rightZ = -Math.sin(state.yaw);

      const maxSpd = spec.maxSpeed[mode];
      const maxVert = sticks.ly >= 0 ? spec.maxAscent[mode] : spec.maxDescent[mode];

      const targetVx = (fwdX * sticks.ry + rightX * sticks.rx) * maxSpd;
      const targetVz = (fwdZ * sticks.ry + rightZ * sticks.rx) * maxSpd;
      const targetVy = sticks.ly * maxVert;

      const windPushScale = mode === "atti" ? 0.55 : Math.max(0.03, (state.windLive - spec.windResist * 0.5) * 0.045);
      const windVx = Math.cos(state.windDir) * state.windLive * windPushScale;
      const windVz = Math.sin(state.windDir) * state.windLive * windPushScale;

      if (mode === "atti") {
        const accel = spec.accel.atti;
        state.vel.x += (targetVx * 0.65 + windVx - state.vel.x * 0.35) * accel * 0.22 * dt;
        state.vel.z += (targetVz * 0.65 + windVz - state.vel.z * 0.35) * accel * 0.22 * dt;
      } else {
        const blend = Math.min(1, spec.accel[mode] * dt * 0.65);
        state.vel.x += (targetVx + windVx - state.vel.x) * blend;
        state.vel.z += (targetVz + windVz - state.vel.z) * blend;
      }
      state.vel.y += (targetVy - state.vel.y) * Math.min(1, 5.5 * dt);
      state.pos.addScaledVector(state.vel, dt);

      thrustFactor = 1.0 + Math.hypot(state.vel.x, state.vel.z) * 0.04 + Math.max(0, state.vel.y) * 0.09 + state.windLive * 0.025;

      state.pos.y = Math.min(120, state.pos.y);
      const hDist = Math.hypot(state.pos.x, state.pos.z);
      if (hDist > 210) {
        state.pos.x = (state.pos.x / hDist) * 210;
        state.pos.z = (state.pos.z / hDist) * 210;
      }
      if (state.pos.y <= groundY) {
        state.pos.y = groundY;
        if (state.vel.y < -0.5) state.vel.y = 0;
        if (sticks.ly < -0.8) state.flightState = "grounded";
      }
    }

    resolveCollisions();
    updateObstacleDistances();

    // Update audio proximity radar tones & gentle haptic warning
    if (sfx) {
      const minObs = Math.min(state.obsDist.f, state.obsDist.b, state.obsDist.l, state.obsDist.r);
      if (state.flightState !== "grounded") {
        sfx.tickProximity(minObs, performance.now());
        if (minObs < 3.4) rumbleGp(90, 0.25, 0.55);
      }
    }

    // Record 5 Hz telemetry log while flying
    if (state.flightState !== "grounded" && !state.replayActive) {
      state.logTime += dt;
      state.logAccum += dt;
      if (state.logAccum >= 0.2) {
        state.logAccum = 0;
        const gps = window.worldToLatLon(state.pos.x, state.pos.z);
        let hdg = ((-state.yaw * 180) / Math.PI) % 360;
        if (hdg < 0) hdg += 360;
        state.flightLog.push({
          t: state.logTime, x: state.pos.x, y: state.pos.y, z: state.pos.z, yaw: state.yaw,
          lat: gps.lat, lon: gps.lon,
          alt: Math.max(0, state.pos.y - groundClearance()),
          hspd: Math.hypot(state.vel.x, state.vel.z),
          vspd: state.vel.y, hdg,
          batt: state.batteryPct, volt: state.voltageV, amp: state.currentA,
          mode: state.flightMode, cam: state.camMode
        });
        if (state.flightLog.length > 3600) state.flightLog.shift();
      }
    }

    // Terrain Following mode: keep height above roofs/structures underneath!
    if (state.terrainFollow && state.flightState === "flying") {
      raycaster.set(state.pos.clone(), new THREE.Vector3(0, -1, 0));
      raycaster.far = 90;
      const gHits = raycaster.intersectObjects(world.thermalMeshes, false);
      if (gHits.length > 0) {
        const floorY = gHits[0].point.y;
        if (state.pos.y - floorY < 8.0) {
          state.pos.y += (floorY + 8.5 - state.pos.y) * Math.min(1, dt * 3.0);
        }
      }
    }

    // No-Fly Zone (NFZ) Geofence boundary brake
    if (world.nfzZone) {
      const dxN = state.pos.x - world.nfzZone.x;
      const dzN = state.pos.z - world.nfzZone.z;
      const dN = Math.hypot(dxN, dzN);
      if (dN < world.nfzZone.radius + 1.2) {
        const nx = dxN / (dN || 1), nz = dzN / (dN || 1);
        state.pos.x = world.nfzZone.x + nx * (world.nfzZone.radius + 1.2);
        state.pos.z = world.nfzZone.z + nz * (world.nfzZone.radius + 1.2);
        state.vel.multiplyScalar(0.2);
        if (!state.nfzWarned) {
          state.nfzWarned = true;
          if (sfx) sfx.speak("Warning, restricted airspace boundary");
          showBanner("GEOFENCE: NO-FLY ZONE BOUNDARY", "danger", 2.8);
        }
      } else if (dN > world.nfzZone.radius + 6) {
        state.nfzWarned = false;
      }
    }

    // Realistic D-RTK 2 Base Station Accuracy (FIX -> FLOAT -> GPS 3D)
    const distBase = Math.hypot(state.pos.x, state.pos.z);
    const baseOccluded = (state.pos.x < -20 && state.pos.z > 20 && state.pos.y < 14);
    if (!state.spec.hasRtk) state.rtkStatus = "GPS 3D";
    else if (distBase > 135 || baseOccluded) state.rtkStatus = "RTK FLOAT";
    else state.rtkStatus = "RTK FIX";
    if (world.rtkBase && world.rtkBase.led) {
      world.rtkBase.led.material.color.setHex(state.rtkStatus === "RTK FIX" ? 0x22c55e : 0xf59e0b);
    }

    // Realistic O3+ signal strength simulation (distance + warehouse occlusion)
    const distHomeSig = Math.hypot(state.pos.x, state.pos.z);
    const occluded = (state.pos.x < -20 && state.pos.z > 20 && state.pos.y < 14) ? 24 : 0;
    state.signalPct = Math.max(12, Math.min(100, Math.round(100 - distHomeSig * 0.28 - occluded)));

    // Auto-RTH Failsafe (low battery <15% or signal loss <18%)
    if (state.autoRthEnabled && !state.failsafeTriggered && state.flightState === "flying" && state.flightState !== "rth") {
      if (state.batteryPct < 15 || state.signalPct < 18) {
        state.failsafeTriggered = true;
        state.flightState = "rth";
        state.rthPhase = state.pos.y < state.spec.rthAlt - 1 ? "climb" : "cruise";
        if (sfx) sfx.lowBatt();
        showBanner(
          state.batteryPct < 15 ? "FAILSAFE AUTO-RTH: CRITICAL BATTERY (<15%)" : "FAILSAFE AUTO-RTH: SIGNAL LOSS (<18%)",
          "danger",
          4.2
        );
        syncUI();
      }
    }
    if (state.flightState === "grounded") state.failsafeTriggered = false;

    // Enterprise environmental & sensor updates
    if (rainSys) rainSys.update(dt, state.pos, state.windLive, state.windDir);
    if (propDust) propDust.update(state.elapsed, state.pos, Math.max(0, state.pos.y - groundClearance()), state.flightState !== "grounded");
    if (spotlight) spotlight.update(state.pos, state.yaw, state.gimbalPitch);
    if (lidar) lidar.update(dt, state.pos, state.yaw);

    // Realistic visual tilt
    const fwdX = -Math.sin(state.yaw), fwdZ = -Math.cos(state.yaw);
    const rightX = Math.cos(state.yaw), rightZ = -Math.sin(state.yaw);
    const vFwd = state.vel.x * fwdX + state.vel.z * fwdZ;
    const vRight = state.vel.x * rightX + state.vel.z * rightZ;
    const maxTiltRad = (spec.maxTiltDeg[mode] * Math.PI) / 180;
    const tPitch = -Math.max(-maxTiltRad, Math.min(maxTiltRad, vFwd * 0.032));
    const tRoll = -Math.max(-maxTiltRad, Math.min(maxTiltRad, vRight * 0.032));
    state.pitch += (tPitch - state.pitch) * Math.min(1, dt * 8);
    state.roll += (tRoll - state.roll) * Math.min(1, dt * 8);

    // Battery discharge + real internal-resistance voltage sag under load!
    if (state.flightState !== "grounded") {
      const hoverAmps = spec.massKg * (spec.dualBattery ? 4.2 : 10.5);
      const targetAmps = hoverAmps * thrustFactor;
      state.currentA += (targetAmps - state.currentA) * Math.min(1, dt * 3.5);
      const drainPerSec = (100 / (spec.batteryMin * 60)) * Math.max(0.7, thrustFactor);
      state.batteryPct = Math.max(0, state.batteryPct - drainPerSec * dt);
      if (state.batteryPct < 20 && state.batteryPct > 19.9) {
        if (sfx) { sfx.lowBatt(); sfx.speak("Low battery, twenty percent"); }
        showBanner("LOW BATTERY (20%) — RTH RECOMMENDED", "danger", 3.5);
      }
    } else {
      state.currentA += (0.4 - state.currentA) * Math.min(1, dt * 4);
    }
    const ocv = spec.cells * (spec.emptyCellV + (spec.fullCellV - spec.emptyCellV) * (state.batteryPct / 100));
    const sagV = ocv - state.currentA * spec.internalRes;
    state.voltageV += (Math.max(spec.cells * 3.1, sagV) - state.voltageV) * Math.min(1, dt * 4);

    // Audio
    if (state.audioEnabled && state.gainNode) {
      const flying = state.flightState !== "grounded";
      const spd = state.vel.length();
      state.gainNode.gain.value = flying ? Math.min(0.06, 0.025 + spd * 0.002) : 0.0;
      state.osc1.frequency.value = 115 + spd * 5.2 + Math.max(0, state.vel.y) * 8;
      state.osc2.frequency.value = 172 + spd * 7.4;
    }

    updateModelTransform(dt);
  }

  function lerpAngle(a, b, t) {
    let diff = b - a;
    while (diff > Math.PI) diff -= Math.PI * 2;
    while (diff < -Math.PI) diff += Math.PI * 2;
    return a + diff * Math.min(1, t);
  }

  function updateModelTransform(dt) {
    const m = state.model;
    if (!m) return;
    m.root.position.copy(state.pos);
    m.root.rotation.set(0, state.yaw, 0);
    m.tiltGroup.rotation.set(state.pitch, 0, state.roll);
    m.gimbalPivot.rotation.set((state.gimbalPitch * Math.PI) / 180, 0, 0);

    const spinning = state.flightState !== "grounded";
    const spinSpeed = spinning ? 34 : 0;
    for (let i = 0; i < m.rotors.length; i++) {
      const r = m.rotors[i];
      r.group.rotation.y += spinSpeed * r.dir * dt;
      r.disc.visible = spinning;
    }
    m.strobe.visible = Math.sin(state.elapsed * 7) > 0.75;
  }

  // ---------------------------------------------------------------------------
  // Cameras, Thermal Spot Meter & Laser Rangefinder (LRF)
  // ---------------------------------------------------------------------------
  function updateCameras() {
    const gimbalWorldPos = state.spec.gimbalOffset.clone();
    gimbalWorldPos.applyAxisAngle(new THREE.Vector3(0, 1, 0), state.yaw);
    gimbalWorldPos.add(state.pos);
    gimbalCam.position.copy(gimbalWorldPos);

    // Subtle gimbal micro-inertia roll lag OR full FPV banking mode
    const targetLag = state.gimbalMode === "fpv"
      ? state.roll * 0.85
      : ((state.flightMode === "sport" || state.flightMode === "atti") ? state.roll * 0.14 : 0);
    state.gimbalRollLag += (targetLag - state.gimbalRollLag) * 0.16;
    const gEuler = new THREE.Euler((state.gimbalPitch * Math.PI) / 180, state.yaw, state.gimbalRollLag, "YXZ");
    gimbalCam.quaternion.setFromEuler(gEuler);

    // Subtle sun glare intensity when looking toward the sun
    const glareEl = $("sun-glare");
    if (glareEl) {
      if (state.camMode === "thermal" || state.timeOfDay === "night" || state.timeOfDay === "overcast") {
        glareEl.style.opacity = "0";
      } else {
        const camFwd = new THREE.Vector3(0, 0, -1).applyQuaternion(gimbalCam.quaternion);
        const sunDir = sunLight.position.clone().normalize();
        const dot = Math.max(0, camFwd.dot(sunDir));
        glareEl.style.opacity = (Math.pow(dot, 6) * (state.timeOfDay === "golden" ? 0.65 : 0.38)).toFixed(2);
      }
    }

    const targetFov = Math.max(2.2, state.spec.baseFov / (state.camMode === "wide" ? 1.0 : state.zoom));
    if (Math.abs(gimbalCam.fov - targetFov) > 0.05) {
      gimbalCam.fov = targetFov;
      gimbalCam.updateProjectionMatrix();
    }

    if (state.viewMode === "orbit" && orbitControls) {
      const delta = state.pos.clone().sub(orbitControls.target);
      chaseCam.position.add(delta);
      orbitControls.target.copy(state.pos);
      orbitControls.update();
    } else {
      const offset = state.spec.chaseOffset.clone();
      offset.applyAxisAngle(new THREE.Vector3(0, 1, 0), state.yaw);
      chaseCam.position.lerp(state.pos.clone().add(offset), 0.14);
      const lookTarget = state.pos.clone();
      lookTarget.y -= 0.1;
      chaseCam.lookAt(lookTarget);
    }
  }

  function updateReticleSensors(useThermal) {
    const needRay = useThermal || (state.lrfOn && state.spec.hasLrf);
    if (!needRay) {
      state.spotTempText = "";
      state.lrfText = "";
      return;
    }
    raycaster.setFromCamera(new THREE.Vector2(0, 0), gimbalCam);
    const hits = raycaster.intersectObjects(world.thermalMeshes, false);

    if (useThermal) {
      if (hits.length > 0) {
        const obj = hits[0].object;
        const baseT = obj.userData.tempC + Math.sin(state.elapsed * 3.7) * 0.2;
        const t = 20 + (baseT - 20) / Math.max(0.5, state.emissivity);
        state.spotTempText = t.toFixed(1) + " °C" + (obj.userData.label ? " · " + obj.userData.label : "");
      } else {
        state.spotTempText = "4.0 °C · SKY";
      }
    } else {
      state.spotTempText = "";
    }

    if (state.lrfOn && state.spec.hasLrf) {
      if (hits.length > 0 && hits[0].distance <= state.spec.lrfMaxM) {
        const h = hits[0];
        const gps = window.worldToLatLon(h.point.x, h.point.z);
        state.lrfText = `RNG ${h.distance.toFixed(1)}m · ${gps.lat.toFixed(5)}, ${gps.lon.toFixed(5)}`;
        const arr = lrfLine.geometry.attributes.position.array;
        arr[0] = gimbalCam.position.x; arr[1] = gimbalCam.position.y; arr[2] = gimbalCam.position.z;
        arr[3] = h.point.x; arr[4] = h.point.y; arr[5] = h.point.z;
        lrfLine.geometry.attributes.position.needsUpdate = true;
        lrfLine.visible = true;
        lrfDot.position.copy(h.point);
        lrfDot.scale.setScalar(0.85 + Math.sin(state.elapsed * 12) * 0.25);
        lrfDot.visible = true;
      } else {
        state.lrfText = "RNG OUT OF RANGE";
        lrfLine.visible = false;
        lrfDot.visible = false;
      }
    } else {
      state.lrfText = "";
      lrfLine.visible = false;
      lrfDot.visible = false;
    }

    // Update 3D ground camera footprint rectangle (visible in Chase / Orbit views)
    const showFp = state.flightState !== "grounded" && state.viewMode !== "fpv";
    footprintLine.visible = showFp;
    if (showFp) {
      const agl = Math.max(2, state.pos.y - groundClearance());
      const vHalf = Math.tan(((gimbalCam.fov || 58) * Math.PI) / 360) * agl;
      const hHalf = vHalf * (gimbalCam.aspect || 1.6);
      const fwdX = -Math.sin(state.yaw), fwdZ = -Math.cos(state.yaw);
      const rightX = Math.cos(state.yaw), rightZ = -Math.sin(state.yaw);
      const pitchShift = Math.max(-1.6, Math.min(4.0, Math.cos((state.gimbalPitch * Math.PI) / 180) * agl * 1.15));
      const cx = state.pos.x + fwdX * pitchShift;
      const cz = state.pos.z + fwdZ * pitchShift;
      const pts = [
        [cx - rightX * hHalf - fwdX * vHalf, cz - rightZ * hHalf - fwdZ * vHalf],
        [cx + rightX * hHalf - fwdX * vHalf, cz + rightZ * hHalf - fwdZ * vHalf],
        [cx + rightX * hHalf + fwdX * vHalf, cz + rightZ * hHalf + fwdZ * vHalf],
        [cx - rightX * hHalf + fwdX * vHalf, cz - rightZ * hHalf + fwdZ * vHalf]
      ];
      const fArr = footprintLine.geometry.attributes.position.array;
      for (let i = 0; i < 4; i++) {
        fArr[i * 3] = pts[i][0]; fArr[i * 3 + 1] = 0.25; fArr[i * 3 + 2] = pts[i][1];
      }
      fArr[12] = pts[0][0]; fArr[13] = 0.25; fArr[14] = pts[0][1];
      footprintLine.geometry.attributes.position.needsUpdate = true;
    }
  }

  function renderFrame() {
    const { w, h } = getViewportSize();
    const isExternalCam = state.viewMode === "chase" || state.viewMode === "orbit";
    const activeCam = isExternalCam ? chaseCam : gimbalCam;
    const fogOrig = scene.fog;

    if (state.camMode === "split" && state.spec.hasThermal) {
      renderer.setScissorTest(true);
      const halfW = Math.floor(w / 2);

      gimbalCam.aspect = halfW / h;
      gimbalCam.fov = Math.max(2.2, state.spec.baseFov / state.zoom);
      gimbalCam.updateProjectionMatrix();
      chaseCam.aspect = halfW / h;
      chaseCam.updateProjectionMatrix();
      scene.background = skyColor;
      scene.fog = fogOrig;
      if (skyMesh) skyMesh.visible = (state.timeOfDay !== "night");
      if (world.setVisualEffectsActive) world.setVisualEffectsActive(true);
      if (spotlight) spotlight.hideFx(false);
      if (rainSys) rainSys.mesh.visible = (state.weather === "rain");
      world.applyThermalMode(false, state.palette);
      state.model.root.visible = isExternalCam;
      renderer.setViewport(0, 0, halfW, h);
      renderer.setScissor(0, 0, halfW, h);
      renderer.render(scene, activeCam);

      scene.background = thermalBg;
      scene.fog = null;
      if (skyMesh) skyMesh.visible = false;
      if (world.setVisualEffectsActive) world.setVisualEffectsActive(false);
      if (spotlight) spotlight.hideFx(true);
      if (rainSys) rainSys.mesh.visible = false;
      world.applyThermalMode(true, state.palette);
      state.model.root.visible = false;
      renderer.setViewport(halfW, 0, w - halfW, h);
      renderer.setScissor(halfW, 0, w - halfW, h);
      renderer.render(scene, gimbalCam);
      updateReticleSensors(true);
      updateHotspotBoxes(true, true);

      renderer.setScissorTest(false);
      scene.fog = fogOrig;
      if (skyMesh) skyMesh.visible = (state.timeOfDay !== "night");
      if (world.setVisualEffectsActive) world.setVisualEffectsActive(true);
      if (spotlight) spotlight.hideFx(false);
      if (rainSys) rainSys.mesh.visible = (state.weather === "rain");
      state.model.root.visible = isExternalCam;
    } else if (state.camMode === "thermal" && state.spec.hasThermal) {
      gimbalCam.aspect = w / h;
      gimbalCam.fov = Math.max(4.5, state.spec.baseFov / Math.min(state.zoom, 8));
      gimbalCam.updateProjectionMatrix();
      scene.background = thermalBg;
      scene.fog = null;
      if (skyMesh) skyMesh.visible = false;
      if (world.setVisualEffectsActive) world.setVisualEffectsActive(false);
      if (spotlight) spotlight.hideFx(true);
      if (rainSys) rainSys.mesh.visible = false;
      world.applyThermalMode(true, state.palette);
      state.model.root.visible = false;
      renderer.setViewport(0, 0, w, h);
      renderer.render(scene, gimbalCam);
      updateReticleSensors(true);
      updateHotspotBoxes(true, false);
      scene.fog = fogOrig;
      if (skyMesh) skyMesh.visible = (state.timeOfDay !== "night");
      if (world.setVisualEffectsActive) world.setVisualEffectsActive(true);
      if (spotlight) spotlight.hideFx(false);
      if (rainSys) rainSys.mesh.visible = (state.weather === "rain");
    } else {
      gimbalCam.aspect = w / h;
      gimbalCam.updateProjectionMatrix();
      chaseCam.aspect = w / h;
      chaseCam.updateProjectionMatrix();
      scene.background = skyColor;
      scene.fog = fogOrig;
      if (skyMesh) skyMesh.visible = (state.timeOfDay !== "night");
      if (world.setVisualEffectsActive) world.setVisualEffectsActive(true);
      if (spotlight) spotlight.hideFx(false);
      if (rainSys) rainSys.mesh.visible = (state.weather === "rain");
      world.applyThermalMode(false, state.palette);
      state.model.root.visible = isExternalCam;
      renderer.setViewport(0, 0, w, h);
      renderer.render(scene, activeCam);
      updateReticleSensors(false);
      updateHotspotBoxes(false, false);
    }
  }

  // ---------------------------------------------------------------------------
  // 2D Instruments
  // ---------------------------------------------------------------------------
  const compCtx = $("compass-canvas").getContext("2d");
  const horCtx = $("horizon-canvas").getContext("2d");
  const mapCtx = $("minimap-canvas").getContext("2d");
  const stkCtx = $("stick-canvas").getContext("2d");

  function drawCompass() {
    const w = compCtx.canvas.width, h = compCtx.canvas.height;
    compCtx.clearRect(0, 0, w, h);
    let hdg = ((-state.yaw * 180) / Math.PI) % 360;
    if (hdg < 0) hdg += 360;
    const labels = { 0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW" };
    compCtx.font = "bold 10px monospace";
    compCtx.textAlign = "center";
    for (let deg = Math.floor(hdg - 55); deg <= Math.ceil(hdg + 55); deg += 5) {
      const norm = ((deg % 360) + 360) % 360;
      const x = w / 2 + (deg - hdg) * 2.4;
      if (x < 0 || x > w) continue;
      const isMajor = norm % 15 === 0;
      compCtx.fillStyle = labels[norm] ? "#38bdf8" : "#93a7be";
      compCtx.fillRect(x, h - (isMajor ? 8 : 4), 1, isMajor ? 8 : 4);
      if (labels[norm]) compCtx.fillText(labels[norm], x, 14);
      else if (norm % 30 === 0) compCtx.fillText(String(norm), x, 14);
    }
  }

  function drawHorizon() {
    const w = horCtx.canvas.width, h = horCtx.canvas.height;
    const cx = w / 2, cy = h / 2, r = w / 2 - 2;
    horCtx.clearRect(0, 0, w, h);
    horCtx.save();
    horCtx.beginPath();
    horCtx.arc(cx, cy, r, 0, Math.PI * 2);
    horCtx.clip();
    horCtx.translate(cx, cy);
    horCtx.rotate(state.roll);
    const pitchPx = (state.pitch * 180 / Math.PI) * 1.4;
    horCtx.fillStyle = "#1d4e89";
    horCtx.fillRect(-w, -h + pitchPx, w * 2, h);
    horCtx.fillStyle = "#3f533b";
    horCtx.fillRect(-w, pitchPx, w * 2, h);
    horCtx.strokeStyle = "#e2e8f0";
    horCtx.lineWidth = 1.5;
    horCtx.beginPath();
    horCtx.moveTo(-r, pitchPx);
    horCtx.lineTo(r, pitchPx);
    horCtx.stroke();
    horCtx.restore();

    horCtx.strokeStyle = "#38bdf8";
    horCtx.lineWidth = 2;
    horCtx.beginPath();
    horCtx.moveTo(cx - 20, cy); horCtx.lineTo(cx - 6, cy);
    horCtx.moveTo(cx + 6, cy); horCtx.lineTo(cx + 20, cy);
    horCtx.arc(cx, cy, 3, 0, Math.PI * 2);
    horCtx.stroke();
  }

  function drawMinimap() {
    const w = mapCtx.canvas.width, h = mapCtx.canvas.height;
    const cx = w / 2, cy = h / 2, scale = 0.72;
    mapCtx.clearRect(0, 0, w, h);
    mapCtx.strokeStyle = "rgba(148,179,214,0.18)";
    mapCtx.lineWidth = 1;
    [25, 50].forEach((m) => {
      mapCtx.beginPath();
      mapCtx.arc(cx, cy, m * scale, 0, Math.PI * 2);
      mapCtx.stroke();
    });

    const zones = [
      { x: -38, z: -45, c: "#60a5fa", t: "SOL" },
      { x: 42, z: -40, c: "#fb923c", t: "SUB" },
      { x: -40, z: 35, c: "#94a3b8", t: "WH" },
      { x: 0, z: -68, c: "#eab308", t: "CRN" },
      { x: 47, z: 44, c: "#4ade80", t: "SAR" }
    ];
    mapCtx.font = "bold 9px monospace";
    mapCtx.textAlign = "center";
    zones.forEach((z) => {
      const mx = cx + z.x * scale, my = cy + z.z * scale;
      mapCtx.fillStyle = z.c;
      mapCtx.fillRect(mx - 3, my - 3, 6, 6);
      mapCtx.fillText(z.t, mx, my - 6);
    });

    // No-Fly Zone ring on radar minimap
    if (world.nfzZone) {
      mapCtx.fillStyle = "rgba(239,68,68,0.22)";
      mapCtx.strokeStyle = "rgba(239,68,68,0.8)";
      mapCtx.beginPath();
      mapCtx.arc(cx + world.nfzZone.x * scale, cy + world.nfzZone.z * scale, world.nfzZone.radius * scale, 0, Math.PI * 2);
      mapCtx.fill();
      mapCtx.stroke();
    }

    mapCtx.fillStyle = "#facc15";
    mapCtx.fillText("H", cx, cy + 3);

    // Live Wind Direction Vector Arrow (upper-right corner of radar)
    const wx = w - 22, wy = 22;
    const wLen = 5 + Math.min(9, state.windLive * 0.75);
    mapCtx.save();
    mapCtx.translate(wx, wy);
    mapCtx.rotate(state.windDir);
    mapCtx.strokeStyle = "rgba(125,211,252,0.85)";
    mapCtx.lineWidth = 1.6;
    mapCtx.beginPath();
    mapCtx.moveTo(-wLen * 0.6, 0);
    mapCtx.lineTo(wLen * 0.7, 0);
    mapCtx.lineTo(wLen * 0.3, -3.2);
    mapCtx.moveTo(wLen * 0.7, 0);
    mapCtx.lineTo(wLen * 0.3, 3.2);
    mapCtx.stroke();
    mapCtx.restore();

    // AR PinPoints on radar
    state.pins.forEach((p) => {
      mapCtx.fillStyle = "#f97316";
      mapCtx.beginPath();
      mapCtx.arc(cx + p.x * scale, cy + p.z * scale, 2.8, 0, Math.PI * 2);
      mapCtx.fill();
    });

    if (state.waypoints.length > 0) {
      mapCtx.strokeStyle = state.isSurveyMission ? "rgba(34,197,94,0.8)" : "rgba(56,189,248,0.7)";
      mapCtx.beginPath();
      state.waypoints.forEach((wp, i) => {
        const mx = cx + wp.x * scale, my = cy + wp.z * scale;
        if (i === 0) mapCtx.moveTo(mx, my);
        else mapCtx.lineTo(mx, my);
      });
      mapCtx.stroke();
    }

    const dx = Math.max(8, Math.min(w - 8, cx + state.pos.x * scale));
    const dy = Math.max(8, Math.min(h - 8, cy + state.pos.z * scale));
    mapCtx.save();
    mapCtx.translate(dx, dy);
    mapCtx.rotate(-state.yaw);
    mapCtx.fillStyle = "#38bdf8";
    mapCtx.beginPath();
    mapCtx.moveTo(0, -6);
    mapCtx.lineTo(-4.5, 5);
    mapCtx.lineTo(4.5, 5);
    mapCtx.closePath();
    mapCtx.fill();
    mapCtx.restore();
  }

  function drawSticks() {
    const w = stkCtx.canvas.width, h = stkCtx.canvas.height;
    stkCtx.clearRect(0, 0, w, h);
    const s = state.lastStick;
    [{ cx: 32, cy: 31, x: s.lx, y: -s.ly }, { cx: 100, cy: 31, x: s.rx, y: -s.ry }].forEach((b) => {
      stkCtx.strokeStyle = "rgba(148,179,214,0.35)";
      stkCtx.beginPath();
      stkCtx.arc(b.cx, b.cy, 22, 0, Math.PI * 2);
      stkCtx.stroke();
      stkCtx.fillStyle = "#38bdf8";
      stkCtx.beginPath();
      stkCtx.arc(b.cx + b.x * 18, b.cy + b.y * 18, 4, 0, Math.PI * 2);
      stkCtx.fill();
    });
    $("hud-gamepad").textContent = s.gamepad ? "RC: " + s.gpName : `KB MODE ${state.rc.mode}`;
  }

  // ---------------------------------------------------------------------------
  // UI Sync & HUD Loop
  // ---------------------------------------------------------------------------
  function syncUI() {
    $("hud-drone-name").textContent = state.spec.name;
    const modeEl = $("hud-flight-mode");
    modeEl.textContent = state.flightMode.toUpperCase() + "-MODE";
    modeEl.className = "pill mode-pill " + state.flightMode;

    $("hud-flight-state").textContent = state.flightState.toUpperCase().replace("_", " ");
    $("hud-rtk").textContent = state.rtkStatus;
    $("hud-rtk").style.color = state.rtkStatus === "RTK FIX" ? "#86efac" : (state.rtkStatus === "RTK FLOAT" ? "#fde047" : "#93a7be");
    if ($("btn-swap-batt")) {
      $("btn-swap-batt").classList.toggle("hidden", !(state.flightState === "grounded" && state.batteryPct < 95));
    }
    $("hud-batt-cell").textContent = state.spec.cells + "S";
    $("btn-cam-view").textContent =
      state.viewMode === "fpv" ? "FPV GIMBAL" :
      (state.viewMode === "chase" ? "CHASE CAM" : "ORBIT DRONE");
    if (djiRc && $("btn-rc-view-side")) {
      $("btn-rc-view-side").textContent = "RC: " + djiRc.getView().toUpperCase();
    }

    document.querySelectorAll(".cam-btn").forEach((btn) => {
      const m = btn.dataset.cam;
      const disabled = !state.spec.hasThermal && (m === "thermal" || m === "split");
      btn.classList.toggle("active", m === state.camMode);
      btn.classList.toggle("disabled", disabled);
    });

    const lrfBtn = $("btn-lrf");
    lrfBtn.classList.toggle("disabled", !state.spec.hasLrf);
    lrfBtn.classList.toggle("active", state.lrfOn && state.spec.hasLrf);
    lrfBtn.textContent = state.lrfOn && state.spec.hasLrf
      ? (I18N ? I18N.t("lrfOn") : "L · LRF ON")
      : (I18N ? I18N.t("lrfOff") : "L · LRF OFF");

    const isThermal = state.camMode === "thermal" && state.spec.hasThermal;
    const isSplit = state.camMode === "split" && state.spec.hasThermal;
    $("split-divider").classList.toggle("hidden", !isSplit);
    $("split-label-left").classList.toggle("hidden", !isSplit);
    $("split-label-right").classList.toggle("hidden", !isSplit);
    $("reticle").classList.toggle("split-right", isSplit);
    $("thermal-legend").classList.toggle("hidden", !(isThermal || isSplit));
    $("spot-temp").classList.toggle("hidden", !(isThermal || isSplit));
    $("lrf-readout").classList.toggle("hidden", !(state.lrfOn && state.spec.hasLrf));

    $("thermal-gradient").className = state.palette === "ironbow" ? "" : state.palette;
    $("btn-palette").textContent = state.palette.toUpperCase();

    $("btn-rec").classList.toggle("recording", state.recording);
    $("hud-rec").classList.toggle("hidden", !state.recording);

    $("btn-takeoff").textContent = state.flightState === "grounded"
      ? (I18N ? I18N.t("takeoffBtn") : "▲ TAKEOFF")
      : (I18N ? I18N.t("landBtn") : "▼ LAND");
    $("btn-wp-run").textContent = (state.flightState === "mission"
      ? (I18N ? I18N.t("stopMissionBtn") : "■ STOP")
      : (I18N ? I18N.t("missionBtn") : "▶ MISSION")) + " (" + state.waypoints.length + ")";
    $("hud-wp-info").textContent = state.waypoints.length + " WP";

    $("mission-progress").classList.toggle("hidden", !(state.flightState === "mission" && state.isSurveyMission));

    document.querySelectorAll("#drone-selector .drone-card").forEach((c) => {
      c.classList.toggle("active", c.dataset.drone === state.droneId);
    });
    document.querySelectorAll("#palette-selector .seg-btn").forEach((b) => {
      b.classList.toggle("active", b.dataset.palette === state.palette);
    });
  }

  function updateObsBar(id, valId, dist) {
    const el = $(id), vel = $(valId);
    if (dist > 30) {
      vel.textContent = "--";
      el.classList.remove("warn", "danger");
    } else {
      vel.textContent = dist.toFixed(1) + "m";
      el.classList.toggle("danger", dist < 3.5);
      el.classList.toggle("warn", dist >= 3.5 && dist < 8.5);
    }
  }

  let fpsFrames = 0, fpsTime = 0;

  function updateHUD(dt) {
    fpsFrames++; fpsTime += dt;
    if (fpsTime >= 0.4) {
      $("hud-fps-val").textContent = Math.round(fpsFrames / fpsTime);
      fpsFrames = 0; fpsTime = 0;
    }

    const alt = Math.max(0, state.pos.y - groundClearance());
    const dist = Math.hypot(state.pos.x, state.pos.z);

    // Live GSD (Ground Sample Distance, cm/px) assuming 4/3 or 1/2" sensor width 17.3mm / 5280px
    if ($("hud-gsd-pill")) {
      const fovRad = ((gimbalCam.fov || 58) * Math.PI) / 180;
      const swathM = 2 * Math.max(1, alt) * Math.tan(fovRad * 0.5) * 1.45;
      const gsdCm = (swathM / 5280) * 100;
      $("hud-gsd-pill").textContent = alt > 0.5 ? `GSD ${gsdCm.toFixed(2)} cm/px` : "GSD -- cm/px";
    }
    const hspd = Math.hypot(state.vel.x, state.vel.z);
    let hdg = ((-state.yaw * 180) / Math.PI) % 360;
    if (hdg < 0) hdg += 360;

    $("hud-alt").textContent = alt.toFixed(1);
    $("hud-dist").textContent = dist.toFixed(1);
    $("hud-hspd").textContent = hspd.toFixed(1);
    $("hud-vspd").textContent = state.vel.y.toFixed(1);
    $("hud-hdg").textContent = String(Math.round(hdg)).padStart(3, "0") + "°";

    const gps = window.worldToLatLon(state.pos.x, state.pos.z);
    $("hud-latlon").textContent = `${gps.lat.toFixed(5)}, ${gps.lon.toFixed(5)}`;

    $("hud-zoom-val").textContent = (state.camMode === "wide" ? 1.0 : state.zoom).toFixed(1) + "×";
    $("hud-gimbal-val").textContent = Math.round(state.gimbalPitch) + "°";
    $("hud-wind-val").textContent = state.windLive.toFixed(1) + " m/s";

    $("hud-batt-pct").textContent = Math.round(state.batteryPct) + "%";
    $("hud-batt-volt").textContent = state.voltageV.toFixed(1) + "V";
    $("hud-batt-amp").textContent = state.currentA.toFixed(1) + "A";

    if (state.spotTempText) $("spot-temp").textContent = state.spotTempText;
    if (state.lrfText) $("lrf-readout").textContent = state.lrfText;

    if (state.recording) {
      const sec = Math.floor((performance.now() - state.recStartTime) / 1000);
      const mm = String(Math.floor(sec / 60)).padStart(2, "0");
      const ss = String(sec % 60).padStart(2, "0");
      $("hud-rec-time").textContent = `${mm}:${ss}`;
    }

    if (state.flightState === "mission" && state.isSurveyMission && state.waypoints.length > 0) {
      const pct = Math.min(100, Math.round((state.wpIndex / state.waypoints.length) * 100));
      $("mission-prog-text").textContent = `SURVEY ${state.wpIndex}/${state.waypoints.length}`;
      $("mission-prog-fill").style.width = pct + "%";
      $("mission-photos-text").textContent = `${state.surveyPhotos} IMG`;
    }

    updateObsBar("obs-f", "obs-f-val", state.obsDist.f);
    updateObsBar("obs-b", "obs-b-val", state.obsDist.b);
    updateObsBar("obs-l", "obs-l-val", state.obsDist.l);
    updateObsBar("obs-r", "obs-r-val", state.obsDist.r);
    updateRadarArc("arc-f", state.obsDist.f);
    updateRadarArc("arc-b", state.obsDist.b);
    updateRadarArc("arc-l", state.obsDist.l);
    updateRadarArc("arc-r", state.obsDist.r);
    $("obs-u-val").textContent = state.obsDist.u > 30 ? "--" : state.obsDist.u.toFixed(1) + "m";
    $("obs-d-val").textContent = state.obsDist.d.toFixed(1) + "m";
    $("hud-link-val").textContent = state.signalPct + "%";

    drawCompass();
    drawHorizon();
    drawMinimap();
    drawSticks();

    if (djiRc) {
      djiRc.update(
        {
          droneId: state.droneId,
          spec: state.spec,
          flightMode: state.flightMode,
          flightState: state.flightState,
          batteryPct: state.batteryPct,
          voltageV: state.voltageV,
          alt,
          dist,
          hspd,
          vspd: state.vel.y,
          gimbalPitch: state.gimbalPitch,
          zoom: state.camMode === "wide" ? 1.0 : state.zoom,
          lrfOn: state.lrfOn && state.spec.hasLrf,
          recording: state.recording,
          rcMode: state.rc.mode,
          usbLinked: !!state.lastStick.gamepad,
          usbName: state.lastStick.gpName
        },
        state.lastStick
      );
    }
  }

  // ---------------------------------------------------------------------------
  // UI Event Bindings
  // ---------------------------------------------------------------------------
  $("btn-menu").addEventListener("click", () => toggleModal("menu", true));
  $("btn-menu-close").addEventListener("click", () => toggleModal("menu", false));
  $("btn-start").addEventListener("click", () => toggleModal("menu", false));
  $("btn-grid-open").addEventListener("click", () => toggleModal("grid", true));
  $("btn-grid-close").addEventListener("click", () => toggleModal("grid", false));
  $("btn-rc-cal").addEventListener("click", () => toggleModal("rc", true));
  $("btn-open-rc-from-menu").addEventListener("click", () => toggleModal("rc", true));
  $("btn-rc-close").addEventListener("click", () => toggleModal("rc", false));
  $("btn-audio").addEventListener("click", toggleAudio);
  $("hud-flight-mode").addEventListener("click", cycleMode);
  $("btn-cam-view").addEventListener("click", toggleViewMode);
  $("btn-palette").addEventListener("click", cyclePalette);
  $("btn-lrf").addEventListener("click", toggleLrf);
  $("btn-photo").addEventListener("click", takeSnapshot);
  $("btn-rec").addEventListener("click", toggleRecording);
  $("btn-takeoff").addEventListener("click", triggerTakeoffLand);
  $("btn-rth").addEventListener("click", triggerRTH);
  $("btn-wp-add").addEventListener("click", addWaypoint);
  $("btn-wp-run").addEventListener("click", toggleMission);
  $("btn-reset").addEventListener("click", () => {
    world.clearWaypointMarkers();
    state.waypoints = [];
    state.isSurveyMission = false;
    resetDrone("helipad");
  });

  $("btn-zoom-in").addEventListener("click", () => {
    state.zoom = Math.min(state.spec.maxZoom, state.zoom * 1.5);
    if (state.camMode === "wide") state.camMode = "zoom";
    syncUI();
  });
  $("btn-zoom-out").addEventListener("click", () => { state.zoom = Math.max(1.0, state.zoom / 1.5); syncUI(); });
  $("btn-gimbal-up").addEventListener("click", () => { state.gimbalPitch = Math.min(30, state.gimbalPitch + 10); });
  $("btn-gimbal-down").addEventListener("click", () => { state.gimbalPitch = Math.max(-90, state.gimbalPitch - 10); });
  $("btn-gimbal-reset").addEventListener("click", () => { state.gimbalPitch = 0; });
  $("btn-gimbal-mode").addEventListener("click", () => {
    state.gimbalMode = state.gimbalMode === "follow" ? "fpv" : "follow";
    $("btn-gimbal-mode").textContent = "GMB: " + state.gimbalMode.toUpperCase();
    $("btn-gimbal-mode").classList.toggle("active", state.gimbalMode === "fpv");
    if (sfx) sfx.click();
    showBanner("GIMBAL MODE: " + state.gimbalMode.toUpperCase(), "info", 1.6);
  });
  $("btn-tf").addEventListener("click", () => {
    state.terrainFollow = !state.terrainFollow;
    $("btn-tf").textContent = state.terrainFollow ? "TF: ON" : "TF: OFF";
    $("btn-tf").classList.toggle("active", state.terrainFollow);
    if (sfx) sfx.click();
    showBanner(state.terrainFollow ? "TERRAIN FOLLOWING ON (8.5m AGL MIN)" : "TERRAIN FOLLOWING OFF", "info", 1.8);
  });
  $("btn-swap-batt").addEventListener("click", () => {
    state.batteryPct = 100;
    state.voltageV = state.spec.cells * state.spec.fullCellV;
    state.failsafeTriggered = false;
    if (sfx) sfx.speak("Battery swapped, ready to resume");
    showBanner("FRESH BATTERY INSTALLED (100%)", "info", 2.4);
    syncUI();
  });

  document.querySelectorAll(".cam-btn").forEach((b) => b.addEventListener("click", () => setCamMode(b.dataset.cam)));
  document.querySelectorAll("#drone-selector .drone-card").forEach((c) => c.addEventListener("click", () => loadDrone(c.dataset.drone)));
  document.querySelectorAll("#quality-selector .seg-btn").forEach((b) => b.addEventListener("click", () => {
    document.querySelectorAll("#quality-selector .seg-btn").forEach((x) => x.classList.remove("active"));
    b.classList.add("active");
    applyQuality(b.dataset.quality);
  }));
  document.querySelectorAll("#time-selector .seg-btn").forEach((b) => b.addEventListener("click", () => {
    applyTimeOfDay(b.dataset.time);
  }));
  document.querySelectorAll("#weather-selector .seg-btn").forEach((b) => b.addEventListener("click", () => {
    applyWeather(b.dataset.weather);
  }));

  // ---------------------------------------------------------------------------
  // Enterprise Features Helpers: Radar Arcs, Hotspots, PinPoints, POI, Map, Drills
  // ---------------------------------------------------------------------------
  function updateRadarArc(id, dist) {
    const el = $(id);
    if (!el) return;
    el.classList.toggle("danger", dist < 3.5);
    el.classList.toggle("warn", dist >= 3.5 && dist < 8.5);
  }

  function updateHotspotBoxes(active, isSplit) {
    const layer = $("hotspot-layer");
    if (!layer) return;
    if (!active || !world.poiTargets) {
      layer.innerHTML = "";
      return;
    }
    const { w, h } = getViewportSize();
    const vpRect = $("viewport").getBoundingClientRect();
    let minT = 999, maxT = -999, sumT = 0, cnt = 0;
    let html = "";
    const tmp = new THREE.Vector3();
    for (let i = 0; i < world.poiTargets.length; i++) {
      const t = world.poiTargets[i];
      minT = Math.min(minT, t.temp); maxT = Math.max(maxT, t.temp); sumT += t.temp; cnt++;
      if (t.temp < state.isoTemp) continue;
      tmp.set(t.x, t.y, t.z).project(gimbalCam);
      if (tmp.z < -1 || tmp.z > 1 || tmp.x < -1 || tmp.x > 1 || tmp.y < -1 || tmp.y > 1) continue;
      const sx = isSplit
        ? vpRect.left + w / 2 + (tmp.x * 0.5 + 0.5) * (w / 2)
        : vpRect.left + (tmp.x * 0.5 + 0.5) * w;
      const sy = vpRect.top + (-tmp.y * 0.5 + 0.5) * h;
      html += `<div class="hotspot-box" style="left:${sx.toFixed(0)}px;top:${sy.toFixed(0)}px;width:44px;height:44px;"><span>${t.temp}°C</span></div>`;
    }
    layer.innerHTML = html;
    if (cnt > 0) {
      $("thermal-stats").textContent = `MIN ${minT}° · AVG ${Math.round(sumT / cnt)}° · MAX ${maxT}°`;
    }
  }

  function dropPinPoint() {
    raycaster.setFromCamera(new THREE.Vector2(0, 0), gimbalCam);
    const hits = raycaster.intersectObjects(world.thermalMeshes, false);
    const pt = hits.length > 0 ? hits[0].point.clone() : new THREE.Vector3(state.pos.x, 0.5, state.pos.z);
    const label = hits.length > 0 ? (hits[0].object.userData.label || "Target") : "PinPoint";
    const temp = hits.length > 0 ? hits[0].object.userData.tempC : null;
    const gps = window.worldToLatLon(pt.x, pt.z);
    state.pins.push({ x: pt.x, y: pt.y, z: pt.z, lat: gps.lat, lon: gps.lon, alt: pt.y, label, tempText: temp ? temp + "°C" : "" });

    const pin = new THREE.Group();
    const pole = new THREE.Mesh(
      new THREE.CylinderGeometry(0.12, 0.12, 4.5, 6),
      new THREE.MeshBasicMaterial({ color: 0xf97316 })
    );
    pole.position.y = 2.25;
    const head = new THREE.Mesh(
      new THREE.OctahedronGeometry(0.65),
      new THREE.MeshBasicMaterial({ color: 0xfbbf24 })
    );
    head.position.y = 4.9;
    pin.add(pole, head);
    pin.position.copy(pt);
    pinGroup.add(pin);

    $("btn-pin").textContent = `B · +PIN (${state.pins.length})`;
    if (sfx) sfx.pinDrop();
    checkChallengeProgress(pt.x, pt.z);
    showBanner(`AR PIN #${state.pins.length}: ${label.toUpperCase()}`, "info", 2.2);
  }

  function toggleSpotlight() {
    if (!spotlight) return;
    spotlight.setOn(!spotlight.isOn());
    $("btn-spotlight").classList.toggle("active", spotlight.isOn());
    if (sfx) sfx.click();
    showBanner(spotlight.isOn() ? "SPOTLIGHT ON" : "SPOTLIGHT OFF", "info", 1.5);
  }

  function toggleLidar() {
    if (!lidar) return;
    lidar.setActive(!lidar.isActive());
    $("btn-lidar").classList.toggle("active", lidar.isActive());
    if (sfx) sfx.click();
    showBanner(lidar.isActive() ? "LIDAR L2 SCANNING POINT CLOUD" : "LIDAR L2 PAUSED", "info", 1.8);
  }

  function togglePoiOrbit() {
    if (state.poiActive) {
      state.poiActive = false;
      state.poiTarget = null;
      $("btn-poi").classList.remove("active");
      showBanner("POI ORBIT STOPPED", "info", 1.4);
      return;
    }
    if (!world.poiTargets || !world.poiTargets.length) return;
    let best = world.poiTargets[0], bestD = 9999;
    world.poiTargets.forEach((t) => {
      const d = Math.hypot(t.x - state.pos.x, t.z - state.pos.z);
      if (d < bestD) { bestD = d; best = t; }
    });
    state.poiTarget = best;
    state.poiAngle = Math.atan2(state.pos.z - best.z, state.pos.x - best.x);
    state.poiActive = true;
    state.flightState = "flying";
    $("btn-poi").classList.add("active");
    if (sfx) sfx.click();
    showBanner("POI ORBIT: " + best.name.toUpperCase(), "info", 2.4);
  }

  function checkChallengeProgress(x, z) {
    if (!state.activeChallenge) return;
    let newlyDone = false;
    state.activeChallenge.targets.forEach((t) => {
      if (!state.challengeHits[t.id] && Math.hypot(t.x - x, t.z - z) <= t.radius) {
        state.challengeHits[t.id] = true;
        newlyDone = true;
      }
    });
    if (newlyDone) {
      if (sfx) sfx.success();
      updateChallengeHud();
      const allDone = state.activeChallenge.targets.every((t) => state.challengeHits[t.id]);
      if (allDone) {
        const bonus = Math.round(state.challengeTimeLeft * 5 + state.batteryPct * 10);
        showBanner(`DRILL COMPLETE! SCORE: ${bonus}`, "info", 5.0);
        state.activeChallenge = null;
        $("challenge-hud").classList.add("hidden");
      }
    }
  }

  function updateChallengeHud() {
    if (!state.activeChallenge) return;
    const s = Math.ceil(state.challengeTimeLeft);
    $("ch-title").textContent = state.activeChallenge.title.toUpperCase();
    $("ch-timer").textContent = `${String(Math.floor(s / 60)).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}`;
    $("ch-list").innerHTML = state.activeChallenge.targets.map((t) =>
      `<div class="${state.challengeHits[t.id] ? "done" : ""}">${state.challengeHits[t.id] ? "☑" : "☐"} ${t.label}</div>`
    ).join("");
  }

  function drawMissionMap() {
    const cv = $("mission-map-canvas");
    if (!cv) return;
    const ctx = cv.getContext("2d");
    const w = cv.width, h = cv.height, cx = w / 2, cy = h / 2, sc = 2.6;
    ctx.fillStyle = "#08131d";
    ctx.fillRect(0, 0, w, h);
    ctx.strokeStyle = "rgba(148,179,214,0.12)";
    for (let x = 0; x < w; x += 40) { ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke(); }
    for (let y = 0; y < h; y += 40) { ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke(); }
    // Roads
    ctx.fillStyle = "#1f2937";
    ctx.fillRect(0, cy - 6, w, 12);
    ctx.fillRect(cx - 6, 0, 12, h);
    // Zones
    const zones = [
      { x: -38, z: -45, rw: 44, rd: 36, c: "rgba(59,130,246,0.28)", t: "SOLAR FARM" },
      { x: 42, z: -40, rw: 38, rd: 34, c: "rgba(249,115,22,0.28)", t: "SUBSTATION" },
      { x: -40, z: 35, rw: 30, rd: 20, c: "rgba(148,163,184,0.3)", t: "WAREHOUSE" },
      { x: 47, z: 43, rw: 42, rd: 38, c: "rgba(34,197,94,0.24)", t: "SAR FOREST" }
    ];
    ctx.font = "bold 9px monospace";
    ctx.textAlign = "center";
    zones.forEach((z) => {
      ctx.fillStyle = z.c;
      ctx.fillRect(cx + (z.x - z.rw / 2) * sc, cy + (z.z - z.rd / 2) * sc, z.rw * sc, z.rd * sc);
      ctx.fillStyle = "#e2e8f0";
      ctx.fillText(z.t, cx + z.x * sc, cy + z.z * sc);
    });
    // Route
    if (state.waypoints.length > 0) {
      ctx.strokeStyle = "#38bdf8";
      ctx.lineWidth = 2;
      ctx.beginPath();
      state.waypoints.forEach((wp, i) => {
        const px = cx + wp.x * sc, py = cy + wp.z * sc;
        if (i === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
      });
      ctx.stroke();
      state.waypoints.forEach((wp, i) => {
        const px = cx + wp.x * sc, py = cy + wp.z * sc;
        ctx.fillStyle = "#38bdf8";
        ctx.beginPath(); ctx.arc(px, py, 5, 0, Math.PI * 2); ctx.fill();
        ctx.fillStyle = "#fff";
        ctx.fillText(String(i + 1), px, py - 8);
      });
    }
    // PinPoints
    state.pins.forEach((p) => {
      ctx.fillStyle = "#f97316";
      ctx.beginPath(); ctx.arc(cx + p.x * sc, cy + p.z * sc, 4, 0, Math.PI * 2); ctx.fill();
    });
    // Drone
    ctx.fillStyle = "#22c55e";
    ctx.beginPath(); ctx.arc(cx + state.pos.x * sc, cy + state.pos.z * sc, 6, 0, Math.PI * 2); ctx.fill();
    $("map-wp-count").textContent = `${state.waypoints.length} waypoints plotted.`;
  }

  // Bind new enterprise buttons
  $("btn-pin").addEventListener("click", dropPinPoint);
  $("btn-spotlight").addEventListener("click", toggleSpotlight);
  $("btn-lidar").addEventListener("click", toggleLidar);
  $("btn-poi").addEventListener("click", togglePoiOrbit);
  $("btn-map-open").addEventListener("click", () => toggleModal("map", true));
  $("btn-map-close").addEventListener("click", () => toggleModal("map", false));
  $("btn-log-open").addEventListener("click", () => toggleModal("log", true));
  $("btn-log-close").addEventListener("click", () => toggleModal("log", false));
  $("btn-log-done").addEventListener("click", () => toggleModal("log", false));
  $("btn-check-open").addEventListener("click", () => toggleModal("check", true));
  $("btn-check-close").addEventListener("click", () => toggleModal("check", false));
  $("btn-chal-open").addEventListener("click", () => toggleModal("chal", true));
  $("btn-chal-close").addEventListener("click", () => toggleModal("chal", false));
  $("btn-chal-cancel").addEventListener("click", () => toggleModal("chal", false));
  $("btn-ch-stop").addEventListener("click", () => {
    state.activeChallenge = null;
    state.activeMission = null;
    clearMissionGates();
    $("challenge-hud").classList.add("hidden");
  });

  // ---------------------------------------------------------------------------
  // Pilot Training Academy: 4-Tier Beginner -> Pro Missions + 3D Sky Gates
  // ---------------------------------------------------------------------------
  function clearMissionGates() {
    while (gateGroup.children.length) gateGroup.remove(gateGroup.children[0]);
  }

  function spawnMissionGates(mission) {
    clearMissionGates();
    if (!mission || !mission.objectives) return;
    mission.objectives.forEach((obj) => {
      if (obj.type === "visit") {
        const ring = new THREE.Mesh(
          new THREE.TorusGeometry(4.2, 0.24, 10, 28),
          new THREE.MeshBasicMaterial({ color: 0x38bdf8, transparent: true, opacity: 0.85 })
        );
        ring.position.set(obj.x, obj.y || 10, obj.z);
        ring.userData.objId = obj.id;
        gateGroup.add(ring);
      } else if (obj.type === "land") {
        const ring = new THREE.Mesh(
          new THREE.RingGeometry(obj.radius - 0.3, obj.radius, 32),
          new THREE.MeshBasicMaterial({ color: 0x22c55e, side: THREE.DoubleSide, transparent: true, opacity: 0.82 })
        );
        ring.rotation.x = -Math.PI / 2;
        ring.position.set(obj.x || 0, 0.26, obj.z || 0);
        gateGroup.add(ring);
      }
    });
  }

  function startAcademyMission(missionId) {
    if (!ACAD) return;
    const m = ACAD.MISSIONS.find((x) => x.id === missionId);
    if (!m) return;
    state.activeChallenge = null;
    state.activeMission = m;
    state.missionTimeLeft = m.timeLimit;
    state.missionObjDone = {};
    state.missionHoverSec = 0;
    state.missionPhotoStart = state.photos.length;
    state.missionRthUsed = false;
    state.missionWarnCount = 0;

    if (m.drone && window.DRONE_SPECS[m.drone] && state.droneId !== m.drone) {
      loadDrone(m.drone);
    }
    applyTimeOfDay(m.timeOfDay || "day");
    applyWeather(m.weather || "clear");
    state.windSpeed = typeof m.wind === "number" ? m.wind : 2.0;
    $("wind-slider").value = String(state.windSpeed);
    $("wind-slider-val").textContent = state.windSpeed.toFixed(1) + " m/s";
    state.flightMode = m.flightMode || "normal";
    resetDrone(m.scenario || "helipad");
    if (m.id === "l11_night_sar" && spotlight) {
      spotlight.setOn(true);
      $("btn-spotlight").classList.add("active");
    }
    spawnMissionGates(m);
    toggleModal("acad", false);
    $("challenge-hud").classList.remove("hidden");
    updateAcademyHud();
    if (sfx) sfx.speak(`Starting ${m.code}, ${m.title}`);
    showBanner(`${m.code}: ${m.title.toUpperCase()} — ${m.desc}`, "info", 5.0);
  }

  function updateAcademyHud() {
    const m = state.activeMission;
    if (!m) return;
    const s = Math.ceil(state.missionTimeLeft);
    $("ch-title").textContent = `${m.code} · ${m.title.toUpperCase()}`;
    $("ch-timer").textContent = `${String(Math.floor(s / 60)).padStart(2, "0")}:${String(s % 60).padStart(2, "0")}`;
    $("ch-list").innerHTML = m.objectives.map((o) => {
      const done = !!state.missionObjDone[o.id];
      let extra = "";
      if (!done && o.type === "hover") extra = ` (${state.missionHoverSec.toFixed(1)}/${o.targetSec}s)`;
      return `<div class="${done ? "done" : ""}">${done ? "☑" : "☐"} ${o.label}${extra}</div>`;
    }).join("");
  }

  function updateActiveMission(dt) {
    const m = state.activeMission;
    if (!m) return;
    state.missionTimeLeft = Math.max(0, state.missionTimeLeft - dt);
    if (state.missionTimeLeft <= 0) {
      if (sfx) sfx.lowBatt();
      showBanner(`TIME UP — RETRY ${m.code} IN ACADEMY (N)`, "danger", 4.5);
      state.activeMission = null;
      clearMissionGates();
      $("challenge-hud").classList.add("hidden");
      return;
    }

    const agl = Math.max(0, state.pos.y - groundClearance());
    const distHome = Math.hypot(state.pos.x, state.pos.z);
    let newlyDone = false;

    m.objectives.forEach((o) => {
      if (state.missionObjDone[o.id]) return;
      let hit = false;
      if (o.type === "takeoff") hit = agl >= 3.0;
      else if (o.type === "hover") {
        const d = Math.hypot(state.pos.x - (o.x || 0), state.pos.z - (o.z || 0));
        if (d <= o.radius && agl >= o.minAlt && agl <= o.maxAlt && state.flightState !== "grounded") {
          state.missionHoverSec += dt;
          if (state.missionHoverSec >= o.targetSec) hit = true;
        }
      }
      else if (o.type === "visit") {
        const d3 = Math.hypot(state.pos.x - o.x, state.pos.y - (o.y || 10), state.pos.z - o.z);
        if (d3 <= o.radius) hit = true;
      }
      else if (o.type === "gimbal") hit = state.gimbalPitch <= o.maxPitch;
      else if (o.type === "photo_count") hit = (state.photos.length - state.missionPhotoStart) >= o.count;
      else if (o.type === "dist_min") hit = distHome >= o.minDist;
      else if (o.type === "trigger_rth") hit = state.missionRthUsed;
      else if (o.type === "wp_count") hit = state.waypoints.length >= o.count;
      else if (o.type === "use_poi") hit = state.poiActive;
      else if (o.type === "use_thermal") hit = (state.camMode === "thermal" || state.camMode === "split");
      else if (o.type === "use_lrf") hit = state.lrfOn && state.spec.hasLrf;
      else if (o.type === "use_tf") hit = state.terrainFollow;
      else if (o.type === "use_spotlight") hit = !!(spotlight && spotlight.isOn());
      else if (o.type === "lidar_pts") hit = !!(lidar && lidar.getPointCount() >= o.count);
      else if (o.type === "pin_near") {
        hit = state.pins.some((p) => Math.hypot(p.x - o.x, p.z - o.z) <= o.radius);
      }
      else if (o.type === "land") {
        if (state.flightState === "grounded" && Math.hypot(state.pos.x - (o.x || 0), state.pos.z - (o.z || 0)) <= o.radius) {
          // Ensure prerequisite objectives are checked before counting landing complete
          const prereqDone = m.objectives.filter((x) => x.id !== o.id).every((x) => state.missionObjDone[x.id]);
          if (prereqDone) hit = true;
        }
      }
      if (hit) {
        state.missionObjDone[o.id] = true;
        newlyDone = true;
        gateGroup.children.forEach((g) => {
          if (g.userData.objId === o.id) g.material.color.setHex(0x22c55e);
        });
      }
    });

    if (newlyDone && sfx) sfx.click();
    updateAcademyHud();

    // Rotate gate rings subtly
    gateGroup.children.forEach((g) => {
      if (g.userData.objId) g.rotation.y += dt * 0.6;
    });

    const allDone = m.objectives.every((o) => state.missionObjDone[o.id]);
    if (allDone) {
      const timeFrac = state.missionTimeLeft / m.timeLimit;
      const stars = timeFrac > 0.45 && state.batteryPct > 65 ? 3 : (timeFrac > 0.2 ? 2 : 1);
      const score = Math.round(state.missionTimeLeft * 6 + state.batteryPct * 12 + stars * 250);
      if (ACAD) ACAD.recordResult(m.id, stars, score);
      if (sfx) { sfx.success(); sfx.speak(`Mission complete. ${stars} stars earned.`); }
      showBanner(`${m.code} PASSED! ${"★".repeat(stars)}${"☆".repeat(3 - stars)} · SCORE ${score} · OPEN ACADEMY (N)`, "info", 5.5);
      state.activeMission = null;
      clearMissionGates();
      $("challenge-hud").classList.add("hidden");
    }
  }

  function renderAcademyModal() {
    if (!ACAD) return;
    const sum = ACAD.getReadinessSummary();
    $("acad-progress-line").textContent =
      `${I18N ? I18N.t("acadReadiness") : "Real-world progression"} · ${sum.passed}/${sum.total} · ${sum.stars}/${sum.maxStars} ★ · ${sum.pct}%`;
    document.querySelectorAll("[data-acad-tab]").forEach((b) => {
      b.classList.toggle("active", b.dataset.acadTab === state.acadTab);
    });
    const isReal = state.acadTab === "real";
    $("acad-missions-grid").classList.toggle("hidden", isReal);
    $("acad-real-guide").classList.toggle("hidden", !isReal);
    if (isReal) return;

    const list = ACAD.MISSIONS.filter((m) => m.tier === state.acadTab);
    $("acad-missions-grid").innerHTML = list.map((m) => {
      const p = sum.progress[m.id];
      const stars = p ? p.stars : 0;
      const starStr = "★".repeat(stars) + "☆".repeat(3 - stars);
      return `<div class="acad-card ${p && p.passed ? "passed" : ""}">
        <div>
          <div class="acad-top"><span class="acad-code">${m.code} · ${m.timeLimit}s</span><span class="acad-stars">${starStr}</span></div>
          <div class="acad-title">${m.title}</div>
          <div class="acad-desc">${m.desc}</div>
        </div>
        <div>
          <div class="acad-skill">🎯 ${m.realSkill}</div>
          <button class="start-btn" style="width:100%;margin-top:6px;padding:7px 10px;" data-start-mission="${m.id}">${p && p.passed ? (I18N ? I18N.t("acadReplay") : "REPLAY") : (I18N ? I18N.t("acadStart") : "START")} ${m.code}</button>
        </div>
      </div>`;
    }).join("");

    document.querySelectorAll("[data-start-mission]").forEach((btn) => {
      btn.addEventListener("click", () => startAcademyMission(btn.dataset.startMission));
    });
  }

  $("btn-acad-open").addEventListener("click", () => toggleModal("acad", true));
  $("btn-acad-close").addEventListener("click", () => toggleModal("acad", false));
  $("btn-acad-close2").addEventListener("click", () => toggleModal("acad", false));
  document.querySelectorAll("[data-acad-tab]").forEach((b) => {
    b.addEventListener("click", () => {
      state.acadTab = b.dataset.acadTab;
      renderAcademyModal();
    });
  });
  $("btn-acad-export-kml").addEventListener("click", () => {
    if (EF && EF.exportKmlLog(state.flightLog, state.spec.name, state.pins)) {
      showBanner("PRACTICE .KML EXPORTED FOR GOOGLE EARTH", "info", 2.2);
    } else {
      showBanner("FLY A MISSION FIRST TO RECORD TRACK", "warn", 2.2);
    }
  });
  $("btn-acad-open-check").addEventListener("click", () => toggleModal("check", true));

  $("iso-slider").addEventListener("input", (e) => {
    state.isoTemp = parseInt(e.target.value, 10);
    $("iso-val").textContent = state.isoTemp + "°";
  });
  $("emis-slider").addEventListener("input", (e) => {
    state.emissivity = parseFloat(e.target.value);
    $("emis-val").textContent = state.emissivity.toFixed(2);
  });
  $("chk-auto-rth").addEventListener("change", (e) => {
    state.autoRthEnabled = !!e.target.checked;
  });
  $("grid-crosshatch").addEventListener("change", (e) => {
    state.crosshatch = !!e.target.checked;
  });

  $("map-alt-slider").addEventListener("input", (e) => {
    state.mapAlt = parseInt(e.target.value, 10);
    $("map-alt-val").textContent = state.mapAlt + " m";
  });
  $("mission-map-canvas").addEventListener("click", (e) => {
    const cv = $("mission-map-canvas");
    const r = cv.getBoundingClientRect();
    const wx = ((e.clientX - r.left) * (cv.width / r.width) - cv.width / 2) / 2.6;
    const wz = ((e.clientY - r.top) * (cv.height / r.height) - cv.height / 2) / 2.6;
    const wp = new THREE.Vector3(wx, state.mapAlt, wz);
    state.isSurveyMission = false;
    state.waypoints.push(wp);
    world.addWaypointMarker(wp, false);
    world.updateRouteLine(state.waypoints);
    drawMissionMap();
    syncUI();
  });
  $("mission-map-canvas").addEventListener("contextmenu", (e) => {
    e.preventDefault();
    state.waypoints.pop();
    world.updateRouteLine(state.waypoints);
    drawMissionMap();
    syncUI();
  });
  $("btn-map-clear").addEventListener("click", () => {
    world.clearWaypointMarkers();
    state.waypoints = [];
    drawMissionMap();
    syncUI();
  });
  $("btn-map-undo").addEventListener("click", () => {
    state.waypoints.pop();
    world.updateRouteLine(state.waypoints);
    drawMissionMap();
    syncUI();
  });
  $("btn-map-lidar-clr").addEventListener("click", () => {
    if (lidar) lidar.clear();
    showBanner("LIDAR POINT CLOUD CLEARED", "info", 1.5);
  });
  $("btn-map-fly").addEventListener("click", () => {
    toggleModal("map", false);
    if (state.waypoints.length > 0) toggleMission();
  });

  $("btn-exp-csv").addEventListener("click", () => {
    if (EF && EF.exportCsvLog(state.flightLog, state.spec.id)) showBanner("CSV FLIGHT LOG EXPORTED", "info", 2.0);
    else showBanner("FLY FIRST TO RECORD TELEMETRY", "warn", 2.0);
  });
  $("btn-exp-kml").addEventListener("click", () => {
    if (EF && EF.exportKmlLog(state.flightLog, state.spec.name, state.pins)) showBanner("KML EXPORTED (GOOGLE EARTH)", "info", 2.2);
    else showBanner("FLY FIRST TO RECORD TELEMETRY", "warn", 2.0);
  });
  $("btn-exp-report").addEventListener("click", () => {
    if (EF) {
      EF.exportInspectionReport({
        droneName: state.spec.name,
        samples: state.flightLog,
        pins: state.pins,
        photos: state.photos
      });
      showBanner("INSPECTION REPORT EXPORTED (HTML/PDF)", "info", 2.4);
    }
  });
  $("btn-clear-pins").addEventListener("click", () => {
    while (pinGroup.children.length) pinGroup.remove(pinGroup.children[0]);
    state.pins = [];
    $("btn-pin").textContent = "B · +PIN (0)";
    showBanner("AR PINPOINTS CLEARED", "info", 1.4);
  });
  $("btn-start-replay").addEventListener("click", () => {
    if (state.flightLog.length < 3) {
      showBanner("FLY FIRST TO RECORD A FLIGHT", "warn", 2.0);
      return;
    }
    toggleModal("log", false);
    state.replayActive = true;
    state.replayPlaying = true;
    state.replayIdx = 0;
    $("rep-scrubber").max = String(state.flightLog.length - 1);
    $("replay-bar").classList.remove("hidden");
  });
  $("btn-rep-play").addEventListener("click", () => {
    state.replayPlaying = !state.replayPlaying;
    $("btn-rep-play").textContent = state.replayPlaying ? "⏸" : "▶";
  });
  $("rep-scrubber").addEventListener("input", (e) => {
    state.replayIdx = parseInt(e.target.value, 10) || 0;
    state.replayPlaying = false;
    $("btn-rep-play").textContent = "▶";
  });
  $("btn-rep-close").addEventListener("click", () => {
    state.replayActive = false;
    state.replayPlaying = false;
    $("replay-bar").classList.add("hidden");
  });

  $("btn-pf-takeoff").addEventListener("click", () => {
    toggleModal("check", false);
    if (state.flightState === "grounded") triggerTakeoffLand();
  });

  document.querySelectorAll(".chal-btn").forEach((b) => b.addEventListener("click", () => {
    if (!EF || !EF.CHALLENGES[b.dataset.chal]) return;
    const ch = EF.CHALLENGES[b.dataset.chal];
    state.activeChallenge = ch;
    state.challengeTimeLeft = ch.timeLimit;
    state.challengeHits = {};
    applyTimeOfDay(ch.timeOfDay || "day");
    applyWeather(ch.weather || "clear");
    if (typeof ch.wind === "number") {
      state.windSpeed = ch.wind;
      $("wind-slider").value = String(ch.wind);
      $("wind-slider-val").textContent = ch.wind.toFixed(1) + " m/s";
    }
    if (ch.spotlight && spotlight) { spotlight.setOn(true); $("btn-spotlight").classList.add("active"); }
    resetDrone(ch.scenario);
    toggleModal("chal", false);
    $("challenge-hud").classList.remove("hidden");
    updateChallengeHud();
    showBanner(`DRILL: ${ch.title.toUpperCase()} — ${ch.desc}`, "info", 4.5);
  }));
  document.querySelectorAll("#scenario-selector .seg-btn").forEach((b) => b.addEventListener("click", () => {
    document.querySelectorAll("#scenario-selector .seg-btn").forEach((x) => x.classList.remove("active"));
    b.classList.add("active");
    resetDrone(b.dataset.scenario);
  }));
  document.querySelectorAll("#palette-selector .seg-btn").forEach((b) => b.addEventListener("click", () => {
    state.palette = b.dataset.palette;
    syncUI();
  }));
  $("wind-slider").addEventListener("input", (e) => {
    state.windSpeed = parseFloat(e.target.value);
    $("wind-slider-val").textContent = state.windSpeed.toFixed(1) + " m/s";
  });

  // Custom GLB import
  $("glb-input").addEventListener("change", (e) => {
    if (e.target.files && e.target.files[0]) handleGlbFile(e.target.files[0]);
  });
  $("btn-glb-reset").addEventListener("click", () => {
    if (state.model.customMesh) {
      state.model.tiltGroup.remove(state.model.customMesh);
      state.model.customMesh = null;
    }
    state.model.bodyContainer.visible = true;
    state.customGlbName = "";
    $("glb-status").textContent = "Built-in model";
    showBanner("RESTORED BUILT-IN 3D MODEL", "info", 1.8);
  });

  // Survey planner bindings
  document.querySelectorAll("#survey-zone-selector .seg-btn").forEach((b) => b.addEventListener("click", () => {
    document.querySelectorAll("#survey-zone-selector .seg-btn").forEach((x) => x.classList.remove("active"));
    b.classList.add("active");
    state.surveyZone = b.dataset.zone;
  }));
  $("grid-alt-slider").addEventListener("input", (e) => {
    state.surveyAlt = parseInt(e.target.value, 10);
    $("grid-alt-val").textContent = state.surveyAlt + " m";
  });
  $("grid-spacing-slider").addEventListener("input", (e) => {
    state.surveySpacing = parseInt(e.target.value, 10);
    $("grid-spacing-val").textContent = state.surveySpacing + " m";
  });
  $("btn-grid-gen").addEventListener("click", generateSurvey);
  $("btn-grid-clear").addEventListener("click", () => {
    world.clearWaypointMarkers();
    state.waypoints = [];
    state.isSurveyMission = false;
    $("grid-summary").textContent = "Survey path cleared.";
    syncUI();
  });
  $("btn-grid-fly").addEventListener("click", () => {
    if (!state.isSurveyMission || state.waypoints.length === 0) generateSurvey();
    toggleModal("grid", false);
    toggleMission();
  });

  // RC Calibration bindings
  document.querySelectorAll("#rc-mode-selector .seg-btn").forEach((b) => b.addEventListener("click", () => {
    state.rc.mode = Number(b.dataset.rcmode);
    syncRcModal();
  }));
  $("rc-dz-slider").addEventListener("input", (e) => {
    state.rc.deadzone = parseFloat(e.target.value);
    $("rc-dz-val").textContent = state.rc.deadzone.toFixed(2);
  });
  if ($("btn-rc-preset-xbox")) {
    $("btn-rc-preset-xbox").addEventListener("click", () => {
      state.rc.mode = 2;
      state.rc.axes = { yaw: 0, thr: 1, roll: 2, pitch: 3 };
      state.rc.inv = { yaw: false, thr: true, roll: false, pitch: true };
      saveRcConfig();
      syncRcModal();
      showBanner("PRESET: XBOX / STANDARD (Ax0–3)", "info", 2.0);
    });
  }
  // Live-apply every axis dropdown & invert checkbox immediately on change
  function applyRcControlsLive() {
    state.rc.axes.yaw = parseInt($("rc-ax-yaw").value, 10);
    state.rc.axes.thr = parseInt($("rc-ax-thr").value, 10);
    state.rc.axes.roll = parseInt($("rc-ax-roll").value, 10);
    state.rc.axes.pitch = parseInt($("rc-ax-pitch").value, 10);
    state.rc.inv.yaw = $("rc-inv-yaw").checked;
    state.rc.inv.thr = $("rc-inv-thr").checked;
    state.rc.inv.roll = $("rc-inv-roll").checked;
    state.rc.inv.pitch = $("rc-inv-pitch").checked;
    saveRcConfig();
  }
  ["rc-ax-yaw","rc-ax-thr","rc-ax-roll","rc-ax-pitch","rc-inv-yaw","rc-inv-thr","rc-inv-roll","rc-inv-pitch"].forEach((id) => {
    if ($(id)) $(id).addEventListener("change", applyRcControlsLive);
  });

  if ($("btn-rc-inv-pitch")) {
    $("btn-rc-inv-pitch").addEventListener("click", () => {
      state.rc.inv.pitch = !state.rc.inv.pitch;
      saveRcConfig();
      syncRcModal();
      showBanner(`PITCH (↑/↓) ${state.rc.inv.pitch ? "INVERSÉ" : "NORMAL"}`, "info", 1.8);
    });
  }
  if ($("btn-rc-inv-roll")) {
    $("btn-rc-inv-roll").addEventListener("click", () => {
      state.rc.inv.roll = !state.rc.inv.roll;
      saveRcConfig();
      syncRcModal();
      showBanner(`ROLL (←/→) ${state.rc.inv.roll ? "INVERSÉ" : "NORMAL"}`, "info", 1.8);
    });
  }
  if ($("btn-rc-swap-r")) {
    $("btn-rc-swap-r").addEventListener("click", () => {
      const tmpA = state.rc.axes.roll;
      state.rc.axes.roll = state.rc.axes.pitch;
      state.rc.axes.pitch = tmpA;
      const tmpI = state.rc.inv.roll;
      state.rc.inv.roll = state.rc.inv.pitch;
      state.rc.inv.pitch = tmpI;
      saveRcConfig();
      syncRcModal();
      showBanner(`STICK DROIT ÉCHANGÉ (R=Ax${state.rc.axes.roll}, P=Ax${state.rc.axes.pitch})`, "info", 2.0);
    });
  }

  // 2-step Right Stick Auto-Detection Wizard (fixes ANY swapped or inverted stick!)
  let wizStep = 0; // 0=idle, 1=push RIGHT, 2=wait release, 3=push UP
  function stepRightStickWizard(gp) {
    if (wizStep === 0 || !gp || !gp.axes) return;
    const statusEl = $("rc-wizard-status");
    const trim = state.rc.trim || {};
    const keys = [0, 1, 2, 3, 4, 5].filter((k) => k < gp.axes.length);
    let bestIdx = -1, bestVal = 0;
    for (const k of keys) {
      const v = gp.axes[k] - (trim[k] || 0);
      if (Math.abs(v) > Math.abs(bestVal)) { bestVal = v; bestIdx = k; }
    }
    if (wizStep === 1 && Math.abs(bestVal) > 0.65) {
      state.rc.axes.roll = bestIdx;
      state.rc.inv.roll = bestVal < 0;
      wizStep = 2;
      if (statusEl) statusEl.textContent = `✓ Droite détectée: Ax${bestIdx} (inv=${state.rc.inv.roll}) — relâchez le stick…`;
      if (sfx) sfx.click();
    } else if (wizStep === 2 && Math.abs(bestVal) < 0.25) {
      wizStep = 3;
      if (statusEl) statusEl.textContent = "Étape 2/2 : Poussez le stick DROIT tout en HAUT (avant) ↑";
    } else if (wizStep === 3 && Math.abs(bestVal) > 0.65 && bestIdx !== state.rc.axes.roll) {
      state.rc.axes.pitch = bestIdx;
      state.rc.inv.pitch = bestVal < 0;
      wizStep = 0;
      saveRcConfig();
      syncRcModal();
      if (statusEl) {
        statusEl.textContent = `✅ Calibré ! ROLL=Ax${state.rc.axes.roll} (inv=${state.rc.inv.roll}) · PITCH=Ax${state.rc.axes.pitch} (inv=${state.rc.inv.pitch})`;
      }
      if (sfx) sfx.success();
      showBanner("STICK DROIT CALIBRÉ AUTOMATIQUEMENT !", "info", 3.0);
    }
  }
  if ($("btn-rc-wizard")) {
    $("btn-rc-wizard").addEventListener("click", () => {
      wizStep = 1;
      const statusEl = $("rc-wizard-status");
      if (statusEl) statusEl.textContent = "Étape 1/2 : Poussez le stick DROIT tout à DROITE →";
    });
  }

  if ($("btn-rc-preset-0810")) {
    $("btn-rc-preset-0810").addEventListener("click", () => {
      state.rc.mode = 2;
      state.rc.axes = { yaw: 0, thr: 1, roll: 5, pitch: 2 };
      state.rc.inv = { yaw: false, thr: true, roll: false, pitch: true };
      saveRcConfig();
      syncRcModal();
      showBanner("PRESET: USB 0810 (ROLL=Ax5, PITCH=Ax2 INV)", "info", 2.4);
    });
  }
  $("btn-rc-trim").addEventListener("click", () => {
    const gps = navigator.getGamepads ? navigator.getGamepads() : [];
    const gp = Array.from(gps).find((g) => g && g.connected);
    if (!gp) {
      showBanner("CONNECT USB CONTROLLER FIRST", "warn", 2.2);
      return;
    }
    state.rc.trim = {
      yaw: gp.axes[state.rc.axes.yaw] || 0,
      thr: gp.axes[state.rc.axes.thr] || 0,
      roll: gp.axes[state.rc.axes.roll] || 0,
      pitch: gp.axes[state.rc.axes.pitch] || 0
    };
    saveRcConfig();
    if (sfx) sfx.click();
    showBanner("AUTO-TRIM SAVED — STICKS ZEROED", "info", 2.0);
  });

  $("btn-rc-hid").addEventListener("click", async () => {
    const st = $("rc-hid-status");
    if (!navigator.hid || !navigator.hid.requestDevice) {
      if (st) st.textContent = "WebHID unavailable (use Chrome/Edge HTTPS or Gamepad USB)";
      showBanner("USE GAMEPAD USB (OR vJoy / DJI BRIDGE ON PC)", "warn", 3.2);
      return;
    }
    try {
      const devices = await navigator.hid.requestDevice({ filters: [{ vendorId: 0x2ca3 }] });
      if (devices && devices.length > 0) {
        const d = devices[0];
        if (st) st.textContent = "HID Paired: " + (d.productName || "DJI USB Device");
        showBanner("DJI USB HID PAIRED: " + (d.productName || "2CA3"), "info", 3.2);
      }
    } catch (_) {
      if (st) st.textContent = "Pairing cancelled or requires USB-Gamepad bridge";
    }
  });

  $("btn-rc-save").addEventListener("click", () => {
    state.rc.axes.yaw = parseInt($("rc-ax-yaw").value, 10);
    state.rc.axes.thr = parseInt($("rc-ax-thr").value, 10);
    state.rc.axes.roll = parseInt($("rc-ax-roll").value, 10);
    state.rc.axes.pitch = parseInt($("rc-ax-pitch").value, 10);
    state.rc.inv.yaw = $("rc-inv-yaw").checked;
    state.rc.inv.thr = $("rc-inv-thr").checked;
    state.rc.inv.roll = $("rc-inv-roll").checked;
    state.rc.inv.pitch = $("rc-inv-pitch").checked;
    saveRcConfig();
    toggleModal("rc", false);
    showBanner("RC CALIBRATION SAVED", "info", 2.0);
  });

  // Initialize Interactive DJI RC Hardware Controller
  const djiRc = window.createDjiRcController
    ? window.createDjiRcController({
        onModeSelect: (mode) => {
          if (MODES.includes(mode)) {
            state.flightMode = mode;
            showBanner(
              mode === "atti" ? "ATTI MODE — GPS OFF (WIND DRIFT ACTIVE)" : mode.toUpperCase() + " MODE",
              mode === "atti" ? "danger" : "info",
              2.0
            );
            syncUI();
          }
        },
        onRth: triggerRTH,
        onPause: () => {
          if (state.flightState === "rth" || state.flightState === "mission") {
            state.flightState = "flying";
            showBanner("FLIGHT PAUSED — HOVERING", "info", 1.8);
          } else {
            state.vel.set(0, 0, 0);
            showBanner("BRAKE / HOVER HOLD", "info", 1.4);
          }
          syncUI();
        },
        onPhoto: takeSnapshot,
        onRecord: toggleRecording,
        onGimbalDelta: (delta) => {
          state.gimbalPitch = Math.max(-90, Math.min(30, state.gimbalPitch + delta));
        },
        onGimbalCenter: () => {
          state.gimbalPitch = 0;
          showBanner("GIMBAL CENTERED (0°)", "info", 1.2);
        },
        onZoomDelta: (factor) => {
          state.zoom = Math.max(1.0, Math.min(state.spec.maxZoom, state.zoom * factor));
          if (factor > 1 && state.camMode === "wide") state.camMode = "zoom";
          syncUI();
        },
        onCamCycle: () => {
          const cams = state.spec.hasThermal ? ["wide", "zoom", "thermal", "split"] : ["wide", "zoom"];
          const next = cams[(cams.indexOf(state.camMode) + 1) % cams.length];
          setCamMode(next);
        },
        onSetCam: (target) => {
          if (target === "toggle-ir") {
            if (!state.spec.hasThermal) {
              setCamMode("thermal"); // triggers helpful warning
              return;
            }
            const next = state.camMode === "thermal" ? "split" : (state.camMode === "split" ? "wide" : "thermal");
            setCamMode(next);
          } else {
            setCamMode(target);
          }
        },
        onAddWaypoint: addWaypoint,
        onOpenSurvey: () => toggleModal("grid", true),
        onToggleCameraView: toggleViewMode,
        onPaletteCycle: cyclePalette,
        onLrfToggle: toggleLrf,
        onTakeoff: triggerTakeoffLand,
        onViewModeChange: (v) => {
          const sideBtn = $("btn-rc-view-side");
          if (sideBtn) sideBtn.textContent = "RC: " + v.toUpperCase();
          requestAnimationFrame(resize);
          setTimeout(resize, 60);
        }
      })
    : null;

  if ($("btn-dji-rc")) {
    $("btn-dji-rc").addEventListener("click", () => { if (djiRc) djiRc.cycleView(); });
  }
  if ($("btn-rc-view-side")) {
    $("btn-rc-view-side").addEventListener("click", () => { if (djiRc) djiRc.cycleView(); });
  }

  // Language switcher bindings (EN / FR / AR)
  document.querySelectorAll("[data-lang-btn]").forEach((b) => {
    b.addEventListener("click", () => {
      if (I18N) I18N.applyDom(b.dataset.langBtn);
    });
  });
  window.addEventListener("ent_lang_changed", () => {
    syncUI();
    if (state.acadOpen) renderAcademyModal();
  });

  // Boot & Main Loop
  if (I18N) I18N.applyDom(I18N.getLang());
  renderGlbHistory();
  applyTimeOfDay("day");
  applyQuality("med");
  loadDrone("mavic3t");
  resize();

  let lastTime = performance.now();
  function animate(now) {
    requestAnimationFrame(animate);
    const dt = Math.min(0.05, (now - lastTime) / 1000);
    lastTime = now;
    wheelAccumDt = dt;
    stepPhysics(dt);
    if (world.updateVisuals) world.updateVisuals(dt, state.elapsed, state.windLive, state.windDir);
    updateCameras();
    renderFrame();
    updateHUD(dt);
  }
  requestAnimationFrame(animate);
})();

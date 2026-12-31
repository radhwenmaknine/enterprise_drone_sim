(function () {
  "use strict";

  // Simulated GPS origin (industrial inspection campus)
  const GPS_ORIGIN = { lat: 48.856613, lon: 2.352222 };
  const METERS_PER_DEG_LAT = 111320;
  const METERS_PER_DEG_LON = 111320 * Math.cos((GPS_ORIGIN.lat * Math.PI) / 180);

  function worldToLatLon(x, z) {
    return {
      lat: GPS_ORIGIN.lat - z / METERS_PER_DEG_LAT,
      lon: GPS_ORIGIN.lon + x / METERS_PER_DEG_LON
    };
  }

  // Preset automated grid / mapping survey zones
  const SURVEY_ZONES = {
    solar: { name: "Solar Farm Grid", cx: -38, cz: -45, width: 42, depth: 34, alt: 20, spacing: 10 },
    substation: { name: "Substation Grid", cx: 42, cz: -40, width: 34, depth: 30, alt: 24, spacing: 10 },
    warehouse: { name: "Warehouse Roof", cx: -40, cz: 35, width: 30, depth: 20, alt: 26, spacing: 9 },
    sar: { name: "SAR Search Grid", cx: 47, cz: 43, width: 38, depth: 34, alt: 28, spacing: 11 }
  };

  function generateGridWaypoints(zoneKey, altOverride, spacingOverride, crosshatch) {
    const z = SURVEY_ZONES[zoneKey];
    if (!z) return [];
    const alt = altOverride || z.alt;
    const spacing = Math.max(5, spacingOverride || z.spacing);
    const halfW = z.width / 2;
    const halfD = z.depth / 2;
    const rows = Math.max(2, Math.round(z.depth / spacing) + 1);
    const pts = [];

    for (let r = 0; r < rows; r++) {
      const f = rows === 1 ? 0.5 : r / (rows - 1);
      const pz = z.cz - halfD + f * z.depth;
      const x1 = z.cx - halfW;
      const x2 = z.cx + halfW;
      if (r % 2 === 0) {
        pts.push(new THREE.Vector3(x1, alt, pz));
        pts.push(new THREE.Vector3(x2, alt, pz));
      } else {
        pts.push(new THREE.Vector3(x2, alt, pz));
        pts.push(new THREE.Vector3(x1, alt, pz));
      }
    }
    if (crosshatch) {
      const cols = Math.max(2, Math.round(z.width / spacing) + 1);
      for (let c = 0; c < cols; c++) {
        const f = cols === 1 ? 0.5 : c / (cols - 1);
        const px = z.cx - halfW + f * z.width;
        const z1 = z.cz - halfD;
        const z2 = z.cz + halfD;
        if (c % 2 === 0) {
          pts.push(new THREE.Vector3(px, alt, z1));
          pts.push(new THREE.Vector3(px, alt, z2));
        } else {
          pts.push(new THREE.Vector3(px, alt, z2));
          pts.push(new THREE.Vector3(px, alt, z1));
        }
      }
    }
    return pts;
  }

  function thermalColorRGB(t, palette) {
    t = Math.max(0, Math.min(1, t));
    if (palette === "whitehot") {
      const v = Math.round(t * 255);
      return (v << 16) | (v << 8) | v;
    }
    if (palette === "blackhot") {
      const v = Math.round((1 - t) * 255);
      return (v << 16) | (v << 8) | v;
    }
    const stops = [
      [0.00, [5, 2, 22]],
      [0.20, [76, 11, 122]],
      [0.42, [184, 41, 95]],
      [0.66, [243, 119, 26]],
      [0.86, [253, 231, 37]],
      [1.00, [255, 255, 255]]
    ];
    for (let i = 0; i < stops.length - 1; i++) {
      const [p0, c0] = stops[i];
      const [p1, c1] = stops[i + 1];
      if (t >= p0 && t <= p1) {
        const f = (t - p0) / (p1 - p0);
        const r = Math.round(c0[0] + (c1[0] - c0[0]) * f);
        const g = Math.round(c0[1] + (c1[1] - c0[1]) * f);
        const b = Math.round(c0[2] + (c1[2] - c0[2]) * f);
        return (r << 16) | (g << 8) | b;
      }
    }
    return 0xffffff;
  }

  // Deterministic pseudo-random helper for crisp procedural textures
  function hash(i, seed) {
    const v = Math.sin(i * 127.1 + seed * 311.7) * 43758.5453123;
    return v - Math.floor(v);
  }

  // ---------------------------------------------------------------------------
  // Procedural PBR Canvas Textures (100% offline, instant startup)
  // ---------------------------------------------------------------------------
  function makeGrassTexture() {
    const c = document.createElement("canvas");
    c.width = 512; c.height = 512;
    const ctx = c.getContext("2d");
    ctx.fillStyle = "#3f5838";
    ctx.fillRect(0, 0, 512, 512);
    // Broad natural meadow tonal patches
    for (let i = 0; i < 48; i++) {
      const x = hash(i, 1) * 512;
      const y = hash(i, 2) * 512;
      const r = 28 + hash(i, 3) * 70;
      const g = ctx.createRadialGradient(x, y, 2, x, y, r);
      g.addColorStop(0, i % 2 === 0 ? "rgba(86, 114, 62, 0.32)" : "rgba(42, 62, 36, 0.32)");
      g.addColorStop(1, "rgba(0,0,0,0)");
      ctx.fillStyle = g;
      ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
    }
    // Fine grass blades / soil speckles
    for (let i = 0; i < 9500; i++) {
      const px = hash(i, 4) * 512;
      const py = hash(i, 5) * 512;
      ctx.fillStyle =
        i % 4 === 0 ? "rgba(104, 132, 74, 0.35)" :
        i % 3 === 0 ? "rgba(46, 68, 38, 0.38)" :
        "rgba(120, 110, 74, 0.16)";
      ctx.fillRect(px, py, 1.5 + (i % 3), 2 + (i % 2));
    }
    const tex = new THREE.CanvasTexture(c);
    tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
    tex.repeat.set(28, 28);
    if (THREE.sRGBEncoding) tex.encoding = THREE.sRGBEncoding;
    return tex;
  }

  function makeRoadTexture(vertical) {
    const c = document.createElement("canvas");
    c.width = 256; c.height = 256;
    const ctx = c.getContext("2d");
    ctx.fillStyle = "#2d323a";
    ctx.fillRect(0, 0, 256, 256);
    for (let i = 0; i < 2400; i++) {
      const px = hash(i, 10) * 256;
      const py = hash(i, 11) * 256;
      ctx.fillStyle = i % 2 === 0 ? "rgba(255,255,255,0.05)" : "rgba(0,0,0,0.14)";
      ctx.fillRect(px, py, 2, 2);
    }
    // Tire wear tracks
    ctx.fillStyle = "rgba(10,12,16,0.22)";
    if (vertical) {
      ctx.fillRect(58, 0, 34, 256);
      ctx.fillRect(164, 0, 34, 256);
      ctx.fillStyle = "rgba(235,240,245,0.68)";
      ctx.fillRect(12, 0, 6, 256);
      ctx.fillRect(238, 0, 6, 256);
      ctx.fillStyle = "rgba(250,204,21,0.78)";
      for (let y = 10; y < 256; y += 64) ctx.fillRect(124, y, 8, 34);
    } else {
      ctx.fillRect(0, 58, 256, 34);
      ctx.fillRect(0, 164, 256, 34);
      ctx.fillStyle = "rgba(235,240,245,0.68)";
      ctx.fillRect(0, 12, 256, 6);
      ctx.fillRect(0, 238, 256, 6);
      ctx.fillStyle = "rgba(250,204,21,0.78)";
      for (let x = 10; x < 256; x += 64) ctx.fillRect(x, 124, 34, 8);
    }
    const tex = new THREE.CanvasTexture(c);
    tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
    if (vertical) tex.repeat.set(1, 14);
    else tex.repeat.set(16, 1);
    if (THREE.sRGBEncoding) tex.encoding = THREE.sRGBEncoding;
    return tex;
  }

  function makeSolarTexture(faulty) {
    const c = document.createElement("canvas");
    c.width = 256; c.height = 160;
    const ctx = c.getContext("2d");
    // Brushed aluminum outer frame
    ctx.fillStyle = "#b8c2ce";
    ctx.fillRect(0, 0, 256, 160);
    // Deep monocrystalline navy silicon base
    ctx.fillStyle = faulty ? "#172b5e" : "#0e1e48";
    ctx.fillRect(6, 6, 244, 148);
    // 10 x 6 solar cells
    const cols = 10, rows = 6;
    const cw = 244 / cols, ch = 148 / rows;
    for (let r = 0; r < rows; r++) {
      for (let co = 0; co < cols; co++) {
        const x = 6 + co * cw, y = 6 + r * ch;
        const grad = ctx.createLinearGradient(x, y, x + cw, y + ch);
        grad.addColorStop(0, "#17326d");
        grad.addColorStop(0.5, "#0f2352");
        grad.addColorStop(1, "#0b1a40");
        ctx.fillStyle = grad;
        ctx.fillRect(x + 1, y + 1, cw - 2, ch - 2);
        // Subtle silver busbars
        ctx.fillStyle = "rgba(186, 214, 245, 0.28)";
        ctx.fillRect(x + cw * 0.33, y + 1, 0.9, ch - 2);
        ctx.fillRect(x + cw * 0.66, y + 1, 0.9, ch - 2);
      }
    }
    // Cell dividers
    ctx.strokeStyle = "rgba(210, 224, 242, 0.55)";
    ctx.lineWidth = 1;
    for (let co = 1; co < cols; co++) {
      ctx.beginPath(); ctx.moveTo(6 + co * cw, 6); ctx.lineTo(6 + co * cw, 154); ctx.stroke();
    }
    for (let r = 1; r < rows; r++) {
      ctx.beginPath(); ctx.moveTo(6, 6 + r * ch); ctx.lineTo(250, 6 + r * ch); ctx.stroke();
    }
    // Very subtle hotspot hint in RGB (true diagnosis happens in IR Thermal mode!)
    if (faulty) {
      const hg = ctx.createRadialGradient(132, 78, 2, 132, 78, 30);
      hg.addColorStop(0, "rgba(195, 110, 65, 0.22)");
      hg.addColorStop(1, "rgba(0,0,0,0)");
      ctx.fillStyle = hg;
      ctx.fillRect(90, 40, 84, 76);
    }
    const tex = new THREE.CanvasTexture(c);
    if (THREE.sRGBEncoding) tex.encoding = THREE.sRGBEncoding;
    return tex;
  }

  function makeGravelTexture(tint) {
    const c = document.createElement("canvas");
    c.width = 256; c.height = 256;
    const ctx = c.getContext("2d");
    ctx.fillStyle = tint || "#5b616a";
    ctx.fillRect(0, 0, 256, 256);
    for (let i = 0; i < 6500; i++) {
      const px = hash(i, 21) * 256;
      const py = hash(i, 22) * 256;
      const s = 1 + (i % 3);
      ctx.fillStyle = i % 3 === 0 ? "rgba(220,226,234,0.22)" : (i % 2 === 0 ? "rgba(24,28,34,0.28)" : "rgba(120,126,136,0.18)");
      ctx.fillRect(px, py, s, s);
    }
    const tex = new THREE.CanvasTexture(c);
    tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
    tex.repeat.set(6, 6);
    if (THREE.sRGBEncoding) tex.encoding = THREE.sRGBEncoding;
    return tex;
  }

  function makeCladdingTexture() {
    const c = document.createElement("canvas");
    c.width = 256; c.height = 256;
    const ctx = c.getContext("2d");
    ctx.fillStyle = "#69798e";
    ctx.fillRect(0, 0, 256, 256);
    // Vertical corrugated metal ribs
    for (let x = 0; x < 256; x += 8) {
      ctx.fillStyle = "rgba(255,255,255,0.09)";
      ctx.fillRect(x, 0, 2.5, 256);
      ctx.fillStyle = "rgba(0,0,0,0.14)";
      ctx.fillRect(x + 4, 0, 2.5, 256);
    }
    // Horizontal panel seams
    ctx.fillStyle = "rgba(15,23,42,0.28)";
    ctx.fillRect(0, 84, 256, 3);
    ctx.fillRect(0, 170, 256, 3);
    // Subtle blue industrial accent stripe
    ctx.fillStyle = "rgba(14,165,233,0.45)";
    ctx.fillRect(0, 22, 256, 12);
    const tex = new THREE.CanvasTexture(c);
    tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
    tex.repeat.set(2, 1);
    if (THREE.sRGBEncoding) tex.encoding = THREE.sRGBEncoding;
    return tex;
  }

  function makeHelipadTopTexture() {
    const c = document.createElement("canvas");
    c.width = 512; c.height = 512;
    const ctx = c.getContext("2d");
    ctx.fillStyle = "#4d5866";
    ctx.fillRect(0, 0, 512, 512);
    for (let i = 0; i < 6000; i++) {
      const px = hash(i, 31) * 512;
      const py = hash(i, 32) * 512;
      ctx.fillStyle = i % 2 === 0 ? "rgba(255,255,255,0.05)" : "rgba(0,0,0,0.08)";
      ctx.fillRect(px, py, 2, 2);
    }
    // Safety yellow outer ring
    ctx.strokeStyle = "#facc15";
    ctx.lineWidth = 22;
    ctx.beginPath(); ctx.arc(256, 256, 198, 0, Math.PI * 2); ctx.stroke();
    // Subtle dashed inner circle
    ctx.strokeStyle = "rgba(248,250,252,0.45)";
    ctx.lineWidth = 5;
    ctx.setLineDash([18, 16]);
    ctx.beginPath(); ctx.arc(256, 256, 154, 0, Math.PI * 2); ctx.stroke();
    ctx.setLineDash([]);
    // Crisp white H
    ctx.fillStyle = "#f8fafc";
    ctx.fillRect(178, 146, 38, 220);
    ctx.fillRect(296, 146, 38, 220);
    ctx.fillRect(178, 238, 156, 36);
    // Cardinal N arrow
    ctx.fillStyle = "#38bdf8";
    ctx.beginPath();
    ctx.moveTo(256, 26); ctx.lineTo(234, 62); ctx.lineTo(278, 62); ctx.closePath(); ctx.fill();
    const tex = new THREE.CanvasTexture(c);
    if (THREE.sRGBEncoding) tex.encoding = THREE.sRGBEncoding;
    return tex;
  }

  function buildWorld(scene) {
    const obstacles = [];
    const thermalMeshes = [];
    const waypointMarkers = [];
    const photoMarkers = [];
    const fxObjects = []; // hidden automatically in thermal mode
    let routeLine = null;
    const thermalMin = 5;
    const thermalMax = 100;

    function registerThermal(mesh, tempC, label) {
      mesh.userData.tempC = tempC;
      mesh.userData.origMaterial = mesh.material;
      mesh.userData.label = label || "";
      thermalMeshes.push(mesh);
    }

    function addObstacleFromMesh(mesh, pad) {
      mesh.updateMatrixWorld(true);
      const box = new THREE.Box3().setFromObject(mesh);
      if (pad) box.expandByScalar(pad);
      obstacles.push(box);
      return box;
    }

    // -------------------------------------------------------------------------
    // Ground + Distant Rolling Horizon Hills
    // -------------------------------------------------------------------------
    const groundMat = new THREE.MeshStandardMaterial({
      color: 0xffffff,
      map: makeGrassTexture(),
      roughness: 0.94,
      metalness: 0.0
    });
    const ground = new THREE.Mesh(new THREE.PlaneGeometry(580, 580), groundMat);
    ground.rotation.x = -Math.PI / 2;
    ground.receiveShadow = true;
    scene.add(ground);
    registerThermal(ground, 16, "Ground");

    const grid = new THREE.GridHelper(320, 32, 0x263324, 0x2e3d2b);
    grid.position.y = 0.02;
    grid.material.opacity = 0.1;
    grid.material.transparent = true;
    scene.add(grid);
    fxObjects.push(grid);

    // Distant rolling hills ring for horizon depth
    const hillMat = new THREE.MeshStandardMaterial({ color: 0x3b5239, roughness: 0.98 });
    for (let i = 0; i < 18; i++) {
      const ang = (i / 18) * Math.PI * 2;
      const dist = 215 + hash(i, 41) * 45;
      const r = 46 + hash(i, 42) * 32;
      const h = 16 + hash(i, 43) * 26;
      const hill = new THREE.Mesh(new THREE.ConeGeometry(r, h, 9), hillMat);
      hill.position.set(Math.cos(ang) * dist, h * 0.42 - 2, Math.sin(ang) * dist);
      hill.scale.set(1.5, 1.0, 0.95);
      hill.rotation.y = ang + 0.5;
      scene.add(hill);
      registerThermal(hill, 13, "Terrain");
    }

    // -------------------------------------------------------------------------
    // Drifting Soft Sky Clouds (hidden in Thermal mode)
    // -------------------------------------------------------------------------
    // Starfield (visible during Dusk / Night, hidden in Thermal)
    const starPositions = [];
    for (let i = 0; i < 650; i++) {
      const theta = hash(i, 71) * Math.PI * 2;
      const phi = hash(i, 72) * Math.PI * 0.44 + 0.08;
      const r = 340;
      starPositions.push(
        r * Math.cos(phi) * Math.cos(theta),
        r * Math.sin(phi),
        r * Math.cos(phi) * Math.sin(theta)
      );
    }
    const starGeo = new THREE.BufferGeometry();
    starGeo.setAttribute("position", new THREE.Float32BufferAttribute(starPositions, 3));
    const stars = new THREE.Points(
      starGeo,
      new THREE.PointsMaterial({ color: 0xf8fafc, size: 1.5, transparent: true, opacity: 0.0 })
    );
    scene.add(stars);
    fxObjects.push(stars);

    // Distant Wind Turbines (rotating blades scaled by live wind!)
    const turbines = [];
    const turbTowerMat = new THREE.MeshStandardMaterial({ color: 0xe2e8f0, roughness: 0.42, metalness: 0.25 });
    const turbBladeMat = new THREE.MeshStandardMaterial({ color: 0xf8fafc, roughness: 0.35 });
    [[-105, -95], [-68, -112], [95, -102], [122, -62]].forEach(([tx, tz]) => {
      const tower = new THREE.Mesh(new THREE.CylinderGeometry(0.65, 1.35, 36, 10), turbTowerMat);
      tower.position.set(tx, 18, tz);
      tower.castShadow = true;
      scene.add(tower);
      registerThermal(tower, 20, "Wind Turbine");
      const nacelle = new THREE.Mesh(new THREE.BoxGeometry(2.2, 1.8, 4.2), turbTowerMat);
      nacelle.position.set(tx, 36.2, tz);
      scene.add(nacelle);
      const hub = new THREE.Group();
      hub.position.set(tx, 36.2, tz + 2.3);
      for (let b = 0; b < 3; b++) {
        const arm = new THREE.Group();
        arm.rotation.z = (b / 3) * Math.PI * 2;
        const blade = new THREE.Mesh(new THREE.BoxGeometry(0.65, 15.5, 0.22), turbBladeMat);
        blade.position.y = 7.8;
        arm.add(blade);
        hub.add(arm);
      }
      scene.add(hub);
      fxObjects.push(hub);
      turbines.push(hub);
    });

    // Moving service pickup truck driving along E-W road
    const trafficCar = new THREE.Group();
    const carBody = new THREE.Mesh(
      new THREE.BoxGeometry(4.4, 1.35, 2.0),
      new THREE.MeshStandardMaterial({ color: 0xf59e0b, roughness: 0.4, metalness: 0.35 })
    );
    carBody.position.y = 0.95;
    carBody.castShadow = true;
    const carCab = new THREE.Mesh(
      new THREE.BoxGeometry(2.2, 0.85, 1.82),
      new THREE.MeshStandardMaterial({ color: 0x1e293b, roughness: 0.14, metalness: 0.88 })
    );
    carCab.position.set(-0.2, 1.85, 0);
    const hlMat = new THREE.MeshBasicMaterial({ color: 0xfef9c3 });
    const hl1 = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.25, 0.36), hlMat);
    hl1.position.set(2.22, 0.92, -0.65);
    const hl2 = hl1.clone(); hl2.position.z = 0.65;
    const tlMat = new THREE.MeshBasicMaterial({ color: 0xef4444 });
    const tl1 = new THREE.Mesh(new THREE.BoxGeometry(0.12, 0.22, 0.36), tlMat);
    tl1.position.set(-2.22, 0.92, -0.65);
    const tl2 = tl1.clone(); tl2.position.z = 0.65;
    trafficCar.add(carBody, carCab, hl1, hl2, tl1, tl2);
    trafficCar.position.set(-85, 0.06, 2.0);
    scene.add(trafficCar);
    registerThermal(carBody, 48, "Service Vehicle");

    const treeCrowns = [];
    const hikers = [];
    const poiTargets = [
      { id: "helipad", name: "Helipad HOME", x: 0, y: 1.0, z: 0, temp: 24 },
      { id: "solar_f1", name: "Solar Fault #1", x: -55 + 3 * 6.8, y: 1.6, z: -58 + 1 * 8.2, temp: 92 },
      { id: "solar_f2", name: "Solar Fault #2", x: -55 + 1 * 6.8, y: 1.6, z: -58 + 2 * 8.2, temp: 78 },
      { id: "inverter", name: "Solar Inverter", x: -19, y: 1.5, z: -45, temp: 63 },
      { id: "xfmr_hot", name: "Overheated XFMR", x: 34, y: 3.5, z: -40, temp: 86 },
      { id: "bushing_hot", name: "Hot HV Bushing", x: 34, y: 5.8, z: -40, temp: 98 },
      { id: "stack", name: "Exhaust Stack Tip", x: -22, y: 22.0, z: 35, temp: 115 },
      { id: "crane", name: "Tower Crane", x: 0, y: 24.0, z: -68, temp: 21 },
      { id: "hiker1", name: "SAR Person #1", x: 47, y: 1.3, z: 45, temp: 37 },
      { id: "hiker2", name: "SAR Person #2", x: 53, y: 1.3, z: 39, temp: 37 },
      { id: "fire", name: "SAR Campfire", x: 49.5, y: 0.8, z: 43, temp: 145 }
    ];

    const cloudsGroup = new THREE.Group();
    const cloudMat = new THREE.MeshStandardMaterial({
      color: 0xffffff,
      roughness: 0.95,
      metalness: 0.0,
      transparent: true,
      opacity: 0.86
    });
    const clouds = [];
    for (let i = 0; i < 16; i++) {
      const cluster = new THREE.Group();
      const puffs = 3 + (i % 3);
      for (let p = 0; p < puffs; p++) {
        const rad = 7 + hash(i * 10 + p, 51) * 7;
        const puff = new THREE.Mesh(new THREE.SphereGeometry(rad, 9, 7), cloudMat);
        puff.position.set((p - 1.5) * 9 + hash(i, p) * 4, hash(p, i) * 3.2, (hash(i, p + 5) - 0.5) * 6);
        puff.scale.set(1.35, 0.58, 1.0);
        cluster.add(puff);
      }
      const ang = (i / 16) * Math.PI * 2 + 0.2;
      const dist = 65 + hash(i, 55) * 145;
      cluster.position.set(Math.cos(ang) * dist, 72 + hash(i, 56) * 38, Math.sin(ang) * dist);
      cloudsGroup.add(cluster);
      clouds.push(cluster);
    }
    scene.add(cloudsGroup);
    fxObjects.push(cloudsGroup);

    // -------------------------------------------------------------------------
    // Roads with Lane Markings & Curbs
    // -------------------------------------------------------------------------
    const roadEW = new THREE.Mesh(
      new THREE.BoxGeometry(220, 0.06, 8.2),
      new THREE.MeshStandardMaterial({ color: 0xffffff, map: makeRoadTexture(false), roughness: 0.88 })
    );
    roadEW.position.set(10, 0.03, 0);
    roadEW.receiveShadow = true;
    scene.add(roadEW);
    registerThermal(roadEW, 29, "Asphalt Road");

    const roadNS = new THREE.Mesh(
      new THREE.BoxGeometry(8.2, 0.06, 185),
      new THREE.MeshStandardMaterial({ color: 0xffffff, map: makeRoadTexture(true), roughness: 0.88 })
    );
    roadNS.position.set(0, 0.035, -20);
    roadNS.receiveShadow = true;
    scene.add(roadNS);
    registerThermal(roadNS, 29, "Asphalt Road");

    // -------------------------------------------------------------------------
    // Helipad HOME with Painted Concrete + Perimeter Beacon Lights
    // -------------------------------------------------------------------------
    const helipadBase = new THREE.Mesh(
      new THREE.CylinderGeometry(5.6, 6.0, 0.14, 32),
      new THREE.MeshStandardMaterial({ color: 0x475569, roughness: 0.86 })
    );
    helipadBase.position.set(0, 0.07, 0);
    helipadBase.receiveShadow = true;
    scene.add(helipadBase);
    registerThermal(helipadBase, 24, "Helipad");

    const helipadTop = new THREE.Mesh(
      new THREE.CircleGeometry(5.55, 32),
      new THREE.MeshStandardMaterial({ color: 0xffffff, map: makeHelipadTopTexture(), roughness: 0.82 })
    );
    helipadTop.rotation.x = -Math.PI / 2;
    helipadTop.position.y = 0.15;
    helipadTop.receiveShadow = true;
    scene.add(helipadTop);
    fxObjects.push(helipadTop);

    const padBeacons = [];
    for (let i = 0; i < 8; i++) {
      const a = (i / 8) * Math.PI * 2;
      const bulb = new THREE.Mesh(
        new THREE.SphereGeometry(0.11, 6, 6),
        new THREE.MeshBasicMaterial({ color: i % 2 === 0 ? 0xfacc15 : 0x38bdf8 })
      );
      bulb.position.set(Math.cos(a) * 5.35, 0.2, Math.sin(a) * 5.35);
      scene.add(bulb);
      fxObjects.push(bulb);
      padBeacons.push(bulb);
    }

    // Wind sock
    const sockPole = new THREE.Mesh(
      new THREE.CylinderGeometry(0.08, 0.11, 5.5, 8),
      new THREE.MeshStandardMaterial({ color: 0xe2e8f0, roughness: 0.4, metalness: 0.5 })
    );
    sockPole.position.set(8.5, 2.75, 5.5);
    sockPole.castShadow = true;
    scene.add(sockPole);
    registerThermal(sockPole, 20, "Wind Pole");

    const windSock = new THREE.Group();
    windSock.position.set(8.5, 5.3, 5.5);
    const sockCone = new THREE.Mesh(
      new THREE.ConeGeometry(0.35, 1.9, 10, 1, true),
      new THREE.MeshStandardMaterial({ color: 0xf97316, side: THREE.DoubleSide, roughness: 0.55 })
    );
    sockCone.rotation.z = -Math.PI / 2;
    sockCone.position.x = 0.95;
    windSock.add(sockCone);
    scene.add(windSock);

    // Physical D-RTK 2 Tripod Base Station beside the helipad
    const rtkGroup = new THREE.Group();
    const legMatRtk = new THREE.MeshStandardMaterial({ color: 0xfacc15, roughness: 0.55 });
    for (let i = 0; i < 3; i++) {
      const ang = (i / 3) * Math.PI * 2;
      const leg = new THREE.Mesh(new THREE.CylinderGeometry(0.03, 0.035, 1.85, 6), legMatRtk);
      leg.position.set(Math.cos(ang) * 0.36, 0.85, Math.sin(ang) * 0.36);
      leg.rotation.z = -Math.cos(ang) * 0.32;
      leg.rotation.x = Math.sin(ang) * 0.32;
      rtkGroup.add(leg);
    }
    const rtkPole = new THREE.Mesh(new THREE.CylinderGeometry(0.035, 0.035, 0.65, 8), new THREE.MeshStandardMaterial({ color: 0x334155, metalness: 0.6, roughness: 0.4 }));
    rtkPole.position.y = 1.9;
    const rtkDome = new THREE.Mesh(new THREE.CylinderGeometry(0.18, 0.14, 0.18, 14), new THREE.MeshStandardMaterial({ color: 0xf8fafc, roughness: 0.25 }));
    rtkDome.position.y = 2.26;
    const rtkLed = new THREE.Mesh(new THREE.SphereGeometry(0.035, 6, 6), new THREE.MeshBasicMaterial({ color: 0x22c55e }));
    rtkLed.position.set(0.15, 2.24, 0);
    rtkGroup.add(rtkPole, rtkDome, rtkLed);
    rtkGroup.position.set(-7.6, 0, -4.8);
    scene.add(rtkGroup);
    fxObjects.push(rtkGroup);

    // Translucent Restricted Airspace / No-Fly Zone (NFZ) Geofence Cylinder
    const nfzZone = { x: -82, z: -88, radius: 22 };
    const nfzMesh = new THREE.Mesh(
      new THREE.CylinderGeometry(nfzZone.radius, nfzZone.radius, 65, 28, 1, true),
      new THREE.MeshBasicMaterial({
        color: 0xef4444,
        transparent: true,
        opacity: 0.14,
        side: THREE.DoubleSide,
        depthWrite: false
      })
    );
    nfzMesh.position.set(nfzZone.x, 32.5, nfzZone.z);
    scene.add(nfzMesh);
    fxObjects.push(nfzMesh);
    const nfzRing = new THREE.Mesh(
      new THREE.RingGeometry(nfzZone.radius - 0.5, nfzZone.radius, 36),
      new THREE.MeshBasicMaterial({ color: 0xef4444, side: THREE.DoubleSide, transparent: true, opacity: 0.65 })
    );
    nfzRing.rotation.x = -Math.PI / 2;
    nfzRing.position.set(nfzZone.x, 0.25, nfzZone.z);
    scene.add(nfzRing);
    fxObjects.push(nfzRing);

    // -------------------------------------------------------------------------
    // SOLAR FARM (-38, 0, -45) with Real Monocrystalline Photovoltaic Grid
    // -------------------------------------------------------------------------
    const solarPad = new THREE.Mesh(
      new THREE.BoxGeometry(46, 0.12, 38),
      new THREE.MeshStandardMaterial({ color: 0xffffff, map: makeGravelTexture("#6c727c"), roughness: 0.95 })
    );
    solarPad.position.set(-38, 0.06, -45);
    solarPad.receiveShadow = true;
    scene.add(solarPad);
    registerThermal(solarPad, 22, "Solar Gravel");

    const panelNormalMat = new THREE.MeshStandardMaterial({
      color: 0xffffff,
      map: makeSolarTexture(false),
      roughness: 0.18,
      metalness: 0.72
    });
    const panelFaultMat = new THREE.MeshStandardMaterial({
      color: 0xffffff,
      map: makeSolarTexture(true),
      roughness: 0.2,
      metalness: 0.7
    });
    const legMat = new THREE.MeshStandardMaterial({ color: 0xb0bac6, roughness: 0.42, metalness: 0.65 });

    for (let r = 0; r < 4; r++) {
      for (let c = 0; c < 6; c++) {
        const px = -55 + c * 6.8;
        const pz = -58 + r * 8.2;
        const isFault1 = (r === 1 && c === 3);
        const isFault2 = (r === 2 && c === 1);
        const panel = new THREE.Mesh(
          new THREE.BoxGeometry(5.4, 0.12, 3.2),
          (isFault1 || isFault2) ? panelFaultMat : panelNormalMat
        );
        panel.position.set(px, 1.5, pz);
        panel.rotation.x = 0.36;
        panel.castShadow = true;
        panel.receiveShadow = true;
        scene.add(panel);
        registerThermal(
          panel,
          isFault1 ? 92 : (isFault2 ? 78 : 34),
          isFault1 ? "HOT CELL FAULT" : (isFault2 ? "STRING OVERHEAT" : "Solar Panel")
        );
        addObstacleFromMesh(panel, 0.15);

        [-1.8, 1.8].forEach((lx) => {
          const leg = new THREE.Mesh(new THREE.BoxGeometry(0.16, 1.45, 0.16), legMat);
          leg.position.set(px + lx, 0.72, pz);
          leg.castShadow = true;
          scene.add(leg);
        });
      }
    }

    const inverter = new THREE.Mesh(
      new THREE.BoxGeometry(2.6, 2.3, 1.7),
      new THREE.MeshStandardMaterial({ color: 0xe2e8f0, roughness: 0.35, metalness: 0.3 })
    );
    inverter.position.set(-19, 1.15, -45);
    inverter.castShadow = true;
    scene.add(inverter);
    registerThermal(inverter, 63, "Solar Inverter");
    addObstacleFromMesh(inverter, 0.2);

    // -------------------------------------------------------------------------
    // ELECTRICAL SUBSTATION (+42, 0, -40) with Cooling Fins & HV Power Lines
    // -------------------------------------------------------------------------
    const subPad = new THREE.Mesh(
      new THREE.BoxGeometry(40, 0.15, 36),
      new THREE.MeshStandardMaterial({ color: 0xffffff, map: makeGravelTexture("#535760"), roughness: 0.94 })
    );
    subPad.position.set(42, 0.07, -40);
    subPad.receiveShadow = true;
    scene.add(subPad);
    registerThermal(subPad, 23, "Substation Yard");

    const steelMat = new THREE.MeshStandardMaterial({ color: 0xa6b0bc, roughness: 0.42, metalness: 0.68 });
    const finMat = new THREE.MeshStandardMaterial({ color: 0x3b4450, roughness: 0.5, metalness: 0.55 });

    [34, 49].forEach((tx, idx) => {
      const tank = new THREE.Mesh(
        new THREE.BoxGeometry(5.6, 4.6, 4.4),
        new THREE.MeshStandardMaterial({ color: 0x4b5563, roughness: 0.45, metalness: 0.52 })
      );
      tank.position.set(tx, 2.3, -40);
      tank.castShadow = true;
      tank.receiveShadow = true;
      scene.add(tank);
      registerThermal(tank, idx === 0 ? 86 : 51, idx === 0 ? "OVERHEATED XFMR" : "Transformer");
      addObstacleFromMesh(tank, 0.2);

      // Cooling radiator fins along front/back sides
      for (let f = -2; f <= 2; f++) {
        const fin = new THREE.Mesh(new THREE.BoxGeometry(0.18, 3.3, 5.2), finMat);
        fin.position.set(tx + f * 0.95, 2.0, -40);
        fin.castShadow = true;
        scene.add(fin);
      }

      // Oil conservator drum on top
      const drum = new THREE.Mesh(new THREE.CylinderGeometry(0.55, 0.55, 3.2, 12), finMat);
      drum.rotation.z = Math.PI / 2;
      drum.position.set(tx, 5.25, -41.5);
      scene.add(drum);

      [-1.5, 0, 1.5].forEach((bx, bi) => {
        const bush = new THREE.Mesh(
          new THREE.CylinderGeometry(0.26, 0.36, 2.1, 10),
          new THREE.MeshStandardMaterial({ color: 0x7c2d12, roughness: 0.28, metalness: 0.2 })
        );
        bush.position.set(tx + bx, 5.65, -40);
        bush.castShadow = true;
        scene.add(bush);
        registerThermal(bush, (idx === 0 && bi === 1) ? 98 : 42, (idx === 0 && bi === 1) ? "HOT BUSHING" : "HV Bushing");
      });
    });

    // HV Pylons + Sagging Catenary Power Lines
    const pylonCoords = [[60, -52], [60, -24]];
    pylonCoords.forEach(([px, pz]) => {
      const tower = new THREE.Mesh(new THREE.BoxGeometry(2.2, 18, 2.2), steelMat);
      tower.position.set(px, 9, pz);
      tower.castShadow = true;
      scene.add(tower);
      registerThermal(tower, 19, "HV Pylon");
      addObstacleFromMesh(tower, 0.3);

      const arm = new THREE.Mesh(new THREE.BoxGeometry(10, 0.7, 0.7), steelMat);
      arm.position.set(px, 16, pz);
      arm.castShadow = true;
      scene.add(arm);
      registerThermal(arm, 19, "Pylon Arm");

      [-4.2, 0, 4.2].forEach((ox) => {
        const ins = new THREE.Mesh(
          new THREE.CylinderGeometry(0.16, 0.24, 1.2, 8),
          new THREE.MeshStandardMaterial({ color: 0x475569, roughness: 0.25 })
        );
        ins.position.set(px + ox, 15.1, pz);
        scene.add(ins);
      });
    });

    const wireMat = new THREE.LineBasicMaterial({ color: 0x1e293b });
    [-4.2, 0, 4.2].forEach((ox) => {
      const pts = [];
      for (let i = 0; i <= 14; i++) {
        const t = i / 14;
        const z = -52 + t * 28;
        const sag = 2.6 * 4 * t * (1 - t);
        pts.push(new THREE.Vector3(60 + ox, 14.5 - sag, z));
      }
      const line = new THREE.Line(new THREE.BufferGeometry().setFromPoints(pts), wireMat);
      scene.add(line);
      fxObjects.push(line);
    });

    // -------------------------------------------------------------------------
    // INDUSTRIAL WAREHOUSE (-40, 0, +35) with Corrugated Cladding & Skylights
    // -------------------------------------------------------------------------
    const wh = new THREE.Mesh(
      new THREE.BoxGeometry(30, 11, 20),
      new THREE.MeshStandardMaterial({
        color: 0xffffff,
        map: makeCladdingTexture(),
        roughness: 0.62,
        metalness: 0.28
      })
    );
    wh.position.set(-40, 5.5, 35);
    wh.castShadow = true;
    wh.receiveShadow = true;
    scene.add(wh);
    registerThermal(wh, 22, "Warehouse");
    addObstacleFromMesh(wh, 0.25);

    // Parapet roof trim
    const parapet = new THREE.Mesh(
      new THREE.BoxGeometry(30.4, 0.55, 20.4),
      new THREE.MeshStandardMaterial({ color: 0x334155, roughness: 0.65, metalness: 0.35 })
    );
    parapet.position.set(-40, 11.15, 35);
    parapet.receiveShadow = true;
    scene.add(parapet);
    fxObjects.push(parapet);

    // Roll-up loading bay doors along the road-facing facade
    const doorMat = new THREE.MeshStandardMaterial({ color: 0xe2e8f0, roughness: 0.48, metalness: 0.32 });
    [-49, -40, -31].forEach((dx) => {
      const door = new THREE.Mesh(new THREE.BoxGeometry(4.6, 5.2, 0.2), doorMat);
      door.position.set(dx, 2.6, 24.92);
      scene.add(door);
      fxObjects.push(door);
    });

    // Roof skylights
    const skyLightMat = new THREE.MeshStandardMaterial({ color: 0xbae6fd, roughness: 0.12, metalness: 0.85 });
    [-46, -40, -34].forEach((sx) => {
      const pane = new THREE.Mesh(new THREE.BoxGeometry(3.2, 0.22, 10.5), skyLightMat);
      pane.position.set(sx, 11.48, 35);
      scene.add(pane);
      fxObjects.push(pane);
    });

    [-46, -34].forEach((hx) => {
      const hvac = new THREE.Mesh(
        new THREE.BoxGeometry(4.2, 1.8, 3.2),
        new THREE.MeshStandardMaterial({ color: 0xd1d5db, roughness: 0.45, metalness: 0.35 })
      );
      hvac.position.set(hx, 12.15, 35);
      hvac.castShadow = true;
      scene.add(hvac);
      registerThermal(hvac, 55, "HVAC Unit");
      addObstacleFromMesh(hvac, 0.15);
    });

    const stack = new THREE.Mesh(
      new THREE.CylinderGeometry(1.1, 1.5, 22, 16),
      new THREE.MeshStandardMaterial({ color: 0xa1a8b3, roughness: 0.5, metalness: 0.45 })
    );
    stack.position.set(-22, 11, 35);
    stack.castShadow = true;
    scene.add(stack);
    registerThermal(stack, 66, "Exhaust Stack");
    addObstacleFromMesh(stack, 0.25);

    const stackTip = new THREE.Mesh(
      new THREE.CylinderGeometry(1.0, 1.1, 1.2, 16),
      new THREE.MeshStandardMaterial({ color: 0xef4444, roughness: 0.38 })
    );
    stackTip.position.set(-22, 22.2, 35);
    scene.add(stackTip);
    registerThermal(stackTip, 115, "HOT EXHAUST");

    // -------------------------------------------------------------------------
    // CONSTRUCTION TOWER CRANE (0, 0, -68) with Cab, Counterweight & Hook
    // -------------------------------------------------------------------------
    const craneMat = new THREE.MeshStandardMaterial({ color: 0xeab308, roughness: 0.4, metalness: 0.45 });
    const craneMast = new THREE.Mesh(new THREE.BoxGeometry(2.2, 30, 2.2), craneMat);
    craneMast.position.set(0, 15, -68);
    craneMast.castShadow = true;
    scene.add(craneMast);
    registerThermal(craneMast, 21, "Tower Crane");
    addObstacleFromMesh(craneMast, 0.3);

    const craneJib = new THREE.Mesh(new THREE.BoxGeometry(30, 1.4, 1.4), craneMat);
    craneJib.position.set(6.5, 29.5, -68);
    craneJib.castShadow = true;
    scene.add(craneJib);
    registerThermal(craneJib, 21, "Crane Jib");
    addObstacleFromMesh(craneJib, 0.25);

    // Operator glass cab
    const craneCab = new THREE.Mesh(
      new THREE.BoxGeometry(2.4, 2.6, 2.2),
      new THREE.MeshStandardMaterial({ color: 0x0f172a, roughness: 0.14, metalness: 0.85 })
    );
    craneCab.position.set(2.2, 28.0, -66.7);
    scene.add(craneCab);
    fxObjects.push(craneCab);

    // Concrete counterweight blocks
    const cw = new THREE.Mesh(
      new THREE.BoxGeometry(3.4, 2.1, 2.2),
      new THREE.MeshStandardMaterial({ color: 0x94a3b8, roughness: 0.88 })
    );
    cw.position.set(-7.5, 29.8, -68);
    scene.add(cw);
    fxObjects.push(cw);

    // Hoist cable + hook block
    const cable = new THREE.Mesh(
      new THREE.CylinderGeometry(0.06, 0.06, 13, 6),
      new THREE.MeshBasicMaterial({ color: 0x1e293b })
    );
    cable.position.set(16, 22.8, -68);
    scene.add(cable);
    fxObjects.push(cable);

    // -------------------------------------------------------------------------
    // SEARCH & RESCUE FOREST (+45, 0, +42) with Multi-Tier Pines & Campfire
    // -------------------------------------------------------------------------
    const trunkMat = new THREE.MeshStandardMaterial({ color: 0x5c4033, roughness: 0.96 });
    const pineMat1 = new THREE.MeshStandardMaterial({ color: 0x224829, roughness: 0.9 });
    const pineMat2 = new THREE.MeshStandardMaterial({ color: 0x2a5730, roughness: 0.88 });
    const treeCoords = [
      [30, 30], [38, 26], [52, 28], [62, 34], [28, 46], [36, 54], [58, 52],
      [64, 46], [46, 62], [32, 62], [72, 24], [74, 42], [-18, -14], [-68, -28],
      [-74, -56], [-64, 12], [20, 68], [76, 60]
    ];
    treeCoords.forEach(([tx, tz], i) => {
      const h = 7.5 + (i % 4) * 2.2;
      const trunk = new THREE.Mesh(new THREE.CylinderGeometry(0.32, 0.52, h * 0.44, 7), trunkMat);
      trunk.position.set(tx, h * 0.22, tz);
      trunk.castShadow = true;
      scene.add(trunk);
      registerThermal(trunk, 14, "Tree");

      // 3 stacked conifer tiers for richer natural silhouette
      for (let tier = 0; tier < 3; tier++) {
        const crown = new THREE.Mesh(
          new THREE.ConeGeometry((2.8 - tier * 0.65) + (i % 2) * 0.45, h * (0.42 - tier * 0.06), 8),
          tier % 2 === 0 ? pineMat1 : pineMat2
        );
        crown.position.set(tx, h * (0.45 + tier * 0.21), tz);
        crown.rotation.y = tier * 0.6 + i;
        crown.castShadow = true;
        scene.add(crown);
        registerThermal(crown, 12, "Foliage");
        treeCrowns.push({ mesh: crown, phase: i * 0.7 + tier * 0.4, tier });
        if (tier === 0) addObstacleFromMesh(crown, 0.1);
      }
    });

    // Detailed Rescue SUV with windows, wheels, and flashing emergency lightbar
    const truckBody = new THREE.Mesh(
      new THREE.BoxGeometry(2.4, 2.0, 5.2),
      new THREE.MeshStandardMaterial({ color: 0xf1f5f9, roughness: 0.34, metalness: 0.35 })
    );
    truckBody.position.set(42, 1.15, 32);
    truckBody.castShadow = true;
    scene.add(truckBody);
    registerThermal(truckBody, 25, "Rescue Truck");
    addObstacleFromMesh(truckBody, 0.15);

    const truckHood = new THREE.Mesh(
      new THREE.BoxGeometry(2.25, 0.48, 1.75),
      new THREE.MeshStandardMaterial({ color: 0xe2e8f0, roughness: 0.34, metalness: 0.35 })
    );
    truckHood.position.set(42, 1.35, 29.7);
    scene.add(truckHood);
    registerThermal(truckHood, 62, "Warm Engine");

    const suvGlass = new THREE.Mesh(
      new THREE.BoxGeometry(2.45, 0.72, 3.2),
      new THREE.MeshStandardMaterial({ color: 0x0f172a, roughness: 0.1, metalness: 0.9 })
    );
    suvGlass.position.set(42, 1.65, 32.3);
    scene.add(suvGlass);
    fxObjects.push(suvGlass);

    const wheelGeo = new THREE.CylinderGeometry(0.45, 0.45, 0.3, 12);
    const wheelMat = new THREE.MeshStandardMaterial({ color: 0x111827, roughness: 0.85 });
    [[-1.18, 30.4], [1.18, 30.4], [-1.18, 33.6], [1.18, 33.6]].forEach(([wx, wz]) => {
      const wheel = new THREE.Mesh(wheelGeo, wheelMat);
      wheel.rotation.z = Math.PI / 2;
      wheel.position.set(42 + wx, 0.45, wz);
      scene.add(wheel);
      fxObjects.push(wheel);
    });

    const barRed = new THREE.Mesh(new THREE.BoxGeometry(0.65, 0.18, 0.25), new THREE.MeshBasicMaterial({ color: 0xef4444 }));
    barRed.position.set(41.55, 2.28, 31.6);
    const barBlue = new THREE.Mesh(new THREE.BoxGeometry(0.65, 0.18, 0.25), new THREE.MeshBasicMaterial({ color: 0x3b82f6 }));
    barBlue.position.set(42.45, 2.28, 31.6);
    scene.add(barRed, barBlue);
    fxObjects.push(barRed, barBlue);

    // Stranded hikers
    const hikerMat = new THREE.MeshStandardMaterial({ color: 0x38bdf8, roughness: 0.65 });
    [[47, 45], [53, 39]].forEach(([hx, hz], idx) => {
      const hiker = new THREE.Group();
      const torso = new THREE.Mesh(new THREE.CylinderGeometry(0.28, 0.34, 1.15, 8), hikerMat);
      torso.position.y = 0.85;
      torso.castShadow = true;
      const head = new THREE.Mesh(new THREE.SphereGeometry(0.22, 8, 8), new THREE.MeshStandardMaterial({ color: 0xf1c27d }));
      head.position.y = 1.62;
      const arm = new THREE.Mesh(new THREE.BoxGeometry(0.14, 0.65, 0.14), hikerMat);
      arm.position.set(0.36, 1.35, 0);
      hiker.add(torso, head, arm);
      hiker.position.set(hx, 0, hz);
      scene.add(hiker);
      hikers.push({ group: hiker, arm, baseX: hx, baseZ: hz, phase: idx * 2.1 });
      registerThermal(torso, 37, "PERSON #" + (idx + 1));
      registerThermal(head, 36.5, "PERSON #" + (idx + 1));
      registerThermal(arm, 35, "PERSON #" + (idx + 1));
    });

    // Animated Campfire + Glowing Embers + Rising Smoke
    const fire = new THREE.Mesh(
      new THREE.ConeGeometry(0.65, 1.2, 8),
      new THREE.MeshBasicMaterial({ color: 0xff6b00 })
    );
    fire.position.set(49.5, 0.6, 43);
    scene.add(fire);
    registerThermal(fire, 145, "HOTSPOT / FIRE");

    const fireLight = new THREE.PointLight(0xff8c2a, 1.4, 16);
    fireLight.position.set(49.5, 1.6, 43);
    scene.add(fireLight);
    fxObjects.push(fireLight);

    const smokePuffs = [];
    const smokeMat = new THREE.MeshBasicMaterial({ color: 0xcbd5e1, transparent: true, opacity: 0.34, depthWrite: false });
    for (let i = 0; i < 6; i++) {
      const puff = new THREE.Mesh(new THREE.SphereGeometry(0.45 + i * 0.14, 7, 7), smokeMat);
      puff.position.set(49.5, 1.6 + i * 1.1, 43);
      scene.add(puff);
      fxObjects.push(puff);
      smokePuffs.push({ mesh: puff, phase: i / 6 });
    }

    // -------------------------------------------------------------------------
    // Thermal material cache & mode switcher
    // -------------------------------------------------------------------------
    const thermalMatCache = {};
    function getThermalMat(tempC, palette) {
      const t = Math.max(0, Math.min(1, (tempC - thermalMin) / (thermalMax - thermalMin)));
      const bucket = Math.round(t * 40);
      const key = palette + "_" + bucket;
      if (!thermalMatCache[key]) {
        thermalMatCache[key] = new THREE.MeshBasicMaterial({
          color: thermalColorRGB(bucket / 40, palette)
        });
      }
      return thermalMatCache[key];
    }

    function applyThermalMode(active, palette) {
      for (let i = 0; i < thermalMeshes.length; i++) {
        const m = thermalMeshes[i];
        m.material = active ? getThermalMat(m.userData.tempC, palette) : m.userData.origMaterial;
      }
    }

    function setVisualEffectsActive(active) {
      for (let i = 0; i < fxObjects.length; i++) {
        fxObjects[i].visible = active;
      }
    }

    function updateVisuals(dt, elapsed, windLive, windDir) {
      // Gentle cloud drift aligned with live wind
      const driftX = Math.cos(windDir || 0.9) * (0.4 + (windLive || 2.5) * 0.25) * dt;
      const driftZ = Math.sin(windDir || 0.9) * (0.4 + (windLive || 2.5) * 0.25) * dt;
      for (let i = 0; i < clouds.length; i++) {
        const cl = clouds[i];
        cl.position.x += driftX;
        cl.position.z += driftZ;
        if (cl.position.x > 220) cl.position.x = -220;
        if (cl.position.x < -220) cl.position.x = 220;
        if (cl.position.z > 220) cl.position.z = -220;
        if (cl.position.z < -220) cl.position.z = 220;
      }

      // Campfire flicker & rising wind-blown smoke
      const flicker = 0.9 + Math.sin(elapsed * 14) * 0.14 + Math.sin(elapsed * 23) * 0.08;
      fire.scale.set(0.92 + Math.sin(elapsed * 11) * 0.1, flicker, 0.92 + Math.cos(elapsed * 13) * 0.1);
      fireLight.intensity = 1.2 + Math.sin(elapsed * 16) * 0.45;
      for (let i = 0; i < smokePuffs.length; i++) {
        const s = smokePuffs[i];
        const age = (s.phase + elapsed * 0.14) % 1;
        s.mesh.position.set(
          49.5 + Math.cos(windDir || 0.9) * age * (2.2 + (windLive || 2) * 0.45),
          1.4 + age * 8.5,
          43 + Math.sin(windDir || 0.9) * age * (2.2 + (windLive || 2) * 0.45)
        );
        s.mesh.scale.setScalar(0.55 + age * 2.1);
      }

      // Flashing rescue SUV emergency lightbar
      const flashRed = Math.sin(elapsed * 12) > 0;
      barRed.material.color.setHex(flashRed ? 0xff2222 : 0x3b0a0a);
      barBlue.material.color.setHex(flashRed ? 0x0a1c3b : 0x3b82f6);

      // Helipad perimeter beacon gentle pulse
      const pulse = Math.sin(elapsed * 3.0) > -0.2;
      for (let i = 0; i < padBeacons.length; i++) {
        padBeacons[i].visible = pulse || (i % 2 === 1);
      }

      // Wind turbines spin speed scales with live wind
      const tSpeed = 0.25 + (windLive || 2.5) * 0.18;
      for (let i = 0; i < turbines.length; i++) {
        turbines[i].rotation.z -= tSpeed * dt * (0.9 + (i % 2) * 0.18);
      }

      // Moving service vehicle along E-W road
      trafficCar.position.x += 7.2 * dt;
      if (trafficCar.position.x > 105) trafficCar.position.x = -95;

      // Gentle pine tree wind sway
      const swayAmp = Math.min(0.08, 0.008 + (windLive || 2.5) * 0.0045);
      for (let i = 0; i < treeCrowns.length; i++) {
        const tc = treeCrowns[i];
        tc.mesh.rotation.z = Math.sin(elapsed * (1.5 + (windLive || 2) * 0.12) + tc.phase) * swayAmp * (1 + tc.tier * 0.45);
      }

      // Waving SAR hikers
      for (let i = 0; i < hikers.length; i++) {
        const hk = hikers[i];
        hk.arm.rotation.z = 2.4 + Math.sin(elapsed * 5.2 + hk.phase) * 0.55;
        hk.group.position.x = hk.baseX + Math.sin(elapsed * 0.35 + hk.phase) * 0.7;
      }
    }

    function setNightLevel(amount) {
      stars.material.opacity = Math.max(0, Math.min(1, amount));
      cloudMat.color.setHex(amount > 0.6 ? 0x263246 : (amount > 0.25 ? 0xd8b4a0 : 0xffffff));
    }

    // -------------------------------------------------------------------------
    // Waypoints & Photo Markers
    // -------------------------------------------------------------------------
    function updateRouteLine(waypoints) {
      if (routeLine) {
        scene.remove(routeLine);
        routeLine.geometry.dispose();
        routeLine = null;
      }
      if (waypoints.length >= 2) {
        const geo = new THREE.BufferGeometry().setFromPoints(waypoints);
        const mat = new THREE.LineBasicMaterial({ color: 0x38bdf8 });
        routeLine = new THREE.Line(geo, mat);
        scene.add(routeLine);
      }
    }

    function addWaypointMarker(pos, isSurvey) {
      const g = new THREE.Group();
      const sphere = new THREE.Mesh(
        new THREE.SphereGeometry(isSurvey ? 0.5 : 0.65, 8, 8),
        new THREE.MeshBasicMaterial({ color: isSurvey ? 0x22c55e : 0x38bdf8 })
      );
      g.add(sphere);
      if (!isSurvey) {
        const pin = new THREE.Mesh(
          new THREE.CylinderGeometry(0.08, 0.08, Math.max(0.1, pos.y), 6),
          new THREE.MeshBasicMaterial({ color: 0x38bdf8, transparent: true, opacity: 0.45 })
        );
        pin.position.y = -pos.y * 0.5;
        g.add(pin);
      }
      g.position.copy(pos);
      scene.add(g);
      waypointMarkers.push(g);
    }

    function addPhotoMarker(pos) {
      const dot = new THREE.Mesh(
        new THREE.RingGeometry(0.35, 0.6, 12),
        new THREE.MeshBasicMaterial({ color: 0xfacc15, side: THREE.DoubleSide })
      );
      dot.rotation.x = -Math.PI / 2;
      dot.position.set(pos.x, Math.max(0.2, pos.y), pos.z);
      scene.add(dot);
      photoMarkers.push(dot);
    }

    function clearWaypointMarkers() {
      while (waypointMarkers.length) scene.remove(waypointMarkers.pop());
      while (photoMarkers.length) scene.remove(photoMarkers.pop());
      updateRouteLine([]);
    }

    return {
      obstacles,
      thermalMeshes,
      windSock,
      poiTargets,
      nfzZone,
      rtkBase: { x: -7.6, z: -4.8, led: rtkLed },
      thermalMin,
      thermalMax,
      applyThermalMode,
      setVisualEffectsActive,
      setNightLevel,
      updateVisuals,
      addWaypointMarker,
      addPhotoMarker,
      updateRouteLine,
      clearWaypointMarkers
    };
  }

  window.SURVEY_ZONES = SURVEY_ZONES;
  window.generateGridWaypoints = generateGridWaypoints;
  window.worldToLatLon = worldToLatLon;
  window.buildWorld = buildWorld;
})();

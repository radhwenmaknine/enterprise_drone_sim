(function () {
  "use strict";

  const STORAGE_KEY = "ent_drone_academy_v1";

  const TIERS = [
    { id: "beginner", name: "TIER 1 · BEGINNER", color: "#22c55e", desc: "Hover, orientation, gates, gimbal & safe touchdown" },
    { id: "intermediate", name: "TIER 2 · INTERMEDIATE", color: "#38bdf8", desc: "RTH, mapping grids, waypoints & POI orbits" },
    { id: "advanced", name: "TIER 3 · ADVANCED", color: "#f59e0b", desc: "Thermal diagnosis, HV standoff, Terrain Follow & LiDAR" },
    { id: "pro", name: "TIER 4 · PRO", color: "#ef4444", desc: "ATTI wind drift, Night SAR & full crosswind certification" }
  ];

  // 12 Progressive Missions (Beginner -> Pro)
  const MISSIONS = [
    // --- TIER 1: BEGINNER ---
    {
      id: "l1_hover",
      code: "L1",
      tier: "beginner",
      title: "First Hover & Touchdown",
      timeLimit: 120,
      scenario: "helipad",
      drone: "mavic3t",
      timeOfDay: "day",
      weather: "clear",
      wind: 1.0,
      flightMode: "normal",
      realSkill: "Throttle control, steady hover, and gentle vertical touchdown",
      desc: "Take off (T), hold steady between 3–10m AGL above Helipad for 6s, then land within 3.5m.",
      objectives: [
        { id: "takeoff", type: "takeoff", label: "Take off above 3m AGL" },
        { id: "hover", type: "hover", label: "Hold steady hover (6s)", targetSec: 6, x: 0, z: 0, radius: 7, minAlt: 2.5, maxAlt: 12 },
        { id: "land", type: "land", label: "Land on Helipad (<3.5m)", x: 0, z: 0, radius: 3.5 }
      ]
    },
    {
      id: "l2_box",
      code: "L2",
      tier: "beginner",
      title: "4-Corner Box Pattern",
      timeLimit: 150,
      scenario: "helipad",
      drone: "mavic3t",
      timeOfDay: "day",
      weather: "clear",
      wind: 1.5,
      flightMode: "normal",
      realSkill: "Pitch/roll coordination and maintaining constant altitude",
      desc: "Fly through all 4 glowing sky gates around the helipad at ~10m AGL.",
      objectives: [
        { id: "g1", type: "visit", label: "Gate N (0, -24)", x: 0, y: 10, z: -24, radius: 6.5 },
        { id: "g2", type: "visit", label: "Gate E (24, 0)", x: 24, y: 10, z: 0, radius: 6.5 },
        { id: "g3", type: "visit", label: "Gate S (0, 24)", x: 0, y: 10, z: 24, radius: 6.5 },
        { id: "g4", type: "visit", label: "Gate W (-24, 0)", x: -24, y: 10, z: 0, radius: 6.5 }
      ]
    },
    {
      id: "l3_camera",
      code: "L3",
      tier: "beginner",
      title: "Gimbal & Photo Basics",
      timeLimit: 150,
      scenario: "solar",
      drone: "mavic3e",
      timeOfDay: "day",
      weather: "clear",
      wind: 1.5,
      flightMode: "cine",
      realSkill: "Smooth C-Mode framing, gimbal tilt (Q/E), and shutter discipline",
      desc: "Tilt your gimbal down toward the Solar Farm and capture 3 clean snapshots (F).",
      objectives: [
        { id: "tilt", type: "gimbal", label: "Tilt gimbal below -25° (E)", maxPitch: -25 },
        { id: "ph", type: "photo_count", label: "Capture 3 photos (F)", count: 3 }
      ]
    },

    // --- TIER 2: INTERMEDIATE ---
    {
      id: "l4_rth",
      code: "L4",
      tier: "intermediate",
      title: "Automated RTH Recovery",
      timeLimit: 160,
      scenario: "helipad",
      drone: "mavic3t",
      timeOfDay: "day",
      weather: "clear",
      wind: 2.5,
      flightMode: "normal",
      realSkill: "Verifying RTH altitude and safely executing automated return",
      desc: "Fly at least 48m away from Home, then press RTH (H) and let it land on the helipad.",
      objectives: [
        { id: "far", type: "dist_min", label: "Fly ≥48m from Home", minDist: 48 },
        { id: "rth_on", type: "trigger_rth", label: "Activate RTH (H)" },
        { id: "land", type: "land", label: "Complete landing (<4m)", x: 0, z: 0, radius: 4.0 }
      ]
    },
    {
      id: "l5_survey",
      code: "L5",
      tier: "intermediate",
      title: "Solar Mapping Grid",
      timeLimit: 210,
      scenario: "solar",
      drone: "mavic3e",
      timeOfDay: "day",
      weather: "clear",
      wind: 3.0,
      flightMode: "normal",
      realSkill: "Planning nadir mapping lines and checking GSD overlap",
      desc: "Open ▦ SURVEY or 🗺 MAP, create at least 4 waypoints, and fly/capture 4 images.",
      objectives: [
        { id: "wps", type: "wp_count", label: "Create ≥4 waypoints", count: 4 },
        { id: "ph", type: "photo_count", label: "Capture ≥4 photos (F/Auto)", count: 4 }
      ]
    },
    {
      id: "l6_poi",
      code: "L6",
      tier: "intermediate",
      title: "Crane 360° POI Orbit",
      timeLimit: 160,
      scenario: "helipad",
      drone: "mavic3t",
      timeOfDay: "golden",
      weather: "clear",
      wind: 3.0,
      flightMode: "cine",
      realSkill: "Structural inspection orbits while keeping sensor locked on target",
      desc: "Fly near the Tower Crane (0, -68), lock POI Orbit (J), and take 2 photos.",
      objectives: [
        { id: "near", type: "visit", label: "Reach Tower Crane", x: 0, y: 22, z: -68, radius: 24 },
        { id: "poi", type: "use_poi", label: "Activate POI Orbit (J)" },
        { id: "ph", type: "photo_count", label: "Take 2 inspection photos", count: 2 }
      ]
    },

    // --- TIER 3: ADVANCED ---
    {
      id: "l7_solar_ir",
      code: "L7",
      tier: "advanced",
      title: "Thermal Solar Fault Hunt",
      timeLimit: 180,
      scenario: "solar",
      drone: "mavic3t",
      timeOfDay: "day",
      weather: "clear",
      wind: 3.5,
      flightMode: "normal",
      realSkill: "Diagnosing PV hotspots with Ironbow/Split IR and dropping GPS pins",
      desc: "Switch to Thermal (3) or Split (4) and mark both solar faults with AR PinPoint (B)!",
      objectives: [
        { id: "ir", type: "use_thermal", label: "Enable Thermal / Split (3/4)" },
        { id: "f1", type: "pin_near", label: "Pin Hot Cell Fault (92°C)", x: -55 + 3 * 6.8, z: -58 + 1 * 8.2, radius: 13 },
        { id: "f2", type: "pin_near", label: "Pin String Overheat (78°C)", x: -55 + 1 * 6.8, z: -58 + 2 * 8.2, radius: 13 }
      ]
    },
    {
      id: "l8_substation",
      code: "L8",
      tier: "advanced",
      title: "HV Substation Audit",
      timeLimit: 180,
      scenario: "substation",
      drone: "m30t",
      timeOfDay: "golden",
      weather: "clear",
      wind: 4.0,
      flightMode: "normal",
      realSkill: "Using LRF standoff ranging near high-voltage assets safely",
      desc: "Enable Laser Rangefinder (L) on M30T and PinPoint (B) both transformers from safe range.",
      objectives: [
        { id: "lrf", type: "use_lrf", label: "Enable LRF (L)" },
        { id: "t1", type: "pin_near", label: "Pin Overheated XFMR (86°C)", x: 34, z: -40, radius: 13 },
        { id: "t2", type: "pin_near", label: "Pin Transformer #2 (51°C)", x: 49, z: -40, radius: 13 }
      ]
    },
    {
      id: "l9_lidar",
      code: "L9",
      tier: "advanced",
      title: "Roof LiDAR L2 Scan",
      timeLimit: 200,
      scenario: "helipad",
      drone: "m350rtk",
      timeOfDay: "overcast",
      weather: "clear",
      wind: 4.5,
      flightMode: "normal",
      realSkill: "Terrain Following clearance and 3D point-cloud scanning",
      desc: "Enable Terrain Follow (TF) and LiDAR L2 (O), fly to the Warehouse, and collect ≥400 points.",
      objectives: [
        { id: "tf", type: "use_tf", label: "Enable Terrain Follow (TF)" },
        { id: "wh", type: "visit", label: "Reach Warehouse Roof", x: -40, y: 20, z: 35, radius: 22 },
        { id: "ld", type: "lidar_pts", label: "Collect ≥400 LiDAR points", count: 400 }
      ]
    },

    // --- TIER 4: PRO ---
    {
      id: "l10_atti",
      code: "L10",
      tier: "pro",
      title: "ATTI GPS-Denied Drift",
      timeLimit: 180,
      scenario: "helipad",
      drone: "mavic3t",
      timeOfDay: "overcast",
      weather: "clear",
      wind: 6.5,
      flightMode: "atti",
      realSkill: "Emergency manual attitude flight with wind drift compensation",
      desc: "Stay in ATTI Mode (no GPS hold!), pass the road gate (0, -28), and land back on Helipad (<3.8m).",
      objectives: [
        { id: "gate", type: "visit", label: "Pass Road Gate (ATTI)", x: 0, y: 8, z: -28, radius: 8.5 },
        { id: "land", type: "land", label: "Land on Helipad (<3.8m)", x: 0, z: 0, radius: 3.8 }
      ]
    },
    {
      id: "l11_night_sar",
      code: "L11",
      tier: "pro",
      title: "Night SAR Thermal Rescue",
      timeLimit: 240,
      scenario: "sar",
      drone: "m30t",
      timeOfDay: "night",
      weather: "clear",
      wind: 5.5,
      flightMode: "normal",
      realSkill: "Coordinating Spotlight + IR Thermal search in low-light ops",
      desc: "Use Thermal (3) & Spotlight (U) at night to PinPoint both hikers and the campfire.",
      objectives: [
        { id: "sl", type: "use_spotlight", label: "Turn on Spotlight (U)" },
        { id: "h1", type: "pin_near", label: "Pin Person #1 (37°C)", x: 47, z: 45, radius: 13 },
        { id: "h2", type: "pin_near", label: "Pin Person #2 (37°C)", x: 53, z: 39, radius: 13 },
        { id: "fi", type: "pin_near", label: "Pin Campfire (145°C)", x: 49.5, z: 43, radius: 13 }
      ]
    },
    {
      id: "l12_pro_exam",
      code: "L12",
      tier: "pro",
      title: "Pro Certification Flight",
      timeLimit: 300,
      scenario: "helipad",
      drone: "m350rtk",
      timeOfDay: "dusk",
      weather: "rain",
      wind: 10.0,
      flightMode: "normal",
      realSkill: "End-to-end enterprise mission in heavy rain crosswind with precision return",
      desc: "In 10 m/s rain: Pin Solar Fault #1, Pin Overheated XFMR, avoid NFZ, and land on Helipad (<2.8m)!",
      objectives: [
        { id: "sf", type: "pin_near", label: "Pin Solar Fault #1", x: -55 + 3 * 6.8, z: -58 + 1 * 8.2, radius: 14 },
        { id: "xf", type: "pin_near", label: "Pin Overheated XFMR", x: 34, z: -40, radius: 14 },
        { id: "land", type: "land", label: "Precision Land (<2.8m)", x: 0, z: 0, radius: 2.8 }
      ]
    }
  ];

  function loadProgress() {
    try {
      const raw = localStorage.getItem(STORAGE_KEY);
      return raw ? JSON.parse(raw) : {};
    } catch (_) {
      return {};
    }
  }

  function saveProgress(prog) {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(prog));
    } catch (_) {}
  }

  function recordResult(missionId, stars, score) {
    const prog = loadProgress();
    const prev = prog[missionId] || { stars: 0, bestScore: 0, passed: false };
    prog[missionId] = {
      stars: Math.max(prev.stars, stars),
      bestScore: Math.max(prev.bestScore, score),
      passed: true
    };
    saveProgress(prog);
    return prog;
  }

  function getReadinessSummary() {
    const prog = loadProgress();
    let passed = 0, totalStars = 0;
    MISSIONS.forEach((m) => {
      if (prog[m.id] && prog[m.id].passed) {
        passed++;
        totalStars += prog[m.id].stars || 0;
      }
    });
    return {
      passed,
      total: MISSIONS.length,
      stars: totalStars,
      maxStars: MISSIONS.length * 3,
      pct: Math.round((passed / MISSIONS.length) * 100),
      progress: prog
    };
  }

  window.ENT_ACADEMY = {
    TIERS,
    MISSIONS,
    loadProgress,
    recordResult,
    getReadinessSummary
  };
})();

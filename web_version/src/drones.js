(function () {
  "use strict";

  const DRONE_SPECS = {
    mavic3: {
      id: "mavic3",
      name: "MAVIC 3",
      tag: "Cinema / Survey",
      massKg: 0.895,
      scale: 1.0,
      hasThermal: false,
      hasRtk: false,
      hasLrf: false,
      lrfMaxM: 0,
      mappingSensor: "4/3 CMOS Hasselblad",
      maxZoom: 28,
      baseFov: 62,
      batteryMin: 46,
      cells: 4,
      fullCellV: 4.35,
      emptyCellV: 3.35,
      internalRes: 0.045,
      windResist: 12.0,
      maxSpeed: { cine: 5, normal: 15, sport: 21, atti: 21 },
      maxAscent: { cine: 3, normal: 6, sport: 8, atti: 8 },
      maxDescent: { cine: 2.5, normal: 5, sport: 6, atti: 6 },
      maxYawRate: { cine: 45, normal: 90, sport: 130, atti: 110 },
      maxTiltDeg: { cine: 15, normal: 30, sport: 40, atti: 35 },
      accel: { cine: 3.5, normal: 7.5, sport: 11.5, atti: 6.5 },
      rthAlt: 40,
      radius: 0.35,
      bodyColor: 0x5c646d,
      trimColor: 0x9ca3af,
      accentColor: 0x334155,
      ledFront: 0xef4444,
      ledRear: 0x22c55e,
      armLength: 0.56,
      propRadius: 0.30,
      skids: false,
      rtkAntennas: false,
      dualRtk: false,
      dualBattery: false,
      lidarPuck: false,
      gimbalOffset: new THREE.Vector3(0, -0.09, -0.32),
      chaseOffset: new THREE.Vector3(0, 1.45, 3.6)
    },
    mavic3e: {
      id: "mavic3e",
      name: "MAVIC 3E",
      tag: "Enterprise Mapping",
      massKg: 0.915,
      scale: 1.03,
      hasThermal: false,
      hasRtk: true,
      hasLrf: false,
      lrfMaxM: 0,
      mappingSensor: "4/3 CMOS Mech Shutter",
      maxZoom: 56,
      baseFov: 60,
      batteryMin: 45,
      cells: 4,
      fullCellV: 4.35,
      emptyCellV: 3.35,
      internalRes: 0.044,
      windResist: 12.0,
      maxSpeed: { cine: 5, normal: 15, sport: 21, atti: 21 },
      maxAscent: { cine: 3, normal: 6, sport: 8, atti: 8 },
      maxDescent: { cine: 2.5, normal: 5, sport: 6, atti: 6 },
      maxYawRate: { cine: 45, normal: 90, sport: 130, atti: 110 },
      maxTiltDeg: { cine: 15, normal: 30, sport: 40, atti: 35 },
      accel: { cine: 3.5, normal: 7.5, sport: 11.2, atti: 6.5 },
      rthAlt: 40,
      radius: 0.36,
      bodyColor: 0x4b5563,
      trimColor: 0xe5e7eb,
      accentColor: 0x0ea5e9,
      ledFront: 0xef4444,
      ledRear: 0x22c55e,
      armLength: 0.57,
      propRadius: 0.305,
      skids: false,
      rtkAntennas: true,
      dualRtk: false,
      dualBattery: false,
      lidarPuck: false,
      gimbalOffset: new THREE.Vector3(0, -0.09, -0.33),
      chaseOffset: new THREE.Vector3(0, 1.5, 3.7)
    },
    mavic3t: {
      id: "mavic3t",
      name: "MAVIC 3T",
      tag: "Enterprise Thermal",
      massKg: 0.920,
      scale: 1.05,
      hasThermal: true,
      hasRtk: true,
      hasLrf: false,
      lrfMaxM: 0,
      thermalRes: "640×512",
      mappingSensor: "Wide + Tele + IR",
      maxZoom: 56,
      baseFov: 60,
      batteryMin: 45,
      cells: 4,
      fullCellV: 4.35,
      emptyCellV: 3.35,
      internalRes: 0.044,
      windResist: 12.0,
      maxSpeed: { cine: 5, normal: 15, sport: 21, atti: 21 },
      maxAscent: { cine: 3, normal: 6, sport: 8, atti: 8 },
      maxDescent: { cine: 2.5, normal: 5, sport: 6, atti: 6 },
      maxYawRate: { cine: 45, normal: 90, sport: 130, atti: 110 },
      maxTiltDeg: { cine: 15, normal: 30, sport: 40, atti: 35 },
      accel: { cine: 3.5, normal: 7.5, sport: 11.0, atti: 6.5 },
      rthAlt: 40,
      radius: 0.36,
      bodyColor: 0x4e555e,
      trimColor: 0xfb923c,
      accentColor: 0xf97316,
      ledFront: 0xef4444,
      ledRear: 0x22c55e,
      armLength: 0.58,
      propRadius: 0.31,
      skids: false,
      rtkAntennas: true,
      dualRtk: false,
      dualBattery: false,
      lidarPuck: false,
      gimbalOffset: new THREE.Vector3(0, -0.09, -0.34),
      chaseOffset: new THREE.Vector3(0, 1.5, 3.8)
    },
    m30t: {
      id: "m30t",
      name: "MATRICE 30T",
      tag: "Compact Flagship IR + LRF",
      massKg: 3.77,
      scale: 1.32,
      hasThermal: true,
      hasRtk: true,
      hasLrf: true,
      lrfMaxM: 1200,
      thermalRes: "640×512",
      mappingSensor: "Wide + 200× + IR + LRF",
      maxZoom: 200,
      baseFov: 58,
      batteryMin: 41,
      cells: 6,
      fullCellV: 4.35,
      emptyCellV: 3.35,
      internalRes: 0.055,
      windResist: 15.0,
      maxSpeed: { cine: 6, normal: 16, sport: 23, atti: 23 },
      maxAscent: { cine: 3, normal: 6, sport: 6, atti: 6 },
      maxDescent: { cine: 2.5, normal: 5, sport: 7, atti: 7 },
      maxYawRate: { cine: 40, normal: 85, sport: 115, atti: 100 },
      maxTiltDeg: { cine: 15, normal: 30, sport: 38, atti: 32 },
      accel: { cine: 3.0, normal: 6.5, sport: 9.8, atti: 5.5 },
      rthAlt: 45,
      radius: 0.54,
      bodyColor: 0x2c333b,
      trimColor: 0xf59e0b,
      accentColor: 0x1e293b,
      ledFront: 0xef4444,
      ledRear: 0x22c55e,
      armLength: 0.74,
      propRadius: 0.39,
      skids: true,
      rtkAntennas: true,
      dualRtk: true,
      dualBattery: true,
      lidarPuck: false,
      gimbalOffset: new THREE.Vector3(0, -0.17, -0.34),
      chaseOffset: new THREE.Vector3(0, 1.9, 4.6)
    },
    m350rtk: {
      id: "m350rtk",
      name: "MATRICE 350 RTK",
      tag: "Heavy Industrial Flagship",
      massKg: 6.47,
      scale: 1.65,
      hasThermal: true,
      hasRtk: true,
      hasLrf: true,
      lrfMaxM: 1800,
      thermalRes: "1280×1024",
      mappingSensor: "H30T + L2 LiDAR",
      maxZoom: 200,
      baseFov: 58,
      batteryMin: 55,
      cells: 12,
      fullCellV: 4.30,
      emptyCellV: 3.30,
      internalRes: 0.085,
      windResist: 15.0,
      maxSpeed: { cine: 6, normal: 17, sport: 23, atti: 23 },
      maxAscent: { cine: 3, normal: 6, sport: 6, atti: 6 },
      maxDescent: { cine: 2.5, normal: 5, sport: 7, atti: 7 },
      maxYawRate: { cine: 35, normal: 75, sport: 105, atti: 90 },
      maxTiltDeg: { cine: 14, normal: 28, sport: 35, atti: 30 },
      accel: { cine: 2.6, normal: 5.8, sport: 8.5, atti: 5.0 },
      rthAlt: 50,
      radius: 0.72,
      bodyColor: 0x1a2027,
      trimColor: 0x38bdf8,
      accentColor: 0x0f172a,
      ledFront: 0xef4444,
      ledRear: 0x22c55e,
      armLength: 0.94,
      propRadius: 0.49,
      skids: true,
      rtkAntennas: true,
      dualRtk: true,
      dualBattery: true,
      lidarPuck: true,
      gimbalOffset: new THREE.Vector3(0, -0.25, -0.26),
      chaseOffset: new THREE.Vector3(0, 2.35, 5.8)
    }
  };

  function buildDroneModel(spec) {
    const root = new THREE.Group();
    const tiltGroup = new THREE.Group();
    const bodyContainer = new THREE.Group();
    tiltGroup.add(bodyContainer);
    root.add(tiltGroup);

    const bodyMat = new THREE.MeshStandardMaterial({
      color: spec.bodyColor, roughness: 0.34, metalness: 0.48
    });
    const darkMat = new THREE.MeshStandardMaterial({
      color: 0x101419, roughness: 0.46, metalness: 0.52
    });
    const trimMat = new THREE.MeshStandardMaterial({
      color: spec.trimColor, roughness: 0.24, metalness: 0.62
    });
    const glassMat = new THREE.MeshStandardMaterial({
      color: 0x061326, roughness: 0.04, metalness: 0.96
    });
    const ventMat = new THREE.MeshStandardMaterial({
      color: 0x090c10, roughness: 0.85, metalness: 0.2
    });
    const propMat = new THREE.MeshStandardMaterial({
      color: 0x16191f, roughness: 0.38, metalness: 0.3, transparent: true, opacity: 0.88
    });

    // Core fuselage
    const hullW = spec.skids ? (spec.id === "m30t" ? 0.44 : 0.58) : 0.27;
    const hullH = spec.skids ? (spec.id === "m30t" ? 0.18 : 0.22) : 0.14;
    const hullL = spec.skids ? (spec.id === "m30t" ? 0.52 : 0.66) : 0.52;

    const hull = new THREE.Mesh(
      THREE.RoundedBoxGeometry
        ? new THREE.RoundedBoxGeometry(hullW, hullH, hullL, 3, Math.min(hullW, hullH) * 0.24)
        : new THREE.BoxGeometry(hullW, hullH, hullL),
      bodyMat
    );
    hull.castShadow = true;
    bodyContainer.add(hull);

    // Tapered nose cone
    const nose = new THREE.Mesh(
      THREE.RoundedBoxGeometry
        ? new THREE.RoundedBoxGeometry(hullW * 0.82, hullH * 0.72, hullL * 0.26, 2, hullH * 0.16)
        : new THREE.BoxGeometry(hullW * 0.82, hullH * 0.72, hullL * 0.26),
      bodyMat
    );
    nose.position.set(0, -hullH * 0.08, -hullL * 0.56);
    bodyContainer.add(nose);

    // Front stereo obstacle vision sensors (dual glossy lenses!)
    [-hullW * 0.26, hullW * 0.26].forEach((ox) => {
      const eye = new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.022, 0.03, 10), glassMat);
      eye.rotation.x = Math.PI / 2;
      eye.position.set(ox, hullH * 0.16, -hullL * 0.69);
      bodyContainer.add(eye);
    });

    // Side recessed cooling vents
    [-hullW * 0.505, hullW * 0.505].forEach((vx) => {
      for (let i = 0; i < 3; i++) {
        const slot = new THREE.Mesh(new THREE.BoxGeometry(0.015, 0.02, 0.12), ventMat);
        slot.position.set(vx, (i - 1) * 0.035, 0.02);
        bodyContainer.add(slot);
      }
    });

    // Top cowling + Dual hot-swap battery packs on M30T/M350
    if (spec.dualBattery) {
      [-hullW * 0.24, hullW * 0.24].forEach((bx) => {
        const pack = new THREE.Mesh(
          THREE.RoundedBoxGeometry
            ? new THREE.RoundedBoxGeometry(hullW * 0.36, hullH * 0.52, hullL * 0.68, 2, 0.025)
            : new THREE.BoxGeometry(hullW * 0.36, hullH * 0.52, hullL * 0.68),
          darkMat
        );
        pack.position.set(bx, hullH * 0.62, hullL * 0.14);
        bodyContainer.add(pack);
        const strip = new THREE.Mesh(
          new THREE.BoxGeometry(hullW * 0.30, 0.018, 0.04),
          trimMat
        );
        strip.position.set(bx, hullH * 0.89, hullL * 0.36);
        bodyContainer.add(strip);
      });
    } else {
      const topCap = new THREE.Mesh(
        THREE.RoundedBoxGeometry
          ? new THREE.RoundedBoxGeometry(hullW * 0.78, hullH * 0.36, hullL * 0.72, 2, 0.022)
          : new THREE.BoxGeometry(hullW * 0.78, hullH * 0.36, hullL * 0.72),
        bodyMat
      );
      topCap.position.set(0, hullH * 0.62, 0.04);
      bodyContainer.add(topCap);
    }

    // Nose enterprise trim stripe
    const stripe = new THREE.Mesh(
      new THREE.BoxGeometry(hullW * 0.86, 0.026, 0.055),
      trimMat
    );
    stripe.position.set(0, hullH * 0.34, -hullL * 0.52);
    bodyContainer.add(stripe);

    // RTK GNSS mushroom antennas
    if (spec.rtkAntennas) {
      const antOffsets = spec.dualRtk
        ? [[-hullW * 0.42, hullH * 1.15, hullL * 0.32], [hullW * 0.42, hullH * 1.15, hullL * 0.32]]
        : [[0, hullH * 1.1, 0.08]];
      antOffsets.forEach(([ax, ay, az]) => {
        const stem = new THREE.Mesh(new THREE.CylinderGeometry(0.015, 0.015, 0.13, 6), darkMat);
        stem.position.set(ax, ay - 0.065, az);
        bodyContainer.add(stem);
        const cap = new THREE.Mesh(
          new THREE.CylinderGeometry(0.046, 0.038, 0.032, 12),
          new THREE.MeshStandardMaterial({ color: 0xe5e7eb, roughness: 0.25 })
        );
        cap.position.set(ax, ay + 0.01, az);
        bodyContainer.add(cap);
      });
    }

    // Optional LiDAR L2 side puck on M350 RTK
    if (spec.lidarPuck) {
      const puck = new THREE.Mesh(
        new THREE.CylinderGeometry(0.07, 0.075, 0.09, 12),
        darkMat
      );
      puck.position.set(0.22, -hullH * 0.92, -0.18);
      bodyContainer.add(puck);
      const windowRing = new THREE.Mesh(
        new THREE.CylinderGeometry(0.072, 0.072, 0.03, 12),
        glassMat
      );
      windowRing.position.set(0.22, -hullH * 0.92, -0.18);
      bodyContainer.add(windowRing);
    }

    // Landing skids (M30T / M350 RTK)
    if (spec.skids) {
      const skidX = spec.id === "m30t" ? 0.26 : 0.36;
      const skidY = spec.id === "m30t" ? -0.32 : -0.46;
      const skidL = spec.id === "m30t" ? 0.72 : 0.98;
      [-skidX, skidX].forEach((sx) => {
        const bar = new THREE.Mesh(new THREE.CylinderGeometry(0.022, 0.022, skidL, 8), darkMat);
        bar.rotation.x = Math.PI / 2;
        bar.position.set(sx, skidY, 0);
        bodyContainer.add(bar);

        [-skidL * 0.24, skidL * 0.24].forEach((sz) => {
          const strut = new THREE.Mesh(new THREE.CylinderGeometry(0.017, 0.017, Math.abs(skidY) - 0.06, 6), darkMat);
          strut.position.set(sx * 0.80, skidY * 0.52, sz);
          strut.rotation.z = sx > 0 ? 0.28 : -0.28;
          bodyContainer.add(strut);
        });
      });
    }

    // Arms + Articulated Hinges + Motors + Props + Nav LEDs
    const rotors = [];
    const angles = [-Math.PI / 4, Math.PI / 4, (3 * Math.PI) / 4, (-3 * Math.PI) / 4];
    const armLen = spec.armLength;

    angles.forEach((ang, idx) => {
      const mx = Math.sin(ang) * armLen;
      const mz = -Math.cos(ang) * armLen;
      const isFront = mz < 0;

      // Folding hinge collar
      const hinge = new THREE.Mesh(
        new THREE.CylinderGeometry(spec.skids ? 0.048 : 0.032, spec.skids ? 0.048 : 0.032, spec.skids ? 0.07 : 0.048, 8),
        darkMat
      );
      hinge.position.set(mx * 0.30, 0.02, mz * 0.30);
      bodyContainer.add(hinge);

      const armGeo = new THREE.BoxGeometry(spec.skids ? 0.06 : 0.042, spec.skids ? 0.05 : 0.032, armLen);
      const arm = new THREE.Mesh(armGeo, bodyMat);
      arm.position.set(mx * 0.5, 0.02, mz * 0.5);
      arm.lookAt(new THREE.Vector3(mx, 0.02, mz));
      bodyContainer.add(arm);

      const motor = new THREE.Mesh(
        new THREE.CylinderGeometry(spec.skids ? 0.08 : 0.05, spec.skids ? 0.086 : 0.055, spec.skids ? 0.095 : 0.062, 12),
        darkMat
      );
      motor.position.set(mx, 0.05, mz);
      bodyContainer.add(motor);

      const bellCap = new THREE.Mesh(
        new THREE.CylinderGeometry(spec.skids ? 0.065 : 0.038, spec.skids ? 0.065 : 0.038, 0.015, 10),
        trimMat
      );
      bellCap.position.set(mx, 0.10, mz);
      bodyContainer.add(bellCap);

      const rotor = new THREE.Group();
      rotor.position.set(mx, 0.108, mz);
      const bladeW = spec.skids ? 0.056 : 0.036;
      const blade1 = new THREE.Mesh(new THREE.BoxGeometry(spec.propRadius * 2, 0.008, bladeW), propMat);
      const blade2 = new THREE.Mesh(new THREE.BoxGeometry(spec.propRadius * 2, 0.008, bladeW), propMat);
      blade2.rotation.y = Math.PI / 2;
      rotor.add(blade1, blade2);

      // Tip markings (high-vis safety tips)
      [-spec.propRadius * 0.88, spec.propRadius * 0.88].forEach((tx) => {
        const tip = new THREE.Mesh(new THREE.BoxGeometry(0.05, 0.01, bladeW + 0.002), trimMat);
        tip.position.x = tx;
        rotor.add(tip);
      });

      const disc = new THREE.Mesh(
        new THREE.CircleGeometry(spec.propRadius, 20),
        new THREE.MeshBasicMaterial({ color: 0x0f172a, transparent: true, opacity: 0.22, side: THREE.DoubleSide })
      );
      disc.rotation.x = -Math.PI / 2;
      rotor.add(disc);

      bodyContainer.add(rotor);
      rotors.push({ group: rotor, disc: disc, dir: idx % 2 === 0 ? 1 : -1 });

      const ledColor = isFront ? spec.ledFront : spec.ledRear;
      const led = new THREE.Mesh(
        new THREE.SphereGeometry(spec.skids ? 0.028 : 0.018, 6, 6),
        new THREE.MeshBasicMaterial({ color: ledColor })
      );
      led.position.set(mx, -0.015, mz);
      bodyContainer.add(led);

      const ledHalo = new THREE.Mesh(
        new THREE.SphereGeometry(spec.skids ? 0.068 : 0.046, 8, 8),
        new THREE.MeshBasicMaterial({
          color: ledColor,
          transparent: true,
          opacity: 0.32,
          blending: THREE.AdditiveBlending,
          depthWrite: false
        })
      );
      ledHalo.position.set(mx, -0.015, mz);
      bodyContainer.add(ledHalo);
    });

    // Multi-sensor gimbal turret
    const gimbalPivot = new THREE.Group();
    gimbalPivot.position.copy(spec.gimbalOffset);
    root.add(gimbalPivot);

    const camHousing = new THREE.Mesh(
      THREE.RoundedBoxGeometry
        ? new THREE.RoundedBoxGeometry(spec.skids ? 0.24 : 0.14, spec.skids ? 0.18 : 0.10, spec.skids ? 0.22 : 0.13, 2, 0.02)
        : new THREE.BoxGeometry(spec.skids ? 0.24 : 0.14, spec.skids ? 0.18 : 0.10, spec.skids ? 0.22 : 0.13),
      darkMat
    );
    gimbalPivot.add(camHousing);

    const lensMain = new THREE.Mesh(new THREE.CylinderGeometry(0.036, 0.036, 0.045, 12), glassMat);
    lensMain.rotation.x = Math.PI / 2;
    lensMain.position.set(spec.hasThermal ? -0.036 : 0, 0, -0.088);
    gimbalPivot.add(lensMain);

    if (spec.hasThermal) {
      const lensIr = new THREE.Mesh(
        new THREE.CylinderGeometry(0.024, 0.024, 0.045, 10),
        new THREE.MeshStandardMaterial({ color: 0x451a03, roughness: 0.18, metalness: 0.85 })
      );
      lensIr.rotation.x = Math.PI / 2;
      lensIr.position.set(0.04, 0.01, -0.088);
      gimbalPivot.add(lensIr);
    }
    if (spec.hasLrf) {
      const lrfLens = new THREE.Mesh(
        new THREE.BoxGeometry(0.042, 0.025, 0.04),
        new THREE.MeshBasicMaterial({ color: 0x38bdf8 })
      );
      lrfLens.position.set(0.04, -0.038, -0.095);
      gimbalPivot.add(lrfLens);
    }

    // Anti-collision strobe with soft additive glow
    const strobe = new THREE.Group();
    strobe.position.set(0, hullH * 0.95, spec.skids ? -0.08 : -0.12);
    const strobeCore = new THREE.Mesh(
      new THREE.SphereGeometry(spec.skids ? 0.032 : 0.022, 6, 6),
      new THREE.MeshBasicMaterial({ color: 0xffffff })
    );
    const strobeGlow = new THREE.Mesh(
      new THREE.SphereGeometry(spec.skids ? 0.11 : 0.08, 8, 8),
      new THREE.MeshBasicMaterial({
        color: 0xe0f2fe,
        transparent: true,
        opacity: 0.45,
        blending: THREE.AdditiveBlending,
        depthWrite: false
      })
    );
    strobe.add(strobeCore, strobeGlow);
    tiltGroup.add(strobe);

    return {
      root,
      tiltGroup,
      bodyContainer,
      gimbalPivot,
      rotors,
      strobe,
      customMesh: null
    };
  }

  // Attach user-loaded GLB model to replace parametric hull
  function attachCustomGlb(model, gltfScene, spec) {
    // Normalize scale so drone fits aircraft radius
    const box = new THREE.Box3().setFromObject(gltfScene);
    const size = new THREE.Vector3();
    box.getSize(size);
    const maxDim = Math.max(size.x, size.y, size.z, 0.01);
    const targetSize = spec.radius * 3.0;
    gltfScene.scale.setScalar(targetSize / maxDim);
    const center = new THREE.Vector3();
    box.getCenter(center);
    gltfScene.position.sub(center.multiplyScalar(targetSize / maxDim));

    model.bodyContainer.visible = false;
    if (model.customMesh) model.tiltGroup.remove(model.customMesh);
    model.customMesh = gltfScene;
    model.tiltGroup.add(gltfScene);
  }

  window.DRONE_SPECS = DRONE_SPECS;
  window.buildDroneModel = buildDroneModel;
  window.attachCustomGlb = attachCustomGlb;
})();

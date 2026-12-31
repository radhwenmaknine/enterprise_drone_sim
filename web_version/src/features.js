(function () {
  "use strict";

  // ---------------------------------------------------------------------------
  // Synthesized DJI RC / Pilot 2 Sound Effects (100% offline Web Audio API)
  // ---------------------------------------------------------------------------
  function createSoundFx() {
    let ctx = null;
    let enabled = true;
    let lastBeepAt = 0;
    let lastSpokeAt = 0;

    function speak(text) {
      if (!enabled || !window.speechSynthesis) return;
      const now = performance.now();
      if (now - lastSpokeAt < 1800) return;
      lastSpokeAt = now;
      try {
        window.speechSynthesis.cancel();
        const u = new SpeechSynthesisUtterance(text);
        if (window.ENT_I18N && window.ENT_I18N.getSpeechLang) {
          u.lang = window.ENT_I18N.getSpeechLang();
        }
        u.rate = 1.06;
        u.pitch = 1.0;
        u.volume = 0.72;
        window.speechSynthesis.speak(u);
      } catch (_) {}
    }

    function ensureCtx() {
      if (!enabled) return null;
      if (!ctx) {
        const AC = window.AudioContext || window.webkitAudioContext;
        if (!AC) return null;
        ctx = new AC();
      }
      if (ctx.state === "suspended") {
        ctx.resume().catch(() => {});
      }
      return ctx;
    }

    function tone(freq, dur, vol, type, delay) {
      const c = ensureCtx();
      if (!c) return;
      const now = c.currentTime + (delay || 0);
      const osc = c.createOscillator();
      const gain = c.createGain();
      osc.type = type || "sine";
      osc.frequency.setValueAtTime(freq, now);
      gain.gain.setValueAtTime(0.0001, now);
      gain.gain.linearRampToValueAtTime(vol || 0.04, now + 0.008);
      gain.gain.exponentialRampToValueAtTime(0.0001, now + dur);
      osc.connect(gain);
      gain.connect(c.destination);
      osc.start(now);
      osc.stop(now + dur + 0.02);
    }

    return {
      setEnabled: (v) => { enabled = !!v; if (!enabled && window.speechSynthesis) { try { window.speechSynthesis.cancel(); } catch (_) {} } },
      isEnabled: () => enabled,
      speak,
      click: () => tone(920, 0.045, 0.035, "triangle"),
      modeSwitch: () => { tone(660, 0.04, 0.035, "square"); tone(990, 0.055, 0.03, "sine", 0.045); },
      shutter: () => { tone(1400, 0.025, 0.045, "square"); tone(520, 0.05, 0.035, "triangle", 0.028); },
      pinDrop: () => { tone(880, 0.06, 0.04, "sine"); tone(1320, 0.09, 0.045, "sine", 0.06); },
      rthChime: () => { tone(784, 0.09, 0.045, "sine"); tone(659, 0.12, 0.045, "sine", 0.11); },
      lowBatt: () => { tone(520, 0.12, 0.055, "sawtooth"); tone(520, 0.12, 0.055, "sawtooth", 0.18); },
      success: () => { tone(523, 0.08, 0.045, "sine"); tone(659, 0.08, 0.045, "sine", 0.09); tone(784, 0.14, 0.05, "sine", 0.18); },
      tickProximity: (minDist, nowMs) => {
        if (!enabled || minDist > 8.5) return;
        const interval = minDist < 3.0 ? 220 : (minDist < 5.5 ? 480 : 900);
        if (nowMs - lastBeepAt >= interval) {
          lastBeepAt = nowMs;
          tone(minDist < 3.0 ? 1560 : 1080, 0.055, minDist < 3.0 ? 0.045 : 0.028, "sine");
        }
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Rain Particle System (falling streaks synced to live wind)
  // ---------------------------------------------------------------------------
  function createRainSystem(scene) {
    const count = 900;
    const positions = new Float32Array(count * 6);
    const seeds = new Float32Array(count * 3);
    for (let i = 0; i < count; i++) {
      seeds[i * 3] = (Math.random() - 0.5) * 90;
      seeds[i * 3 + 1] = Math.random() * 48;
      seeds[i * 3 + 2] = (Math.random() - 0.5) * 90;
    }
    const geo = new THREE.BufferGeometry();
    geo.setAttribute("position", new THREE.BufferAttribute(positions, 3));
    const mat = new THREE.LineBasicMaterial({
      color: 0xcbd5e1,
      transparent: true,
      opacity: 0.42
    });
    const mesh = new THREE.LineSegments(geo, mat);
    mesh.visible = false;
    mesh.frustumCulled = false;
    scene.add(mesh);

    return {
      mesh,
      setActive: (active) => { mesh.visible = active; },
      update: (dt, centerPos, windLive, windDir) => {
        if (!mesh.visible) return;
        const arr = geo.attributes.position.array;
        const wx = Math.cos(windDir || 0.9) * (windLive || 2) * 0.45;
        const wz = Math.sin(windDir || 0.9) * (windLive || 2) * 0.45;
        for (let i = 0; i < count; i++) {
          let rx = seeds[i * 3];
          let ry = seeds[i * 3 + 1] - 38 * dt;
          let rz = seeds[i * 3 + 2];
          if (ry < -4) {
            ry = 44;
            rx = (Math.random() - 0.5) * 90;
            rz = (Math.random() - 0.5) * 90;
          }
          rx += wx * dt * 2.5;
          rz += wz * dt * 2.5;
          if (rx > 45) rx = -45;
          if (rx < -45) rx = 45;
          if (rz > 45) rz = -45;
          if (rz < -45) rz = 45;
          seeds[i * 3] = rx;
          seeds[i * 3 + 1] = ry;
          seeds[i * 3 + 2] = rz;

          const idx = i * 6;
          const x = centerPos.x + rx;
          const y = Math.max(0, centerPos.y - 10 + ry);
          const z = centerPos.z + rz;
          arr[idx] = x; arr[idx + 1] = y; arr[idx + 2] = z;
          arr[idx + 3] = x + wx * 0.08; arr[idx + 4] = y + 1.45; arr[idx + 5] = z + wz * 0.08;
        }
        geo.attributes.position.needsUpdate = true;
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Prop-Wash Ground Dust Ring (below 3.5 m AGL)
  // ---------------------------------------------------------------------------
  function createPropWashDust(scene) {
    const group = new THREE.Group();
    const puffs = [];
    const mat = new THREE.MeshBasicMaterial({
      color: 0xd6d3d1,
      transparent: true,
      opacity: 0.28,
      depthWrite: false
    });
    for (let i = 0; i < 12; i++) {
      const m = new THREE.Mesh(new THREE.SphereGeometry(0.32, 6, 6), mat.clone());
      group.add(m);
      puffs.push({ mesh: m, angle: (i / 12) * Math.PI * 2, phase: i / 12 });
    }
    group.visible = false;
    scene.add(group);

    return {
      group,
      update: (elapsed, pos, altAgl, flying) => {
        const show = flying && altAgl < 3.6;
        group.visible = show;
        if (!show) return;
        const strength = Math.max(0, 1 - altAgl / 3.6);
        for (let i = 0; i < puffs.length; i++) {
          const p = puffs[i];
          const age = (p.phase + elapsed * 1.4) % 1;
          const rad = 0.7 + age * (2.6 + strength * 1.5);
          p.mesh.position.set(
            pos.x + Math.cos(p.angle + elapsed * 0.9) * rad,
            0.18 + Math.sin(age * Math.PI) * 0.45 * strength,
            pos.z + Math.sin(p.angle + elapsed * 0.9) * rad
          );
          p.mesh.scale.setScalar(0.5 + age * 1.8 * strength);
          p.mesh.material.opacity = 0.24 * (1 - age) * strength;
        }
      }
    };
  }

  // ---------------------------------------------------------------------------
  // Drone Gimbal Spotlight + Volumetric Cone (Night SAR / M30T / M350 RTK)
  // ---------------------------------------------------------------------------
  function createSpotlight(scene) {
    const light = new THREE.SpotLight(0xfffbe6, 0, 95, Math.PI / 6.2, 0.55, 1.1);
    const target = new THREE.Object3D();
    scene.add(light);
    scene.add(target);
    light.target = target;

    const coneGeo = new THREE.ConeGeometry(7.2, 24, 18, 1, true);
    coneGeo.translate(0, -12, 0);
    coneGeo.rotateX(-Math.PI / 2);
    const coneMat = new THREE.MeshBasicMaterial({
      color: 0xfef9c3,
      transparent: true,
      opacity: 0.09,
      side: THREE.DoubleSide,
      depthWrite: false,
      blending: THREE.AdditiveBlending
    });
    const cone = new THREE.Mesh(coneGeo, coneMat);
    cone.visible = false;
    scene.add(cone);

    let on = false;
    return {
      isOn: () => on,
      setOn: (v) => {
        on = !!v;
        light.intensity = on ? 4.8 : 0;
        cone.visible = on;
      },
      hideFx: (hidden) => {
        if (hidden) cone.visible = false;
        else cone.visible = on;
      },
      update: (pos, yaw, gimbalPitchDeg) => {
        if (!on) return;
        light.position.copy(pos);
        const dir = new THREE.Vector3(0, 0, -1).applyEuler(
          new THREE.Euler((gimbalPitchDeg * Math.PI) / 180, yaw, 0, "YXZ")
        );
        target.position.copy(pos).addScaledVector(dir, 30);
        cone.position.copy(pos);
        cone.lookAt(target.position);
      }
    };
  }

  // ---------------------------------------------------------------------------
  // M350 RTK LiDAR L2 Live Elevation Point-Cloud Scanner
  // ---------------------------------------------------------------------------
  function createLidarScanner(scene, targetMeshes) {
    const MAX_PTS = 4800;
    const positions = new Float32Array(MAX_PTS * 3);
    const colors = new Float32Array(MAX_PTS * 3);
    const geo = new THREE.BufferGeometry();
    geo.setAttribute("position", new THREE.BufferAttribute(positions, 3));
    geo.setAttribute("color", new THREE.BufferAttribute(colors, 3));
    geo.setDrawRange(0, 0);
    const mat = new THREE.PointsMaterial({
      size: 0.55,
      vertexColors: true,
      transparent: true,
      opacity: 0.92
    });
    const points = new THREE.Points(geo, mat);
    points.frustumCulled = false;
    points.visible = false;
    scene.add(points);

    const ray = new THREE.Raycaster();
    let count = 0;
    let cursor = 0;
    let active = false;
    let accum = 0;

    function heightColor(y, out) {
      const t = Math.max(0, Math.min(1, y / 22));
      if (t < 0.25) { out[0] = 0.1; out[1] = 0.45 + t * 2.0; out[2] = 0.95; }
      else if (t < 0.55) { out[0] = (t - 0.25) * 2.5; out[1] = 0.92; out[2] = 0.45 - (t - 0.25); }
      else if (t < 0.82) { out[0] = 0.98; out[1] = 0.88 - (t - 0.55) * 1.9; out[2] = 0.1; }
      else { out[0] = 1.0; out[1] = 0.22; out[2] = 0.22; }
    }

    const tmpC = [0, 0, 0];
    return {
      isActive: () => active,
      getPointCount: () => count,
      setActive: (v) => {
        active = !!v;
        points.visible = active;
      },
      clear: () => {
        count = 0;
        cursor = 0;
        geo.setDrawRange(0, 0);
      },
      update: (dt, pos, yaw) => {
        if (!active) return;
        accum += dt;
        if (accum < 0.08) return;
        accum = 0;
        for (let i = 0; i < 24; i++) {
          const az = yaw + (Math.random() - 0.5) * Math.PI * 1.1;
          const el = -0.35 - Math.random() * 1.15;
          const dir = new THREE.Vector3(
            -Math.sin(az) * Math.cos(el),
            Math.sin(el),
            -Math.cos(az) * Math.cos(el)
          ).normalize();
          ray.set(pos, dir);
          ray.far = 90;
          const hits = ray.intersectObjects(targetMeshes, false);
          if (hits.length > 0) {
            const p = hits[0].point;
            const i3 = cursor * 3;
            positions[i3] = p.x;
            positions[i3 + 1] = p.y + 0.12;
            positions[i3 + 2] = p.z;
            heightColor(p.y, tmpC);
            colors[i3] = tmpC[0];
            colors[i3 + 1] = tmpC[1];
            colors[i3 + 2] = tmpC[2];
            cursor = (cursor + 1) % MAX_PTS;
            if (count < MAX_PTS) count++;
          }
        }
        geo.setDrawRange(0, count);
        geo.attributes.position.needsUpdate = true;
        geo.attributes.color.needsUpdate = true;
      }
    };
  }

  // ---------------------------------------------------------------------------
  // CSV & Google Earth KML Flight Log Exporters + Printable Inspection Report
  // ---------------------------------------------------------------------------
  function downloadText(filename, content, mime) {
    const blob = new Blob([content], { type: mime || "text/plain;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = filename;
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 4000);
  }

  function exportCsvLog(samples, droneId) {
    if (!samples || samples.length === 0) return false;
    const header = "time_s,lat,lon,alt_m,hspd_ms,vspd_ms,hdg_deg,batt_pct,volt_v,amp_a,mode,cam\n";
    const rows = samples.map((s) =>
      `${s.t.toFixed(2)},${s.lat.toFixed(6)},${s.lon.toFixed(6)},${s.alt.toFixed(2)},${s.hspd.toFixed(2)},${s.vspd.toFixed(2)},${s.hdg.toFixed(1)},${s.batt.toFixed(1)},${s.volt.toFixed(2)},${s.amp.toFixed(2)},${s.mode},${s.cam}`
    ).join("\n");
    downloadText(`${droneId}_flight_log_${Date.now()}.csv`, header + rows, "text/csv;charset=utf-8");
    return true;
  }

  function exportKmlLog(samples, droneName, pins) {
    if (!samples || samples.length === 0) return false;
    const coords = samples.map((s) => `${s.lon.toFixed(6)},${s.lat.toFixed(6)},${Math.max(0.5, s.alt).toFixed(1)}`).join(" ");
    const pinMarks = (pins || []).map((p) => `
    <Placemark>
      <name>${escapeXml(p.label || "PinPoint")}</name>
      <description>${escapeXml((p.tempText || "") + " @ " + p.lat.toFixed(5) + ", " + p.lon.toFixed(5))}</description>
      <Point><coordinates>${p.lon.toFixed(6)},${p.lat.toFixed(6)},${Math.max(1, p.alt || 2).toFixed(1)}</coordinates></Point>
    </Placemark>`).join("");
    const kml = `<?xml version="1.0" encoding="UTF-8"?>
<kml xmlns="http://www.opengis.net/kml/2.2">
  <Document>
    <name>${escapeXml(droneName)} Flight Path</name>
    <Style id="flightPath"><LineStyle><color>ffffbd38</color><width>3</width></LineStyle></Style>
    <Placemark>
      <name>Simulated Flight Trajectory</name>
      <styleUrl>#flightPath</styleUrl>
      <LineString>
        <altitudeMode>relativeToGround</altitudeMode>
        <coordinates>${coords}</coordinates>
      </LineString>
    </Placemark>${pinMarks}
  </Document>
</kml>`;
    downloadText(`${droneName.toLowerCase().replace(/\s+/g, "_")}_track_${Date.now()}.kml`, kml, "application/vnd.google-earth.kml+xml");
    return true;
  }

  function exportInspectionReport(opts) {
    const { droneName, samples, pins, photos, challengeSummary } = opts;
    const maxAlt = samples.reduce((m, s) => Math.max(m, s.alt), 0);
    const maxSpd = samples.reduce((m, s) => Math.max(m, s.hspd), 0);
    const duration = samples.length ? samples[samples.length - 1].t : 0;
    const pinRows = (pins || []).map((p, i) => `
      <tr>
        <td>#${i + 1}</td>
        <td><b>${escapeXml(p.label || "Anomaly")}</b></td>
        <td>${escapeXml(p.tempText || "—")}</td>
        <td>${p.lat.toFixed(6)}, ${p.lon.toFixed(6)}</td>
        <td>${(p.alt || 0).toFixed(1)} m</td>
      </tr>`).join("") || `<tr><td colspan="5">No AR PinPoints recorded yet. Press <b>B</b> during flight to mark defects.</td></tr>`;
    const photoCards = (photos || []).slice(-12).map((ph) => `
      <div class="ph-card">
        <img src="${ph.dataUrl}" alt="Snapshot" />
        <div class="ph-cap">${escapeXml(ph.cam.toUpperCase())} · ${escapeXml(ph.spot || "RGB")} · ${ph.lat.toFixed(5)}, ${ph.lon.toFixed(5)}</div>
      </div>`).join("") || `<p>No snapshots captured. Press <b>F</b> during flight to attach images.</p>`;

    const html = `<!DOCTYPE html>
<html lang="en"><head><meta charset="UTF-8"><title>${escapeXml(droneName)} Inspection Report</title>
<style>
  body{font-family:"Segoe UI",system-ui,sans-serif;background:#f8fafc;color:#0f172a;margin:32px;}
  h1{margin:0 0 4px;font-size:24px;} .sub{color:#475569;margin-bottom:20px;}
  .kpis{display:flex;gap:14px;flex-wrap:wrap;margin-bottom:24px;}
  .kpi{background:#fff;border:1px solid #cbd5e1;border-radius:8px;padding:12px 16px;min-width:130px;}
  .kpi small{display:block;font-size:11px;color:#64748b;text-transform:uppercase;}
  .kpi b{font-size:20px;}
  table{width:100%;border-collapse:collapse;background:#fff;margin-bottom:24px;}
  th,td{border:1px solid #cbd5e1;padding:8px 10px;text-align:left;font-size:13px;}
  th{background:#0f172a;color:#fff;}
  .ph-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(240px,1fr));gap:12px;}
  .ph-card{background:#fff;border:1px solid #cbd5e1;border-radius:6px;overflow:hidden;}
  .ph-card img{width:100%;display:block;} .ph-cap{padding:6px 8px;font-size:11px;color:#334155;}
  @media print{body{margin:12px;background:#fff;}}
</style></head><body>
  <h1>Enterprise Drone Inspection Report</h1>
  <div class="sub">Aircraft: <b>${escapeXml(droneName)}</b> · Generated: ${new Date().toLocaleString()} ${challengeSummary ? "· " + escapeXml(challengeSummary) : ""}</div>
  <div class="kpis">
    <div class="kpi"><small>Flight Duration</small><b>${duration.toFixed(0)} s</b></div>
    <div class="kpi"><small>Max Altitude</small><b>${maxAlt.toFixed(1)} m</b></div>
    <div class="kpi"><small>Max H.Speed</small><b>${maxSpd.toFixed(1)} m/s</b></div>
    <div class="kpi"><small>PinPoints</small><b>${(pins || []).length}</b></div>
    <div class="kpi"><small>Captured Photos</small><b>${(photos || []).length}</b></div>
  </div>
  <h2>Marked Defects / AR PinPoints</h2>
  <table><thead><tr><th>#</th><th>Label</th><th>Thermal / Notes</th><th>GPS Coordinates</th><th>Alt</th></tr></thead><tbody>${pinRows}</tbody></table>
  <h2>Captured Imagery</h2>
  <div class="ph-grid">${photoCards}</div>
  <p style="margin-top:24px;font-size:12px;color:#64748b;">Tip: Use your browser's Print dialog (Ctrl+P) → "Save as PDF" to export as PDF.</p>
</body></html>`;
    downloadText(`${droneName.toLowerCase().replace(/\s+/g, "_")}_inspection_report_${Date.now()}.html`, html, "text/html;charset=utf-8");
  }

  function escapeXml(str) {
    return String(str || "").replace(/[&<>'"]/g, (ch) => (
      { "&": "&amp;", "<": "&lt;", ">": "&gt;", "'": "&#39;", '"': "&quot;" }[ch]
    ));
  }

  // ---------------------------------------------------------------------------
  // Training Challenges Definition
  // ---------------------------------------------------------------------------
  const CHALLENGES = {
    solar_audit: {
      id: "solar_audit",
      title: "Solar Fault Hunter",
      timeLimit: 180,
      scenario: "solar",
      weather: "clear",
      timeOfDay: "day",
      desc: "Find & drop PinPoints (B) or photograph (F) both solar cell faults under 3 min.",
      targets: [
        { id: "solar_f1", label: "Hot Cell Fault (92°C)", x: -55 + 3 * 6.8, z: -58 + 1 * 8.2, radius: 11 },
        { id: "solar_f2", label: "String Overheat (78°C)", x: -55 + 1 * 6.8, z: -58 + 2 * 8.2, radius: 11 }
      ]
    },
    sub_audit: {
      id: "sub_audit",
      title: "Substation Thermal Audit",
      timeLimit: 180,
      scenario: "substation",
      weather: "clear",
      timeOfDay: "golden",
      desc: "Inspect & mark the overheated transformer (86°C) and secondary transformer (51°C).",
      targets: [
        { id: "xfmr_hot", label: "Overheated XFMR (86°C)", x: 34, z: -40, radius: 11 },
        { id: "xfmr_2", label: "Transformer #2 (51°C)", x: 49, z: -40, radius: 11 }
      ]
    },
    night_sar: {
      id: "night_sar",
      title: "Night SAR Thermal Rescue",
      timeLimit: 240,
      scenario: "sar",
      weather: "clear",
      timeOfDay: "night",
      spotlight: true,
      desc: "Use Thermal (3) & Spotlight (U) to locate both hikers and the campfire at night.",
      targets: [
        { id: "hiker1", label: "Person #1 (37°C)", x: 47, z: 45, radius: 12 },
        { id: "hiker2", label: "Person #2 (37°C)", x: 53, z: 39, radius: 12 },
        { id: "fire", label: "Campfire Hotspot (145°C)", x: 49.5, z: 43, radius: 12 }
      ]
    },
    crosswind_land: {
      id: "crosswind_land",
      title: "Crosswind Helipad Landing",
      timeLimit: 120,
      scenario: "solar",
      weather: "rain",
      timeOfDay: "overcast",
      wind: 10.5,
      precisionLanding: true,
      desc: "Fly back in 10.5 m/s crosswind rain and land within 2.8m of Helipad center!",
      targets: [
        { id: "land_pad", label: "Land on Helipad (<2.8m)", x: 0, z: 0, radius: 2.8 }
      ]
    }
  };

  window.ENT_FEATURES = {
    createSoundFx,
    createRainSystem,
    createPropWashDust,
    createSpotlight,
    createLidarScanner,
    exportCsvLog,
    exportKmlLog,
    exportInspectionReport,
    CHALLENGES
  };
})();

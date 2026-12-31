(function () {
  "use strict";

  const RC_MODELS = {
    rc2: {
      id: "rc2",
      name: "DJI RC",
      short: "RC",
      link: "O3+",
      antennas: false,
      extraButtons: false
    },
    rcpro: {
      id: "rcpro",
      name: "DJI RC PRO E",
      short: "RC PRO E",
      link: "O3 ENT",
      antennas: true,
      extraButtons: true
    },
    rcplus: {
      id: "rcplus",
      name: "DJI RC PLUS",
      short: "RC PLUS",
      link: "O3 ENT · IP54",
      antennas: true,
      extraButtons: true
    }
  };

  function recommendedRcForDrone(droneId) {
    if (droneId === "m30t" || droneId === "m350rtk") return "rcplus";
    if (droneId === "mavic3e" || droneId === "mavic3t") return "rcpro";
    return "rc2";
  }

  function createDjiRcController(options) {
    const cb = options || {};
    const onModeSelect = cb.onModeSelect || function () {};
    const onRth = cb.onRth || function () {};
    const onPause = cb.onPause || function () {};
    const onPhoto = cb.onPhoto || function () {};
    const onRecord = cb.onRecord || function () {};
    const onGimbalDelta = cb.onGimbalDelta || function () {};
    const onGimbalCenter = cb.onGimbalCenter || function () {};
    const onZoomDelta = cb.onZoomDelta || function () {};
    const onCamCycle = cb.onCamCycle || function () {};
    const onSetCam = cb.onSetCam || function () {};
    const onPaletteCycle = cb.onPaletteCycle || function () {};
    const onLrfToggle = cb.onLrfToggle || function () {};
    const onViewModeChange = cb.onViewModeChange || function () {};
    const onTakeoff = cb.onTakeoff || function () {};
    const onAddWaypoint = cb.onAddWaypoint || function () {};
    const onOpenSurvey = cb.onOpenSurvey || function () {};
    const onToggleCameraView = cb.onToggleCameraView || function () {};

    const virtualStick = { lx: 0, ly: 0, rx: 0, ry: 0 };
    let rcView = "dock"; // "off" | "dock" | "frame"
    let rcModelId = "rcpro";
    let autoMatchModel = true;
    let gimbalWheelPos = 0;
    let zoomWheelPos = 0;

    const el = {
      root: null,
      leftKnob: null,
      rightKnob: null,
      leftBase: null,
      rightBase: null,
      leftShaft: null,
      rightShaft: null,
      leftShadow: null,
      rightShadow: null,
      leftReadout: null,
      rightReadout: null,
      gimbalDialRidges: null,
      zoomDialRidges: null,
      modeKnob: null,
      modeLabels: [],
      rthBtn: null,
      recBtn: null,
      takeoffBtn: null,
      lrfBtn: null,
      modelBadge: null,
      linkBadge: null,
      usbPill: null,
      battLeds: [],
      dockTelem: {},
      viewBtns: [],
      modelBtns: []
    };

    function buildMarkup() {
      const container = document.createElement("div");
      container.id = "dji-rc-root";
      container.className = "rc-view-dock rc-model-rcpro";
      container.setAttribute("aria-label", "DJI RC Enterprise Controller");

      container.innerHTML = `
        <!-- Dual sculpted folding paddle antennas (RC Pro E / RC Plus) -->
        <div class="rc-antenna rc-ant-left" aria-hidden="true">
          <div class="rc-ant-blade">
            <span class="rc-ant-groove"></span>
            <span class="rc-ant-tip"></span>
          </div>
          <div class="rc-ant-knuckle"></div>
          <div class="rc-ant-mount"></div>
        </div>
        <div class="rc-antenna rc-ant-right" aria-hidden="true">
          <div class="rc-ant-blade">
            <span class="rc-ant-groove"></span>
            <span class="rc-ant-tip"></span>
          </div>
          <div class="rc-ant-knuckle"></div>
          <div class="rc-ant-mount"></div>
        </div>

        <!-- Subtle screen glass reflection overlay in FRAME mode -->
        <div class="rc-frame-glare" aria-hidden="true"></div>

        <!-- Sculpted controller chassis -->
        <div class="rc-chassis">
          <!-- Rugged corner elastomer bumpers (prominent on RC Plus) -->
          <span class="rc-bumper tl" aria-hidden="true"></span>
          <span class="rc-bumper tr" aria-hidden="true"></span>
          <span class="rc-bumper bl" aria-hidden="true"></span>
          <span class="rc-bumper br" aria-hidden="true"></span>

          <!-- Machined hex bezel fasteners -->
          <span class="rc-screw s1" aria-hidden="true"></span>
          <span class="rc-screw s2" aria-hidden="true"></span>
          <span class="rc-screw s3" aria-hidden="true"></span>
          <span class="rc-screw s4" aria-hidden="true"></span>

          <!-- Ergonomic sculpted side grip pads -->
          <div class="rc-grip rc-grip-left" aria-hidden="true"></div>
          <div class="rc-grip rc-grip-right" aria-hidden="true"></div>

          <!-- Top shoulder deck: metal scroll wheels, tactile triggers, DJI nameplate, layout selector -->
          <div class="rc-shoulder">
            <div class="rc-shoulder-left">
              <button class="rc-trigger rc-trig-rec" data-rc-act="rec" title="Record Video">
                <span class="rc-trig-dot"></span><span>REC</span>
              </button>
              <div class="rc-dial-unit" title="Scroll or click to tilt Gimbal Pitch (Q/E)">
                <button class="rc-dial-step" data-rc-act="gimbal-up">▲</button>
                <div class="rc-wheel" id="rc-gimbal-dial">
                  <div class="rc-wheel-ridges" id="rc-gimbal-ridges"></div>
                  <div class="rc-wheel-sheen"></div>
                </div>
                <button class="rc-dial-step" data-rc-act="gimbal-down">▼</button>
                <span class="rc-micro-lbl">GIMBAL</span>
              </div>
            </div>

            <div class="rc-shoulder-center">
              <div class="rc-brand">
                <span class="rc-dji-logo">DJI</span>
                <span class="rc-model-badge" id="rc-model-badge">RC PRO E</span>
                <span class="rc-signal-wrap" title="OcuSync Signal Strength">
                  <span class="rc-signal-bars"><i></i><i></i><i></i><i></i></span>
                  <span class="rc-link-badge" id="rc-link-badge">O3 ENT</span>
                </span>
                <span class="rc-usb-pill" id="rc-usb-pill" title="USB DJI RC Auto-Connection Status">SIM</span>
              </div>
              <div class="rc-view-switch" title="Switch DJI RC Model / View (K)">
                <button class="rc-mini-tab" data-rc-model="rc2" title="DJI RC (Silver-Grey)">RC</button>
                <button class="rc-mini-tab active" data-rc-model="rcpro" title="DJI RC Pro Enterprise">PRO</button>
                <button class="rc-mini-tab" data-rc-model="rcplus" title="DJI RC Plus (IP54)">PLUS</button>
                <span class="rc-tab-sep"></span>
                <button class="rc-mini-tab active" data-rc-view="dock" title="Floating RC Controller Deck">DOCK</button>
                <button class="rc-mini-tab" data-rc-view="frame" title="Full Screen-in-RC View">FRAME</button>
                <button class="rc-mini-tab" data-rc-view="off" title="Hide DJI RC (K)">✕</button>
              </div>
            </div>

            <div class="rc-shoulder-right">
              <div class="rc-dial-unit" title="Scroll or click to Zoom (Z/X)">
                <button class="rc-dial-step" data-rc-act="zoom-in">+</button>
                <div class="rc-wheel" id="rc-zoom-dial">
                  <div class="rc-wheel-ridges" id="rc-zoom-ridges"></div>
                  <div class="rc-wheel-sheen"></div>
                </div>
                <button class="rc-dial-step" data-rc-act="zoom-out">−</button>
                <span class="rc-micro-lbl">ZOOM</span>
              </div>
              <button class="rc-trigger rc-trig-shot" data-rc-act="photo" title="Shutter Photo (F)">
                <span class="rc-trig-shutter"></span><span>SHOT</span>
              </button>
            </div>
          </div>

          <!-- Main controller face -->
          <div class="rc-body">
            <!-- LEFT CONTROL WING -->
            <div class="rc-wing rc-wing-left">
              <!-- Enterprise RC Plus flanking buttons L1 / L2 / L3 -->
              <div class="rc-flank-col rc-flank-left rc-plus-only" title="RC Plus Customizable Keys">
                <button class="rc-flank-btn" data-rc-act="takeoff" id="rc-btn-takeoff-flank" title="L1: Takeoff / Land (T)">L1<small>T/O</small></button>
                <button class="rc-flank-btn" data-rc-act="c1" title="L2: Thermal Palette (V)">L2<small>PAL</small></button>
                <button class="rc-flank-btn" data-rc-act="survey" title="L3: Grid Survey Planner">L3<small>GRID</small></button>
              </div>

              <div class="rc-wing-main">
                <div class="rc-top-hw-row rc-extra-only">
                  <button class="rc-hw-pill" data-rc-act="takeoff" id="rc-btn-takeoff" title="Takeoff / Land (T)">T/O</button>
                  <button class="rc-hw-pill" data-rc-act="c1" title="C1: Cycle Thermal Palette (V)">C1 · PAL</button>
                </div>

                <div class="rc-stick-bay">
                  <div class="rc-stick-label">L · YAW / THR</div>
                  <div class="rc-gimbal-well" id="rc-stick-left" title="Drag to fly (Left Stick: Yaw & Throttle)">
                    <div class="rc-well-bezel"></div>
                    <div class="rc-well-inner">
                      <div class="rc-well-ticks"></div>
                      <div class="rc-well-cross-h"></div>
                      <div class="rc-well-cross-v"></div>
                      <div class="rc-stick-shadow" id="rc-shadow-left"></div>
                      <div class="rc-stick-shaft" id="rc-shaft-left"></div>
                      <div class="rc-stick-cap" id="rc-knob-left">
                        <div class="rc-cap-dish">
                          <div class="rc-cap-knurl"></div>
                        </div>
                      </div>
                    </div>
                  </div>
                  <div class="rc-stick-readout" id="rc-readout-left">Y 0.00 · T 0.00</div>
                </div>

                <div class="rc-hw-row">
                  <div class="rc-btn-unit">
                    <button class="rc-round-btn rc-rth-btn" id="rc-btn-rth" data-rc-act="rth" title="Return To Home (H)">
                      <svg viewBox="0 0 24 24" width="13" height="13" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                        <path d="M12 19V7" />
                        <path d="M7 12l5-5 5 5" />
                        <path d="M5 19h14" />
                      </svg>
                    </button>
                    <span>RTH</span>
                  </div>
                  <div class="rc-btn-unit">
                    <button class="rc-round-btn rc-pause-btn" data-rc-act="pause" title="Flight Pause / Hover Brake">
                      <svg viewBox="0 0 24 24" width="12" height="12" fill="currentColor" aria-hidden="true">
                        <rect x="6" y="5" width="4" height="14" rx="1"/>
                        <rect x="14" y="5" width="4" height="14" rx="1"/>
                      </svg>
                    </button>
                    <span>PAUSE</span>
                  </div>
                </div>
              </div>
            </div>

            <!-- CENTER DECK: High-brightness Pilot 2 mini-OLED + metal flight mode toggle + LED bar -->
            <div class="rc-center-panel">
              <div class="rc-oled-bezel">
                <div class="rc-oled-screen">
                  <div class="rc-oled-top">
                    <span class="rc-oled-brand">PILOT 2</span>
                    <span id="rc-oled-drone">MAVIC 3T</span>
                    <span id="rc-oled-mode" class="rc-oled-pill">N-MODE</span>
                    <span id="rc-oled-state">READY</span>
                    <span id="rc-oled-batt">100% · 17.4V</span>
                  </div>
                  <div class="rc-oled-grid">
                    <div><small>ALT AGL</small><b id="rc-oled-alt">0.0m</b></div>
                    <div><small>DIST</small><b id="rc-oled-dist">0.0m</b></div>
                    <div><small>H.SPD</small><b id="rc-oled-hspd">0.0</b></div>
                    <div><small>V.SPD</small><b id="rc-oled-vspd">0.0</b></div>
                    <div><small>GIMBAL</small><b id="rc-oled-gmb">-15°</b></div>
                    <div><small>ZOOM</small><b id="rc-oled-zoom">1.0×</b></div>
                  </div>
                </div>
                <div class="rc-oled-glare" aria-hidden="true"></div>
              </div>

              <!-- Machined aluminum flight mode slider switch -->
              <div class="rc-mode-switch-wrap">
                <span class="rc-switch-title">FLIGHT MODE</span>
                <div class="rc-mode-switch" role="group" aria-label="Flight Mode Switch">
                  <button class="rc-ms-seg" data-rc-mode="cine" title="Cine Mode (Smooth)">C</button>
                  <button class="rc-ms-seg active" data-rc-mode="normal" title="Normal GPS Mode">N</button>
                  <button class="rc-ms-seg" data-rc-mode="sport" title="Sport Mode (Fast)">S</button>
                  <button class="rc-ms-seg" data-rc-mode="atti" title="ATTI Mode (No GPS)">A</button>
                  <div class="rc-ms-thumb" id="rc-mode-thumb"><i></i><i></i><i></i></div>
                </div>
              </div>

              <!-- Precision micro-drilled speakers & real 4-bar battery LED diffuser -->
              <div class="rc-status-strip">
                <div class="rc-speaker-grid" aria-hidden="true"></div>
                <div class="rc-led-cluster" title="Aircraft / RC Battery Level">
                  <span class="rc-pwr-led" title="Link / Power LED"></span>
                  <span class="rc-batt-led on"></span>
                  <span class="rc-batt-led on"></span>
                  <span class="rc-batt-led on"></span>
                  <span class="rc-batt-led on"></span>
                </div>
                <div class="rc-speaker-grid" aria-hidden="true"></div>
              </div>
            </div>

            <!-- RIGHT CONTROL WING -->
            <div class="rc-wing rc-wing-right">
              <div class="rc-wing-main">
                <div class="rc-top-hw-row rc-extra-only">
                  <button class="rc-hw-pill" data-rc-act="cam-cycle" title="Switch Camera Payload (1-4)">CAM</button>
                  <button class="rc-hw-pill" id="rc-btn-lrf" data-rc-act="c2" title="C2: Toggle Laser Rangefinder (L)">C2 · LRF</button>
                </div>

                <div class="rc-stick-bay">
                  <div class="rc-stick-label">R · ROLL / PITCH</div>
                  <div class="rc-gimbal-well" id="rc-stick-right" title="Drag to fly (Right Stick: Roll & Pitch)">
                    <div class="rc-well-bezel"></div>
                    <div class="rc-well-inner">
                      <div class="rc-well-ticks"></div>
                      <div class="rc-well-cross-h"></div>
                      <div class="rc-well-cross-v"></div>
                      <div class="rc-stick-shadow" id="rc-shadow-right"></div>
                      <div class="rc-stick-shaft" id="rc-shaft-right"></div>
                      <div class="rc-stick-cap" id="rc-knob-right">
                        <div class="rc-cap-dish">
                          <div class="rc-cap-knurl"></div>
                        </div>
                      </div>
                    </div>
                  </div>
                  <div class="rc-stick-readout" id="rc-readout-right">R 0.00 · P 0.00</div>
                </div>

                <div class="rc-hw-row">
                  <div class="rc-btn-unit">
                    <button class="rc-5d-btn" data-rc-act="5d-center" title="5D Joystick: Click to Center Gimbal">
                      <span class="rc-5d-core">5D</span>
                    </button>
                    <span>CTR GMB</span>
                  </div>
                  <div class="rc-btn-unit">
                    <button class="rc-round-btn rc-pwr-btn" data-rc-act="pwr" title="Toggle Dock / Frame View (K)">
                      <svg viewBox="0 0 24 24" width="12" height="12" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" aria-hidden="true">
                        <path d="M12 3v8" />
                        <path d="M6.8 6.8a7.5 7.5 0 1 0 10.4 0" />
                      </svg>
                    </button>
                    <span>RC VIEW</span>
                  </div>
                </div>
              </div>

              <!-- Enterprise RC Plus flanking buttons R1 / R2 / R3 -->
              <div class="rc-flank-col rc-flank-right rc-plus-only" title="RC Plus Customizable Keys">
                <button class="rc-flank-btn" data-rc-act="cam-view" title="R1: FPV / Chase / Orbit (C)">R1<small>VIEW</small></button>
                <button class="rc-flank-btn" data-rc-act="cam-ir" title="R2: Toggle Thermal / Split">R2<small>IR</small></button>
                <button class="rc-flank-btn" data-rc-act="add-wp" title="R3: Drop Waypoint (G)">R3<small>+WP</small></button>
              </div>
            </div>
          </div>

          <!-- Chin badge / cooling louver strip -->
          <div class="rc-chin">
            <span class="rc-chin-vent" aria-hidden="true"></span>
            <span class="rc-chin-tag">ENTERPRISE CONTROLLER · DRAG STICKS TO FLY</span>
            <span class="rc-chin-hint" id="rc-chin-mode">MODE 2</span>
            <span class="rc-chin-vent" aria-hidden="true"></span>
          </div>
        </div>
      `;

      document.body.appendChild(container);
      el.root = container;
      el.leftKnob = container.querySelector("#rc-knob-left");
      el.rightKnob = container.querySelector("#rc-knob-right");
      el.leftBase = container.querySelector("#rc-stick-left");
      el.rightBase = container.querySelector("#rc-stick-right");
      el.leftShaft = container.querySelector("#rc-shaft-left");
      el.rightShaft = container.querySelector("#rc-shaft-right");
      el.leftShadow = container.querySelector("#rc-shadow-left");
      el.rightShadow = container.querySelector("#rc-shadow-right");
      el.leftReadout = container.querySelector("#rc-readout-left");
      el.rightReadout = container.querySelector("#rc-readout-right");
      el.gimbalDialRidges = container.querySelector("#rc-gimbal-ridges");
      el.zoomDialRidges = container.querySelector("#rc-zoom-ridges");
      el.modeKnob = container.querySelector("#rc-mode-thumb");
      el.modeLabels = Array.from(container.querySelectorAll(".rc-ms-seg"));
      el.rthBtn = container.querySelector("#rc-btn-rth");
      el.recBtn = container.querySelector('[data-rc-act="rec"]');
      el.takeoffBtn = container.querySelector("#rc-btn-takeoff");
      el.lrfBtn = container.querySelector("#rc-btn-lrf");
      el.modelBadge = container.querySelector("#rc-model-badge");
      el.linkBadge = container.querySelector("#rc-link-badge");
      el.usbPill = container.querySelector("#rc-usb-pill");
      el.battLeds = Array.from(container.querySelectorAll(".rc-batt-led"));
      el.viewBtns = Array.from(container.querySelectorAll("[data-rc-view]"));
      el.modelBtns = Array.from(container.querySelectorAll("[data-rc-model]"));

      el.dockTelem = {
        drone: container.querySelector("#rc-oled-drone"),
        mode: container.querySelector("#rc-oled-mode"),
        state: container.querySelector("#rc-oled-state"),
        batt: container.querySelector("#rc-oled-batt"),
        alt: container.querySelector("#rc-oled-alt"),
        dist: container.querySelector("#rc-oled-dist"),
        hspd: container.querySelector("#rc-oled-hspd"),
        vspd: container.querySelector("#rc-oled-vspd"),
        gmb: container.querySelector("#rc-oled-gmb"),
        zoom: container.querySelector("#rc-oled-zoom"),
        chinMode: container.querySelector("#rc-chin-mode")
      };

      bindEvents(container);
    }

    function nudgeWheel(which, deltaPx) {
      if (which === "gimbal" && el.gimbalDialRidges) {
        gimbalWheelPos += deltaPx;
        el.gimbalDialRidges.style.backgroundPositionX = `${gimbalWheelPos}px`;
      } else if (which === "zoom" && el.zoomDialRidges) {
        zoomWheelPos += deltaPx;
        el.zoomDialRidges.style.backgroundPositionX = `${zoomWheelPos}px`;
      }
    }

    function bindStickDrag(baseEl, side) {
      let dragging = false;
      let pointerId = null;

      function updateFromEvent(ev) {
        const rect = baseEl.getBoundingClientRect();
        const cx = rect.left + rect.width / 2;
        const cy = rect.top + rect.height / 2;
        const maxR = Math.max(16, rect.width * 0.34);
        let dx = (ev.clientX - cx) / maxR;
        let dy = (ev.clientY - cy) / maxR;
        const mag = Math.hypot(dx, dy);
        if (mag > 1) {
          dx /= mag;
          dy /= mag;
        }
        if (side === "left") {
          virtualStick.lx = dx;
          virtualStick.ly = -dy;
        } else {
          virtualStick.rx = dx;
          virtualStick.ry = -dy;
        }
      }

      function stopDrag() {
        if (!dragging) return;
        dragging = false;
        pointerId = null;
        baseEl.classList.remove("dragging");
        if (side === "left") {
          virtualStick.lx = 0;
          virtualStick.ly = 0;
        } else {
          virtualStick.rx = 0;
          virtualStick.ry = 0;
        }
      }

      baseEl.addEventListener("pointerdown", (ev) => {
        ev.preventDefault();
        ev.stopPropagation();
        dragging = true;
        pointerId = ev.pointerId;
        baseEl.classList.add("dragging");
        if (baseEl.setPointerCapture) {
          try { baseEl.setPointerCapture(ev.pointerId); } catch (_) {}
        }
        updateFromEvent(ev);
      });

      baseEl.addEventListener("pointermove", (ev) => {
        if (!dragging || (pointerId !== null && ev.pointerId !== pointerId)) return;
        ev.preventDefault();
        updateFromEvent(ev);
      });

      baseEl.addEventListener("pointerup", stopDrag);
      baseEl.addEventListener("pointercancel", stopDrag);
      baseEl.addEventListener("lostpointercapture", stopDrag);
    }

    function bindEvents(container) {
      bindStickDrag(el.leftBase, "left");
      bindStickDrag(el.rightBase, "right");

      const gDial = container.querySelector("#rc-gimbal-dial");
      gDial.addEventListener("wheel", (ev) => {
        ev.preventDefault();
        const dir = ev.deltaY < 0 ? 1 : -1;
        nudgeWheel("gimbal", dir * 6);
        onGimbalDelta(dir * 5);
      }, { passive: false });

      const zDial = container.querySelector("#rc-zoom-dial");
      zDial.addEventListener("wheel", (ev) => {
        ev.preventDefault();
        const dir = ev.deltaY < 0 ? 1 : -1;
        nudgeWheel("zoom", dir * 6);
        onZoomDelta(dir > 0 ? 1.25 : 0.8);
      }, { passive: false });

      el.modeLabels.forEach((btn) => {
        btn.addEventListener("click", () => onModeSelect(btn.dataset.rcMode));
      });

      el.modelBtns.forEach((btn) => {
        btn.addEventListener("click", () => {
          autoMatchModel = false;
          setModel(btn.dataset.rcModel);
        });
      });

      el.viewBtns.forEach((btn) => {
        btn.addEventListener("click", () => setView(btn.dataset.rcView));
      });

      container.querySelectorAll("[data-rc-act]").forEach((btn) => {
        btn.addEventListener("click", () => {
          const act = btn.dataset.rcAct;
          if (act === "rth") onRth();
          else if (act === "pause") onPause();
          else if (act === "photo") onPhoto();
          else if (act === "rec") onRecord();
          else if (act === "gimbal-up") { nudgeWheel("gimbal", 7); onGimbalDelta(8); }
          else if (act === "gimbal-down") { nudgeWheel("gimbal", -7); onGimbalDelta(-8); }
          else if (act === "zoom-in") { nudgeWheel("zoom", 7); onZoomDelta(1.5); }
          else if (act === "zoom-out") { nudgeWheel("zoom", -7); onZoomDelta(1 / 1.5); }
          else if (act === "5d-center") onGimbalCenter();
          else if (act === "cam-cycle") onCamCycle();
          else if (act === "cam-ir") onSetCam("toggle-ir");
          else if (act === "cam-view") onToggleCameraView();
          else if (act === "add-wp") onAddWaypoint();
          else if (act === "survey") onOpenSurvey();
          else if (act === "c1") onPaletteCycle();
          else if (act === "c2") onLrfToggle();
          else if (act === "takeoff") onTakeoff();
          else if (act === "pwr") cycleView();
        });
      });
    }

    function setModel(modelId) {
      if (!RC_MODELS[modelId]) return;
      rcModelId = modelId;
      const spec = RC_MODELS[modelId];
      el.root.classList.remove("rc-model-rc2", "rc-model-rcpro", "rc-model-rcplus");
      el.root.classList.add("rc-model-" + modelId);
      el.modelBadge.textContent = spec.short;
      el.linkBadge.textContent = spec.link;
      el.modelBtns.forEach((b) => b.classList.toggle("active", b.dataset.rcModel === modelId));
    }

    function setView(mode) {
      if (!["off", "dock", "frame"].includes(mode)) return;
      rcView = mode;
      el.root.classList.remove("rc-view-off", "rc-view-dock", "rc-view-frame");
      el.root.classList.add("rc-view-" + mode);
      document.body.classList.toggle("rc-mode-dock", mode === "dock");
      document.body.classList.toggle("rc-mode-frame", mode === "frame");
      document.body.classList.toggle("rc-mode-off", mode === "off");
      el.viewBtns.forEach((b) => b.classList.toggle("active", b.dataset.rcView === mode));
      onViewModeChange(mode);
    }

    function cycleView() {
      const order = ["dock", "frame", "off"];
      const next = order[(order.indexOf(rcView) + 1) % order.length];
      setView(next);
    }

    function drawStickVisual(knobEl, shaftEl, shadowEl, x, y) {
      const maxPx = rcView === "frame" ? 28 : 20;
      const px = x * maxPx;
      const py = -y * maxPx;
      const tiltX = y * 18;
      const tiltY = x * 18;
      knobEl.style.transform =
        `translate(${px.toFixed(1)}px, ${py.toFixed(1)}px) perspective(110px) rotateX(${tiltX.toFixed(1)}deg) rotateY(${tiltY.toFixed(1)}deg)`;
      const len = Math.hypot(px, py);
      const ang = Math.atan2(py, px) * (180 / Math.PI);
      shaftEl.style.width = `${Math.max(4, len)}px`;
      shaftEl.style.transform = `translate(0, -50%) rotate(${ang.toFixed(1)}deg)`;
      if (shadowEl) {
        shadowEl.style.transform = `translate(${(px * 0.72 + 4).toFixed(1)}px, ${(py * 0.72 + 6).toFixed(1)}px)`;
        shadowEl.style.opacity = `${(0.45 + Math.min(0.45, Math.hypot(x, y) * 0.45)).toFixed(2)}`;
      }
    }

    function update(simState, stick) {
      if (!el.root) return;

      if (autoMatchModel) {
        const rec = recommendedRcForDrone(simState.droneId);
        if (rec !== rcModelId) setModel(rec);
      }

      drawStickVisual(el.leftKnob, el.leftShaft, el.leftShadow, stick.lx, stick.ly);
      drawStickVisual(el.rightKnob, el.rightShaft, el.rightShadow, stick.rx, stick.ry);

      el.leftReadout.textContent = `Y ${stick.lx.toFixed(2)} · T ${stick.ly.toFixed(2)}`;
      el.rightReadout.textContent = `R ${stick.rx.toFixed(2)} · P ${stick.ry.toFixed(2)}`;

      const modes = ["cine", "normal", "sport", "atti"];
      const idx = Math.max(0, modes.indexOf(simState.flightMode));
      el.modeKnob.style.transform = `translateX(${idx * 100}%)`;
      el.modeLabels.forEach((b) => b.classList.toggle("active", b.dataset.rcMode === simState.flightMode));

      el.rthBtn.classList.toggle("active", simState.flightState === "rth");
      el.recBtn.classList.toggle("recording", !!simState.recording);
      el.takeoffBtn.textContent = simState.flightState === "grounded" ? "T/O" : "LAND";
      if (el.lrfBtn) el.lrfBtn.classList.toggle("active", !!simState.lrfOn);

      const pct = simState.batteryPct;
      el.battLeds.forEach((led, i) => {
        led.classList.toggle("on", pct > i * 24 + 2);
        led.classList.toggle("low", pct <= 20 && i === 0);
      });

      const t = el.dockTelem;
      if (el.usbPill) {
        el.usbPill.classList.toggle("linked", !!simState.usbLinked);
        el.usbPill.textContent = simState.usbLinked ? "USB LINKED" : "SIM";
        if (simState.usbName) el.usbPill.title = "Connected: " + simState.usbName;
      }
      t.drone.textContent = simState.spec.name;
      t.mode.textContent = simState.flightMode.toUpperCase() + "-MODE";
      t.mode.className = "rc-oled-pill " + simState.flightMode;
      t.state.textContent = simState.flightState.toUpperCase().replace("_", " ");
      t.batt.textContent = `${Math.round(simState.batteryPct)}% · ${simState.voltageV.toFixed(1)}V`;
      t.alt.textContent = `${simState.alt.toFixed(1)}m`;
      t.dist.textContent = `${simState.dist.toFixed(1)}m`;
      t.hspd.textContent = `${simState.hspd.toFixed(1)}`;
      t.vspd.textContent = `${simState.vspd.toFixed(1)}`;
      t.gmb.textContent = `${Math.round(simState.gimbalPitch)}°`;
      t.zoom.textContent = `${simState.zoom.toFixed(1)}×`;
      t.chinMode.textContent = `MODE ${simState.rcMode}`;
    }

    buildMarkup();
    setModel(rcModelId);
    setView("dock");

    return {
      getVirtualStick: () => virtualStick,
      getView: () => rcView,
      setView,
      cycleView,
      setModel,
      onDroneChanged: (droneId) => {
        if (autoMatchModel) setModel(recommendedRcForDrone(droneId));
      },
      update
    };
  }

  window.createDjiRcController = createDjiRcController;
})();

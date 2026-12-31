(function () {
  "use strict";

  const STORAGE_KEY = "ent_drone_lang_v1";

  const DICT = {
    en: {
      // Top bar & Right panel
      menuBtn: "☰ MENU",
      rcBtn: "🎮 RC",
      viewTitle: "VIEW",
      payloadTitle: "PAYLOAD",
      captureTitle: "CAPTURE",
      gimbalTitle: "GIMBAL",
      flightTitle: "FLIGHT",
      wideBtn: "1 · WIDE",
      zoomBtn: "2 · ZOOM",
      thermalBtn: "3 · THERMAL",
      splitBtn: "4 · SPLIT",
      lrfOff: "L · LRF OFF",
      lrfOn: "L · LRF ON",
      lightBtn: "U · LIGHT",
      lidarBtn: "O · LIDAR",
      recBtn: "● REC",
      centerBtn: "CENTER",
      takeoffBtn: "▲ TAKEOFF",
      landBtn: "▼ LAND",
      rthBtn: "⌂ RTH",
      surveyBtn: "▦ SURVEY",
      mapBtn: "🗺 MAP",
      poiBtn: "J · POI ORB",
      addWpBtn: "+ WAYPOINT",
      missionBtn: "▶ MISSION",
      stopMissionBtn: "■ STOP",
      logsBtn: "📄 LOGS",
      checkBtn: "✓ CHECK",
      drillsBtn: "🏆 DRILLS",
      academyBtn: "🎓 ACADEMY",
      resetBtn: "↺ RESET",
      swapBattBtn: "🔋 SWAP BATT",
      // Telemetry labels
      altLbl: "ALT (AGL)",
      distLbl: "DIST HOME",
      hspdLbl: "H.SPD",
      vspdLbl: "V.SPD",
      hdgLbl: "HDG",
      gpsLbl: "DRONE GPS",
      radarLbl: "RADAR",
      // Main Menu
      menuTitle: "ENTERPRISE DRONE SIMULATOR",
      menuSub: "Local WebGL Edition · Mavic 3 / 3E / 3T / M30T / M350 RTK · Low-PC Ready",
      sec1: "1. SELECT AIRCRAFT",
      sec2: "2. GRAPHICS PRESET (LOW-PC)",
      sec3: "3. LIGHTING / TIME OF DAY",
      sec4: "4. WEATHER & WIND GUSTS",
      sec5: "5. QUICK JUMP (SCENARIO)",
      sec6: "6. THERMAL PALETTE",
      sec7: "7. CUSTOM 3D DRONE (.GLB / .GLTF)",
      sec8: "8. RC RADIO & FAILSAFES",
      launchBtn: "LAUNCH SIMULATION",
      importGlb: "IMPORT .GLB",
      useBuiltIn: "USE BUILT-IN",
      calAxisBtn: "CALIBRATION & AXIS",
      autoRthLbl: "Auto-RTH",
      // Time & Weather
      lowFast: "LOW (Fast)",
      medBtn: "MEDIUM",
      highBtn: "HIGH",
      tDay: "Daylight",
      tGolden: "Golden Hr",
      tOvercast: "Overcast",
      tDusk: "Dusk",
      tNight: "Night",
      wClear: "Clear",
      wRain: "Rain",
      wFog: "Fog",
      scHelipad: "Helipad",
      scSolar: "Solar Faults",
      scSub: "Substation",
      scSar: "SAR",
      pIron: "Ironbow",
      pWhite: "White Hot",
      pBlack: "Black Hot",
      // Modals
      gridTitle: "GRID MAPPING SURVEY PLANNER",
      gridSub: "Automated lawnmower flight path · Nadir gimbal (-90°) · Auto-shutter photos",
      gridZone: "SURVEY ZONE",
      gridAlt: "FLIGHT ALTITUDE",
      gridSp: "LINE SPACING",
      gridCross: "Crosshatch",
      gridClr: "CLEAR PATH",
      gridGen: "GENERATE",
      gridFly: "FLY SURVEY",
      rcTitle: "RC RADIO / GAMEPAD CALIBRATION",
      rcStickMode: "STICK MODE",
      rcDz: "DEADZONE",
      rcAxes: "AXIS MAPPING, AUTO-TRIM & INVERT",
      rcTrim: "CENTER STICKS (AUTO-TRIM)",
      rcHid: "PAIR USB HID (DJI 2CA3)",
      rcSave: "SAVE & CLOSE",
      mapTitle: "INTERACTIVE MISSION MAP EDITOR",
      mapSub: "Click anywhere on the map to place waypoints · Right-click to undo · Shows live drone & PinPoints",
      mapAlt: "WAYPOINT ALTITUDE",
      mapFly: "FLY MISSION",
      logTitle: "FLIGHT LOGS, REPLAY & REPORT",
      logExp: "EXPORT TELEMETRY & INSPECTION REPORT",
      logCsv: "EXPORT .CSV (Excel)",
      logKml: "EXPORT .KML (Google Earth)",
      logRep: "HTML / PDF REPORT",
      logReplayTitle: "FLIGHT REPLAY",
      logReplayBtn: "▶ REPLAY RECORDED FLIGHT",
      logClearPins: "CLEAR AR PINS",
      chkTitle: "PRE-FLIGHT SAFETY CHECKLIST",
      chkSub: "Standard Enterprise Part 107 / DJI Pilot 2 verification before takeoff",
      chkGo: "CONFIRM & TAKEOFF",
      chkItems: [
        "GNSS / RTK Lock verified (≥18 satellites)",
        "Compass & IMU status Normal (no magnetic interference)",
        "Home Point updated on Helipad & RTH altitude checked",
        "Battery packs latched, cells balanced (>80%)",
        "Propellers undamaged & takeoff area clear",
        "Airspace, wind gusts & payload lens caps checked"
      ],
      chalTitle: "INSPECTION TRAINING DRILLS",
      chalSub: "Timed scenarios with automatic scoring, objectives & defect marking",
      acadTitle: "PILOT TRAINING ACADEMY (BEGINNER → PRO)",
      acadTab1: "TIER 1 · BEGINNER",
      acadTab2: "TIER 2 · INTERMEDIATE",
      acadTab3: "TIER 3 · ADVANCED",
      acadTab4: "TIER 4 · PRO",
      acadTabReal: "✈ REAL FLIGHT GUIDE",
      acadStart: "START",
      acadReplay: "REPLAY",
      acadExpKml: "EXPORT PRACTICE .KML",
      acadOpenChk: "OPEN PRE-FLIGHT CHECKLIST",
      acadReadiness: "Real-world progression curriculum",
      realTitle: "BEFORE YOUR FIRST REAL DRONE FLIGHT",
      realList: [
        "<b>1. Legal & Airspace:</b> Check local aviation rules (Part 107 / EASA), NOTAMs, and NFZ maps before arming motors.",
        "<b>2. Weather vs Aircraft Limit:</b> Confirm sustained wind + gusts are well below your real aircraft rating (under 7 m/s on first real flights).",
        "<b>3. Physical Pre-Flight:</b> Inspect props for cracks, verify battery locks & cell balance (&gt;85%), clean obstacle vision lenses, update firmware indoors.",
        "<b>4. RTH & Failsafe Setup:</b> Set RTH altitude <b>at least 15m higher</b> than the tallest tree/building. Confirm Home Point updated before moving away.",
        "<b>5. First Real Flight Order:</b> Repeat <b>L1 (Hover & Touchdown)</b> → <b>L2 (Box Pattern)</b> → <b>L4 (RTH Test)</b> in an open field in <b>C-Mode / N-Mode</b> with a visual spotter.",
        "<b>6. Emergency Readiness:</b> Know the physical <b>PAUSE</b> button on your DJI RC, and practice <b>L10 (ATTI drift)</b> before flying near buildings or steel."
      ],
      closeBtn: "CLOSE",
      clearBtn: "CLEAR",
      undoBtn: "UNDO",
      clrLidarBtn: "CLR LIDAR",
      exitBtn: "EXIT",
      speechLang: "en-US",
      dir: "ltr"
    },

    fr: {
      menuBtn: "☰ MENU",
      rcBtn: "🎮 RC",
      viewTitle: "VUE",
      payloadTitle: "CAPTEUR",
      captureTitle: "CAPTURE",
      gimbalTitle: "NACELLE",
      flightTitle: "VOL",
      wideBtn: "1 · LARGE",
      zoomBtn: "2 · ZOOM",
      thermalBtn: "3 · THERM.",
      splitBtn: "4 · SPLIT",
      lrfOff: "L · LRF OFF",
      lrfOn: "L · LRF ON",
      lightBtn: "U · PHARE",
      lidarBtn: "O · LIDAR",
      recBtn: "● REC",
      centerBtn: "CENTRER",
      takeoffBtn: "▲ DÉCOLLER",
      landBtn: "▼ ATTERRIR",
      rthBtn: "⌂ RTH",
      surveyBtn: "▦ GRILLE",
      mapBtn: "🗺 CARTE",
      poiBtn: "J · POI ORB",
      addWpBtn: "+ POINT",
      missionBtn: "▶ MISSION",
      stopMissionBtn: "■ STOP",
      logsBtn: "📄 JOURNAUX",
      checkBtn: "✓ CHECK",
      drillsBtn: "🏆 EXERCICES",
      academyBtn: "🎓 ACADÉMIE",
      resetBtn: "↺ RESET",
      swapBattBtn: "🔋 BATT +",
      altLbl: "ALT (AGL)",
      distLbl: "DIST BASE",
      hspdLbl: "VIT. H",
      vspdLbl: "VIT. V",
      hdgLbl: "CAP",
      gpsLbl: "GPS DRONE",
      radarLbl: "RADAR",
      menuTitle: "SIMULATEUR DRONE ENTREPRISE",
      menuSub: "Édition WebGL Locale · Mavic 3 / 3E / 3T / M30T / M350 RTK · PC Léger",
      sec1: "1. CHOISIR L'AÉRONEF",
      sec2: "2. QUALITÉ GRAPHIQUE",
      sec3: "3. ÉCLAIRAGE / HEURE",
      sec4: "4. MÉTÉO & RAFALES",
      sec5: "5. ACCÈS RAPIDE (SCÉNARIO)",
      sec6: "6. PALETTE THERMIQUE",
      sec7: "7. MODÈLE 3D (.GLB / .GLTF)",
      sec8: "8. RADIO RC & SÉCURITÉS",
      launchBtn: "LANCER LA SIMULATION",
      importGlb: "IMPORTER .GLB",
      useBuiltIn: "MODÈLE INTÉGRÉ",
      calAxisBtn: "CALIBRATION & AXES",
      autoRthLbl: "Auto-RTH",
      lowFast: "BAS (Rapide)",
      medBtn: "MOYEN",
      highBtn: "ÉLEVÉ",
      tDay: "Jour",
      tGolden: "Heure Dorée",
      tOvercast: "Couvert",
      tDusk: "Crépuscule",
      tNight: "Nuit",
      wClear: "Clair",
      wRain: "Pluie",
      wFog: "Brouillard",
      scHelipad: "Héliport",
      scSolar: "Solaire",
      scSub: "Poste HT",
      scSar: "Secours SAR",
      pIron: "Ironbow",
      pWhite: "Blanc Chaud",
      pBlack: "Noir Chaud",
      gridTitle: "PLANIFICATEUR DE GRILLE PHOTOGRAMMÉTRIE",
      gridSub: "Trajectoire automatique · Nacelle nadir (-90°) · Prise photo auto",
      gridZone: "ZONE DE RELEVÉ",
      gridAlt: "ALTITUDE DE VOL",
      gridSp: "ESPACEMENT",
      gridCross: "Double grille",
      gridClr: "EFFACER",
      gridGen: "GÉNÉRER",
      gridFly: "VOLER GRILLE",
      rcTitle: "CALIBRATION RADIO RC / MANETTE",
      rcStickMode: "MODE DES MANCHES",
      rcDz: "ZONE MORTE",
      rcAxes: "AXES, AUTO-TRIM & INVERSION",
      rcTrim: "CENTRER MANCHES (TRIM)",
      rcHid: "APPAIRER USB HID (DJI)",
      rcSave: "ENREGISTRER",
      mapTitle: "ÉDITEUR DE MISSION SUR CARTE",
      mapSub: "Cliquez sur la carte pour ajouter un point · Clic droit pour annuler",
      mapAlt: "ALTITUDE DES POINTS",
      mapFly: "LANCER MISSION",
      logTitle: "JOURNAUX, REPLAY & RAPPORT",
      logExp: "EXPORTER TÉLÉMÉTRIE & RAPPORT",
      logCsv: "EXPORT .CSV (Excel)",
      logKml: "EXPORT .KML (Google Earth)",
      logRep: "RAPPORT HTML / PDF",
      logReplayTitle: "REPLAY DU VOL",
      logReplayBtn: "▶ REJOUER LE VOL ENREGISTRÉ",
      logClearPins: "EFFACER REPÈRES",
      chkTitle: "CHECK-LIST PRÉ-VOL DE SÉCURITÉ",
      chkSub: "Vérification standard DJI Pilot 2 avant le décollage",
      chkGo: "CONFIRMER & DÉCOLLER",
      chkItems: [
        "Signal GNSS / RTK verrouillé (≥18 satellites)",
        "Compas et IMU normaux (aucune interférence)",
        "Point de départ mis à jour & altitude RTH vérifiée",
        "Batteries verrouillées et équilibrées (>80%)",
        "Hélices intactes et zone de décollage dégagée",
        "Espace aérien, vent et optiques vérifiés"
      ],
      chalTitle: "EXERCICES D'ENTRAÎNEMENT",
      chalSub: "Scénarios chronométrés avec score et détection d'anomalies",
      acadTitle: "ACADÉMIE PILOTE (DÉBUTANT → PRO)",
      acadTab1: "NIVEAU 1 · DÉBUTANT",
      acadTab2: "NIVEAU 2 · INTERMÉDIAIRE",
      acadTab3: "NIVEAU 3 · AVANCÉ",
      acadTab4: "NIVEAU 4 · PRO",
      acadTabReal: "✈ GUIDE VOL RÉEL",
      acadStart: "DÉMARRER",
      acadReplay: "REJOUER",
      acadExpKml: "EXPORTER .KML PRATIQUE",
      acadOpenChk: "OUVRIR CHECK-LIST",
      acadReadiness: "Parcours progressif vers le vol réel",
      realTitle: "AVANT VOTRE PREMIER VOL RÉEL",
      realList: [
        "<b>1. Réglementation & Espace aérien :</b> Vérifiez les règles locales, NOTAM et zones interdites (NFZ) avant d'armer.",
        "<b>2. Météo & Vent :</b> Restez largement sous la limite vent de votre drone (sous 7 m/s pour les premiers vols).",
        "<b>3. Inspection physique :</b> Contrôlez les hélices, le verrouillage batterie (&gt;85%), les capteurs optiques et le firmware.",
        "<b>4. RTH & Sécurités :</b> Réglez l'altitude RTH <b>au moins 15m plus haut</b> que l'obstacle le plus élevé. Vérifiez le Point Home.",
        "<b>5. Ordre des premiers vols :</b> Refaites <b>L1 (Stationnaire)</b> → <b>L2 (Carré)</b> → <b>L4 (Test RTH)</b> en terrain dégagé en <b>Mode C / N</b>.",
        "<b>6. Urgences :</b> Maîtrisez le bouton <b>PAUSE</b> de la DJI RC et entraînez-vous au <b>L10 (dérive ATTI)</b> avant d'inspecter des bâtiments."
      ],
      closeBtn: "FERMER",
      clearBtn: "EFFACER",
      undoBtn: "ANNULER",
      clrLidarBtn: "EFF. LIDAR",
      exitBtn: "QUITTER",
      speechLang: "fr-FR",
      dir: "ltr"
    },

    ar: {
      menuBtn: "☰ القائمة",
      rcBtn: "🎮 التحكم",
      viewTitle: "العرض",
      payloadTitle: "الكاميرا",
      captureTitle: "التصوير",
      gimbalTitle: "الجيمبال",
      flightTitle: "الطيران",
      wideBtn: "1 · واسع",
      zoomBtn: "2 · تقريب",
      thermalBtn: "3 · حراري",
      splitBtn: "4 · منقسم",
      lrfOff: "L · ليزر إيقاف",
      lrfOn: "L · ليزر نشط",
      lightBtn: "U · كشاف",
      lidarBtn: "O · ليدار",
      recBtn: "● تسجيل",
      centerBtn: "توسيط",
      takeoffBtn: "▲ إقلاع",
      landBtn: "▼ هبوط",
      rthBtn: "⌂ عودة",
      surveyBtn: "▦ مسح",
      mapBtn: "🗺 خريطة",
      poiBtn: "J · دوران",
      addWpBtn: "+ نقطة",
      missionBtn: "▶ مهمة",
      stopMissionBtn: "■ إيقاف",
      logsBtn: "📄 السجلات",
      checkBtn: "✓ فحص",
      drillsBtn: "🏆 تمارين",
      academyBtn: "🎓 الأكاديمية",
      resetBtn: "↺ إعادة",
      swapBattBtn: "🔋 تبديل بطارية",
      altLbl: "الارتفاع",
      distLbl: "المسافة",
      hspdLbl: "السرعة أفقياً",
      vspdLbl: "السرعة عمودياً",
      hdgLbl: "الاتجاه",
      gpsLbl: "إحداثيات GPS",
      radarLbl: "الرادار",
      menuTitle: "محاكي الطائرات الاحترافية",
      menuSub: "نسخة محلية WebGL · Mavic 3 / 3E / 3T / M30T / M350 RTK",
      sec1: "1. اختر الطائرة",
      sec2: "2. جودة الرسومات",
      sec3: "3. الإضاءة / الوقت",
      sec4: "4. الطقس وسرعة الرياح",
      sec5: "5. انتقال سريع (سيناريو)",
      sec6: "6. ألوان الحراري",
      sec7: "7. نموذج ثلاثي الأبعاد (.GLB)",
      sec8: "8. جهاز التحكم والأمان",
      launchBtn: "ابدأ المحاكاة",
      importGlb: "استيراد .GLB",
      useBuiltIn: "النموذج الأصلي",
      calAxisBtn: "معايرة العصي",
      autoRthLbl: "عودة تلقائية",
      lowFast: "منخفض (سريع)",
      medBtn: "متوسط",
      highBtn: "عالي",
      tDay: "نهار",
      tGolden: "ذهبي",
      tOvercast: "غائم",
      tDusk: "غسق",
      tNight: "ليل",
      wClear: "صافي",
      wRain: "مطر",
      wFog: "ضباب",
      scHelipad: "المهبط",
      scSolar: "ألواح شمسية",
      scSub: "محطة كهرباء",
      scSar: "بحث وإنقاذ",
      pIron: "Ironbow",
      pWhite: "أبيض ساخن",
      pBlack: "أسود ساخن",
      gridTitle: "مخطط المسح الشبكي للخرائط",
      gridSub: "مسار تلقائي · كاميرا عمودية (-90°) · تصوير تلقائي",
      gridZone: "منطقة المسح",
      gridAlt: "ارتفاع الطيران",
      gridSp: "تباعد الخطوط",
      gridCross: "شبكة مزدوجة",
      gridClr: "مسح المسار",
      gridGen: "توليد",
      gridFly: "بدء المسح",
      rcTitle: "معايرة جهاز التحكم DJI RC",
      rcStickMode: "نمط العصي",
      rcDz: "منطقة الخمول",
      rcAxes: "تعيين المحاور والمعايرة التلقائية",
      rcTrim: "تصفير العصي (تلقائي)",
      rcHid: "ربط USB HID (DJI)",
      rcSave: "حفظ وإغلاق",
      mapTitle: "محرر المهام التفاعلي على الخريطة",
      mapSub: "انقر على الخريطة لإضافة نقطة · نقر يمين للتراجع",
      mapAlt: "ارتفاع النقاط",
      mapFly: "تنفيذ المهمة",
      logTitle: "السجلات، الإعادة والتقرير",
      logExp: "تصدير البيانات وتقرير الفحص",
      logCsv: "تصدير .CSV (Excel)",
      logKml: "تصدير .KML (Google Earth)",
      logRep: "تقرير HTML / PDF",
      logReplayTitle: "إعادة عرض الرحلة",
      logReplayBtn: "▶ إعادة تشغيل الرحلة المسجلة",
      logClearPins: "مسح الدبابيس",
      chkTitle: "قائمة فحص السلامة قبل الإقلاع",
      chkSub: "التحقق القياسي من السلامة قبل الطيران الفعلي",
      chkGo: "تأكيد وإقلاع",
      chkItems: [
        "تأكيد إشارة GNSS / RTK (18 قمراً على الأقل)",
        "حالة البوصلة والمستشعرات طبيعية بدون تشويش",
        "تحديث نقطة البداية والتحقق من ارتفاع العودة RTH",
        "البطاريات مثبتة بإحكام ومشحونة (>80%)",
        "المراوح سليمة ومنطقة الإقلاع خالية من العوائق",
        "التحقق من المجال الجوي والرياح ونظافة العدسات"
      ],
      chalTitle: "تمارين التدريب الموقوتة",
      chalSub: "سيناريوهات بزمن محدد وتقييم تلقائي",
      acadTitle: "أكاديمية تدريب الطيارين (مبتدئ → محترف)",
      acadTab1: "المستوى 1 · مبتدئ",
      acadTab2: "المستوى 2 · متوسط",
      acadTab3: "المستوى 3 · متقدم",
      acadTab4: "المستوى 4 · محترف",
      acadTabReal: "✈ دليل الطيران الحقيقي",
      acadStart: "ابدأ",
      acadReplay: "إعادة",
      acadExpKml: "تصدير .KML للتدريب",
      acadOpenChk: "فتح قائمة الفحص",
      acadReadiness: "منهج التدرج للطيران الحقيقي",
      realTitle: "قبل أول رحلة بطائرة حقيقية",
      realList: [
        "<b>1. القوانين والمجال الجوي:</b> تحقق من الأنظمة المحلية ومناطق حظر الطيران (NFZ) قبل التشغيل.",
        "<b>2. الطقس والرياح:</b> تأكد أن الرياح أقل بكثير من حد الطائرة (أقل من 7 م/ث لأول رحلاتك).",
        "<b>3. الفحص المادي:</b> افحص المراوح وقفل البطارية (&gt;85%) وعدسات تجنب العوائق والتحديثات.",
        "<b>4. إعداد RTH والأمان:</b> اضبط ارتفاع العودة <b>أعلى بـ 15 م على الأقل</b> من أعلى مبنى أو شجرة.",
        "<b>5. ترتيب أول رحلات:</b> كرر <b>L1 (الثبات والهبوط)</b> ← <b>L2 (المربع)</b> ← <b>L4 (اختبار RTH)</b> في مكان مفتوح بوضع <b>C / N</b>.",
        "<b>6. الطوارئ:</b> تعوّد على زر <b>PAUSE</b> في جهاز DJI RC وتدرّب على <b>L10 (وضع ATTI)</b> قبل الطيران قرب المباني."
      ],
      closeBtn: "إغلاق",
      clearBtn: "مسح",
      undoBtn: "تراجع",
      clrLidarBtn: "مسح ليدار",
      exitBtn: "خروج",
      speechLang: "ar-SA",
      dir: "rtl"
    }
  };

  function getLang() {
    try {
      const saved = localStorage.getItem(STORAGE_KEY);
      if (saved && DICT[saved]) return saved;
    } catch (_) {}
    return "en";
  }

  let currentLang = getLang();

  function t(key) {
    return (DICT[currentLang] && DICT[currentLang][key]) || DICT.en[key] || key;
  }

  function setText(id, val) {
    const el = document.getElementById(id);
    if (el && typeof val === "string") el.textContent = val;
  }

  function applyDom(lang) {
    if (!DICT[lang]) lang = "en";
    currentLang = lang;
    try { localStorage.setItem(STORAGE_KEY, lang); } catch (_) {}

    const d = DICT[lang];
    document.documentElement.lang = lang;
    document.body.classList.toggle("lang-ar", lang === "ar");
    document.body.classList.toggle("lang-fr", lang === "fr");

    // Switcher button highlights
    document.querySelectorAll("[data-lang-btn]").forEach((b) => {
      b.classList.toggle("active", b.dataset.langBtn === lang);
    });

    // Top & right controls
    setText("btn-menu", d.menuBtn);
    setText("btn-dji-rc", d.rcBtn);
    setText("btn-photo", "📷");
    setText("btn-rec", d.recBtn);
    setText("btn-gimbal-reset", d.centerBtn);
    setText("btn-rth", d.rthBtn);
    setText("btn-grid-open", d.surveyBtn);
    setText("btn-map-open", d.mapBtn);
    setText("btn-poi", d.poiBtn);
    setText("btn-wp-add", d.addWpBtn);
    setText("btn-log-open", d.logsBtn);
    setText("btn-check-open", d.checkBtn);
    setText("btn-chal-open", d.drillsBtn);
    setText("btn-acad-open", d.academyBtn);
    setText("btn-reset", d.resetBtn);
    setText("btn-swap-batt", d.swapBattBtn);
    setText("btn-spotlight", d.lightBtn);
    setText("btn-lidar", d.lidarBtn);

    const camBtns = { wide: d.wideBtn, zoom: d.zoomBtn, thermal: d.thermalBtn, split: d.splitBtn };
    document.querySelectorAll(".cam-btn").forEach((b) => {
      if (camBtns[b.dataset.cam]) b.textContent = camBtns[b.dataset.cam];
    });

    // Right panel section titles
    const pTitles = document.querySelectorAll("#right-panel .panel-title");
    [d.viewTitle, d.payloadTitle, d.captureTitle, d.gimbalTitle, d.flightTitle].forEach((txt, i) => {
      if (pTitles[i]) pTitles[i].textContent = txt;
    });

    // Telemetry card labels
    const tLabels = document.querySelectorAll(".telemetry-grid .telem-card .label");
    [d.altLbl, d.distLbl, d.hspdLbl, d.vspdLbl, d.hdgLbl, d.gpsLbl].forEach((txt, i) => {
      if (tLabels[i]) tLabels[i].textContent = txt;
    });
    const radarCap = document.querySelector(".minimap-caption span");
    if (radarCap) radarCap.textContent = d.radarLbl;

    // Main Menu
    const mh = document.querySelector("#menu-overlay .menu-header h1");
    if (mh) mh.textContent = d.menuTitle;
    const ms = document.querySelector("#menu-overlay .menu-header .subtitle");
    if (ms) ms.textContent = d.menuSub;
    const mSecs = document.querySelectorAll("#menu-overlay .menu-section h3");
    [d.sec1, d.sec2, d.sec3, d.sec4, d.sec5, d.sec6, d.sec7, d.sec8].forEach((txt, i) => {
      if (mSecs[i]) mSecs[i].textContent = txt;
    });
    setText("btn-start", d.launchBtn);
    setText("btn-glb-reset", d.useBuiltIn);
    setText("btn-open-rc-from-menu", d.calAxisBtn);
    const glbLbl = document.querySelector(".file-btn");
    if (glbLbl && glbLbl.firstChild) glbLbl.firstChild.textContent = d.importGlb + " ";
    const rthChk = document.getElementById("chk-auto-rth");
    if (rthChk && rthChk.parentElement && rthChk.nextSibling) {
      rthChk.nextSibling.textContent = " " + d.autoRthLbl;
    }

    // Quality, Time, Weather, Scenario, Palette buttons
    const qMap = { low: d.lowFast, med: d.medBtn, high: d.highBtn };
    document.querySelectorAll("#quality-selector .seg-btn").forEach((b) => { if (qMap[b.dataset.quality]) b.textContent = qMap[b.dataset.quality]; });
    const tmMap = { day: d.tDay, golden: d.tGolden, overcast: d.tOvercast, dusk: d.tDusk, night: d.tNight };
    document.querySelectorAll("#time-selector .seg-btn").forEach((b) => { if (tmMap[b.dataset.time]) b.textContent = tmMap[b.dataset.time]; });
    const wMap = { clear: d.wClear, rain: d.wRain, fog: d.wFog };
    document.querySelectorAll("#weather-selector .seg-btn").forEach((b) => { if (wMap[b.dataset.weather]) b.textContent = wMap[b.dataset.weather]; });
    const scMap = { helipad: d.scHelipad, solar: d.scSolar, substation: d.scSub, sar: d.scSar };
    document.querySelectorAll("#scenario-selector .seg-btn").forEach((b) => { if (scMap[b.dataset.scenario]) b.textContent = scMap[b.dataset.scenario]; });
    const pMap = { ironbow: d.pIron, whitehot: d.pWhite, blackhot: d.pBlack };
    document.querySelectorAll("#palette-selector .seg-btn").forEach((b) => { if (pMap[b.dataset.palette]) b.textContent = pMap[b.dataset.palette]; });

    // Grid Survey modal
    const gh = document.querySelector("#grid-overlay h1");
    if (gh) gh.textContent = d.gridTitle;
    const gs = document.querySelector("#grid-overlay .subtitle");
    if (gs) gs.textContent = d.gridSub;
    const gSecs = document.querySelectorAll("#grid-overlay h3");
    [d.gridZone, d.gridAlt, d.gridSp].forEach((txt, i) => { if (gSecs[i]) gSecs[i].textContent = txt; });
    const crossChk = document.getElementById("grid-crosshatch");
    if (crossChk && crossChk.nextSibling) crossChk.nextSibling.textContent = " " + d.gridCross;
    setText("btn-grid-clear", d.gridClr);
    setText("btn-grid-gen", d.gridGen);
    setText("btn-grid-fly", d.gridFly);

    // RC modal
    const rh = document.querySelector("#rc-overlay h1");
    if (rh) rh.textContent = d.rcTitle;
    const rSecs = document.querySelectorAll("#rc-overlay h3");
    [d.rcStickMode, d.rcDz, d.rcAxes].forEach((txt, i) => { if (rSecs[i]) rSecs[i].textContent = txt; });
    setText("btn-rc-trim", d.rcTrim);
    setText("btn-rc-hid", d.rcHid);
    setText("btn-rc-save", d.rcSave);

    // Mission Map modal
    const mph = document.querySelector("#map-overlay h1");
    if (mph) mph.textContent = d.mapTitle;
    const mps = document.querySelector("#map-overlay .subtitle");
    if (mps) mps.textContent = d.mapSub;
    const mpH3 = document.querySelector("#map-overlay h3");
    if (mpH3) mpH3.textContent = d.mapAlt;
    setText("btn-map-clear", d.clearBtn);
    setText("btn-map-undo", d.undoBtn);
    setText("btn-map-lidar-clr", d.clrLidarBtn);
    setText("btn-map-fly", d.mapFly);

    // Logs modal
    const lh = document.querySelector("#log-overlay h1");
    if (lh) lh.textContent = d.logTitle;
    const lH3 = document.querySelectorAll("#log-overlay h3");
    [d.logExp, d.logReplayTitle].forEach((txt, i) => { if (lH3[i]) lH3[i].textContent = txt; });
    setText("btn-exp-csv", d.logCsv);
    setText("btn-exp-kml", d.logKml);
    setText("btn-exp-report", d.logRep);
    setText("btn-start-replay", d.logReplayBtn);
    setText("btn-clear-pins", d.logClearPins);
    setText("btn-log-done", d.closeBtn);

    // Checklist modal
    const ch = document.querySelector("#check-overlay h1");
    if (ch) ch.textContent = d.chkTitle;
    const cs = document.querySelector("#check-overlay .subtitle");
    if (cs) cs.textContent = d.chkSub;
    setText("btn-pf-takeoff", d.chkGo);
    const chkLabels = document.querySelectorAll("#check-overlay .check-list label");
    d.chkItems.forEach((txt, i) => {
      const lbl = chkLabels[i];
      if (lbl && lbl.childNodes[1]) lbl.childNodes[1].textContent = " " + txt;
    });

    // Challenges & Academy modals
    const drh = document.querySelector("#challenge-overlay h1");
    if (drh) drh.textContent = d.chalTitle;
    const drs = document.querySelector("#challenge-overlay .subtitle");
    if (drs) drs.textContent = d.chalSub;
    setText("btn-chal-cancel", d.closeBtn);
    setText("btn-ch-stop", d.exitBtn);

    const ah = document.querySelector("#academy-overlay h1");
    if (ah) ah.textContent = d.acadTitle;
    const tabMap = { beginner: d.acadTab1, intermediate: d.acadTab2, advanced: d.acadTab3, pro: d.acadTab4, real: d.acadTabReal };
    document.querySelectorAll("[data-acad-tab]").forEach((b) => { if (tabMap[b.dataset.acadTab]) b.textContent = tabMap[b.dataset.acadTab]; });
    setText("btn-acad-export-kml", d.acadExpKml);
    setText("btn-acad-open-check", d.acadOpenChk);
    setText("btn-acad-close2", d.closeBtn);

    const realH3 = document.querySelector("#acad-real-guide h3");
    if (realH3) realH3.textContent = d.realTitle;
    const realUl = document.querySelector("#acad-real-guide ul");
    if (realUl) realUl.innerHTML = d.realList.map((li) => `<li>${li}</li>`).join("");

    // Notify listeners (e.g. app.js syncUI / renderAcademyModal)
    window.dispatchEvent(new CustomEvent("ent_lang_changed", { detail: { lang, speechLang: d.speechLang } }));
  }

  window.ENT_I18N = {
    getLang: () => currentLang,
    getSpeechLang: () => DICT[currentLang].speechLang,
    t,
    applyDom
  };
})();

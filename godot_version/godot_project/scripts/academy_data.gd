extends Node
## 4-Tier, 12-Mission Pilot Training Academy — matches Web Edition (Autoload: AcademyData)

const SAVE_PATH := "user://academy.cfg"

const TIERS := [
	{"id": "beginner", "label": "TIER 1 · BEGINNER", "color": Color(0.13, 0.77, 0.37)},
	{"id": "intermediate", "label": "TIER 2 · INTERMEDIATE", "color": Color(0.22, 0.74, 0.97)},
	{"id": "advanced", "label": "TIER 3 · ADVANCED", "color": Color(0.96, 0.62, 0.04)},
	{"id": "pro", "label": "TIER 4 · PRO", "color": Color(0.94, 0.27, 0.27)},
]

const MISSIONS := [
	# --- TIER 1: BEGINNER ---
	{"id": "l1_hover", "code": "L1", "tier": "beginner", "title": "First Hover & Touchdown", "time": 120.0, "scenario": "helipad", "drone": "mavic3t", "tod": "day", "weather": "clear", "wind": 1.0, "mode": "normal",
		"real_skill": "Throttle control, steady hover, and gentle vertical touchdown",
		"desc": "Take off (T), hold steady between 3–10m AGL above Helipad for 6s, then land within 3.5m.",
		"objs": [
			{"id": "to", "type": "takeoff", "label": "Take off above 3m AGL"},
			{"id": "hv", "type": "hover", "label": "Hold steady hover (6s)", "sec": 6.0, "x": 0.0, "z": 0.0, "r": 7.0},
			{"id": "ld", "type": "land", "label": "Land on Helipad (<3.5m)", "x": 0.0, "z": 0.0, "r": 3.5},
		]},
	{"id": "l2_box", "code": "L2", "tier": "beginner", "title": "4-Corner Box Pattern", "time": 150.0, "scenario": "helipad", "drone": "mavic3t", "tod": "day", "weather": "clear", "wind": 1.5, "mode": "normal",
		"real_skill": "Pitch/roll coordination and maintaining constant altitude",
		"desc": "Fly through all 4 glowing sky gates around the helipad at ~10m AGL.",
		"objs": [
			{"id": "g1", "type": "visit", "label": "Gate N (0, -24)", "x": 0.0, "y": 10.0, "z": -24.0, "r": 6.5},
			{"id": "g2", "type": "visit", "label": "Gate E (24, 0)", "x": 24.0, "y": 10.0, "z": 0.0, "r": 6.5},
			{"id": "g3", "type": "visit", "label": "Gate S (0, 24)", "x": 0.0, "y": 10.0, "z": 24.0, "r": 6.5},
			{"id": "g4", "type": "visit", "label": "Gate W (-24, 0)", "x": -24.0, "y": 10.0, "z": 0.0, "r": 6.5},
		]},
	{"id": "l3_camera", "code": "L3", "tier": "beginner", "title": "Gimbal & Photo Basics", "time": 150.0, "scenario": "solar", "drone": "mavic3e", "tod": "day", "weather": "clear", "wind": 1.5, "mode": "cine",
		"real_skill": "Smooth C-Mode framing, gimbal tilt (Q/E), and shutter discipline",
		"desc": "Tilt your gimbal down toward the Solar Farm and capture 3 clean snapshots (F).",
		"objs": [
			{"id": "gm", "type": "gimbal", "label": "Tilt gimbal below -25° (E)", "max_pitch": -25.0},
			{"id": "ph", "type": "photo", "label": "Capture 3 photos (F)", "count": 3},
		]},

	# --- TIER 2: INTERMEDIATE ---
	{"id": "l4_rth", "code": "L4", "tier": "intermediate", "title": "Automated RTH Recovery", "time": 160.0, "scenario": "helipad", "drone": "mavic3t", "tod": "day", "weather": "clear", "wind": 2.5, "mode": "normal",
		"real_skill": "Verifying RTH altitude and safely executing automated return",
		"desc": "Fly at least 48m away from Home, then press RTH (H) and let it land on the helipad.",
		"objs": [
			{"id": "df", "type": "dist_min", "label": "Fly ≥48m from Home", "dist": 48.0},
			{"id": "rt", "type": "rth", "label": "Activate RTH (H)"},
			{"id": "ld", "type": "land", "label": "Complete landing (<4m)", "x": 0.0, "z": 0.0, "r": 4.0},
		]},
	{"id": "l5_survey", "code": "L5", "tier": "intermediate", "title": "Solar Mapping Grid", "time": 210.0, "scenario": "solar", "drone": "mavic3e", "tod": "day", "weather": "clear", "wind": 3.0, "mode": "normal",
		"real_skill": "Planning nadir mapping lines and checking GSD overlap",
		"desc": "Open ▦ SURVEY or 🗺 MAP, create at least 4 waypoints, and fly/capture 4 images.",
		"objs": [
			{"id": "wp", "type": "wp_count", "label": "Create ≥4 waypoints", "count": 4},
			{"id": "ph", "type": "photo", "label": "Capture ≥4 photos (F/Auto)", "count": 4},
		]},
	{"id": "l6_poi", "code": "L6", "tier": "intermediate", "title": "Crane 360° POI Orbit", "time": 160.0, "scenario": "helipad", "drone": "mavic3t", "tod": "golden", "weather": "clear", "wind": 3.0, "mode": "cine",
		"real_skill": "Structural inspection orbits while keeping sensor locked on target",
		"desc": "Fly near the Tower Crane (0, -68), lock POI Orbit (J), and take 2 photos.",
		"objs": [
			{"id": "cr", "type": "visit", "label": "Reach Tower Crane", "x": 0.0, "y": 22.0, "z": -68.0, "r": 24.0},
			{"id": "po", "type": "poi", "label": "Activate POI Orbit (J)"},
			{"id": "ph", "type": "photo", "label": "Take 2 inspection photos", "count": 2},
		]},

	# --- TIER 3: ADVANCED ---
	{"id": "l7_solar_ir", "code": "L7", "tier": "advanced", "title": "Thermal Solar Fault Hunt", "time": 180.0, "scenario": "solar", "drone": "mavic3t", "tod": "day", "weather": "clear", "wind": 3.5, "mode": "normal",
		"real_skill": "Diagnosing PV hotspots with Ironbow/Split IR and dropping GPS pins",
		"desc": "Switch to Thermal (3) or Split (4) and mark both solar faults with AR PinPoint (B)!",
		"objs": [
			{"id": "ir", "type": "thermal", "label": "Enable Thermal / Split (3/4)"},
			{"id": "f1", "type": "pin", "label": "Pin Hot Cell Fault (92°C)", "x": -34.6, "z": -49.8, "r": 13.0},
			{"id": "f2", "type": "pin", "label": "Pin String Overheat (78°C)", "x": -48.2, "z": -41.6, "r": 13.0},
		]},
	{"id": "l8_substation", "code": "L8", "tier": "advanced", "title": "HV Substation Audit", "time": 180.0, "scenario": "substation", "drone": "m30t", "tod": "golden", "weather": "clear", "wind": 4.0, "mode": "normal",
		"real_skill": "Using LRF standoff ranging near high-voltage assets safely",
		"desc": "Enable Laser Rangefinder (L) on M30T and PinPoint (B) both transformers from safe range.",
		"objs": [
			{"id": "lr", "type": "lrf", "label": "Enable LRF (L)"},
			{"id": "t1", "type": "pin", "label": "Pin Overheated XFMR (86°C)", "x": 34.0, "z": -40.0, "r": 13.0},
			{"id": "t2", "type": "pin", "label": "Pin Transformer #2 (51°C)", "x": 49.0, "z": -40.0, "r": 13.0},
		]},
	{"id": "l9_lidar", "code": "L9", "tier": "advanced", "title": "Roof LiDAR L2 Scan", "time": 200.0, "scenario": "helipad", "drone": "m350rtk", "tod": "overcast", "weather": "clear", "wind": 4.5, "mode": "normal",
		"real_skill": "Terrain Following clearance and 3D point-cloud scanning",
		"desc": "Enable Terrain Follow (TF) and LiDAR L2 (O), fly to the Warehouse, and collect ≥400 points.",
		"objs": [
			{"id": "tf", "type": "tf", "label": "Enable Terrain Follow (TF)"},
			{"id": "wh", "type": "visit", "label": "Reach Warehouse Roof", "x": -40.0, "y": 20.0, "z": 35.0, "r": 22.0},
			{"id": "ld", "type": "lidar", "label": "Collect ≥400 LiDAR points", "count": 400},
		]},

	# --- TIER 4: PRO ---
	{"id": "l10_atti", "code": "L10", "tier": "pro", "title": "ATTI GPS-Denied Drift", "time": 180.0, "scenario": "helipad", "drone": "mavic3t", "tod": "overcast", "weather": "clear", "wind": 6.5, "mode": "atti",
		"real_skill": "Emergency manual attitude flight with wind drift compensation",
		"desc": "Stay in ATTI Mode (no GPS hold!), pass the road gate (0, -28), and land back on Helipad (<3.8m).",
		"objs": [
			{"id": "gt", "type": "visit", "label": "Pass Road Gate (ATTI)", "x": 0.0, "y": 8.0, "z": -28.0, "r": 8.5},
			{"id": "ld", "type": "land", "label": "Land on Helipad (<3.8m)", "x": 0.0, "z": 0.0, "r": 3.8},
		]},
	{"id": "l11_night_sar", "code": "L11", "tier": "pro", "title": "Night SAR Thermal Rescue", "time": 240.0, "scenario": "sar", "drone": "m30t", "tod": "night", "weather": "clear", "wind": 5.5, "mode": "normal",
		"real_skill": "Coordinating Spotlight + IR Thermal search in low-light ops",
		"desc": "Use Thermal (3) & Spotlight (U) at night to PinPoint both hikers and the campfire.",
		"objs": [
			{"id": "sl", "type": "spotlight", "label": "Turn on Spotlight (U)"},
			{"id": "h1", "type": "pin", "label": "Pin Person #1 (37°C)", "x": 47.0, "z": 45.0, "r": 13.0},
			{"id": "h2", "type": "pin", "label": "Pin Person #2 (37°C)", "x": 53.0, "z": 39.0, "r": 13.0},
			{"id": "fi", "type": "pin", "label": "Pin Campfire (145°C)", "x": 49.5, "z": 43.0, "r": 13.0},
		]},
	{"id": "l12_pro_exam", "code": "L12", "tier": "pro", "title": "Pro Certification Flight", "time": 300.0, "scenario": "helipad", "drone": "m350rtk", "tod": "dusk", "weather": "rain", "wind": 10.0, "mode": "normal",
		"real_skill": "End-to-end enterprise mission in heavy rain crosswind with precision return",
		"desc": "In 10 m/s rain: Pin Solar Fault #1, Pin Overheated XFMR, avoid NFZ, and land on Helipad (<2.8m)!",
		"objs": [
			{"id": "sf", "type": "pin", "label": "Pin Solar Fault #1", "x": -34.6, "z": -49.8, "r": 14.0},
			{"id": "xf", "type": "pin", "label": "Pin Overheated XFMR", "x": 34.0, "z": -40.0, "r": 14.0},
			{"id": "ld", "type": "land", "label": "Precision Land (<2.8m)", "x": 0.0, "z": 0.0, "r": 2.8},
		]},
]

var progress := {}

func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		for m in MISSIONS:
			var id: String = m["id"]
			if cfg.has_section(id):
				progress[id] = {
					"stars": int(cfg.get_value(id, "stars", 0)),
					"best": int(cfg.get_value(id, "best", 0)),
					"passed": bool(cfg.get_value(id, "passed", false)),
				}

func record_result(id: String, stars: int, score: int) -> void:
	var prev: Dictionary = progress.get(id, {"stars": 0, "best": 0, "passed": false})
	progress[id] = {
		"stars": maxi(int(prev["stars"]), stars),
		"best": maxi(int(prev["best"]), score),
		"passed": true,
	}
	var cfg := ConfigFile.new()
	for k in progress.keys():
		var p: Dictionary = progress[k]
		cfg.set_value(k, "stars", p["stars"])
		cfg.set_value(k, "best", p["best"])
		cfg.set_value(k, "passed", p["passed"])
	cfg.save(SAVE_PATH)

func get_summary() -> Dictionary:
	var passed := 0
	var stars := 0
	for m in MISSIONS:
		var p: Dictionary = progress.get(m["id"], {})
		if bool(p.get("passed", false)):
			passed += 1
			stars += int(p.get("stars", 0))
	return {"passed": passed, "total": MISSIONS.size(), "stars": stars, "max_stars": MISSIONS.size() * 3, "pct": int(round(100.0 * float(passed) / float(MISSIONS.size())))}

# --- Multilingual EN / FR / AR helpers (keeps MISSIONS/TIERS English defaults intact) ---
const TIERS_TR := {
	"fr": {
		"beginner": "NIVEAU 1 · DÉBUTANT",
		"intermediate": "NIVEAU 2 · INTERMÉDIAIRE",
		"advanced": "NIVEAU 3 · AVANCÉ",
		"pro": "NIVEAU 4 · PRO",
	},
	"ar": {
		"beginner": "المستوى 1 · مبتدئ",
		"intermediate": "المستوى 2 · متوسط",
		"advanced": "المستوى 3 · متقدم",
		"pro": "المستوى 4 · محترف",
	},
}

const MISSIONS_TR := {
	"fr": {
		"l1_hover": {
			"title": "Premier stationnaire & atterrissage",
			"desc": "Décollez (T), maintenez un stationnaire stable entre 3 et 10 m AGL au-dessus de l'héliport pendant 6 s, puis posez-vous à moins de 3,5 m.",
			"skill": "Contrôle des gaz, stationnaire stable et atterrissage vertical doux",
			"objs": {"to": "Décoller au-dessus de 3m AGL", "hv": "Maintenir stationnaire (6s)", "ld": "Atterrir sur l'héliport (<3.5m)"},
		},
		"l2_box": {
			"title": "Circuit carré à 4 coins",
			"desc": "Traversez les 4 portes lumineuses autour de l'héliport à ~10 m AGL.",
			"skill": "Coordination tangage/roulis et maintien d'altitude constante",
			"objs": {"g1": "Porte N (0, -24)", "g2": "Porte E (24, 0)", "g3": "Porte S (0, 24)", "g4": "Porte O (-24, 0)"},
		},
		"l3_camera": {
			"title": "Bases nacelle & photo",
			"desc": "Inclinez la nacelle vers la ferme solaire et prenez 3 photos nettes (F).",
			"skill": "Cadrage fluide en mode C, inclinaison nacelle (Q/E) et déclenchement",
			"objs": {"gm": "Incliner la nacelle sous -25° (E)", "ph": "Prendre 3 photos (F)"},
		},
		"l4_rth": {
			"title": "Récupération RTH automatique",
			"desc": "Éloignez-vous à au moins 48 m de la base, puis activez RTH (H) et laissez-le atterrir sur l'héliport.",
			"skill": "Vérification de l'altitude RTH et retour automatique sécurisé",
			"objs": {"df": "Voler à ≥48m de la base", "rt": "Activer le RTH (H)", "ld": "Terminer l'atterrissage (<4m)"},
		},
		"l5_survey": {
			"title": "Grille de cartographie solaire",
			"desc": "Ouvrez GRILLE ou CARTE, créez au moins 4 points de passage et capturez 4 images.",
			"skill": "Planification de lignes nadir et contrôle du recouvrement GSD",
			"objs": {"wp": "Créer ≥4 waypoints", "ph": "Capturer ≥4 photos (F/Auto)"},
		},
		"l6_poi": {
			"title": "Orbite POI 360° grue",
			"desc": "Approchez la grue à tour (0, -68), verrouillez l'orbite POI (J) et prenez 2 photos.",
			"skill": "Orbites d'inspection structurelle capteur verrouillé sur la cible",
			"objs": {"cr": "Atteindre la grue à tour", "po": "Activer l'orbite POI (J)", "ph": "Prendre 2 photos d'inspection"},
		},
		"l7_solar_ir": {
			"title": "Chasse thermique défauts solaires",
			"desc": "Passez en Thermique (3) ou Split (4) et marquez les deux défauts solaires avec PinPoint (B) !",
			"skill": "Diagnostic des points chauds PV en IR/Split et marquage GPS",
			"objs": {"ir": "Activer Thermique / Split (3/4)", "f1": "Épingler cellule chaude (92°C)", "f2": "Épingler string surchauffé (78°C)"},
		},
		"l8_substation": {
			"title": "Audit poste haute tension",
			"desc": "Activez le télémètre laser (L) sur M30T et épinglez (B) les deux transformateurs à distance sûre.",
			"skill": "Mesure laser LRF à distance de sécurité près des ouvrages HT",
			"objs": {"lr": "Activer le LRF (L)", "t1": "Épingler transfo surchauffé (86°C)", "t2": "Épingler transformateur #2 (51°C)"},
		},
		"l9_lidar": {
			"title": "Scan toiture LiDAR L2",
			"desc": "Activez Suivi terrain (TF) et LiDAR L2 (O), survolez l'entrepôt et collectez ≥400 points.",
			"skill": "Suivi de terrain et acquisition de nuage de points 3D",
			"objs": {"tf": "Activer Suivi Terrain (TF)", "wh": "Atteindre le toit de l'entrepôt", "ld": "Collecter ≥400 points LiDAR"},
		},
		"l10_atti": {
			"title": "Dérive ATTI sans GPS",
			"desc": "Restez en mode ATTI (sans maintien GPS !), franchissez la porte route (0, -28) et posez-vous sur l'héliport (<3.8m).",
			"skill": "Pilotage manuel d'urgence avec compensation de dérive au vent",
			"objs": {"gt": "Passer la porte route (ATTI)", "ld": "Atterrir sur l'héliport (<3.8m)"},
		},
		"l11_night_sar": {
			"title": "Sauvetage SAR thermique de nuit",
			"desc": "Utilisez Thermique (3) et Phare (U) de nuit pour épingler les 2 randonneurs et le feu de camp.",
			"skill": "Coordination projecteur + thermique IR en opération nocturne",
			"objs": {"sl": "Allumer le phare (U)", "h1": "Épingler personne #1 (37°C)", "h2": "Épingler personne #2 (37°C)", "fi": "Épingler feu de camp (145°C)"},
		},
		"l12_pro_exam": {
			"title": "Vol de certification Pro",
			"desc": "Sous pluie et vent 10 m/s : épinglez le défaut solaire #1, le transfo chaud, évitez la NFZ et posez-vous (<2.8m) !",
			"skill": "Mission entreprise complète sous pluie et vent traversier avec retour précis",
			"objs": {"sf": "Épingler défaut solaire #1", "xf": "Épingler transfo surchauffé", "ld": "Atterrissage précis (<2.8m)"},
		},
	},
	"ar": {
		"l1_hover": {
			"title": "أول ثبات وهبوط",
			"desc": "أقلع (T)، اثبت بين 3 و10م فوق المهبط لمدة 6 ثوانٍ، ثم اهبط ضمن 3.5م.",
			"skill": "التحكم بالدفع، الثبات في الجو، والهبوط العمودي الهادئ",
			"objs": {"to": "الإقلاع فوق 3م AGL", "hv": "الثبات في الجو (6ث)", "ld": "الهبوط على المهبط (<3.5م)"},
		},
		"l2_box": {
			"title": "مسار مربع 4 زوايا",
			"desc": "حلق عبر البوابات الأربع المضيئة حول المهبط على ارتفاع ~10م.",
			"skill": "التنسيق بين الميل والدوران مع الحفاظ على ارتفاع ثابت",
			"objs": {"g1": "بوابة شمال (0, -24)", "g2": "بوابة شرق (24, 0)", "g3": "بوابة جنوب (0, 24)", "g4": "بوابة غرب (-24, 0)"},
		},
		"l3_camera": {
			"title": "أساسيات الجيمبال والتصوير",
			"desc": "أمل الجيمبال نحو المزرعة الشمسية والتقط 3 صور واضحة (F).",
			"skill": "تأطير سلس في وضع C، إمالة الجيمبال (Q/E) والالتقاط",
			"objs": {"gm": "إمالة الجيمبال أقل من -25° (E)", "ph": "التقاط 3 صور (F)"},
		},
		"l4_rth": {
			"title": "العودة التلقائية RTH",
			"desc": "حلق لمسافة لا تقل عن 48م عن القاعدة ثم فعّل RTH (H) ودع الطائرة تهبط على المهبط.",
			"skill": "التحقق من ارتفاع RTH وتنفيذ العودة التلقائية بأمان",
			"objs": {"df": "الطيران ≥48م عن القاعدة", "rt": "تفعيل RTH (H)", "ld": "إكمال الهبوط (<4م)"},
		},
		"l5_survey": {
			"title": "شبكة مسح الألواح الشمسية",
			"desc": "افتح الشبكة أو الخريطة، أنشئ 4 نقاط مسار على الأقل والتقط 4 صور.",
			"skill": "تخطيط خطوط المسح العمودي وفحص تداخل GSD",
			"objs": {"wp": "إنشاء ≥4 نقاط مسار", "ph": "التقاط ≥4 صور (F/تلقائي)"},
		},
		"l6_poi": {
			"title": "دوران POI 360° حول الرافعة",
			"desc": "اقترب من الرافعة (0, -68)، فعّل دوران POI (J) والتقط صورتين.",
			"skill": "مدارات فحص هيكلي مع تثبيت الكاميرا على الهدف",
			"objs": {"cr": "الوصول إلى الرافعة", "po": "تفعيل دوران POI (J)", "ph": "التقاط صورتي فحص"},
		},
		"l7_solar_ir": {
			"title": "البحث الحراري عن أعطال الطاقة الشمسية",
			"desc": "انتقل للوضع الحراري (3) أو المنقسم (4) وضع دبوساً (B) على العطلين!",
			"skill": "تشخيص النقاط الساخنة حرارياً ووضع علامات GPS",
			"objs": {"ir": "تفعيل الحراري / المنقسم (3/4)", "f1": "دبوس على خلية ساخنة (92°C)", "f2": "دبوس على سلسلة محماة (78°C)"},
		},
		"l8_substation": {
			"title": "فحص محطة الكهرباء",
			"desc": "فعّل مقياس الليزر (L) في M30T وضع دبوساً (B) على المحولين من مسافة آمنة.",
			"skill": "قياس المسافة بالليزر بأمان قرب منشآت الجهد العالي",
			"objs": {"lr": "تفعيل الليزر LRF (L)", "t1": "دبوس محول محمى (86°C)", "t2": "دبوس محول #2 (51°C)"},
		},
		"l9_lidar": {
			"title": "مسح السقف بـ LiDAR L2",
			"desc": "فعّل تتبع التضاريس (TF) وليدار L2 (O)، حلق فوق المستودع واجمع ≥400 نقطة.",
			"skill": "تتبع التضاريس وجمع سحابة نقاط ثلاثية الأبعاد",
			"objs": {"tf": "تفعيل تتبع التضاريس (TF)", "wh": "الوصول إلى سقف المستودع", "ld": "جمع ≥400 نقطة ليدار"},
		},
		"l10_atti": {
			"title": "انجراف ATTI بدون GPS",
			"desc": "ابق في وضع ATTI، اعبر بوابة الطريق (0, -28) واهبط على المهبط (<3.8م).",
			"skill": "الطيران اليدوي الطارئ وتعويض انجراف الرياح",
			"objs": {"gt": "عبور بوابة الطريق (ATTI)", "ld": "الهبوط على المهبط (<3.8م)"},
		},
		"l11_night_sar": {
			"title": "إنقاذ ليلي حراري SAR",
			"desc": "استخدم الحراري (3) والكشاف (U) ليلاً لتحديد الشخصين ونار المخيم.",
			"skill": "تنسيق الكشاف مع الكاميرا الحرارية في العمليات الليلية",
			"objs": {"sl": "تشغيل الكشاف (U)", "h1": "دبوس شخص #1 (37°C)", "h2": "دبوس شخص #2 (37°C)", "fi": "دبوس نار المخيم (145°C)"},
		},
		"l12_pro_exam": {
			"title": "رحلة شهادة المحترفين",
			"desc": "تحت المطر ورياح 10 م/ث: حدد العطل الشمسي #1 والمحول الساخن وتجنب NFZ واهبط (<2.8م)!",
			"skill": "مهمة متكاملة تحت المطر والرياح مع هبوط دقيق",
			"objs": {"sf": "دبوس العطل الشمسي #1", "xf": "دبوس المحول المحمى", "ld": "هبوط دقيق (<2.8م)"},
		},
	},
}

static func tier_label(tier_id: String, fallback: String, lang: String) -> String:
	var lt: Dictionary = TIERS_TR.get(lang, {})
	return str(lt.get(tier_id, fallback))

static func mission_title(m: Dictionary, lang: String) -> String:
	var lm: Dictionary = MISSIONS_TR.get(lang, {}).get(str(m.get("id", "")), {})
	return str(lm.get("title", m.get("title", "")))

static func mission_desc(m: Dictionary, lang: String) -> String:
	var lm: Dictionary = MISSIONS_TR.get(lang, {}).get(str(m.get("id", "")), {})
	return str(lm.get("desc", m.get("desc", "")))

static func mission_skill(m: Dictionary, lang: String) -> String:
	var lm: Dictionary = MISSIONS_TR.get(lang, {}).get(str(m.get("id", "")), {})
	return str(lm.get("skill", m.get("real_skill", "")))

static func obj_label(m_id: String, o_id: String, fallback: String, lang: String) -> String:
	var lm: Dictionary = MISSIONS_TR.get(lang, {}).get(m_id, {})
	var objs: Dictionary = lm.get("objs", {})
	return str(objs.get(o_id, fallback))

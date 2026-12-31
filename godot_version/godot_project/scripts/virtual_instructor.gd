class_name VirtualInstructor
extends RefCounted
## Virtual Flight Instructor:
## - Generates 3D demonstration paths for every school exercise
## - Speaks coaching cues offline via OS TTS (DisplayServer.tts_speak) in FR / AR / EN
## - Progressively fades guidance based on student assist_level (0=full .. 3=exam/autonomous)

static var voice_enabled := true

## Level 0 = Full (demo + voice + hints + gates)
## Level 1 = Intermediate (voice + hints + gates)
## Level 2 = Advanced (gates only, critical alerts)
## Level 3 = Autonomous Exam (minimal cues, no hints)
static func allows_demo(assist_level: int) -> bool:
	return assist_level <= 1

static func allows_voice(assist_level: int) -> bool:
	return voice_enabled and assist_level <= 2

static func allows_hints(assist_level: int) -> bool:
	return assist_level <= 1

static func speak(text: String, lang: String, assist_level: int = 0) -> bool:
	if not allows_voice(assist_level) or text.strip_edges() == "":
		return false
	if DisplayServer.get_name().contains("headless"):
		return false
	var target_prefix := "fr" if lang == "fr" else ("ar" if lang == "ar" else "en")
	var voices := DisplayServer.tts_get_voices_for_language(target_prefix)
	if voices.is_empty():
		return false
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, str(voices[0]), 70, 1.0, 1.0, 0, false)
	return true

static func stop_voice() -> void:
	if not DisplayServer.get_name().contains("headless"):
		DisplayServer.tts_stop()

static func demo_points(kind: String) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	match kind:
		"hover":
			pts = [Vector3(0, 0.5, 0), Vector3(0, 5, 0), Vector3(0.4, 5, 0.4), Vector3(-0.4, 5, -0.4), Vector3(0, 5, 0), Vector3(0, 0.5, 0)]
		"square":
			pts = [Vector3(0, 0.5, 0), Vector3(0, 8, 0), Vector3(-18, 8, -18), Vector3(18, 8, -18), Vector3(18, 8, 18), Vector3(-18, 8, 18), Vector3(-18, 8, -18), Vector3(0, 8, 0)]
		"precision":
			pts = [Vector3(0, 0.5, 0), Vector3(0, 12, 0), Vector3(0, 12, 20), Vector3(0, 12, 0), Vector3(0, 4, 0), Vector3(0, 0.5, 0)]
		"circle":
			pts.append(Vector3(0, 10, 0))
			for i in range(17):
				var a := TAU * float(i) / 16.0
				pts.append(Vector3(cos(a) * 20.0, 10.0, sin(a) * 20.0))
		"figure8":
			for i in range(25):
				var t := TAU * float(i) / 24.0
				pts.append(Vector3(sin(t) * 22.0, 10.0, sin(2.0 * t) * 14.0))
		"nosein":
			pts = [Vector3(0, 0.5, 0), Vector3(0, 7, -18), Vector3(-14, 7, -18), Vector3(14, 7, -18), Vector3(0, 7, -8), Vector3(0, 0.5, 0)]
		_:
			pts = [Vector3(0, 0.5, 0), Vector3(0, 8, 0), Vector3(0, 8, -16), Vector3(0, 8, 0)]
	return pts

static func assist_label(level: int, lang: String) -> String:
	var labels := {
		"en": ["Full Guidance (Demo + Voice + Hints)", "Guided (Voice + Hints)", "Minimal Cues", "Autonomous (Exam Mode)"],
		"fr": ["Guidage complet (Démo + Voix + Aides)", "Guidé (Voix + Indices)", "Repères minimaux", "Autonome (Mode Examen)"],
		"ar": ["توجيه كامل (عرض + صوت + إرشاد)", "موجّه (صوت + تلميحات)", "إشارات محدودة", "مستقل (وضع الاختبار)"],
	}
	var arr: Array = labels.get(lang, labels["en"])
	return str(arr[clampi(level, 0, 3)])

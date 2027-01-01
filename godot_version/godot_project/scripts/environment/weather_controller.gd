class_name WeatherController
extends RefCounted
## Unified Weather, Wind, Day/Night & Visibility Controller.
## Shares a single WindModel instance between visual effects and physical flight dynamics
## so visual wind and physical wind never disagree. Supports deterministic replay mode.

const WindModelRes := preload("res://scripts/physics/wind_model.gd")

var wind_model := WindModelRes.new()
var replay_deterministic: bool = true
var replay_seed: int = 42

# Current atmospheric & lighting state
var preset_name: String = "day"
var time_of_day_h: float = 12.0 # 0..24h
var sun_elevation_deg: float = 55.0
var sun_energy: float = 1.35
var ambient_temp_c: float = 20.0
var rain_intensity: float = 0.0
var fog_density: float = 0.002
var visibility_m: float = 2500.0
var shadow_distance_m: float = 160.0

var _target_cfg: Dictionary = {}
var _wind_vec_world: Vector3 = Vector3.ZERO

func configure(cfg: Dictionary, p_seed: int = 42) -> void:
	replay_seed = p_seed
	wind_model.reset(replay_seed)
	preset_name = str(cfg.get("preset", "day"))
	time_of_day_h = clampf(float(cfg.get("time_of_day_h", 12.0)), 0.0, 24.0)
	ambient_temp_c = float(cfg.get("temp_c", 20.0))
	rain_intensity = clampf(float(cfg.get("rain", 0.0)), 0.0, 1.0)
	fog_density = clampf(float(cfg.get("fog_density", 0.002)), 0.0, 0.08)
	wind_model.configure(
		float(cfg.get("wind_mps", 2.5)),
		float(cfg.get("wind_dir_rad", 0.0)),
		float(cfg.get("gust_mps", 0.0)),
		8.0,
		float(cfg.get("turbulence", 0.0))
	)
	_target_cfg = cfg.duplicate(true)
	_update_lighting_and_visibility()

func transition_to(target_cfg: Dictionary, dt: float, rate: float = 0.8) -> void:
	var a := clampf(dt * rate, 0.0, 1.0)
	time_of_day_h = lerpf(time_of_day_h, float(target_cfg.get("time_of_day_h", time_of_day_h)), a)
	ambient_temp_c = lerpf(ambient_temp_c, float(target_cfg.get("temp_c", ambient_temp_c)), a)
	rain_intensity = lerpf(rain_intensity, float(target_cfg.get("rain", rain_intensity)), a)
	fog_density = lerpf(fog_density, float(target_cfg.get("fog_density", fog_density)), a)
	wind_model.configure(
		lerpf(wind_model.base_speed_mps, float(target_cfg.get("wind_mps", wind_model.base_speed_mps)), a),
		lerp_angle(wind_model.direction_rad, float(target_cfg.get("wind_dir_rad", wind_model.direction_rad)), a),
		lerpf(wind_model.gust_amp_mps, float(target_cfg.get("gust_mps", wind_model.gust_amp_mps)), a),
		8.0,
		lerpf(wind_model.turbulence_intensity, float(target_cfg.get("turbulence", wind_model.turbulence_intensity)), a)
	)
	_update_lighting_and_visibility()

func set_time_of_day(hour: float) -> void:
	time_of_day_h = fposmod(hour, 24.0)
	_update_lighting_and_visibility()

func _update_lighting_and_visibility() -> void:
	# Solar elevation curve: noon (12h) -> +68 deg, 6h/18h -> 0 deg, midnight -> -45 deg
	var phase := ((time_of_day_h - 6.0) / 24.0) * TAU
	sun_elevation_deg = sin(phase) * 68.0
	var day_frac := clampf(sin(phase), 0.0, 1.0)
	sun_energy = lerpf(0.05, 1.45, day_frac) * (1.0 - rain_intensity * 0.45)
	shadow_distance_m = lerpf(180.0, 90.0, clampf(rain_intensity * 0.6 + fog_density * 25.0, 0.0, 1.0))
	# Beer-Lambert-inspired visibility range from fog + rain
	var ext := maxf(0.0005, fog_density + rain_intensity * 0.006)
	visibility_m = clampf(3.0 / ext, 45.0, 6000.0)

func step(dt: float, elapsed_s: float, pos_world: Vector3 = Vector3.ZERO) -> Vector3:
	_wind_vec_world = wind_model.step(dt, elapsed_s, pos_world)
	return _wind_vec_world

func get_shared_wind_world() -> Vector3:
	return _wind_vec_world

func apply_to_environment(env: Environment, sun: DirectionalLight3D) -> void:
	if env != null:
		env.fog_enabled = true
		env.fog_density = fog_density
	if sun != null:
		sun.light_energy = sun_energy
		sun.rotation_degrees.x = -clampf(sun_elevation_deg, -15.0, 85.0)
		sun.directional_shadow_max_distance = shadow_distance_m

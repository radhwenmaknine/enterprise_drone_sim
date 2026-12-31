class_name WeatherSystem
extends RefCounted
## Unified Weather & Time-of-Day System driven by editable WeatherPreset (.tres) Resources.
## Handles smooth progressive transitions, rain/snow/storm lightning, soil wetting & drying,
## and wind-reactive vegetation, water, clouds, and audio (without altering flight_physics wind).

const PRESET_PATHS := {
	"day": "res://resources/weather/day.tres",
	"golden": "res://resources/weather/golden.tres",
	"overcast": "res://resources/weather/overcast.tres",
	"dusk": "res://resources/weather/dusk.tres",
	"night": "res://resources/weather/night.tres",
	"rain": "res://resources/weather/rain.tres",
	"fog": "res://resources/weather/fog.tres",
	"snow": "res://resources/weather/snow.tres",
	"storm": "res://resources/weather/storm.tres",
}

const WeatherPresetScript := preload("res://scripts/weather_preset.gd")

var presets: Dictionary = {}
var target: Resource
var tod_preset: Resource

var cur_pitch := -42.0
var cur_yaw := 34.0
var cur_sun_col := Color(0.96, 0.96, 0.95)
var cur_sun_energy := 1.38
var cur_rim_col := Color(0.76, 0.84, 0.92)
var cur_rim_energy := 0.44
var cur_sky_top := Color(0.22, 0.48, 0.86)
var cur_sky_hor := Color(0.72, 0.84, 0.94)
var cur_ground := Color(0.26, 0.30, 0.24)
var cur_cloud_tint := Color(0.96, 0.97, 1.0)
var cur_rayleigh := Color(0.52, 0.64, 0.78)
var cur_mie := Color(0.86, 0.90, 0.94)
var cur_turbidity := 6.2
var cur_mie_coeff := 0.012
var cur_sky_energy := 1.0
var cur_cloud_cov := 0.44
var cur_fog_col := Color(0.84, 0.88, 0.90)
var cur_fog_dens := 0.0026
var cur_vol_dens := 0.0016
var cur_exposure := 1.02
var cur_rain := 0.0
var cur_snow := 0.0
var cur_thunder := 0.0
var wetness := 0.0

var _lightning_flash := 0.0
var _thunder_cd := 4.5
var _cloud_wind_uv := Vector2.ZERO

func load_presets() -> void:
	for k in PRESET_PATHS:
		var res := ResourceLoader.load(PRESET_PATHS[k])
		if res != null:
			presets[k] = res
	target = presets.get("day")
	tod_preset = target

func set_ambiance(tod_id: String, weather_id: String, immediate: bool = false) -> void:
	if presets.is_empty():
		load_presets()
	tod_preset = presets.get(tod_id, presets.get("day"))
	target = tod_preset if weather_id == "clear" else presets.get(weather_id, tod_preset)
	if immediate and target != null:
		cur_pitch = tod_preset.sun_pitch_deg
		cur_yaw = tod_preset.sun_yaw_deg
		cur_sun_col = target.sun_color
		cur_sun_energy = target.sun_energy
		cur_rim_col = target.rim_color
		cur_rim_energy = target.rim_energy
		cur_sky_top = target.sky_top_col
		cur_sky_hor = target.sky_horizon_col
		cur_ground = target.ground_col
		cur_cloud_tint = target.cloud_tint
		cur_rayleigh = target.rayleigh_color
		cur_mie = target.mie_color
		cur_turbidity = target.turbidity
		cur_mie_coeff = target.mie_coeff
		cur_sky_energy = target.sky_energy
		cur_cloud_cov = target.cloud_coverage
		cur_fog_col = target.fog_color
		cur_fog_dens = target.fog_density
		cur_vol_dens = target.vol_fog_density
		cur_exposure = target.exposure
		cur_rain = target.rain_amount
		cur_snow = target.snow_amount
		cur_thunder = target.thunder_rate

func update(dt: float, wind_live: float, wind_dir: float, env: Environment, sun: DirectionalLight3D, rim: DirectionalLight3D, sky_mat: PhysicalSkyMaterial, vol_sky_mat: ShaderMaterial, world: Dictionary, cam_mode: String, gfx_q: String, exp_scale: float) -> Dictionary:
	if target == null:
		return {"wetness": wetness, "fog_target": 0.0026, "base_exposure": 1.02}
	var rate := clampf(dt * 0.85, 0.0, 1.0)
	var tp_pitch: float = tod_preset.sun_pitch_deg if tod_preset != null else target.sun_pitch_deg
	var tp_yaw: float = tod_preset.sun_yaw_deg if tod_preset != null else target.sun_yaw_deg

	cur_pitch = lerpf(cur_pitch, tp_pitch, rate)
	cur_yaw = lerpf(cur_yaw, tp_yaw, rate)
	cur_sun_col = cur_sun_col.lerp(target.sun_color, rate)
	cur_sun_energy = lerpf(cur_sun_energy, target.sun_energy, rate)
	cur_rim_col = cur_rim_col.lerp(target.rim_color, rate)
	cur_rim_energy = lerpf(cur_rim_energy, target.rim_energy, rate)
	cur_sky_top = cur_sky_top.lerp(target.sky_top_col, rate)
	cur_sky_hor = cur_sky_hor.lerp(target.sky_horizon_col, rate)
	cur_ground = cur_ground.lerp(target.ground_col, rate)
	cur_cloud_tint = cur_cloud_tint.lerp(target.cloud_tint, rate)
	cur_rayleigh = cur_rayleigh.lerp(target.rayleigh_color, rate)
	cur_mie = cur_mie.lerp(target.mie_color, rate)
	cur_turbidity = lerpf(cur_turbidity, target.turbidity, rate)
	cur_mie_coeff = lerpf(cur_mie_coeff, target.mie_coeff, rate)
	cur_sky_energy = lerpf(cur_sky_energy, target.sky_energy, rate)
	cur_cloud_cov = lerpf(cur_cloud_cov, target.cloud_coverage, rate)
	cur_fog_col = cur_fog_col.lerp(target.fog_color, rate)
	cur_fog_dens = lerpf(cur_fog_dens, target.fog_density, rate)
	cur_vol_dens = lerpf(cur_vol_dens, target.vol_fog_density, rate)
	cur_exposure = lerpf(cur_exposure, target.exposure, rate)
	cur_rain = lerpf(cur_rain, target.rain_amount, rate)
	cur_snow = lerpf(cur_snow, target.snow_amount, rate)
	cur_thunder = lerpf(cur_thunder, target.thunder_rate, rate)

	# Soil wetting under rain/storm & progressive drying when clear
	if cur_rain > 0.25:
		wetness = minf(1.0, wetness + dt * 0.14 * cur_rain)
	else:
		wetness = maxf(0.0, wetness - dt * 0.045)

	# Thunderstorm lightning flash + procedural thunder
	if cur_thunder > 0.25:
		_thunder_cd -= dt
		if _thunder_cd <= 0.0:
			_lightning_flash = 3.2
			_thunder_cd = randf_range(4.0, 9.5)
			AudioFx.thunder()
	_lightning_flash = maxf(0.0, _lightning_flash - dt * 11.0)

	# Apply to Sun, Rim, Sky, Fog
	if sun != null:
		sun.rotation_degrees = Vector3(cur_pitch, cur_yaw, 0.0)
		sun.light_color = cur_sun_col.lerp(Color(0.85, 0.92, 1.0), clampf(_lightning_flash * 0.3, 0.0, 1.0))
		sun.light_energy = cur_sun_energy + _lightning_flash
	if rim != null:
		rim.light_color = cur_rim_col
		rim.light_energy = cur_rim_energy + _lightning_flash * 0.4
	if sky_mat != null:
		sky_mat.turbidity = cur_turbidity
		sky_mat.mie_coefficient = cur_mie_coeff
		sky_mat.mie_color = cur_mie
		sky_mat.rayleigh_color = cur_rayleigh
		sky_mat.ground_color = cur_ground
		sky_mat.energy_multiplier = cur_sky_energy + _lightning_flash * 0.35
	if vol_sky_mat != null:
		_cloud_wind_uv += Vector2(cos(wind_dir), sin(wind_dir)) * (0.018 + wind_live * 0.008) * dt
		vol_sky_mat.set_shader_parameter("wind_offset", _cloud_wind_uv)
		vol_sky_mat.set_shader_parameter("cloud_coverage", cur_cloud_cov)
		vol_sky_mat.set_shader_parameter("sky_top_col", cur_sky_top)
		vol_sky_mat.set_shader_parameter("sky_horizon_col", cur_sky_hor)
		vol_sky_mat.set_shader_parameter("ground_col", cur_ground)
		vol_sky_mat.set_shader_parameter("cloud_tint", cur_cloud_tint)
	if env != null and cam_mode != "thermal":
		env.fog_light_color = cur_fog_col
		env.fog_density = cur_fog_dens
		if gfx_q == "ultra":
			env.volumetric_fog_density = cur_vol_dens
		env.tonemap_exposure = cur_exposure * exp_scale

	# Wind reactions: water waves, grass, stars, clouds, audio
	if world != null:
		if world.has("water_mat"):
			(world["water_mat"] as ShaderMaterial).set_shader_parameter("wave_spd", 0.75 + wind_live * 0.14)
		if world.has("stars"):
			(world["stars"] as Node3D).visible = target.show_stars and (cam_mode != "thermal")
		if world.has("cloud_mat"):
			var cm: StandardMaterial3D = world["cloud_mat"]
			cm.albedo_color = Color(cur_cloud_tint.r, cur_cloud_tint.g, cur_cloud_tint.b, 0.78)
		if world.has("instancing"):
			var gmat: ShaderMaterial = world["instancing"].get("grass_mat")
			if gmat != null:
				gmat.set_shader_parameter("wind_strength", clampf(0.15 + wind_live * 0.09, 0.10, 1.45))

	AudioFx.set_weather_audio(wind_live, cur_rain)
	return {
		"wetness": wetness,
		"rain": cur_rain,
		"snow": cur_snow,
		"fog_target": cur_fog_dens,
		"base_exposure": cur_exposure,
	}

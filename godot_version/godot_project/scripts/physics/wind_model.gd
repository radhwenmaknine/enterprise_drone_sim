class_name WindModel
extends RefCounted
## Deterministic & configurable 3D UAV Wind, Gust, and Turbulence Model (SI: m/s, rad).

var base_speed_mps: float = 0.0
var direction_rad: float = 0.0 # World XZ heading of wind vector: (cos(dir), 0, sin(dir))
var gust_amp_mps: float = 0.0
var gust_period_s: float = 8.0
var turbulence_intensity: float = 0.0 # 0.0 (laminar) .. 1.0 (severe)

# Dryden-style 1st-order filtered stochastic turbulence state (deterministic when seeded)
var _rng := RandomNumberGenerator.new()
var _turb_state := Vector3.ZERO
var _wind_world := Vector3.ZERO

func reset(seed_val: int = 42) -> void:
	_rng.seed = seed_val
	_turb_state = Vector3.ZERO
	_wind_world = Vector3.ZERO

func configure(p_speed_mps: float, p_dir_rad: float, p_gust_amp_mps: float = 0.0, p_gust_period_s: float = 8.0, p_turb_intensity: float = 0.0) -> void:
	base_speed_mps = maxf(0.0, p_speed_mps)
	direction_rad = p_dir_rad
	gust_amp_mps = maxf(0.0, p_gust_amp_mps)
	gust_period_s = maxf(0.5, p_gust_period_s)
	turbulence_intensity = clampf(p_turb_intensity, 0.0, 1.0)

func step(dt: float, elapsed_s: float, pos_world: Vector3 = Vector3.ZERO) -> Vector3:
	var safe_dt := clampf(dt, 0.0001, 0.05)
	# 1. Steady mean wind
	var mean_dir := Vector3(cos(direction_rad), 0.0, sin(direction_rad))
	var gust_phase := (TAU / gust_period_s) * elapsed_s
	var gust := gust_amp_mps * maxf(0.0, sin(gust_phase) * 0.65 + 0.35 * sin(gust_phase * 2.3))
	var mean_vec := mean_dir * (base_speed_mps + gust)

	# 2. 1st-order Gauss-Markov / Dryden-like turbulence
	if turbulence_intensity > 0.001:
		var sigma := turbulence_intensity * maxf(1.0, base_speed_mps * 0.25)
		var tau_u := 1.2
		var tau_w := 0.7
		var alpha_h := clampf(safe_dt / tau_u, 0.0, 1.0)
		var alpha_v := clampf(safe_dt / tau_w, 0.0, 1.0)
		var noise := Vector3(
			_rng.randfn(0.0, sigma),
			_rng.randfn(0.0, sigma * 0.45),
			_rng.randfn(0.0, sigma)
		)
		_turb_state.x += (noise.x - _turb_state.x) * alpha_h
		_turb_state.y += (noise.y - _turb_state.y) * alpha_v
		_turb_state.z += (noise.z - _turb_state.z) * alpha_h
	else:
		_turb_state = Vector3.ZERO

	# Subtle spatial shear above ground (1/7 power-law boundary layer approximation)
	var alt_factor := clampf(pow(maxf(0.5, pos_world.y) / 10.0, 0.14), 0.70, 1.25) if pos_world.y > 0.0 else 1.0
	_wind_world = mean_vec * alt_factor + _turb_state
	return _wind_world

func get_wind_world() -> Vector3:
	return _wind_world

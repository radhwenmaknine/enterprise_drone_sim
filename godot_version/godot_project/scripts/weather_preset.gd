class_name WeatherPreset
extends Resource
## Editable weather & time-of-day ambiance Resource (.tres).

@export var id: String = "day"
@export var display_name: String = "Clear Day"
@export_group("Sun & Rim Light")
@export var sun_pitch_deg: float = -42.0
@export var sun_yaw_deg: float = 34.0
@export var sun_color: Color = Color(0.96, 0.96, 0.95)
@export var sun_energy: float = 1.38
@export var rim_color: Color = Color(0.76, 0.84, 0.92)
@export var rim_energy: float = 0.44
@export_group("Sky & Clouds")
@export var sky_top_col: Color = Color(0.22, 0.48, 0.86)
@export var sky_horizon_col: Color = Color(0.72, 0.84, 0.94)
@export var ground_col: Color = Color(0.26, 0.30, 0.24)
@export var cloud_tint: Color = Color(0.96, 0.97, 1.0)
@export var rayleigh_color: Color = Color(0.52, 0.64, 0.78)
@export var mie_color: Color = Color(0.86, 0.90, 0.94)
@export var turbidity: float = 6.2
@export var mie_coeff: float = 0.012
@export var sky_energy: float = 1.0
@export var cloud_coverage: float = 0.44
@export var show_stars: bool = false
@export_group("Fog & Exposure")
@export var fog_color: Color = Color(0.84, 0.88, 0.90)
@export var fog_density: float = 0.0026
@export var vol_fog_density: float = 0.0016
@export var exposure: float = 1.02
@export_group("Precipitation & Storm")
@export var rain_amount: float = 0.0
@export var snow_amount: float = 0.0
@export var thunder_rate: float = 0.0
@export var wind_hint: float = 2.5

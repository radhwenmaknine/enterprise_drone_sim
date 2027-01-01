class_name GroundEffectModel
extends RefCounted
## Cheeseman-Bennett In-Ground-Effect (IGE) rotor thrust augmentation model.
## Reference: Cheeseman & Bennett (1955), NASA/AHS rotorcraft ground effect approximation.

var prop_radius_m: float = 0.31
var max_ige_gain: float = 1.28
var active_range_radii: float = 5.0
var last_factor: float = 1.0

func configure(p_prop_radius_m: float, p_max_gain: float = 1.28, p_range_radii: float = 5.0) -> void:
	prop_radius_m = maxf(0.05, p_prop_radius_m)
	max_ige_gain = clampf(p_max_gain, 1.0, 1.5)
	active_range_radii = maxf(1.0, p_range_radii)

func compute_factor(agl_m: float, horiz_airspeed_mps: float = 0.0) -> float:
	if agl_m >= prop_radius_m * active_range_radii:
		last_factor = 1.0
		return last_factor
	var h_eff := maxf(prop_radius_m * 0.6, agl_m)
	var ratio := prop_radius_m / (4.0 * h_eff)
	var static_ige := clampf(1.0 / maxf(0.55, 1.0 - ratio * ratio), 1.0, max_ige_gain)
	# Forward airspeed washes out ground cushion smoothly above ~4 m/s
	var speed_washout := clampf(1.0 - (horiz_airspeed_mps / 8.0), 0.15, 1.0)
	last_factor = 1.0 + (static_ige - 1.0) * speed_washout
	return last_factor

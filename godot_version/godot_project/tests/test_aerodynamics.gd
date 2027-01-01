extends SceneTree
## Aerodynamic, Wind, Ground-Effect & Air-Density Test Suite
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_aerodynamics.gd

var passed := 0
var failed := 0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _initialize() -> void:
	var aero_s: GDScript = load("res://scripts/physics/aerodynamic_model.gd")
	var aero = aero_s.new()
	aero.configure(Vector3(0.10, 0.12, 0.10), Vector3(0.05, 0.10, 0.05), 0.45, 0.31)
	var dt := 1.0 / 240.0

	# 1. Zero-wind hover behavior (zero drag at zero velocity)
	aero.wind.reset(42)
	aero.wind.configure(0.0, 0.0, 0.0, 8.0, 0.0)
	var w0: Dictionary = aero.compute_aero_wrench(dt, 0.0, Vector3(0, 20, 0), Vector3.ZERO, Vector3.ZERO, 1.0, 20.0, 15.0)
	_assert((w0["drag_force_world"] as Vector3).length() < 1e-6, "Zero-wind stationary drone experiences zero drag")

	# 2. Headwind (drone moving -Z forward at 5 m/s, wind blowing +Z at 5 m/s -> rel airspeed = -10 m/s)
	aero.wind.configure(5.0, PI * 0.5, 0.0, 8.0, 0.0) # +Z wind
	var w_head: Dictionary = aero.compute_aero_wrench(dt, 0.0, Vector3(0, 10, 0), Vector3(0, 0, -5.0), Vector3.ZERO, 1.0, 10.0, 15.0)
	var df_head: Vector3 = w_head["drag_force_world"]
	_assert(df_head.z > 4.0, "Headwind increases drag opposing forward motion (Fz=%.3f N)" % df_head.z)

	# 3. Tailwind (drone moving -Z at 5 m/s, wind blowing -Z at 5 m/s -> rel airspeed ~ 0)
	aero.wind.configure(5.0, -PI * 0.5, 0.0, 8.0, 0.0) # -Z wind
	var w_tail: Dictionary = aero.compute_aero_wrench(dt, 0.0, Vector3(0, 10, 0), Vector3(0, 0, -5.0), Vector3.ZERO, 1.0, 10.0, 15.0)
	var df_tail: Vector3 = w_tail["drag_force_world"]
	_assert(df_tail.length() < df_head.length() * 0.1, "Tailwind reduces relative drag vs headwind (|F_tail|=%.3f < |F_head|=%.3f)" % [df_tail.length(), df_head.length()])

	# 4. Crosswind (+X wind on stationary drone -> +X drag push)
	aero.wind.configure(8.0, 0.0, 0.0, 8.0, 0.0) # +X wind
	var w_cross: Dictionary = aero.compute_aero_wrench(dt, 0.0, Vector3(0, 10, 0), Vector3.ZERO, Vector3.ZERO, 1.0, 10.0, 15.0)
	var df_cross: Vector3 = w_cross["drag_force_world"]
	_assert(df_cross.x > 2.0 and absf(df_cross.z) < 1e-4, "Crosswind produces lateral +X force only (Fx=%.3f N)" % df_cross.x)

	# 5. Gust & deterministic turbulence response
	aero.wind.reset(123)
	aero.wind.configure(4.0, 0.0, 4.0, 4.0, 0.3)
	var max_wind_x := 0.0
	for k in range(240 * 4):
		var wg: Dictionary = aero.compute_aero_wrench(dt, float(k) * dt, Vector3(0, 10, 0), Vector3.ZERO, Vector3.ZERO, 1.0, 10.0, 15.0)
		max_wind_x = maxf(max_wind_x, (wg["wind_world"] as Vector3).x)
	_assert(max_wind_x > 6.5, "Gust + turbulence raises peak wind above steady 4.0 m/s (peak=%.2f m/s)" % max_wind_x)

	# 6. Ground-effect response (AGL=0.25m vs AGL=10m)
	aero.wind.configure(0.0, 0.0, 0.0, 8.0, 0.0)
	var w_ige_low: Dictionary = aero.compute_aero_wrench(dt, 0.0, Vector3(0, 0.25, 0), Vector3.ZERO, Vector3.ZERO, 1.0, 0.25, 15.0)
	var w_ige_high: Dictionary = aero.compute_aero_wrench(dt, 0.0, Vector3(0, 10.0, 0), Vector3.ZERO, Vector3.ZERO, 1.0, 10.0, 15.0)
	_assert(float(w_ige_low["ige_factor"]) > 1.10 and absf(float(w_ige_high["ige_factor"]) - 1.0) < 1e-5, "Ground effect boosts thrust near ground (IGE_0.25=%.3f, IGE_10=%.3f)" % [float(w_ige_low["ige_factor"]), float(w_ige_high["ige_factor"])])

	# 7. Air-density changes (Sea level 15C vs High altitude 3000m @ 35C)
	var rho_sl: float = aero.update_atmosphere(0.0, 15.0)
	var rho_high: float = aero.update_atmosphere(3000.0, 35.0)
	_assert(absf(rho_sl - 1.225) < 0.01 and rho_high < rho_sl * 0.75, "Air density decreases with altitude/temperature (SL=%.3f, 3000m/35C=%.3f kg/m3)" % [rho_sl, rho_high])

	print("=== TEST AERODYNAMICS SUMMARY: %d passed, %d failed ===" % [passed, failed])
	quit(1 if failed > 0 else 0)

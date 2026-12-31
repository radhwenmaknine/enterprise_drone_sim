extends SceneTree
## Phase E Mandatory Tests (Tests 1-10): GPS Position Hold & Altitude Hold in Real Jolt 240 Hz Space
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_nav_hold.gd

var passed := 0
var failed := 0
var rb: RigidBody3D
var fp
var dd
var spec: Dictionary
var t := 0.0
var phase := 1
var phase_t := 0.0
var gps_failed := false
var hold_ref_xz := Vector2.ZERO
var hold_ref_alt := 0.0
var peak_dist_t3 := 0.0
var peak_alt_t6 := 0.0
var pos_before_t7 := Vector3.ZERO

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _initialize() -> void:
	var dd_s: GDScript = load("res://scripts/drone_data.gd")
	dd = dd_s.new()
	var fp_s: GDScript = load("res://scripts/flight_physics.gd")
	var nc_s: GDScript = load("res://scripts/nav_hold_config.gd")
	spec = dd.SPECS["mavic3t"].duplicate(true)

	var world_root := Node3D.new()
	get_root().add_child(world_root)

	rb = RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs
	rb.add_child(cs)
	world_root.add_child(rb)
	rb.global_position = Vector3(5.0, 15.0, -3.0)

	fp = fp_s.new()
	fp.nav_config = nc_s.new()
	fp.reset(spec)
	fp.apply_body_properties(rb, spec)
	fp.imu_sensors.est_alt = 15.0
	fp.imu_sensors.baro_alt = 15.0
	fp.imu_sensors.gps_pos = Vector2(5.0, -3.0)

	# TEST 10a: Geodetic conversion roundtrip & NavHoldConfig sanity
	var ll: Dictionary = dd.world_to_latlon(Vector3(125.0, 0.0, -84.0))
	var xz: Vector2 = dd.latlon_to_world(float(ll["lat"]), float(ll["lon"]))
	_assert(xz.distance_to(Vector2(125.0, -84.0)) < 0.05, "TEST 10a: Geodetic world<->latlon roundtrip < 0.05m (err=%.4fm)" % xz.distance_to(Vector2(125.0, -84.0)))
	_assert(fp.nav_config.kp_pos > 0.0 and fp.nav_config.kp_alt > 0.0, "TEST 10b: NavHoldConfig parameters initialized")

func _physics_process(delta: float) -> bool:
	t += delta
	phase_t += delta
	var sticks := {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}
	var mode := "pos_hold"

	fp.imu_sensors.update_nav(delta, rb.global_position, rb.linear_velocity, spec, Vector2(-7.6, -4.8), false, gps_failed, false, fp.nav_config)

	match phase:
		1:
			# Warmup & TEST 1: Activation Position Hold + TEST 4: Activation Altitude Hold
			mode = "pos_hold"
			if phase_t >= 1.0:
				_assert(fp.pos_hold_active, "TEST 1: Position Hold active on centered sticks")
				var latch_err := Vector2(fp.hold_pos.x - rb.global_position.x, fp.hold_pos.z - rb.global_position.z).length()
				_assert(latch_err < 0.8, "TEST 1b: hold_pos latched near current position (err=%.3fm)" % latch_err)
				_assert(fp.alt_hold_active, "TEST 4: Altitude Hold active on centered throttle")
				_assert(absf(fp.hold_alt - rb.global_position.y) < 0.5, "TEST 4b: hold_alt latched near current altitude (err=%.3fm)" % absf(fp.hold_alt - rb.global_position.y))
				hold_ref_xz = Vector2(fp.hold_pos.x, fp.hold_pos.z)
				hold_ref_alt = fp.hold_alt
				phase = 2; phase_t = 0.0
		2:
			# TEST 2 & TEST 5: Steady horizontal & vertical hold for 3.0s
			mode = "pos_hold"
			if phase_t >= 3.0:
				var h_drift := Vector2(rb.global_position.x - hold_ref_xz.x, rb.global_position.z - hold_ref_xz.y).length()
				var v_drift := absf(rb.global_position.y - hold_ref_alt)
				_assert(h_drift < 0.8, "TEST 2: Horizontal hold drift < 0.8m over 3s (got %.3fm)" % h_drift)
				_assert(v_drift < 0.4, "TEST 5: Vertical hold drift < 0.4m over 3s (got %.3fm)" % v_drift)
				# Trigger TEST 3 horizontal disturbance
				rb.apply_central_impulse(Vector3(3.2, 0.0, -2.4) * rb.mass)
				peak_dist_t3 = 0.0
				phase = 3; phase_t = 0.0
		3:
			# TEST 3: Horizontal disturbance recovery
			mode = "pos_hold"
			var d := Vector2(rb.global_position.x - hold_ref_xz.x, rb.global_position.z - hold_ref_xz.y).length()
			peak_dist_t3 = maxf(peak_dist_t3, d)
			if phase_t >= 5.0:
				_assert(peak_dist_t3 > 0.5 and d < 1.0, "TEST 3: Horizontal disturbance recovery (peak=%.2fm -> final=%.2fm)" % [peak_dist_t3, d])
				# Trigger TEST 6 vertical disturbance
				rb.apply_central_impulse(Vector3(0.0, 2.8, 0.0) * rb.mass)
				peak_alt_t6 = 0.0
				phase = 4; phase_t = 0.0
		4:
			# TEST 6: Vertical disturbance recovery
			mode = "alt_hold"
			var av := absf(rb.global_position.y - hold_ref_alt)
			peak_alt_t6 = maxf(peak_alt_t6, av)
			if phase_t >= 4.5:
				_assert(peak_alt_t6 > 0.4 and av < 0.5, "TEST 6: Vertical disturbance recovery (peak=%.2fm -> final=%.2fm)" % [peak_alt_t6, av])
				pos_before_t7 = rb.global_position
				phase = 5; phase_t = 0.0
		5:
			# TEST 7: Pilot command priority (forward + climb for 1.5s, then release)
			mode = "pos_hold"
			if phase_t < 1.5:
				sticks["ry"] = 0.7
				sticks["ly"] = 0.5
				if phase_t > 0.3 and phase_t < 0.35:
					_assert(not fp.pos_hold_active and not fp.alt_hold_active, "TEST 7a: Pilot stick overrides Pos Hold & Alt Hold")
			elif phase_t >= 2.5:
				var moved_h := Vector2(rb.global_position.x - pos_before_t7.x, rb.global_position.z - pos_before_t7.z).length()
				var climbed := rb.global_position.y - pos_before_t7.y
				_assert(moved_h > 1.5 and climbed > 1.0, "TEST 7b: Drone moved under pilot input (dh=%.2fm, dy=%.2fm)" % [moved_h, climbed])
				_assert(fp.pos_hold_active and fp.alt_hold_active, "TEST 7c: Pos Hold & Alt Hold re-engaged at new target on stick release")
				phase = 6; phase_t = 0.0
		6:
			# TEST 8: Mode transitions (manual -> stabilize -> alt_hold -> pos_hold)
			if phase_t < 0.4:
				mode = "manual"
			elif phase_t < 0.8:
				mode = "stabilize"
			elif phase_t < 1.2:
				mode = "alt_hold"
			else:
				mode = "pos_hold"
			if phase_t >= 1.8:
				var eul := rb.global_transform.basis.get_euler(EULER_ORDER_YXZ)
				var att_ok := absf(rad_to_deg(eul.x)) < 25.0 and absf(rad_to_deg(eul.z)) < 25.0
				_assert(att_ok and not is_nan(rb.global_position.y), "TEST 8: Clean mode transitions manual->stabilize->alt_hold->pos_hold")
				gps_failed = true
				phase = 7; phase_t = 0.0
		7:
			# TEST 9: GPS loss fallback
			mode = "pos_hold"
			if phase_t >= 0.6 and phase_t < 1.2:
				if phase_t > 0.7 and phase_t < 0.75:
					_assert(fp.gps_degraded_alert and not fp.pos_hold_active and fp.effective_mode == "alt_hold", "TEST 9a: GPS loss triggers alert & safe fallback to alt_hold")
					_assert(fp.alt_hold_active, "TEST 9b: Altitude Hold remains active during GPS loss")
			elif phase_t >= 1.2:
				gps_failed = false
			if phase_t >= 2.2:
				_assert(not fp.gps_degraded_alert and fp.pos_hold_active, "TEST 9c: GPS recovery restores Position Hold")
				print("=== TEST NAV HOLD SUMMARY: %d passed, %d failed ===" % [passed, failed])
				if dd != null: dd.free()
				return true

	fp.step_body(rb, delta, spec, mode, sticks, maxf(0.0, rb.global_position.y), t, 0.0, 0.0, true)
	return false

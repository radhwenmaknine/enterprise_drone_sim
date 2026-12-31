extends SceneTree
## Phase D Mandatory Stability Controller Tests (Tests 1-7) in Real Jolt 240 Hz Space
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_stability_controller.gd

var passed := 0
var failed := 0
var rb: RigidBody3D
var fp
var spec: Dictionary
var step_idx := 0
var t := 0.0

func _assert(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		print("[PASS] ", msg)
	else:
		failed += 1
		printerr("[FAIL] ", msg)

func _initialize() -> void:
	var dd_s: GDScript = load("res://scripts/drone_data.gd")
	var dd = dd_s.new()
	var fp_s: GDScript = load("res://scripts/flight_physics.gd")
	spec = dd.SPECS["mavic3t"].duplicate(true)

	var world_root := Node3D.new()
	get_root().add_child(world_root)

	rb = RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs
	rb.add_child(cs)
	world_root.add_child(rb)
	rb.global_position = Vector3(0.0, 12.0, 0.0)

	fp = fp_s.new()
	fp.reset(spec)
	fp.apply_body_properties(rb, spec)

func _att_deg() -> Vector2:
	var e := rb.global_transform.basis.get_euler(EULER_ORDER_YXZ)
	return Vector2(rad_to_deg(e.x), rad_to_deg(e.z))

func _physics_process(delta: float) -> bool:
	t += delta
	step_idx += 1
	var agl := maxf(0.0, rb.global_position.y)

	if step_idx <= 360:
		# TEST 1: Drone horizontal (with IMU noise & complementary filter active)
		fp.step_body(rb, delta, spec, "normal", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 360:
			var a := _att_deg()
			_assert(absf(a.x) < 3.0 and absf(a.y) < 3.0 and is_finite(a.x), "TEST 1: Horizontal attitude maintained with IMU (pitch=%.2f°, roll=%.2f°)" % [a.x, a.y])

	elif step_idx <= 600:
		# TEST 2: Inclinaison laterale (Roll right)
		fp.step_body(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": 0.7, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 600:
			var a := _att_deg()
			_assert(absf(a.y) > 8.0 and absf(a.y) < 38.0, "TEST 2: Lateral Roll tilts & stabilizes (roll=%.2f°)" % a.y)

	elif step_idx <= 1080:
		# TEST 3: Inclinaison avant puis arriere (Pitch)
		var ry_cmd := 0.7 if step_idx <= 840 else -0.7
		fp.step_body(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": ry_cmd}, agl, t, 0.0, 0.0, true)
		if step_idx == 840:
			var a_fwd := _att_deg()
			_assert(a_fwd.x < -8.0, "TEST 3a: Forward Pitch tilts nose down (pitch=%.2f°)" % a_fwd.x)
		elif step_idx == 1080:
			var a_back := _att_deg()
			_assert(a_back.x > 6.0, "TEST 3b: Backward Pitch tilts nose up (pitch=%.2f°)" % a_back.x)

	elif step_idx <= 1320:
		# TEST 4: Rotation sur l'axe vertical (Yaw)
		fp.step_body(rb, delta, spec, "normal", {"lx": 0.75, "ly": 0.0, "rx": 0.0, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 1320:
			var wy := rb.angular_velocity.y
			_assert(absf(wy) > 0.25 and absf(wy) < 4.0, "TEST 4: Smooth Yaw rotation controlled (wy=%.2f rad/s)" % wy)

	elif step_idx <= 1680:
		# TEST 5: Relachement des commandes -> retour a l'horizontale
		fp.step_body(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 1680:
			var a := _att_deg()
			_assert(absf(a.x) < 2.5 and absf(a.y) < 2.5, "TEST 5: Stick release returns to level (pitch=%.2f°, roll=%.2f°)" % [a.x, a.y])

	elif step_idx <= 2040:
		# TEST 6: Perturbations physiques -> recuperation
		if step_idx == 1685:
			rb.apply_torque_impulse(Vector3(0.08, 0.0, -0.08))
		fp.step_body(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 2040:
			var a := _att_deg()
			_assert(absf(a.x) < 3.5 and absf(a.y) < 3.5, "TEST 6: Recovers from physical torque disturbance (pitch=%.2f°, roll=%.2f°)" % [a.x, a.y])

	elif step_idx <= 2400:
		# TEST 7: Changements rapides de commande
		var rx_fast := 1.0 if ((step_idx / 40) % 2 == 0) else -1.0
		fp.step_body(rb, delta, spec, "atti", {"lx": 0.0, "ly": 0.0, "rx": rx_fast, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 2400:
			var a := _att_deg()
			_assert(is_finite(a.x) and is_finite(a.y) and absf(a.x) < 45.0 and absf(a.y) < 45.0, "TEST 7: Rapid stick reversals remain stable (pitch=%.2f°, roll=%.2f°)" % [a.x, a.y])
			print("=======================================")
			print("STABILITY CONTROLLER SUMMARY: %d passed, %d failed" % [passed, failed])
			print("=======================================")
			quit(1 if failed > 0 else 0)
			return true
	return false

extends SceneTree
## Phase D Integration Tests for 240 Hz RigidBody3D Quadrotor Physics (Real Jolt Space)
## Run: Godot_v4.3-stable_win64_console.exe --headless --path godot_project --script res://tests/test_flight_dynamics.gd

var passed := 0
var failed := 0
var rb: RigidBody3D
var fp
var spec: Dictionary
var step_idx := 0
var t := 0.0
var hover_y := 0.0
var start_z := 0.0
var v_before := 0.0
var y_before := 0.0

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

	# Ground collider
	var gnd := StaticBody3D.new()
	var gcs := CollisionShape3D.new()
	var gsh := BoxShape3D.new(); gsh.size = Vector3(100, 1, 100)
	gcs.shape = gsh; gcs.position = Vector3(0, -0.5, 0)
	gnd.add_child(gcs)
	world_root.add_child(gnd)

	rb = RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new(); bs.size = Vector3(0.4, 0.2, 0.4)
	cs.shape = bs
	rb.add_child(cs)
	world_root.add_child(rb)
	rb.global_position = Vector3(0.0, 0.15, 0.0)

	fp = fp_s.new()
	fp.reset(spec)
	fp.apply_body_properties(rb, spec)

	_assert(absf(rb.mass - float(spec["mass_kg"])) < 0.001, "1. RigidBody3D mass matches spec")
	_assert(rb.inertia.length() > 0.01 and rb.center_of_mass_mode == RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM, "1b. RigidBody3D inertia & custom CoM configured")

func _physics_process(delta: float) -> bool:
	t += delta
	step_idx += 1
	var agl := maxf(0.0, rb.global_position.y - 0.15)
	if step_idx <= 360:
		# Phase 2: Takeoff (ly = 0.85)
		fp.step_body(rb, delta, spec, "normal", {"lx": 0.0, "ly": 0.85, "rx": 0.0, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 360:
			_assert(rb.global_position.y > 1.5 and rb.linear_velocity.y > 0.5, "2. Takeoff climbs cleanly via T = kT * omega^2 (y=%.2fm)" % rb.global_position.y)
			hover_y = rb.global_position.y
	elif step_idx <= 720:
		# Phase 3: Hover
		fp.step_body(rb, delta, spec, "normal", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 720:
			_assert(absf(rb.linear_velocity.y) < 0.8 and rb.global_position.y > hover_y - 1.0, "3. Hover maintains altitude stability (vy=%.2f m/s)" % rb.linear_velocity.y)
			start_z = rb.global_position.z
	elif step_idx <= 1080:
		# Phase 4 & 6: Horizontal movement & Acceleration
		fp.step_body(rb, delta, spec, "normal", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.85}, agl, t, 0.0, 0.0, true)
		if step_idx == 1080:
			_assert(rb.global_position.z < start_z - 1.0 and rb.linear_velocity.z < -1.0, "4 & 6. Horizontal movement & acceleration forward (vz=%.2f m/s)" % rb.linear_velocity.z)
			v_before = absf(rb.linear_velocity.z)
	elif step_idx <= 1200:
		# Phase 5: Yaw rotation
		fp.step_body(rb, delta, spec, "normal", {"lx": 0.8, "ly": 0.0, "rx": 0.0, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 1200:
			_assert(absf(rb.angular_velocity.y) > 0.3, "5. Yaw stick produces real RigidBody3D angular velocity (wy=%.2f rad/s)" % rb.angular_velocity.y)
	elif step_idx <= 1680:
		# Phase 7: Deceleration
		fp.step_body(rb, delta, spec, "normal", {"lx": 0.0, "ly": 0.0, "rx": 0.0, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 1680:
			_assert(absf(rb.linear_velocity.z) < v_before * 0.45, "7. Deceleration & braking reduce horizontal speed (%.2f -> %.2f m/s)" % [v_before, absf(rb.linear_velocity.z)])
			y_before = rb.global_position.y
	elif step_idx <= 2040:
		# Phase 8: Landing
		fp.step_body(rb, delta, spec, "normal", {"lx": 0.0, "ly": -0.8, "rx": 0.0, "ry": 0.0}, agl, t, 0.0, 0.0, true)
		if step_idx == 2040:
			_assert(rb.global_position.y < y_before - 0.5, "8. Landing descends cleanly (%.2fm -> %.2fm)" % [y_before, rb.global_position.y])
			_assert(float(fp.energy_used_wh) > 0.0 and float(fp.battery_pct) < 100.0, "10. Energy consumption & battery drain active (used=%.5f Wh)" % fp.energy_used_wh)
			print("=======================================")
			print("FLIGHT DYNAMICS TEST SUMMARY: %d passed, %d failed" % [passed, failed])
			print("=======================================")
			quit(1 if failed > 0 else 0)
			return true
	return false

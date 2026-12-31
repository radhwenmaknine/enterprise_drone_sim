extends SceneTree
## Live Main.tscn Diagnostic: traces Input -> Sticks -> PID -> Mixer -> Motors -> RigidBody3D

var main_node: Node
var frame_idx := 0

func _initialize() -> void:
	var scn: PackedScene = load("res://scenes/Main.tscn")
	main_node = scn.instantiate()
	get_root().add_child(main_node)

func _send_key(kc: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = kc
	ev.keycode = kc
	ev.pressed = pressed
	Input.parse_input_event(ev)

func _dump(tag: String) -> void:
	var fp = main_node.flight_phys
	var rb: RigidBody3D = main_node.drone_rb
	var e := rb.global_transform.basis.get_euler(EULER_ORDER_YXZ)
	var tot_f := 0.0
	for f in fp.motor_thrust: tot_f += f
	print("[%s] state=%s mode=%s modal=%s sticks=(%.2f,%.2f,%.2f,%.2f) pos=(%.2f,%.2f,%.2f) vel=(%.2f,%.2f,%.2f) att=(P:%.1f,Y:%.1f,R:%.1f) imu=(P:%.1f,R:%.1f) sp_att=(%.1f,%.1f) err_att=(%.1f,%.1f) m_cmd=(%.2f,%.2f,%.2f,%.2f) tot_F=%.1fN" % [
		tag, main_node.flight_state, main_node.flight_mode, str(main_node.modal_open),
		main_node.last_sticks["lx"], main_node.last_sticks["ly"], main_node.last_sticks["rx"], main_node.last_sticks["ry"],
		rb.global_position.x, rb.global_position.y, rb.global_position.z,
		rb.linear_velocity.x, rb.linear_velocity.y, rb.linear_velocity.z,
		rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z),
		rad_to_deg(fp.imu_sensors.est_pitch), rad_to_deg(fp.imu_sensors.est_roll),
		fp.dbg_state["sp_att"].x, fp.dbg_state["sp_att"].y,
		fp.dbg_state["err_att"].x, fp.dbg_state["err_att"].y,
		fp.motor_cmd[0], fp.motor_cmd[1], fp.motor_cmd[2], fp.motor_cmd[3],
		tot_f
	])

func _process(_delta: float) -> bool:
	frame_idx += 1
	if frame_idx == 10:
		_dump("INIT")
		_send_key(KEY_W, true)
	elif frame_idx == 70:
		_dump("TAKEOFF_W")
		_send_key(KEY_W, false)
	elif frame_idx == 110:
		_dump("HOVER")
		_send_key(KEY_UP, true)
	elif frame_idx == 170:
		_dump("PITCH_FWD_UP")
		_send_key(KEY_UP, false)
		_send_key(KEY_RIGHT, true)
	elif frame_idx == 230:
		_dump("ROLL_RIGHT")
		_send_key(KEY_RIGHT, false)
		_send_key(KEY_D, true)
	elif frame_idx == 290:
		_dump("YAW_D")
		_send_key(KEY_D, false)
	elif frame_idx == 380:
		_dump("RELEASE_STABILIZE")
		quit(0)
		return true
	return false

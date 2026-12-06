extends Node3D
## Multi-touch driver test — feeds synthetic InputEventScreenTouch/Drag
## events (distinct indices) into the real practice scene and asserts the
## player receives joystick + fire + look input SIMULTANEOUSLY.
## Run: godot --headless --path game res://tests/multitouch_test.tscn

var _failures: Array[String] = []


func _check(cond: bool, label: String) -> void:
	if cond:
		print("MT PASS: ", label)
	else:
		_failures.append(label)
		print("MT FAIL: ", label)


func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	# NOTE: Input.parse_input_event() never reaches _input in this headless
	# setup (verified by probe) — Viewport.push_input delivers the same
	# event objects through the normal _input chain.
	get_viewport().push_input(ev, true)


func _drag(index: int, pos: Vector2, rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	ev.relative = rel
	get_viewport().push_input(ev, true)


func _ready() -> void:
	var scene := (load("res://scenes/practice.tscn") as PackedScene).instantiate()
	add_child(scene)
	for i in 10:
		await get_tree().physics_frame
	var tc := scene.get_node("TouchControls")
	var player := scene.get_node("Player") as PlayerController
	var joy_rect := (tc.get_node("JoystickBase") as Control).get_global_rect()
	var fire_rect := (tc.get_node("Zones/FireZone") as Control).get_global_rect()
	var jump_rect := (tc.get_node("Zones/JumpZone") as Control).get_global_rect()
	print("MT joy_rect=", joy_rect, " fire_rect=", fire_rect, " jump_rect=", jump_rect)
	var joy_center := joy_rect.get_center()
	var fire_center := fire_rect.get_center()
	var jump_center := jump_rect.get_center()

	# 1) Joystick touch (index 0) down + drag right.
	_touch(0, joy_center, true)
	await get_tree().process_frame
	_drag(0, joy_center + Vector2(80, 0), Vector2(80, 0))
	await get_tree().process_frame
	await get_tree().physics_frame
	_check(player.move_input.length() > 0.5, "joystick gives move input")

	# 2) Fire touch (index 1) down while the joystick finger stays down.
	_touch(1, fire_center, true)
	await get_tree().process_frame
	await get_tree().physics_frame
	_check(player.is_shoot_pressed(), "fire held while joystick active")
	_check(player.move_input.length() > 0.5, "move input kept while firing")

	# 3) Look drag (index 2) while joystick + fire are both held.
	var yaw_before := player.rotation.y
	_touch(2, Vector2(640, 200), true)
	await get_tree().process_frame
	_drag(2, Vector2(740, 200), Vector2(100, 0))
	await get_tree().process_frame
	_check(absf(player.rotation.y - yaw_before) > 0.1,
			"look drag rotates camera while joystick+fire held")
	_touch(2, Vector2(740, 200), false)
	await get_tree().process_frame

	# 4) Drag the fire finger out of its zone: shooting stops, joystick not.
	_drag(1, fire_center + Vector2(-500, -300), Vector2(-500, -300))
	await get_tree().process_frame
	_check(not player.is_shoot_pressed(), "fire stops when finger dragged out of zone")
	_check(player.move_input.length() > 0.5, "joystick still active after fire drag-out")
	# Drag back in: shooting resumes.
	_drag(1, fire_center, Vector2(500, 300))
	await get_tree().process_frame
	_check(player.is_shoot_pressed(), "fire resumes when finger dragged back in")

	# 5) Release fire: shooting stops, joystick still active.
	_touch(1, fire_center, false)
	await get_tree().process_frame
	_check(not player.is_shoot_pressed(), "fire release stops shooting")
	_check(player.move_input.length() > 0.5, "joystick still active after fire release")

	# 6) Jump tap (index 3) while the joystick is still held.
	_touch(3, jump_center, true)
	await get_tree().process_frame
	_touch(3, jump_center, false)
	var jumped := false
	for i in 15:
		await get_tree().physics_frame
		if player.velocity.y > 1.0:
			jumped = true
			break
	_check(jumped, "jump triggers while joystick held")

	# 7) Release the joystick: move input zeroes.
	_touch(0, joy_center + Vector2(80, 0), false)
	await get_tree().process_frame
	_check(player.move_input == Vector2.ZERO, "joystick release zeroes move input")

	if _failures.is_empty():
		print("MT RESULT: ALL PASS")
	else:
		print("MT RESULT: FAILURES: ", _failures)
	get_tree().quit()

extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/takeoff_test.gd
## Exercise real input events and the car on a level test lane. Override frames alone
## cannot test the shared keyboard throttle / pitch bindings.

const CLASH_INPUT := preload("res://scripts/input/clash_input.gd")
var failures := 0


func _initialize() -> void:
	UserSettings.load_settings()
	UserSettings.key_overrides.clear()
	UserSettings.pad_overrides.clear()
	UserSettings.sensitivity = 1.0
	UserSettings.invert_y = false
	UserSettings.apply_controls()
	var road := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100, 1, 400)
	shape.shape = box
	road.add_child(shape)
	road.position.y = -0.5
	root.add_child(road)
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _axis(car: CarController, axis: JoyAxis, amount: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 8
	event.axis = axis
	event.axis_value = amount
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	car.active_input().observe(event, car)


func _pad_jump(down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 8
	event.button_index = JOY_BUTTON_A
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _car(source: CarInput = null, lane := 0.0) -> CarController:
	var car := CarController.new()
	car.input_source = source
	car.position = Vector3(lane, 1, 0)
	root.add_child(car)
	return car


func _run() -> void:
	var car := _car()
	await _ticks(45)
	_key(KEY_W)
	await _ticks(60)
	_key(KEY_SPACE)
	await _ticks(12)
	_key(KEY_SPACE, false)
	await _ticks(9)
	var speed := -car.linear_velocity.z
	print("TAKEOFF pitch_deg=%.2f forward_kmh=%.2f" % [car.rotation_degrees.x, speed * 3.6])
	_check(car.airborne and car.jumped and car.throttle == 1.0, "jump keeps held throttle")
	_check(car.pitch_in == 0.0 and absf(car.rotation_degrees.x) < 2.0, "level at 350 ms")
	_key(KEY_SPACE)
	await _ticks(3)
	_check(car.dodging and -car.linear_velocity.z > speed + 10.0, "held W + second jump flips forward")
	_key(KEY_SPACE, false)
	await _ticks(120)
	_check(not car.jumped and car.grounded_wheels >= 3, "held throttle through flip lands on wheels")
	# Simulate a ramp launch without jumping. The previous jump's assist must be gone.
	car.linear_velocity += Vector3.UP * 8.0
	await _ticks(8)
	_check(car.airborne and car.pitch_in == 1.0, "non-jump launch keeps direct pitch control")
	_key(KEY_W, false)
	car.queue_free()

	# Solo Heatball uses the same live bindings as combat, even after rebinding.
	UserSettings.key_overrides.drive_forward = KEY_I
	UserSettings.apply_controls()
	car = _car(SeatInput.new(0, false))
	await _ticks(45)
	_key(KEY_I)
	_key(KEY_SPACE)
	await _ticks(9)
	_key(KEY_SPACE, false)
	_check(car.airborne and car.throttle == 1.0 and car.pitch_in == 0.0, "rebound jump stays level")
	_axis(car, JOY_AXIS_LEFT_Y, -0.6)
	await _ticks(2)
	_check(is_equal_approx(car.pitch_in, 0.5), "stick still controls pitch during keyboard assist")
	_axis(car, JOY_AXIS_LEFT_Y, 0.0)
	_key(KEY_I, false)
	await _ticks(2)
	_key(KEY_I)
	await _ticks(4)
	_check(car.pitch_in == 1.0 and car.angular_velocity.x < -0.5, "fresh press pitches down")
	UserSettings.invert_y = true
	await _ticks(2)
	_check(car.pitch_in == -1.0, "fresh pitch respects inverted controls")
	UserSettings.invert_y = false
	_key(KEY_A)
	_key(KEY_SPACE)
	await _ticks(3)
	_check(car.dodging and car.linear_velocity.x < -8.0 and car.linear_velocity.z < -8.0, "fresh diagonal flip")
	for key in [KEY_I, KEY_A, KEY_SPACE]:
		_key(key, false)
	car.queue_free()
	UserSettings.key_overrides.clear()
	UserSettings.apply_controls()

	# Split controls must not leak between seats. Use both implementations.
	var one := _car(SeatInput.new(0, true), -15.0)
	var two := _car(CLASH_INPUT.new(1, true), 15.0)
	for driver in [one, two]:
		driver.input_source._pair = SeatInput.allocate([8], [])
	await _ticks(45)
	_key(KEY_UP)
	_key(KEY_L)
	await _ticks(2)
	_check(two.throttle == 0 and not two.jumped, "legacy keyboard cluster cannot operate P2")
	_key(KEY_UP, false)
	_key(KEY_L, false)
	_key(KEY_W)
	_axis(two, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _ticks(10)
	_key(KEY_SPACE)
	_pad_jump(true)
	await _ticks(8)
	_key(KEY_SPACE, false)
	_pad_jump(false)
	_check(one.airborne and two.airborne and one.pitch_in == 0.0 and two.pitch_in == 0.0, "both seats jump level")
	_key(KEY_W, false)
	await _ticks(3)
	_key(KEY_SPACE)
	_axis(two, JOY_AXIS_LEFT_X, 1.0)
	_pad_jump(true)
	await _ticks(3)
	_check(one.jumps_done == 2 and not one.dodging and one.linear_velocity.y > 8.0, "release W for neutral double")
	_check(two.dodging and two.linear_velocity.x > 12.0 and two.throttle == 1.0, "P2 throttle + steering right dodges sideways")
	_key(KEY_SPACE, false)
	_axis(two, JOY_AXIS_LEFT_X, 0.0)
	_axis(two, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_pad_jump(false)
	one.queue_free()
	two.queue_free()

	car = _car()
	await _ticks(45)
	_axis(car, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis(car, JOY_AXIS_LEFT_Y, -1.0)
	_key(KEY_SPACE)
	await _ticks(10)
	_check(car.airborne and car.pitch_in == 1.0 and car.throttle == 1.0, "trigger and stick stay independent")
	_axis(car, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(car, JOY_AXIS_LEFT_Y, 0.0)
	_key(KEY_SPACE, false)
	# An independent pitch key remains live even on the initial takeoff.
	UserSettings.rebind("air_pitch_down", false, KEY_T)
	UserSettings.apply_controls()
	_key(KEY_W)
	_key(KEY_T)
	car.active_input().on_takeoff()
	var frame := car.active_input().drive(car)
	_check(not frame.carried_forward and frame.throttle == 1.0 and frame.pitch == 1.0,
		"independent pitch binding stays active while holding throttle")
	_key(KEY_T, false)
	_key(KEY_W, false)
	UserSettings.key_overrides.clear()
	UserSettings.apply_controls()
	print("TAKEOFF_DONE fails=", failures)
	quit(failures)

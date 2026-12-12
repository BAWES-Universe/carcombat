extends SceneTree

## godot --headless --fixed-fps 60 -s tools/controller_seats_test.gd
## Inject separate SDL-layout events. Godot stores both motor strengths even on
## the dummy driver. Physical vibration, light and OS recognition still need a pad.
const A := 8
const B := 9
var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	if not ok:
		_fails += 1


func _button(id: int, button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	event.device = id
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _axis(id: int, axis: JoyAxis, amount: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = amount
	event.device = id
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _run() -> void:
	_check(SeatInput.allocate([], []) == [-1, -1], "both keyboards available")
	_check(SeatInput.allocate([B], []) == [-1, B], "one controller and primary keyboard")
	var pair := SeatInput.allocate([A, B], [])
	_check(pair == [A, B], "two controllers assigned in order")
	_check(SeatInput.allocate([B, A], pair) == pair, "enumeration order cannot swap drivers")
	_check(SeatInput.allocate([A], pair) == [A, -1], "unplug P2 keeps P1")
	_check(SeatInput.allocate([B], pair) == [-1, B], "unplug P1 keeps P2")
	_check(SeatInput.allocate([B, 10], [-1, B]) == [10, B], "replacement fills the vacant seat")

	UserSettings.load_settings()
	UserSettings.pad_overrides.clear()
	UserSettings.sensitivity = 1.0
	UserSettings.invert_y = false
	UserSettings.rumble = 0.5
	UserSettings.apply_controls()
	var solo := LocalCarInput.new()
	_axis(B, JOY_AXIS_TRIGGER_RIGHT, 0.6)
	_button(B, JOY_BUTTON_LEFT_SHOULDER, true)
	_button(B, JOY_BUTTON_RIGHT_STICK, true)
	_check(is_equal_approx(solo.drive(null).throttle, 0.5), "solo trigger works after SDL assigns a new ID")
	_check(solo.weapons(null).mg and Input.is_action_pressed("cam_target"), "solo fire and camera accept a new ID")
	_axis(B, JOY_AXIS_TRIGGER_RIGHT, 0)
	_button(B, JOY_BUTTON_LEFT_SHOULDER, false)
	_button(B, JOY_BUTTON_RIGHT_STICK, false)
	MatchMenu.launch(self, {"map": "junkyard", "mode": "clash", "autostart": true, "countdown": 0.0, "bots": 0})
	for i in 4:
		await process_frame
	var game = current_scene.game
	var feedback = current_scene.get_node("DriveFeedback")
	var p1 = game.seats[0].car.input_source
	var p2 = game.seats[1].car.input_source
	p1._pair = pair
	p2._pair = pair
	_axis(A, JOY_AXIS_TRIGGER_RIGHT, 0.575)
	_axis(B, JOY_AXIS_TRIGGER_LEFT, 0.575)
	_axis(A, JOY_AXIS_LEFT_X, -1.0)
	_button(B, JOY_BUTTON_A, true)
	var first: Dictionary = p1.drive(null)
	var second: Dictionary = p2.drive(null)
	_check(
		is_equal_approx(first.throttle, 0.5) and is_equal_approx(second.throttle, -0.5), "independent analog triggers"
	)
	_check(
		first.steer == 1.0 and second.steer == 0.0 and not first.jump and second.jump, "seat-specific steering and jump"
	)
	_button(B, JOY_BUTTON_A, false)
	_axis(A, JOY_AXIS_TRIGGER_RIGHT, 0)
	_axis(B, JOY_AXIS_TRIGGER_LEFT, 0)
	_axis(A, JOY_AXIS_LEFT_X, 0)
	_button(A, JOY_BUTTON_LEFT_SHOULDER, true)
	_button(B, JOY_BUTTON_Y, true)
	_check(p1.weapons(null).mg and not p2.weapons(null).mg, "L1 fires only P1")
	_check(p2.weapons(null).rocket and not p1.weapons(null).rocket, "Triangle fires only P2")
	_button(A, JOY_BUTTON_LEFT_SHOULDER, false)
	_button(B, JOY_BUTTON_Y, false)
	UserSettings.set_pad_override("boost", JOY_BUTTON_BACK)
	_button(B, JOY_BUTTON_BACK, true)
	_check(p2.drive(null).nitro and not p1.drive(null).nitro, "live remap still respects seat ownership")
	_button(B, JOY_BUTTON_BACK, false)
	UserSettings.pad_overrides.clear()
	feedback._physics_process(1.0 / 60.0)
	var channel = feedback._channels[1]
	_check(feedback._color(1, channel) == FurnaceBay.COLORS[1], "P2 light follows seat colour")
	game.seats[1].health = 1
	_check(feedback._color(1, channel) == Color("ff0718"), "critical armour light")
	game.seats[1].hit_taken.emit({"amount": 40.0})
	_check(Input.get_joy_vibration_strength(B).is_equal_approx(Vector2(0.16, 0.45)), "damage respects rumble strength")
	_check(Input.get_joy_vibration_strength(A) == Vector2.ZERO, "damage does not vibrate the other player")
	channel.pulse(0.1, 0.1, 0.05)
	_check(Input.get_joy_vibration_duration(B) > 0.1, "impact outranks a light tap")
	feedback._on_pad_change(B, false)
	_check(paused and Input.get_joy_vibration_strength(B) == Vector2.ZERO, "unplug pauses offline and releases motors")
	current_scene.get_node("MatchMenu").resume()

	MatchMenu.launch(self, {"mode": "heatball", "seats": "coop", "autostart": true, "countdown": 0.0})
	for i in 4:
		await process_frame
	game = current_scene.game
	feedback = current_scene.get_node("DriveFeedback")
	game.cars[0].input_source._pair = pair
	game.cars[2].input_source._pair = pair
	feedback._physics_process(1.0 / 60.0)
	_check(game.cameras[1].controls.device() == B, "co-op camera uses P2's device on car 3")
	game.ball.struck.emit(game.cars[2], 21.0)
	_check(
		Input.get_joy_vibration_strength(B).y > 0 and Input.get_joy_vibration_strength(A) == Vector2.ZERO,
		"touch routed to co-op P2"
	)
	feedback._channels[1].stop()
	UserSettings.rumble = 0.0
	game.ball.struck.emit(game.cars[2], 30.0)
	_check(Input.get_joy_vibration_strength(B) == Vector2.ZERO, "rumble disabled")
	game.celebration = 1.0
	feedback._physics_process(1.0 / 60.0)
	_check(feedback._color(1, feedback._channels[1]) == Color.WHITE, "goal light even with rumble off")
	current_scene.queue_free()
	await process_frame
	await process_frame
	print("CONTROLLER_SEATS_DONE fails=", _fails)
	quit(_fails)

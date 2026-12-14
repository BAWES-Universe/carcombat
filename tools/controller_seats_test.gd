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


func _axis(id: int, axis: JoyAxis, amount: float) -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = amount
	event.device = id
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	return event


func _independent_layout(p1: SeatInput, p2: SeatInput, car: CarController) -> void:
	# Split partners can make their own swaps. Every remapped action must
	# agree across the event path, held polling and displayed legend.
	UserSettings.set_pad_override("boost", JOY_BUTTON_X, 1)
	UserSettings.set_pad_override("cam_target", JOY_BUTTON_Y, 1)
	UserSettings.set_pad_override("weapon_next", JOY_BUTTON_RIGHT_SHOULDER, 1)
	UserSettings.set_pad_override("weapon_fire", JOY_BUTTON_LEFT_SHOULDER, 1)
	UserSettings.set_pad_override("drive_forward", UserSettings.AXIS + 2 * JOY_AXIS_TRIGGER_LEFT + 1, 1)
	for pad in [A, B]:
		_button(pad, JOY_BUTTON_X, true)
		_button(pad, JOY_BUTTON_Y, true)
		_axis(pad, JOY_AXIS_TRIGGER_LEFT, 0.6)
	var first := p1.drive(null)
	var second := p2.drive(null)
	_check(first.handbrake and not first.nitro and second.nitro and not second.handbrake, "P2-only boost remap")
	_check(is_equal_approx(first.throttle, -0.5) and is_equal_approx(second.throttle, 0.5),
		"P2 swaps triggers without reversing P1")
	_check(p1.pressed("cam_rear") and not p1.tapped("cam_target") and p2.tapped("cam_target"),
		"the same button can hold rear view on P1 and toggle tracking on P2")
	for pad in [A, B]:
		_button(pad, JOY_BUTTON_X, false)
		_button(pad, JOY_BUTTON_Y, false)
		_axis(pad, JOY_AXIS_TRIGGER_LEFT, 0.0)
	_check(p1.label("weapon_fire") == "RB" and p2.label("weapon_fire") == "LB", "per-seat fire hints")
	_check(p1.label("mg_fire") == "LB" and p2.label("mg_fire") == "D-RIGHT", "per-seat MG hints")
	_button(B, JOY_BUTTON_DPAD_RIGHT, true)
	_button(B, JOY_BUTTON_RIGHT_SHOULDER, true)
	_button(B, JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(p2.loadout.selected == "homing", "P2 independently cycles with the right bumper")
	_button(B, JOY_BUTTON_LEFT_SHOULDER, true)
	var frame := p2.weapons(car)
	_check(frame.mg and frame.special and not frame.rocket, "P2 remapped triggers fire together")
	_check(not p1.pressed("weapon_fire") and not p1.pressed("mg_fire"), "P2 remaps do not fire P1")
	_button(B, JOY_BUTTON_LEFT_SHOULDER, false)
	_button(B, JOY_BUTTON_DPAD_RIGHT, false)
	UserSettings.p2_layout.clear()
	UserSettings.apply_controls()
	_check(p2.label("weapon_fire") == "RB" and p2.label("mg_fire") == "LB", "P2 returns to the shared layout")


func _run() -> void:
	_check(SeatInput.allocate([], []) == [-1, -1], "no phantom pad on either seat")
	_check(SeatInput.allocate([B], []) == [-1, B], "one controller and primary keyboard")
	var pair := SeatInput.allocate([A, B], [])
	_check(pair == [A, B], "two controllers assigned in order")
	_check(SeatInput.allocate([B, A], pair) == pair, "enumeration order cannot swap drivers")
	_check(SeatInput.allocate([A], pair) == [A, -1], "unplug P2 keeps P1")
	_check(SeatInput.allocate([B], pair) == [-1, B], "unplug P1 keeps P2")
	_check(SeatInput.allocate([B, 10], [-1, B]) == [10, B], "replacement fills the vacant seat")
	_check(SeatInput.allocate([B, A], [A, A]) == [A, B], "invalid duplicate device assignment cannot merge seats")

	UserSettings.load_settings()
	UserSettings.p2_layout.clear()
	UserSettings.pad_overrides.clear()
	UserSettings.key_overrides.clear()
	UserSettings.prompt_style = "auto"
	UserSettings.sensitivity = 1.0
	UserSettings.invert_y = false
	UserSettings.rumble = 0.5
	UserSettings.apply_controls()
	var solo := LocalCarInput.new()
	solo.observe(_axis(B, JOY_AXIS_TRIGGER_RIGHT, 0.6))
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
	_axis(A, JOY_AXIS_TRIGGER_RIGHT, 0.6)
	_axis(B, JOY_AXIS_TRIGGER_LEFT, 0.6)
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
	SpecialWeapons.of(game.seats[1]).give("homing")
	var car: CarController = game.seats[1].car
	_button(A, JOY_BUTTON_LEFT_SHOULDER, true)
	_button(B, JOY_BUTTON_DPAD_RIGHT, true)
	_button(B, JOY_BUTTON_DPAD_RIGHT, false)
	_check(p1.weapons(null).mg and not p2.weapons(car).mg, "P1 trigger fires only P1")
	_check(p2.loadout.selected == "homing" and p1.loadout.selected == "rocket", "P2 cycles independently")
	_button(B, JOY_BUTTON_DPAD_LEFT, true)
	_button(B, JOY_BUTTON_DPAD_LEFT, false)
	_button(B, JOY_BUTTON_RIGHT_SHOULDER, true)
	_check(p2.weapons(car).rocket and not p1.weapons(null).rocket, "P2 fires only their selected rocket")
	_button(B, JOY_BUTTON_LEFT_SHOULDER, true)
	var simultaneous: Dictionary = p2.weapons(car)
	_check(simultaneous.mg and simultaneous.rocket and not simultaneous.special, "P2 fires both bumpers together")
	_button(A, JOY_BUTTON_LEFT_SHOULDER, false)
	_button(B, JOY_BUTTON_LEFT_SHOULDER, false)
	_button(B, JOY_BUTTON_RIGHT_SHOULDER, false)
	_check(p1.prompt_device() == A and p2.prompt_device() == B, "independent pad prompts")
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_W
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	_axis(A, JOY_AXIS_RIGHT_X, 0.12)
	_button(B, JOY_BUTTON_X, true)
	_check(p1.prompt_device() == -1 and p2.prompt_device() == B, "P2 and stick drift do not steal P1 prompts")
	_check(p1.label("weapon_fire") == "RMB" and p2.label("weapon_fire") == "RB", "mixed seat hints")
	_check(p1.label("mg_fire") == "LMB" and p2.label("mg_fire") == "LB", "mixed MG hints")
	UserSettings.rebind("weapon_fire", false, -MOUSE_BUTTON_XBUTTON2)
	UserSettings.apply_controls()
	var thumb := InputEventMouseButton.new()
	thumb.button_index = MOUSE_BUTTON_XBUTTON2
	thumb.pressed = true
	Input.parse_input_event(thumb)
	Input.flush_buffered_events()
	_check(p1.label("weapon_fire") == "M5" and p2.label("weapon_fire") == "RB", "mouse remap stays local")
	_check(p1.pressed("weapon_fire") and not p2.pressed("weapon_fire"), "mouse side button reaches only P1")
	thumb = thumb.duplicate()
	thumb.pressed = false
	Input.parse_input_event(thumb)
	Input.flush_buffered_events()
	UserSettings.key_overrides.clear()
	UserSettings.apply_controls()
	_check(p1.drive(null).throttle == 1 and p2.drive(null).throttle == 0, "keyboard never drives P2")
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	_button(B, JOY_BUTTON_X, false)
	_axis(A, JOY_AXIS_RIGHT_X, 0.0)
	UserSettings.set_pad_override("weapon_next", UserSettings.AXIS + 2 * JOY_AXIS_TRIGGER_LEFT + 1)
	for value in [0.12, 0.25, 0.5, 0.8, 0.49, 0.9]:
		_axis(B, JOY_AXIS_TRIGGER_LEFT, value)
	_check(p2.loadout.selected == "homing", "remapped trigger debounces crossing and ignores jitter")
	_axis(B, JOY_AXIS_TRIGGER_LEFT, 0.05)
	_axis(B, JOY_AXIS_TRIGGER_LEFT, 0.8)
	_check(p2.loadout.selected == "rocket", "releasing trigger permits another cycle")
	_axis(B, JOY_AXIS_TRIGGER_LEFT, 0.0)
	UserSettings.set_pad_override("boost", JOY_BUTTON_BACK)
	_button(B, JOY_BUTTON_BACK, true)
	_check(p2.drive(null).nitro and not p1.drive(null).nitro, "live remap still respects seat ownership")
	_button(B, JOY_BUTTON_BACK, false)
	UserSettings.pad_overrides.clear()
	UserSettings.apply_controls()
	_independent_layout(p1, p2, car)
	feedback._physics_process(1.0 / 60.0)
	var channel = feedback._channels[1]
	_check(feedback._color(1, channel) == FurnaceBay.COLORS[1], "P2 light follows seat colour")
	var rack := SpecialWeapons.of(game.seats[1])
	rack.equip_signature("police")
	game.seats[1].hit_dealt.emit({"amount": 65.0})
	_check(Input.get_joy_vibration_strength(B).is_equal_approx(Vector2(0.19, 0.045))
		and Input.get_joy_vibration_strength(A) == Vector2.ZERO, "charge cue belongs to P2 only")
	channel._reply_if_due(channel._reply_at)
	_check(Input.get_joy_vibration_strength(B).is_equal_approx(Vector2(0.27, 0.065)),
		"signature cue rises on the second tap")
	rack.clear()
	game.seats[1].health = 1
	_check(feedback._color(1, channel) == Color("ff0718"), "critical armour light")
	game.seats[1].hit_taken.emit({"amount": 40.0})
	_check(Input.get_joy_vibration_strength(B).is_equal_approx(Vector2(0.16, 0.45)), "damage respects rumble strength")
	_check(Input.get_joy_vibration_strength(A) == Vector2.ZERO, "damage does not vibrate the other player")
	channel.pulse(0.1, 0.1, 0.05)
	_check(Input.get_joy_vibration_duration(B) > 0.1, "impact outranks a light tap")
	p2._pair = SeatInput.allocate([A], pair)
	feedback._on_pad_change(B, false)
	_check(paused and Input.get_joy_vibration_strength(B) == Vector2.ZERO, "unplug pauses offline and releases motors")
	_check(p2.prompt_device() == -2 and p2.label("jump") == "—", "disconnected P2 never gets keyboard prompts")
	current_scene.get_node("MatchMenu").resume()
	_check(paused, "cannot resume with P2 disconnected")
	p2._pair = SeatInput.allocate([A, B], p2._pair)
	_button(B, JOY_BUTTON_LEFT_SHOULDER, true)
	_button(B, JOY_BUTTON_RIGHT_SHOULDER, true)
	current_scene.get_node("MatchMenu").resume()
	_check(not paused, "reconnecting P2 unblocks resume")
	var blocked: Dictionary = p2.weapons(car)
	_check(not blocked.mg and not blocked.special and not blocked.rocket, "held bumpers cannot fire through pause")
	_button(B, JOY_BUTTON_LEFT_SHOULDER, false)
	_button(B, JOY_BUTTON_RIGHT_SHOULDER, false)
	_button(B, JOY_BUTTON_LEFT_SHOULDER, true)
	_check(p2.weapons(car).mg, "fresh MG pull after reconnection")
	_button(B, JOY_BUTTON_LEFT_SHOULDER, false)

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

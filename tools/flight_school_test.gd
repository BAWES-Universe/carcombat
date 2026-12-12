extends SceneTree
## godot --headless --fixed-fps 60 -s tools/flight_school_test.gd
## Play through the tutorial using the same events as solo combat.
const SCHOOL := preload("res://scripts/game/runway_drills.gd")
var failed := 0
var trial


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 8
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _pad_flip() -> void:
	for press in [true, false, true, false]:
		if not press:
			_axis(JOY_AXIS_LEFT_Y, 1.0)
		var event := InputEventJoypadButton.new()
		event.device = 8
		event.button_index = JOY_BUTTON_A
		event.pressed = press
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await _step(6)
	_axis(JOY_AXIS_LEFT_Y, 0.0)


func _step(n: int) -> void:
	for i in n:
		await physics_frame


func _check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failed += 1


func _reach(index: int) -> bool:
	for i in 225:
		if trial.stage == index:
			break
		await physics_frame
	_check(trial.stage == index, "stage %d" % index)
	if trial.stage != index:
		print("school stopped at stage ", trial.stage, " car ", trial.car.position, " reason ", trial._reason)
		quit(1)
		return false
	await _step(24)
	return true


func _run() -> void:
	MatchMenu.launch(self, SCHOOL.options())
	await _step(6)
	trial = current_scene.get_node("FlightSchool")
	UserSettings.key_overrides.clear()
	UserSettings.pad_overrides.clear()
	UserSettings.invert_y = false
	UserSettings.apply_controls()
	_check(not trial.game.options.career, "practice has no career rewards")
	await _step(23)
	_key(KEY_W)
	await _step(30)
	_key(KEY_SPACE)
	await _step(13)
	_key(KEY_SPACE, false)
	await _step(65)
	_key(KEY_W, false)
	if not await _reach(1): return
	UserSettings.invert_y = true
	await _pad_flip()
	_check(trial.car.dodging and trial.car._dodge_fwd > 0, "inverted stick pulled back flips forward")
	await _step(100)
	_check(not trial._dodge and trial._complete <= 0 and trial.stage == 1, "stick-only landing clears the attempt")
	UserSettings.invert_y = false
	_key(KEY_W)
	await _step(24)
	_key(KEY_SPACE)
	await _step(6)
	_key(KEY_SPACE, false)
	await _step(6)
	_key(KEY_SPACE)
	await _step(6)
	_key(KEY_SPACE, false)
	await _step(65)
	if not await _reach(2): return
	_check(trial._elapsed == 0 and trial.car.position.distance_to(SCHOOL.START) < 1.0, "held W waits at the line")
	_key(KEY_W, false)
	# Make no move on the first pass. The instructor must hit us and retry.
	await _step(298)
	_check(trial._retry > 0 and trial.game.player.health < 100, "missed dodge takes live damage and retries")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await _step(100)
	_check(trial._elapsed == 0 and trial.car.position.distance_to(SCHOOL.START) < 1.0, "held R2 waits on retry")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	for i in 340:
		if trial._fired and trial._retry <= 0 and trial.game.player.health == 100: break
		await physics_frame
	_check(is_instance_valid(trial._missile), "real incoming rocket")
	_key(KEY_SPACE)
	await _step(5)
	_key(KEY_SPACE, false)
	await _step(5)
	_key(KEY_D)
	_key(KEY_SPACE)
	await _step(4)
	_key(KEY_D, false)
	_key(KEY_SPACE, false)
	if not await _reach(3): return
	_key(KEY_W)
	await _step(65)
	_key(KEY_A)
	_key(KEY_CTRL)
	await _step(35)
	_check(trial._charged, "drifting earns enough Heat to boost")
	_key(KEY_A, false)
	_key(KEY_CTRL, false)
	_key(KEY_SHIFT)
	await _step(10)
	_key(KEY_W, false)
	_key(KEY_SHIFT, false)
	if not await _reach(4): return
	_key(KEY_Q)
	await _step(4)
	_key(KEY_Q, false)
	_check(SpecialWeapons.of(trial.game.player).current == "freeze", "cycle selects freeze")
	_key(KEY_E)
	await _step(4)
	_key(KEY_E, false)
	if not await _reach(5): return
	trial.game.start_round()
	await _step(6)
	_check(trial.stage == 0, "restart returns to level flight")
	_key(KEY_W)
	_key(KEY_SPACE)
	await _step(6)
	_key(KEY_SPACE, false)
	await _step(6)
	_key(KEY_D)
	_key(KEY_SPACE)
	await _step(5)
	_check(trial.car.dodging, "side dodge during level flight")
	for key in [KEY_W, KEY_D, KEY_SPACE]:
		_key(key, false)
	await _step(105)
	_check(trial.stage == 0 and trial._complete <= 0, "side flip does not pass level flight")
	print("FLIGHT_SCHOOL failures=",failed)
	quit(failed)

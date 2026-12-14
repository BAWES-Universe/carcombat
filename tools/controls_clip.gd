extends SceneTree

## Matched gameplay takes for Long Road and Control Room. Run under Movie Maker
## with --fixed-fps 24 --write-movie /tmp/demo.avi -s tools/controls_clip.gd
## -- duel | couch | orbit | settings. Staged spawn, bot, inventory and input events.
## No physical controller required. Device 9 simulates a PlayStation-layout pad.
const PAD := 9
var scene
var frame := 0
var take := "duel"
var modern := false
var calls := 0


func _initialize() -> void:
	if OS.get_cmdline_user_args().size():
		take = OS.get_cmdline_user_args()[0]
	scene = load("res://main.tscn").instantiate()
	scene.game_options = {
		"map": "souq" if take == "couch" else ("wafra" if take == "orbit" else "safat"),
		"mode": "clash" if take == "couch" else ("royale" if take == "orbit" else "deathmatch"),
		"bots": 0 if take == "couch" else 1, "seed": 965, "variant": "hero",
		"countdown": 0.0, "autostart": true, "hitstop": false, "career": false
	}
	root.add_child(scene)
	current_scene = scene
	modern = UserSettings.ACTIONS.has("weapon_fire")


func _stage() -> void:
	var g = scene.game
	var rival = g.seats[1] if take == "couch" else g.bots[0]
	if take != "couch":
		rival.car.get_node("Brain").enabled = false
		rival.car.use_override = true
		scene.car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1, 99))
		rival.car.global_transform = Transform3D(Basis(Vector3.UP, 2.1), Vector3(0.8, 1, 81))
		rival.health = 81
		if take == "orbit":
			UserSettings.prompt_style = "xbox"
			scene.car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(-139, 1.25, 0))
			rival.car.global_position = Vector3(-158, 1, 0)
			g.flow.tick(24.0)
			g.time_left -= 24.0
		g.cam.snap_to_target()
	else:
		var pair: Array[int] = [-1, PAD]
		for seat in g.seats:
			seat.car.input_source._pair = pair
		UserSettings.prompt_style = "playstation"
		var second := SpecialWeapons.of(rival)
		second.give("mines")
		second.give("napalm")
	for c in [g.player, rival]:
		c.car.heat = 88
		c.shield = 0
		c.car.linear_velocity = Vector3.ZERO
		c.car.angular_velocity = Vector3.ZERO
	var rack := SpecialWeapons.of(g.player)
	for kind in ["power", "homing", "freeze", "napalm", "mines"]:
		rack.give(kind)
	rack.select("homing")
	rack.fired.connect(func(k): print("SHOT ", frame, " ", k))


func _emit(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	_emit(event)


func _mouse(button: MouseButton, down := true) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	_emit(event)


func _pad(button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = button
	event.pressed = down
	_emit(event)


func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = axis
	event.axis_value = value
	_emit(event)


func _duel() -> void:
	if frame in [10, 11]:
		if modern:
			_key(KEY_3, frame == 10)
	if frame == 24:
		_mouse(MOUSE_BUTTON_WHEEL_DOWN)
		_mouse(MOUSE_BUTTON_WHEEL_DOWN, false)
	if frame in [29, 86]:
		_mouse(MOUSE_BUTTON_LEFT, frame == 29)
	if frame in [38, 41, 83, 86]:
		_mouse(MOUSE_BUTTON_RIGHT if modern else MOUSE_BUTTON_MIDDLE, frame in [38, 83])
	if frame in [66, 67] and modern:
		_key(KEY_2, frame == 66)
	if frame in [66, 70] and not modern:
		_mouse(MOUSE_BUTTON_WHEEL_UP)
		_mouse(MOUSE_BUTTON_WHEEL_UP, false)
	if frame == 102:
		_key(KEY_W)
	if frame in [111, 112] and modern:
		_key(KEY_1, frame == 111)
	if frame == 122:
		_key(KEY_SHIFT)
	if frame >= 126 and frame < 136:
		var motion := InputEventMouseMotion.new()
		motion.screen_relative = Vector2(36, 4)
		motion.relative = motion.screen_relative
		_emit(motion)


func _couch() -> void:
	if frame == 7:
		_key(KEY_W)
		_axis(JOY_AXIS_TRIGGER_RIGHT, 0.8)
	if frame in [20, 21, 49, 50]:
		_pad(JOY_BUTTON_DPAD_RIGHT, frame in [20, 49])
	if frame in [30, 31]:
		if modern:
			_key(KEY_4, frame == 30)
		else:
			_key(KEY_Q, frame == 30)
	if frame == 53:
		_key(KEY_SHIFT)
	if frame == 54:
		_axis(JOY_AXIS_RIGHT_X, 0.73)
		_axis(JOY_AXIS_RIGHT_Y, 0.25)
	if frame == 74:
		_axis(JOY_AXIS_RIGHT_X, 0)
		_axis(JOY_AXIS_RIGHT_Y, 0)


func _orbit() -> void:
	if frame == 6:
		_axis(JOY_AXIS_TRIGGER_RIGHT, 1)
	if frame in [11, 12]:
		_pad(JOY_BUTTON_DPAD_RIGHT, frame == 11)
	if frame in [21, 43]:
		_pad(JOY_BUTTON_Y, frame == 21)
	if frame in [58, 78]:
		_axis(JOY_AXIS_RIGHT_X, -0.68 if frame == 58 else 0)
		_axis(JOY_AXIS_RIGHT_Y, 0.29 if frame == 58 else 0)
	if frame in [99, 101]:
		_pad(JOY_BUTTON_DPAD_LEFT, frame == 99)
	if frame in [101, 130]:
		_pad(JOY_BUTTON_LEFT_SHOULDER, frame == 101)
	if frame in [109, 111]:
		_pad(JOY_BUTTON_RIGHT_SHOULDER, frame == 109)
	if frame in [112, 138]:
		_pad(JOY_BUTTON_B, frame == 112)


func _process(_dt: float) -> bool:
	var last := 156 if take in ["duel", "orbit"] else (96 if take == "couch" else 20)
	if frame > last:
		return true
	# Compare the same approach and first selection before camera paths diverge.
	if take in ["duel", "couch"] and frame >= 13 and frame <= 52:
		calls += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		if frame == 52:
			print("DRAW_CALLS ", take, " mean_40_frames=", calls / 40.0)
	if frame == 3:
		_stage()
	if frame >= 3:
		if take == "duel":
			_duel()
		elif take == "couch":
			_couch()
		elif take == "orbit":
			_orbit()
		elif frame == 6:
			var menu = scene.get_node("MatchMenu")
			menu.open_pause()
			menu._on_settings()
	if frame == last:
		print("CONTROLS_FILM ", take, " new=", modern, " kills=", scene.game.player.kills,
			" MG=", scene.game.player.shots_fired)
		paused = false
		scene.queue_free()
	frame += 1
	return false

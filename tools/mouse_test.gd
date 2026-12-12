extends SceneTree

## Run headless for input/camera logic or under X11 to also assert OS capture.
## godot --headless --fixed-fps 60 --path . -s tools/mouse_test.gd
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("MOUSE: " + what)


func _capture(expected: bool, what: String) -> void:
	_check(current_scene.get_node("MatchMouse")._captured == expected, what)
	if DisplayServer.get_name() != "headless":
		var mode := Input.MOUSE_MODE_CAPTURED if expected else Input.MOUSE_MODE_VISIBLE
		_check(Input.mouse_mode == mode, "OS cursor " + what)


func _key(code: Key, pressed := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _move(pixels: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.screen_relative = pixels
	event.relative = pixels * 0.5
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _button(button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _stick(id: int, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = id
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _pad(id: int, button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = id
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tick() -> void:
	# physics_frame precedes the camera callback. Cross one complete tick.
	await physics_frame
	await physics_frame


func _curve(cam) -> void:
	cam.center_mouse()
	UserSettings.stick_invert_y = false
	UserSettings.stick_sensitivity = 1.0
	cam._stick_look(Vector2(0.12, -0.12), 2.0)
	_check(cam._mouse_yaw == 0 and cam._mouse_pitch == 0, "radial deadzone")
	cam._stick_look(Vector2(0.5, 0), 0.5)
	var half: float = cam._mouse_yaw
	cam.center_mouse()
	for i in 30:
		cam._stick_look(Vector2.RIGHT, 1.0 / 60.0)
	var full: float = cam._mouse_yaw
	_check(full < 0 and half < 0 and absf(half) < absf(full) / 3.0, "progressive steering-free sweep")
	cam.center_mouse()
	for i in 60:
		cam._stick_look(Vector2.RIGHT, 1.0 / 120.0)
	_check(is_equal_approx(cam._mouse_yaw, full), "stick look independent of tick rate")
	cam.center_mouse()
	UserSettings.stick_invert_y = true
	UserSettings.stick_sensitivity = 0.5
	cam._stick_look(Vector2.RIGHT, 0.5)
	cam._stick_look(Vector2.DOWN, 1.0)
	_check(is_equal_approx(cam._mouse_yaw, full * 0.5), "stick sensitivity")
	_check(is_equal_approx(cam._mouse_pitch, deg_to_rad(-14)), "independent stick inversion and pitch limit")
	cam.center_mouse()
	UserSettings.stick_invert_y = false
	UserSettings.stick_sensitivity = 1.0


func _track_behind(game: GameMode) -> void:
	var cam = game.cam
	var car := game.player_car
	var other: CarController = game.combatants[1].car
	var start := other.global_position
	var back := car.global_basis.z
	other.global_position = car.global_position + back * 20.0
	cam.collide = false  # measure the boom independently of arena walls
	cam.snap_to_target()
	var closest := INF
	for i in 60:
		cam._physics_process(1.0 / 60.0)
		closest = minf(closest, car.global_position.distance_to(cam.global_position))
	_check(cam.target_enemy == other and (-cam.global_basis.z).dot(back) > 0.85, "track rival behind")
	_check(closest > 3.0, "180 degree tracking avoids a fly-through")
	other.global_position = start
	cam.collide = true
	cam.snap_to_target()


func _run() -> void:
	MatchMenu.launch(self, {"map": "junkyard", "countdown": 1.0, "bots": 1, "seed": 44, "career": false})
	await scene_changed
	var game = current_scene.game
	var cam = game.cam
	var pause_menu := current_scene.get_node("MatchMenu") as MatchMenu
	var car: CarController = game.player_car
	UserSettings.mouse_invert_y = false
	UserSettings.mouse_sensitivity = 1.0
	_capture(false, "menu")
	game.start_round()
	_capture(true, "countdown")
	game.countdown_left = 0.001
	for i in 3:
		await process_frame
	_capture(true, "live")
	cam.snap_to_target()
	var heading := -car.global_basis.z
	_move(Vector2(750, 100))
	_check(is_equal_approx(cam._mouse_yaw, -PI / 2), "unscaled quarter turn")
	_check(is_equal_approx(cam._mouse_pitch, deg_to_rad(12)), "look down")
	await process_frame
	_check((-cam.global_basis.z).dot(heading.cross(Vector3.UP)) > 0.7, "rightward orbit")
	_check((-car.global_basis.z).dot(heading) > 0.99, "free look does not steer")
	var center := root.get_visible_rect().get_center()
	_check(not root.get_visible_rect().has_point(cam.sight_point(center)), "no side-fire crosshair")
	UserSettings.mouse_invert_y = true
	UserSettings.mouse_sensitivity = 2.0
	_move(Vector2(0, 2000))
	_check(is_equal_approx(cam._mouse_pitch, deg_to_rad(-14)), "inversion and pitch limit")
	_key(KEY_V)
	_key(KEY_V, false)
	await _tick()
	_check(cam._mouse_yaw == 0.0 and cam._mouse_pitch == 0.0, "explicit center")
	_move(Vector2(150, 0))
	_check(is_equal_approx(cam._mouse_yaw, deg_to_rad(-36)), "live sensitivity")
	cam._apply_orbit(car.global_position, 0.0, 1.0)
	_check(is_equal_approx(cam._mouse_yaw, deg_to_rad(-36)), "hold to scout")
	cam._apply_orbit(car.global_position, 15.0, 2.0)
	_check(cam._mouse_yaw == 0.0, "driving recenters")
	_curve(cam)
	cam.snap_to_target()
	_move(Vector2(-100, 0))
	var scout: float = cam._mouse_yaw
	_key(KEY_C)
	await _tick()
	_check((-cam.global_basis.z).dot(car.global_basis.z) > 0.8, "hold rear faces back")
	_check(not root.get_visible_rect().has_point(cam.sight_point(center)), "no false rear sight")
	_key(KEY_C, false)
	await _tick()
	_check(not cam._rear and is_equal_approx(cam._mouse_yaw, scout), "release rear restores scout")
	_key(KEY_E)
	_key(KEY_E, false)
	await _tick()
	_check(cam.target_cam and cam._mouse_yaw == 0, "E tap tracks and recenters")
	_track_behind(game)
	_key(KEY_E)
	_key(KEY_E, false)
	await _tick()
	_check(not cam.target_cam, "second tap releases track")
	var rack := SpecialWeapons.of(game.player)
	rack.give("freeze")
	rack.give("mines")
	var controls := car.active_input() as LocalCarInput
	_button(MOUSE_BUTTON_LEFT, true)
	var intent := controls.weapons(car)
	_check(intent.mg and not intent.rocket and not intent.special, "independent machine gun")
	_key(KEY_4)
	_key(KEY_4, false)
	intent = controls.weapons(car)
	_check(controls.loadout.selected == "freeze" and intent.mg, "select Freeze while firing")
	_button(MOUSE_BUTTON_WHEEL_DOWN, true)
	_button(MOUSE_BUTTON_WHEEL_DOWN, false)
	intent = controls.weapons(car)
	_check(controls.loadout.selected == "mines" and rack.current == "mines" and intent.mg, "wheel keeps MG firing")
	_button(MOUSE_BUTTON_RIGHT, true)
	intent = controls.weapons(car)
	_check(intent.mg and intent.special and not intent.rocket, "simultaneous MG and selected special")
	_button(MOUSE_BUTTON_RIGHT, false)
	_key(KEY_1)
	_key(KEY_1, false)
	intent = controls.weapons(car)
	_check(controls.loadout.selected == "rocket" and intent.mg and not intent.rocket, "switch back while firing")
	_button(MOUSE_BUTTON_RIGHT, true)
	intent = controls.weapons(car)
	_check(intent.mg and intent.rocket and not intent.special, "simultaneous MG and rocket")
	_button(MOUSE_BUTTON_RIGHT, false)
	_button(MOUSE_BUTTON_LEFT, false)
	await _tick()
	_check(not cam.target_cam, "firing does not toggle tracking")
	_key(KEY_ALT)
	_capture(false, "Alt for upgrades")
	_button(MOUSE_BUTTON_LEFT, true)
	_button(MOUSE_BUTTON_RIGHT, true)
	_key(KEY_ALT, false)
	_capture(true, "release Alt")
	intent = controls.weapons(car)
	_check(not intent.mg and not intent.rocket, "held UI clicks cannot fire")
	_button(MOUSE_BUTTON_RIGHT, false)
	_check(not controls.weapons(car).mg, "both buttons must be released")
	_button(MOUSE_BUTTON_LEFT, false)
	_button(MOUSE_BUTTON_LEFT, true)
	_check(car.active_input().weapons(car).mg, "fresh pull fires even in same frame")
	_button(MOUSE_BUTTON_LEFT, false)
	UserSettings.rebind("free_cursor", false, -MOUSE_BUTTON_XBUTTON1)
	UserSettings.apply_controls()
	_button(MOUSE_BUTTON_XBUTTON1, true)
	_capture(false, "free cursor on mouse side button")
	_button(MOUSE_BUTTON_XBUTTON1, false)
	_capture(true, "remapped release")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE, false)
	_capture(false, "Esc")
	_move(Vector2(128, 128))
	_check(cam._mouse_yaw == 0.0, "ignore menu motion")
	pause_menu.resume()
	_capture(true, "resume")
	root.focus_exited.emit()
	_capture(false, "focus lost")
	root.focus_entered.emit()
	_check(paused and pause_menu.visible, "focus returns to pause")
	pause_menu.resume()
	game.flow.go(MatchState.RESULTS)
	_capture(false, "results")
	MatchMenu.launch(self, {"mode": "clash", "bots": 0, "career": false})
	await scene_changed
	_capture(true, "couch")
	var cams: Array = current_scene.game.cameras
	_move(Vector2(-150, 0))
	_check(cams[0]._mouse_yaw > 0.0 and cams[1]._mouse_yaw == 0.0, "split P1 only")
	var pair := SeatInput.allocate([8, 9], [])
	cams[0].seat_controls._pair = pair
	cams[1].seat_controls._pair = pair
	_stick(9, JOY_AXIS_RIGHT_X, 0.7)
	_stick(9, JOY_AXIS_RIGHT_Y, 0.4)
	await _tick()
	_check(cams[0]._mouse_yaw > 0.0 and cams[0]._mouse_pitch == 0.0, "P2 stick leaves P1 alone")
	_check(cams[1]._mouse_yaw < 0.0 and cams[1]._mouse_pitch > 0.0, "P2 has two-axis orbit")
	_stick(9, JOY_AXIS_RIGHT_X, 0)
	_stick(9, JOY_AXIS_RIGHT_Y, 0)
	MatchMenu.launch(self, {"mode": "heatball", "seats": "duel", "career": false})
	await scene_changed
	cams = current_scene.game.cameras
	_move(Vector2(100, 0))
	await process_frame
	_check(cams[0]._mouse_yaw < 0.0 and cams[1]._mouse_yaw == 0.0, "Heatball P1 only")
	_check(cams[0].target_cam and cams[1].target_cam, "free look preserves ball tracking")
	cams[0].controls._pair = pair
	cams[1].controls._pair = pair
	_pad(9, JOY_BUTTON_Y, true)
	await _tick()
	_check(cams[1]._rear and not cams[0]._rear, "independent rear view in Heatball")
	_pad(9, JOY_BUTTON_Y, false)
	_pad(9, JOY_BUTTON_RIGHT_STICK, true)
	_pad(9, JOY_BUTTON_RIGHT_STICK, false)
	await _tick()
	_check(cams[0].target_cam and not cams[1].target_cam and not cams[1]._rear, "R3 toggles only P2's ball cam")
	unload_current_scene()
	await process_frame
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "released on scene exit")
	print("MOUSE_DONE display=", DisplayServer.get_name(), " fails=", failures)
	quit(failures)

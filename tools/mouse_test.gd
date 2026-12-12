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


func _run() -> void:
	MatchMenu.launch(self, {"map": "junkyard", "countdown": 1.0, "bots": 1, "career": false})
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
	_check(cam._mouse_yaw == 0.0 and cam._mouse_pitch == 0.0, "explicit center")
	_move(Vector2(150, 0))
	_check(is_equal_approx(cam._mouse_yaw, deg_to_rad(-36)), "live sensitivity")
	cam._apply_orbit(car.global_position, 0.0, 1.0)
	_check(is_equal_approx(cam._mouse_yaw, deg_to_rad(-36)), "hold to scout")
	cam._apply_orbit(car.global_position, 15.0, 2.0)
	_check(cam._mouse_yaw == 0.0, "driving recenters")
	var rack := SpecialWeapons.of(game.player)
	rack.give("freeze")
	rack.give("mines")
	rack.select("freeze")
	_button(MOUSE_BUTTON_WHEEL_DOWN, true)
	_button(MOUSE_BUTTON_WHEEL_DOWN, false)
	_check(rack.current == "mines", "wheel selects next special")
	_key(KEY_ALT)
	_capture(false, "Alt for upgrades")
	_button(MOUSE_BUTTON_LEFT, true)
	_key(KEY_ALT, false)
	_capture(true, "release Alt")
	_check(not car.active_input().weapons(car).mg, "held UI click cannot fire")
	_button(MOUSE_BUTTON_LEFT, false)
	await process_frame
	await process_frame
	_button(MOUSE_BUTTON_LEFT, true)
	_check(car.active_input().weapons(car).mg, "fresh pull fires")
	_button(MOUSE_BUTTON_LEFT, false)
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
	MatchMenu.launch(self, {"mode": "heatball", "seats": "duel", "career": false})
	await scene_changed
	cams = current_scene.game.cameras
	_move(Vector2(100, 0))
	await process_frame
	_check(cams[0]._mouse_yaw < 0.0 and cams[1]._mouse_yaw == 0.0, "Heatball P1 only")
	_check(cams[0].target_cam and cams[1].target_cam, "free look preserves ball tracking")
	unload_current_scene()
	await process_frame
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "released on scene exit")
	print("MOUSE_DONE display=", DisplayServer.get_name(), " fails=", failures)
	quit(failures)

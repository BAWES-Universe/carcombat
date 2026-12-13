extends SceneTree
## godot --headless --path . --fixed-fps 60 -s tools/navigation_test.gd
## Add -- --photos on a real renderer for paired HUD and chart captures in user://.
const CHART := preload("res://scripts/ui/frontier_chart.gd")
var failed := 0
var _photos := false


func _initialize() -> void:
	_photos = "--photos" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless"
	_run.call_deferred()


func _check(ok: bool, msg: String) -> void:
	if not ok:
		failed += 1
		push_error("NAV: " + msg)


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


func _photo(take: String) -> void:
	if _photos:
		await RenderingServer.frame_post_draw
		var path := "user://nav-" + take + ".jpg"
		var image := root.get_texture().get_image()
		_check(image.save_jpg(path, 0.96) == OK, path)
		print(ProjectSettings.globalize_path(path))


func _event(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _map(pressed: bool, second := false) -> void:
	if second:
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_BACK
		pad.device = 8
		pad.pressed = pressed
		_event(pad)
	else:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_M
		key.keycode = KEY_M
		key.pressed = pressed
		_event(key)


func _run() -> void:
	await _venue("royale", "wafra")
	await _venue("deathmatch", "shuwaikh")
	await _venue("heatball", "", true)
	await _venue("clash", "souq", true)
	await _venue("rush", "mutla")
	await _venue("royale", "safat")
	await _venue("bounty", "junkyard")
	print("NAVIGATION_DONE fails=", failed)
	quit(failed)


func _venue(mode: String, arena: String, split := false) -> void:
	print("NAVIGATION ", mode, " ", arena)
	var options := {"autostart": true, "mode": mode, "career": false, "seed": 965, "countdown": 0.0}
	if arena:
		options.map = arena
	if mode == "heatball":
		options.seats = "coop"
	MatchMenu.launch(self, options)
	await _frames(5)
	var g = current_scene.game
	if g.state == GameMode.COUNTDOWN:
		g._begin_fight()
	var charts := []
	for i in (2 if split else 1):
		var title := "FrontierChart" if i == 0 else "FrontierChartP2"
		var chart = current_scene.find_child(title, true, false)
		if DisplayServer.get_name() == "headless":
			chart = CHART.new(g.storm, g, i, split)
			current_scene.add_child(chart)
		_check(chart != null, "active instrument " + title)
		charts.append(chart)
	await _frames()
	var one = charts[0]
	_check(one._car == g.player_car, "tracks first driver")
	_check(one._project(one._here).is_equal_approx(one._at), "driver centred on local radar")
	var nose := Vector2.UP.rotated(one._heading)
	_check(one._project(one._here + nose * one._span).is_equal_approx(one._at + Vector2.UP * one._radius),
		"nose up even when the camera looks elsewhere")
	_check(one._sheet.landmarks.size() >= 2, "landmark source")
	if g.storm:
		_check(one._within_radar(one._here + Vector2(200, 0)), "contact at boundary")
		_check(not one._within_radar(one._here + Vector2(201, 0)), "private contacts")
		g.player.alive = false
		g.storm.watching = g.combatants[1]
		one._process(0)
		_check(one._car == g.storm.watching.car, "spectated car is the contact origin")
		_check(one._view == g.player_car.input_source, "spectator owns controls")
		g.player.alive = true
		g.storm.watching = null
		one._process(0)
	if mode == "rush":
		_check(one._goal.name == "GATE 01", "gate objective")
		g.index = g.gates.size()
		_check(one._guidance().is_empty(), "no gate beyond finish")
		g.index = 0
	if split:
		var pair := SeatInput.allocate([8], [])
		for chart in charts:
			chart._view._pair = pair
		_check(charts[1]._sheet.texture == one._sheet.texture, "one map per match")
		_check(charts[1]._car != one._car and charts[1]._car == g.cameras[1].target, "independent P2 tracking")
		if mode == "heatball":
			_check(charts[1]._car == g.cars[2] and charts[1]._goal.name == "BALL", "co-op car three")
	if mode == "deathmatch":
		_check(one._sheet.routes.size() == 1, "hoist route attached")
		g.player.health = 10
		await _frames()
		_check(one._goal.name == "REPAIR", "critical armor calls out repair")
	var take := mode + arena
	await _photo(take)
	_map(true)
	_map(false)
	await _frames()
	_check(one.expanded and one._project(Vector2.ZERO) == one._at, "north-up overview")
	_check(one._project(Vector2.UP).y < one._at.y, "negative Z is north")
	var start: Vector2 = one._cursor
	var movement := InputEventMouseMotion.new()
	movement.screen_relative = (Vector2.ZERO - start).normalized() * 135.0
	movement.relative = movement.screen_relative
	var before: float = one._camera._mouse_yaw
	_event(movement)
	await _frames()
	_check(start.distance_to(one._cursor) > 1 and is_equal_approx(before, one._camera._mouse_yaw), "cursor owns look")
	await _photo(take + "-field")
	if split:
		_check(not charts[1].expanded and g.cameras[1].map_focus == null, "P1 does not steal P2 look")
		_map(true, true)
		_map(false, true)
		await _frames()
		_check(charts[1].expanded and one.expanded, "P2 can open independently")
		var p1: Vector2 = one._cursor
		var p2: Vector2 = charts[1]._cursor
		var stick := InputEventJoypadMotion.new()
		stick.device = 8
		stick.axis = JOY_AXIS_RIGHT_X
		stick.axis_value = -1.0 if p2.x > 0 else 1.0
		_event(stick)
		await _frames()
		_check(one._cursor == p1 and charts[1]._cursor != p2, "assigned stick moves only P2")
		stick.axis_value = 0
		_event(stick)
		_map(true, true)
		_map(false, true)
		await _frames()
		_check(not charts[1].expanded and one.expanded, "P2 closes independently")
	if mode == "deathmatch":
		_map(true)
		await _frames(30)
		_map(false)
		await _frames()
		_check(not one.expanded and not one._pin.is_empty(), "hold to plant")
		_check(one._camera.map_focus == null, "closing restores look")
		await _photo(take + "-pin")
		_map(true)
		_map(false)
		await _frames()
		_map(true)
		await _frames(30)
		_map(false)
		_check(one._pin.is_empty() and not one.expanded, "hold over pin to clear")
	current_scene.queue_free()
	await _frames()

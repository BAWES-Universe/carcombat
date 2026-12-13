extends "res://tools/online_rivals_client.gd"
## Production SDK, two processes. Keep both clients live past the first
## contraction so this also tests Jal's off-axis storm and event delivery.
var _split := false
var _first_minute := []


func _initialize() -> void:
	_case = "jal"
	_arena = "jal"
	_size = 32
	_mode = "royale"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--code="):
			_code = arg.trim_prefix("--code=")
		elif arg.begins_with("--sync="):
			_sync = arg.trim_prefix("--sync=")
		elif arg.begins_with("--shot="):
			_shot = arg.trim_prefix("--shot=")
		elif arg == "--split":
			_split = true
	if _port < 1 or _port > 65535 or _sync.is_empty():
		quit(2)
		return
	_humans = 3 if _split else 2
	_run.call_deferred()


func _capture() -> void:
	if _shot.is_empty():
		return
	# Two explicit frames warm both viewports without starving the SDK on
	# a software renderer for the entire first minute of the match.
	RenderingServer.force_draw(false)
	await process_frame
	RenderingServer.force_draw(false)
	var frame := root.get_texture().get_image()
	_check(frame != null and frame.save_png(_shot) == OK, "live capture " + _shot)


func _drive() -> void:
	# At this scale two autopilots can miss each other for the entire test.
	# Hold the normal inputs so every seat originates traffic even out of range.
	if _p2:
		await _couch_controls()
		return
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()


func _play() -> void:
	var host := _code.is_empty()
	var couch := host and _split
	var online := {"host": "http://127.0.0.1:%d" % _port, "database": "carcombat",
		"mode": _mode, "name": "DANA" if host else "HAMAD", "create": host}
	if host:
		online.merge({"bot_count": _size, "bot_skill": 1, "couch": couch})
	else:
		online.code = _code
	MatchMenu.launch(self, {"map": _arena, "online": online, "hitstop": false})
	if not await _until(func(): return current_scene and current_scene.game, "world loaded", 90):
		return
	_game = current_scene.game
	_s = _game.session
	_watch()
	# Each NetSession waits for the first frame before starting the SDK.
	if not _shot.is_empty():
		RenderingServer.force_draw(false)
	_s.fire_row.connect(func(row):
		if _live_start and row.fired_at - _live_start < 60_000_000:
			_first_minute.append([row.id, row.shooter_mp, row.weapon])
	)
	if not await _until(func(): return _s.mp_id > 0 and _s.game_match() != null, "room confirmed"):
		return
	if host:
		print("RIVALS_ROOM ", NetSession.room_code(_s.match_id))
	if couch and not _shot.is_empty():
		RenderingServer.force_draw(false)
	if not await _until(func(): return _full(_humans), "32 seats filled", 90):
		return
	if couch:
		_p2 = _game.couch_session
		if not await _until(func(): return _p2 and _p2.mp_id and _s.player(_p2.mp_id), "P2 joined"):
			return
		_p2.set_ready(true)
	_game.lobby.set_ready(true)
	if not await _until(func(): return _game.state == GameMode.PLAYING, "entered live round", 60):
		return
	_live_start = _s.game_match().state_changed_at
	_roster()
	_monitor = true
	_check(_game.mode_id() == _mode and _game.map.id == _arena and _game.storm != null
		and _game.round_time == 420.0 and _game.map.bounds_radius == 1400.0
		and _game.match_seed == _s.game_match().seed, "Jal Al-Zor, 2.8 km, synced storm seed and 7-minute clock")
	_check(_game.ceasefire_left() > 0 and _game.deployment_time() == 20.0, "20-second deployment")
	if not await _until(func(): return not _game.player.ceasefire, "combat unlocked", 40):
		return
	# Holding forward for 20 seconds on the rim can drive a human out of
	# bounds before the truce ends. Exercise both controls on weapons live.
	await _drive()
	await create_timer(3.0, true, false, true).timeout
	await _capture()
	if not await _until(func(): return _game.storm.age >= 66.0, "storm reached first contraction", 75):
		return
	_check(_game.storm.closing and _game.storm.center.length() > 1.0
		and _game.storm.radius < 1400.0, "storm moved and contracted")
	_check(_moving.size() >= (_size - _humans) * 0.8, "at least 80% of AI moved over five metres")
	_check(_bot_fire > 0 and _damage > 0, "AI fired and dealt damage")
	for driver in _rows():
		if not NetSession.is_bot(driver):
			var tick: int = _s.car_state(driver.id).client_tick
			var shots := _shots.values().count(driver.id)
			_check(tick > 10 and shots > 0, "%s movement tick %d, confirmed fire rows %d" % [driver.name, tick, shots])
	_check(_early == 0 and _friendly == 0 and _duplicate == 0, "no truce fire or repeated fire/kill events")
	_first_minute.sort_custom(func(a, b): return a[0] < b[0])
	var digest := JSON.stringify(_first_minute).sha256_text()
	print("JAL_STATS match=", _s.match_id, " seats=", _humans, " bots=", _size - _humans,
		" moving=", _moving.size(), " bot_shots=", _bot_fire, " bot_damage_events=", _damage,
		" ai_pads=", _pads.size(), " kills=", _kills.size(), " radius=", _game.storm.radius,
		" center=", _game.storm.center, " first_minute_shots=", _first_minute.size(), " digest=", digest)
	await _barrier("events-" + digest)
	if OS.get_environment("RIVALS_FINISH") == "1":
		await _finish_round()

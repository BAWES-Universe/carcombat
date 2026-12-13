extends SceneTree
## Real cross-arena rematches on localhost, including a fresh set.
## Run two clients with separate empty XDG_DATA_HOME directories and a
## published local carcombat module. Start one as host and use its printed
## HOST_CODE for the guest. No real credentials or production connections.
## For lobby, podium and final card images, add --shot=/tmp/card.png to a
## windowed host. This skips the arena pass to keep UI capture fast.
## godot --headless --path . -s tools/online_series_smoke.gd -- --port=3000 [--code=000001] [--garage]
## With --garage on both clients, check cross-arena rematches with different finishes.
## Seed each temporary profile with only its local driver's reward.

var _garage := false
var _url := "http://127.0.0.1:3000"
var _code := ""
var _shot := ""
var _identity := PackedByteArray()
var _previous := 0


func _initialize() -> void:
	_garage = "--garage" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_url = "http://127.0.0.1:%d" % int(arg.substr(7))
		elif arg.begins_with("--code="):
			_code = arg.substr(7)
		elif arg.begins_with("--shot="):
			_shot = arg.substr(7)
	_run.call_deferred()


func _until(test: Callable, seconds := 45) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000
	while not test.call() and Time.get_ticks_msec() < end:
		await process_frame
	return test.call()


func _arrived() -> bool:
	if not current_scene or not current_scene.game:
		return false
	var s: NetSession = current_scene.game.session
	return s.error_message != "" or (s.match_state == CarcombatTypes.MatchState.Lobby and s.match_id > _previous)


func _press(key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = true
	root.push_input(e)
	e.pressed = false
	root.push_input(e)


func _pad(button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	root.push_input(e)
	e.pressed = false
	root.push_input(e)


func _capture(suffix: String) -> void:
	if _shot == "" or DisplayServer.get_name() == "headless":
		return
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shot.get_basename() + suffix + ".png")


func _play(n: int, host: bool) -> bool:
	if not await _until(_arrived):
		print("FAIL waiting for lobby")
		return false
	var game: OnlineMode = current_scene.game
	var s := game.session
	if s.error_message != "":
		print("FAIL ", s.error_message)
		return false
	if n == 1:
		_identity = s.identity
		if host:
			print("HOST_CODE=", NetSession.room_code(s.match_id))
	var carried := (n - 1) % 3
	if s.identity != _identity or s.series.rounds != carried or s.player(s.mp_id).ready:
		print("FAIL identity, rounds or Ready")
		return false
	if n > 1 and game.map.id != ("canyon" if n == 2 else "flare_field"):
		print("FAIL guest and host must load the new venue")
		return false
	var car := "speed" if host else "armor"
	if _garage:
		car = "desert_pearl" if host else "toxic_night"
	elif n == 1:
		game.lobby.pick(car)
	if not await _until(func(): return s.player(s.mp_id).car_variant == car and game.combatants.size() == 2):
		print("FAIL two drivers with selected cars")
		return false
	print("PASS lobby ", n, " ", game.map.id, " ready reset, both seated, car and score carried")
	if n == 1:
		await _capture("-lobby")
	if _garage and n == 2 and host:
		var seat := s.mp_id
		s.client._connection._websocket.close(1001, "local garage reconnect check")
		if not await _until(func(): return s.reconnects > 0 and not s.resyncing, 22):
			print("FAIL Garage reconnect timed out")
			return false
		if s.mp_id != seat or s.player(seat).car_variant != car or game.lobby.wire(0) != car:
			print("FAIL reconnect changed driver")
			return false
		print("PASS Garage host reconnect kept the same seat and finish")
	if n == 4:
		await create_timer(1).timeout
		await s.leave(true)
		return true
	game.lobby.set_ready(true)
	if not await _until(func(): return game.state == GameMode.PLAYING or (host and game.state == GameMode.ENDED)):
		print("FAIL countdown")
		return false
	if not host:
		s.report_self_destruct()
	var board = game.series_board
	if not await _until(func(): return game.state == GameMode.ENDED and board.visible):
		print("FAIL awaiting podium ", game.state, " ", s.match_state, " ", s.series.rounds)
		return false
	var rows := s.series.standings(s.identity)
	if rows.size() != 2 or rows[0].wins != n or rows[0].mine != host or rows[1].wins != 0 or s.series.complete != (n == 3):
		print("FAIL podium winner or series completion ", rows)
		return false
	await create_timer(0.35).timeout
	if _garage:
		var podium = game.hud._results
		if not podium or podium._podium.size() != 2 or rows[0].face != "desert" or rows[1].face != "toxic":
			print("FAIL Diwaniya portraits or podium missing")
			return false
		for i in 2:
			var model = podium._podium[i].car
			if model.variant != rows[i].face or model.pearl != (i == 0) or model.night != (i == 1):
				print("FAIL rematch changed paint or vehicle on podium ", i)
				return false
		print("PASS round ", n, " Hessa Pearl and Noor Night in Diwaniya and on the podium")
	if n == 1:
		await _capture("-podium")
	if n == 2:
		_pad(JOY_BUTTON_Y)
	else:
		_press(KEY_TAB)
	if not board.opened:
		print("FAIL opening card")
		return false
	if n <= 2:
		if n == 1:
			_press(KEY_D)
		else:
			_pad(JOY_BUTTON_DPAD_RIGHT)
		var expected := "canyon" if n == 1 else "flare_field"
		if board.next_arena != (expected if host else game.map.id):
			print("FAIL only the host should change arena ", board.next_arena)
			return false
	if n == 3:
		await _capture("")
	print("PASS round ", n, " wins, host-only selection and menu")
	if _garage and n == 1:
		# Explicit rematches must outrank a different choice saved on this PC.
		preload("res://scripts/ui/garage_prefs.gd").remember(0, "hero", "FACTORY")
	if host:
		await create_timer(0.5).timeout
	_previous = s.match_id
	if n == 2:
		_pad(JOY_BUTTON_A)
	else:
		_press(KEY_ENTER)
	return true


func _run() -> void:
	if OS.get_environment("XDG_DATA_HOME").is_empty() or FileAccess.file_exists(NetSession.token_path(_url, NetSession.DEFAULT_DB)) \
			or (_garage and FileAccess.file_exists(CarRoster.PASS.save_path)):
		print("FAIL run each client with its own temporary XDG_DATA_HOME")
		quit(1)
		return
	if _shot != "":
		root.disable_3d = true
	var host := _code.is_empty()
	if _garage:
		var prefs := preload("res://scripts/ui/garage_prefs.gd")
		if host:
			CarRoster.PASS.book().set_value("career", "xp", CarRoster.PASS.TIER)
			prefs.remember(0, "desert", "PEARL")
		else:
			CarRoster.PASS.book().set_value("driver_toxic", "wins", 1)
			prefs.remember(0, "toxic", "NIGHT")
	var online := {"host": _url, "create": host, "name": "GHALIA" if host else "MISHAL",
		"mode": "royale", "one_time_token": false}
	if not host:
		online.code = _code
	MatchMenu.launch(self, {"map": "junkyard", "career": false, "online": online})
	for n in range(1, 5):
		if not await _play(n, host):
			quit(1)
			return
	print("ONLINE_SERIES_SMOKE_DONE")
	quit()

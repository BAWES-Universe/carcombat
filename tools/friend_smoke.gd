extends SceneTree
## Requires the game server on localhost. Run after publishing carcombat:
## godot --headless --path . -s tools/friend_smoke.gd [-- --port=3000]
## Two real host connections and a third driver, all ephemeral identities.
## Uses a room other than the newest and loads a different arena on purpose.

var _url := "http://127.0.0.1:3000"
var _fails := 0
var _shot := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_url = "http://127.0.0.1:%d" % int(arg.substr(7))
		elif arg.begins_with("--shot="):
			_shot = arg.substr(7)
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_fails += 1
	return ok


func _host(mode: String) -> NetSession:
	var session := NetSession.new()
	session.host = _url
	session.mode_id = mode
	session.arena_id = "souq"
	session.player_name = "HOST"
	root.add_child(session)
	return session


func _until(test: Callable, seconds := 15) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000
	while not test.call() and Time.get_ticks_msec() < end:
		await process_frame
	return test.call()


func _join(code: String) -> void:
	MatchMenu.launch(self, {
		"map": "junkyard",
		"online": {"host": _url, "create": false, "name": "FRIEND", "code": code}
	})


func _in_lobby() -> bool:
	if not current_scene or not current_scene.game:
		return false
	var s: NetSession = current_scene.game.session
	return s.error_message != "" or s.match_state == CarcombatTypes.MatchState.Lobby


func _run() -> void:
	var first := _host("bounty")
	if not _check(await _until(func(): return first.match_state == CarcombatTypes.MatchState.Lobby), "first room"):
		quit(1)
		return
	var other := _host("team_deathmatch")
	if not _check(await _until(func(): return other.match_state == CarcombatTypes.MatchState.Lobby), "second room"):
		quit(1)
		return
	_join("999999999999999999")
	await _until(_in_lobby)
	if not _check(_in_lobby() and "not found" in current_scene.game.session.error_message, "wrong code has no fallback"):
		quit(1)
		return
	_join(NetSession.room_code(first.match_id))
	if not _check(await _until(_in_lobby) and current_scene.game.session.error_message == "", "friend join completed"):
		quit(1)
		return
	var game: OnlineMode = current_scene.game
	_check(game.session.match_id == first.match_id, "selected older room")
	_check(game.map.id == "souq" and game.mode_id() == "bounty", "arena and mode from host")
	_check(other.client.db.match_player.find_by_match_id(other.match_id).size() == 1, "other room untouched")
	_check(await _until(func(): return game.combatants.size() == 2), "both seats present")
	first.set_ready(true)
	if _shot != "":
		for i in 6:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_shot)
	# Route the actual gamepad action (SDL south / PlayStation cross) to Ready.
	var ready := InputEventJoypadButton.new()
	ready.button_index = JOY_BUTTON_A
	ready.pressed = true
	root.push_input(ready)
	ready.pressed = false
	root.push_input(ready)
	if _check(await _until(func(): return game.state == GameMode.PLAYING), "both ready entered live play"):
		_check(not root.disable_3d, "arena rendering restored")
		var seat := game.session.mp_id
		game.session.client._connection._websocket.close(1001, "smoke test drop")
		_check(await _until(func(): return game.session.reconnects > 0 and not game.session.resyncing) \
			and game.session.mp_id == seat and game.session.error_message == "", "same seat after a dropped connection")
	await game.session.leave(true)
	await first.leave(true)
	await other.leave(true)
	print("FRIEND_DONE fails=", _fails)
	quit(_fails)

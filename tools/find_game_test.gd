extends SceneTree
## Offline rules by default. Pass -- --port=<port> for three hosts and a
## split-screen join on a fresh loopback carcombat database, using real SDK
## identities. The test doesn't publish anything or use the saved server.

const STATE := CarcombatTypes.MatchState
var _errors := 0
var _endpoint := ""


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_errors += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_rules()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			var port := arg.trim_prefix("--port=").to_int()
			if port < 1 or port > 65535:
				quit(2)
				return
			_endpoint = "http://127.0.0.1:%d" % port
			await _loopback()
			break
	print("FIND_GAME_DONE fails=", _errors)
	quit(_errors)


func _rules() -> void:
	var s := NetSession.new()
	s.create = false
	s.filter_mode = true
	s.arena_id = "junkyard"
	s.identity = PackedByteArray([1])
	var room := CarcombatGameMatch.new()
	room.id = 5
	room.map_id = "desal"
	room.max_players = 4
	room.state = STATE.Lobby
	room.mode_id = "bounty"
	_check(not s._matches_playlist(room), "playlist mismatch")
	s.mode_id = "bounty"
	_check(s._matches_playlist(room), "Find can cross arenas")
	s.requested_id = room.id
	room.state = STATE.Countdown
	_check(not s._matches_playlist(room), "countdown during reload does not admit search")
	room.state = STATE.Live
	_check(not s._matches_playlist(room) and NetSession.lobby_error(room, true) == "",
		"only a direct invitation can drop into live Bounty")
	room.state = STATE.Lobby
	room.map_id = "future"
	_check(not s._matches_playlist(room), "unknown arena skipped")
	room.map_id = "desal"

	var human := {"identity": PackedByteArray([2]), "connected": true}
	var absent := {"identity": PackedByteArray([3]), "connected": false}
	var ally := {"identity": NetSession.rival_identity(1), "team": 1}
	var opponent := {"identity": NetSession.rival_identity(2), "team": 2}
	_check(not s._room_fits(room, [absent, ally]), "skip rooms without connected humans")
	_check(not s._room_fits(room, [human, human, human, absent]), "disconnected seats remain reserved")
	s.couch = true
	_check(s._room_fits(room, [human, human, opponent]), "one bot and one empty seat fit split")
	_check(not s._room_fits(room, [human, human, absent, ally]), "one free bot cannot seat two drivers")
	s.bot_coop = true
	room.max_players = 8
	var small := [human, ally, opponent, opponent]
	_check(not s._room_fits(room, small), "co-op ignores empty arena slots and opposing bots")
	_check(s._room_fits(room, [human, ally, ally, opponent, opponent, opponent]), "two allied bots fit split")
	s.couch = false
	_check(s._room_fits(room, small), "solo driver can take last allied slot")
	s.free()


func _until(ready: Callable) -> bool:
	var end := Time.get_ticks_msec() + 45000
	while not ready.call() and Time.get_ticks_msec() < end:
		await create_timer(0.1, true, false, true).timeout
	return ready.call()


func _connect_room(arena: String, grid: int, coop: bool) -> NetSession:
	var s := NetSession.new()
	s.host = _endpoint
	s.arena_id = arena
	s.bot_count = grid
	s.bot_coop = coop
	s.mode_id = "team_deathmatch"
	s.filter_mode = grid == 0
	s.create = not s.filter_mode
	root.add_child(s)
	await _until(func(): return s.match_id or s.error_message)
	_check(s.match_id > 0, "room confirmed on " + arena + " " + s.error_message)
	return s


func _loopback() -> void:
	var large := await _connect_room("desal", 8, true)
	var small := await _connect_room("junkyard", 4, true)
	var mixed := await _connect_room("junkyard", 8, false)
	var single := await _connect_room("junkyard", 0, true)
	_check(single.match_id == small.match_id, "solo takes the newer co-op slot, skips mixed teams")
	_check(await _until(func(): return single.client.db.game_match.iter().size() == 1),
		"search subscription released after arrival")
	await single.leave(true)
	single.queue_free()
	var origin := {"mode": "coop", "arena": "junkyard", "split": true}
	MatchMenu.launch(self, {"map": "junkyard", "return_play": origin, "online": {
		"host": _endpoint, "database": "carcombat", "create": false, "mode": "team_deathmatch",
		"filter_mode": true, "bot_coop": true, "couch": true
	}})
	var seated := await _until(func():
		return current_scene and current_scene.game and current_scene.game.couch_session \
			and current_scene.game.couch_session.match_id > 0)
	_check(seated, "split-screen party seated through cross-arena load")
	if seated:
		var game = current_scene.game
		_check(game.map.id == "desal" and game.session.match_id == large.match_id \
			and game.couch_session.match_id == large.match_id, "both local drivers joined the older 4v4")
		_check(not game.session.join_live and not game.couch_session.join_live, "search pin grants no drop-in")
		await game._leave_lobby(false)
		var returned := await _until(func(): return current_scene and current_scene.has_node("TitleScreen"))
		var title = current_scene.get_node("TitleScreen") if returned else null
		var hub: Playlist = title._playlist if title else null
		_check(hub and hub.visible and hub.online and hub.split and hub.mode == "coop" and hub.arena_id() == "junkyard",
			"Back restores the original playlist and both local seats")
	unload_current_scene()
	for host in [mixed, small, large]:
		await host.leave(true)
		host.queue_free()
	await process_frame

extends SceneTree
## godot --headless --path . -s tools/duos_test.gd -- --port=3000 [--map=jal]
## Use an isolated local carcombat publish. One SDK host and a real split-screen
## guest pair join over three independent sockets. Keep actual battle timing.
const DUOS := preload("res://scripts/game/duos.gd")
const STATE := CarcombatTypes.MatchState
var _fails := 0
var _host := ""
var _map := "jal"
var _shots := ""


func _check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_fails += 1
	return ok


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			var port := arg.trim_prefix("--port=").to_int()
			if port < 1 or port > 65535:
				quit(2)
				return
			_host = "http://127.0.0.1:%d" % port
		if arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=")
		if arg.begins_with("--map="):
			_map = arg.trim_prefix("--map=")
	_check(DUOS.teams_alive([{"team": 2}, {"team": 14}, {"team": 14}]) == 2, "count squads, not seats")
	var room := CarcombatGameMatch.new()
	room.mode_id = "duos"
	room.map_id = _map
	room.state = STATE.Lobby
	_check(NetSession.lobby_error(room).is_empty(), "duos supported on " + _map)
	room.state = STATE.Live
	_check(not NetSession.lobby_error(room, true).is_empty(), "no live drop-in")
	if not _host.is_empty():
		var host := NetSession.new()
		host.host = _host
		host.mode_id = "duos"
		host.bot_count = 4
		host.player_name = "HOST"
		host.arena_id = _map
		root.add_child(host)
		if _check(await _until(func(): return host.match_id > 0), "duos room with bot fill"):
			await _match(host)
			if current_scene and current_scene.game:
				await current_scene.game._leave_both()
				unload_current_scene()
			await host.leave(true)
		host.queue_free()
		await process_frame
	print("DUOS_DONE fails=", _fails)
	quit(_fails)


func _until(yes: Callable, seconds := 15.0) -> bool:
	var finish := Time.get_ticks_msec() + int(seconds * 1000)
	while not yes.call() and Time.get_ticks_msec() < finish:
		await create_timer(0.05, true, false, true).timeout
	return yes.call()


func _match(host: NetSession) -> void:
	MatchMenu.launch(self, {"map": _map, "online": {"host": _host, "database": "carcombat",
		"create": false, "code": NetSession.room_code(host.match_id), "couch": true}})
	var seated := await _until(func():
		return current_scene and current_scene.game and current_scene.game.session.duos_paired, 45.)
	if not _check(seated, "guest sockets mutually opt in to the same duo"):
		return
	var game: OnlineMode = current_scene.game
	var a := game.session
	var b := game.couch_session
	var mid := a.match_id
	_check(await _until(func(): return host.player(a.mp_id) and host.player(b.mp_id) 		and host.player(a.mp_id).team == host.player(b.mp_id).team), "team synchronized across sockets")
	var opponents: int = host.player(host.mp_id).team
	_check(opponents != host.player(a.mp_id).team, "room owner on the other team")
	var field := host.client.db.match_player.find_by_match_id(mid)
	var bots := field.filter(NetSession.is_bot)
	if not _check(bots.size() == 1 and bots[0].team == opponents, "unpaired host gets a server bot"):
		return
	await _capture("lobby")
	for link in [a, b, host]:
		link.set_ready(true)
	if not _check(await _until(func(): return game.state == GameMode.PLAYING and host.match_state == STATE.Live), "all three clients live"):
		return
	var ai: int = bots[0].id
	var seq: int = a.car_state(b.mp_id).spawn_seq
	var start := _pos(host.car_state(ai))
	_check(_pos(host.car_state(a.mp_id)).distance_to(_pos(host.car_state(b.mp_id))) < 10.,
		"paired grid starts together")
	if not _check(await _until(func(): return game.ceasefire_left() <= 0, 32.), "server deployment elapsed"):
		return
	_check(_pos(host.car_state(ai)).distance_to(start) > 2., "AI partner drove")
	# Reproducible self-splash through the normal reducer, no test backdoor.
	# Wreck P2 first to exercise their separate camera and limited subscription.
	await _knock(b, a.mp_id, 500)
	var table := a.client.db.duos_rescue
	if not _check(await _until(func(): return table.first_by_mp_id(b.mp_id) and game.seats[1].has_meta(DUOS.DOWN), 2.),
		"authoritative knock on guest before KO"):
		return
	_check(not host.player(b.mp_id).alive and host.player(b.mp_id).deaths == 0, "no premature kill or death")
	_check(await _until(func(): return game.storm.watching_guest == game.player, 3.), "watch partner while down")
	await _capture("revive")
	_check(await _until(func(): return game.seats[1].alive and game.storm.watching_guest == null, 7.),
		"proximity revive restores guest and camera")
	_check(table.first_by_mp_id(b.mp_id) == null and a.car_state(b.mp_id).spawn_seq == seq + 1,
		"one authoritative restart, no stale beacon")
	_check(await _until(func(): return host.player(b.mp_id).health == 40.), "40% health restored on host")
	await create_timer(1.7).timeout
	await _knock(b, a.mp_id, 600)
	if not _check(await _until(func(): return table.first_by_mp_id(b.mp_id) != null, 2.), "second knock"):
		return
	a.report_self_destruct()
	if not _check(await _until(func(): return host.match_state == STATE.Results and game.state == GameMode.ENDED),
		"last mobile partner eliminated, immediate squad wipe"):
		return
	_check(int(host.game_match().winner_team.unwrap_or(0)) == opponents, "host and AI win together")
	_check(host.player(host.mp_id).score == -1 and host.player(ai).score == -1
		and host.player(a.mp_id).score == -2 and host.player(b.mp_id).score == -2,
		"authoritative team placements")
	_check(table.iter().is_empty() and host.player(b.mp_id).deaths == 1, "pending knock consumed once")
	_check(await _until(func(): return game.hud._results != null, 4.), "results opened")
	if game.hud._results:
		var podium = game.hud._results
		_check(podium._podium.size() == 2 and podium._rows[0].place == 1 and podium._rows[1].place == 1
			and podium._rows[2].place == 2 and podium._rows[3].place == 2, "shared gold podium and team ranks")
	_check(await _until(func(): return host.client.db.player.iter()[0].xp == 400, 2.), "host received win XP")
	_check(a.client.db.player.iter()[0].xp == 100 and b.client.db.player.iter()[0].xp == 100, "participation XP on both seats")
	host.record_series()
	_check(host.series.wins_for(host.identity) == 1 and host.series.wins_for(bots[0].identity) == 1,
		"both winners credited in Diwaniya")
	await _capture("podium")


func _knock(s: NetSession, ally: int, base: int) -> void:
	for i in 3:
		if not s.player(s.mp_id).alive:
			break
		var p := _pos(s.car_state(s.mp_id))
		var shot := s.client.reducers.fire_weapon(s.match_id, base + i, "rocket",
			p.x, p.y, p.z, 0., 0., -1., Option.none())
		await shot.wait_for_response(4.)
		if not _check(shot.is_ok(), "fire accepted"):
			return
		if i == 0:
			var friendly := s.client.reducers.report_hit(s.match_id, base, ally, 1.)
			await friendly.wait_for_response(4.)
			_check(not friendly.is_ok() and "friendly fire" in friendly.error_message, "server rejects ally damage")
		var splash := s.client.reducers.report_hit(s.match_id, base + i, s.mp_id, 48.)
		await splash.wait_for_response(4.)
		if not _check(splash.is_ok(), "splash accepted"):
			return
		if s.player(s.mp_id).alive:
			await create_timer(0.85).timeout


func _pos(c) -> Vector3:
	return Vector3(c.x, c.y, c.z)



func _capture(label: String) -> void:
	if _shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(_shots.path_join("duos_" + label + ".png")) == OK, "captured " + label)

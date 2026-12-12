extends SceneTree
## Headless integration exercise against a private, disposable local module.
## godot --headless -s tools/royale_online_smoke.gd -- --port=3000
## With a renderer pass --shot=/tmp/grid.png to capture the actual full lobby.
## One playable client, fifteen independent lightweight SDK clients, no saved auth.
const NAMES := ["MESHARI", "DANA", "HAMAD", "YOUSEF", "HESSA", "SARA", "NASSER", "SHOUQ",
	"RASHED", "LULWA", "TALAL", "MARIAM", "BADER", "SHAHAD", "FATMA"]
var _url := "http://127.0.0.1:3000"
var _shot := ""
var _fails := 0
var _clients: Array[NetSession] = []
var _arena := "safat"


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_url = "http://127.0.0.1:%d" % int(arg.substr(7))
		if arg.begins_with("--shot="):
			_shot = arg.substr(7)
		if arg.begins_with("--map="):
			_arena = arg.substr(6)
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_fails += 1
	return ok


func _until(test: Callable, seconds := 25) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000
	while not test.call() and Time.get_ticks_msec() < end:
		await process_frame
	return test.call()


func _connect_driver(driver: String, room_id := 0) -> NetSession:
	var s := NetSession.new()
	s.mode_id = "royale"
	s.host = _url
	s.create = room_id == 0
	s.requested_id = room_id
	s.arena_id = _arena
	s.player_name = driver
	root.add_child(s)
	_clients.append(s)
	return s


func _in_lobby() -> bool:
	if not current_scene or not current_scene.game:
		return false
	return current_scene.game.session.match_state == CarcombatTypes.MatchState.Lobby


func _run() -> void:
	var host := _connect_driver(NAMES[0])
	if not _check(await _until(func(): return host.match_id > 0), "host created a Dust Crown lobby"):
		quit(1)
		return
	var id := host.match_id
	for i in range(1, NAMES.size()):
		_connect_driver(NAMES[i], id)
	if not _check(await _until(func(): return _clients.all(func(s): return s.match_id == id)), "15 unique clients"):
		quit(1)
		return
	for i in _clients.size():
		_clients[i].choose_car(OnlineLobby.ORDER[i % 3])
		_clients[i].set_ready(i > 0)
	MatchMenu.launch(self, {"map": "junkyard", "online": {
		"host": _url, "create": false, "name": "FALCON", "code": NetSession.room_code(id)
	}})
	if not _check(await _until(_in_lobby, 55), "driver 16 found room by code"):
		quit(1)
		return
	var game: OnlineMode = current_scene.game
	var client := game.session
	_check(game.map.id == _arena and game.storm != null, "loaded the host arena and storm on joining")
	_check(game.round_time == 150.0 and game.match_seed == host.game_match().seed, "seed and timer from server")
	_check(client.game_match().max_players == 16 and game.combatants.size() == 16, "full grid")
	_check(game.combatants.all(func(c): return NetIds.lookup(c.net_id) == c), "stable id for each remote car")
	var extra := _connect_driver("QUEUE", id)
	_check(await _until(func(): return "full" in extra.error_message), "excess seat rejected")
	client.choose_car("speed")
	_check(await _until(func(): return game.player.get_meta("net_car", "") == "speed"), "selected car confirmed")
	client.set_ready(true)
	if _shot != "":
		for i in 4:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(_shot)
	host.set_ready(true)
	if not _check(await _until(func(): return game.state == GameMode.PLAYING), "all sixteen went live"):
		quit(1)
		return
	var starts := {}
	for c in game.combatants:
		var pose = client.car_state(c.net_id)
		starts[Vector2(pose.x, pose.z)] = true
	_check(starts.size() == 16, "sixteen distinct spawns")
	_check(game.time_left > 0.0 and game.time_left <= game.round_time, "storm clock running")
	var seat := client.mp_id
	var snaps := game.snaps
	client.client._connection._websocket.close(1001, "test")
	_check(await _until(func(): return client.reconnects == 1 and not client.resyncing), "live reconnect")
	_check(game.player.alive and game.snaps > snaps and client.mp_id == seat, "same live seat, server pose")
	client.report_self_destruct()
	_check(await _until(func(): return not game.player.alive), "one life")
	_check(await _until(func(): return game.storm.watching != null), "spectating a survivor")
	var first = game.storm.watching
	game.storm.switch_view(1)
	_check(game.storm.watching != first and game.cam.target == game.storm.watching.car, "cycled tracked driver")
	var sent := game.sent
	client.client._connection._websocket.close(1001, "test")
	_check(await _until(func(): return client.reconnects == 2 and not client.resyncing), "resubscribed")
	_check(client.mp_id == seat and not game.player.alive and game.sent == sent, "no respawn after reconnect")
	_check(game.score_for(game.player) == 16 and game.player.deaths == 1, "placement 16, single death")
	_check(not game.upgrades_ui.visible, "retired driver cannot spend")
	for i in range(1, NAMES.size()):
		_clients[i].report_self_destruct()
	if not _check(await _until(func(): return game.state == GameMode.ENDED), "round ended with one survivor"):
		quit(1)
		return
	var ranking := game.standings()
	_check(game.winner != null and game.winner.net_id == host.mp_id and ranking[0] == game.winner, "winner matches")
	_check(ranking.map(game.score_for) == range(1, 17), "complete ordered standings")
	_check(await _until(func(): return host.rematch_options().get("online", {}).get("create", false))
		and not client.rematch_options().online.create, "rematch roles")
	# Guest presses first. Another same-map host opens a room. The old host
	# then recreates with the same identity while the guest is waiting.
	game.start_round()
	var other := _connect_driver("OTHER")
	_check(await _until(func(): return other.match_id > 0), "competing host online")
	await host.client.reducers.leave_match().wait_for_response(10)
	var request := host.client.reducers.create_match(_arena, "royale", 0, 0)
	await request.wait_for_response(10)
	_check(request.is_ok(), "old host opened fresh room")
	if _check(await _until(_in_lobby, 50), "guest rejoined"):
		var next: NetSession = current_scene.game.session
		_check(next.match_id > id and next.game_match().host == host.identity, "followed previous host")
		_check(await _until(func(): return next.player(next.mp_id).car_variant == "speed"), "car choice retained")
		var again: OnlineMode = current_scene.game
		next.set_ready(true)
		host.client.reducers.set_ready(next.match_id, true)
		_check(await _until(func(): return again.state == GameMode.COUNTDOWN), "second grid ready")
		await host.client.reducers.leave_match().wait_for_response(5)
		var back_in_lobby := func():
			return (again.state == GameMode.MENU and again.lobby.visible
				and not next.player(next.mp_id).ready and again.combatants.size() == 1)
		_check(await _until(back_in_lobby), "canceled countdown returns to lobby and clears ready")
		await next.leave(true)
	for s in _clients:
		await s.leave(true)
	print("ROYALE_ONLINE_DONE fails=", _fails)
	quit(_fails)

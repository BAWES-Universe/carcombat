extends SceneTree
## Run via online_rivals_smoke.sh. Each process loads the actual game and SDK.
## Human clients use autopilot, except the couch host which receives synthetic
## keyboard, mouse and controller events. Rivals run only in SpacetimeDB.
## The temporary barrier keeps the first finisher in the room during peer checks.

var _series := OS.get_environment("RIVALS_SERIES") == "1"
var _case := "coop"
var _port := 0
var _code := ""
var _sync := ""
var _shot := ""
var _arena := "junkyard"
var _mode := "team_deathmatch"
var _size := 8
var _humans := 2
var _game
var _s: NetSession
var _p2: NetSession
var _host_mp := 0
var _fails := 0
var _origin := {}
var _moving := {}
var _shots := {}
var _kills := {}
var _pads := {}
var _locks := {}
var _bot_fire := 0
var _weapons := {}
var _live_start := 0
var _damage := 0
var _duplicate := 0
var _history := -1
var _friendly := 0
var _early := 0
var _targets := 0
var _offline := false
var _offline_updates := 0
var _stand_in := 0
var _monitor := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--code="):
			_code = arg.trim_prefix("--code=")
		elif arg.begins_with("--case="):
			_case = arg.trim_prefix("--case=")
		elif arg.begins_with("--shot="):
			_shot = arg.trim_prefix("--shot=")
		elif arg.begins_with("--sync="):
			_sync = arg.trim_prefix("--sync=")
	if _port < 1 or _port > 65535 or not _case in ["coop", "wafra", "ffa", "couch", "teams", "bounty"]:
		print("FAIL expected a local port and a valid test case")
		quit(2)
		return
	match _case:
		"wafra":
			_size = 32
			_arena = "wafra"
			_mode = "royale"
		"ffa":
			_mode = "deathmatch"
		"couch":
			_humans = 3
		"teams":
			_arena = "desal"
		"bounty":
			_mode = "bounty"
			_arena = "flare_field"
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", _case, " ", "host " if _code == "" else "guest ", label)
	if not ok:
		_fails += 1
	return ok


func _until(test: Callable, label: String, seconds := 30) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000
	while not test.call() and Time.get_ticks_msec() < end:
		if _s and _s.error_message != "":
			return _check(false, _s.error_message)
		await process_frame
	return _check(test.call(), label)


func _barrier(phase: String) -> void:
	if _sync.is_empty():
		return
	var path := _sync.path_join(phase)
	var file := FileAccess.open(path + (".host" if _code == "" else ".guest"), FileAccess.WRITE)
	if not _check(file != null, "reached " + phase):
		return
	file.close()
	var peer := path + (".guest" if _code == "" else ".host")
	await _until(func(): return FileAccess.file_exists(peer), "peer reached " + phase, 60)


func _rows() -> Array:
	return _s.client.db.match_player.find_by_match_id(_s.match_id)


func _full(humans: int) -> bool:
	var rows := _rows()
	return rows.size() == _size and _game.combatants.size() == _size \
		and rows.filter(func(p): return not NetSession.is_bot(p)).size() == humans


func _roster() -> void:
	var identities := {}
	var positions := {}
	var own = _s.player(_s.mp_id)
	var teams := true
	var allies := 0
	var stable := true
	for row in _rows():
		var c = NetIds.lookup(row.id)
		var pose = _s.car_state(row.id)
		stable = stable and c != null and c in _game.combatants and c.net_id == row.id \
			and c.team == row.team and pose != null and pose.owner == row.identity
		if c != null and NetSession.is_bot(row):
			stable = stable and c.get_meta("bot_driver", "") == NetSession.bot_driver(row)
		if pose:
			positions[Vector2(pose.x, pose.z)] = true
		identities[row.identity] = true
		if row.identity == _s.game_match().host:
			_host_mp = row.id
		if _mode == "team_deathmatch":
			if row.team == own.team:
				allies += 1
			teams = teams and row.team in [1, 2] and (_case == "teams" or row.team == own.team or NetSession.is_bot(row))
		else:
			teams = teams and row.team == 0
	_check(stable and identities.size() == _size and _host_mp > 0, "one stable combatant, owner and car row per identity")
	_check(teams and (_mode != "team_deathmatch" or allies * 2 == _size),
		"balanced teams with all co-op humans together, or free for all")
	if _case == "teams":
		var other := _rows().filter(func(p): return p.id != own.id and not NetSession.is_bot(p))
		_check(other.size() == 1 and other[0].team != own.team, "mixed teams each have a human")
	if _case == "bounty":
		_check(_game.bounty != null, "shared Bounty scoreboard active")
	_check(positions.size() == _size, "distinct grid positions")
	_check(_game.remotes.size() == _size - (2 if _p2 else 1), "only remote seats are replicas")
	_check(_game.remotes.values().all(func(c): return c.car.get_node_or_null("Brain") == null),
		"no local AI attached to network replicas")
	if _p2:
		_check(_p2.identity != _s.identity and _p2.match_id == _s.match_id and _game.seats.size() == 2 \
			and _game.cameras.size() == 2 and _game.seats[1].net_id == _p2.mp_id, "two local views and independent seats")


func _watch() -> void:
	_s.joined.connect(func(_mid, _mp): _history = _shots.size() + _kills.size())
	_s.fire_row.connect(func(row):
		if _shots.has(row.id):
			_duplicate += 1
		_shots[row.id] = row.shooter_mp
		var shooter = _s.player(row.shooter_mp)
		if shooter and NetSession.is_bot(shooter):
			_bot_fire += 1
			_weapons[row.weapon] = _weapons.get(row.weapon, 0) + 1
		if _live_start and row.fired_at - _live_start < _game.deployment_time() * 1e6:
			_early += 1
		if shooter and row.target_mp.is_some():
			var target = _s.player(row.target_mp.unwrap())
			if target and shooter.team != 0 and target.team == shooter.team:
				_friendly += 1
			if target and NetSession.is_bot(shooter):
				_targets += 1
	)
	_s.kill_row.connect(func(row):
		if _kills.has(row.id):
			_duplicate += 1
		_kills[row.id] = row.victim_mp
	)
	_s.damage_row.connect(func(row):
		if row.attacker_mp.is_some() and row.attacker_mp.unwrap() != row.victim_mp:
			var a = _s.player(row.attacker_mp.unwrap())
			var b = _s.player(row.victim_mp)
			if a and NetSession.is_bot(a) and row.amount > 0:
				_damage += 1
			if a and b and a.team != 0 and a.team == b.team:
				_friendly += 1
	)
	_s.pad_row.connect(func(row):
		if not row.ready and row.last_taken_by.is_some():
			var p = _s.player(row.last_taken_by.unwrap())
			if p and NetSession.is_bot(p):
				_pads[row.pad_id] = true
	)
	_s.player_row.connect(func(row):
		if row.id == _host_mp and not row.connected:
			_offline = true
	)
	_s.car_row.connect(func(row):
		if _s.resyncing or _s.match_state != CarcombatTypes.MatchState.Live:
			return
		var p = _s.player(row.mp_id)
		if not p:
			return
		if NetSession.is_bot(p):
			if _offline and _s.player(_host_mp) and not _s.player(_host_mp).connected:
				_offline_updates += 1
		elif p.id == _host_mp and not p.connected:
			_stand_in += 1
	)


func _process(_delta: float) -> bool:
	if not _monitor or _s.resyncing or _game.state != GameMode.PLAYING:
		return false
	# Measure displacement on the interpolated scene nodes, keyed by seat.
	for id in _game.remotes:
		var c = _game.remotes[id]
		var p = _s.player(id)
		if p and NetSession.is_bot(p) and c.alive:
			var pos: Vector3 = c.car.global_position
			if not _origin.has(id):
				_origin[id] = pos
			elif pos.distance_to(_origin[id]) > 5.0:
				_moving[id] = true
	# Give autopilot a trigger hold even in a sparse frontier.
	for c in [_game.player, _game.seats[1]] if _p2 else [_game.player]:
		if c.alive and not c.ceasefire:
			if not _p2:
				c.want_mg = true
			if is_instance_valid(c.target):
				_locks[c.target.net_id] = true
				if Combatant.allied(c, c.target):
					_friendly += 1
	return false


func _couch_controls() -> void:
	# The dummy backend has no physical joystick enumeration. Inject the same
	# SDL-layout events used by controller_seats_test through Godot's Input.
	for seat in _game.seats:
		seat.car.input_source._pair = SeatInput.allocate([8], [])
	var axis := InputEventJoypadMotion.new()
	axis.device = 8
	axis.axis = JOY_AXIS_TRIGGER_RIGHT
	axis.axis_value = 0.8
	Input.parse_input_event(axis)
	Input.flush_buffered_events()
	await physics_frame
	var one: CarController = _game.player.car
	var two: CarController = _game.seats[1].car
	_check(one.input_source.drive(one).throttle == 0 and two.input_source.drive(two).throttle > 0,
		"controller throttle only drives P2")
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.physical_keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	var button := InputEventJoypadButton.new()
	button.device = 8
	button.button_index = JOY_BUTTON_LEFT_SHOULDER
	button.pressed = true
	Input.parse_input_event(button)
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()


func _disconnect() -> void:
	var seat := _s.mp_id
	var identity := _s.identity
	var roster := _rows().map(func(p): return p.id)
	roster.sort()
	# Keep the real SDK offline longer than the server stand-in grace period.
	_s.client.connection_options.reconnect_initial_delay = 9.0
	_s.client.connection_options.reconnect_max_delay = 9.0
	_s.client.connection_options.reconnect_jitter_fraction = 0.0
	_s.client._connection._websocket.close(1001, "local reconnect exercise")
	if not await _until(func(): return _s.reconnects > 0 and not _s.resyncing, "host socket restored"):
		return
	var after := _rows().map(func(p): return p.id)
	after.sort()
	_check(after == roster and _s.mp_id == seat and _s.identity == identity and _s.player(seat).connected,
		"same host seat, identity and rival roster on reconnect")
	# A local send counter also advances during a reconnect. Require a fresh
	# sequence acknowledged in the server's own car row.
	var tick: int = _s.car_state(seat).client_tick
	await _until(func(): return _s.car_state(seat).client_tick > tick + 10, "human movement resumes after handoff")


func _capture() -> void:
	if _shot == "":
		return
	if not _check(DisplayServer.get_name() != "headless", "capture renderer enabled"):
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	_check(img != null and img.save_png(_shot) == OK, "live capture " + _shot)


func _locked_grid() -> void:
	# A separate identity tries the same exact code while the grid is live.
	var late := NetSession.new()
	late.host = _s.host
	late.arena_id = _arena
	late.requested_id = _s.match_id
	late.create = false
	late.join_live = true
	root.add_child(late)
	if await _until(func(): return late.mp_id > 0 or late.error_message != "", "late Wafra attempt resolved"):
		_check(late.mp_id == 0 and "Dust Crown" in late.error_message and _full(_humans),
			"a new identity cannot replace a live Dust Crown rival")
	await late.leave(true)
	late.queue_free()


func _play() -> void:
	var host := _code == ""
	var late := _case == "ffa" and not host
	var online := {"host": "http://127.0.0.1:%d" % _port, "database": "carcombat",
		"mode": _mode, "name": "DANA" if host else "HAMAD", "create": host, "join_live": late}
	if _series:
		online.one_time_token = false
	if host:
		online.merge({"bot_count": _size, "bot_skill": 1, "bot_coop": _case in ["coop", "couch"], "couch": _case == "couch"})
	elif _case in ["teams", "bounty"]:
		online.filter_mode = true  # Exercise open-game search, including Teams vs co-op.
	else:
		online.code = _code
	MatchMenu.launch(self, {"map": _arena, "online": online,
		"player_autopilot": not (host and _case == "couch"), "hitstop": false})
	if not await _until(func(): return current_scene and current_scene.game, "world loaded", 60):
		return
	_game = current_scene.game
	_s = _game.session
	_watch()
	if not await _until(func(): return _s.mp_id > 0 and _s.game_match() != null, "server confirmed room and seat"):
		return
	if late:
		_check(_history == 0, "no historical attacks replayed on drop-in")
	if host and _case != "ffa":
		print("RIVALS_ROOM ", NetSession.room_code(_s.match_id))
	if not late:
		var expected := 1 if _case == "ffa" else _humans
		if not await _until(func(): return _full(expected), "filled lobby", 60):
			return
		_check(_game.lobby.visible and _rows().all(func(p): return not NetSession.is_bot(p) or p.ready),
			"AI seats are already ready in the lobby")
		var car := "armor" if host else "speed"
		_game.lobby.pick(car)
		if not await _until(func(): return _s.player(_s.mp_id).car_variant == car, "lobby car choice applied"):
			return
		if _case == "couch" and host:
			_p2 = _game.couch_session
			if not await _until(func(): return _p2 and _p2.mp_id and _s.player(_p2.mp_id), "couch seat joined"):
				return
			_p2.choose_car("speed")
			if not await _until(func(): return _s.player(_p2.mp_id).car_variant == "speed", "P2 car choice applied"):
				return
			_p2.set_ready(true)
		_game.lobby.set_ready(true)
	if not await _until(func(): return _game.state == GameMode.PLAYING, "entered live round", 60):
		return
	_live_start = _s.game_match().state_changed_at
	if host and _case == "ffa":
		if not await _until(func(): return _bot_fire > 0, "solo field already fighting before invitation", 40):
			return
		print("RIVALS_ROOM ", NetSession.room_code(_s.match_id))
	elif late:
		_check(_game.ceasefire_left() <= 0, "drop-in does not restart deployment")
	if not await _until(func(): return _full(_humans), "%d humans + %d server rivals" % [_humans, _size - _humans], 60):
		return
	_check(_game.mode_id() == _mode and _game.map.id == _arena and not _game.lobby.visible,
		"playlist and arena from server")
	_check(_s.bot_count == _size and _s.bot_skill == 1 and _s.bot_coop == (_case in ["coop", "couch"]),
		"both clients received the host's grid and difficulty")
	_roster()
	_monitor = true
	if not late and _case != "ffa":
		_check(_game.ceasefire_left() > 0 and _game.player.ceasefire, "opening truce")
	if _p2:
		await _couch_controls()
	if host and _case == "wafra":
		await _locked_grid()
	if _case == "coop":
		await _barrier("connected")
		if host:
			await _disconnect()
		else:
			await _until(func(): return _offline and _s.player(_host_mp).connected, "host disconnected and returned")
			_check(_offline_updates > 0 and _stand_in > 0, "rivals and substitute kept driving while the host was offline")
	if not await _until(func(): return not _game.player.ceasefire and _game.state == GameMode.PLAYING, "combat unlocked"):
		return
	await create_timer(4.0, true, false, true).timeout
	await _capture()
	await _until(func(): return _bot_fire > 0 and _damage > 0, "server rivals fired and dealt damage", 45)
	_check(_moving.size() >= (_size - _humans) * 0.5, "at least half the rivals moved more than five metres")
	await _until(func(): return _s.car_state(_s.mp_id).client_tick > 10 and _shots.values().has(_s.mp_id),
		"P1 drove and fired through the server", 8)
	if _p2:
		await _until(func(): return _s.car_state(_p2.mp_id).client_tick > 10 and _shots.values().has(_p2.mp_id),
			"P2 independently drove and fired", 8)
	if _case == "wafra":
		_check(_game.storm != null and _game.round_time == 420.0, "Wafra storm and clock")
		if not host:
			# Two reports for one wreck must never generate two eliminations.
			_s.report_self_destruct()
			_s.report_self_destruct()
			if await _until(func(): return not _game.player.alive and _game.storm.watching != null, "retired into spectator view"):
				var place: int = _game.score_for(_game.player)
				_s.client._connection._websocket.close(1001, "local spectator reconnect")
				await _until(func(): return _s.reconnects > 0 and not _s.resyncing, "spectator reconnected")
				_check(not _game.player.alive and _game.player.deaths == 1 and _kills.values().count(_s.mp_id) == 1 \
					and place > 0 and _game.score_for(_game.player) == place,
					"same placement, no extra life or duplicated death")
	if _series or (OS.get_environment("RIVALS_FINISH") == "1" and _case in ["coop", "wafra"]):
		await _finish_round()
	await _barrier("checked")
	if _case == "ffa":
		if host:
			await _s.leave(true)
		else:
			await _until(func(): return _full(1), "departing host replaced by an AI seat")
			_check(_game.state == GameMode.PLAYING and _game.player.net_id == _s.mp_id \
				and _s.game_match().host == _s.identity and NetIds.lookup(_host_mp) == null,
				"drop-in player retained control and inherited host after exit")
	_check(_early == 0 and _friendly == 0 and _duplicate == 0, "no truce fire, allied attacks or repeated fire/kill events")
	print("RIVALS_STATS match=", _s.match_id, " mp=", _s.mp_id, " sent=", _game.sent, " moving=", _moving.size(),
		" locks=", _locks.size(), " bot_shots=", _bot_fire, " ai_targets=", _targets, " damage=", _damage, " ai_pads=", _pads.size(),
		" kills=", _kills.size(), " offline_motion=", _offline_updates, " substitute=", _stand_in,
		" early=", _early, " friendly=", _friendly, " duplicates=", _duplicate)
	if _series and _fails == 0:
		await _next_lobby()


## Exercise the actual podium -> rematch -> new GameMode path on the same
## server, including the second profile in the test's disposable user folder.
func _next_lobby() -> void:
	_monitor = false
	var first := _s.match_id
	var mine := _s.identity
	var second := _p2.identity if _p2 else PackedByteArray()
	var scene := current_scene.get_instance_id()
	_game.start_round()
	var end := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < end:
		await process_frame
		if current_scene and current_scene.get_instance_id() != scene and current_scene.game is OnlineMode:
			break
	if not _check(current_scene != null and current_scene.get_instance_id() != scene and current_scene.game is OnlineMode,
			"rematch switched to fresh scene"):
		return
	_game = current_scene.game
	_s = _game.session
	_p2 = _game.couch_session
	if not await _until(func(): return _s.match_id > first and _full(_humans) and (not _p2 or _p2.mp_id > 0),
			"both friends and AI in a new room", 55):
		return
	_check(_s.identity == mine and (second.is_empty() or (_p2 and second == _p2.identity)),
		"same human identities across rematch")
	_check(_s.series.includes(first) and _s.series.rounds == 1 and _s.bot_count == _size and _s.bot_skill == 1
		and _s.bot_coop and not _s.player(_s.mp_id).ready and (not _p2 or not _p2.player(_p2.mp_id).ready),
		"Diwaniya carried results and settings, both local seats unready")
	await _barrier("rematch-%d" % _s.match_id)


## Optional full production clock, no fast-forward or special server reducer.
func _finish_round() -> void:
	if not await _until(func(): return _s.match_state == CarcombatTypes.MatchState.Results,
			"reached the podium", 450):
		return
	# Let the SDK deliver the rest of the final transaction.
	await process_frame
	var room = _s.game_match()
	var result := [room.winner_mp.unwrap() if room.winner_mp.is_some() else 0,
		room.winner_team.unwrap() if room.winner_team.is_some() else 0]
	var board := []
	for row in _rows():
		board.append([row.id, row.team, row.kills, row.deaths, row.score, row.alive])
	board.sort_custom(func(a, b): return a[0] < b[0])
	var digest := JSON.stringify([result, board]).sha256_text()
	var alive := _rows().filter(func(row): return row.alive).size()
	print("RIVALS_PODIUM duration_s=", (room.state_changed_at - _live_start) / 1e6,
		" winner=", result, " alive=", alive, " scoreboard=", digest, " weapons=", _weapons)
	if _case in ["wafra", "jal"]:
		_check(alive <= 1 and board.size() == 32, "32 starters and at most one survivor")
	var next := _s.rematch_options()
	_check(not next.is_empty() and next.online.bot_count == _size and next.online.bot_skill == 1 \
		and next.online.bot_coop == (_case in ["coop", "couch"]) and next.online.series.includes(room.id),
		"Diwaniya retained room settings and recorded one result")
	await _barrier("podium-" + digest)


func _run() -> void:
	await _play()
	_monitor = false
	if is_instance_valid(_p2):
		await _p2.leave(true)
	if is_instance_valid(_s):
		await _s.leave(true)
	print("RIVALS_DONE ", _case, " fails=", _fails)
	quit(_fails)

extends SceneTree
## Actual online mode and SDK, one process per peer. No score or ball RPCs.
## The host and joining player take on two server strikers. Both must
## independently observe the same first goal and post-goal kickoff.

var _host := false
var _split := false
var _dir := ""
var _shot := ""
var _scene
var _game
var _timer := 0.0
var _ready_sent := false
var _started := false
var _goal := ""
var _furthest := 0.0
var _updates := 0
var _fails := 0
var _done := false
var _full := false
var _restarted := false
var _checked_gate := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_host = args.has("--create")
	_split = args.has("--split")
	_full = args.has("--full")
	var options := {
		"host": args[0], "database": args[1], "create": _host,
		"name": "SARA" if _host else "YOUSEF",
		"mode": "heatball", "bot_count": 4, "bot_skill": 1,
		"bot_coop": not _split, "couch": _split and _host, "one_time_token": true
	}
	_dir = args[2]
	for arg in args:
		if arg.begins_with("--code="):
			options.code = arg.trim_prefix("--code=")
		if arg.begins_with("--shot="):
			_shot = arg.trim_prefix("--shot=")
	_scene = load("res://main.tscn").instantiate()
	_scene.game_options = {"map": "furnace", "online": options}
	root.add_child(_scene)


func _check(label: String, ok: bool) -> void:
	print("PASS " if ok else "FAIL ", label)
	_fails += int(not ok)


func _finish() -> void:
	_done = true
	print("HEATBALL_ONLINE_DONE fails=", _fails, " room=", _game.session.match_id, " goal=", _goal)
	# Both peers have time to receive the kickoff before either leaves.
	await create_timer(0.7).timeout
	await _game._leave_both()
	quit(_fails)


func _challenge(link: NetSession) -> void:
	var call := link.client.reducers.fire_weapon(link.match_id, 1, "mg", 0, 0, 0, 0, 0, -1, Option.none())
	await call.wait_for_response(6.0)
	_checked_gate = not call.is_ok() and call.error_message.contains("Heatball has no weapons")
	_check("server rejects an attempted weapon shot", _checked_gate)


func _process(delta: float) -> bool:
	if _done:
		return false
	_timer += delta
	if not _game:
		_game = _scene.get_node_or_null("Game")
		return false
	var s: NetSession = _game.session
	if s.error_message or _timer > (400.0 if _full else 110.0):
		_check("session error or timeout " + s.error_message, false)
		_finish()
		return false
	if not s.match_id:
		return false
	if s.match_state == CarcombatTypes.MatchState.Lobby and not _ready_sent:
		if _split and _host and not _game.lobby._guest_present():
			return false
		var path := _dir.path_join("invite")
		if _host and not FileAccess.file_exists(path):
			var out := FileAccess.open(path, FileAccess.WRITE)
			out.store_string(NetSession.room_code(s.match_id))
			out.close()
		var rows := s.client.db.match_player.find_by_match_id(s.match_id)
		var humans := rows.filter(func(p): return not NetSession.is_bot(p))
		if humans.size() != (3 if _split else 2):
			return false
		_check("one full field", rows.size() == 4 and s.bot_count == 4)
		_check("two teams of two", rows.filter(func(p): return p.team == 1).size() == 2)
		_check("co-op admission", _split or humans.all(func(p): return p.team == 1))
		# Count actual incoming physics snapshots independently from
		# how many frames the optional software renderer can draw.
		s.client.db.heatball_state.updated.connect(func(_old, _row): _updates += 1)
		_ready_sent = true
		if _split and _host:
			_game.lobby.set_ready(true, 1)
		_game.lobby.set_ready(true)
		return false
	if _game.state == GameMode.ENDED:
		var results = _game.pitch
		var gm = s.game_match()
		var win_team := int(gm.winner_team.unwrap()) if gm.winner_team.is_some() else 0
		var winner := 1 if results.score[0] > results.score[1] else (2 if results.score[0] < results.score[1] else 0)
		_check("scoreboard agrees with match authority", win_team == winner and results.winner == winner - 1)
		_check("sport statistics and real kickoff", results.stats.size() == 4 and _restarted)
		_check("rematch keeps sport configuration", s.rematch_options().online.mode == "heatball")
		print("FINAL_SCORE %d-%d" % results.score)
		_finish()
		return false
	if not _game.pitch or _game.state not in [GameMode.COUNTDOWN, GameMode.PLAYING]:
		return false
	var pitch = _game.pitch
	if not _started and _game.state == GameMode.PLAYING:
		_started = true
		_challenge(s)
		_check("ball camera per seat", pitch.cameras.size() == (2 if _host and _split else 1) and _game.cam is BallCamera)
		_check("four cars in the shared view", pitch.cars.size() == 4)
		for camera in pitch.cameras:
			var body: CarController = camera.target
			print("KICKOFF ", body.position, " frozen=", body.freeze)
			_check("local car on pitch at kickoff", body.position.y > 0.1 and body.position.y < 5.0 and absf(body.position.z) > 20 and not body.freeze)
		_check("no combat HUD", not _game.hud.visible and not _game.upgrades_ui.visible)
		_check("boost pads only", _game.pickups.slots.size() == 6 and _game.pickups.slots.all(func(p): return p.kind == "heat"))
		# A real 60 Hz local car, untouched tuning. Hit the kickoff once.
		if _host:
			_game.player_car.use_override = true
			_game.player_car.override_in = {"throttle": 1.0, "nitro": true}
	if not _started:
		return false
	if _host:
		_game.player_car.use_override = _game.state == GameMode.PLAYING and _game.flow.time_in_state < 1.8
	_furthest = maxf(_furthest, pitch.ball.position.length())
	if _shot and pitch.touches and _furthest > 8:
		var shot := root.get_texture().get_image()
		_check("rendered capture", shot.save_jpg(_shot, 0.94) == OK)
		_shot = ""
	if not _goal and pitch.celebration > 0:
		_goal = "%d-%d" % pitch.score
		print("FIRST_GOAL ", _goal)
	if _goal and not _restarted and _game.state == GameMode.COUNTDOWN:
		_restarted = true
		print("RESTART ", pitch.score, " at ", pitch.ball.position, " touches=", pitch.touches, " snapshots=", _updates, " distance=", _furthest)
		_check("received authority check", _checked_gate)
		_check("server touches and ball travel", pitch.touches > 0 and _furthest > 53 and _updates > 20)
		_check("shared score survived kickoff", _goal == "%d-%d" % pitch.score and pitch.ball.position.length() < 3)
		_check("no combat events", s.client.db.fire_event.iter().is_empty() and s.client.db.kill_event.iter().is_empty())
		if not _full:
			_finish()
	return false

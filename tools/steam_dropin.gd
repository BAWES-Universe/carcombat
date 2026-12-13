extends SceneTree
## Third client for the loopback smoke. Drive the actual cross-arena path from
## a Steam join, after the original pair is already playing in Junkyard.
var _fails := 0
var _code := ""
var _started := 0
var _live := 0
var _sent := 0
var _snapshot_shots := 0
var _watched := 0


func _initialize() -> void:
	_started = Time.get_ticks_msec()
	var host := "http://127.0.0.1:3000"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--code="):
			_code = arg.trim_prefix("--code=")
		if arg.begins_with("--port="):
			host = "http://127.0.0.1:%d" % int(arg.trim_prefix("--port="))
	if not NetSession.parse_code(_code):
		print("Supply -- --code=000001 [--port=3000] for a live local Junkyard room.")
		quit(2)
		return
	MatchMenu.launch.call_deferred(self, {"map": "safat", "player_autopilot": true,
		"online": {"host": host, "create": false, "code": _code, "steam_join": true, "name": "LATE"}})


func _check(valid: bool, detail: String) -> void:
	print("PASS " if valid else "FAIL ", detail)
	if not valid:
		_fails += 1


func _process(_dt: float) -> bool:
	var now := Time.get_ticks_msec()
	if now - _started > 75000:
		print("FAIL timed out")
		quit(1)
		return true
	if not current_scene:
		return false
	var game = current_scene.get_node_or_null("Game")
	if not game or not game.session:
		return false
	var s: NetSession = game.session
	if s.error_message:
		print("FAIL ", s.error_message)
		quit(1)
		return true
	if _watched != s.get_instance_id():
		_watched = s.get_instance_id()
		s.fire_row.connect(func(_row):
			if s.match_state != CarcombatTypes.MatchState.Live:
				_snapshot_shots += 1
		)
	if game.state != GameMode.PLAYING:
		return false
	if not _live:
		_live = now
		_sent = game.sent
		_check(s.match_id == int(_code) and s.mp_id > 0 and game.map.id == "junkyard", "pinned room after cross-arena reload")
		_check(not game.lobby.visible and game.snaps > 0 and game.player.alive, "live spawn, no Ready screen")
		_check(game.remotes.size() == 2 and s.player(s.mp_id).car_variant == "balanced", "two rivals, server chassis")
		_check(_snapshot_shots == 0, "no snapshot fire callbacks")
	if now - _live < 3300:
		return false
	_check(game.sent > _sent + 5, "sending movement")
	_check(game.time_left < int(s.game_match().time_limit_s) - 4 and game.time_left > 0, "in-progress server clock")
	print("STEAM_DROPIN_DONE fails=", _fails)
	quit(_fails)
	return true

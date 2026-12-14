extends Node
## One receipt per completed round, independent of pause, rematch and podium lifetime.
const PASS := preload("res://scripts/game/driver_pass.gd")
var game: GameMode
var receipt: Dictionary = {}
var _advancing := false
var _local_podium: ResultsScreen


func _split_survival() -> bool:
	return not game is OnlineMode and game.mode_id() in ["royale", "duos"] and game.get("seats") is Array


func _init(g: GameMode) -> void:
	name = "Intermission"
	game = g


func _process(_dt: float) -> void:
	if game.state != GameMode.ENDED:
		receipt.clear()
		if _local_podium:
			_local_podium.queue_free()
			_local_podium = null
		return
	if receipt.is_empty():
		finish()
	# This mode uses a shared HUD, so there is no solo CombatHUD to
	# request the podium. One snapshot covers both drivers and the team.
	if _split_survival() and not _local_podium:
		_local_podium = ResultsScreen.new()
		_local_podium.game = game
		_local_podium.name = "ResultsScreen"
		add_child(_local_podium)


func finish() -> Dictionary:
	if not receipt.is_empty() or game.state != GameMode.ENDED:
		return receipt
	var place := 1
	var kills := 0
	var won := false
	match game.mode_id():
		"rush":
			won = game.improved
			place = 1 if won else 4
		"heatball":
			won = game.winner == (game.player.team - 1 if game is OnlineMode else 0)
			place = 1 if won else 2
		_:
			if not game.player:
				return {}
			var pos := game.standings().find(game.player)
			if pos < 0:
				return {}
			place = pos + 1
			kills = game.player.kills
			won = game.winner == game.player
			if game.mode_id() == "duos" and _split_survival():
				place = maxi(1, game.score_for(game.player))
				won = place == 1
				kills += game.seats[1].kills
			if game is OnlineMode and game.session:
				var gm = game.session.game_match()
				if gm and gm.winner_team.is_some():
					won = gm.winner_team.unwrap() == game.player.team
					if gm.mode_id == "duos":
						place = maxi(1, game.score_for(game.player))
	var save: bool = bool(game.options.get("career", false)) and not game.options.get("player_autopilot", false)
	var result := {}
	if game.options.get("night_duel", false):
		result.ms = roundi(1000.0 * (game.round_time - maxf(0, game.time_left)))
		result.clean = game.player.deaths == 0 and kills >= game.kill_target
	if game.mode_id() == "clash":
		if game.coop:
			won = game.winner.team == game.player.team
			place = 1 if won else 2
			kills = game.team_score(game.player.team)
		# Either seat can earn the keepsake for the shared profile.
		result.pearl_run = game.seats.any(func(c): return c.get_meta("pearl_run", false))
	elif _split_survival():
		result.pearl_run = game.seats.any(func(c): return c.get_meta("pearl_run", false))
	elif game.player and game.player.get_meta("pearl_run", false):
		result.pearl_run = true
	receipt = PASS.settle(place, kills, won, game.options, save, result)
	var hub = get_node_or_null("/root/SteamHub") if is_inside_tree() else null
	if hub and hub.connected and receipt.get("saved", false):
		hub.progress.after_round()
	return receipt


func advance() -> void:
	if _advancing or finish().is_empty():
		return
	_advancing = true
	var next: int = (receipt.tour + 1) % PASS.CUP.size()
	var opts := PASS.stage(next, receipt.points if next else 0, game.options.get("variant", "hero"))
	for key in ["garage_ids", "garage_finishes"]:
		if game.options.has(key):
			opts[key] = game.options[key]
	MatchMenu.launch.call_deferred(get_tree(), opts)

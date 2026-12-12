extends Node
## One receipt per completed round, independent of pause, rematch and podium lifetime.
const PASS := preload("res://scripts/game/driver_pass.gd")
var game: GameMode
var receipt: Dictionary = {}
var _advancing := false


func _init(g: GameMode) -> void:
	name = "Intermission"
	game = g


func _process(_dt: float) -> void:
	if game.state != GameMode.ENDED:
		receipt.clear()
	elif receipt.is_empty():
		finish()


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
			won = game.winner == 0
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
			if game is OnlineMode and game.session:
				var gm = game.session.game_match()
				if gm and gm.winner_team.is_some():
					won = gm.winner_team.unwrap() == game.player.team
	var save: bool = bool(game.options.get("career", false)) and not game.options.get("player_autopilot", false)
	receipt = PASS.settle(place, kills, won, game.options, save)
	return receipt


func advance() -> void:
	if _advancing or finish().is_empty():
		return
	_advancing = true
	var next: int = (receipt.tour + 1) % PASS.CUP.size()
	var opts := PASS.stage(next, receipt.points if next else 0, game.options.get("variant", "hero"))
	MatchMenu.launch.call_deferred(get_tree(), opts)

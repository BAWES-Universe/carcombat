extends RefCounted
## Run the same three Final Call stages for two drivers on one screen.
## The local series belongs to this pair. Never overwrite either a solo
## checkpoint or a best run on the shared profile.
const PASS := preload("res://scripts/game/driver_pass.gd")


static func stage(i: int, points := [0, 0]) -> Dictionary:
	var opts: Dictionary = PASS.CUP[i].duplicate()
	if opts.mode == "bounty":
		opts.bounty = true
	if opts.mode != "royale":
		opts.mode = "clash"
	opts.merge({"split_cup": i, "cup_scores": points.duplicate(), "career": false,
		"seats": "duel", "autostart": true, "bots": 10 if opts.mode == "royale" else 2})
	return opts


static func scores(game) -> Array:
	var standings: Array = game.standings()
	var totals: Array = game.options.cup_scores.duplicate()
	for i in 2:
		totals[i] += PASS.points_for(standings.find(game.seats[i]) + 1)
	return totals


static func advance(game) -> void:
	var leg: int = (game.options.split_cup + 1) % PASS.CUP.size()
	var opts := stage(leg, scores(game) if leg else [0, 0])
	for key in ["garage_ids", "garage_finishes", "variant"]:
		if game.options.has(key):
			opts[key] = game.options[key]
	opts.devices = [game.seats[0].car.input_source.device(), game.seats[1].car.input_source.device()]
	MatchMenu.launch.call_deferred(game.get_tree(), opts)

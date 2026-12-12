extends SceneTree
## godot --headless --path . --fixed-fps 60 -s tools/bounty_test.gd
## Exercise the real death signal, HUD, restart, match timer and online snapshot.

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = {
		"mode": "bounty",
		"map": "junkyard",
		"bots": 3,
		"seed": 73,
		"autostart": true,
		"countdown": 0.0,
		"kill_target": 3,
		"hitstop": false,
	}
	root.add_child(scene)
	var game = scene.get_node("Game")
	scene.get_node("AudioDirector").queue_free()  # Deterministic rapid KOs outpace real-time audio.
	await process_frame
	if game.mode_id() != "bounty":
		_check(false, "Bounty is registered")
		quit(1)
		return
	var p = game.player
	var a = game.bots[0]
	var b = game.bots[1]
	var c = game.bots[2]
	var cars = game.combatants
	_check(game.bounty.marked(cars) == null, "no mark until the first point")
	b._die(a, "RAM")
	await process_frame
	await process_frame
	_check(game.score_for(a) == 1 and game.hud._crown.visible, "a regular KO earns one and raises the crown")
	c._die(p, "RAM")
	_check(game.bounty.marked(cars) == p, "lower ID carries the crown on a tie")
	p._die(p, "RAM")
	_check(game.score_for(p) == 1 and game.bounty.marked(cars) == a, "self-KO pays zero and transfers the mark")
	p.respawn()
	_check(game.bounty.marked(cars) == p, "respawning changes eligibility immediately")
	p._die(null, "")
	p.respawn()
	_check(game.score_for(p) == 1 and game.standings()[0] == a, "environment pays zero and fewer deaths wins a draw")
	p._die(a, "RAM")
	_check(
		game.state == game.ENDED and game.winner == a and game.score_for(a) == 4,
		"marked KO pays three and crosses the target"
	)
	await process_frame
	await process_frame
	_check(
		game.hud._results._rows[0].score == 4 and not game.hud._crown.visible,
		"podium shows points and removes the mark"
	)
	game.start_round()
	_check(game.score_for(a) == 0 and game.bounty.marked(cars) == null, "restart clears scores")
	b._die(a, "RAM")
	a._die(p, "RAM")
	_check(game.score_for(p) == 3 and game.winner == p, "an exact target ends the match")
	game.start_round()
	b._die(a, "RAM")
	game.time_left = 0
	await process_frame
	await process_frame
	_check(game.state == game.ENDED and game.winner == a, "the clock awards the leading score")
	var online := preload("res://scripts/game/bounty_board.gd").new()
	online.observe({"id": p.net_id, "score": 9, "alive": false, "deaths": 2})
	online.observe({"id": b.net_id, "score": 6, "alive": true, "deaths": 1})
	_check(
		online.marked(cars) == b and online.ranks_before(p, b),
		"replicated score and alive flags override cosmetic state"
	)
	online.forget(b.net_id)
	_check(online.marked(cars) == null, "leaving the match releases the mark")
	print("BOUNTY_DONE fails=", _fails)
	quit(_fails)

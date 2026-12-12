extends SceneTree
## godot --headless --path . --fixed-fps 60 -s tools/royale_test.gd
## The storm fixtures mirror server/carcombat/src/royale.rs. Test a real round
## through Combatant, the clock and the camera, plus replay and tie breaks.
const RULES := preload("res://scripts/game/storm_rules.gd")

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_fails += 1


func _check_curve() -> void:
	for f in [
		[0, 100, 5],
		[20, 100, 5],
		[35, 83.5, 5],
		[50, 67, 5],
		[65, 67, 10],
		[95, 36, 10],
		[105, 36, 20],
		[138, 8, 20],
		[150, 0, 20]
	]:
		var r := 100.0 * RULES.fraction(f[0])
		var center := RULES.eye(2, 100, r)
		_check(
			(
				is_equal_approx(r, f[1])
				and center.is_equal_approx(Vector2.LEFT * (100.0 - f[1]) / 4)
				and RULES.damage(f[0]) == f[2]
			),
			"storm geometry and damage at %ds" % f[0]
		)
	_check(RULES.eye(3, 180, 0) == Vector2(0, -45), "storm changes direction with the match seed")


func _run() -> void:
	_check_curve()
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = {
		"mode": "royale",
		"map": "safat",
		"seed": 212,
		"autostart": true,
		"countdown": 0.0,
		"hitstop": false,
		"variant": "hero"
	}
	root.add_child(scene)
	scene.get_node("AudioDirector").queue_free()
	var g = scene.game
	if g.mode_id() != "royale" or not g.storm:
		_check(false, "Dust Crown is registered")
		quit(1)
		return
	var cars: Array = g.combatants
	var p = g.player
	var a = g.bots[0]
	var b = g.bots[1]
	var spawns := {}
	var names := {}
	for c in cars:
		spawns[c.car.global_position] = true
		names[c.display_name] = true
	_check(
		names.size() == 12 and spawns.size() == 12 and g.round_time == 150,
		"12 distinct drivers and starts"
	)
	var equipped := true
	for c in g.bots:
		if c.car.get_node("Brain").storm != g.storm or SpecialWeapons.of(c).signature == null:
			equipped = false
	_check(equipped, "bots share storm data and have their driver specials")
	var edge := Vector3(g.map.bounds_radius - 2.0, 0, 0)
	_check(
		g.storm.safe_goal(edge, edge, Vector3.RIGHT, 1.0).is_equal_approx(Vector3.ZERO),
		"bots turn back inside"
	)
	p.take_hit({"attacker": a, "weapon": "MG", "amount": 200})
	_check(
		(
			g.score_for(p) == 12
			and a.kills == 1
			and g.score_for(a) == 0
			and g.salvage.drops.size() == 1
		),
		"first KO awards placement separately from the kill and drops salvage"
	)
	for i in 140:
		await physics_frame
	_check(
		not p.alive and g.storm.watching == a and g.cam.target == a.car,
		"permanent death and automatic spectator camera"
	)
	g.storm.switch_view(1)
	_check(g.storm.watching == b and g.cam.target == b.car, "cycle spectator target")
	for c in g.bots:
		c.car.global_position = edge
		c.health = 24
		c.shield = 20
		c.set_upgrades(3, 0, 0)
		c.kills = 0
	b.kills = 1
	g._apply_exposure(65)
	_check(a.health == 14 and b.health == 14, "storm penetrates shields and armor")
	g._apply_exposure(105)
	_check(
		g.state == GameMode.ENDED and g.winner == b and g.score_for(a) == 2 and g.score_for(b) == 1,
		"simultaneous exposure resolves by health, KOs and seat"
	)
	_check(
		(
			g.kill_log.size() == 11
			and g.kill_log.back().weapon == "STORM"
			and g.kill_log.back().killer == null
		),
		"one life each and no killer credit for a storm death"
	)
	g.start_round()
	_check(
		(
			g.state == GameMode.PLAYING
			and g.storm.survivors().size() == 12
			and g.cam.target == p.car
			and g.storm.watching == null
			and g.kill_log.is_empty()
			and g.salvage.drops.is_empty()
			and cars.all(
				func(c): return g.score_for(c) == 0 and c.kills == 0 and not c.respawn_enabled
			)
		),
		"play again clears scores, salvage and spectator state"
	)
	# Let the accelerated clock run from start to finish. At these positions
	# everyone is exposed by the end, but several will survive on health.
	g.round_time = 5.0
	g.start_round()
	for c in cars:
		c.health = 95
		c.car.freeze = true
		# Same windward edge and storm ticks for all, clear of pads and walls.
		c.car.global_position = Vector3(120.0, 24.0, 8.0 * (c.net_id - 6))
		if c != p:
			c.car.get_node("Brain").enabled = false
	p.health = 100
	a.kills = 7
	for frame in 330:
		if g.state == GameMode.ENDED:
			break
		await physics_frame
	_check(
		g.state == GameMode.ENDED and g.winner == p and p.health == 45,
		"full timed round favors health over kills"
	)
	_check(
		g._last_tick == 5 and g.standings().map(g.score_for) == range(1, 13),
		"final tick and unique finish order"
	)
	scene.queue_free()
	await process_frame
	await process_frame
	print("ROYALE failures=", _fails)
	quit(_fails)

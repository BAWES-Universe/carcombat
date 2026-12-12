extends SceneTree
## Test the production countdown, drive-only interval and rematch. No player
## preference or grace timer on the car can bypass the match clock.
const RULES := preload("res://scripts/game/storm_rules.gd")
const GRID := preload("res://scripts/game/spawn_grid.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	failures += int(not ok)


func _frontier() -> void:
	for frame in [
		[0, 1050, 2], [60, 1050, 2], [95, 903, 2], [130, 756, 2],
		[165, 756, 5], [245, 441, 5], [275, 441, 10], [340, 199.5, 10],
		[355, 199.5, 20], [400, 47.25, 20], [420, 0, 20]
	]:
		_check(is_equal_approx(1050 * RULES.fraction(frame[0], true), frame[1])
			and RULES.damage(frame[0], true) == frame[2], "Wafra storm at %ds" % frame[0])
	var world = load("res://main.tscn").instantiate()
	world.game_options = {"map": "wafra", "mode": "royale", "seed": 965, "autostart": true}
	root.add_child(world)
	await process_frame
	var g = world.game
	_check(g.round_time == 420 and g.deployment_time() == 20 and g.storm.frontier, "frontier rules")
	var starts := {}
	var drivers := {}
	for c in g.combatants:
		starts[c.car.global_position] = true
		drivers[c.display_name] = true
	_check(starts.size() == 16 and drivers.size() == 16, "distinct drivers and starts")
	g.countdown_left = 0.001
	await process_frame
	await process_frame
	_check(g.player.ceasefire and g.ceasefire_left() > 19, "full-sized opening")
	world.queue_free()
	await process_frame


func _run() -> void:
	MatchRng.reseed(965)
	var safe := true
	for arena in MapRegistry.maps_for_mode("royale"):
		var starts := GRID.spread(arena.spawn_points(), 12)
		for p in starts:
			var xf := GRID.facing(p, starts, MatchRng.sign_coin())
			for other in starts:
				var delta := (other - p) * Vector3(1, 0, 1)
				if delta.length() < GRID.SIGHT and -xf.basis.z.dot(delta.normalized()) > GRID.CONE:
					safe = false
	_check(safe, "no rival down a sampled starting firing lane on any arena")
	var world = load("res://main.tscn").instantiate()
	world.game_options = {"map": "junkyard", "mode": "deathmatch", "seed": 965,
		"bots": 1, "autostart": true, "hitstop": false}
	root.add_child(world)
	await process_frame
	var g = world.game
	var c = g.player
	var sp := SpecialWeapons.of(c)
	_check(c.ceasefire and not c.car.input_enabled and g.round_time == 300, "cold grid")
	g.countdown_left = 0.001
	await process_frame
	await process_frame
	_check(c.ceasefire and c.car.input_enabled and g.ceasefire_left() > 11.8, "drive before unlock")
	c.car.heat = 80
	sp.give("freeze")
	c._fire_mg()
	c.take_hit({"weapon": "MG", "amount": 20.0})
	sp.apply_freeze(2.0)
	_check(c.health == c.max_health and sp.frozen == 0, "deployment blocks damage and stuns")
	_check(not c.fire_rocket() and not sp.fire() and sp.count("freeze") == 2
		and get_nodes_in_group("round_ordnance").is_empty(), "no shots or ammo consumption")
	var pad: Dictionary = g.pickups.slots.filter(func(slot): return slot.kind == "heat").front()
	c.car.heat = 0
	g.pickups.apply_pickup(pad, c.car)
	_check(pad.ready and c.car.heat == 0, "locked supplies stay armed")
	var origin: Vector3 = c.car.global_position
	c.car.use_override = true
	c.car.override_in = {"throttle": 1.0}
	for i in 58:
		await physics_frame
	_check(c.car.global_position.distance_to(origin) > 1.0, "can reposition under truce")
	g.flow.tick(12.0)
	await process_frame
	await process_frame
	g.pickups.apply_pickup(pad, c.car)
	_check(not pad.ready and c.car.heat > 0 and not c.ceasefire, "local clock releases supplies")
	_check(c.fire_rocket(), "loaded rocket fires after deployment")
	var enemy = g.bots[0].car
	enemy.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 2, 0))
	var space: PhysicsDirectSpaceState3D = world.get_world_3d().direct_space_state
	_check(GRID.in_sights(Vector3(0, 2, -6), enemy, space)
		and not GRID.in_sights(Vector3(0, 2, 6), enemy, space), "distinguish front from rear")
	var spawn: Transform3D = g._spawn_for(c)
	_check(not GRID.in_sights(spawn.origin, enemy, space), "respawn avoids a live sight line")
	sp.apply_freeze(2.0)
	g.start_round()
	await process_frame
	_check(c.ceasefire and sp.frozen == 0 and not sp.has_any()
		and get_nodes_in_group("round_ordnance").is_empty(), "restart clears status, inventory and shots")
	world.queue_free()
	await process_frame
	await _frontier()
	print("DEPLOYMENT_DONE fails=", failures)
	quit(failures)

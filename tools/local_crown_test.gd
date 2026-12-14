extends SceneTree
## godot --headless --fixed-fps 60 -s tools/local_crown_test.gd
## Exercise local authority in real match scenes. No controller or service
## required. The final game drives the complete phase clock at reduced duration.
const DUOS := preload("res://scripts/game/duos.gd")
const ROYALE := preload("res://scripts/game/storm_rules.gd")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_failures += 1


func _run() -> void:
	for area in ["wafra", "jal"]:
		for mode in ["royale", "duos"]:
			var world = load("res://main.tscn").instantiate()
			world.game_options = {
				"mode": mode, "map": area, "seats": "coop" if mode == "duos" else "duel",
				"garage_ids": ["hero", "police"], "seed": 965, "autostart": true
			}
			root.add_child(world)
			var g = world.game
			if not g or not g.get("seats") or g.seats.size() != 2 or g.mode_id() != mode:
				_check(false, "two offline seats at " + area + "/" + mode)
				quit(1)
				return
			_verify_grid(g, area + "/" + mode)
			await physics_frame
			g._begin_fight()
			_check(g.ceasefire_left() == 20.0 and g.seats.all(func(s):
				return s.read_player_input and s.car.input_enabled and s.ceasefire), "both roll out protected")
			g.flow.tick(20.1)
			g._update_deployment()
			_verify_salvage(g)
			if mode == "duos":
				await _verify_duos(g)
			else:
				_verify_crown(g)
			await process_frame
			await process_frame
			_check(g.state == GameMode.ENDED and world.has_node("Intermission/ResultsScreen"), "shared podium")
			var receipt: Dictionary = world.get_node("Intermission").receipt
			_check(receipt.place == (1 if mode == "duos" else 32)
				and (mode != "duos" or receipt.gain >= 170),
				"pair shares win, placement and both knockout credits only in Duos")
			# Production rematches reload the world. The autopilot fixture
			# also exercises restarting in place (e.g. restarting from pause).
			g.options.player_autopilot = true
			g.options.countdown = 0.0
			g.start_round()
			_check(g.state == GameMode.PLAYING and g.storm.survivors().size() == 32
				and g.combatants.all(func(c): return g.score_for(c) == 0 and not c.respawn_enabled)
				and g.kill_log.is_empty() and g.salvage.drops.is_empty()
				and g.cameras[1].target == g.seats[1].car and not g.storm.watching_guest,
				"restart clears both spectate views, loot and elimination history")
			if mode == "duos" and area == "jal":
				await _grounded_rescue(g)
				await _timed_game(g)
			world.queue_free()
			await process_frame
			await process_frame
	print("LOCAL_CROWN_DONE fails=", _failures)
	quit(_failures)


func _verify_grid(g, title: String) -> void:
	var locations := {}
	var names := {}
	var teams := {}
	var roads := true
	for c in g.combatants:
		locations[c.car.global_position] = true
		names[c.display_name] = true
		teams[c.team] = true
		if c.is_player:
			continue
		var driver = c.car.get_node("Brain")
		if driver.storm != g.storm or not SpecialWeapons.of(c).signature:
			roads = false
		if g.rescues and (not driver.wing or not Combatant.allied(c, driver.wing)
				or c.car.global_position.distance_to(driver.wing.car.global_position) > 35.0):
			roads = false
	_check(g.bots.size() == 30 and names.size() == 32 and locations.size() == 32
		and g.round_time == ROYALE.FRONTIER_DURATION and roads
		and not MatchAuthority.current().is_networked(), title + " full local field and 32 distinct starts")
	_check(teams.size() == (16 if g.rescues else 1) and g.cameras.size() == 2
		and g.cameras[0].get_viewport() != g.cameras[1].get_viewport()
		and g.cameras[0].get_world_3d() == g.cameras[1].get_world_3d()
		and g.seats[0].car.input_source.seat == 0 and g.seats[1].car.input_source.seat == 1,
		"separate controls and cameras, shared physics")


func _verify_salvage(g) -> void:
	var guest = g.seats[1]
	g.salvage.add_drop(guest.car.global_position, 2, 999)
	g.salvage.apply_collection(999, guest)
	_check(g.salvage.guest_bay.salvage() == 2 and g.salvage.bay.salvage() == 0,
		"P2 keeps their own loot")
	g.salvage.guest_bay.buy("armor")
	_check(guest.upgrades.armor == 1 and guest.salvage == 0 and g.player.upgrades.armor == 0,
		"P2 buys for their own car")


func _kill(victim, attacker, weapon := "MG") -> void:
	victim.take_hit({"attacker": attacker, "amount": 300, "weapon": weapon})


func _verify_crown(g) -> void:
	var a = g.player
	var b = g.seats[1]
	_kill(a, b)
	_check(not a.alive and b.kills == 1 and g.score_for(a) == 32, "P2 can eliminate P1")
	_kill(b, g.bots[0])
	g.storm.switch_view(1, 0)
	g.storm.switch_view(-1, 1)
	_check(g.state == GameMode.PLAYING and g.storm.watching != g.storm.watching_guest
		and g.cameras[0].target == g.storm.watching.car
		and g.cameras[1].target == g.storm.watching_guest.car, "both seats can watch separate living bots")
	for i in range(1, g.bots.size()):
		_kill(g.bots[i], g.bots[0])
	_check(g.winner == g.bots[0] and g.kill_log.size() == 31
		and g.standings().map(g.score_for) == range(1,33), "single Crown winner and no respawns")


func _verify_duos(g) -> void:
	var a = g.player
	var b = g.seats[1]
	var enemy = g.bots[0]
	_kill(b, a)
	_check(b.alive and b.health == b.max_health, "allied damage rejected")
	var inventory := SpecialWeapons.of(b)
	inventory.give("homing", 1)
	var layer: int = b.car.collision_layer
	_kill(b, enemy)
	g.storm.switch_view(1, 1)
	_check(b.has_meta(DUOS.DOWN) and not b.alive and b.deaths == 0 and enemy.kills == 0
		and g.kill_log.is_empty() and g.storm.watching_guest == a and b.car.collision_layer == 0,
		"stranded P2 can only watch P1, no early KO")
	var site: Vector3 = b.car.global_position
	a.car.global_position = site + Vector3.RIGHT * 6
	g.rescues.advance(2.5)
	_check(g.rescues.pending[b.net_id].held == 2.5, "uninterrupted hold starts")
	a.car.global_position = site + Vector3.RIGHT * 12
	g.rescues.advance(1.0)
	a.car.global_position = site + Vector3.RIGHT * 6
	g.rescues.advance(2.5)
	_check(not b.alive, "breaking range resets progress")
	g.rescues.advance(0.51)
	_check(b.alive and b.read_player_input and b.car.input_enabled and b.car.collision_layer == layer
		and b.health == b.max_health * 0.4 and b.shield > 0.0 and inventory.count("homing") == 1
		and b.car.global_position == site, "field repair restores controls and retains inventory")
	_kill(enemy, a)
	var guard = g.bots[1].car.get_node("Brain")
	g.bots[1].car.global_position = enemy.car.global_position + Vector3.RIGHT * 6
	guard._physics_process(1.0 / 60.0)
	g.rescues.advance(3.01)
	_check(guard.state == "rescue" and enemy.alive and enemy.shield > 0.0,
		"bot partner stops to rescue under the same rules")
	enemy.shield = 0.0
	_kill(enemy, a)
	_kill(g.bots[1], b)
	_check(g.score_for(enemy) == 16 and g.score_for(g.bots[1]) == 16
		and a.kills == 1 and b.kills == 1 and g.kill_log.size() == 2, "wipe settles both original attackers once")
	await process_frame
	await process_frame
	_check(g.cameras[1].target == b.car and not g.cameras[1].watching and not g.storm.watching_guest,
		"revive restores P2 chase camera without a spectator lock")
	_kill(a, g.bots[2])
	g.rescues.advance(20.1)
	_check(not a.has_meta(DUOS.DOWN) and a.deaths == 1 and g.bots[2].kills == 1
		and g.score_for(a) == 0, "rescue expires, surviving partner still represents the pair")
	for c in g.bots:
		if c.alive:
			_kill(c, null, "STORM")
	_check(g.winner == b and g.score_for(a) == 1 and g.score_for(b) == 1 and g.kill_log.size() == 31,
		"surviving P2 wins for both, no storm revives")


# Advancing the rescue clock alone misses accumulated suspension forces.
# Park on the centre road and actually simulate the whole three-second stop.
func _grounded_rescue(g) -> void:
	g.flow.tick(21.0)
	g._update_deployment()
	for i in 2:
		var car: CarController = g.seats[i].car
		car.global_transform = Transform3D(Basis.IDENTITY, Vector3(-2 + 4*i, 0.9, 5*i))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
	for tick in 60:
		await physics_frame
	var b: Combatant = g.seats[1]
	b.shield = 0.0
	_kill(b, g.bots[0])
	_check(not b.alive and not b.car.is_physics_processing(), "suspension stops while stranded")
	var height := b.car.global_position.y
	var launch := 0.0
	for tick in 215:
		await physics_frame
		launch = maxf(launch, b.car.global_position.y - height)
	_check(b.alive and b.car.is_physics_processing() and b.car.grounded_wheels == 4
		and launch < 0.1 and g.cameras[1].target == b.car, "real-time revive returns on four tyres")


func _timed_game(g) -> void:
	g.round_time = 3.0
	g.start_round()
	for c in g.combatants:
		c.car.freeze = true
	for tick in 200:
		if g.state == GameMode.ENDED:
			break
		await physics_frame
	_check(g.state == GameMode.ENDED and g._last_tick == 3 and g.winner.alive
		and g.score_for(DUOS.partner(g, g.winner)) == 1, "accelerated full clock settles duo standings")

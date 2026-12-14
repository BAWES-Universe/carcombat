extends SceneTree
## Fixed vectors shared with the server plus a real drive-over and map symbol.
const RULES := preload("res://scripts/game/storm_rules.gd")
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	print("PASS " if ok else "FAIL ", note)
	if not ok:
		failed += 1


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			var port := int(arg.trim_prefix("--port="))
			if port <= 0 or port > 65535:
				quit(2)
				return
			await _race(port)
			print("SUPPLY_RACE_DONE fails=", failed)
			quit(failed)
			return
	var arena := MapRegistry.get_def("jal")
	_check(RULES.supplies(arena, 965) == ["relay_121", "heat_114", "relay_118", "heat_080"], "Jal server pad order")
	_check(RULES.supplies(MapRegistry.get_def("wafra"), 965) == ["relay_119", "heat_096", "relay_120", "heat_053"], "Wafra server pad order")
	_check(RULES.supplies(MapRegistry.get_def("safat"), 965).is_empty(), "no sprint rewards")
	var nested := true
	for wind in 16:
		var prior := Vector2.ZERO
		var radius := 1400.0
		for t in range(1, 421):
			var r := 1400.0 * RULES.fraction(t, true)
			var focus := RULES.eye(wind, 1400, r, "jal")
			nested = nested and prior.distance_to(focus) + r < radius + 0.01
			prior = focus
			radius = r
		nested = nested and absf(prior.length() - 832) < 0.01
	_check(nested, "sixteen nested tracks end at the beltway")
	var world = load("res://main.tscn").instantiate()
	world.game_options = {"map":"jal", "mode":"royale", "seed":965, "autostart":true, "bots":2}
	root.add_child(world)
	await process_frame
	await physics_frame
	var game = world.game
	game.storm._supply_window(1.0)
	_check(game.storm.supply.is_empty(), "no opening bonus")
	game.storm.age = 28.0
	game.storm._supply_window(1.0)
	var slot: Dictionary = game.storm.supply
	_check(slot.get("id") == "relay_121", "first pad highlighted")
	if not slot.is_empty():
		var labels := preload("res://scripts/ui/supply_labels.gd")
		_check(slot.kind == "heat" and slot.icon.frame == labels.KINDS.find("special"), "charge badge on original Heat pad")
		game.player.ceasefire = false
		game.player.car.global_position = slot.position + Vector3.UP
		game.pickups._collect(slot, game.player.car)
		game.storm._supply_window(1.0)
		_check(game.player.salvage == 2 and not slot.ready and slot.ready_at >= 50, "one payout and long cooldown")
		var sp := SpecialWeapons.of(game.player)
		_check(sp.count("special") == 1, "rotating supply grants a full driver charge")
		sp.clear()
		_check(game.storm.supply.is_empty(), "spent marker disappears")
		game.pickups._collect(slot, game.player.car)
		_check(game.player.salvage == 2 and sp.count("special") == 0, "cannot claim a spent pad again")
		game.storm.age = 100.0
		game.storm._supply_window(1.0)
		_check(game.storm.supply.get("id") == "heat_114" and not slot.icon.has_meta(&"supply_run")
			and slot.icon.frame == labels.KINDS.find("heat"), "bonus rotates and restores the original Heat badge")
	world.queue_free()
	await process_frame
	print("SUPPLY_RUN_DONE fails=", failed)
	quit(failed)


## Optional smoke on a disposable localhost module. Drive staged positions,
## race two reducers and compare both full subscriptions after normal respawn.
func _race(port: int) -> void:
	var clients: Array[NetSession] = []
	for i in 2:
		var link := NetSession.new()
		link.host = "http://127.0.0.1:%d" % port
		link.one_time_token = true
		link.arena_id = "jal"
		link.mode_id = "royale"
		link.player_name = "RUNNER%d" % i
		link.create = i == 0
		if i:
			link.requested_id = clients[0].match_id
		clients.append(link)
		root.add_child(link)
		var end := Time.get_ticks_msec() + 15000
		while link.mp_id == 0 and Time.get_ticks_msec() < end:
			await process_frame
		if not link.mp_id:
			_check(false, link.error_message)
			return
	for link in clients:
		link.set_ready(true)
	var deadline := Time.get_ticks_msec() + 15000
	while clients.any(func(c): return c.match_state != CarcombatTypes.MatchState.Live) and Time.get_ticks_msec() < deadline:
		await process_frame
	if clients.any(func(c): return c.match_state != CarcombatTypes.MatchState.Live):
		_check(false, "both drivers must go live")
		return
	var start := Time.get_ticks_msec()
	var arena := MapRegistry.get_def("jal")
	var seed_value := int(clients[0].game_match().seed)
	var id := RULES.supplies(arena, seed_value)[0]
	var pad: Dictionary = arena.pads.filter(func(s): return s.id == id).front()
	var tick := 0
	while Time.get_ticks_msec() - start < 70000:
		tick += 1
		var arrived := true
		for link in clients:
			var row = link.car_state(link.mp_id)
			var here := Vector3(row.x, row.y, row.z)
			var target: Vector3 = pad.pos + Vector3.UP
			if here.distance_to(target) > 0.25:
				arrived = false
				var p := here.move_toward(target, 5.0)
				link.client.reducers.update_car_state(link.match_id, p.x, p.y, p.z, 0, 0, 0, 1, 0, 0, 0, tick)
		if arrived and Time.get_ticks_msec() - start > 29000:
			break
		await create_timer(0.09).timeout
	var requests := clients.map(func(c): return c.client.reducers.claim_pickup(c.match_id, id))
	for call_result in requests:
		await call_result.wait_for_response(4.0)
	_check(requests.filter(func(r): return r.is_ok()).size() == 1, "one winner at " + id)
	await create_timer(10.5).timeout
	for link in clients:
		var balance := clients.map(func(c): return link.player(c.mp_id).salvage)
		balance.sort()
		_check(balance == [0, 2], link.player_name + " sees exactly two salvage paid")
		var pads := link.client.db.pickup_pad.find_by_match_id(link.match_id)
		_check(pads.any(func(s): return s.pad_id == id and not s.ready), "no second payout at ten seconds")
	for link in clients:
		await link.leave(true)

extends SceneTree
## godot --headless --fixed-fps 60 -s tools/garage_local_test.gd
## Drive the real MatchMenu handoff. No local unlocks or save writes.
const PASS := preload("res://scripts/game/driver_pass.gd")
const STOCK := preload("res://config/car_tuning.tres")

var failures := 0


func _initialize() -> void:
	PASS.save_path = "user://test-garage-%d.cfg" % OS.get_process_id()
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("Garage launch failed: " + label)
		failures += 1
	else:
		print("PASS ", label)


func _settle() -> void:
	for i in 4:
		await process_frame


func _launch(opts: Dictionary, ids: Array, finishes: Array) -> void:
	opts.merge({"variant": ids[0], "garage_ids": ids, "garage_finishes": finishes, "autostart": true,
		"career": false, "seed": 965}, true)
	MatchMenu.launch(self, opts)
	await _settle()


func _selection(car: CarController, id: String, paint: String, stock := true) -> bool:
	var model: CarVisual = car.get_node("Visual")
	var scale := 1.0 if stock else CarRoster.speed_mult(id)
	return model.variant == id and car.get_meta("visual_variant", "") == id and model.night == (paint == "NIGHT") \
		and model.pearl == (paint == "PEARL") and is_equal_approx(car.max_speed, STOCK.max_speed * scale)


func _run() -> void:
	# A third car, deliberately, for P2 on the same team.
	for kind in ["solo", "coop", "duel"]:
		var split: bool = kind != "solo"
		await _launch({"mode": "heatball", "seats": kind}, ["raider", "police"] if split else ["raider"],
			["PEARL", "NIGHT"] if split else ["PEARL"])
		var game: HeatballMode = current_scene.game
		_check(_selection(game.cars[0], "raider", "PEARL") and game.cars[0].get_node_or_null("Combat") == null,
			kind + " Heatball keeps stock speed, chosen finish and no weapons")
		if split:
			var slot := 2 if kind == "coop" else 1
			var mate := game.cars[slot]
			_check(game.seats[1] == slot and game.cameras[1].target == mate and mate.input_source.seat == 1
				and _selection(mate, "police", "NIGHT") and game.finish_ids[slot] == "police",
				kind + " P2 controls, camera, finish and scoreboard follow the seat")
			game._begin_fight()
			game.score = [2, 1]
			game._end_round()
			await _settle()
			game.start_round()
			_check(_selection(mate, "police", "NIGHT"), kind + " Heatball rematch")
	for kind in ["duel", "ffa", "coop", "rivals"]:
		var options := {"mode": "clash", "map": "junkyard", "bots": 2 if kind == "ffa" else 0}
		if kind == "coop":
			options.coop = true
		elif kind == "rivals":
			options.rivals = ["scrap", "scrap"]
		await _launch(options, ["scrap", "scrap"], ["NIGHT", "PEARL"])
		var game = current_scene.game
		for i in 2:
			var person: Combatant = game.seats[i]
			var model: CarVisual = person.car.get_node("Visual")
			var sig := SpecialWeapons.of(person).signature
			var charged: bool = kind in ["coop", "rivals"]
			_check(_selection(person.car, "scrap", ["NIGHT", "PEARL"][i]) and person.max_health == 100
				and model._material_for("Rim").albedo_color == person.color and person.car.input_source.seat == i
				and ((sig and sig.variant == "scrap") if charged else sig == null),
				"%s P%d independent mirror paints, team markers and original rules" % [kind, i + 1])
		if kind == "coop":
			_check(game.bots.all(func(bot): return bot.car.get_meta("visual_variant") != "scrap"), "AI fills from remaining cast")
			game._replay("canyon")
			await _settle()
			_check(_selection(current_scene.game.seats[1].car, "scrap", "PEARL"), "P2 keeps finish across arena changes")

	await _launch({"mode": "rush", "map": "shuwaikh"}, ["desert"], ["NIGHT"])
	var sprint = current_scene.game
	_check(_selection(sprint.player_car, "desert", "NIGHT"), "Rush keeps timed runs stock")
	_check(sprint.cam.is_position_in_frustum(sprint.player_car.global_position), "Rush frames the selected driver at the grid")
	sprint._begin_fight()
	sprint.flow.go(GameMode.ENDED)
	sprint.advance()
	await _settle()
	_check(current_scene.game.map.id != "shuwaikh" and _selection(current_scene.car, "desert", "NIGHT"), "Rush leg transition")

	PASS.book().set_value("driver_police", "wins", 1)
	PASS.book().set_value("driver_police", "wrap", true)
	await _launch(preload("res://scripts/game/night_shift.gd").duel("police"), ["police"], ["FACTORY"])
	current_scene.game.start_round()
	_check(_selection(current_scene.car, "police", "FACTORY", false), "Night Duel rematch honors paint over legacy save")

	await _launch(PASS.stage(0), ["scrap"], ["PEARL"])
	var tour = current_scene.game
	_check(_selection(tour.player_car, "scrap", "PEARL", false) and is_equal_approx(tour.player.max_health, 120.0)
		and SpecialWeapons.of(tour.player).signature.variant == "scrap", "solo armor, speed and signature")
	tour._begin_fight()
	tour._end_round()
	tour.start_round()
	await _settle()
	_check(current_scene.game.options.tour == 1 and _selection(current_scene.car, "scrap", "PEARL", false),
		"Final Call carries the selected finish")
	current_scene.queue_free()
	await _settle()
	print("GARAGE_LOCAL_DONE failures=", failures)
	quit(failures)

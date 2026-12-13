extends SceneTree
## Exercises real menu inputs, a staged fight with actual KO events, and the
## profile on disk. Optional -- --night-photos with a renderer saves JPGs.
const PASS := preload("res://scripts/game/driver_pass.gd")
const NIGHT := preload("res://scripts/game/night_shift.gd")
var failed := 0
var photos := false


func _initialize() -> void:
	PASS.save_path = "user://night-test-%d.cfg" % OS.get_process_id()
	photos = "--night-photos" in OS.get_cmdline_user_args()
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ", label)


func frames(n := 3) -> void:
	for i in n:
		await process_frame


func shot(label: String) -> void:
	if photos:
		await RenderingServer.frame_post_draw
		var path := "user://night-%s.jpg" % label
		check(root.get_texture().get_image().save_jpg(path, 0.92) == OK, path)


func press(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = true
	root.push_input(e)
	e.pressed = false
	root.push_input(e)


func live(game) -> void:
	game._begin_fight()
	game.flow.tick(13.0)
	game._update_deployment()
	for c in game.combatants:
		c.shield = 0.0


func _run() -> void:
	# Simulate an existing player with rank progress but no story section.
	PASS.book().set_value("career", "xp", 310)
	PASS.book().save(PASS.save_path)
	change_scene_to_file("res://main.tscn")
	await frames()
	await shot("title")
	press(KEY_N)
	await frames()
	var title = current_scene.get_node("TitleScreen")
	var desk = title._panel
	check(desk and desk.index == 0 and not PASS.has_wrap("hero"), "legacy save opens the first sleeve")
	if not desk:
		quit(1)
		return
	await shot("ghalia")
	press(KEY_TAB)
	await frames()
	check(desk.lineup and title._select == null, "open the cast from album")
	await shot("lineup")
	for i in CarRoster.ORDER.size():
		var id: String = CarRoster.ORDER[i]
		var art = desk.FACES.print_for(id)
		var crop: Rect2 = desk.FACES.CROPS[id]
		check(art.get_width() >= 600 and art.get_width() == art.get_height()
			and Rect2(0, 0, 1, 1).encloses(crop) and desk.index == i, "full print and badge crop " + id)
		press(KEY_RIGHT)
		await frames(1)
	press(KEY_ENTER)
	await frames()
	check(not desk.lineup and desk.index == 0 and title._select == null, "lineup confirmation returns to story without launching")

	press(KEY_F)
	await frames()
	check(title._select is CarSelect and not desk.visible, "Driver Duel shortcut opens shared Garage")
	if not title._select:
		quit(1)
		return
	check(title._select.variant(0) == "hero" and title._select.variant(1) == "toxic", "album suggests story rivals")
	await shot("couch")
	press(KEY_ESCAPE)
	await frames()
	check(title._select == null and desk.visible and desk.index == 0, "back to the same sleeve")
	for i in CarRoster.ORDER.size():
		var id: String = CarRoster.ORDER[i]
		check(desk.index == i and desk.art.get_width() == 1280 and NIGHT.duel(id).variant == id, "art & controls " + id)
		press(KEY_RIGHT)
		await frames(1)
	press(KEY_LEFT)
	press(KEY_LEFT)
	await frames()
	check(desk.index == 4, "wrap-around driver navigation")
	await shot("album")
	# Browse a different story in the Garage before locking in Bader. All
	# rules, weather, opponents and gifts follow the final choice.
	press(KEY_LEFT)
	press(KEY_ENTER)
	await frames()
	check(title._select is CarSelect and title._select.variant() == "desert", "Night Duel enters Garage on Hessa")
	press(KEY_RIGHT)
	press(KEY_ENTER)
	await frames(4)
	var game = current_scene.game
	check(game.options.get("night_duel", false) and game.map.id == "corniche", "album launches Corniche")
	if not game.options.get("night_duel", false):
		quit(1)
		return
	game.options.hitstop = false
	var rival = game.bots[0]
	var player = game.player
	check(player.display_name == "BADER" and rival.display_name == "HESSA", "named rivals")
	check(SpecialWeapons.of(rival).signature.variant == "desert", "rival equipped")
	check(SpecialWeapons.of(player).count("freeze") == 1 and player.ceasefire, "one gift, existing deployment lock")
	await shot("duel")
	game._begin_fight()
	await frames()
	await shot("radio")
	game.flow.tick(5.1)
	await frames()
	await shot("tips")
	game.flow.tick(8.0)
	game._update_deployment()
	check(not player.ceasefire, "deployment ends")
	rival.shield = 0
	game.time_left = 64.5
	rival.take_hit({"amount": 800, "attacker": player, "weapon": "MG"})
	check(game.damage_score(player) == roundi(rival.max_health), "exclude overkill damage")
	rival.respawn()
	check(game.reply_time > 0 and SpecialWeapons.of(rival).count(game.job.gift) == 1, "reply and new loadout")
	await frames()
	rival.shield = 0
	rival.take_hit({"amount": 800, "attacker": player, "weapon": "ROCKET"})
	await frames()
	var ledger = current_scene.get_node("Intermission")
	var receipt: Dictionary = ledger.finish()
	check(game.winner == player and player.kills == 2, "two knockouts settle the bout")
	check(receipt.get("clean", false) and receipt.get("personal_best", false), "clean win & time")
	check(receipt.get("wrap", false) and game.reading_chapter and PASS.value("xp") > 310, "driver award & old XP")
	check(ledger.finish() == receipt and PASS.record("police","wins") == 1, "one receipt")
	await shot("win")
	press(KEY_ENTER)
	await frames()
	check(game.state == GameMode.ENDED and not game.reading_chapter, "continue consumes input")
	if photos:
		game.hud._results._clock = 1.6
		await frames(1)
	await shot("podium")
	game.start_round()
	await frames()
	live(game)
	check(player.car.get_node("Visual").night, "new paint visible on immediate rematch")
	check(game.damage_score(player) == 0 and not player.ceasefire, "rematch resets score and opens weapons")
	game._end_round()
	await frames()
	check(game.winner == null and not game.reading_chapter and PASS.record("police","wins") == 1, "draw gives no victory")
	game.start_round()
	await frames()
	live(game)
	player.take_hit({"amount": 17, "attacker": rival, "weapon": "MG"})
	rival.take_hit({"amount": 15, "attacker": player, "weapon": "MG"})
	game.time_left = 0.001
	await frames()
	check(game.state == GameMode.ENDED and game.winner == rival, "armor damage decides tied KOs")
	press(KEY_C)
	await frames(4)
	game = current_scene.game
	check(game.options.get("tour", -1) == 0 and game.options.variant == "police", "direct cup entry")
	check(game.player.car.get_node("Visual").night and not PASS.has_wrap("hero"), "wrap is local to this driver")
	var names := {}
	for driver in game.combatants:
		names[driver.display_name] = true
	check(names.size() == 6 and names.has("GHALIA"), "Final Call field")
	live(game)
	game.player.kills = 5
	game._end_round()
	await frames()
	PASS._record = null
	check(PASS.checkpoint("police").tour == 1 and PASS.checkpoint("police").points == 10, "resume after reload")
	check(PASS.checkpoint("scrap").tour == 0 and PASS.record("police", "clean"), "records isolated")
	change_scene_to_file("res://main.tscn")
	await frames()
	press(KEY_N)
	await frames()
	desk = current_scene.get_node("TitleScreen")._panel
	check(desk.index == 4, "remembers driver")
	await shot("resume")
	var xp := PASS.value("xp")
	press(KEY_R)
	await frames()
	check(desk.chapter == "win", "replay earned page")
	press(KEY_ESCAPE)
	await frames()
	check(desk.chapter == "" and PASS.value("xp") == xp, "replay awards nothing")
	# Ghalia has no progress. Changing the pick in the Garage must recover
	# Bader's exact checkpoint, without assigning his progress to Ghalia.
	desk.select(0)
	press(KEY_C)
	await frames()
	var cup = current_scene.get_node("TitleScreen")._select
	check(cup is CarSelect and cup.variant() == "hero", "Final Call enters Garage on selected story")
	if not cup:
		quit(1)
		return
	cup.select(CarRoster.ORDER.find("police"))
	press(KEY_ENTER)
	await frames(4)
	check(current_scene.game.options.get("tour", -1) == 1 and current_scene.game.options.points == 10
		and current_scene.game.options.variant == "police" and current_scene.game.map.id == "souq",
		"resume from title uses the chosen driver's checkpoint")
	MatchMenu.launch(self, PASS.stage(2, 20, "police"))
	await frames(4)
	game = current_scene.game
	names.clear()
	for driver in game.combatants:
		names[driver.display_name] = true
	check(names.size() == game.combatants.size(), "last flight callsigns")
	live(game)
	game._end_round()
	await frames()
	check(game.reading_chapter and PASS.record("police", "cups") == 1, "ending")
	check(PASS.checkpoint("police").tour == 0, "completed cup clears checkpoint")
	await shot("ending")
	var medal := PASS.settle(1, 1, true, {}, true, {"pearl_run": true})
	var repeat := PASS.settle(1, 1, true, {}, true, {"pearl_run": true})
	check(medal.pearl_run and not repeat.pearl_run and PASS.value("pearl_run") == 1, "one Pearl Run award per profile")
	await couch_match()
	current_scene.queue_free()
	await frames()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PASS.save_path))
	print("NIGHT_SHIFT_DONE fails=", failed)
	quit(1 if failed else 0)


func pad(button: JoyButton, device: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.pressed = true
	event.button_index = button
	return event


func couch_match() -> void:
	change_scene_to_file("res://main.tscn")
	await frames()
	press(KEY_N)
	await frames()
	var title = current_scene.get_node("TitleScreen")
	title._panel.select(0)
	press(KEY_F)
	await frames()
	var duel = title._select
	check(duel is CarSelect, "Driver Duel uses the shared Garage")
	if not duel:
		return
	duel.connect_pads([6])
	check(duel.pair == [-1, 6], "single pad belongs to P2")
	duel.handle(pad(JOY_BUTTON_DPAD_RIGHT, 7))
	check(duel.variant(0) == "hero" and duel.variant(1) == "toxic", "unknown pad ignored")
	duel.connect_pads([6, 7])
	duel.handle(pad(JOY_BUTTON_DPAD_LEFT, 6))
	check(duel.pair == [7, 6] and duel.variant(0) == "hero" and duel.variant(1) == "police",
		"P2 keeps seat and changes driver")
	duel.handle(pad(JOY_BUTTON_A, 6))
	duel.handle(pad(JOY_BUTTON_DPAD_LEFT, 6))
	check(duel.variant(1) == "police" and duel.locked[1], "locked choice protected")
	duel.connect_pads([7])
	check(not duel.locked[1], "disconnect cancels lock")
	duel.connect_pads([7, 6])
	duel.handle(pad(JOY_BUTTON_A, 7))
	check(duel.locked[0] and not duel.locked[1] and current_scene != null, "wait for second player")
	duel.handle(pad(JOY_BUTTON_A, 6))
	await frames(4)
	var game = current_scene.game
	check(game.options.get("rivals") == ["hero", "police"], "two confirmations launch with both picks")
	check(game.map.id == "junkyard" and game.options.get("devices") == [7, 6], "home arena with carried seats")
	check(game.mode_id() == "clash" and game.kill_target == 3, "rivals on the normal split rules")
	var p1 = game.seats[0]
	var p2 = game.seats[1]
	check(p1.max_health == p2.max_health and p1.car.max_speed == p2.car.max_speed, "matching chassis")
	check(SpecialWeapons.of(p1).signature.variant == "hero" and SpecialWeapons.of(p2).signature.variant == "police", "individual signatures")
	check(p2.car.get_node("Visual").night and not game.options.career, "earned paint with no story farming")

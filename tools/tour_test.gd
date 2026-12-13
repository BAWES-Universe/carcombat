extends SceneTree
## Play through all scene changes with a scratch profile. Only the finishes
## are expedited, so options, scoring, awards and rematches exercise the game.
const PASS := preload("res://scripts/game/driver_pass.gd")
var failed := 0


func _initialize() -> void:
	PASS.save_path = "user://tour-test-%d.cfg" % OS.get_process_id()
	_run.call_deferred()


func check(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	if not ok:
		failed += 1


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


func _shot(label: String) -> void:
	if "--tour-photos" not in OS.get_cmdline_user_args():
		return
	if label.begins_with("tour_end"):
		await _frames(10)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("user://" + label + ".png")
	print("Frame ", OS.get_user_data_dir(), "/", label, ".png")


func _click(p: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = p
	ev.pressed = true
	root.push_input(ev, true)
	ev.pressed = false
	root.push_input(ev, true)


func _run() -> void:
	change_scene_to_file("res://main.tscn")
	await _frames()
	var title = current_scene.get_node("TitleScreen")
	title._on_play()
	var pick: Playlist = title._playlist
	for i in pick.M.SOLO.size():
		var row := pick._rows[i]
		check(row.visible and row.get_rect().has_area() and row.accessibility_name == pick.M.TITLES[pick.M.SOLO[i]],
			"playlist pointer %d" % i)
	pick.focus_arena("junkyard")
	pick._rows[pick.M.SOLO.find("royale")].grab_focus()
	pick.customize()
	var picker = pick._picker
	check(picker.current_id() == "wafra", "flagship selected")
	_click(picker._tile(picker.index).get_center())
	check(pick._picker == null, "flagship pointer")
	pick.confirm()
	check(
		title._match_options.map == "wafra" and title._match_options.mode == "royale",
		"Dust Crown selects Wafra even from a small arena"
	)
	var frontier: Dictionary = title._match_options.duplicate()
	title._close_select()
	pick.customize()
	picker = pick._picker
	picker._move(0, 1)  # Sweeping down from Wafra enters the Sprint row.
	_click(picker.SKY.get_center())
	check(picker.weather == 1, "forecast pointer")
	_click(picker.SKY.get_center())
	_click(picker._tile(picker.index).get_center())
	check(pick._picker == null and pick.arena_id() == "safat", "Sprint pointer")
	pick.confirm()
	var match_opts: Dictionary = title._match_options
	check(
		match_opts.mode == "royale" and match_opts.map == "safat" and match_opts.weather == "rain",
		"rainy Safat battle royale"
	)
	title._close_select()
	pick._rows[pick.M.SOLO.find("tour")].grab_focus()
	pick.confirm()
	title._on_car_chosen("raider")
	await _frames()
	var total := 0
	for i in 3:
		var game = current_scene.game
		var logbook = current_scene.get_node("Intermission")
		check(game.mode_id() == PASS.CUP[i].mode and game.map.id == PASS.CUP[i].map, "stage %d map and mode" % i)
		check(game.options.points == total and game.options.variant == "raider", "carry points and driver")
		check(game.state == GameMode.COUNTDOWN and game.options.career, "tournament launch")
		await _shot("tour_brief%d" % i)
		game._begin_fight()
		game.player.kills = 3
		for rival in game.bots:
			rival.health = 20
		game._end_round()
		await _frames()
		var receipt: Dictionary = logbook.finish()
		total += PASS.points_for(receipt.place)
		check(receipt.saved and receipt.points == total and receipt.tour == i, "saved finish")
		check(logbook.finish() == receipt and PASS.value("finishes") == i + 1, "exactly one award")
		if i == 2:
			check(receipt.cup and PASS.value("cups") == 1, "lift the cup")
		await _shot("tour_end%d" % i)
		game.start_round()
		await _frames()
	PASS._record = null
	check(PASS.value("personal_best") == total and PASS.rank() >= 2, "profile round trip, PB and Pearl")
	check(PASS.value("contracts") == 3, "rotating contracts")
	check(
		current_scene.game.options.points == 0 and current_scene.game.options.tour == 0, "new tournament starts fresh"
	)
	check(not PASS.settle(5, 0, false, PASS.stage(2, 17), false).cup, "no trophy below twenty")
	await _check_chart(frontier)
	current_scene.queue_free()
	await _frames()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PASS.save_path))
	print("TOUR_DONE fails=", failed)
	quit(failed)


func _check_chart(frontier: Dictionary) -> void:
	frontier.merge({"autostart": true, "seed": 965, "career": false})
	MatchMenu.launch(self, frontier)
	await _frames()
	var game = current_scene.game
	check(game.map.id == "wafra" and game.combatants.size() == 16, "local Wafra field")
	check(game.round_time == 420 and game.deployment_time() == 20, "long storm and scout clock")
	game._begin_fight()
	var chart = game.storm.find_child("FrontierChart", true, false)
	# Headless normally skips the presentation layer. Drive its real input path.
	if DisplayServer.get_name() == "headless":
		chart = preload("res://scripts/ui/frontier_chart.gd").new(game.storm)
		current_scene.add_child(chart)
	if chart == null:
		check(false, "Wafra chart attached")
		return
	await _frames()
	check(chart._project(chart._here).is_equal_approx(chart._at), "local radar follows driver")
	var key := InputEventKey.new()
	key.physical_keycode = KEY_M
	key.pressed = true
	root.push_input(key)
	await _frames()
	check(chart.expanded and chart._project(Vector2.ZERO) == chart._at, "M opens north-up map")
	var inward: Vector2 = chart._here.direction_to(Vector2.ZERO)
	check(chart._within_radar(chart._here + inward * 190), "nearby contact")
	check(not chart._within_radar(chart._here + inward * 210), "no distant contacts")
	var menu = current_scene.get_node("MatchMenu")
	menu.open_pause()
	var back := InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_BACK
	back.pressed = true
	root.push_input(back)
	check(chart.expanded and menu.visible and paused, "menu owns input during pause")
	menu.resume()
	back.pressed = false
	root.push_input(back)
	back.pressed = true
	root.push_input(back)
	await _frames()
	check(not chart.expanded and not paused, "pad closes chart after resume")
	game.storm.radius = 30
	chart._process(0)
	check(chart._span == 60, "final eye zoom")

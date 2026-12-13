extends SceneTree

## Full scene changes (no test-only shortcuts for playlist routing). Run with
## godot --headless --fixed-fps 60 --path . -s tools/playlist_test.gd
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _key(code: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _steer(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 8
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	change_scene_to_file("res://main.tscn")
	await _frames(4)
	var title = current_scene.get_node("TitleScreen")
	title._on_join()
	_check(title._panel.visible and title._arenas.item_count >= 3, "join opens directly with arena routing available")
	title._close_panel()
	title._on_play()
	await _frames(3)
	var chooser: Playlist = title._playlist
	_check(chooser.size == root.get_visible_rect().size, "playlist covers the viewport")
	_key(KEY_P)
	_key(KEY_P, false)
	_check(chooser.split and chooser.mode == "duel", "player two changes compatible local games")
	for i in 3:
		_key(KEY_DOWN)
		_key(KEY_DOWN, false)
	_check(chooser.mode == "soccer_vs", "keyboard selects two-player versus")
	chooser.confirm([])
	await _frames(2)
	_check(chooser.visible and chooser._pad_alert > 0, "versus waits for a P2 controller")
	chooser.confirm([8])
	await _frames(2)
	_check(title._select != null and title._select.split, "versus uses the two-seat Garage")
	title._select.connect_pads([8])
	title._select.confirm(0)
	_check(title._select.locked == [true, false], "versus waits for player two")
	title._select.confirm(1)
	await _frames(5)
	var g: HeatballMode = current_scene.game
	_check(g.seats == [0, 1] and not current_scene.has_node("TitleScreen"), "versus in a fresh scene")
	_check(
		(
			g.cameras.size() == 2
			and g.cameras[0].get_viewport() != g.cameras[1].get_viewport()
			and g.cameras[0].get_world_3d() == g.cameras[1].get_world_3d()
		),
		"two cameras, one simulation"
	)
	_check(g.state == GameMode.COUNTDOWN and g.ball.freeze and not g.cars[0].input_enabled, "kickoff locked")
	_check(g.pickups.slots.size() == 6 and g.cars[0].get_node_or_null("Combat") == null, "boost only, no combat")
	for id in g.seats:
		g.cars[id].input_source._pair = SeatInput.allocate([8], [])
	_key(KEY_W)
	_steer(-1)
	_key(KEY_E)
	await _frames(3)
	var one := g.cars[0].input_source.drive(g.cars[0])
	var two := g.cars[1].input_source.drive(g.cars[1])
	_check(one.throttle == 1 and one.steer == 0 and two.throttle == 0 and two.steer == 1, "independent seats")
	_check(not g.cameras[0].target_cam and g.cameras[1].target_cam, "independent camera toggles")
	_key(KEY_W, false)
	_steer(0)
	_key(KEY_E, false)
	g.countdown_left = 0.01
	await _frames(4)
	_check(g.state == GameMode.PLAYING and not g.ball.freeze, "kickoff releases the ball")
	var goal: Dictionary = g.goals[1]
	_check(not HeatballMode.crossed(Vector3(0, 3, -60), goal), "partial crossing rejected")
	_check(not HeatballMode.crossed(Vector3(14, 3, -62), goal), "outside post rejected")
	_check(not HeatballMode.crossed(Vector3(0, 11, -62), goal), "above crossbar rejected")
	g._on_touch(g.cars[2], 18.0)
	g._on_touch(g.cars[0], 22.0)
	g.ball.last_touch = g.cars[0]
	g.ball.position = Vector3(0, 3, -58)
	g.ball.linear_velocity = Vector3(0, 0, -50)
	await _frames(15)
	_check(g.score == [1, 0] and g.celebration > 0 and g.ball.freeze, "fast shot awards one goal")
	_check(g.stats[2].assists == 1 and g.stats[0].goals == 1, "team pass credited")
	var clock := g.time_left
	await _frames(8)
	_check(g.score == [1, 0] and clock == g.time_left, "scoring latched, game clock held")
	g.celebration = 0.01
	await _frames(3)
	_check(g.state == GameMode.COUNTDOWN and g.ball.position.is_equal_approx(g.map.zone("ball").pos), "centre restart")
	g.options.countdown = 0
	g.start_round()
	g.time_left = 0.01
	await _frames(3)
	_check(g.overtime and g.state == GameMode.COUNTDOWN, "draw goes to golden goal")
	g.countdown_left = 0.01
	await _frames(3)
	g.ball.position = Vector3(0, 3, 62)
	await _frames(4)
	g.celebration = 0.01
	await _frames(4)
	_check(g.state == GameMode.ENDED and g.winner == 1 and g.score == [0, 1], "golden goal ends round")
	g.start_round()
	_check(g.series == [0, 1] and g.stats[0].goals == 0, "rematch keeps series, resets stats")
	_check(g.score == [0, 0] and g.winner == null and not g.overtime, "rematch resets score")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE, false)
	await _frames(2)
	_check(paused and current_scene.get_node("MatchMenu").visible, "offline pause")
	current_scene.get_node("MatchMenu").leave()
	await _frames(6)
	title = current_scene.get_node("TitleScreen")
	title._on_play()
	title._playlist.customize()
	title._playlist._picker.select_arena("canyon")
	title._playlist._picker.confirm()
	title._playlist.confirm()
	await _frames(3)
	title._select.select(CarRoster.ORDER.find("scrap"))
	_key(KEY_ENTER)
	_key(KEY_ENTER, false)
	await _frames(6)
	var dm = current_scene.game
	_check(
		dm.map.id == "canyon" and dm.state == GameMode.COUNTDOWN and dm.player.max_health == 120.0,
		"playlists → Rust Canyon → Scrapjaw persists through map load"
	)
	var p = dm.player
	var field = dm.salvage
	dm.countdown_left = 0.01
	await _frames(3)
	dm.flow.tick(12.0)
	await _frames(2)
	var bot = dm.bots[0]
	bot.shield = 0.0
	bot.take_hit({"attacker": p, "amount": 150.0})
	_check(field.drops.size() == 1, "wreck drops salvage")
	var id: int = field.drops.keys()[0]
	p.car.global_position = field.drops[id].pos
	await _frames(4)
	_check(p.salvage == 2 and field.drops.is_empty(), "drive-over collects once")
	SpecialWeapons.of(p).give("power")
	_key(KEY_2)
	_key(KEY_2, false)
	await _frames(2)
	_check(p.salvage == 2 and p.car.input_source.loadout.selected == "power", "weapon hotkeys do not spend salvage")
	_key(KEY_1)
	_key(KEY_1, false)
	_check(p.car.input_source.loadout.selected == "rocket", "slot 1 always returns to the Heat rocket")
	_key(KEY_G)
	_key(KEY_G, false)
	await _frames(2)
	_check(p.salvage == 0 and is_equal_approx(p.car.speed_scale, 1.05), "spend on speed")
	field.apply_purchase(p, "speed")
	_check(p.upgrades.speed == 1, "insufficient funds")
	field.set_balance(p, 14)
	for i in 4:
		field.apply_purchase(p, "armor")
	_check(p.salvage == 2 and p.upgrades.armor == 3, "tier prices 2/4/6 and max level")
	p.shield = 0.0
	var before: float = p.health
	p.take_hit({"amount": 10.0})
	_check(is_equal_approx(before - p.health, 7.6), "three armor tiers")
	field.apply_purchase(p, "firepower")
	var other = dm.bots[1]
	other.shield = 0
	before = other.health
	other.take_hit({"attacker": p, "amount": 10.0, "weapon": "MG"})
	_check(is_equal_approx(before - other.health, 10.6), "firepower tier")
	dm.start_round()
	_check(
		field.drops.is_empty() and p.salvage == 0 and p.upgrades.armor == 0 and p.car.speed_scale == 1,
		"rematch clears drops and levels"
	)
	MatchMenu.launch(
		self, {"mode": "heatball", "seats": "coop", "player_autopilot": true, "seed": 42, "countdown": 0.5}
	)
	await _frames(6)
	g = current_scene.game
	_check(g.seats == [0, 2], "co-op shares a team")
	await _frames(360)
	_check(g.touches >= 1 and g.ball.position.length() > 3, "AI can kick a physical ball")
	unload_current_scene()
	await _frames(3)
	print("PLAYLIST_DONE fails=", failures)
	quit(failures)

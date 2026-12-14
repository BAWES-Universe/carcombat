extends SceneTree
## godot --headless --fixed-fps 60 -s tools/demo_sampler_test.gd -- --map=jal
## Inject only the export predicate and an isolated profile. No Steam client.
const DEMO := preload("res://scripts/ui/demo_sampler.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, hint: String) -> void:
	print("PASS " if ok else "FAIL ", hint)
	if not ok:
		failed += 1


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _tap(code: int, device := 8) -> void:
	for pressed in [true, false]:
		var ev: InputEvent
		if code < KEY_SPACE:
			ev = InputEventJoypadButton.new()
			ev.button_index = code
			ev.device = device
		else:
			ev = InputEventKey.new()
			ev.keycode = code
			ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()


func _title() -> FrontEnd:
	return current_scene.get_node_or_null("TitleScreen")


func _leave() -> void:
	var menu := current_scene.get_node("MatchMenu") as MatchMenu
	_tap(JOY_BUTTON_START)
	await _frames(2)
	_check(paused and menu.visible and not menu._buttons.has("friends"), "offline pause")
	menu._buttons.leave.grab_focus()
	_tap(JOY_BUTTON_A)
	await _frames(8)
	_check(not paused and _title() != null and _title()._sampler.visible, "return to demo")


func _run() -> void:
	DEMO.enabled = true
	PASS.save_path = "user://sampler-%d.cfg" % OS.get_process_id()
	PASS._record = ConfigFile.new()
	change_scene_to_file("res://main.tscn")
	await _frames(8)
	if not _title() or not _title()._sampler:
		_check(false, "demo opens")
		quit(1)
		return
	var title := _title()
	var cards := title._sampler
	_check(title.game.map.id == "junkyard" and root.gui_get_focus_owner() == cards.tickets[0], "first drive highlighted, ignore map override")
	_check(title._buttons.is_empty() and not title._playlist, "no social, online or playlist buttons")
	_check(not DEMO.allowed({"mode": "rush", "map": "safat"})
		and not DEMO.allowed({"mode": "royale", "map": "jal"})
		and not DEMO.allowed({"mode": "deathmatch", "map": "safat", "drills": true}),
		"exclude full-game modes and arenas")
	_tap(KEY_M)
	_tap(KEY_N)
	_tap(JOY_BUTTON_Y)
	await _frames(2)
	_check(not title._panel and not title._playlist, "no story or arena shortcut")
	var settings := cards.get_node("Settings") as Button
	settings.grab_focus()
	_tap(JOY_BUTTON_A)
	await _frames(2)
	_check(title._settings and not cards.visible, "demo settings open")
	_tap(JOY_BUTTON_B)
	await _frames(3)
	_check(not title._settings and cards.visible and root.gui_get_focus_owner() == settings, "settings back")
	cards.get_node("Store").grab_focus()
	_tap(JOY_BUTTON_A)
	await _frames(2)
	_check(root.gui_get_focus_owner() == cards.get_node("Store"), "store preview stays on demo")
	cards.tickets[0].grab_focus()
	_tap(JOY_BUTTON_X)
	await _frames(2)
	_check(title._panel and root.gui_get_focus_owner().text == "FIRST DRIVE", "controls teach available demo modes")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	_tap(JOY_BUTTON_A)
	await _frames(2)
	_check(title._select and title._select.options.first_drive, "garage opens from first drive")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	_check(root.gui_get_focus_owner() == cards.tickets[0], "back keeps tile focus")
	_tap(JOY_BUTTON_START)
	await _frames(2)
	_check(cards.split and cards.tickets[0].disabled and root.gui_get_focus_owner() == cards.tickets[2], "add guest with controller")
	_tap(JOY_BUTTON_A)
	await _frames(2)
	var bay := title._select
	if not bay:
		_check(false, "split garage")
		quit(1)
		return
	bay.connect_pads([8])
	_tap(JOY_BUTTON_B)
	await _frames(2)
	_check(not title._select, "a single Deck pad can leave the split garage")
	_tap(JOY_BUTTON_A)
	await _frames(2)
	bay = title._select
	bay.connect_pads([8, 9])
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_A, 9)
	await _frames(9)
	var game = current_scene.game
	_check(game.mode_id() == "clash" and game.coop and game.seats.size() == 2 and game.bots.size() == 2, "two controllers to Safat co-op")
	# No real pads are present. Return directly, as the split reconnect
	# interlock intentionally disallows resuming without a second input.
	current_scene.get_node("MatchMenu").leave()
	await _frames(9)
	for i in [0, 1, 2, 3]:
		title = _title()
		cards = title._sampler
		cards.tickets[i].grab_focus()
		_tap(JOY_BUTTON_A)
		await _frames(2)
		_check(title._select != null and not title._select.split, "solo garage " + str(i))
		_tap(JOY_BUTTON_A)
		await _frames(9)
		game = current_scene.game
		_check(game.options.demo and DEMO.allowed(game.options) and game.map.id == DEMO.MAPS[i], "local ticket " + str(i))
		if i == 0:
			_check(current_scene.has_node("FirstDrive"), "live First Drive")
		elif i == 1:
			_check(game.bots.size() == 15, "16-car Wafra Frontier")
		elif i == 2:
			_check(game.bots.size() == 4, "five-car Safat")
		else:
			_check(game is HeatballMode and game.seats.size() == 1, "solo Heatball")
		if i > 0:
			if game.state == GameMode.COUNTDOWN:
				game.flow.go(GameMode.PLAYING)
			game._end_round()
			_check(game.state == GameMode.ENDED, "post-match reached")
			await _frames(65)
			_tap(JOY_BUTTON_A)
			await _frames(5)
			_check(game.state != GameMode.ENDED and game.map.id == DEMO.MAPS[i], "controller rematch")
		await _leave()
	MatchMenu.launch(self, {"online": {}, "mode": "royale", "map": "wafra"})
	await _frames(8)
	_check(_title() and _title()._sampler and not current_scene.game is OnlineMode, "reject non-demo destination")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PASS.save_path))
	print("DEMO_SAMPLER_DONE fails=", failed)
	quit(failed)

extends SceneTree
## godot --headless --fixed-fps 60 -s tools/first_drive_test.gd
## Simulate input through the real title, Garage, runway, earned cast and first match.
const TRIAL := preload("res://scripts/game/first_drive.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
var failed := 0
var board: TRIAL


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, hint: String) -> void:
	print("PASS " if ok else "FAIL ", hint)
	if not ok:
		failed += 1


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _press(code: int, down: bool) -> void:
	var ev: InputEvent
	if code < 0:
		ev = InputEventMouseButton.new()
		ev.button_index = -code
	elif code < KEY_SPACE:
		ev = InputEventJoypadButton.new()
		ev.button_index = code
		ev.device = 8
	else:
		ev = InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()


func _tap(code: int) -> void:
	_press(code, true)
	_press(code, false)


func _gas(pad: bool, held: bool) -> void:
	if not pad:
		_press(KEY_W, held)
		return
	var axis := InputEventJoypadMotion.new()
	axis.device = 8
	axis.axis = JOY_AXIS_TRIGGER_RIGHT
	axis.axis_value = 1.0 if held else 0.0
	Input.parse_input_event(axis)
	Input.flush_buffered_events()


func _reach(stage: TRIAL.Drill, ticks: int) -> bool:
	for i in ticks:
		if board.stage == stage:
			break
		await physics_frame
	if board.stage == stage:
		return true
	_check(false, "expected %s, got %s" % [stage, board.stage])
	print("driver=", board._driver, " pos=", board._car.position, " speed=", board._car.speed_kmh,
		" hp=", board._rival.health, " charge=", board._rack.signature.charge)
	quit(1)
	return false


func _run() -> void:
	var deck := UserSettings.deck
	UserSettings.deck = true
	var prefs := ConfigFile.new()
	_check(UserSettings.video_quality(prefs) == "performance", "Deck boots in Performance")
	prefs.set_value("video", "quality", "cinematic")
	_check(UserSettings.video_quality(prefs) == "cinematic", "saved quality overrides Deck default")
	UserSettings.deck = deck
	PASS.save_path = "user://first-drive-%d.cfg" % OS.get_process_id()
	PASS._record = ConfigFile.new()
	change_scene_to_file("res://main.tscn")
	await _frames(8)
	var title = current_scene.get_node("TitleScreen")
	_check(title._rookie and root.gui_get_focus_owner() == title._play_button, "no extra step between a fresh install and Play")
	_tap(KEY_F)
	await _frames(3)
	if not title._select:
		_check(false, "First Drive opens Garage")
		quit(1)
		return
	_check(title._select.signatures() and title._select.options.first_drive, "Garage previews the equipped signature")
	_tap(JOY_BUTTON_B)
	await _frames(2)
	_check(not title._select and root.gui_get_focus_owner() == title._play_button, "controller Back to Play")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	await _frames(3)
	_tap(JOY_BUTTON_A)
	await _frames(8)
	UserSettings.key_overrides.clear()
	UserSettings.pad_overrides.clear()
	UserSettings.apply_controls()
	for i in CarRoster.ORDER.size():
		var id: String = CarRoster.ORDER[i]
		var pad := i % 2 == 1
		if i:
			var opts := TRIAL.options()
			opts.variant = id
			MatchMenu.launch(self, opts)
			await _frames(8)
		board = current_scene.get_node_or_null("FirstDrive")
		if not board:
			_check(false, "controller enters First Drive")
			quit(1)
			return
		_check(board._driver == id and not board._game.options.career, "offline drill with " + id)
		if not i:
			_tap(JOY_BUTTON_START)
			await _frames(3)
			_check(paused, "Pause accessible")
			_tap(JOY_BUTTON_B)
			await _frames(3)
			_check(not paused, "resume on controller")
		await _frames(25)
		_gas(pad, true)
		if not await _reach(TRIAL.Drill.BOOST, 280): return
		var boost: int = JOY_BUTTON_B if pad else KEY_SHIFT
		_press(boost, true)
		if not await _reach(TRIAL.Drill.DAMAGE, 120): return
		await _frames(16)
		_press(boost, false)
		_gas(pad, false)
		_check(board._peak > 100 and board._game.player.read_player_input, "live Heat pad and boost")
		var mg: int = JOY_BUTTON_LEFT_SHOULDER if pad else -MOUSE_BUTTON_LEFT
		_press(mg, true)
		if not await _reach(TRIAL.Drill.SPECIAL, 390): return
		await _frames(60)
		_press(mg, false)
		_check(board._rack.count("special") == 1 and board._rival.alive and board._rival.health < 60, "earned charge and stopped burst")
		_tap(JOY_BUTTON_DPAD_LEFT if pad else KEY_R)
		await _frames(3)
		_check(board._controls.loadout.selected == "special", "select " + id)
		_tap(JOY_BUTTON_RIGHT_SHOULDER if pad else -MOUSE_BUTTON_RIGHT)
		if not await _reach(TRIAL.Drill.SALUTE, 15): return
		if not await _reach(TRIAL.Drill.DONE, 400): return
		_check(board._rack.count("special") == 0 and root.gui_get_focus_owner() != null, "spent signature returns focus")
	_check(not TRIAL.invited() and PASS.value("xp") == 0 and PASS.value("finishes") == 0, "training saved without career rewards")
	_tap(JOY_BUTTON_A)
	await _frames(8)
	_check(not current_scene.has_node("FirstDrive") and current_scene.game.options.career
		and current_scene.game.bots.size() == 4 and current_scene.game.options.variant == CarRoster.ORDER[-1],
		"graduate to normal match in chosen car")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PASS.save_path))
	print("FIRST_DRIVE_DONE fails=", failed)
	quit(failed)

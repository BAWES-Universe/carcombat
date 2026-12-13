extends SceneTree
## Offline controller and keyboard path through the actual title and online UI.
const DESK := preload("res://scripts/ui/online_desk.gd")
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_failed += 1


func _tap(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	await process_frame


func _run() -> void:
	var path := NetSession.SETTINGS
	var had_file := FileAccess.file_exists(path)
	var original := FileAccess.get_file_as_bytes(path) if had_file else PackedByteArray()
	_check(
		DESK.parse_invite("  heat-kwi/000013\n") == {"database": "heat-kwi", "code": "000013"}, "custom database invite"
	)
	_check(DESK.parse_invite("000013").database == "", "direct code")
	for bad in ["https://bad.example/000007", "bad:443/000001", "/000007", "heat/1", "abc/000000", "db/001011?token"]:
		_check(DESK.parse_invite(bad).is_empty(), "reject invalid invite " + bad)
	_check(not DESK.valid_host("https://name@host.com") and not DESK.valid_host("http://host:65536"), "validate host")
	change_scene_to_file("res://main.tscn")
	for i in 4:
		await process_frame
	var title: FrontEnd = current_scene.get_node("TitleScreen")
	await _tap(JOY_BUTTON_X)
	_check(title._panel != null, "square opens control guide")
	await _tap(JOY_BUTTON_B)
	_check(title._panel == null, "circle closes control guide")
	await _tap(JOY_BUTTON_DPAD_DOWN)
	await _tap(JOY_BUTTON_A)
	var d = title._panel
	if d == null or d.get_script() != DESK:
		_check(false, "d-pad and cross open online")
		quit(_failed)
		return
	_check(d._keys[0].has_focus() and d._name.text != "", "join opens at the first digit with a driver name")
	_check(d._code_page.visible and not d._host_page.visible, "no host configuration while joining a friend")
	var launches: Array = []
	for pair in d.launch.get_connections():
		d.launch.disconnect(pair.callable)
	d.launch.connect(launches.append)
	d._edit_server()
	d._local()
	_check(d._database.text == NetSession.DEFAULT_DB, "local preset")
	d._restore()
	_check(d._server.text == DESK.RELEASE.HOST and d._database.text == DESK.RELEASE.DATABASE, "release preset")
	d._save()
	_check(d._keys[0].has_focus(), "server returns focus to the keypad")
	d.configure(0, "junkyard", false, false)
	_check(d._first.has_focus() and d._name.text != "", "ready to host without typing")
	_check(d._host_page.visible and not d._code_page.visible, "no join keypad in match settings")
	d._rule.select(2)
	await _tap(JOY_BUTTON_A)
	_check(
		launches.size() == 1 and launches[0].online.create and launches[0].online.mode == "bounty", "host chosen mode"
	)
	d.configure(2, "junkyard", false, true)
	d._go(false)
	_check(launches.size() == 1 and not d._error.is_empty(), "empty invite cannot quick-join")
	for key in "000017":
		d._press(key)
	d._press("DEL")
	d._press("3")
	_check(d._join.has_focus(), "entering six digits focuses join")
	await _tap(JOY_BUTTON_A)
	_check(
		launches.size() == 2 and launches[1].online.code == "000013" and not launches[1].online.create,
		"join exact code"
	)
	d.configure(2, "junkyard", false, false)
	d.quick_launch(true)
	_check(launches.size() == 3 and not launches[2].online.has("code"), "quick join is explicit")
	# Changing playlists must not carry the title's small combat map into a royale.
	d._rule.select(3)
	d._rule.item_selected.emit(3)
	_check(d.arenas.get_selected_metadata() == "wafra", "host defaults to Wafra")
	d._go(true)
	_check(launches.back().map == "wafra" and launches.back().online.mode == "royale", "host flagship royale")
	d.arenas.select(1)
	d.arenas.item_selected.emit(1)
	d._go(true)
	_check(d.arenas.text.contains("SPRINT") and launches.back().map == "junkyard", "deliberate Sprint")
	d._rule.select(1)
	d._rule.item_selected.emit(1)
	_check(d.arenas.get_selected_metadata() == "junkyard", "teams restore previous arena")
	d._rule.select(3)
	d._go(false, true)
	_check(launches.back().map == "wafra" and launches.back().online.filter_mode, "find full royale")
	d.configure(3, "", false, true)
	var count := launches.size()
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	for down in [true, false]:
		enter.pressed = down
		root.push_input(enter)
	await process_frame
	_check(launches.size() == count + 1 and launches.back().map == title.game.map.id,
		"Enter confirms once and ignores the hidden Wafra host preset")
	_check(launches.back().online.code == "000013" and not launches.back().online.has("filter_mode"), "invite wins")
	for capacity in [16, 32]:
		var grid := Rect2(36, 120, 1208, 528)
		var slots: Array[Rect2] = []
		var fits := true
		for i in capacity:
			var slot := OnlineLobby.grid_slot_rect(i, capacity)
			fits = fits and grid.encloses(slot) and not slots.any(func(other): return slot.intersects(other))
			slots.append(slot)
		_check(fits, "all %d roster positions visible without overlap" % capacity)
	await _tap(JOY_BUTTON_B)
	_check(title._panel == null and title._buttons[1].btn.has_focus(), "back restores focus")
	if had_file:
		var restore := FileAccess.open(path, FileAccess.WRITE)
		restore.store_buffer(original)
		restore.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("FRIENDS_MENU_DONE fails=", _failed)
	quit(_failed)

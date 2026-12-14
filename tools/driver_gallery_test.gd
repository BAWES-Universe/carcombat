extends SceneTree
## godot --headless --fixed-fps 60 -s tools/driver_gallery_test.gd
## With a renderer add --disable-render-loop before -s, then -- --capture=/tmp/gallery
const DEMO := preload("res://scripts/ui/demo_sampler.gd")
const GALLERY := preload("res://scripts/ui/driver_gallery.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
const AUDIO := preload("res://scripts/audio/audio_shutdown.gd")
var _fails := 0
var _capture := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			_capture = arg.trim_prefix("--capture=")
			DirAccess.make_dir_recursive_absolute(_capture)
	PASS.save_path = "user://gallery-%d.cfg" % OS.get_process_id()
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_fails += 1
	print(("PASS " if ok else "FAIL ") + label)


func _tap(code: int, at := Vector2.ZERO) -> void:
	for pressed in [true, false]:
		var ev: InputEvent
		if at != Vector2.ZERO:
			ev = InputEventMouseButton.new()
			ev.button_index = code
			ev.position = at
		elif code < KEY_SPACE:
			ev = InputEventJoypadButton.new()
			ev.button_index = code
			ev.device = 8
		else:
			ev = InputEventKey.new()
			ev.keycode = code
		ev.pressed = pressed
		root.push_input(ev, true)


func _stick(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 8
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = value
	root.push_input(event)


func _frames(count := 2) -> void:
	for i in count:
		await process_frame


func _photo(label: String) -> void:
	if not _capture:
		return
	await _frames(18)
	RenderingServer.force_draw(false)
	RenderingServer.force_draw(false)
	var image := root.get_texture().get_image()
	_check(image.save_jpg(_capture.path_join(label + ".jpg"), .97) == OK, "captured " + label)


func _run() -> void:
	change_scene_to_file("res://main.tscn")
	await _frames(5)
	var title: FrontEnd = current_scene.get_node("TitleScreen")
	await _photo("title")
	_tap(KEY_G)
	await _frames()
	var gallery: GALLERY = title._panel
	_check(gallery and gallery.visible and not title._ui.visible, "G opens from the title")
	if not gallery:
		quit(1)
		return
	await _photo("ghalia")
	var seen := {}
	var kits := {}
	var complete := true
	var readable := true
	for i in 32:
		var id := gallery._field[gallery.index]
		var cell := gallery._cell(i)
		var row := {"identity": NetSession.rival_identity(i)}
		complete = complete and i == gallery.index and gallery._point_at(cell.get_center()) == i
		complete = complete and gallery.FACE.print_for(id) != null
		if i >= CarRoster.ORDER.size():
			complete = complete and not GALLERY.NOTES.get(id, "").is_empty()
			complete = complete and gallery.INVITED.id(NetSession.bot_number(row)) == id
		complete = complete and gallery._kit() == NetSession.bot_driver(row)
		var bio := GALLERY.INVITED.info(id)
		var story: String = GALLERY.NOTES[id] if GALLERY.INVITED.guest(id) else bio.story
		var quote: String = bio.line if GALLERY.INVITED.guest(id) else GALLERY.TEXT.LINES[id].skill
		var font := ThemeDB.fallback_font
		readable = readable and font.get_multiline_string_size(story, HORIZONTAL_ALIGNMENT_LEFT, 602, 21).y <= 84
		readable = readable and font.get_string_size(quote, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x < 517
		readable = readable and GALLERY.STENCIL.get_string_size(bio.driver, HORIZONTAL_ALIGNMENT_LEFT, -1, 82).x < 550
		seen[id] = true
		kits[gallery._kit()] = true
		if id in ["amal", "mona", "latifa", "nawaf", "talal", "khaled", "sara", "saad", "lulwa"]:
			await _photo(id)
		_tap(KEY_RIGHT)
	_check(complete and seen.size() == 32 and kits.size() == 6 and gallery.index == 0,
		"all drivers have art, profiles, correctly mapped kits and clickable tiles")
	_check(readable, "all names, stories and callouts fit the 720p canvas")
	_tap(KEY_W)
	_tap(KEY_D)
	_check(gallery.index == 25, "WASD browses by row and column")
	_tap(KEY_A)
	_tap(KEY_S)
	_tap(JOY_BUTTON_DPAD_UP)
	_check(gallery.index == 24, "D-pad wraps to the last row")
	_stick(0.9)
	_stick(0.8)
	_check(gallery.index == 25, "one move per analog nudge")
	_stick(0)
	_stick(-0.9)
	_stick(0)
	_check(gallery.index == 24, "analog resets at neutral")
	_tap(MOUSE_BUTTON_LEFT, gallery._cell(6).get_center())
	_check(gallery.index == 6, "choose a rival with the mouse")
	UserSettings.driver_voices = false
	_tap(MOUSE_BUTTON_LEFT, GALLERY.LISTEN.get_center())
	_check(gallery._muted > 0, "muted previews still show the line")
	UserSettings.driver_voices = true
	UserSettings.prompt_style = "playstation"
	_tap(JOY_BUTTON_A)
	await _frames(8)
	if AudioDirector.playback_enabled():
		_check(gallery._airtime > 0, "selected guest speaks through the game radio")
	_check(not title._select and title.game.state == MatchState.LOBBY, "listen never launches a match")
	await _photo("dualshock")
	_tap(JOY_BUTTON_B)
	await _frames()
	_check(not title._panel and title._play_button.has_focus(), "controller back restores Play")
	_tap(MOUSE_BUTTON_LEFT, GALLERY.FEATURE.get_center())
	_check(title._panel is GALLERY, "clickable title shortcut")
	_tap(MOUSE_BUTTON_LEFT, GALLERY.BACK.get_center())
	_check(not title._panel and not FileAccess.file_exists(PASS.save_path), "back leaves career untouched")
	_tap(KEY_N)
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	_check(title._panel.lineup, "Night Shift still owns the left shoulder in the album")
	_tap(KEY_ESCAPE)
	_tap(KEY_ESCAPE)
	DEMO.enabled = true
	reload_current_scene()
	await _frames(6)
	title = current_scene.get_node("TitleScreen")
	await _photo("demo")
	var tile := title._sampler.tickets[1] as Button
	tile.grab_focus()
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	_check(title._panel is GALLERY, "sampler supports the same field")
	_tap(KEY_ESCAPE)
	await _frames()
	_check(tile.has_focus() and not title._panel and not title._playlist, "sampler returns to the same tile")
	_tap(MOUSE_BUTTON_LEFT, GALLERY.DEMO_FEATURE.get_center())
	_check(title._panel is GALLERY, "sampler mouse shortcut")
	_tap(KEY_ESCAPE)
	await AUDIO.release(self, current_scene)
	print("DRIVER_GALLERY_DONE fails=", _fails)
	quit(_fails)

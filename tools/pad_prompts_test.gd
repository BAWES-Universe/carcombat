extends SceneTree
## godot --headless --path . -s tools/pad_prompts_test.gd
## Simulate an SDL device other than zero to catch stale reconnect bindings.
## SDL metadata, per-seat hint resolution and the real, controller-navigable
## settings dialog. Restores the original user settings byte-for-byte.

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _tap(button: int) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 6
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)


func _run() -> void:
	var exists := FileAccess.file_exists(UserSettings.PATH)
	var saved := FileAccess.get_file_as_bytes(UserSettings.PATH) if exists else PackedByteArray()
	_check(UITheme.PADS.is_sony("Wireless Controller", 0x054c, ""), "USB vendor")
	_check(UITheme.PADS.is_sony("Gamepad", 0, "050000004c050000e60c000000010000"), "Bluetooth GUID")
	_check(UITheme.PADS.is_sony("Gamepad", 0, "", "DualSense Edge"), "SDL raw name")
	_check(UITheme.PADS.is_sony("PS5 Controller", 0, ""), "SDL name")
	_check(not UITheme.PADS.is_sony("Wireless Controller", 0, ""), "ambiguous names stay generic")
	UserSettings.load_settings()
	UserSettings.reset_defaults()
	UITheme.apply(root)
	var screen := SettingsMenu.new()
	root.add_child(screen)
	await process_frame
	await process_frame
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	key.pressed = true
	UITheme.PADS.observe(key)
	_check(not UITheme.using_pad() and UITheme.action_label("jump").to_upper() == "SPACE", "auto to keyboard")
	screen._prompts.grab_focus()
	_tap(JOY_BUTTON_A)
	_check(UserSettings.prompt_style == "playstation", "Cross selects PlayStation hints")
	var actions := ["jump", "boost", "powerslide", "rocket_fire", "mg_fire", "special_fire", "drive_back", "drive_forward"]
	var expected := ["CROSS", "CIRCLE", "SQUARE", "TRIANGLE", "L1", "R1", "L2", "R2"]
	for i in actions.size():
		_check(UITheme.action_label(actions[i]) == expected[i], actions[i] + " / " + expected[i])
	_check(UITheme.pad_label("START") == "OPTIONS", "pause hint")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(root.gui_get_focus_owner() == screen._rumble, "D-pad reaches rumble")
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	_check(not UserSettings.pad_light and is_equal_approx(UserSettings.rumble, 0.65), "feedback controls")
	screen._key_btns.jump.grab_focus()
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_UP)
	_check(screen._capturing == "jump" and UITheme.action_label("jump") == "CROSS", "upgrade button reserved")
	_tap(JOY_BUTTON_Y)
	_check(UITheme.action_label("jump") == "TRIANGLE" and UITheme.action_label("rocket_fire") == "CROSS", "swaps occupied bindings")
	var seat := preload("res://scripts/input/clash_input.gd").new(1, true)
	seat._pair = [-1, 2]
	_check(seat.legends().slice(0, 3) == ["L1", "CROSS", "R1"], "remap reflected on second seat")
	seat._pair = [2, -1]
	_check(seat.legends()[2] == "Y", "P2 keyboard Y remains Y")
	UserSettings.prompt_style = "auto"
	UserSettings.rumble = 1.0
	UserSettings.pad_light = true
	UserSettings.load_settings()
	_check(UserSettings.prompt_style == "playstation" and is_equal_approx(UserSettings.rumble, 0.65)
		and not UserSettings.pad_light, "preferences persist")
	UserSettings.prompt_style = "xbox"
	_check(UITheme.action_label("jump") == "Y" and UITheme.pad_label("START") == "START", "generic prompts")
	_tap(JOY_BUTTON_B)
	await process_frame
	_check(not is_instance_valid(screen), "Circle closes settings")
	var menu := MatchMenu.new()
	var motion := InputEventJoypadMotion.new()
	motion.axis = JOY_AXIS_LEFT_Y
	motion.axis_value = 0.9
	_check(not menu._repeat(motion) and menu._repeat(motion), "one menu step per stick nudge")
	motion.axis_value = 0.1
	menu._repeat(motion)
	motion.axis_value = 0.95
	_check(not menu._repeat(motion), "next stick nudge after release")
	menu.free()
	if exists:
		var file := FileAccess.open(UserSettings.PATH, FileAccess.WRITE)
		file.store_buffer(saved)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(UserSettings.PATH))
	print("PAD_PROMPTS_DONE fails=%d" % _fails)
	quit(_fails)

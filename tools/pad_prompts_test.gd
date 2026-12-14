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
	var actions := ["jump", "boost", "powerslide", "cam_rear", "mg_fire", "weapon_fire", "drive_back", "drive_forward"]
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
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	_check(screen._key_btns.jump.visible and not screen._key_btns.weapon_next.visible, "shoulders page to Drive")
	screen._key_btns.jump.grab_focus()
	_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_GUIDE)
	_check(screen._capturing == "jump" and UITheme.action_label("jump") == "CROSS", "system button reserved")
	_tap(JOY_BUTTON_Y)
	_check(UITheme.action_label("jump") == "TRIANGLE" and UITheme.action_label("cam_rear") == "CROSS", "swaps occupied bindings")
	var seat := preload("res://scripts/input/clash_input.gd").new(1, true)
	seat._pair = [-1, 2]
	_check(seat.label("cam_rear") == "CROSS" and seat.label("jump") == "TRIANGLE", "remap reflected on second seat")
	seat._pair = [2, -1]
	_check(seat.label("jump") == "—", "disconnected P2 never offers a keyboard prompt")
	_binding_checks(screen)
	_seat_checks(screen)
	UserSettings.prompt_style = "auto"
	UserSettings.rumble = 1.0
	UserSettings.pad_light = true
	UserSettings.load_settings()
	_check(UserSettings.prompt_style == "playstation" and is_equal_approx(UserSettings.rumble, 0.65)
		and not UserSettings.pad_light, "preferences persist")
	UserSettings.prompt_style = "xbox"
	_tap(JOY_BUTTON_GUIDE)
	_check(UITheme.action_label("jump") == "Y" and UITheme.pad_label("START") == "MENU"
		and UITheme.pad_label("BACK") == "VIEW" and UITheme.pad_label("R3") == "RS", "Xbox prompts")
	UITheme.PADS.observe(key)
	_check(not UITheme.using_pad() and UITheme.action_label("jump") == "Space",
		"controller family override does not hide keyboard input")
	_tap(JOY_BUTTON_B)
	await process_frame
	_check(not is_instance_valid(screen), "Circle closes settings")
	var menu := MatchMenu.new()
	root.add_child(menu)  # _ready parents the page so the test releases it along with the menu.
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


func _axis(axis: JoyAxis, value: float) -> void:
	var motion := InputEventJoypadMotion.new()
	motion.device = 6
	motion.axis = axis
	motion.axis_value = value
	root.push_input(motion)


func _mouse(button: MouseButton) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.pressed = down
		event.button_index = button
		root.push_input(event)


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.physical_keycode = code
		event.keycode = code
		root.push_input(event)


func _binding_checks(screen: SettingsMenu) -> void:
	screen._on_rebind_pressed("boost")
	_tap(JOY_BUTTON_START)
	_check(screen._capturing.is_empty() and screen.visible, "Start cancels capture only")
	screen._on_rebind_pressed("weapon_fire")
	_tap(JOY_BUTTON_B)
	_check(UserSettings.pad_label("weapon_fire") == "B" and UserSettings.pad_label("boost") == "RB",
		"Circle is bindable in capture")
	screen._on_rebind_pressed("cam_target")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.32)
	_check(screen._capturing == "cam_target", "axis needs deliberate movement")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.85)
	_check(UserSettings.pad_label("cam_target") == "RT" and UserSettings.pad_label("drive_forward") == "R3",
		"trigger can trade with camera")
	screen._on_rebind_pressed("cam_look_left")
	_axis(JOY_AXIS_RIGHT_Y, 0.92)
	_check(UserSettings.pad_label("cam_look_left") == "RS DOWN" and UserSettings.pad_label("cam_look_down") == "RS LEFT",
		"directed stick rebind")
	screen._on_rebind_pressed("jump")
	_key(KEY_F3)
	_check(screen._capturing == "jump", "reserved shortcuts rejected")
	_key(KEY_ESCAPE)
	_check(screen._capturing.is_empty(), "escape cancels capture")
	screen._on_rebind_pressed("weapon_fire")
	_mouse(MOUSE_BUTTON_XBUTTON1)
	_check(UserSettings.keyboard_label("weapon_fire") == "M4", "mouse thumb button")
	screen._on_rebind_pressed("mg_fire")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(screen._capturing == "mg_fire", "MG requires a held input")
	_mouse(MOUSE_BUTTON_XBUTTON2)
	_check(UserSettings.keyboard_label("mg_fire") == "M5" and UserSettings.keyboard_label("weapon_fire") == "M4",
		"held MG and selected triggers rebind independently")
	screen._on_rebind_pressed("slot_5")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(UserSettings.keyboard_label("slot_5") == "WHEEL UP" and UserSettings.display_key("weapon_prev") == KEY_5,
		"wheel swaps with direct slot")
	screen._on_rebind_pressed("boost")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(screen._capturing == "boost", "a wheel cannot sustain boost")
	_key(KEY_F)
	_check(UserSettings.display_key("boost") == KEY_F and UserSettings.display_key("upgrade_1") == KEY_SHIFT,
		"upgrade hotkeys can be swapped")
	screen._on_rebind_pressed("slot_1")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(screen._capturing == "slot_1", "never unbind an occupied action without confirmation")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(UserSettings.pad_label("slot_1") == "D-RIGHT" and UserSettings.pad_label("weapon_next") == "—",
		"confirm a direct slot shortcut")
	screen._on_rebind_pressed("slot_1")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_check(UserSettings.pad_label("slot_1") == "—", "explicit clear")


func _seat_checks(screen: SettingsMenu) -> void:
	screen._pads[1].grab_focus()
	_tap(JOY_BUTTON_A)
	_check(screen._seat == 1 and not screen._share.visible, "PAD P2 starts linked")
	screen._key_btns.jump.grab_focus()
	_tap(JOY_BUTTON_A)
	_key(KEY_7)
	_mouse(MOUSE_BUTTON_LEFT)
	_check(screen._capturing == "jump" and UserSettings.display_key("jump") == KEY_SPACE, "P2 cannot take a desktop key")
	_tap(JOY_BUTTON_X)
	_check(screen._share.visible and UserSettings.pad_label("jump", 1) == "X"
		and UserSettings.pad_label("jump") == "Y", "first P2 edit separates pad layouts")
	_check(UserSettings.pad_label("cam_target", 1) == "RT" and UserSettings.action_for("jump", 1) == "p2_jump",
		"P2 inherits existing P1 changes")
	var inputs := InputMap.action_get_events("p2_jump")
	_check(inputs.size() == 1 and inputs[0] is InputEventJoypadButton and inputs[0].button_index == JOY_BUTTON_X,
		"custom P2 aliases only contain pad events")
	screen._on_rebind_pressed("weapon_fire")
	_tap(JOY_BUTTON_LEFT_SHOULDER)
	_check(UserSettings.pad_label("weapon_fire", 1) == "LB" and UserSettings.pad_label("mg_fire", 1) == "B"
		and UserSettings.pad_label("weapon_fire") == "B" and UserSettings.pad_label("mg_fire") == "LB",
		"P2 can swap both triggers without changing P1")
	screen._share.grab_focus()
	_tap(JOY_BUTTON_A)
	_check(not screen._share.visible and not InputMap.has_action("p2_jump")
		and UserSettings.action_for("jump", 1) == "jump" and UserSettings.pad_label("jump", 1) == "Y",
		"Use P1 layout removes aliases and restores shared controls")

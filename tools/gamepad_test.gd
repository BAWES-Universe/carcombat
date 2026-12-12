extends SceneTree
## godot --headless --path . -s tools/gamepad_test.gd
## Check defaults, hot remapping, swap safety, persistence and reset. Restore
## the original settings byte for byte, even if they use a legacy format.

var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _pad_press(button: int) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.device = 7
	ev.button_index = button
	ev.pressed = true
	return ev


func _initialize() -> void:
	var exists := FileAccess.file_exists(UserSettings.PATH)
	var saved := FileAccess.get_file_as_bytes(UserSettings.PATH) if exists else PackedByteArray()
	UserSettings.load_settings()
	UserSettings.reset_defaults()
	UserSettings.apply_controls()
	_check(UserSettings.pad_label("mg_fire") == "LB" and UserSettings.pad_label("weapon_fire") == "RB",
		"simultaneous MG and selected triggers on shoulders")
	_check(UserSettings.keyboard_label("mg_fire") == "LMB" and UserSettings.keyboard_label("weapon_fire") == "RMB",
		"mouse can fire both weapons")
	_check(_pad_press(JOY_BUTTON_RIGHT_SHOULDER).is_action_pressed("weapon_fire")
		and not _pad_press(JOY_BUTTON_RIGHT_SHOULDER).is_action_pressed("mg_fire"), "RB fires selected only")
	_check(_pad_press(JOY_BUTTON_LEFT_SHOULDER).is_action_pressed("mg_fire")
		and not _pad_press(JOY_BUTTON_LEFT_SHOULDER).is_action_pressed("weapon_fire"), "LB fires MG only")
	_check(_pad_press(JOY_BUTTON_DPAD_RIGHT).is_action_pressed("weapon_next")
		and not _pad_press(JOY_BUTTON_DPAD_RIGHT).is_action_pressed("mg_fire")
		and not _pad_press(JOY_BUTTON_DPAD_RIGHT).is_action_pressed("weapon_fire"), "D-right cycles without firing")
	var assigned := {}
	for action in UserSettings.ACTIONS:
		var code := UserSettings.pad_code(action)
		# Shortcuts duplicate controls accessible through cycling, handbrake
		# + steer, and automatic centering. Only P1 has a desktop pointer.
		if action.begins_with("slot_") or action in ["weapon_last", "air_roll_left", "air_roll_right", "cam_center", "free_cursor"]:
			_check(code == -1, "%s is an optional shortcut" % action)
		else:
			_check(code >= 0 and UserSettings.pad_label(action) != "—" and not assigned.has(code),
				"%s has a distinct binding (%s)" % [action, UserSettings.pad_label(action)])
			assigned[code] = true
	_check(_pad_press(JOY_BUTTON_A).is_action_pressed("ui_accept"), "pad A confirms menus")
	_check(_pad_press(JOY_BUTTON_B).is_action_pressed("ui_cancel"), "pad B cancels menus")

	UserSettings.set_pad_override("weapon_fire", JOY_BUTTON_DPAD_UP)
	UserSettings.save_settings()
	_check(_pad_press(JOY_BUTTON_DPAD_UP).is_action_pressed("weapon_fire"), "rebound fire answers to D-up")
	_check(not _pad_press(JOY_BUTTON_RIGHT_SHOULDER).is_action_pressed("weapon_fire")
		and _pad_press(JOY_BUTTON_RIGHT_SHOULDER).is_action_pressed("upgrade_1"), "old button goes to armor")
	var cfg := ConfigFile.new()
	_check(cfg.load(UserSettings.PATH) == OK
		and int(cfg.get_value("controls_pad", "weapon_fire", -1)) == JOY_BUTTON_DPAD_UP,
		"pad override persisted to settings.cfg")
	UserSettings.set_pad_override("weapon_next", JOY_BUTTON_DPAD_UP)
	_check(UserSettings.pad_label("weapon_fire") == "D-RIGHT", "swapping an override leaves no duplicated controls")

	# Move a button onto a direction, leaving the opposite side and keyboard alone.
	UserSettings.set_pad_override("steer_left", JOY_BUTTON_DPAD_LEFT)
	var motion := InputEventJoypadMotion.new()
	motion.device = 7
	motion.axis = JOY_AXIS_LEFT_X
	motion.axis_value = -0.8
	_check(motion.is_action_pressed("weapon_prev") and not motion.is_action_pressed("steer_left")
		and UserSettings.pad_label("weapon_prev") == "LS LEFT", "negative stick direction traded")
	motion.axis_value = 0.6
	_check(motion.is_action_pressed("steer_right") and not motion.is_action_pressed("weapon_prev"),
		"positive half of the same axis unchanged")
	_check(UserSettings.pad_label("steer_left") == "D-LEFT" and UserSettings.display_key("steer_left") == KEY_A,
		"menu shows the rebound button and original key")
	UserSettings.reset_defaults()
	UserSettings.apply_controls()
	_check(UserSettings.pad_overrides.is_empty(), "reset clears pad overrides")
	_check(UserSettings.pad_label("weapon_fire") == "RB" and UserSettings.pad_label("mg_fire") == "LB"
		and UserSettings.pad_label("weapon_next") == "D-RIGHT"
		and UserSettings.pad_label("steer_left") == "LS LEFT" and UserSettings.pad_label("upgrade_1") == "D-UP",
		"reset restores shipped pad bindings")
	if exists:
		var file := FileAccess.open(UserSettings.PATH, FileAccess.WRITE)
		file.store_buffer(saved)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(UserSettings.PATH))
	print("GAMEPAD_DONE fails=", _fails)
	quit(_fails)

extends SceneTree
# Gamepad support test (#27). Headless-safe:
#   godot --headless --path . -s tools/gamepad_test.gd   (exit code = failures)
# Every rebindable action has a pad binding (the MG/rocket gap this closes),
# simulated pad presses match their actions, a pad override persists and
# steals cleanly, analog axes survive rebinding, and Reset Defaults restores
# the shipped buttons. Restores the box's own settings.cfg afterwards.

var _fails := 0
var _saved_pad := {}
var _saved_keys := {}


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _pad_press(button: int) -> InputEventJoypadButton:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	return ev


func _initialize() -> void:
	UserSettings.load_settings()
	_saved_pad = UserSettings.pad_overrides.duplicate()
	_saved_keys = UserSettings.key_overrides.duplicate()
	UserSettings.pad_overrides.clear()
	UserSettings.apply_controls()

	# The gap #27 closes: weapons had no pad binding at all.
	_check(UserSettings.pad_label("mg_fire") == "LB", "machine gun on LB")
	_check(UserSettings.pad_label("rocket_fire") == "Y", "rocket on Y")
	_check(_pad_press(JOY_BUTTON_LEFT_SHOULDER).is_action_pressed("mg_fire"),
		"LB press fires the machine gun action")
	_check(_pad_press(JOY_BUTTON_Y).is_action_pressed("rocket_fire"),
		"Y press fires the rocket action")
	_check(not _pad_press(JOY_BUTTON_Y).is_action_pressed("mg_fire"),
		"Y does not also fire the machine gun")

	# Full round on a pad: every rebindable action shows a pad binding.
	for action in UserSettings.ACTIONS:
		_check(UserSettings.pad_label(action) != "—",
			"%s has a pad binding (%s)" % [action, UserSettings.pad_label(action)])
	# The upgrade bay's pad buttons (#52) must not double-bind a shipped weapon / drive button.
	for action in UserSettings.PAD_DEFAULTS:
		_check(not (int(UserSettings.PAD_DEFAULTS[action]) in OnlineUpgrades.PAD_BUTTONS),
			"%s pad default stays off the upgrade buttons" % action)
	# Results restart rides ui_accept, which must carry pad A.
	_check(_pad_press(JOY_BUTTON_A).is_action_pressed("ui_accept"),
		"pad A is ui_accept (menus + results restart)")
	_check(_pad_press(JOY_BUTTON_B).is_action_pressed("ui_cancel"),
		"pad B is ui_cancel (menu back)")

	# Pad override: rebind rocket to D-UP, persists, applies live.
	UserSettings.set_pad_override("rocket_fire", JOY_BUTTON_DPAD_UP)
	UserSettings.apply_controls()
	UserSettings.save_settings()
	_check(_pad_press(JOY_BUTTON_DPAD_UP).is_action_pressed("rocket_fire"),
		"rebound rocket answers to D-UP")
	_check(not _pad_press(JOY_BUTTON_Y).is_action_pressed("rocket_fire"),
		"old rocket button released")
	var cfg := ConfigFile.new()
	_check(cfg.load(UserSettings.PATH) == OK
		and int(cfg.get_value("controls_pad", "rocket_fire", -1)) == JOY_BUTTON_DPAD_UP,
		"pad override persisted to settings.cfg")

	# Steal: binding D-UP to the MG takes it off the rocket override.
	UserSettings.set_pad_override("mg_fire", JOY_BUTTON_DPAD_UP)
	_check(not UserSettings.pad_overrides.has("rocket_fire"),
		"stealing a button clears the other override")

	# Axis actions keep the stick when a button is added.
	UserSettings.set_pad_override("steer_left", JOY_BUTTON_DPAD_LEFT)
	UserSettings.apply_controls()
	var has_axis := false
	for ev in InputMap.action_get_events("steer_left"):
		if ev is InputEventJoypadMotion:
			has_axis = true
	_check(has_axis, "steer keeps its analog axis after a button rebind")
	_check(UserSettings.pad_label("steer_left") == "D-LEFT",
		"menu shows the rebound button, not the axis")

	# Reset Defaults restores shipped buttons and clears overrides.
	UserSettings.reset_defaults()
	UserSettings.apply_controls()
	_check(UserSettings.pad_overrides.is_empty(), "reset clears pad overrides")
	_check(UserSettings.pad_label("mg_fire") == "LB"
		and UserSettings.pad_label("rocket_fire") == "Y"
		and UserSettings.pad_label("steer_left") == "L-STICK",
		"reset restores shipped pad bindings")

	# Leave the box's settings as found.
	UserSettings.pad_overrides = _saved_pad
	UserSettings.key_overrides = _saved_keys
	UserSettings.apply_controls()
	UserSettings.save_settings()
	print("GAMEPAD_DONE fails=", _fails)
	quit(_fails)

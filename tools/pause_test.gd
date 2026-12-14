extends SceneTree
# Pause menu test (#26, from PR #57 by Muse; runs against the merged MatchMenu). Headless-safe:
#   godot --headless --path . -s tools/pause_test.gd      (exit code = failures)
# Offline path only (no server here): Esc-equivalent open during a round pauses
# the tree, settings opens on top of the paused tree and closes back to pause,
# resume unpauses, restart starts a fresh round unpaused, and the menu state
# refuses to open. The online no-pause path is code-reviewed, not run here.

var _scene
var _game
var _pause
var _fails := 0
var _step := 0
var _wait := 0
var _round_before := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"title_screen": true, "bots": 2, "countdown": 0.2, "hitstop": false}
	root.add_child(_scene)


func _click(button: Button) -> void:
	var center := button.get_global_transform_with_canvas() * (button.size * 0.5)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.global_position = center
		event.position = center
		root.push_input(event, true)


func _escape() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ESCAPE
		event.pressed = down
		root.push_input(event, true)


func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		return false
	_wait = 5
	match _step:
		0:
			_game = _scene.get_node_or_null("Game")
			_pause = _scene.get_node_or_null("MatchMenu")
			_check(_pause is MatchMenu, "pause menu present")
			_check(_game.state == _game.MENU, "starts in menu")
			_check(not _pause.open_pause(), "pause refuses to open in the menu state")
			_check(not paused, "tree not paused in menu")
			_game.start_round()
			_wait = 60
		1:
			_check(_game.state == _game.PLAYING, "round is playing")
			_check(_pause.open_pause(), "pause opens during the fight")
			_check(paused, "offline pause pauses the tree")
			_check(_pause.is_open(), "pause reports open")
			_check(not (_pause._buttons["restart"] as Button).disabled,
				"restart enabled offline")
		2:
			_click(_pause._buttons.settings)
			_check(_pause._settings is SettingsMenu, "settings opens from pause")
			_check(_pause._settings.process_mode == Node.PROCESS_MODE_ALWAYS,
				"settings runs while the tree is paused")
			_check(_pause._settings.layer > _pause.layer and not _pause._buttons.resume.is_visible_in_tree(),
				"pause cannot draw or take focus over settings")
		3:
			var menu: SettingsMenu = _pause._settings
			_check(menu.is_ancestor_of(root.gui_get_focus_owner()), "focus belongs to settings")
			var was_on := UserSettings.driver_captions
			_click(menu._captions)
			_check(UserSettings.driver_captions != was_on and paused, "click reaches the captions toggle while paused")
			_click(menu._captions)
			_check(UserSettings.driver_captions == was_on, "toggle restored")
			_click(menu._support_button)
			_check(menu._support and menu._support.visible, "support opens within settings")
			_escape()
			_check(_pause._settings == menu and menu._panel.visible, "first Escape leaves support")
			var back := menu.find_child("SettingsBack", true, false) as Button
			_check(back != null and root.get_visible_rect().encloses(
				back.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, back.size)),
				"settings Back stays entirely inside the viewport")
			if back:
				_click(back)
		4:
			_check(_pause._settings == null, "settings closes back to pause")
			_check(_pause.is_open() and paused, "still paused after settings")
			_check(_pause._buttons.settings.is_visible_in_tree() and root.gui_get_focus_owner() == _pause._buttons.settings,
				"pause regains focus on the opener")
			_click(_pause._buttons.settings)
			_escape()
			_check(_pause._settings == null and paused, "Escape closes settings without resuming")
			_escape()
			_check(not paused and not _pause.is_open(), "resume unpauses")
		5:
			_round_before = _game.round_index
			_check(_pause.open_pause(), "pause reopens")
			_pause._on_restart()
			_check(not paused, "restart unpauses")
			_check(_game.round_index == _round_before + 1, "restart starts a new round")
			_wait = 60
		6:
			_check(_game.state == _game.PLAYING, "restarted round reaches the fight")
			print("PAUSE_DONE fails=", _fails)
			quit(_fails)
			return true
	_step += 1
	return false

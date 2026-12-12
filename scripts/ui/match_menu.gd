extends CanvasLayer
class_name MatchMenu

## The one in-match pause menu (#52, styled in #55; #26 features from PR #57 by Muse).
## Esc / P / gamepad Start during the countdown, the fight or the results.
## Offline the whole tree pauses. Online a match cannot pause for one client: the menu opens
## over the live match, local driving and weapons are cut while it is up, RESTART is hidden,
## and LEAVE MATCH drops the connection. SETTINGS opens SettingsMenu on top (runs while paused).
var game: GameMode
var _first: Button
var _buttons := {}
var _settings: SettingsMenu
var _networked := false
var _note: Label
var _stick_latch := {}
var _had_override := false   ## the car's use_override before an online pause cut its input


static func launch(tree: SceneTree, options: Dictionary) -> void:
	var m = load("res://main.tscn").instantiate()
	m.game_options = options
	tree.paused = false
	# Exit the old world before registering new cars, audio and match authority.
	tree.change_scene_to_node(m)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	hide()
	var bg := ColorRect.new()
	bg.color = Color("050814d9")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	var title := Label.new()
	title.text = "ONLINE" if game is OnlineMode else "PAUSED"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", UITheme.IVORY)
	title.add_theme_font_override("font", HudIcons.display_font())
	title.add_theme_font_size_override("font_size", 54)
	col.add_child(title)
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 4
	rule.color = UITheme.HOT
	col.add_child(rule)
	_first = _button(col, "resume", "RESUME", resume)
	_button(col, "settings", "SETTINGS", _on_settings)
	if not game is OnlineMode:
		_button(col, "restart", "RESTART", _on_restart)
	_button(col, "leave", "LEAVE MATCH", leave)
	_button(col, "quit", "QUIT GAME", _on_quit_game)
	_note = Label.new()
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_color_override("font_color", Color(UITheme.IVORY, 0.55))
	_note.add_theme_font_size_override("font_size", 16)
	col.add_child(_note)


func _button(parent: Node, key: String, label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(320, 60)
	b.pressed.connect(action)
	UITheme.style_button(b)
	parent.add_child(b)
	_buttons[key] = b
	return b


func is_open() -> bool:
	return visible


## An analog nudge sends many events while the stick passes its deadzone.
## Latch each menu axis until release. Sliders need the continuous input.
func _repeat(event: InputEventJoypadMotion) -> bool:
	if event.axis != JOY_AXIS_LEFT_X and event.axis != JOY_AXIS_LEFT_Y:
		return false
	var key := Vector2i(event.device, event.axis)
	if absf(event.axis_value) < 0.3:
		_stick_latch.erase(key)
		return false
	if absf(event.axis_value) < 0.56:
		return true
	var direction := signf(event.axis_value)
	if _stick_latch.get(key) == direction:
		return true
	_stick_latch[key] = direction
	return false


func _input(event: InputEvent) -> void:
	UITheme.PADS.observe(event)
	if event is InputEventJoypadMotion and (visible or game.state == GameMode.MENU):
		if not get_viewport().gui_get_focus_owner() is Slider and _repeat(event):
			get_viewport().set_input_as_handled()
		return
	if _settings != null:
		return   # Esc / B belong to the settings menu while it is up
	if not event.is_pressed() or event.is_echo() or game.main.has_node("TitleScreen"):
		return
	if (
		(visible and event.is_action_pressed("ui_cancel"))
		or (event is InputEventKey and (event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_P))
		or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START)
	):
		if visible:
			resume()
			get_viewport().set_input_as_handled()
		elif open_pause():
			get_viewport().set_input_as_handled()


## Opens during a round (countdown, fight or results). Returns whether it opened.
func open_pause(note := "") -> bool:
	if visible or game == null or game.state == GameMode.MENU:
		return false
	_networked = game is OnlineMode or MatchAuthority.current().is_networked()
	if _networked:
		# No tree pause online: cut local input instead, the match plays on.
		if game.player != null:
			game.player.read_player_input = false
			game.player.want_mg = false
			game.player.want_rocket = false
			# Driving reads the keys through the car's input source: hold it at neutral too, or
			# the arrow keys that move menu focus would also steer the car.
			var car = game.player.car
			_had_override = car.use_override
			car.override_in = {"throttle": 0.0, "steer": 0.0, "handbrake": false, "nitro": false}
			car.use_override = true
	else:
		get_tree().paused = true
	_resume_hint()
	if not note.is_empty():
		_note.text = note
	show()
	_first.grab_focus()
	return true


func _resume_hint() -> void:
	if _networked:
		_note.text = "Match keeps running. Your car coasts."
	else:
		_note.text = "%s   /   RESUME" % (UITheme.pad_label("START") if UITheme.using_pad() else "ESC")


func resume() -> void:
	if not visible:
		return
	if _settings != null:
		_settings.close()
	get_tree().paused = false
	hide()
	if _networked and game != null and game.player != null:
		game.player.car.use_override = _had_override
		game.player.read_player_input = game.state == GameMode.PLAYING \
			and not game.options.get("player_autopilot", false)


func _on_settings() -> void:
	if _settings != null:
		return
	_settings = SettingsMenu.new()
	_settings.name = "SettingsMenu"
	_settings.process_mode = Node.PROCESS_MODE_ALWAYS   # usable while the tree is paused
	_settings.scene_root = game.main if game != null else null
	add_child(_settings)
	_settings.closed.connect(_close_settings)


func _close_settings() -> void:
	_settings = null
	if visible:
		_resume_hint()
		(_buttons["settings"] as Button).grab_focus()


func _on_restart() -> void:
	if _networked or game == null:
		return
	resume()
	game.start_round()


func leave() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main.tscn")


func _on_quit_game() -> void:
	get_tree().paused = false
	get_tree().quit()

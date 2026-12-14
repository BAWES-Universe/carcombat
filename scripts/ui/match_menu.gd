extends CanvasLayer
class_name MatchMenu

## The one in-match pause menu (#52, styled in #55; #26 features from PR #57 by Muse).
## Esc / gamepad Start during the countdown, the fight or the results.
## Offline the whole tree pauses. Online a match cannot pause for one client: the menu opens
## over the live match, local driving and weapons are cut while it is up, RESTART is hidden,
## and LEAVE MATCH drops the connection. SETTINGS opens SettingsMenu on top (runs while paused).
var game: GameMode
var _venue_art: Texture2D
var _first: Button
var _buttons := {}
var _page := Control.new()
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
	_page.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page)
	var bg := ColorRect.new()
	bg.color = Color("050c17ca")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_page.add_child(center)
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 48)
	center.add_child(layout)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	layout.add_child(col)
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
	var hub = get_node_or_null("/root/SteamHub")
	if hub and hub.connected:
		_button(col, "friends", "STEAM FRIENDS", hub.open_friends)
	_button(col, "settings", "SETTINGS", _on_settings)
	if not game is OnlineMode:
		_button(col, "restart", "RESTART", _on_restart)
	_button(col, "leave", "LEAVE MATCH", leave)
	_button(col, "quit", "QUIT GAME", _on_quit_game)
	_note = Label.new()
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_color_override("font_color", UITheme.IVORY)
	_note.add_theme_font_size_override("font_size", 19)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_note)
	var venue := Control.new()
	venue.custom_minimum_size = Vector2(540, 460)
	venue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	venue.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	venue.draw.connect(_draw_venue.bind(venue))
	layout.add_child(venue)


## Keep the objective visible when teaching a new player or handing off a pad.
## Do not freeze or snapshot live standings in the online menu.
func _draw_venue(ci: Control) -> void:
	if game == null or game.map == null:
		return
	var mode: String = "drills" if game.options.get("drills", false) else game.mode_id()
	var brief: Array = {
		"drills": ["FLIGHT SCHOOL", "Complete five runway drills at Safat."],
		"team_deathmatch": ["TEAM DEATHMATCH", "Work together to outscore the other team."],
		"royale": ["DUST CROWN", "Stay inside the moving eye. Last car wins."],
		"duos": ["DUST DUOS", "Stay close to revive. Last pair wins."],
		"bounty": ["BOUNTY", "Wreck the marked leader for triple points."],
		"heatball": ["HEATBALL", "Boost into the ball to drive it home."],
		"clash": ["SPLIT SCREEN", "Race your rival to %d knockouts." % game.kill_target],
		"rush": ["965 RUSH", "Hit every gate in order to set your time."],
	}.get(mode, ["DEATHMATCH", "Hunt down your rivals and lead the field."])
	if game.options.get("first_drive", false):
		brief = ["FIRST DRIVE", "Boost, build charge and fire your signature."]
	if mode == "rush" and game.options.get("seats") == "duel":
		brief = ["965 RUSH", "Hit every gate. Beat your rival’s time."]
	if mode == "clash" and game.options.get("bounty", false):
		brief = ["BOUNTY", "Wreck the marked leader for triple points."]
	if mode == "clash" and game.coop:
		brief = ["CO-OP VS AI", "First team to %d KOs wins. Friendly fire is off." % game.kill_target]
	var art := Rect2(0, 0, 540, 300)
	UITheme.plate(ci, Rect2(Vector2.ZERO, ci.size), Color("142231"), 14)
	if ResourceLoader.exists(game.map.thumbnail):
		_venue_art = load(game.map.thumbnail)
		ci.draw_texture_rect(_venue_art, art, false)
	UITheme.fade(ci, art, Color("080f1900"), Color("0b1726f9"), false)
	UITheme.type(ci, Vector2(25, 272), game.map.display_name.to_upper(), 48, UITheme.IVORY, true)
	ci.draw_rect(Rect2(0, 299, 540, 3), UITheme.HOT)
	UITheme.slashes(ci, Vector2(40, 343), 29, 3, UITheme.HOT)
	UITheme.type(ci, Vector2(90, 374), brief[0], 42, UITheme.GOLD, true)
	UITheme.type(ci, Vector2(26, 419), brief[1], 22, UITheme.IVORY)


func _button(parent: Node, key: String, label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(360, 60)
	b.pressed.connect(action)
	UITheme.style_button(b)
	b.add_theme_font_override("font", HudIcons.display_font())
	b.add_theme_font_size_override("font_size", 27)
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
	if visible and _settings == null and not _networked and game and event.is_pressed():
		if not _waiting_for_pad():
			_resume_hint()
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
		or (event is InputEventKey and event.keycode == KEY_ESCAPE)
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
		if game is OnlineMode and game.couch_session:
			game._set_guest_neutral(true)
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


func _waiting_for_pad() -> bool:
	if game and SeatInput.missing_pad(game):
		_note.text = "Connect a controller for P2 to continue."
		return true
	return false


func resume() -> void:
	if not visible or _waiting_for_pad():
		return
	if _settings != null:
		_settings.close()
	get_tree().paused = false
	hide()
	if _networked and game != null and game.player != null:
		if game is OnlineMode and game.couch_session:
			game._set_guest_neutral(false)
		game.player.car.use_override = _had_override
		game.player.read_player_input = game.state == GameMode.PLAYING \
			and not game.options.get("player_autopilot", false)


func _on_settings() -> void:
	if _settings != null:
		return
	# Keep the pause state (and online input lock), but take the controls
	# and venue card out of rendering, mouse picking and focus navigation.
	_page.hide()
	_settings = SettingsMenu.new()
	_settings.name = "SettingsMenu"
	_settings.process_mode = Node.PROCESS_MODE_ALWAYS   # usable while the tree is paused
	_settings.scene_root = game.main if game != null else null
	add_child(_settings)
	_settings.closed.connect(_close_settings)


func _close_settings() -> void:
	_settings = null
	_page.show()
	if visible:
		_resume_hint()
		(_buttons["settings"] as Button).grab_focus()


func _on_restart() -> void:
	if _networked or game == null or _waiting_for_pad():
		return
	resume()
	game.start_round()


func leave() -> void:
	if game is OnlineMode and game.couch_session:
		if game.session._leaving or game.couch_session._leaving:
			return
		await game._leave_both()
		if not is_inside_tree():
			return
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main.tscn")


func _on_quit_game() -> void:
	get_tree().paused = false
	preload("res://scripts/audio/audio_shutdown.gd").request(get_tree())

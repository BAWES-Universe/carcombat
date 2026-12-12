extends CanvasLayer
class_name PauseMenu

## Pause menu (#26). Esc / P / gamepad Start during the countdown or the fight.
## Offline the whole tree pauses (the one human is the only viewer, same rule as
## hitstop in game_mode.gd). Online the match cannot pause for one client, so the
## menu opens over a live match: the tree keeps running, local driving input is
## cut while the menu is up, and RESTART is disabled (it would desync everyone).
## SETTINGS opens the #25 menu on top; it runs process_mode ALWAYS so it works
## while the tree is paused.
##
## Same 1600x900 design-size scaling and glyph/banner look as SettingsMenu.

var game   ## GameMode (set by main.gd before add_child)

const DESIGN := Vector2(1600, 900)

var _ui: Control
var _panel: Control
var _big: Font
var _font: Font
var _buttons := {}
var _settings: SettingsMenu
var _open := false
var _networked := false


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_big = HudIcons.display_font()
	_font = ThemeDB.fallback_font

	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.visible = false
	add_child(_ui)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.012, 0.008, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.add_child(dim)

	_panel = Control.new()
	_panel.size = DESIGN
	_ui.add_child(_panel)
	var bg := Control.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.draw.connect(_draw_bg.bind(bg))
	_panel.add_child(bg)

	var col := VBoxContainer.new()
	col.position = Vector2(470, 300)
	col.custom_minimum_size = Vector2(660, 0)
	col.add_theme_constant_override("separation", 16)
	_panel.add_child(col)
	_add_button(col, "resume", "RESUME", resume)
	_add_button(col, "settings", "SETTINGS", _on_settings)
	_add_button(col, "restart", "RESTART ROUND", _on_restart)
	_add_button(col, "menu", "QUIT TO MENU", _on_quit_to_menu)
	_add_button(col, "quit", "QUIT GAME", _on_quit_game)

	_layout()
	get_viewport().size_changed.connect(_layout)


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var s := minf(vp.x / (DESIGN.x + 80.0), vp.y / (DESIGN.y + 80.0))
	_panel.scale = Vector2(s, s)
	_panel.position = (vp - DESIGN * s) * 0.5


func _draw_bg(ci: Control) -> void:
	HudIcons.torn_rect(ci, Rect2(400, 150, 800, 620), Color(HudIcons.INK, 0.94), 31, 6.0, 26.0)
	HudIcons.banner(ci, Rect2(384, 178, 560, 92), Color(HudIcons.BLOOD, 0.95), 32, 0.3)
	HudIcons.text(ci, _big, Vector2(470, 246), "PAUSED", 64, HudIcons.BONE,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
	var note := "online match keeps running — your car coasts while this is open" if _networked \
		else "ESC / P  resume"
	HudIcons.text(ci, _font, Vector2(470, 738), note, 22, Color(1, 1, 1, 0.55),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 0)


func _add_button(col: VBoxContainer, key: String, text: String, fn: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(660, 68)
	b.add_theme_font_override("font", _big)
	b.add_theme_font_size_override("font_size", 36)
	b.add_theme_color_override("font_color", Color(HudIcons.BONE, 0.85))
	b.add_theme_color_override("font_hover_color", HudIcons.BONE)
	b.add_theme_color_override("font_focus_color", HudIcons.BONE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(HudIcons.BONE, 0.3))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(HudIcons.HOT, 0.9) if state in ["pressed", "focus"] \
			else Color(0.1, 0.07, 0.05, 0.9)
		sb.border_color = Color(HudIcons.BONE, 0.35)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(state, sb)
	b.mouse_entered.connect(b.grab_focus)
	b.pressed.connect(fn)
	col.add_child(b)
	_buttons[key] = b


# ------------------------------------------------------------------ flow

func is_open() -> bool:
	return _open


func _unhandled_input(event: InputEvent) -> void:
	if _settings != null:
		return   # Esc belongs to the settings menu while it is up
	var toggle: bool = event.is_action_pressed("ui_cancel") \
		or (event is InputEventKey and event.pressed and not event.echo
			and event.physical_keycode == KEY_P) \
		or (event is InputEventJoypadButton and event.pressed
			and event.button_index == JOY_BUTTON_START)
	if not toggle:
		return
	if _open:
		resume()
		get_viewport().set_input_as_handled()
	elif open_pause():
		get_viewport().set_input_as_handled()


## Open if a round is actually running. Returns whether it opened, so the
## menu/results states keep Esc for themselves.
func open_pause() -> bool:
	if _open or game == null:
		return false
	if game.state != game.COUNTDOWN and game.state != game.PLAYING:
		return false
	_open = true
	_networked = MatchAuthority.current().is_networked()
	if _networked:
		# No tree pause online: cut local input instead, the match plays on.
		if game.player != null:
			game.player.read_player_input = false
			game.player.want_mg = false
			game.player.want_rocket = false
	else:
		get_tree().paused = true
	(_buttons["restart"] as Button).disabled = _networked
	(_buttons["menu"] as Button).text = "LEAVE MATCH" if _networked else "QUIT TO MENU"
	_ui.visible = true
	_panel.queue_redraw()
	(_buttons["resume"] as Button).grab_focus()
	return true


func resume() -> void:
	if not _open:
		return
	_open = false
	_ui.visible = false
	get_tree().paused = false
	if _networked and game != null and game.player != null:
		game.player.read_player_input = game.state == game.PLAYING \
			and not game.options.get("player_autopilot", false)


func _on_settings() -> void:
	if _settings != null:
		return
	_settings = SettingsMenu.new()
	_settings.name = "SettingsMenu"
	_settings.process_mode = Node.PROCESS_MODE_ALWAYS   # usable while tree is paused
	_settings.scene_root = game.main if game != null else null
	add_child(_settings)
	_settings.closed.connect(_close_settings)


func _close_settings() -> void:
	_settings = null
	if _open:
		(_buttons["settings"] as Button).grab_focus()


func _on_restart() -> void:
	if _networked or game == null:
		return
	resume()
	game.start_round()


func _on_quit_to_menu() -> void:
	# Reloading the scene is the clean reset (fresh menu, fresh orbit cam);
	# online it also drops the connection, which is what LEAVE MATCH means.
	resume()
	if game != null and game.main != null and get_tree().current_scene == game.main:
		get_tree().reload_current_scene()


func _on_quit_game() -> void:
	resume()
	get_tree().quit()

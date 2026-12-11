extends CanvasLayer
class_name TitleScreen

## Front door for Junkyard Heat (Muse lane). Shown first when the game starts.
## Play starts the round via GameMode, Settings is a stub until the settings menu
## lands, Quit exits. Hides itself (and restores the combat HUD) as soon as the
## round leaves the menu state, so Enter-to-fight keeps working.
## Built in GDScript, no .tscn, per AGENTS.md text-first.

var game: GameMode
var arena_name := "Junkyard"

var _play_button: Button
var _settings_note: PanelContainer
var _hidden := false


func _ready() -> void:
	layer = 20
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.03, 0.02, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 10)
	center.add_child(col)

	var title := Label.new()
	title.text = "JUNKYARD HEAT"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", Color(1.0, 0.55, 0.15))
	col.add_child(title)

	var sub := Label.new()
	sub.text = "car combat in a Kuwait desert junkyard"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(1.0, 0.9, 0.75, 0.85))
	col.add_child(sub)

	var arena := Label.new()
	arena.text = "ARENA: " + arena_name.to_upper()
	arena.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	arena.add_theme_font_size_override("font_size", 20)
	arena.add_theme_color_override("font_color", Color(1.0, 0.9, 0.75, 0.9))
	col.add_child(arena)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 24)
	col.add_child(spacer)

	_play_button = _make_button("PLAY", col)
	_play_button.pressed.connect(_on_play)
	var settings_btn := _make_button("SETTINGS", col)
	settings_btn.pressed.connect(_on_settings)
	var quit_btn := _make_button("QUIT", col)
	quit_btn.pressed.connect(_on_quit)

	_settings_note = PanelContainer.new()
	_settings_note.visible = false
	var note := Label.new()
	note.text = "Settings are coming soon.\nGraphics presets, volume, key rebinding and sensitivity will live here."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_settings_note.add_child(note)
	col.add_child(_settings_note)

	var hint := Label.new()
	hint.text = "W/S throttle    A/D steer    SPACE jump / flip    CTRL powerslide    LMB/J machine gun    RMB/K rocket    SHIFT boost"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	col.add_child(hint)

	var nbots := 4
	var kills := 10
	var minutes := 3
	if game != null:
		nbots = game.bots.size()
		kills = game.kill_target
		minutes = int(game.round_time / 60.0)
	var hint2 := Label.new()
	hint2.text = "Deathmatch vs %d bots  ·  first to %d kills  ·  %d minutes  ·  press ENTER to fight" % [nbots, kills, minutes]
	hint2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint2.add_theme_font_size_override("font_size", 15)
	hint2.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	col.add_child(hint2)

	if game != null and game.hud != null:
		game.hud.visible = false
	_play_button.grab_focus()


func _process(_delta: float) -> void:
	if game != null and game.state != game.MENU:
		_hide_title()


func _make_button(text: String, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 48)
	b.add_theme_font_size_override("font_size", 24)
	parent.add_child(b)
	return b


func _on_play() -> void:
	if game != null:
		game.start_round()
	_hide_title()


func _on_settings() -> void:
	_settings_note.visible = not _settings_note.visible


func _on_quit() -> void:
	get_tree().quit()


func _hide_title() -> void:
	if _hidden:
		return
	_hidden = true
	if game != null and game.hud != null:
		game.hud.visible = true
	queue_free()

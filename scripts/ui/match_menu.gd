extends CanvasLayer
class_name MatchMenu

## Escape / Start opens a local pause menu. A connected world must keep ticking.
var game: GameMode
var _first: Button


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
	_first = _button(col, "RESUME", resume)
	if not game is OnlineMode:
		_button(
			col,
			"RESTART",
			func():
				resume()
				game.start_round()
		)
	_button(col, "LEAVE MATCH", leave)


func _button(parent: Node, label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(320, 60)
	b.pressed.connect(action)
	UITheme.style_button(b)
	parent.add_child(b)
	return b


func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or game.main.has_node("TitleScreen"):
		return
	if (
		(event is InputEventKey and event.keycode == KEY_ESCAPE)
		or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START)
	):
		get_viewport().set_input_as_handled()
		if visible:
			resume()
		else:
			get_tree().paused = not game is OnlineMode
			show()
			_first.grab_focus()


func resume() -> void:
	get_tree().paused = false
	hide()


func leave() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://main.tscn")

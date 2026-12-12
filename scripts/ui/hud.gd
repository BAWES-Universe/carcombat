extends CanvasLayer

## Speed, heat meter, drift flag, control hint. Built in code so the layout is text-diffable.

var car

var _speed: Label
var _heat: ProgressBar
var _heat_label: Label
var _drift: Label

func _ready() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_speed = Label.new()
	_speed.position = Vector2(30, 22)
	_speed.add_theme_font_size_override("font_size", 46)
	_speed.add_theme_color_override("font_color", Color(1.0, 0.95, 0.86))
	_speed.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_speed.add_theme_constant_override("shadow_offset_x", 2)
	_speed.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(_speed)

	_heat_label = Label.new()
	_heat_label.position = Vector2(32, 86)
	_heat_label.text = "HEAT"
	_heat_label.add_theme_font_size_override("font_size", 16)
	_heat_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.3))
	root.add_child(_heat_label)

	_heat = ProgressBar.new()
	_heat.position = Vector2(32, 108)
	_heat.size = Vector2(300, 18)
	_heat.min_value = 0.0
	_heat.max_value = 100.0
	_heat.value = 0.0
	_heat.show_percentage = false

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.border_color = Color(1.0, 0.85, 0.6, 0.35)
	bg.set_border_width_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.52, 0.12)
	_heat.add_theme_stylebox_override("background", bg)
	_heat.add_theme_stylebox_override("fill", fill)
	root.add_child(_heat)

	_drift = Label.new()
	_drift.position = Vector2(32, 136)
	_drift.text = "DRIFT  +HEAT"
	_drift.add_theme_font_size_override("font_size", 22)
	_drift.add_theme_color_override("font_color", Color(1.0, 0.55, 0.15))
	_drift.visible = false
	root.add_child(_drift)

	root.draw.connect(_draw_hints.bind(root))


func _input(event: InputEvent) -> void:
	if visible:
		UITheme.PADS.observe(event)
		$Root.queue_redraw()


## The bare driving sandbox has no weapon rack. Match modes supply their own HUD.
func _draw_hints(root: Control) -> void:
	var keys := []
	for action in ["drive_forward", "drive_back", "jump", "powerslide", "boost"]:
		keys.append(UITheme.action_label(action))
	var labels := ["GAS", "BRAKE", "JUMP / FLIP", "DRIFT", "BOOST"]
	if OS.is_debug_build():
		keys.append("F1")
		labels.append("DEV")
	UITheme.hint_row(root, Vector2(root.size.x / 2.0, root.size.y - 40), keys, labels, UITheme.IVORY, 16)


func _process(_delta: float) -> void:
	if car == null:
		return
	_speed.text = "%d km/h" % int(round(car.speed_kmh))
	_heat.value = car.heat
	_drift.visible = car.drifting

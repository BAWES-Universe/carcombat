extends CanvasLayer

## In-game dev panel (F1). Live-tunes the car, shows telemetry, saves tuning to a text resource
## and screenshots to disk. Everything it writes is a file you can commit and diff.

const TUNING_PATH := "res://config/car_tuning.tres"
const SHOT_DIR := "res://shots"
const TUNING_SCRIPT := preload("res://scripts/tuning/car_tuning.gd")

var car
var tuning
var _panel: PanelContainer
var _rows := {}
var _telemetry: Label
var _status: Label
var _visible := false


func _ready() -> void:
	layer = 10
	tuning = _load_tuning()
	_build_ui()
	_find_car()
	set_visible_panel(false)


func _load_tuning() -> Resource:
	if ResourceLoader.exists(TUNING_PATH):
		var res: Resource = load(TUNING_PATH)
		if res != null:
			return res
	var fresh: Resource = TUNING_SCRIPT.new()
	return fresh


func _find_car() -> void:
	car = get_tree().get_first_node_in_group("car")
	if car and tuning:
		car.apply_tuning(tuning)


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.position = Vector2(-420, 12)
	_panel.custom_minimum_size = Vector2(400, 0)
	add_child(_panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_panel.add_child(box)

	var title := Label.new()
	title.text = "DEV  (F1 toggle)   [ / ] = save / reload"
	title.add_theme_font_size_override("font_size", 14)
	box.add_child(title)

	for prop in TUNING_SCRIPT.editable():
		var row := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = prop
		name_label.custom_minimum_size = Vector2(150, 0)
		name_label.add_theme_font_size_override("font_size", 12)
		row.add_child(name_label)

		var slider := HSlider.new()
		var r: Array = TUNING_SCRIPT.range_for(prop)
		slider.min_value = r[0]
		slider.max_value = r[1]
		slider.step = r[2]
		slider.custom_minimum_size = Vector2(160, 14)
		slider.value = float(tuning.get(prop))
		slider.value_changed.connect(_on_slider_changed.bind(prop))
		row.add_child(slider)

		var value_label := Label.new()
		value_label.text = "%.2f" % float(tuning.get(prop))
		value_label.custom_minimum_size = Vector2(56, 0)
		value_label.add_theme_font_size_override("font_size", 12)
		row.add_child(value_label)

		box.add_child(row)
		_rows[prop] = {"slider": slider, "label": value_label}

	_telemetry = Label.new()
	_telemetry.add_theme_font_size_override("font_size", 12)
	box.add_child(_telemetry)

	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 12)
	_status.add_theme_color_override("font_color", Color(0.6, 0.9, 0.6))
	box.add_child(_status)


func set_visible_panel(v: bool) -> void:
	_visible = v
	_panel.visible = v


func _on_slider_changed(value: float, prop: String) -> void:
	tuning.set(prop, value)
	_rows[prop]["label"].text = "%.2f" % value
	if car:
		car.apply_tuning(tuning)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F1:
				set_visible_panel(not _visible)
			KEY_BRACKETLEFT:
				save_tuning()
			KEY_BRACKETRIGHT:
				reload_tuning()
			KEY_F2:
				screenshot()


func save_tuning() -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://config"))
	var err := ResourceSaver.save(tuning, TUNING_PATH)
	if err == OK:
		_status.text = "saved %s" % TUNING_PATH
		return true
	_status.text = "SAVE FAILED err=%d" % err
	return false


func reload_tuning() -> void:
	if not ResourceLoader.exists(TUNING_PATH):
		_status.text = "no file to reload"
		return
	tuning = load(TUNING_PATH)
	for prop in _rows.keys():
		_rows[prop]["slider"].set_value_no_signal(float(tuning.get(prop)))
		_rows[prop]["label"].text = "%.2f" % float(tuning.get(prop))
	if car:
		car.apply_tuning(tuning)
	_status.text = "reloaded"


func screenshot() -> String:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		_status.text = "screenshot failed"
		return ""
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SHOT_DIR))
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "%s/iter_%s.png" % [SHOT_DIR, stamp]
	var err := img.save_png(path)
	_status.text = "shot %s" % path if err == OK else "shot failed %d" % err
	return path


func _process(_delta: float) -> void:
	if not _visible or car == null:
		return
	_telemetry.text = "%.0f km/h   slip %.1f   heat %.0f   drift %s   wheels %d   air %.2fs   fps %d" % [
		car.speed_kmh, car.slip, car.heat, str(car.drifting), car.grounded_wheels,
		car._air_time, Engine.get_frames_per_second(),
	]

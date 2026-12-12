extends CanvasLayer
class_name SettingsMenu

## Settings menu (#25), opened from the FrontEnd SETTINGS button (replaces the
## "SOON" toast). Graphics quality preset, per-bus volume, key rebinding,
## steer sensitivity / invert-Y. Everything applies live and persists via
## UserSettings (user://settings.cfg). Esc / gamepad B / BACK closes.
##
## Built at a fixed 1600x900 design size and scaled to fit, matching the
## front end's glyph/banner look (HudIcons, Black Ops One) without restyling it.

signal closed

var scene_root: Node   ## main scene node, for live graphics apply (set by FrontEnd)

const DESIGN := Vector2(1600, 900)

var _panel: Control
var _big: Font
var _font: Font
var _quality_btns := {}
var _sliders := {}
var _vol_labels := {}
var _key_btns := {}
var _sens_slider: HSlider
var _sens_label: Label
var _invert_box: Button
var _fps_box: Button
var _capturing := ""   ## action waiting for a keypress, "" = none


func _ready() -> void:
	layer = 30
	_big = HudIcons.display_font()
	_font = ThemeDB.fallback_font
	if not UserSettings._loaded:
		UserSettings.load_settings()
	UserSettings.apply_controls()   # pad labels read the live InputMap (#27)

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.012, 0.008, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	_panel = Control.new()
	_panel.size = DESIGN
	add_child(_panel)
	var bg := Control.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.draw.connect(_draw_bg.bind(bg))
	_panel.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 60)
	margin.add_theme_constant_override("margin_right", 60)
	margin.add_theme_constant_override("margin_top", 128)
	margin.add_theme_constant_override("margin_bottom", 45)
	_panel.add_child(margin)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 50)
	margin.add_child(cols)
	cols.add_child(_build_left())
	cols.add_child(_build_controls())

	_layout()
	get_viewport().size_changed.connect(_layout)
	_refresh_all()
	(_quality_btns[UserSettings.quality] as Button).grab_focus()


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var s := minf(vp.x / (DESIGN.x + 80.0), vp.y / (DESIGN.y + 80.0))
	_panel.scale = Vector2(s, s)
	_panel.position = (vp - DESIGN * s) * 0.5


func _draw_bg(ci: Control) -> void:
	HudIcons.torn_rect(ci, Rect2(Vector2.ZERO, DESIGN), Color(HudIcons.INK, 0.94), 25, 6.0, 26.0)
	HudIcons.banner(ci, Rect2(-16, 34, 720, 92), Color(HudIcons.BLOOD, 0.95), 26, 0.3)
	HudIcons.draw(ci, "gear", Vector2(86, 80), 30.0, HudIcons.BONE)
	HudIcons.text(ci, _big, Vector2(140, 102), "SETTINGS", 64, HudIcons.BONE,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
	HudIcons.text(ci, _font, Vector2(70, DESIGN.y - 24),
		"ESC  back        changes apply instantly and are saved",
		22, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_LEFT, -1, 0)


# ------------------------------------------------------------------ sections

func _build_left() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 560
	col.add_theme_constant_override("separation", 6)

	col.add_child(_heading("GRAPHICS"))
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 14)
	for q in UserSettings.QUALITIES:
		var b := _button(q.to_upper(), 24)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(178, 52)
		b.pressed.connect(_on_quality.bind(q))
		_quality_btns[q] = b
		qrow.add_child(b)
	col.add_child(qrow)
	col.add_child(_note("Performance: no MSAA or glow, lighter arenas.  Cinematic: Forward+ extras.\nArena detail changes apply from the next match."))
	_fps_box = _button("FPS OVERLAY (F3): OFF", 24)
	_fps_box.toggle_mode = true
	_fps_box.custom_minimum_size = Vector2(460, 46)
	_fps_box.toggled.connect(_on_fps)
	col.add_child(_fps_box)

	col.add_child(_heading("AUDIO"))
	for bus in ["Master", "Music", "SFX", "Engine"]:
		var key: String = UserSettings.BUSES[bus][0]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var lab := _label(bus, 26)
		lab.custom_minimum_size.x = 140
		row.add_child(lab)
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 1
		slider.custom_minimum_size = Vector2(280, 40)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value_changed.connect(_on_volume.bind(key))
		slider.drag_ended.connect(func(_changed): UserSettings.save_settings())
		_sliders[key] = slider
		row.add_child(slider)
		var pct := _label("100%", 26)
		pct.custom_minimum_size.x = 104
		_vol_labels[key] = pct
		row.add_child(pct)
		col.add_child(row)

	col.add_child(_heading("STEERING"))
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 16)
	var slab := _label("Sensitivity", 26)
	slab.custom_minimum_size.x = 195
	srow.add_child(slab)
	_sens_slider = HSlider.new()
	_sens_slider.min_value = 50
	_sens_slider.max_value = 200
	_sens_slider.step = 5
	_sens_slider.custom_minimum_size = Vector2(280, 40)
	_sens_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sens_slider.value_changed.connect(_on_sensitivity)
	_sens_slider.drag_ended.connect(func(_changed): UserSettings.save_settings())
	srow.add_child(_sens_slider)
	_sens_label = _label("100%", 26)
	_sens_label.custom_minimum_size.x = 104
	srow.add_child(_sens_label)
	col.add_child(srow)
	_invert_box = _button("INVERT Y (AIR PITCH): OFF", 24)
	_invert_box.toggle_mode = true
	_invert_box.custom_minimum_size = Vector2(460, 52)
	_invert_box.toggled.connect(_on_invert)
	col.add_child(_invert_box)
	col.add_child(_note("Sensitivity scales steer input; invert flips air pitch."))
	return col


func _build_controls() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 680
	col.add_theme_constant_override("separation", 5)
	col.add_child(_heading("CONTROLS"))
	for action in UserSettings.ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var lab := _label(UserSettings.ACTIONS[action][0], 23)
		lab.custom_minimum_size.x = 370
		row.add_child(lab)
		var b := _button("—", 24)
		b.custom_minimum_size = Vector2(260, 42)
		b.pressed.connect(_on_rebind_pressed.bind(action))
		_key_btns[action] = b
		row.add_child(b)
		col.add_child(row)
	col.add_child(_note("Click a binding, then press a key or pad button.\nEsc / B cancels. Mouse bindings unchanged."))
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 20)
	var reset := _button("RESET DEFAULTS", 28)
	reset.custom_minimum_size = Vector2(340, 56)
	reset.pressed.connect(_on_reset)
	brow.add_child(reset)
	var back := _button("BACK", 28)
	back.custom_minimum_size = Vector2(240, 56)
	back.pressed.connect(close)
	brow.add_child(back)
	col.add_child(brow)
	return col


# ------------------------------------------------------------------ handlers

func _on_quality(q: String) -> void:
	UserSettings.quality = q
	UserSettings.save_settings()   # PostFX.quality() reads the file
	UserSettings.apply_graphics(_root())
	_refresh_quality()


func _on_volume(value: float, key: String) -> void:
	UserSettings.volumes[key] = value / 100.0
	UserSettings.apply_audio()
	(_vol_labels[key] as Label).text = "%d%%" % int(value)


func _on_sensitivity(value: float) -> void:
	UserSettings.sensitivity = value / 100.0
	_sens_label.text = "%d%%" % int(value)


func _on_fps(on: bool) -> void:
	UserSettings.show_fps = on
	UserSettings.save_settings()
	_refresh_fps()


func _on_invert(on: bool) -> void:
	UserSettings.invert_y = on
	UserSettings.save_settings()
	_refresh_invert()


func _on_rebind_pressed(action: String) -> void:
	_capturing = action
	_refresh_keys()


func _on_reset() -> void:
	_capturing = ""
	UserSettings.reset_defaults()
	UserSettings.apply_all(_root())
	_refresh_all()


func close() -> void:
	UserSettings.save_settings()
	closed.emit()
	queue_free()


func _root() -> Node:
	return scene_root if scene_root != null else get_tree().current_scene


func _input(event: InputEvent) -> void:
	if _capturing == "":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode
		if code != KEY_ESCAPE and code != 0:
			UserSettings.key_overrides[_capturing] = code
			UserSettings.apply_controls()
			UserSettings.save_settings()
		_capturing = ""
		_refresh_keys()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		# Pad rebind (#27): B cancels, like Esc — it is the menu-back button.
		if event.button_index != JOY_BUTTON_B:
			UserSettings.set_pad_override(_capturing, event.button_index)
			UserSettings.apply_controls()
			UserSettings.save_settings()
		_capturing = ""
		_refresh_keys()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _capturing != "":
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ refresh

func _refresh_all() -> void:
	_refresh_quality()
	for key in _sliders:
		(_sliders[key] as HSlider).value = UserSettings.volumes[key] * 100.0
		(_vol_labels[key] as Label).text = "%d%%" % int(round(UserSettings.volumes[key] * 100.0))
	_sens_slider.value = UserSettings.sensitivity * 100.0
	_sens_label.text = "%d%%" % int(round(UserSettings.sensitivity * 100.0))
	_invert_box.button_pressed = UserSettings.invert_y
	_refresh_invert()
	_refresh_fps()
	_refresh_keys()


func _refresh_fps() -> void:
	_fps_box.set_pressed_no_signal(UserSettings.show_fps)
	_fps_box.text = "FPS OVERLAY (F3): ON" if UserSettings.show_fps else "FPS OVERLAY (F3): OFF"


func _refresh_invert() -> void:
	_invert_box.text = "INVERT Y (AIR PITCH): ON" if UserSettings.invert_y else "INVERT Y (AIR PITCH): OFF"


func _refresh_quality() -> void:
	for q in _quality_btns:
		(_quality_btns[q] as Button).button_pressed = q == UserSettings.quality


func _refresh_keys() -> void:
	for action in _key_btns:
		var b := _key_btns[action] as Button
		b.text = "press a key / pad…" if action == _capturing \
			else "%s  ·  %s" % [UserSettings.key_label(UserSettings.display_key(action)),
				UserSettings.pad_label(action)]


# ------------------------------------------------------------------ styling

func _heading(text: String) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_override("font", _big)
	lab.add_theme_font_size_override("font_size", 40)
	lab.add_theme_color_override("font_color", HudIcons.HOT)
	lab.add_theme_color_override("font_outline_color", HudIcons.INK)
	lab.add_theme_constant_override("outline_size", 6)
	return lab


func _label(text: String, size: int) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_override("font", _font)
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", HudIcons.BONE)
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lab


func _note(text: String) -> Label:
	var lab := _label(text, 19)
	lab.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	# Wrap inside the column so a long hint can't push the panel past its 1600 px design width.
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.custom_minimum_size.x = 400
	return lab


func _button(text: String, size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", _big)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", Color(HudIcons.BONE, 0.85))
	b.add_theme_color_override("font_hover_color", HudIcons.BONE)
	b.add_theme_color_override("font_focus_color", HudIcons.BONE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	for state in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(HudIcons.HOT, 0.9) if state in ["pressed", "focus"] \
			else Color(0.1, 0.07, 0.05, 0.9)
		sb.border_color = Color(HudIcons.BONE, 0.35)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(state, sb)
	b.mouse_entered.connect(b.grab_focus)
	return b

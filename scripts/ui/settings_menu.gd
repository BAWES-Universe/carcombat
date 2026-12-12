extends CanvasLayer
class_name SettingsMenu

## Settings menu (#25), opened from the FrontEnd SETTINGS button (replaces the
## "SOON" toast). Graphics quality preset, per-bus volume, key rebinding,
## steer sensitivity / invert-Y. Everything applies live and persists via
## UserSettings (user://settings.cfg). Esc / gamepad B / BACK closes.
##
## Keep tab stops, drawing and pointer coordinates on one 1600 × 900 canvas.

signal closed

var scene_root: Node   ## main scene node, for live graphics apply (set by FrontEnd)

const DESIGN := Vector2(1600, 900)
const MOUSE_KEYS := {
	"mg_fire": "Left", "rocket_fire": "Right", "special_fire": "Middle",
	"special_next": "Wheel down", "special_prev": "Wheel up",
}

var _panel: Control
var _bg: Control
var _prompts: Button
var _rumble: Button
var _lights: Button
var _hint: Label
var _icons := {}
var _last_style := ""
var _big: Font
var _font: Font
var _quality_btns := {}
var _sliders := {}
var _key_btns := {}
var _steering: HSlider
var _mouse_look: HSlider
var _invert_box: Button
var _invert_mouse: Button
var _fps_box: Button
var _screen: Button
var _motion: Button
var _capturing := ""   ## action waiting for a keypress, "" = none


func _ready() -> void:
	layer = 30
	_big = HudIcons.display_font()
	_font = ThemeDB.fallback_font
	if not UserSettings._loaded:
		UserSettings.load_settings()
	UserSettings.apply_controls()   # pad labels read the live InputMap (#27)

	var dim := ColorRect.new()
	dim.color = UITheme.INK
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
	_bg = bg
	_build_controller_strip()

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 66)
	margin.add_theme_constant_override("margin_right", 66)
	margin.add_theme_constant_override("margin_top", 144)
	margin.add_theme_constant_override("margin_bottom", 45)
	_panel.add_child(margin)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 65)
	margin.add_child(cols)
	cols.add_child(_build_left())
	cols.add_child(_build_controls())

	_layout()
	get_viewport().size_changed.connect(_layout)
	_refresh_all()
	Input.joy_connection_changed.connect(_devices_changed)
	(_quality_btns[UserSettings.quality] as Button).grab_focus()


func _layout() -> void:
	var vp := get_viewport().get_visible_rect().size
	var s := minf(vp.x / DESIGN.x, vp.y / DESIGN.y)
	_panel.scale = Vector2(s, s)
	_panel.position = (vp - DESIGN * s) * 0.5


func _draw_bg(ci: Control) -> void:
	UITheme.fade(ci, Rect2(Vector2.ZERO, DESIGN), Color("192531"), Color("060a12"), false)
	for i in 48:
		var p := Vector2(910 + i * 20, 0)
		ci.draw_line(p, p + Vector2(-400, 900), Color(UITheme.ICE, 0.026), 7, true)
	UITheme.slashes(ci, Vector2(80, 45), 43, 3, UITheme.HOT)
	UITheme.type(ci, Vector2(150, 88), "SETTINGS", 61, UITheme.IVORY, true)
	for y in [128, 834]:
		ci.draw_rect(Rect2(66, y, 1468, 1), Color(UITheme.IVORY, 0.24))
	ci.draw_rect(Rect2(696, 154, 1, 655), Color(UITheme.IVORY, 0.16))
	var key := UITheme.pad_label("B") if UITheme.using_pad() else "ESC"
	UITheme.PADS.draw_key(ci, Vector2(90, 865), key, UITheme.IVORY, 34)
	UITheme.type(ci, Vector2(133, 872), "BACK", 20, UITheme.IVORY)
	UITheme.type(ci, Vector2(1345, 872), "SAVED AUTOMATICALLY", 19, UITheme.SOFT)


# ------------------------------------------------------------------ sections

func _build_controller_strip() -> void:
	_prompts = _button("", 23)
	_rumble = _button("", 23)
	_lights = _button("", 23)
	_prompts.pressed.connect(_cycle_prompts)
	_rumble.pressed.connect(_cycle_rumble)
	_lights.pressed.connect(_toggle_lights)
	var x := 730.0
	for item in [[_prompts, "BUTTON PROMPTS", 324], [_rumble, "RUMBLE", 224], [_lights, "LIGHTBAR", 224]]:
		var title := _label(item[1], 20)
		title.position = Vector2(x, 22)
		title.add_theme_color_override("font_color", UITheme.SOFT)
		_panel.add_child(title)
		var button: Button = item[0]
		button.position = Vector2(x, 51)
		button.size = Vector2(item[2], 54)
		_panel.add_child(button)
		x += item[2] + 16


func _devices_changed(_device: int, _connected: bool) -> void:
	_refresh_controller.call_deferred()


func _cycle_prompts() -> void:
	var styles := UserSettings.PROMPT_STYLES
	UserSettings.prompt_style = styles[(styles.find(UserSettings.prompt_style) + 1) % styles.size()]
	UserSettings.save_settings()
	_refresh_controller()


func _cycle_rumble() -> void:
	var steps := [1.0, 0.65, 0.3, 0.0]
	UserSettings.rumble = steps[(steps.find(UserSettings.rumble) + 1) % steps.size()]
	UserSettings.save_settings()
	for id in Input.get_connected_joypads():
		if UserSettings.rumble > 0:
			Input.start_joy_vibration(id, UserSettings.rumble * 0.4, UserSettings.rumble * 0.6, 0.14)
		else:
			Input.stop_joy_vibration(id)
	_refresh_controller()


func _toggle_lights() -> void:
	UserSettings.pad_light = not UserSettings.pad_light
	UserSettings.save_settings()
	_refresh_controller()


func _refresh_controller() -> void:
	var style := UserSettings.prompt_style.to_upper()
	if style == "AUTO" and not Input.get_connected_joypads().is_empty():
		style += " / PS" if UITheme.PADS.is_playstation() else " / ABXY"
	_prompts.text = style
	_rumble.text = "%d%%" % roundi(UserSettings.rumble * 100.0) if UserSettings.rumble > 0 else "OFF"
	_lights.text = "ON" if UserSettings.pad_light else "OFF"
	_bg.queue_redraw()
	_refresh_keys()


func _build_left() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 560
	col.add_theme_constant_override("separation", 7)

	col.add_child(_heading("GRAPHICS"))
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 14)
	for q in UserSettings.QUALITIES:
		var b := _button(q.to_upper(), 22)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(190, 48)
		b.pressed.connect(_on_quality.bind(q))
		_quality_btns[q] = b
		qrow.add_child(b)
	col.add_child(qrow)
	col.add_child(_note("Arena detail changes apply from the next match."))
	var display := HBoxContainer.new()
	col.add_child(display)
	_screen = _button("", 21)
	_screen.custom_minimum_size = Vector2(185, 46)
	_screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_screen.pressed.connect(_toggle_screen)
	display.add_child(_screen)
	_fps_box = _button("", 21)
	_fps_box.toggle_mode = true
	_fps_box.custom_minimum_size = Vector2(172, 46)
	_fps_box.toggled.connect(_on_fps)
	display.add_child(_fps_box)
	_motion = _button("", 21)
	_motion.toggle_mode = true
	_motion.custom_minimum_size = Vector2(205, 46)
	_motion.toggled.connect(_on_motion)
	_motion.tooltip_text = "Reduce motion to switch off camera shake, speed lines and speed zoom."
	display.add_child(_motion)

	col.add_child(_heading("AUDIO"))
	for bus in ["Master", "Music", "SFX", "Engine"]:
		var key: String = UserSettings.BUSES[bus][0]
		_sliders[key] = _slider_row(col, bus, 0, 100, 1, _on_volume.bind(key))

	col.add_child(_heading("DRIVING + CAMERA"))
	_steering = _slider_row(col, "Steering", 50, 200, 5, _on_sensitivity)
	_mouse_look = _slider_row(col, "Mouse look", 20, 300, 5, _on_mouse_look)
	var axes := HBoxContainer.new()
	axes.add_theme_constant_override("separation", 14)
	col.add_child(axes)
	_invert_box = _button("", 22)
	_invert_mouse = _button("", 22)
	for button in [_invert_box, _invert_mouse]:
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(282, 46)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		axes.add_child(button)
	_invert_box.toggled.connect(_on_invert)
	_invert_mouse.toggled.connect(_on_mouse_invert)
	col.add_child(_note("V   Center view     •     Wheel   Cycle     •     Hold Alt   Cursor"))
	return col


func _slider_row(col: VBoxContainer, text: String, low: int, high: int, step: int, changed: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var label := _label(text, 25)
	label.custom_minimum_size.x = 145
	row.add_child(label)
	var slider := _slider()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size = Vector2(318, 40)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(changed)
	slider.drag_ended.connect(func(_changed): UserSettings.save_settings())
	row.add_child(slider)
	var pct := _label("%d%%" % low, 26)
	pct.custom_minimum_size.x = 104
	slider.value_changed.connect(func(value: float): pct.text = "%d%%" % int(value))
	row.add_child(pct)
	col.add_child(row)
	return slider


func _build_controls() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 680
	col.add_theme_constant_override("separation", 4)
	var legends := HBoxContainer.new()
	var title := _heading("CONTROLS")
	title.custom_minimum_size.x = 418
	legends.add_child(title)
	for text in ["KEYS + MOUSE", "CONTROLLER"]:
		var legend := _label(text, 19)
		legend.add_theme_color_override("font_color", UITheme.SOFT)
		legend.custom_minimum_size.x = 188
		legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		legends.add_child(legend)
	col.add_child(legends)
	for action in UserSettings.ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var lab := _label(UserSettings.ACTIONS[action][0], 24)
		lab.custom_minimum_size.x = 406
		row.add_child(lab)
		var b := _button("", 21)
		b.custom_minimum_size = Vector2(382, 38)
		var prompt := Control.new()
		prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prompt.draw.connect(_draw_binding.bind(prompt, action))
		b.add_child(prompt)
		_icons[action] = prompt
		b.pressed.connect(_on_rebind_pressed.bind(action))
		_key_btns[action] = b
		row.add_child(b)
		col.add_child(row)
	_hint = _note("")
	col.add_child(_hint)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 20)
	var reset := _button("RESET DEFAULTS", 28)
	reset.custom_minimum_size = Vector2(392, 56)
	reset.pressed.connect(_on_reset)
	brow.add_child(reset)
	var back := _button("BACK", 28)
	back.custom_minimum_size = Vector2(392, 56)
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


func _on_sensitivity(value: float) -> void:
	UserSettings.sensitivity = value / 100.0


func _on_mouse_look(value: float) -> void:
	UserSettings.mouse_sensitivity = value / 100.0


func _toggle_screen() -> void:
	UserSettings.fullscreen = not UserSettings.fullscreen
	UserSettings.apply_window()
	UserSettings.save_settings()
	_refresh_fps()


func _on_fps(on: bool) -> void:
	UserSettings.show_fps = on
	UserSettings.save_settings()
	_refresh_fps()


func _on_motion(on: bool) -> void:
	UserSettings.reduced_motion = on
	UserSettings.save_settings()
	_refresh_fps()


func _on_invert(on: bool) -> void:
	UserSettings.invert_y = on
	UserSettings.save_settings()
	_refresh_invert()


func _on_mouse_invert(on: bool) -> void:
	UserSettings.mouse_invert_y = on
	UserSettings.save_settings()
	_refresh_invert()


func _on_rebind_pressed(action: String) -> void:
	_capturing = action
	_refresh_keys()


func _binding_text(action: String) -> String:
	var code := UserSettings.display_key(action)
	var key := UserSettings.key_label(code)
	if not MOUSE_KEYS.has(action):
		return key
	return "%s   /   %s" % [key, MOUSE_KEYS[action]] if code > 0 else MOUSE_KEYS[action]


func _draw_binding(ci: Control, action: String) -> void:
	if _capturing == action:
		return
	var key := _binding_text(action)
	var label := UITheme.pad_label(UserSettings.pad_label(action))
	var mid := ci.size * 0.5
	var px := 24 if key.length() <= 8 else 19
	ci.draw_string(_big, Vector2(8, mid.y + px * 0.35), key, HORIZONTAL_ALIGNMENT_CENTER, mid.x - 16, px, UITheme.IVORY)
	ci.draw_line(mid - Vector2(0, 11), mid + Vector2(0, 11), Color(UITheme.SOFT, 0.45))
	UITheme.PADS.draw_key(ci, Vector2(mid.x * 1.49, mid.y), label, UITheme.IVORY, 30)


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
	if event is InputEventJoypadButton or event is InputEventKey:
		UITheme.PADS.observe(event)
		var style := UITheme.pad_label("A") if UITheme.using_pad() else "ENTER"
		if style != _last_style:
			_last_style = style
			_refresh_controller()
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
		if event.button_index in OnlineUpgrades.PAD_BUTTONS or event.button_index in [JOY_BUTTON_RIGHT_STICK, JOY_BUTTON_START, JOY_BUTTON_GUIDE]:
			_hint.text = "Reserved for upgrades, camera or menu. Choose another."
			get_viewport().set_input_as_handled()
			return
		if event.button_index != JOY_BUTTON_B:
			if not _bind_button(_capturing, event.button_index):
				_hint.text = "Already assigned. Choose a free button."
				get_viewport().set_input_as_handled()
				return
			UserSettings.apply_controls()
			UserSettings.save_settings()
		_capturing = ""
		_refresh_keys()
		get_viewport().set_input_as_handled()


## Trade button assignments so a remap never gives one press two effects.
## An axis with no digital binding has nothing to trade.
func _bind_button(action: String, button: int) -> bool:
	var bindings := UserSettings.PAD_DEFAULTS.duplicate()
	bindings.merge(UserSettings.pad_overrides, true)
	var old: int = bindings.get(action, -1)
	for other in bindings:
		if other != action and bindings[other] == button:
			if old < 0:
				return false
			UserSettings.pad_overrides[other] = old
			break
	UserSettings.set_pad_override(action, button)
	return true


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
	_steering.value = UserSettings.sensitivity * 100.0
	_mouse_look.value = UserSettings.mouse_sensitivity * 100.0
	_invert_box.set_pressed_no_signal(UserSettings.invert_y)
	_invert_mouse.set_pressed_no_signal(UserSettings.mouse_invert_y)
	_refresh_invert()
	_refresh_fps()
	_refresh_controller()


func _refresh_fps() -> void:
	_fps_box.set_pressed_no_signal(UserSettings.show_fps)
	_motion.set_pressed_no_signal(UserSettings.reduced_motion)
	_motion.text = "MOTION LOW" if UserSettings.reduced_motion else "MOTION FULL"
	_screen.text = "FULLSCREEN" if UserSettings.fullscreen else "WINDOWED"
	_fps_box.text = "FPS (F3)   ON" if UserSettings.show_fps else "FPS (F3)   OFF"


func _refresh_invert() -> void:
	_invert_box.text = "AIR Y    INVERTED" if UserSettings.invert_y else "AIR Y    NORMAL"
	_invert_mouse.text = "MOUSE Y    INVERTED" if UserSettings.mouse_invert_y else "MOUSE Y    NORMAL"


func _refresh_quality() -> void:
	for q in _quality_btns:
		(_quality_btns[q] as Button).button_pressed = q == UserSettings.quality


func _refresh_keys() -> void:
	if _capturing.is_empty():
		_hint.text = "Select a row to rebind. Used buttons swap."
	else:
		_hint.text = "Press a key or button. Esc / %s cancels." % UITheme.pad_label("B")
	for action in _key_btns:
		var b := _key_btns[action] as Button
		b.text = "PRESS A BUTTON" if action == _capturing else ""
		b.accessibility_name = "%s   %s   %s" % [UserSettings.ACTIONS[action][0],
			_binding_text(action), UITheme.pad_label(UserSettings.pad_label(action))]
		_icons[action].queue_redraw()


# ------------------------------------------------------------------ styling

func _heading(text: String) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_override("font", _big)
	lab.add_theme_font_size_override("font_size", 35)
	lab.add_theme_color_override("font_color", UITheme.ICE)
	return lab


func _label(text: String, size: int) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_override("font", _font)
	lab.add_theme_font_size_override("font_size", size)
	lab.add_theme_color_override("font_color", UITheme.IVORY)
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lab


func _note(text: String) -> Label:
	var lab := _label(text, 20)
	lab.add_theme_color_override("font_color", UITheme.SOFT)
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
	b.add_theme_color_override("font_color", UITheme.IVORY)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("213347")
		box.border_color = Color("455d75")
		box.border_width_bottom = 1
		if state == "focus":
			# Transparent centre keeps toggle state and pad glyphs visible.
			box.draw_center = false
			box.border_color = UITheme.GOLD
			box.set_border_width_all(3)
		elif "pressed" in state:
			box.bg_color = UITheme.HOT
			box.border_color = UITheme.GOLD
		elif state == "hover":
			box.bg_color = Color("34516b")
		b.add_theme_stylebox_override(state, box)
		if state != "normal":
			b.add_theme_color_override("font_" + state + "_color", UITheme.INK if "pressed" in state else UITheme.IVORY)
	b.mouse_entered.connect(b.grab_focus)
	return b


func _slider() -> HSlider:
	var slider := HSlider.new()
	for state in ["slider", "grabber_area", "grabber_area_highlight", "focus"]:
		var bar := StyleBoxFlat.new()
		if state == "focus":
			bar.draw_center = false
			bar.border_color = UITheme.GOLD
			bar.set_border_width_all(2)
			bar.set_expand_margin_all(3)
		else:
			bar.set_content_margin_all(5)
			bar.bg_color = Color("27394e") if state == "slider" else UITheme.ICE
			if state == "grabber_area_highlight":
				bar.bg_color = UITheme.GOLD
		slider.add_theme_stylebox_override(state, bar)
	slider.mouse_entered.connect(slider.grab_focus)
	return slider

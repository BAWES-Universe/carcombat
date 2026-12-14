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

const SUPPORT := preload("res://scripts/ui/support_panel.gd")
var _support: SUPPORT
var _support_button: Button
var _reset: Button
var _reset_until := 0
var _slider_dirty := false

const DESIGN := Vector2(1600, 900)
var _tabs: Array[Button] = []
var _seat := 0
var _preview_id := -1
var _pads: Array[Button] = []
var _share: Button
var _desktop: Label
var _tab := 0
var _modal: Control
var _axis_held := {}
var _warning := ""
var _confirmation: Array = []
var _confirmed_at := 0
var _stick_look: HSlider
var _invert_stick: Button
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
var _foliage: Button
var _terrain: Button
var _sliders := {}
var _key_btns := {}
var _steering: HSlider
var _mouse_look: HSlider
var _invert_box: Button
var _invert_mouse: Button
var _fps_box: Button
var _screen: Button
var _motion: Button
var _voices: Button
var _captions: Button
var _capturing := ""   ## action waiting for a keypress, "" = none


func _ready() -> void:
	# Godot does not guarantee drawing order between equal CanvasLayers.
	var host := get_parent() as CanvasLayer
	layer = maxi(30, host.layer + 1) if host else 30
	_big = HudIcons.display_font()
	_font = ThemeDB.fallback_font
	if not UserSettings._loaded:
		UserSettings.load_settings()
	UserSettings.apply_controls()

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
	# The empty top margin overlaps Display, Prompts, Rumble and Lights.
	# Only its children should receive pointer input.
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 66)
	margin.add_theme_constant_override("margin_right", 66)
	margin.add_theme_constant_override("margin_top", 144)
	margin.add_theme_constant_override("margin_bottom", 84)
	_panel.add_child(margin)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 65)
	margin.add_child(cols)
	cols.add_child(_build_left())
	cols.add_child(_build_controls())
	_modal = Control.new()
	_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal.draw.connect(_draw_capture)
	_modal.hide()
	_panel.add_child(_modal)

	for button in _quality_btns.values():
		button.focus_neighbor_top = _support_button.get_path()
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
	if _support:
		_support.scale = _panel.scale
		_support.position = _panel.position


func _open_support() -> void:
	if not _support:
		_support = SUPPORT.new()
		_support.size = DESIGN
		_support.scene_root = _root()
		_support.closed.connect(_close_support)
		add_child(_support)
		_layout()
	_panel.hide()
	_support.open()


func _close_support() -> void:
	_support.hide()
	_panel.show()
	_refresh_all()
	_support_button.grab_focus()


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
	var failed := UserSettings.save_error != OK
	UITheme.type(ci, Vector2(1310, 872), "SAVE FAILED" if failed else "SAVED AUTOMATICALLY",
		19, UITheme.HOT if failed else UITheme.SOFT)
	var prev := UITheme.pad_label("LB") if UITheme.using_pad() else "PGUP"
	var next := UITheme.pad_label("RB") if UITheme.using_pad() else "PGDN"
	UITheme.PADS.draw_key(ci, Vector2(631, 865), prev, UITheme.IVORY, 32)
	UITheme.PADS.draw_key(ci, Vector2(711, 865), next, UITheme.IVORY, 32)
	UITheme.type(ci, Vector2(766, 872), "CONTROL TABS", 20, UITheme.IVORY)


# ------------------------------------------------------------------ sections

func _build_controller_strip() -> void:
	_support_button = _button("DISPLAY + SUPPORT", 23)
	_support_button.pressed.connect(_open_support)
	_prompts = _button("", 23)
	_rumble = _button("", 23)
	_lights = _button("", 23)
	_prompts.pressed.connect(_cycle_prompts)
	_rumble.pressed.connect(_cycle_rumble)
	_lights.pressed.connect(_toggle_lights)
	var x := 432.0
	var notice := SUPPORT.DIAG.interrupted
	for item in [[_support_button, "SESSION INTERRUPTED" if notice else "QUICK SETUP", 282],
			[_prompts, "BUTTON PROMPTS", 324], [_rumble, "RUMBLE", 224], [_lights, "LIGHTBAR", 224]]:
		var title := _label(item[1], 20)
		title.position = Vector2(x, 22)
		title.add_theme_color_override("font_color", UITheme.GOLD if notice and item[0] == _support_button else UITheme.SOFT)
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
	if _seat == 1 and UITheme.PADS.second_device() >= 0:
		UserSettings.p2_prompt_style = styles[(styles.find(UserSettings.p2_prompt_style) + 1) % styles.size()]
	else:
		UserSettings.prompt_style = styles[(styles.find(UserSettings.prompt_style) + 1) % styles.size()]
	_save()
	_refresh_controller()


func _cycle_rumble() -> void:
	var steps := [1.0, 0.65, 0.3, 0.0]
	UserSettings.rumble = steps[(steps.find(UserSettings.rumble) + 1) % steps.size()]
	_save()
	for id in Input.get_connected_joypads():
		if UserSettings.rumble > 0:
			Input.start_joy_vibration(id, UserSettings.rumble * 0.4, UserSettings.rumble * 0.6, 0.14)
		else:
			Input.stop_joy_vibration(id)
	_refresh_controller()


func _toggle_lights() -> void:
	UserSettings.pad_light = not UserSettings.pad_light
	_save()
	_refresh_controller()


func _refresh_controller() -> void:
	var two := UITheme.PADS.second_device() >= 0
	var style := (UserSettings.p2_prompt_style if _seat and two else UserSettings.prompt_style).to_upper()
	if style == "AUTO" and not Input.get_connected_joypads().is_empty():
		style += " / PS" if UITheme.PADS.is_playstation(_preview_device()) else " / ABXY"
	_prompts.text = ("P%d    " % (_seat + 1) if two else "") + style
	_rumble.text = "%d%%" % roundi(UserSettings.rumble * 100.0) if UserSettings.rumble > 0 else "OFF"
	_lights.text = "ON" if UserSettings.pad_light else "OFF"
	_bg.queue_redraw()
	_refresh_keys()


func _build_left() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 560
	col.add_theme_constant_override("separation", 5)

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
	var detail := HBoxContainer.new()
	detail.add_theme_constant_override("separation", 12)
	col.add_child(detail)
	_foliage = _button("", 21)
	_terrain = _button("", 21)
	for b in [_foliage, _terrain]:
		b.custom_minimum_size = Vector2(224, 42)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "Royale detail from the next match. Auto follows the graphics preset."
		detail.add_child(b)
	# A wrapping help note reserves 400 px, pushing Back past the viewport.
	var timing := _label("Next match", 19)
	timing.add_theme_color_override("font_color", UITheme.SOFT)
	detail.add_child(timing)
	_foliage.pressed.connect(_cycle_detail.bind(true))
	_terrain.pressed.connect(_cycle_detail.bind(false))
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

	var audio := HBoxContainer.new()
	audio.add_theme_constant_override("separation", 12)
	audio.add_child(_heading("AUDIO"))
	_voices = _button("", 19)
	_captions = _button("", 19)
	for button in [_voices, _captions]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		audio.add_child(button)
	_voices.toggled.connect(_on_driver_audio.unbind(1))
	_captions.toggled.connect(_on_driver_audio.unbind(1))
	col.add_child(audio)
	for bus in ["Master", "Music", "SFX", "Engine"]:
		var key: String = UserSettings.BUSES[bus][0]
		_sliders[key] = _slider_row(col, bus, 0, 100, 1, _on_volume.bind(key))

	col.add_child(_heading("DRIVING + CAMERA"))
	_steering = _slider_row(col, "Steering", 50, 200, 5, _on_sensitivity)
	_mouse_look = _slider_row(col, "Mouse look", 20, 300, 5, _on_mouse_look)
	_stick_look = _slider_row(col, "Stick look", 20, 300, 5, _on_stick_look)
	var axes := HBoxContainer.new()
	axes.add_theme_constant_override("separation", 14)
	col.add_child(axes)
	_invert_box = _button("", 19)
	_invert_mouse = _button("", 19)
	_invert_stick = _button("", 19)
	for button in [_invert_box, _invert_mouse, _invert_stick]:
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(185, 46)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		axes.add_child(button)
	_invert_box.toggled.connect(_on_invert)
	_invert_mouse.toggled.connect(_on_mouse_invert)
	_invert_stick.toggled.connect(_on_stick_invert)
	return col


func _slider_row(col: VBoxContainer, text: String, low: int, high: int, step: int, changed: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var label := _label(text, 25)
	label.custom_minimum_size.x = 145
	row.add_child(label)
	var slider := _slider()
	slider.accessibility_name = text
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.custom_minimum_size = Vector2(318, 37)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(changed)
	slider.value_changed.connect(func(_next): _slider_dirty = true)
	slider.drag_ended.connect(_flush_slider.unbind(1))
	slider.focus_exited.connect(_flush_slider)
	row.add_child(slider)
	var pct := _label("%d%%" % low, 26)
	pct.custom_minimum_size.x = 104
	slider.value_changed.connect(func(value: float): pct.text = "%d%%" % int(value))
	row.add_child(pct)
	col.add_child(row)
	return slider


func _build_controls() -> VBoxContainer:
	var col := VBoxContainer.new()
	col.custom_minimum_size.x = 800
	col.add_theme_constant_override("separation", 4)
	var tabs := HBoxContainer.new()
	col.add_child(tabs)
	for i in UserSettings.TABS.size():
		var tab := _button(UserSettings.TABS[i], 24)
		tab.toggle_mode = true
		tab.custom_minimum_size.y = 46
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_select_tab.bind(i))
		tabs.add_child(tab)
		_tabs.append(tab)
	var legends := HBoxContainer.new()
	legends.add_theme_constant_override("separation", 0)
	col.add_child(legends)
	var title := _label("ACTION", 19)
	title.add_theme_color_override("font_color", UITheme.SOFT)
	title.custom_minimum_size.x = 200
	legends.add_child(title)
	var link := Control.new()
	link.custom_minimum_size.x = 200
	legends.add_child(link)
	_share = _button("USE P1 LAYOUT", 18)
	_share.set_anchors_preset(Control.PRESET_FULL_RECT)
	_share.pressed.connect(_use_p1)
	link.add_child(_share)
	_desktop = _label("KEYS + MOUSE", 19)
	_desktop.add_theme_color_override("font_color", UITheme.SOFT)
	_desktop.custom_minimum_size.x = 200
	_desktop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legends.add_child(_desktop)
	for i in 2:
		var pad := _button("PAD P%d" % (i + 1), 19)
		pad.toggle_mode = true
		pad.custom_minimum_size = Vector2(100, 34)
		pad.pressed.connect(_select_seat.bind(i))
		_pads.append(pad)
		legends.add_child(pad)
	for action in UserSettings.ACTIONS:
		var b := _button("", 21)
		b.custom_minimum_size = Vector2(800, 38)
		var prompt := Control.new()
		prompt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		prompt.draw.connect(_draw_binding.bind(prompt, action))
		b.add_child(prompt)
		_icons[action] = prompt
		b.pressed.connect(_on_rebind_pressed.bind(action))
		_key_btns[action] = b
		col.add_child(b)
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(gap)
	_hint = _note("")
	_hint.custom_minimum_size.y = 32
	col.add_child(_hint)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 16)
	_reset = _button("RESET DEFAULTS", 28)
	_reset.custom_minimum_size = Vector2(392, 52)
	_reset.pressed.connect(_request_reset)
	_reset.focus_exited.connect(_disarm_reset)
	brow.add_child(_reset)
	var back := _button("BACK", 28)
	back.name = "SettingsBack"
	back.custom_minimum_size = Vector2(392, 52)
	back.pressed.connect(close)
	brow.add_child(back)
	col.add_child(brow)
	_select_tab(0)
	return col


func _select_seat(index: int) -> void:
	_seat = index
	_refresh_controller()


func _use_p1() -> void:
	UserSettings.p2_layout.clear()
	UserSettings.apply_controls()
	_save()
	_refresh_keys()
	_pads[1].grab_focus()


func _select_tab(index: int) -> void:
	_tab = index
	for i in _tabs.size():
		_tabs[i].set_pressed_no_signal(i == _tab)
	for action in _key_btns:
		var button: Button = _key_btns[action]
		button.visible = UserSettings.ACTIONS[action][3] == _tab
		button.custom_minimum_size.y = [47, 62, 38, 53][_tab]
	_refresh_keys()


# ------------------------------------------------------------------ handlers

func _on_quality(q: String) -> void:
	UserSettings.quality = q
	_save()   # PostFX.quality() reads the file
	UserSettings.apply_graphics(_root())
	_refresh_quality()


func _on_volume(value: float, key: String) -> void:
	UserSettings.volumes[key] = value / 100.0
	UserSettings.apply_audio()


func _on_driver_audio() -> void:
	UserSettings.driver_voices = _voices.button_pressed
	UserSettings.driver_captions = _captions.button_pressed
	_save()
	_refresh_driver_audio()


func _refresh_driver_audio() -> void:
	_voices.set_pressed_no_signal(UserSettings.driver_voices)
	_captions.set_pressed_no_signal(UserSettings.driver_captions)
	_voices.text = "VOICES  ON" if UserSettings.driver_voices else "VOICES  OFF"
	_captions.text = "CAPTIONS  ON" if UserSettings.driver_captions else "CAPTIONS  OFF"


func _on_sensitivity(value: float) -> void:
	UserSettings.sensitivity = value / 100.0


func _on_mouse_look(value: float) -> void:
	UserSettings.mouse_sensitivity = value / 100.0


func _on_stick_look(value: float) -> void:
	UserSettings.stick_sensitivity = value / 100.0


func _on_stick_invert(on: bool) -> void:
	UserSettings.stick_invert_y = on
	_save()
	_refresh_invert()


func _toggle_screen() -> void:
	UserSettings.fullscreen = not UserSettings.fullscreen
	UserSettings.apply_window()
	_save()
	_refresh_fps()


func _on_fps(on: bool) -> void:
	UserSettings.show_fps = on
	_save()
	_refresh_fps()


func _on_motion(on: bool) -> void:
	UserSettings.reduced_motion = on
	_save()
	_refresh_fps()


func _on_invert(on: bool) -> void:
	UserSettings.invert_y = on
	_save()
	_refresh_invert()


func _on_mouse_invert(on: bool) -> void:
	UserSettings.mouse_invert_y = on
	_save()
	_refresh_invert()


func _on_rebind_pressed(action: String) -> void:
	_capturing = action
	_confirmation = []
	_axis_held.clear()
	for id in Input.get_connected_joypads():
		for axis in range(JOY_AXIS_TRIGGER_RIGHT + 1):
			if absf(Input.get_joy_axis(id, axis)) > 0.3:
				_axis_held[Vector2i(id, axis)] = true
	_capture_message("")
	_modal.show()


func _capture_message(message: String) -> void:
	_warning = message
	_modal.queue_redraw()


func _finish_capture() -> void:
	_modal.hide()
	_capturing = ""
	_refresh_keys()


func _draw_capture() -> void:
	if _capturing.is_empty():
		return
	_modal.draw_rect(Rect2(Vector2.ZERO, DESIGN), Color(UITheme.INK, 0.86))
	UITheme.plate(_modal, Rect2(354, 292, 892, 316), UITheme.ICE, 20)
	UITheme.plate(_modal, Rect2(356, 294, 888, 312), Color("14283d"), 19)
	UITheme.slashes(_modal, Vector2(415, 330), 30, 3, UITheme.HOT)
	UITheme.type(_modal, Vector2(468, 355), "P%d   /   %s" % [_seat + 1, UserSettings.ACTIONS[_capturing][0].to_upper()],
		36, UITheme.IVORY, true)
	var ask := "Press a key or button, scroll, or move a stick or trigger."
	if _seat == 1:
		ask = "Press a pad button, move a stick or squeeze a trigger."
	UITheme.type(_modal, Vector2(405, 412), ask, 25, UITheme.ICE)
	var text := "Press the current binding twice to clear it." if _warning.is_empty() else _warning
	UITheme.type(_modal, Vector2(405, 463), text, 22, UITheme.SOFT if _warning.is_empty() else UITheme.GOLD)
	_modal.draw_line(Vector2(406, 502), Vector2(1194, 502), Color(UITheme.SOFT, 0.3))
	UITheme.PADS.draw_key(_modal, Vector2(444, 553), "ESC", UITheme.IVORY, 34)
	UITheme.PADS.draw_key(_modal, Vector2(551, 553), UITheme.pad_label("START"), UITheme.IVORY, 34)
	UITheme.type(_modal, Vector2(632, 561), "CANCEL", 23, UITheme.IVORY)


func _draw_binding(ci: Control, action: String) -> void:
	var key := UserSettings.keyboard_label(action).to_upper()
	var label := UITheme.pad_label(UserSettings.pad_label(action, _seat), _preview_id)
	var y := ci.size.y * 0.5
	UITheme.type(ci, Vector2(18, y + 8), UserSettings.ACTIONS[action][0], 23, UITheme.IVORY)
	ci.draw_line(Vector2(600, y - 11), Vector2(600, y + 11), Color(UITheme.SOFT, 0.45))
	var px := 24 if key.length() <= 8 else 19
	var key_color := UITheme.ICE if UserSettings.key_overrides.has(action) else UITheme.IVORY
	if _seat == 0:
		ci.draw_string(_big, Vector2(403, y + px * 0.35), key, HORIZONTAL_ALIGNMENT_CENTER, 194, px, key_color)
	if label == "—":
		UITheme.type(ci, Vector2(688, y + 8), label, 23, UITheme.SOFT)
	else:
		var changed := UserSettings.pad_overrides.has(action) if _seat == 0 else (
			UserSettings.pad_code(action, 1) != UserSettings.pad_code(action))
		var tint := UITheme.ICE if changed else UITheme.IVORY
		UITheme.PADS.draw_key(ci, Vector2(700, y), label, tint, 30 if _tab == 2 else 36)


func _flush_slider() -> void:
	if _slider_dirty:
		_save()


func _save() -> void:
	_slider_dirty = false
	UserSettings.save_settings()
	_bg.queue_redraw()


func _request_reset() -> void:
	if _reset_until > Time.get_ticks_msec():
		_disarm_reset()
		_on_reset()
		return
	_reset_until = Time.get_ticks_msec() + 5000
	_reset.text = "PRESS AGAIN TO RESET"
	get_tree().create_timer(5, true, false, true).timeout.connect(_expire_reset.bind(_reset_until))


func _expire_reset(expires: int) -> void:
	if _reset_until == expires:
		_disarm_reset()


func _disarm_reset() -> void:
	_reset_until = 0
	_reset.text = "RESET DEFAULTS"


func _on_reset() -> void:
	_capturing = ""
	UserSettings.reset_defaults()
	UserSettings.apply_all(_root())
	_refresh_all()


func close() -> void:
	_save()
	hide()
	closed.emit()
	queue_free()


func _root() -> Node:
	return scene_root if scene_root != null else get_tree().current_scene


func _input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo():
		UITheme.PADS.observe(event)
		var style := UITheme.pad_label("A") if UITheme.using_pad() else "ENTER"
		if style != _last_style:
			_last_style = style
			_refresh_controller()
	if _support and _support.visible:
		if event.is_action_pressed("ui_cancel"):
			_close_support()
			get_viewport().set_input_as_handled()
		return
	if _capturing.is_empty():
		var step := 0
		if event is InputEventJoypadButton and event.pressed:
			step = int(event.button_index == JOY_BUTTON_RIGHT_SHOULDER) - int(event.button_index == JOY_BUTTON_LEFT_SHOULDER)
		elif event is InputEventKey and event.pressed and not event.echo:
			step = int(event.keycode == KEY_PAGEDOWN) - int(event.keycode == KEY_PAGEUP)
		if step != 0:
			_select_tab(posmod(_tab + step, _tabs.size()))
			_tabs[_tab].grab_focus()
			get_viewport().set_input_as_handled()
		return
	# Consume the entire modal event stream, including movement. This prevents
	# wheel assignments and D-pad taps from also changing focus underneath.
	get_viewport().set_input_as_handled()
	if event is InputEventJoypadMotion:
		var key := Vector2i(event.device, event.axis)
		if absf(event.axis_value) < 0.3:
			_axis_held.erase(key)
		elif absf(event.axis_value) > 0.75 and not _axis_held.has(key) and event.axis <= JOY_AXIS_TRIGGER_RIGHT:
			_axis_held[key] = true
			_bind(true, UserSettings.AXIS + 2 * event.axis + int(event.axis_value > 0))
	elif not event.is_pressed() or event.is_echo():
		return
	elif event is InputEventKey:
		var code: int = event.physical_keycode
		if event.keycode == KEY_ESCAPE or code == KEY_ESCAPE:
			_finish_capture()
		elif code in UserSettings.RESERVED_KEYS or event.keycode in UserSettings.RESERVED_KEYS:
			_capture_message("Reserved shortcut. Choose another key.")
		elif code != 0:
			_bind(false, code)
	elif event is InputEventMouseButton and UserSettings.MOUSE_NAMES.has(event.button_index):
		_bind(false, -event.button_index)
	elif event is InputEventJoypadButton:
		if event.button_index == JOY_BUTTON_START:
			_finish_capture()
		elif event.button_index not in UserSettings.RESERVED_PAD:
			_bind(true, event.button_index)


func _bind(pad: bool, code: int) -> void:
	if _seat == 1 and not pad:
		_capture_message("Keyboard and mouse belong to P1.")
		return
	var old := UserSettings.pad_code(_capturing, _seat) if pad else UserSettings.display_key(_capturing)
	var other := UserSettings.conflict(_capturing, pad, code, _seat)
	var linked := not pad and UserSettings.PITCH_LINK.has(_capturing) and not UserSettings.key_overrides.has(_capturing)
	var empty := -1 if pad else 0
	if not pad and (not UserSettings.allows_key(_capturing, code)
			or (other != "" and not UserSettings.allows_key(other, old))):
		_capture_message("The wheel needs a tap action. Use a different key or button.")
		return
	# If there's no old key to trade, require an explicit second press.
	if _confirmation != [pad, code]:
		_confirmation = [pad, code]
		_confirmed_at = Time.get_ticks_msec()
		if old == code:
			_capture_message("Press again to clear this binding.")
			return
		if other != "" and (old == empty or linked):
			_capture_message("Press again to take this binding from " + UserSettings.ACTIONS[other][0] + ".")
			return
	elif not pad and -code >= MOUSE_BUTTON_WHEEL_UP and -code <= MOUSE_BUTTON_WHEEL_RIGHT \
			and Time.get_ticks_msec() - _confirmed_at < 300:
		return  # a free-spinning wheel emits many notches per deliberate scroll
	var action := _capturing
	UserSettings.rebind(action, pad, empty if code == old else code, _seat)
	UserSettings.apply_controls()
	_save()
	_finish_capture()
	if other != "" and old != empty and not linked:
		_hint.text = "Swapped %s and %s." % [UserSettings.ACTIONS[action][0], UserSettings.ACTIONS[other][0]]


func _unhandled_input(event: InputEvent) -> void:
	if _capturing != "" or (_support and _support.visible):
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ refresh

func _refresh_all() -> void:
	_refresh_driver_audio()
	_refresh_quality()
	for key in _sliders:
		(_sliders[key] as HSlider).value = UserSettings.volumes[key] * 100.0
	_steering.value = UserSettings.sensitivity * 100.0
	_mouse_look.value = UserSettings.mouse_sensitivity * 100.0
	_stick_look.value = UserSettings.stick_sensitivity * 100.0
	_slider_dirty = false
	_invert_stick.set_pressed_no_signal(UserSettings.stick_invert_y)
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
	_invert_box.text = "AIR Y   INVERTED" if UserSettings.invert_y else "AIR Y   NORMAL"
	_invert_mouse.text = "MOUSE Y   INVERTED" if UserSettings.mouse_invert_y else "MOUSE Y   NORMAL"
	_invert_stick.text = "STICK Y   INVERTED" if UserSettings.stick_invert_y else "STICK Y   NORMAL"


func _cycle_detail(plants: bool) -> void:
	if plants:
		var options := UserSettings.FOLIAGE
		UserSettings.foliage = options[(options.find(UserSettings.foliage) + 1) % options.size()]
	else:
		var options := UserSettings.TERRAIN
		UserSettings.terrain = options[(options.find(UserSettings.terrain) + 1) % options.size()]
	_save()
	_refresh_quality()


func _refresh_quality() -> void:
	_foliage.text = "FOLIAGE   " + UserSettings.foliage.to_upper()
	_terrain.text = "TERRAIN   " + UserSettings.terrain.to_upper()
	for q in _quality_btns:
		(_quality_btns[q] as Button).button_pressed = q == UserSettings.quality


## Use the assigned pad family in a live split match. After reconnect its SDL
## ID and enumeration order may have changed. Outside matches, preview either
## layout even when only one pad is attached.
func _preview_device() -> int:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return -1
	var mode := scene_root.get("game") as GameMode if scene_root else null
	var car := SeatInput.local_car(mode, _seat) if mode else null
	if car:
		var driver := car.input_source as LocalCarInput
		if driver and driver.device() in pads:
			return driver.device()
	return pads[mini(_seat, pads.size() - 1)]


func _refresh_keys() -> void:
	_preview_id = _preview_device()
	_hint.text = [
		"Hold MG while firing the selected weapon. Select a row to rebind.",
		"Select a slot to bind it directly. Cycling skips empty pickups.",
		"Pitch follows drive keys until you bind it separately.",
		"Mouse look is always active in a match. Bind extra keys here."
	][_tab]
	_share.visible = _seat == 1 and not UserSettings.p2_layout.is_empty()
	_desktop.text = "KEYS + MOUSE" if _seat == 0 else "P2  /  PAD ONLY"
	for i in 2:
		_pads[i].set_pressed_no_signal(_seat == i)
	if _seat == 1:
		_hint.text = "P2 follows P1. Edit a row to start a separate layout." if not _share.visible \
			else "P2 has a separate layout. Use P1 layout to share again."
	for action in _key_btns:
		var b := _key_btns[action] as Button
		b.accessibility_name = "%s   %s   %s" % [UserSettings.ACTIONS[action][0],
			UserSettings.keyboard_label(action) if _seat == 0 else "P2", UITheme.pad_label(UserSettings.pad_label(action, _seat), _preview_id)]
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

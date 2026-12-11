extends CanvasLayer
class_name CarSelect

## Car select (#32): 3D turntable of the six CarVisual variants, Twisted Metal 2 / Black style —
## `<  NAME  >` over the car, emblem, four segmented rating bars (armor / speed / handling /
## special) and a strip of emblems for the whole roster. Keyboard (arrows / A-D, Enter, Esc) and
## gamepad (D-pad / stick via ui_left/ui_right, A = ui_accept, B = ui_cancel).

signal chosen(variant: String)
signal cancelled

var index := 0
var _stage: CarStage
var _car: Node3D
var _overlay: Control
var _hits := {}
var _big: Font
var _font: Font
var _clock := 0.0
var _switch_t := -10.0
var _dir := 1
var _yaw := 0.0
var u := 1.0


func _ready() -> void:
	layer = 21
	_big = HudIcons.display_font()
	_font = ThemeDB.fallback_font
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.015, 0.9)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_stage = CarStage.new()
	_stage.name = "TurntableStage"
	var vs := Vector2(get_tree().root.size)   # real pixels (canvas_items stretch renders the UI at 1280x720)
	_stage.size = Vector2i(maxi(int(vs.x), 64), maxi(int(vs.y), 64))
	add_child(_stage)
	_stage.cam.fov = 30.0
	_stage.look(Vector3(2.1, 2.7, 13.0), Vector3(2.1, 0.75, 0))   # car sits left of centre, stats on the right
	_stage.add_disc(Vector3(0, -0.12, 0), 2.9, 0.24, Color(0.1, 0.08, 0.07), Color(0.9, 0.35, 0.06))
	var tr := TextureRect.new()
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture = _stage.get_texture()
	add_child(tr)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.gui_input.connect(_on_pointer)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_show_car()


func variant() -> String:
	return CarRoster.ORDER[index]


func select(i: int) -> void:
	var n := CarRoster.ORDER.size()
	_dir = 1 if i > index else -1
	index = (i % n + n) % n
	_switch_t = _clock
	_show_car()


func _show_car() -> void:
	if _car != null and is_instance_valid(_car):
		_car.queue_free()
	_car = _stage.add_car(variant(), Vector3(0, 0.42, 0), _yaw)
	_stage.cars.erase(_car)


func _process(delta: float) -> void:
	_clock += delta
	_yaw += delta * 0.6
	if _car != null and is_instance_valid(_car):
		var k := clampf((_clock - _switch_t) / 0.25, 0.0, 1.0)
		_car.rotation.y = _yaw + (1.0 - k) * 1.2 * _dir
		_car.position.x = (1.0 - k) * 3.0 * _dir
	var vs := Vector2(get_tree().root.size)
	if Vector2i(vs) != _stage.size and vs.x > 0:
		_stage.size = Vector2i(vs)
	_overlay.queue_redraw()


func _on_pointer(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		cancelled.emit()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		for action in _hits:
			if not _hits[action].has_point(event.position):
				continue
			match action:
				"prev": select(index - 1)
				"next": select(index + 1)
				"confirm": confirm()
				"back": cancelled.emit()
				_: select(action)
			return


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("ui_left") or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_A):
		select(index - 1)
	elif event.is_action_pressed("ui_right") or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_D):
		select(index + 1)
	elif event.is_action_pressed("ui_accept"):
		confirm()
	elif event.is_action_pressed("ui_cancel"):
		cancelled.emit()
	else:
		return
	# Confirming a different arena can remove this scene immediately.
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func confirm() -> void:
	chosen.emit(variant())


func _draw_overlay() -> void:
	var ci := _overlay
	var vp := ci.size
	u = clampf(vp.y / 1080.0, 0.5, 2.0)
	var info := CarRoster.info(variant())
	var accent: Color = info.accent
	# Header slash.
	HudIcons.banner(ci, Rect2(-20.0 * u, 50.0 * u, 640.0 * u, 76.0 * u), Color(HudIcons.BLOOD, 0.92), 13, 0.3)
	HudIcons.draw(ci, "garage", Vector2(60.0 * u, 88.0 * u), 24.0 * u, HudIcons.BONE)
	HudIcons.text(ci, _big, Vector2(100.0 * u, 108.0 * u), "CHOOSE YOUR RIDE", int(44.0 * u), HudIcons.BONE)
	# Right column: emblem, name with arrows, stat bars.
	var x := vp.x * 0.58
	var k := clampf((_clock - _switch_t) / 0.2, 0.0, 1.0)
	HudIcons.draw_emblem(ci, info.emblem, Vector2(x + 70.0 * u, vp.y * 0.24), 62.0 * u * (0.7 + 0.3 * k), accent)
	var nm: String = info.name
	var ny := vp.y * 0.24 + 140.0 * u
	var nw := _big.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, int(96.0 * u)).x
	_hits.clear()
	_hits.prev = Rect2(Vector2(x, ny) + Vector2(-28, -78) * u, Vector2(84, 88) * u)
	_hits.next = Rect2(Vector2(x + nw, ny) + Vector2(54, -78) * u, Vector2(84, 88) * u)
	HudIcons.banner(ci, Rect2(x - 20.0 * u, ny - 92.0 * u, nw + 160.0 * u, 118.0 * u), Color(HudIcons.INK, 0.75), 17, 0.25)
	HudIcons.text(ci, _big, Vector2(x + 50.0 * u, ny), nm, int(96.0 * u), Color(accent.lightened(0.25), k), HORIZONTAL_ALIGNMENT_LEFT, -1, int(10 * u))
	var ap := 0.6 + 0.4 * sin(_clock * 5.0)
	_arrow(Vector2(x + 14.0 * u, ny - 34.0 * u), -1, 22.0 * u, Color(HudIcons.HOT, ap))
	_arrow(Vector2(x + nw + 96.0 * u, ny - 34.0 * u), 1, 22.0 * u, Color(HudIcons.HOT, ap))
	var sy := ny + 70.0 * u
	var icons := {"armor": "armor", "speed": "speed", "handling": "handling", "special": "special"}
	for st in CarRoster.STATS:
		var val: int = info[st]
		HudIcons.draw(ci, icons[st], Vector2(x + 30.0 * u, sy), 20.0 * u, HudIcons.BONE)
		HudIcons.text(ci, _font, Vector2(x + 64.0 * u, sy + 8.0 * u), st.to_upper(), int(20.0 * u), Color(1, 1, 1, 0.7))
		for i in 5:
			var bx := x + 240.0 * u + i * 62.0 * u
			var on := i < val
			var grow := clampf((_clock - _switch_t) * 6.0 - i * 0.4, 0.0, 1.0) if on else 1.0
			var sk := 10.0 * u
			var pts := PackedVector2Array([Vector2(bx + sk, sy - 14.0 * u), Vector2(bx + 54.0 * u, sy - 14.0 * u),
				Vector2(bx + 54.0 * u - sk, sy + 14.0 * u), Vector2(bx, sy + 14.0 * u)])
			ci.draw_colored_polygon(pts, Color(HudIcons.INK, 0.9))
			var inner := PackedVector2Array()
			for p in pts:
				inner.append(p.lerp(Vector2(bx + 27.0 * u, sy), 0.18))
			ci.draw_colored_polygon(inner, Color(accent, grow) if on else Color(1, 1, 1, 0.1))
		sy += 54.0 * u
	# Roster strip.
	var n := CarRoster.ORDER.size()
	var sw := 108.0 * u
	var sx := vp.x * 0.5 - sw * n * 0.5 + sw * 0.5
	var ry := vp.y - 150.0 * u
	for i in n:
		var v: String = CarRoster.ORDER[i]
		var inf := CarRoster.info(v)
		var sel := i == index
		var c := Vector2(sx + i * sw, ry)
		_hits[i] = Rect2(c - Vector2.ONE * sw * 0.5, Vector2.ONE * sw)
		HudIcons.draw_emblem(ci, inf.emblem, c, (40.0 if sel else 30.0) * u, inf.accent if sel else Color(inf.accent, 0.45))
		if sel:
			ci.draw_arc(c, 50.0 * u, 0, TAU, 32, HudIcons.HOT, 4.0 * u, true)
	# Footer keycaps.
	var fy := vp.y - 56.0 * u
	var fx := vp.x * 0.5 - 330.0 * u
	fx = _keycap(Vector2(fx, fy), "A / D", HudIcons.BONE)
	HudIcons.draw(ci, "garage", Vector2(fx + 26.0 * u, fy - 10.0 * u), 15.0 * u, Color(1, 1, 1, 0.75))
	fx += 110.0 * u
	_hits.confirm = Rect2(Vector2(fx, fy) - Vector2(12, 43) * u, Vector2(172, 72) * u)
	fx = _keycap(Vector2(fx, fy), "ENTER", HudIcons.BONE)
	HudIcons.draw(ci, "play", Vector2(fx + 26.0 * u, fy - 10.0 * u), 15.0 * u, HudIcons.HOT)
	fx += 110.0 * u
	_hits.back = Rect2(Vector2(fx, fy) - Vector2(12, 43) * u, Vector2(158, 72) * u)
	fx = _keycap(Vector2(fx, fy), "ESC", HudIcons.BONE)
	HudIcons.draw(ci, "quit", Vector2(fx + 26.0 * u, fy - 10.0 * u), 12.0 * u, Color(1, 1, 1, 0.75))


func _arrow(c: Vector2, dir: int, s: float, col: Color) -> void:
	var pts := PackedVector2Array([c + Vector2(-0.6 * dir, -1) * s, c + Vector2(0.8 * dir, 0) * s, c + Vector2(-0.6 * dir, 1) * s])
	var outline := PackedVector2Array()
	for p in pts:
		outline.append(c + (p - c) * 1.25)
	_overlay.draw_colored_polygon(outline, Color(HudIcons.INK, 0.9))
	_overlay.draw_colored_polygon(pts, col)


func _keycap(pos: Vector2, label: String, col: Color) -> float:
	var w := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(20.0 * u)).x + 26.0 * u
	var r := Rect2(pos.x, pos.y - 30.0 * u, w, 40.0 * u)
	_overlay.draw_rect(r.grow(2.0 * u), Color(HudIcons.INK, 0.9))
	_overlay.draw_rect(r, col)
	HudIcons.text(_overlay, _font, Vector2(r.position.x, r.position.y + 28.0 * u), label, int(20.0 * u), HudIcons.INK,
		HORIZONTAL_ALIGNMENT_CENTER, w, 0)
	return r.end.x

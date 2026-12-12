extends CanvasLayer
class_name CarSelect

## A rotating showroom model, six driver cards and the two actual
## gameplay modifiers. The keyboard, D-pad and pointer use the same selection path.

const D := preload("res://scripts/ui/ui_theme.gd")

signal chosen(variant: String)
signal cancelled

var index := 0
var _stage: CarStage
var _car: Node3D
var _overlay: Control
var _hits := {}
var _portraits := {}
var _clock := 0.0
var _switch_t := -10.0
var _dir := 1
var _yaw := 2.34
var _dragging := false
var _coast := 0.0
var _max_height := 1080.0


func _ready() -> void:
	layer = 21
	for id in CarRoster.ORDER:
		_portraits[id] = load("res://assets/drivers/%s.png" % id)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.015, 0.9)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_stage = CarStage.new()
	if PostFX.quality() == "performance":
		_max_height = 720.0
		_stage.msaa_3d = Viewport.MSAA_DISABLED
	_stage.name = "TurntableStage"
	var vs := _display_size()
	_stage.size = Vector2i(maxi(int(vs.x), 64), maxi(int(vs.y), 64))
	add_child(_stage)
	_stage.add_garage()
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


## Keep the turntable below 1080p even when the window is much larger.
func _display_size() -> Vector2i:
	var viewport_size := Vector2(get_tree().root.size)
	var h := minf(_max_height, minf(viewport_size.y, viewport_size.x * 9.0 / 16.0))
	return Vector2i(int(h * 16.0 / 9.0), int(h))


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
	_car = _stage.add_car(variant(), Vector3(0, 0.54, 0), _yaw)
	_stage.cars.erase(_car)
	_stage.set_bay(variant(), CarRoster.use_pearl())
	if CarRoster.use_pearl() and _car.has_method("set_pearl"):
		_car.set_pearl(true)


func _toggle_pearl() -> void:
	if not CarRoster.pearl_unlocked():
		return
	CarRoster.choose_pearl(not CarRoster.use_pearl())
	_stage.set_bay(variant(), CarRoster.use_pearl())
	if _car.has_method("set_pearl"):
		_car.set_pearl(CarRoster.use_pearl())


func _process(delta: float) -> void:
	_clock += delta
	if not _dragging:
		# Right stick spins the same showcase as a pointer drag.
		for id in Input.get_connected_joypads():
			var axis := Input.get_joy_axis(id, JOY_AXIS_RIGHT_X)
			if absf(axis) > 0.22:
				_yaw += axis * delta * 2.6
				_coast = 3.5
				break
		_coast = maxf(0, _coast - delta)
		if _coast <= 0:
			_yaw += delta * 0.29
	if _car != null and is_instance_valid(_car):
		var k := clampf((_clock - _switch_t) / 0.3, 0.0, 1.0)
		_car.rotation.y = _yaw + pow(1.0 - k, 3) * 0.64 * _dir
		_car.position.x = pow(1.0 - k, 3) * 0.58 * _dir
	var vs := _display_size()
	if Vector2i(vs) != _stage.size and vs.x > 0:
		_stage.size = Vector2i(vs)
	_overlay.queue_redraw()


func _on_pointer(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _dragging:
		_yaw += event.relative.x * 0.009
		_coast = 3.5
	if not event is InputEventMouseButton:
		return
	if not event.pressed:
		_dragging = false
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		cancelled.emit()
	elif event.button_index == MOUSE_BUTTON_LEFT:
		for action in _hits:
			if not _hits[action].has_point(event.position):
				continue
			match action:
				"pearl": _toggle_pearl()
				"prev": select(index - 1)
				"next": select(index + 1)
				"confirm": confirm()
				"back": cancelled.emit()
				_: select(action)
			return
		_dragging = event.position.x < 770


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("ui_left") or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_A):
		select(index - 1)
	elif event.is_action_pressed("ui_right") or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_D):
		select(index + 1)
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_V:
		_toggle_pearl()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y:
		_toggle_pearl()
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
	var info := CarRoster.info(variant())
	var accent: Color = info.accent
	var clear := Color(D.INK, 0)
	D.fade(ci, Rect2(0, 0, 1280, 166), Color("060a11f7"), clear, false)
	D.fade(ci, Rect2(0, 435, 1280, 285), clear, D.INK, false)
	D.fade(ci, Rect2(652, 0, 628, 720), clear, Color("060a11fa"))
	D.heading(ci, "GARAGE", "SHUWAIKH     /     %02d     OF     %02d" % [index + 1, CarRoster.ORDER.size()])
	_hits.clear()
	_draw_profile(ci, info, accent)
	for i in CarRoster.ORDER.size():
		var inf := CarRoster.info(CarRoster.ORDER[i])
		var sel := i == index
		var c: Color = inf.accent
		var r := Rect2(95 + i * 184, 544, 171, 80)
		_hits[i] = r
		D.plate(ci, r, c if sel else Color("192431f5"))
		var portrait := Rect2(r.position + Vector2(1, 12), Vector2(68, 68))
		ci.draw_texture_rect(_portraits[CarRoster.ORDER[i]], portrait, false)
		D.type(ci, r.position + Vector2(75, 31), inf.driver, 15, D.INK if sel else c)
		D.type(ci, r.position + Vector2(75, 56), inf.name, 19, D.INK if sel else D.IVORY, true)
	for dir in [-1, 1]:
		var p := Vector2(639 + dir * 581, 584)
		_hits["next" if dir > 0 else "prev"] = Rect2(p - Vector2(25, 40), Vector2(50, 80))
		ci.draw_polyline(PackedVector2Array([p + Vector2(-dir * 7, -13), p + Vector2(dir * 4, 0), p + Vector2(-dir * 7, 13)]), accent, 4, true)
	ci.draw_rect(Rect2(50, 647, 1178, 1), Color(D.IVORY, 0.25))
	_hits.back = Rect2(48, 650, 190, 65)
	_hits.confirm = Rect2(952, 650, 280, 65)
	var pad := D.using_pad()
	D.prompt(ci, Vector2(55, 681), "B" if pad else "ESC", "BACK")
	D.prompt(ci, Vector2(252, 681), "R-STICK" if pad else "DRAG", "ROTATE")
	if CarRoster.pearl_unlocked():
		_hits.pearl = Rect2(478, 650, 344, 65)
		var finish := "PEARL" if CarRoster.use_pearl() else "FACTORY"
		D.prompt(ci, Vector2(493, 681), "Y" if pad else "V", "CHANGE FINISH    /    " + finish, Color("88e5ee"))
	else:
		D.type(ci, Vector2(493, 686), "PEARL FINISH   /   UNLOCK AT RANK 02", 16, D.SOFT)
	D.prompt(ci, Vector2(968, 681), "A" if pad else "ENTER", "START MATCH", D.GOLD)


func _draw_profile(ci: Control, info: Dictionary, accent: Color) -> void:
	var cut := 18
	D.plate(ci, Rect2(780, 112, 448, 404), Color("09111dee"), cut)
	D.fade(ci, Rect2(805, 112, 423, 171), Color(accent, 0), Color(accent, 0.43))
	ci.draw_rect(Rect2(798, 112, 430, 4), accent)
	for i in 5:
		var p := Vector2(997 + i * 18, 283)
		ci.draw_line(p, p + Vector2(97, -166), Color(accent, 0.18), 8)
	var slide := pow(1.0 - clampf((_clock - _switch_t) / 0.23, 0.0, 1.0), 3)
	ci.draw_texture_rect(_portraits[variant()], Rect2(1055 - slide * 20, 116, 167, 167), false)
	D.type(ci, Vector2(807, 151), "#%02d     /     %s" % [info.number, info.district], 18, accent)
	D.type(ci, Vector2(803, 217), info.driver, 65, D.IVORY, true)
	D.type(ci, Vector2(806, 262), info.name, 37, accent, true)
	ci.draw_rect(Rect2(802, 283, 426, 1), Color(accent, 0.6))
	ci.draw_multiline_string(ThemeDB.fallback_font, Vector2(807, 311), info.story, HORIZONTAL_ALIGNMENT_LEFT, 400, 18, 2, D.IVORY)
	for i in 2:
		var stat: String = ["armor", "speed"][i]
		var x := 820 + 205 * i
		HudIcons.draw(ci, stat, Vector2(x, 368), 13, accent)
		D.type(ci, Vector2(x + 21, 374), stat.to_upper(), 16, D.IVORY)
		for j in 5:
			var active: bool = j < info[stat] and (_clock - _switch_t) * 5.0 > j * 0.22
			D.plate(ci, Rect2(x + 84 + j * 19, 360, 16, 16), accent if active else Color("334252"), 4)
	D.fade(ci, Rect2(780, 402, 448, 95), Color(accent, 0.16), Color(accent, 0))
	HudIcons.draw_emblem(ci, info.emblem, Vector2(842, 457), 32, accent)
	D.type(ci, Vector2(899, 429), "SIGNATURE   /   DEAL 65 DAMAGE TO CHARGE", 14, D.SOFT)
	D.type(ci, Vector2(897, 464), info.signature, 35, accent, true)
	D.type(ci, Vector2(899, 489), info.effect, 18, D.IVORY)

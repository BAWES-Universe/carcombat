extends CanvasLayer
class_name CarSelect

## A rotating showroom model, six selectable liveries and the two actual
## gameplay modifiers. The keyboard, D-pad and pointer use the same selection path.

const D := preload("res://scripts/ui/ui_theme.gd")

signal chosen(variant: String)
signal cancelled

var index := 0
var _stage: CarStage
var _car: Node3D
var _overlay: Control
var _hits := {}
var _big: Font
var _clock := 0.0
var _switch_t := -10.0
var _dir := 1
var _yaw := 2.34
var _dragging := false
var _coast := 0.0
var _max_height := 1080.0


func _ready() -> void:
	layer = 21
	_big = HudIcons.display_font()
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
	D.heading(ci, "GARAGE", "%02d    /    %02d" % [index + 1, CarRoster.ORDER.size()])
	_hits.clear()
	D.plate(ci, Rect2(794, 134, 434, 374), Color("0a121eed"), 19)
	ci.draw_rect(Rect2(814, 134, 414, 4), accent)
	HudIcons.draw_emblem(ci, info.emblem, Vector2(863, 207), 34, accent)
	D.type(ci, Vector2(919, 198), "DRIVER   /   %02d" % (index + 1), 15, D.SOFT)
	var role := "BALANCED"
	if info.armor >= 4:
		role = "HEAVY"
	elif info.speed >= 4:
		role = "SPRINTER"
	elif info.armor == 2:
		role = "LIGHT"
	D.type(ci, Vector2(918, 235), role, 32, accent, true)
	var name_px := 58
	while _big.get_string_size(info.name, HORIZONTAL_ALIGNMENT_LEFT, -1, name_px).x > 380:
		name_px -= 1
	D.type(ci, Vector2(825, 330), info.name, name_px, D.IVORY, true)
	ci.draw_rect(Rect2(828, 353, 361, 1), Color(D.IVORY, 0.2))
	# Ratings for armor and speed are backed by the local combat modifiers.
	for i in 2:
		var stat: String = ["armor", "speed"][i]
		var y := 395 + 59 * i
		HudIcons.draw(ci, stat, Vector2(845, y), 17, accent)
		D.type(ci, Vector2(877, y + 6), stat.to_upper(), 16, D.IVORY)
		for j in 5:
			var active: bool = j < info[stat]
			var k := clampf((_clock - _switch_t) * 5.0 - j * 0.22, 0, 1)
			D.plate(ci, Rect2(1000 + j * 39, y - 11, 35, 22), accent if active and k > 0 else Color("334252"), 6)
	D.type(ci, Vector2(63, 506), "DRAG   /   ROTATE", 14, Color(D.IVORY, 0.81))
	for i in CarRoster.ORDER.size():
		var inf := CarRoster.info(CarRoster.ORDER[i])
		var sel := i == index
		var c: Color = inf.accent
		var r := Rect2(95 + i * 184, 544, 171, 80)
		_hits[i] = r
		D.plate(ci, r, c if sel else Color("192431f5"))
		HudIcons.draw_emblem(ci, inf.emblem, r.position + Vector2(34, 40), 21, D.INK if sel else c)
		D.type(ci, r.position + Vector2(66, 29), "%02d" % (i + 1), 13, D.INK if sel else c)
		D.type(ci, r.position + Vector2(65, 56), inf.name, 17, D.INK if sel else D.IVORY, true)
	for dir in [-1, 1]:
		var p := Vector2(639 + dir * 581, 584)
		_hits["next" if dir > 0 else "prev"] = Rect2(p - Vector2(25, 40), Vector2(50, 80))
		ci.draw_polyline(PackedVector2Array([p + Vector2(-dir * 7, -13), p + Vector2(dir * 4, 0), p + Vector2(-dir * 7, 13)]), accent, 4, true)
	ci.draw_rect(Rect2(50, 647, 1178, 1), Color(D.IVORY, 0.25))
	_hits.back = Rect2(48, 650, 190, 65)
	_hits.confirm = Rect2(952, 650, 280, 65)
	var pad := D.using_pad()
	D.prompt(ci, Vector2(55, 681), "B" if pad else "ESC", "BACK")
	if pad:
		D.prompt(ci, Vector2(497, 681), "R-STICK", "ROTATE")
	D.prompt(ci, Vector2(968, 681), "A" if pad else "ENTER", "START MATCH", D.GOLD)

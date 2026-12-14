extends CanvasLayer
class_name CarSelect

## Single input and presentation path for a local pick, two independent seats
## or an online room. OnlineLobby binds it to replicated seats and readiness.
const D := preload("res://scripts/ui/ui_theme.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
const RADIO := preload("res://scripts/audio/driver_radio.gd")
const PREFS := preload("res://scripts/ui/garage_prefs.gd")
const PANEL := preload("res://scripts/ui/garage_panel.gd")
const NIGHT := preload("res://scripts/game/night_shift.gd")

signal chosen(variant: String)
signal cancelled

var options := {}
var arena_loader: Node
var split := false
var online := false
var pair: Array[int] = [-1, -1]
var locked := [false, false]
var index: int:
	get: return choices[0]
var choices := [0, 1]
var _paints := [{}, {}]
var _yaw := [2.34, 2.34]
var _coast := [0.0, 0.0]
var _held := [false, false]
var _switch := [-1.0, -1.0]
var _dir := [1, 1]
var _desktop := true
var _launching := false
var _drag := -1
var _clock := 0.0
var _next_frame := 0.0
var _overlay: Control
var _stages := {}
var _hits := {}
var _roll_call := false


func configure(opts: Dictionary, two: bool) -> void:
	options = opts
	split = two
	var ids: Array = opts.get("rivals", [])
	for seat in seat_count():
		var saved := PREFS.saved_wire(seat)
		var id: String = CarRoster.from_wire(saved) if saved else CarRoster.ORDER[seat % CarRoster.ORDER.size()]
		if seat < ids.size():
			id = ids[seat]
		elif not seat:
			id = opts.get("variant", id)
		if seat == 0 and opts.get("night_crew", false) and not NIGHT.CASES.has(id):
			id = NIGHT.CASES.keys()[0]
		if id in CarRoster.ORDER:
			choices[seat] = CarRoster.ORDER.find(id)


func seat_count() -> int:
	return 2 if split else 1


func _ready() -> void:
	layer = 21
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.gui_input.connect(_on_gui)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_desktop = not D.using_pad()
	if split and not online:
		connect_pads(Input.get_connected_joypads())
		Input.joy_connection_changed.connect(_pad_changed)
	visibility_changed.connect(_visibility)
	if not online:
		_ensure_stages()
		RADIO.preview(self, variant())
	if DisplayServer.get_name() != "headless":
		var loading := preload("res://scripts/maps/arena_preload.gd")
		if online:
			loading.new().begin_grid(self)
		else:
			var arena := "furnace" if options.get("mode") == "heatball" else str(options.get("map", ""))
			if options.get("night_crew", false):
				arena = NIGHT.CASES[variant()].map
			if MapRegistry.has(arena):
				if is_instance_valid(arena_loader):
					arena_loader.handoff(self, arena)
				else:
					arena_loader = loading.new()
					arena_loader.begin(self, arena)


func _visibility() -> void:
	if not visible:
		_drag = -1
		_roll_call = false
		for studio in _stages.values():
			studio.render_target_update_mode = SubViewport.UPDATE_DISABLED
			studio.queue_free()
		_stages.clear()
		RADIO.preview(self, "")
	else:
		_overlay.queue_redraw()


func _pad_changed(_id: int, _connected: bool) -> void:
	connect_pads(Input.get_connected_joypads())


func connect_pads(pads: Array) -> void:
	var next := SeatInput.assign(pads, pair)
	for i in 2:
		if next[i] != pair[i]:
			locked[i] = false
			_held[i] = false
	pair = next


func _pad(seat: int) -> int:
	return pair[seat] if split else D.PADS.active_device()


func prompt_device(seat: int) -> int:
	return -1 if seat == 0 and _desktop else _pad(seat)


func _ensure_stages() -> void:
	if not _stages.is_empty() or not visible:
		return
	for seat in seat_count():
		var stage := CarStage.new()
		stage.name = "Turntable%d" % seat
		if split or PostFX.quality() == "performance":
			stage.msaa_3d = Viewport.MSAA_DISABLED
		stage.size = _resolution()
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
		add_child(stage)
		stage.add_garage()
		# Frame the left side of each bay beside its driver's portrait.
		if split:
			stage.look(Vector3(1.13, 2.3, 9.5), Vector3(1.13, 1.25, 0))
		elif online:
			stage.look(Vector3(1.72, 2.04, 10.25), Vector3(1.72, 0.42, 0))
		_stages[seat] = stage
		_show_car(seat)


func _resolution() -> Vector2i:
	var win := get_tree().root.size
	var ceiling := 720 if PostFX.quality() == "performance" else 1080
	var height := clampi(mini(win.y, win.x * 9 / 16), 144, ceiling)
	if split:
		return Vector2i(height * 8 / 9, height / 2)
	return Vector2i(height * 16 / 9, height)


func variant(seat := 0) -> String:
	return CarRoster.ORDER[choices[seat]]


func finish_name(seat := 0) -> String:
	var id := variant(seat)
	if not _paints[seat].has(id):
		_paints[seat][id] = PREFS.paint(id, seat)
	return _paints[seat][id]


func wire(seat := 0) -> String:
	return CarRoster.wire(variant(seat), finish_name(seat))


func _show_car(seat: int) -> void:
	if not _stages.has(seat):
		return
	var stage: CarStage = _stages[seat]
	stage.clear_cars()
	var model := stage.add_car(variant(seat), Vector3(0, 0.54, 0), _yaw[seat])
	stage.set_bay(variant(seat), finish_name(seat) == "PEARL")
	CarRoster.paint_finish(model, variant(seat), finish_name(seat))
	_next_frame = 0


func _present(seat: int, i: int, paint := "") -> void:
	choices[seat] = posmod(i, CarRoster.ORDER.size())
	if paint:
		_paints[seat][variant(seat)] = paint
	_switch[seat] = _clock
	_show_car(seat)


func select(i: int, seat := 0) -> void:
	if _launching or not _available(seat) or (not online and locked[seat]):
		return
	_dir[seat] = 1 if i > choices[seat] else -1
	if seat == 0 and options.get("night_crew", false):
		# The six original drivers have authored home chapters. P2 can
		# bring any Garage car as backup.
		i = posmod(i, NIGHT.CASES.size())
		if is_instance_valid(arena_loader):
			arena_loader.select(NIGHT.CASES[CarRoster.ORDER[i]].map, 0.22)
	_present(seat, i)
	_changed(seat)
	RADIO.preview(self, variant(seat), seat if split else -1)


func _finish(seat: int) -> void:
	var choices_here := CarRoster.finishes(variant(seat))
	if choices_here.size() <= 1 or not _available(seat) or (not online and locked[seat]):
		return
	var next := (choices_here.find(finish_name(seat)) + 1) % choices_here.size()
	_paints[seat][variant(seat)] = choices_here[next]
	_show_car(seat)
	_changed(seat)


func _changed(seat: int) -> void:
	locked[seat] = false
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -6.0)


func _available(seat: int) -> bool:
	return seat >= 0 and seat < seat_count() and not _launching and (not seat or _pad(seat) >= 0)


func _seat_notice() -> String:
	if split and _pad(1) < 0:
		return "CONNECT A CONTROLLER FOR P2"
	if (options.get("night_duel", false) or options.get("tour") is int) and not NIGHT.CASES.has(variant()):
		return "NO STORY FOR THIS DRIVER"
	return ""


func action_label(seat: int) -> String:
	if locked[seat]:
		return "UNREADY"
	return "READY" if split or online else "START"


func confirm(seat := 0) -> void:
	if not _available(seat) or not _seat_notice().is_empty():
		return
	locked[seat] = not locked[seat]
	if split and not (locked[0] and locked[1]):
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -4.0)
		return
	_launching = true
	for i in seat_count():
		PREFS.remember(i, variant(i), finish_name(i))
	chosen.emit(variant())


func _back(seat: int) -> void:
	if locked[seat]:
		locked[seat] = false
	elif not seat or (not online and _pad(0) < 0):
		# With just the Deck controller, split assigns it to P2 so P1
		# can use a keyboard. Never require a keyboard to back out.
		cancelled.emit()


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	if _roll_call:
		return
	_ensure_stages()
	var size := _resolution()
	for i in _stages:
		var device := _pad(i)
		var axis := Input.get_joy_axis(device, JOY_AXIS_RIGHT_X) if device >= 0 else 0.0
		if _drag != i:
			if absf(axis) > 0.22:
				_yaw[i] += axis * delta * 2.6
				_coast[i] = 3.5
			_coast[i] = maxf(0, _coast[i] - delta)
			if _coast[i] <= 0 and not UserSettings.reduced_motion:
				_yaw[i] += delta * 0.29
		if _clock < _next_frame:
			continue
		var stage: CarStage = _stages[i]
		if stage.size != size:
			stage.size = size
		var slide: float = 0.0 if UserSettings.reduced_motion else pow(maxf(0, 1.0 - (_clock - _switch[i]) / 0.25), 3.0) * _dir[i]
		stage.cars[0].rotation.y = _yaw[i] + slide * 0.6
		stage.cars[0].position.x = slide * 0.48
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	if _clock >= _next_frame:
		_next_frame = _clock + 1.0 / (30 if split or PostFX.quality() == "performance" else 60)
		_overlay.queue_redraw()


func _on_gui(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and _drag >= 0:
		_yaw[_drag] += ev.relative.x * 0.009
		_coast[_drag] = 3.5
	if not ev is InputEventMouseButton:
		return
	if ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
		_drag = -1
		return
	handle(ev)


func _unhandled_input(event: InputEvent) -> void:
	if visible and handle(event) and is_inside_tree():
		get_viewport().set_input_as_handled()


func handle(ev: InputEvent) -> bool:
	if not visible or _launching or ev.is_echo():
		return false
	if ev is InputEventMouseButton:
		if not ev.pressed:
			return false
		_desktop = true
		if ev.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP]:
			select(index + (1 if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
		elif ev.button_index == MOUSE_BUTTON_RIGHT:
			_back(0)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			for zone in _hits:
				if _hits[zone].has_point(ev.position):
					_click(zone)
					return true
			if (not split or ev.position.x < 640) and ev.position.y < 500:
				_drag = 0
		return true
	var pad := ev is InputEventJoypadMotion or ev is InputEventJoypadButton
	var i := 0
	if pad and split:
		i = 0 if ev.device == _pad(0) else (1 if ev.device == _pad(1) else -1)
		if i < 0 or ev.device < 0:
			return false
	if ev is InputEventJoypadMotion:
		if ev.axis != JOY_AXIS_LEFT_X:
			return false
		if absf(ev.axis_value) < 0.32:
			_held[i] = false
		if absf(ev.axis_value) < 0.56 or _held[i]:
			return false
		_held[i] = true
		if not i:
			_desktop = false
		select(choices[i] + signi(roundi(ev.axis_value)), i)
		return true
	if not ev.is_pressed():
		return false
	if not i:
		_desktop = not pad
	var key: int = (ev.keycode if ev.keycode else ev.physical_keycode) if ev is InputEventKey else 0
	var button: int = ev.button_index if pad else -1
	if ev.is_action_pressed("ui_cancel") or button == JOY_BUTTON_B:
		_back(i)
	elif ev.is_action_pressed("ui_accept") or button == JOY_BUTTON_A:
		confirm(i)
	elif key == KEY_V or button == JOY_BUTTON_Y:
		_finish(i)
	elif ev.is_action_pressed("ui_left") or key == KEY_A or button == JOY_BUTTON_DPAD_LEFT:
		select(choices[i] - 1, i)
	elif ev.is_action_pressed("ui_right") or key == KEY_D or button == JOY_BUTTON_DPAD_RIGHT:
		select(choices[i] + 1, i)
	elif key >= KEY_1 and key <= KEY_9 and key - KEY_1 < (NIGHT.CASES.size() if options.get("night_crew", false) else CarRoster.ORDER.size()):
		select(key - KEY_1)
	else:
		return false
	return true


func _click(zone) -> void:
	match zone:
		"back": _back(0)
		"confirm": confirm()
		"finish": _finish(0)
		"prev": select(index - 1)
		"next": select(index + 1)
		_: select(int(zone))


func ratings(seat: int) -> Dictionary:
	if options.get("mode") in ["heatball", "rush"] or split or options.get("drills", false):
		return {"speed": 3, "armor": 3}
	return CarRoster.info(variant(seat))


func signatures() -> bool:
	return options.get("first_drive", false) or (options.get("mode") not in ["rush", "heatball"] and not options.get("drills", false))


func _draw_overlay() -> void:
	_hits.clear()
	PANEL.draw(_overlay, self)


static func _seat_card(seat: int) -> Rect2:
	return Rect2(574 + seat * 640, 527, 52, 85)


static func _seat_ready(seat: int) -> Rect2:
	return Rect2(403 + seat * 640, 640, 207, 59)

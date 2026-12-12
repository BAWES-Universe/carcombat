extends Node

## One pointer per window. The desktop mouse always belongs to the first seat.
## Control._gui_input consumes menu events *after* Input updates its action state,
## so gate held fire until a UI click has actually been released.
var _game: GameMode
var _menu: MatchMenu
var _seat: LocalCarInput
var _second: LocalCarInput
var _second_car: CarController
var _driving := false
var _dev: CanvasLayer
var _focused := true
var _free_cursor := false
var _captured := false


func _init(game: GameMode, menu: MatchMenu) -> void:
	name = "MatchMouse"
	process_mode = PROCESS_MODE_ALWAYS
	_game = game
	_menu = menu


func _ready() -> void:
	_dev = get_parent().get_node_or_null("DevOverlay")
	var views = _game.get("cameras")
	if views is Array and views.size() > 1:
		# Co-op Heatball puts the second driver on car 3.
		_second_car = views[1].target
		_second = _second_car.active_input() as LocalCarInput
	get_window().focus_exited.connect(_lost_focus)
	get_window().focus_entered.connect(_regained_focus)
	_menu.visibility_changed.connect(_sync)
	_game.flow.changed.connect(func(_from, _to): _sync())
	_sync()


func _exit_tree() -> void:
	if _captured:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _lost_focus() -> void:
	_focused = false
	_free_cursor = false
	if _in_match():
		# Offline pauses the simulation. Online the same menu cuts local inputs.
		_menu.open_pause()
	_sync()


func _regained_focus() -> void:
	_focused = true
	_sync()


func _in_match() -> bool:
	return _game.state in [MatchState.COUNTDOWN, MatchState.LIVE] \
		and not _game.options.get("player_autopilot", false)


func _process(_delta: float) -> void:
	_sync()


func _sync() -> void:
	# A network pause temporarily supplies override input. Keep the human
	# driver behind it, then follow a replacement seat after reconnection.
	if not _seat or _game.player_car.input_source != _seat:
		_seat = _game.player_car.active_input() as LocalCarInput
		_game.cam.seat_controls = _seat
		if _seat:
			_seat.mouse_armed = false
	var running: bool = _in_match() and _focused and not _menu.visible \
		and not get_tree().paused and not (_dev and _dev._visible)
	if running != _driving:
		_driving = running
		_game.cam.controls_enabled = running
		if _second:
			_game.cameras[1].controls_enabled = running
		if not running:
			if _seat:
				_seat.clear_edges()
			if _second:
				_second.clear_edges()
				_game.cameras[1].center_mouse()
	_free_cursor = running and _seat != null and _seat.pressed("free_cursor")
	var capture := running and not _free_cursor
	if _captured != capture:
		_captured = capture
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE
		if _seat:
			_seat.mouse_armed = false
		if not capture:
			_game.cam.center_mouse()
	if _seat and (not capture or not Input.get_mouse_button_mask()):
		_seat.mouse_armed = capture


func _input(event: InputEvent) -> void:
	if not _driving:
		return
	# Dispatch before GUI consumption, including short presses and wheel
	# bursts between physics frames. Each driver filters by device.
	if _seat:
		_seat.observe(event, _game.player_car)
		if event.is_action("free_cursor") and _seat.accepts(event):
			_sync()
		elif _captured and not _seat.mouse_armed and event is InputEventMouseButton and not event.pressed:
			# A real trigger pull may follow the UI release in this same frame.
			_sync()
	if _second and (event is InputEventJoypadMotion or event is InputEventJoypadButton):
		_second.observe(event, _second_car)
	if not _captured:
		return
	if event is InputEventMouseMotion:
		UITheme.PADS.observe(event)
		# Unscaled, unlike relative with viewport stretch or split-screen.
		_game.cam.mouse_look(event.screen_relative)
	elif event is InputEventMouseButton:
		UITheme.PADS.observe(event)
	else:
		return
	# The centre of a captured viewport is not a pointer over the upgrade deck.
	get_viewport().set_input_as_handled()

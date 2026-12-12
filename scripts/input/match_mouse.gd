extends Node

## One pointer per window. The desktop mouse always belongs to the first seat.
## Control._gui_input consumes menu events *after* Input updates its action state,
## so gate held fire until a UI click has actually been released.
var _game: GameMode
var _menu: MatchMenu
var _seat: LocalCarInput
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
	var capture: bool = _in_match() and _focused and not _free_cursor and not _menu.visible \
		and not get_tree().paused and not (_dev and _dev._visible)
	if not _seat:
		_seat = _game.player_car.active_input() as LocalCarInput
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
	if event is InputEventKey and not event.echo:
		if event.physical_keycode == KEY_ALT:
			_free_cursor = event.pressed
			_sync()
		elif _captured and event.pressed and event.physical_keycode == KEY_V \
				and not UserSettings.key_overrides.values().has(KEY_V):
			_game.cam.center_mouse()
	if not _captured:
		return
	if event is InputEventMouseMotion:
		# Unscaled, unlike relative with viewport stretch or split-screen.
		_game.cam.mouse_look(event.screen_relative)
	elif event is InputEventMouseButton:
		UITheme.PADS.observe(event)
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_cycle(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
	else:
		return
	# The centre of a captured viewport is not a pointer over the upgrade deck.
	get_viewport().set_input_as_handled()


func _cycle(direction: int) -> void:
	var player = _game.player
	if _game.state != MatchState.LIVE or not player or not player.alive or not player.read_player_input:
		return
	var rack := _game.player_car.get_node_or_null("Specials") as SpecialWeapons
	if rack:
		rack.cycle(direction)

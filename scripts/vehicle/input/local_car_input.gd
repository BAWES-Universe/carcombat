extends CarInput
class_name LocalCarInput

## Each local driver reads the same live bindings. Never read merged Input actions:
## in split-screen they include the other driver, even on analog axes.
# Godot reports a joy motion press at half travel. Separate the release
# point to keep a trigger hovering near that threshold from auto-cycling.
const DIGITAL_RELEASE := 0.26
const TAPS := ["jump", "cam_target", "cam_center", "field_map", "upgrade_1", "upgrade_2", "upgrade_3"]
var loadout := preload("res://scripts/input/weapon_selector.gd").new()
var mouse_armed := true
var seat := 0
var _solo_pad := -1
var _using_keyboard := false
var _bindings: Dictionary[String, Binding] = {}
var _revision := -1
var _taps := {}
var _axes := {}
var _takeoff_key := 0


func _init() -> void:
	UserSettings.ensure_actions()
	var active := UITheme.PADS.active_device()
	_using_keyboard = active < 0
	_solo_pad = maxi(-1, active)
	Input.joy_connection_changed.connect(_on_devices)


func _on_devices(id: int, connected: bool) -> void:
	if not connected and id == _solo_pad:
		_solo_pad = -1
		clear_edges()
	elif connected and _solo_pad < 0:
		_solo_pad = id


func device() -> int:
	return _solo_pad


## P1 can switch to keyboard while their controller remains assigned. A missing
## second pad must never present keyboard bindings as a fallback.
func prompt_device() -> int:
	if seat == 0:
		return -1 if _using_keyboard else device()
	var id := device()
	return id if id >= 0 else -2


func label(action: String) -> String:
	var id := prompt_device()
	if id == -2:
		return "—"
	if id == -1:
		return UserSettings.keyboard_label(action)
	return UITheme.pad_label(UserSettings.pad_label(action, seat), id)


func accepts(event: InputEvent) -> bool:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return event.device >= 0
	return seat == 0 and (event is InputEventKey or event is InputEventMouse)


func clear_edges() -> void:
	_taps.clear()
	_axes.clear()
	loadout.clear_edges()


## Events preserve taps between ticks, including a complete wheel detent. A held
## stick produces many motion events, so count only direction changes above its
## deadzone. Held analog reads below are never quantized by this edge detector.
func observe(event: InputEvent, car = null) -> void:
	if event.is_echo() or not accepts(event):
		return
	if event is InputEventMouseMotion:
		if mouse_armed and event.screen_relative.length_squared() >= 4.0:
			_using_keyboard = true
		return
	if event is InputEventMouseButton and not mouse_armed:
		return
	if event is InputEventJoypadMotion:
		var key := Vector2i(event.device, event.axis)
		if absf(event.axis_value) > 0.2:
			_solo_pad = event.device
			_using_keyboard = false
		if not event.is_pressed():
			if absf(event.axis_value) < DIGITAL_RELEASE:
				_axes.erase(key)
			return
		var side := signf(event.axis_value)
		if side == _axes.get(key, 0.0):
			return
		_axes[key] = side
	elif event.is_pressed():
		_using_keyboard = not event is InputEventJoypadButton
		if not _using_keyboard:
			_solo_pad = event.device
	for action in TAPS:
		if event.is_action_pressed(UserSettings.action_for(action, seat)):
			_taps[action] = Engine.get_physics_frames()
	loadout.observe(self, event, car)


func tapped(action: String) -> bool:
	# Don't replay an input that couldn't be used while a car was locked.
	var frame: int = _taps.get(action, -10)
	_taps.erase(action)
	return Engine.get_physics_frames() - frame <= 2


## Resolve the map once per edit, outside the drive and camera hot paths.
## A binding has at most one desktop input and one pad input. Keep their
## sign and deadzone here so a seat never polls another driver's actions.
class Binding:
	var key := 0
	var mouse := 0
	var axis := -1
	var direction := 0.0
	var button := -1
	var zone := 0.0

	func _init(name: String, desktop: bool) -> void:
		zone = InputMap.action_get_deadzone(name)
		for event in InputMap.action_get_events(name):
			if event is InputEventJoypadMotion:
				axis = event.axis
				direction = event.axis_value
			elif event is InputEventJoypadButton:
				button = event.button_index
			elif desktop and event is InputEventKey:
				key = event.physical_keycode
			elif desktop and event is InputEventMouseButton:
				mouse = event.button_index


func strength(action: String, raw := false, skip_key := 0) -> float:
	if _revision != UserSettings.controls_revision:
		_bindings.clear()
		_revision = UserSettings.controls_revision
	var binding: Binding = _bindings.get(action)
	if binding == null:
		binding = Binding.new(UserSettings.action_for(action, seat), seat == 0)
		_bindings[action] = binding
	if binding.key != 0 and binding.key != skip_key and Input.is_physical_key_pressed(binding.key):
		return 1.0
	if binding.mouse != 0 and -binding.mouse != skip_key and (mouse_armed or action == "free_cursor") \
			and Input.is_mouse_button_pressed(binding.mouse):
		return 1.0
	var id := device()
	if id < 0:
		return 0.0
	if binding.axis >= 0:
		var amount := Input.get_joy_axis(id, binding.axis) * binding.direction
		if not raw:
			amount = (amount - binding.zone) / (1.0 - binding.zone)
		return maxf(0.0, amount)
	return float(binding.button >= 0 and Input.is_joy_button_pressed(id, binding.button))


func pressed(action: String) -> bool:
	return strength(action, true) >= 0.5


func look_vector() -> Vector2:
	return Vector2(
		strength("cam_look_right", true) - strength("cam_look_left", true),
		strength("cam_look_down", true) - strength("cam_look_up", true)
	)


## Filter only a shared throttle/pitch key carried across takeoff. An independent
## pitch bind or the pad stick stays live, even while the throttle is held.
func on_takeoff() -> void:
	_takeoff_key = 0
	if seat == 0:
		var key := UserSettings.display_key("drive_forward")
		if key == UserSettings.display_key("air_pitch_down") and _desktop_held(key):
			_takeoff_key = key


func _desktop_held(key: int) -> bool:
	if key < 0:
		return mouse_armed and Input.is_mouse_button_pressed(-key)
	return key > 0 and Input.is_physical_key_pressed(key)


func _carried_forward(car) -> bool:
	if _takeoff_key == 0:
		return false
	if car == null or not car.jumped or not _desktop_held(_takeoff_key):
		_takeoff_key = 0
		return false
	return true


func drive(car) -> Dictionary:
	if not UserSettings._loaded:
		UserSettings.load_settings()
	var carried := _carried_forward(car)
	var pitch := strength("air_pitch_down", false, _takeoff_key) - strength("air_pitch_up")
	return {
		"carried_forward": carried,
		"throttle": strength("drive_forward") - strength("drive_back"),
		"steer": clampf((strength("steer_left") - strength("steer_right"))
			* UserSettings.sensitivity, -1.0, 1.0),
		"pitch": -pitch if UserSettings.invert_y else pitch,
		"roll": strength("air_roll_left") - strength("air_roll_right"),
		"handbrake": pressed("powerslide"),
		"nitro": pressed("boost"),
		"jump": tapped("jump") or pressed("jump"),
	}


func weapons(car) -> Dictionary:
	return loadout.sample(self, car)


func is_local_human() -> bool:
	return true

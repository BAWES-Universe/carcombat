extends LocalCarInput
class_name SeatInput

## Never poll merged InputMap actions across two seats. A single pad in a new
## split game goes to P2, leaving the primary keyboard cluster to P1.
var seat: int
var split: bool
var _pair: Array[int] = []


func _init(index: int, shared: bool, previous: Array = []) -> void:
	seat = index
	split = shared
	if split:
		_pair = allocate(Input.get_connected_joypads(), previous)
		Input.joy_connection_changed.connect(_on_devices)


## Preserve every still-connected driver's seat. A replacement pad fills the
## vacancy, even if SDL supplies a new device ID or changes enumeration order.
static func allocate(pads: Array, previous: Array) -> Array[int]:
	var pair: Array[int] = [-1, -1]
	for i in mini(2, previous.size()):
		if previous[i] in pads:
			pair[i] = previous[i]
	if pads.size() == 1 and pair == [-1, -1]:
		pair[1] = pads[0]
		return pair
	for id in pads:
		var vacancy := pair.find(-1)
		if vacancy < 0:
			break
		if not pair.has(id):
			pair[vacancy] = id
	return pair


func _on_devices(_id: int, _connected: bool) -> void:
	_pair = allocate(Input.get_connected_joypads(), _pair)


func device() -> int:
	if split:
		return _pair[seat]
	var pads := Input.get_connected_joypads()
	return -1 if pads.is_empty() else pads[0]


func _axis(id: int, axis: JoyAxis) -> float:
	var v := Input.get_joy_axis(id, axis)
	return signf(v) * maxf(0.0, (absf(v) - 0.15) / 0.85)


func _key(code: Key) -> float:
	return float(Input.is_physical_key_pressed(code))


## Buttons use the same settings as solo. A digital binding on a stick or
## trigger action keeps its analog alternative and is scoped to this pad.
func _pressed(id: int, action: String) -> bool:
	var button: int = UserSettings.pad_overrides.get(action, UserSettings.PAD_DEFAULTS.get(action, -1))
	return button >= 0 and Input.is_joy_button_pressed(id, button)


func on_takeoff() -> void:
	if not split:
		super.on_takeoff()
		return
	var key := KEY_W if seat == 0 else KEY_UP
	_takeoff_key = key if Input.is_physical_key_pressed(key) else KEY_NONE


func drive(car) -> Dictionary:
	if not split:
		return super.drive(car)
	var first := seat == 0
	var throttle := _key(KEY_W if first else KEY_UP)
	var reverse_key := _key(KEY_S if first else KEY_DOWN)
	var gas := throttle - reverse_key
	var turn := _key(KEY_A) - _key(KEY_D) if first else _key(KEY_LEFT) - _key(KEY_RIGHT)
	var carried := _carried_forward(car)
	var pitch := -reverse_key if carried else gas
	var boost := Input.is_physical_key_pressed(KEY_SHIFT if first else KEY_K)
	var jump := Input.is_physical_key_pressed(KEY_SPACE if first else KEY_L)
	var brake := Input.is_physical_key_pressed(KEY_CTRL if first else KEY_J)
	var roll := _key(KEY_Z) - _key(KEY_X) if first else _key(KEY_N) - _key(KEY_M)
	var id := device()
	if id >= 0:
		var forward := maxf(_axis(id, JOY_AXIS_TRIGGER_RIGHT), float(_pressed(id, "drive_forward")))
		var reverse := maxf(_axis(id, JOY_AXIS_TRIGGER_LEFT), float(_pressed(id, "drive_back")))
		gas += forward - reverse
		var stick := _axis(id, JOY_AXIS_LEFT_X)
		turn += maxf(-stick, float(_pressed(id, "steer_left"))) - maxf(stick, float(_pressed(id, "steer_right")))
		pitch -= _axis(id, JOY_AXIS_LEFT_Y)
		boost = boost or _pressed(id, "boost")
		jump = jump or _pressed(id, "jump")
		brake = brake or _pressed(id, "powerslide")
	return {
		"carried_forward": carried,
		"throttle": clampf(gas, -1, 1),
		"steer": clampf(turn * UserSettings.sensitivity, -1, 1),
		"pitch": clampf(-pitch if UserSettings.invert_y else pitch, -1, 1),
		"roll": roll,
		"handbrake": brake,
		"jump": jump,
		"nitro": boost
	}


func cam_button() -> bool:
	if not split:
		return Input.is_action_pressed("cam_target")
	var id := device()
	return (
		Input.is_physical_key_pressed(KEY_C if seat == 0 else KEY_I)
		or (id >= 0 and Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_STICK))
	)

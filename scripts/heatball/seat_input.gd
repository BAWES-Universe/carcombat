extends LocalCarInput
class_name SeatInput

## Local split-screen. Don't poll merged InputMap actions here: either pad and both
## sets of keys would drive both cars. A single connected pad belongs to seat two.
var seat: int
var split: bool


func _init(index: int, shared: bool) -> void:
	seat = index
	split = shared


func device() -> int:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return -1
	if split and pads.size() == 1:
		return pads[0] if seat == 1 else -1
	return pads[seat]


func _axis(id: int, axis: JoyAxis) -> float:
	var v := Input.get_joy_axis(id, axis)
	return signf(v) * maxf(0.0, (absf(v) - 0.15) / 0.85)


func _key(code: Key) -> float:
	return float(Input.is_physical_key_pressed(code))


func drive(car) -> Dictionary:
	if not split:
		return super.drive(car)
	var first := seat == 0
	var gas := _key(KEY_W) - _key(KEY_S) if first else _key(KEY_UP) - _key(KEY_DOWN)
	var turn := _key(KEY_A) - _key(KEY_D) if first else _key(KEY_LEFT) - _key(KEY_RIGHT)
	var pitch := gas
	var boost := Input.is_physical_key_pressed(KEY_SHIFT if first else KEY_K)
	var jump := Input.is_physical_key_pressed(KEY_SPACE if first else KEY_L)
	var brake := Input.is_physical_key_pressed(KEY_CTRL if first else KEY_J)
	var roll := _key(KEY_Z) - _key(KEY_X) if first else _key(KEY_N) - _key(KEY_M)
	var id := device()
	if id >= 0:
		gas += _axis(id, JOY_AXIS_TRIGGER_RIGHT) - _axis(id, JOY_AXIS_TRIGGER_LEFT)
		turn -= _axis(id, JOY_AXIS_LEFT_X)
		pitch -= _axis(id, JOY_AXIS_LEFT_Y)
		boost = boost or Input.is_joy_button_pressed(id, JOY_BUTTON_B)
		jump = jump or Input.is_joy_button_pressed(id, JOY_BUTTON_A)
		brake = brake or Input.is_joy_button_pressed(id, JOY_BUTTON_X)
	return {
		"throttle": clampf(gas, -1, 1),
		"steer": clampf(turn, -1, 1),
		"pitch": clampf(pitch, -1, 1),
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

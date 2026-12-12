extends CarInput
class_name LocalCarInput

## Keyboard / gamepad through the named actions (CarController.ensure_actions and
## SpecialWeapons.ensure_actions). MG = J / left mouse, rocket = K / right mouse,
## now the named actions mg_fire / rocket_fire (UserSettings.ensure_weapon_actions,
## #25) so the settings menu can rebind them.

var mouse_armed := true
var _takeoff_key: Key = KEY_NONE


## Read the live bindings once per jump, including a reassigned drive key.
## Latch only the physical key, never a trigger or the pitch stick.
func on_takeoff() -> void:
	_takeoff_key = KEY_NONE
	for binding in InputMap.action_get_events("drive_forward"):
		if binding is InputEventKey and Input.is_physical_key_pressed(binding.physical_keycode):
			_takeoff_key = binding.physical_keycode
			break


func _carried_forward(car) -> bool:
	if _takeoff_key == KEY_NONE:
		return false
	if car == null or not car.jumped or not Input.is_physical_key_pressed(_takeoff_key):
		_takeoff_key = KEY_NONE
		return false
	return true


func drive(car) -> Dictionary:
	if not InputMap.has_action("jump"):
		CarController.ensure_actions()
	if not UserSettings._loaded:
		UserSettings.load_settings()
	var carried := _carried_forward(car)
	var down := Input.get_action_strength("stick_pitch_down" if carried else "air_pitch_down")
	var pitch := down - Input.get_action_strength("air_pitch_up")
	return {
		"carried_forward": carried,
		"throttle": Input.get_action_strength("drive_forward") - Input.get_action_strength("drive_back"),
		"steer": clampf((Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right"))
			* UserSettings.sensitivity, -1.0, 1.0),
		"pitch": -pitch if UserSettings.invert_y else pitch,
		"roll": Input.get_action_strength("air_roll_left") - Input.get_action_strength("air_roll_right"),
		"handbrake": Input.is_action_pressed("powerslide"),
		"nitro": Input.is_action_pressed("boost"),
		"jump": Input.is_action_pressed("jump"),
	}


func _weapon_pressed(action: StringName, button: MouseButton) -> bool:
	return Input.is_action_pressed(action) and (mouse_armed or not Input.is_mouse_button_pressed(button))


func weapons(_car) -> Dictionary:
	if not InputMap.has_action("special_fire"):
		SpecialWeapons.ensure_actions()
	if not InputMap.has_action("mg_fire"):
		UserSettings.ensure_weapon_actions()
	return {
		"mg": _weapon_pressed("mg_fire", MOUSE_BUTTON_LEFT),
		"rocket": _weapon_pressed("rocket_fire", MOUSE_BUTTON_RIGHT),
		"special": _weapon_pressed("special_fire", MOUSE_BUTTON_MIDDLE),
		"special_next": Input.is_action_pressed("special_next"),
		"special_prev": Input.is_action_pressed("special_prev"),
	}


func is_local_human() -> bool:
	return true

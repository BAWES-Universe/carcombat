extends CarInput
class_name LocalCarInput

## Keyboard / gamepad through the named actions (CarController.ensure_actions and
## SpecialWeapons.ensure_actions). MG = J / left mouse, rocket = K / right mouse, as before.

func drive(_car) -> Dictionary:
	if not InputMap.has_action("jump"):
		CarController.ensure_actions()
	return {
		"throttle": Input.get_action_strength("drive_forward") - Input.get_action_strength("drive_back"),
		"steer": Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right"),
		"pitch": Input.get_action_strength("air_pitch_down") - Input.get_action_strength("air_pitch_up"),
		"roll": Input.get_action_strength("air_roll_left") - Input.get_action_strength("air_roll_right"),
		"handbrake": Input.is_action_pressed("powerslide"),
		"nitro": Input.is_action_pressed("boost"),
		"jump": Input.is_action_pressed("jump"),
	}


func weapons(_car) -> Dictionary:
	if not InputMap.has_action("special_fire"):
		SpecialWeapons.ensure_actions()
	return {
		"mg": Input.is_physical_key_pressed(KEY_J) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT),
		"rocket": Input.is_physical_key_pressed(KEY_K) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT),
		"special": Input.is_action_pressed("special_fire"),
		"special_next": Input.is_action_pressed("special_next"),
		"special_prev": Input.is_action_pressed("special_prev"),
	}


func is_local_human() -> bool:
	return true

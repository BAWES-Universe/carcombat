extends CarInput
class_name LocalCarInput

## Keyboard / gamepad through the named actions (CarController.ensure_actions and
## SpecialWeapons.ensure_actions). MG = J / left mouse, rocket = K / right mouse,
## now the named actions mg_fire / rocket_fire (UserSettings.ensure_weapon_actions,
## #25) so the settings menu can rebind them. Steer sensitivity and invert-Y come
## from UserSettings (#25); defaults (1.0 / off) are exactly the old behaviour.

func drive(_car) -> Dictionary:
	if not InputMap.has_action("jump"):
		CarController.ensure_actions()
	if not UserSettings._loaded:
		UserSettings.load_settings()
	var pitch := Input.get_action_strength("air_pitch_down") - Input.get_action_strength("air_pitch_up")
	return {
		"throttle": Input.get_action_strength("drive_forward") - Input.get_action_strength("drive_back"),
		"steer": clampf((Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right"))
			* UserSettings.sensitivity, -1.0, 1.0),
		"pitch": -pitch if UserSettings.invert_y else pitch,
		"roll": Input.get_action_strength("air_roll_left") - Input.get_action_strength("air_roll_right"),
		"handbrake": Input.is_action_pressed("powerslide"),
		"nitro": Input.is_action_pressed("boost"),
		"jump": Input.is_action_pressed("jump"),
	}


func weapons(_car) -> Dictionary:
	if not InputMap.has_action("special_fire"):
		SpecialWeapons.ensure_actions()
	if not InputMap.has_action("mg_fire"):
		UserSettings.ensure_weapon_actions()
	return {
		"mg": Input.is_action_pressed("mg_fire"),
		"rocket": Input.is_action_pressed("rocket_fire"),
		"special": Input.is_action_pressed("special_fire"),
		"special_next": Input.is_action_pressed("special_next"),
		"special_prev": Input.is_action_pressed("special_prev"),
	}


func is_local_human() -> bool:
	return true

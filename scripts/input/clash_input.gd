extends SeatInput

## Reuse the sport's driving and pad allocation. J/K/L belong to P2's handbrake,
## boost and jump, so neither car may poll the merged single-player actions.
const KEYS := [["F", "G", "E", "Q", "C"], ["U", "O", "Y", "H", "I"]]
const PAD := ["RB", "LB", "Y", "D-PAD", "R3"]


func legends() -> Array:
	return PAD if device() >= 0 else KEYS[seat]


func weapons(_car) -> Dictionary:
	var first := seat == 0
	var id := device()
	var gun := Input.is_physical_key_pressed(KEY_F if first else KEY_U)
	var rocket := Input.is_physical_key_pressed(KEY_G if first else KEY_O)
	var special := Input.is_physical_key_pressed(KEY_E if first else KEY_Y)
	var cycle := Input.is_physical_key_pressed(KEY_Q if first else KEY_H)
	if first:
		gun = gun or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		rocket = rocket or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if id >= 0:
		gun = gun or Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_SHOULDER)
		rocket = rocket or Input.is_joy_button_pressed(id, JOY_BUTTON_LEFT_SHOULDER)
		special = special or Input.is_joy_button_pressed(id, JOY_BUTTON_Y)
		cycle = cycle or Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_RIGHT)
	return {
		"mg": gun,
		"rocket": rocket,
		"special": special,
		"special_next": cycle,
		"special_prev": id >= 0 and Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_LEFT)
	}


func swivel() -> float:
	var id := device()
	return _axis(id, JOY_AXIS_RIGHT_X) if id >= 0 else 0.0

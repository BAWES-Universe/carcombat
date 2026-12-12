extends SeatInput

## Reuse the sport's driving and pad allocation. J/K/L belong to P2's handbrake,
## boost and jump, so neither car may poll the merged single-player actions.
const KEYS := [["F", "G", "E", "Q", "C"], ["U", "O", "Y", "H", "I"]]
const PAD_ACTIONS := ["mg_fire", "rocket_fire", "special_fire", "special_next"]


func legends() -> Array:
	var id := device()
	if id < 0:
		return KEYS[seat]
	var keys := []
	for action in PAD_ACTIONS:
		keys.append(UITheme.pad_label(UserSettings.pad_label(action), id))
	keys.append("R3")
	return keys


func weapons(_car) -> Dictionary:
	var first := seat == 0
	var id := device()
	var gun := Input.is_physical_key_pressed(KEY_F if first else KEY_U)
	var rocket := Input.is_physical_key_pressed(KEY_G if first else KEY_O)
	var special := Input.is_physical_key_pressed(KEY_E if first else KEY_Y)
	var cycle := Input.is_physical_key_pressed(KEY_Q if first else KEY_H)
	if first and mouse_armed:
		gun = gun or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		rocket = rocket or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	if id >= 0:
		gun = gun or _pressed(id, "mg_fire")
		rocket = rocket or _pressed(id, "rocket_fire")
		special = special or _pressed(id, "special_fire")
		cycle = cycle or _pressed(id, "special_next")
	return {
		"mg": gun,
		"rocket": rocket,
		"special": special,
		"special_next": cycle,
		"special_prev": id >= 0 and _pressed(id, "special_prev")
	}


func swivel() -> float:
	var id := device()
	return _axis(id, JOY_AXIS_RIGHT_X) if id >= 0 else 0.0

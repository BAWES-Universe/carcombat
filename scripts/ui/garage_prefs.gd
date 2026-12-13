extends RefCounted
## Only confirmed picks reach the profile. Keep the Steam Auto-Cloud file's
## plain integer format, using the same append-only roster order as last_driver.
const PASS := preload("res://scripts/game/driver_pass.gd")
const KEYS := ["primary", "guest"]


static func saved_wire(seat: int) -> String:
	var slot = PASS.book().get_value("garage", KEYS[seat], -1)
	if not slot is int or slot < 0 or slot >= CarRoster.ORDER.size():
		return ""
	var id: String = CarRoster.ORDER[slot]
	return CarRoster.wire(id, paint(id, seat))


static func paint(id: String, seat: int) -> String:
	var slot = PASS.book().get_value("driver_" + id, KEYS[seat], -1)
	if slot is int and slot >= 0 and slot < CarRoster.FINISHES.size():
		var choice: String = CarRoster.FINISHES[slot]
		if choice in CarRoster.finishes(id):
			return choice
	# Existing profiles and the original unlock rewards still set the default.
	return CarRoster.finish(id)


static func remember(seat: int, id: String, finish_name: String) -> void:
	if id not in CarRoster.ORDER or finish_name not in CarRoster.finishes(id):
		return
	var profile := PASS.book()
	var key: String = KEYS[seat]
	var slot := CarRoster.ORDER.find(id)
	var finish_slot := CarRoster.FINISHES.find(finish_name)
	if profile.get_value("garage", key, -1) == slot and profile.get_value("driver_" + id, key, -1) == finish_slot:
		return
	profile.set_value("garage", key, slot)
	profile.set_value("driver_" + id, key, finish_slot)
	if PASS.save() != OK:
		push_warning("Could not save the Garage selection. It will last for this session.")

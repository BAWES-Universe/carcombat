extends PickupField


## Only turbo pads in Heatball. No Combatant, health, weapon inventory or damage paths.
func _build_slots() -> void:
	for p in MapRegistry.active().pads:
		if p.kind == "heat":
			_add_slot(p.kind, p.pos, p.id)


func _active(car: RigidBody3D, _combat: Combatant) -> bool:
	# Online Heatball keeps Combat.ceasefire on for the whole game.
	return car.input_enabled


func _can_collect(_slot: Dictionary, car: RigidBody3D) -> bool:
	return car.heat < car.heat_max


func apply_pickup(s: Dictionary, car: RigidBody3D) -> void:
	car.add_heat(KINDS.heat.heat)
	s.ready_at = _clock + 5.0
	_set_armed(s, false)
	celebrate("heat", s.position, car, 0.0)

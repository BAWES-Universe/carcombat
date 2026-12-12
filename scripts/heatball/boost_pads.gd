extends PickupField


## Only turbo pads in Heatball. No Combatant, health, weapon inventory or damage paths.
func _build_slots() -> void:
	for p in MapRegistry.active().pads:
		if p.kind == "heat":
			_add_slot(p.kind, p.pos, p.id)


func _car_on_pad(pos: Vector3, cars: Array) -> RigidBody3D:
	for car in cars:
		if car.input_enabled and car.heat < car.heat_max and car.global_position.distance_to(pos) < RADIUS:
			return car
	return null


func apply_pickup(s: Dictionary, car: RigidBody3D) -> void:
	car.add_heat(KINDS.heat.heat)
	s.ready_at = _clock + 5.0
	_set_armed(s, false)
	AudioDirector.play_sfx("pickup", s.position)

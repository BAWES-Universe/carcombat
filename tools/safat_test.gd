extends SceneTree
## Route and clearance regressions on Safat Airfield.
## godot --headless --path . -s tools/safat_test.gd
var _failures := 0
var _space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	_check_field.call_deferred()


func _check_field() -> void:
	var field := Node3D.new()
	root.add_child(field)
	var world := MapRegistry.load_map("safat", field)
	var map := MapRegistry.active()
	await physics_frame
	await physics_frame
	_space = field.get_world_3d().direct_space_state
	_check("supports Dust Crown", map.supports("royale") and map.spawns_in(MapDef.GROUP_FFA).size() >= 16)
	_check("open runway through arrivals", _clear(Vector3(0, 1, 168), Vector3(0, 1, -168)))
	_check("cargo plane shortcut", _clear(Vector3(50, 1, 60), Vector3(120, 1, 60)))
	_check("maintenance tunnel", _clear(Vector3(-123, 1, 62), Vector3(-50, 1, 62)))
	_check("wing pickup", absf(_height(108, 67) - 11.57) < 0.1)
	_check("arrivals deck", is_equal_approx(_height(0, -59), 10))
	_check("freighter has a roof", _height(84, 60) > 14)
	_check("service deck", is_equal_approx(_height(-83, 62), 7))
	for s: int in [-1, 1]:
		for end: int in [-1, 1]:
			var h := _height(66 * s, -59 + 44 * end)
			_check("continuous approach %d %d" % [s, end], absf(h - 5) < 0.1)
		var gate := world.get_node("WestBaggage" if s < 0 else "EastBaggage") as Destructible
		var a := Vector3(s * 39, 1, -17)
		var b := Vector3(s * 39, 1, -95)
		_check("closed " + gate.name, not _clear(a, b) and map.route(a, b).x == 0)
		gate.hit(gate.max_hp)
		await physics_frame
		_check("open " + gate.name, _clear(a, b) and map.route(a, b).x == a.x)
		gate.restore()
		await physics_frame
		_check("reset " + gate.name, not _clear(a, b) and map.route(a, b).x == 0)
	field.queue_free()
	await process_frame
	await process_frame
	await _wing_jump()
	print("SAFAT_TEST_DONE fails=", _failures)
	quit(_failures)


func _clear(a: Vector3, b: Vector3) -> bool:
	# A swept box checks headroom and both flanks along the entire path.
	var q := PhysicsShapeQueryParameters3D.new()
	var car := BoxShape3D.new()
	car.size = Vector3(4, 1.9, 4)
	q.shape = car
	q.transform = Transform3D(Basis.IDENTITY, a)
	q.motion = b - a
	return _space.cast_motion(q)[0] == 1.0


func _height(x: float, z: float) -> float:
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 17, z), Vector3(x, -1, z)))
	return hit.position.y if hit.has("position") else -1.0


func _check(label: String, ok: bool) -> void:
	print(("  PASS " if ok else "  FAIL ") + label)
	if not ok:
		_failures += 1


# The takeoff and wing are separate surfaces. A collision query alone would
# miss an impossible jump or a car clearing the pickup at normal full throttle.
func _wing_jump() -> void:
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = {"map": "safat", "countdown": 0.0, "bots": 0, "autostart": true}
	root.add_child(scene)
	var audio = scene.get_node_or_null("AudioDirector")
	if audio:
		audio.queue_free()
	await physics_frame
	await physics_frame
	var car = scene.get_node("Car")
	var slot: Dictionary = scene.get_node("Game").pickups.slot_by_id("power_4")
	car.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(108, 1.35, -12))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.use_override = true
	car.override_in = {
		"throttle": 1.0, "steer": 0.0, "handbrake": false, "nitro": false, "jump": false, "pitch": 0.0, "roll": 0.0
	}
	var taken := false
	for i in 300:
		await physics_frame
		if not slot.ready and car.global_position.distance_to(slot.position) < PickupField.RADIUS + 1:
			taken = true
		if car.global_position.z > 90:
			break
	_check("full throttle takes wing pickup and clears freighter", taken and car.global_position.z > 90)
	var field := scene.get_node("Game").pickups as PickupField
	field.reset()
	var sp := SpecialWeapons.of(car.get_node("Combat"))
	car.global_position = Vector3(108, 1.35, 67)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.override_in.throttle = 0.0
	for i in 8:
		await physics_frame
	_check("driving underneath leaves the wing armed", slot.ready and sp.count("power") == 0)

	# Hold jump just before the lip. At boost speed the chassis clips the
	# floating badge while missing the original floor sphere entirely.
	for boost in [false, true]:
		field.reset()
		car.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(108, 1.35, -12))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.heat = 100.0
		car.override_in = {"throttle": 1.0, "nitro": boost, "jump": false}
		var flight := false
		var height := 0.0
		var speed := 0.0
		for i in 300:
			await physics_frame
			if car.global_position.z >= 47:
				car.override_in.jump = true
			if not slot.ready and not flight:
				height = car.global_position.y - slot.position.y
				speed = car.speed_kmh
				flight = car.airborne
			if car.global_position.z > 80:
				break
		print("WING boost=%s speed=%.1f km/h over_deck=%.2f m" % [boost, speed, height])
		_check("airborne jump grants exactly one round, boost=%s" % boost,
			flight and height > 3.0 and speed > (190 if boost else 110) and sp.count("power") == 1)
	scene.queue_free()
	await process_frame
	await process_frame

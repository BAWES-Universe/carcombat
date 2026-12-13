extends SceneTree
## Drive real cars on both finished maps. No boost, jump input or initial push.
## godot --headless --fixed-fps 60 --path . -s tools/frontier_terrain_test.gd

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL ", what)
		_fails += 1


func _run() -> void:
	for id: String in ["wafra", "jal"]:
		var map := Node3D.new()
		root.add_child(map)
		MapRegistry.load_map(id, map)
		await physics_frame
		if id == "wafra":
			await _drive(map, "Glass Farms", Vector2(512, 240), Vector3.RIGHT, 235, 18, 1.7)
			await _drive(map, "Western wadi", Vector2(-40, -120), Vector3.LEFT, 248, 15, 1.5)
		else:
			var heading := Vector3.RIGHT.rotated(Vector3.UP, PI / 8)
			await _drive(map, "Quarry ridge", Vector2(heading.x, heading.z) * 835, heading, 336, 100, 0.3)
		map.queue_free()
		await process_frame
	print("FRONTIER_TERRAIN_TEST_DONE fails=", _fails)
	quit(_fails)


func _drive(map: Node3D, label: String, p: Vector2, heading: Vector3, target: float, height: float, air: float) -> void:
	var origin := Vector3(p.x, 0, p.y)
	var cast := PhysicsRayQueryParameters3D.create(origin + Vector3.UP * 120, origin + Vector3.DOWN * 20, 1)
	var floor_hit := map.get_world_3d().direct_space_state.intersect_ray(cast)
	_check(not floor_hit.is_empty(), "run-up " + label)
	if floor_hit.is_empty():
		return
	var car = load("res://scenes/car/car.tscn").instantiate()
	car.transform = Transform3D(Basis.looking_at(heading), floor_hit.position + Vector3.UP * 1.3)
	map.add_child(car)
	car.use_override = true
	car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false, "nitro": false,
			"jump": false, "pitch": 0.0, "roll": 0.0}
	var peak := 0.0
	var travel := 0.0
	var airborne := 0
	var longest := 0
	var hz := Engine.physics_ticks_per_second
	for tick in hz * 12:
		await physics_frame
		peak = maxf(car.position.y, peak)
		travel = heading.dot(car.position - origin)
		if tick >= hz and car.grounded_wheels == 0:
			airborne += 1
			longest = maxi(longest, airborne)
		else:
			airborne = 0
		if travel >= target and car.grounded_wheels >= 3:
			break
	var seconds := float(longest) / hz
	var speed: float = car.linear_velocity.dot(heading) * 3.6
	print("%s: %.1f m, peak %.1f m, %.2f s airborne, exit %.1f km/h" % [label, travel, peak, seconds, speed])
	_check(peak >= height and seconds >= air, label + " crest")
	_check(travel >= target and car.grounded_wheels >= 3, label + " lands")
	_check(speed >= 80 and car.global_basis.y.y > 0.88, label + " exits at speed and upright")
	car.queue_free()
	await process_frame

extends SceneTree
## Godot --headless --path . -s tools/wafra_test.gd
## Probe the real physics shapes, including both levels where roads overlap.
var _space: PhysicsDirectSpaceState3D
var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, what: String) -> void:
	if not condition:
		printerr("FAIL ", what)
		_fails += 1


func _ground(p: Vector3, label: String) -> void:
	var ray := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.4, p + Vector3.DOWN * 1.4, 1)
	var hit := _space.intersect_ray(ray)
	_check(not hit.is_empty() and absf(hit.position.y - p.y) < 0.08, "%s support at %s" % [label, p])


func _run() -> void:
	var def := MapRegistry.get_def("wafra")
	var terrain := Node3D.new()
	root.add_child(terrain)
	def.build(terrain)
	await physics_frame
	await physics_frame
	_space = terrain.get_world_3d().direct_space_state
	var grid := def.spawns_in(MapDef.GROUP_FFA)
	_check(grid.size() == 32, "32 royale seats")
	_check(def.pads.size() >= 100, "loot across the map")
	_check(def.zones_of_type("district").size() == 9, "districts")
	_check(def.supports("royale"), "royale available")
	for seat in def.spawns:
		_ground(seat.pos - Vector3.UP * 1.3, seat.id)
	for a in grid:
		var nearest := INF
		for b in grid:
			if a.id != b.id:
				var diff: Vector3 = a.pos - b.pos
				_check(Vector2(diff.x, diff.z).length() >= 190.0, "grid spacing %s/%s" % [a.id, b.id])
		for pad in def.pads:
			nearest = minf(nearest, a.pos.distance_to(pad.pos))
		_check(nearest < 78.0, "starter cache for %s" % a.id)
	for pad in def.pads:
		_ground(pad.pos, pad.id)
	for deck in def.perches:
		for side: int in [-1, 1]:
			var slope: Vector3 = deck.pos + Vector3(24 * side, -3, 0)
			_ground(slope, "ramp " + deck.id)
		var below: Vector3 = deck.pos + Vector3.DOWN * 4
		_path(below, Vector3.BACK * 18, "loading bay " + deck.id)
	for side: int in [-1, 1]:
		for z: int in [-480, 0, 480]:
			var bridge := Vector3(224 * side, 0, z)
			_ground(bridge, "bridge")
			_path(bridge + Vector3.UP, Vector3.RIGHT * 79, "crossing")
			_path(bridge + Vector3.DOWN * 7, Vector3.BACK * 56, "underpass")
		_ground(Vector3(262 * side, 0, 0), "east-west finale")
		_ground(Vector3(0, 0, 262 * side), "north-south finale")
	print("WAFRA_TEST_DONE fails=", _fails, " seats=", grid.size(), " pads=", def.pads.size())
	quit(_fails)


func _path(p: Vector3, half: Vector3, label: String) -> void:
	var ray := PhysicsRayQueryParameters3D.create(p - half, p + half, 1)
	_check(_space.intersect_ray(ray).is_empty(), "%s lane %s" % [label, p])

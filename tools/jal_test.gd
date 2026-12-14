extends SceneTree
## Probe the real Jal Al-Zor floor, including both routes through each crossing.
## godot --headless --path . -s tools/jal_test.gd

var _failures := 0
var _space: PhysicsDirectSpaceState3D


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		printerr("FAIL ", what)
		_failures += 1


func _floor(p: Vector3, id: String, min_normal := 0.82) -> void:
	var hit := _space.intersect_ray(PhysicsRayQueryParameters3D.create(
			p + Vector3.UP * 1.8, p + Vector3.DOWN * 1.8, 1))
	_check(not hit.is_empty() and absf(hit.position.y - p.y) < 0.09 and hit.normal.y >= min_normal,
			"%s drivable at %s (hit=%s)" % [id, p, hit.get("normal")])


func _clear(a: Vector3, b: Vector3, id: String) -> void:
	var ray := PhysicsRayQueryParameters3D.create(a, b, 1)
	_check(_space.intersect_ray(ray).is_empty(), "%s clear from %s to %s" % [id, a, b])


func _run() -> void:
	var def := MapRegistry.get_def("jal")
	var root3d := Node3D.new()
	root.add_child(root3d)
	var world := MapRegistry.load_map("jal", root3d)
	await physics_frame
	await physics_frame
	_space = root3d.get_world_3d().direct_space_state
	var grid := def.spawns_in(MapDef.GROUP_FFA)
	_check(def.validate(PickupField.KINDS.keys()).is_empty(), "map and loot data")
	_check(def.supports("royale") and grid.size() == 32, "full royale roster")
	_check(def.spawns_in(MapDef.GROUP_TEAM_A).size() == 16 and def.spawns_in(MapDef.GROUP_TEAM_B).size() == 16, "both teams")
	_check(def.zones_of_type("district").size() == 9 and def.pads.size() > 100, "nine districts plus road loot")
	for seat in def.spawns:
		_floor(seat.pos - Vector3.UP * 1.3, seat.id, 0.95)
	for a in grid:
		for b in grid:
			if a.id != b.id:
				var v: Vector3 = a.pos - b.pos
				_check(Vector2(v.x, v.z).length() >= 200.0, "spawn spacing %s/%s" % [a.id, b.id])
		var nearest := INF
		for pad in def.pads:
			nearest = minf(nearest, a.pos.distance_to(pad.pos))
		_check(nearest <= 78.0, "starter loot for " + a.id)
	for p in def.pads + def.perches:
		_floor(p.pos, p.id)
	for zone in def.zones_of_type("district"):
		_floor(zone.pos, zone.name)
	for z: int in [0, 832]:
		var center := Vector3(0, 0, z)
		_clear(center + Vector3(-90, 2, 0), center + Vector3(90, 2, 0), "underpass")
		_clear(center + Vector3(0, 11, -98), center + Vector3(0, 11, 98), "bridge")
		for side: int in [-1, 1]:
			_floor(center + Vector3(0, 5, side * 92), "ramp")
			_floor(center + Vector3(0, 0, side * 128), "run-up")
	_floor(Vector3(0, -12, 352), "southern salt basin")
	_floor(Vector3(0, 26, -512), "north plateau")
	_check_shade(world)
	print("JAL_TEST_DONE fails=", _failures, " seats=", grid.size(), " pads=", def.pads.size())
	quit(_failures)


func _check_shade(world: Node3D) -> void:
	# Headless play omits visual-only plants. Exercise the placement pass
	# against the same survey and outcrops to catch an empty canyon.
	var garden := preload("res://scripts/world/jal_scrub.gd").new()
	garden.plant(world, preload("res://scripts/maps/jal_map.gd").DISTRICTS)
	var wash := Rect2(655, -110, 102, 85)
	var dates := 0
	var shade := 0
	for kind in ["palm", "acacia", "tamarisk"]:
		for batch: Array in garden._parcels.get(kind, {}).values():
			for pose: Transform3D in batch:
				var p := Vector2(pose.origin.x, pose.origin.z)
				if kind == "palm":
					var a := p.abs()
					var gap := minf(minf(a.x, a.y), minf(absf(a.x - a.y)*.7071, absf(a.length() - 832)))
					_check(gap >= 16, "palm on highway at %s" % p)
				if wash.has_point(p):
					_floor(pose.origin, "catchment " + kind)
					dates += int(kind == "palm")
					shade += 1
	_check(dates >= 3 and shade >= 16, "quarry catchments retained")

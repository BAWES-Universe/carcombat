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
	_check_orchards(terrain)
	_check_irrigation(terrain)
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


func _check_orchards(terrain: Node3D) -> void:
	# Probe the actual height field. A matching call to LAND.height() here
	# would mask stems suspended between two survey samples on a slope.
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	var exclusions: Array[RID] = []
	var stems := terrain.find_children("DatePalms_*", "StaticBody3D", false, false)
	for parcel: StaticBody3D in stems:
		exclusions.append(parcel.get_rid())
	query.exclude = exclusions
	var count := 0
	for parcel: StaticBody3D in stems:
		for col: CollisionShape3D in parcel.get_children():
			var cyl := col.shape as CylinderShape3D
			var root_pos := col.global_position - Vector3.UP * (0.5 * cyl.height)
			query.from = root_pos + Vector3.UP * 0.5
			query.to = root_pos - Vector3.UP * 0.5
			var hit := _space.intersect_ray(query)
			_check(not hit.is_empty() and absf(hit.position.y - root_pos.y) < .015,
					"tree grounded at %s" % root_pos)
			var p := Vector2(root_pos.x, root_pos.z).abs()
			var d := p.min((p - Vector2(480, 480)).abs())
			_check(minf(minf(d.x, d.y), absf(p.length() - 792)) >= 16,
					"tree clear of shoulder at %s" % root_pos)
			count += 1
	_check(count >= 580, "date palms and shelter belts preserved")


func _check_irrigation(terrain: Node3D) -> void:
	# Headless map builds omit decorative leaf fans. Exercise them against
	# the sampled ground and verify the mirrored swaths of harvested hay.
	var grower := preload("res://scripts/world/wafra_green.gd").new()
	grower._read_ground(terrain)
	grower._irrigation()
	var fields := {}
	var beds := {}
	for parcel: Array in grower._parcels.get("lucerne", {}).values():
		for shoot: Transform3D in parcel:
			var p := Vector2(shoot.origin.x, shoot.origin.z)
			var q := p.abs() - Vector2(640, 356)
			var harvested := (q.y > -42 and q.y < -30) or (q.y > -10 and q.y < 6)
			harvested = harvested or (q.y > 30 and q.y < 50 and q.x < 8)
			_check(not harvested and shoot.is_finite(), "clear harvest lane at %s" % p)
			_check(grower._road_gap(p) >= 16 and shoot.basis.y.length() < .65, "low shoots clear of shoulder at %s" % p)
			fields[p.sign()] = true
			# The two middle uncut beds inside the first wheel track have
			# no obstacles. Check for a continuous stand across the boom.
			if absf(absf(q.y) - 12.) < .5 and absf(q.x) < 10.:
				var key := Vector3(signf(p.x), signf(p.y), signf(q.y))
				beds.get_or_add(key, []).append(q.x)
	_check(fields.size() == 4, "lucerne under every irrigation boom")
	_check(beds.size() == 8, "uncut beds either side of each hub")
	for bed: Array in beds.values():
		bed.sort()
		_check(bed.front() <= -6 and bed.back() >= 6, "bed reaches both edges")
		for i in range(1, bed.size()):
			_check(bed[i] - bed[i-1] <= 4., "no random gaps in the lucerne")
	var budget := {"low": 8, "medium": 18, "high": 30}
	for detail: String in budget:
		var mesh: Mesh = grower.PLANTS.new().mesh("lucerne", detail)
		_check(mesh.get_surface_count() == 1 and mesh.get_aabb().is_finite(), "leaf fans " + detail)
		_check(mesh.get_faces().size() <= 3 * budget[detail], "leaf triangle budget " + detail)

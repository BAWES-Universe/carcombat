extends RefCounted
## Small sites between districts. The named ones are marked on the atlas,
## the rest are found by following the mast, pennants or machinery.
## [x, z, scene, cache, name, quarter turns] in metres on the terrain lattice.
const WAFRA := [
	[-320, -232, "camp", "power", "SADU CAMP", 0],
	[312, -232, "farm", "shield", "FARM SHOP", 1],
	[304, 240, "camp", "repair", "", 3],
	[-320, 232, "farm", "homing", "", 2],
	[-304, -672, "pump", "napalm", "WELL SIX", 1],
	[320, -664, "pump", "mines", "", 2],
	[320, 664, "farm", "power", "HAY SILOS", 3],
	[-312, 672, "camp", "freeze", "", 0],
	[-864, -240, "pump", "shield", "CRUDE LINE", 0],
	[864, -232, "camp", "homing", "", 3],
	[872, 224, "pump", "repair", "", 0],
	[-888, 216, "farm", "shield", "", 1],
	[-544, -784, "camp", "repair", "", 2],
	[568, -752, "farm", "freeze", "", 2],
	[544, 776, "camp", "homing", "", 1],
	[-552, 784, "farm", "napalm", "DAIRY", 0],
]
const JAL := [
	[-560, -312, "camp", "power", "HIGH CAMP", 1],
	[-288, -608, "pump", "shield", "", 0],
	[168, -616, "camp", "freeze", "", 0],
	[592, -160, "pump", "mines", "", 3],
	[560, 320, "pump", "shield", "WELL NINE", 0],
	[296, 584, "camp", "repair", "", 3],
	[-168, 576, "camp", "freeze", "", 3],
	[-584, 328, "pump", "napalm", "", 1],
	[1040, 184, "pump", "homing", "OIL SANDS", 0],
	[-1024, 224, "camp", "repair", "", 2],
	[-1040, -184, "pump", "repair", "", 1],
	[-184, -1016, "camp", "shield", "FALCON HILL", 0],
	[168, -1056, "camp", "homing", "", 2],
	[1048, -168, "camp", "power", "", 3],
	[280, 1280, "dhow", "power", "DRY DOCK", 0],
	[-272, 1280, "dhow", "repair", "", 2],
	[-784, 968, "dhow", "shield", "PEARL BAY", 1],
	[736, 984, "dhow", "napalm", "", 3],
	[160, 1040, "dhow", "freeze", "", 0],
	[-200, 1048, "camp", "mines", "", 2],
]

# Each 64 m cell overlaps at most one grading disk on the current layouts.
static var _cells := {}


static func _key(id: String, x: float, z: float) -> int:
	return (0 if id == "jal" else 10000) + floori(x / 64) + 100 * floori(z / 64)


static func _nearest(id: String, x: float, z: float) -> Vector2:
	if _cells.is_empty():
		for map: String in ["jal", "wafra"]:
			for entry in JAL if map == "jal" else WAFRA:
				for dx: int in [-64, 0, 64]:
					for dz: int in [-64, 0, 64]:
						_cells[_key(map, entry[0] + dx, entry[1] + dz)] = Vector2(entry[0], entry[1])
	return _cells.get(_key(id, x, z), Vector2.INF)


static func occupied(id: String, x: float, z: float) -> bool:
	return _nearest(id, x, z).distance_squared_to(Vector2(x, z)) < 34.0 * 34.0


static func grade(id: String, x: float, z: float, ground: float, sample: Callable) -> float:
	var center := _nearest(id, x, z)
	var distance := center.distance_to(Vector2(x, z))
	if distance >= 64:
		return ground
	return lerpf(sample.call(center.x, center.y), ground, smoothstep(24.0, 64.0, distance))


static func _site(entry: Array, height: Callable) -> Vector3:
	var x: int = entry[0]
	var z: int = entry[1]
	return Vector3(x, height.call(x, z), z)


static func register(arena: MapDef, height: Callable) -> void:
	var stops := JAL if arena.id == "jal" else WAFRA
	var i := 0
	for item in stops:
		if item[4] == "":
			continue
		var center := _site(item, height)
		arena.zones["poi_%d" % i] = {"type": "poi", "name": item[4], "pos": center, "radius": 54.0}
		# The route marker is in the open, four car lengths from the next exit.
		var entry := center + Vector3(0, 0, 16).rotated(Vector3.UP, item[5] * PI * 0.5).round()
		arena.pads.append({"id": "relay_%03d" % arena.pads.size(), "kind": "heat", "pos": entry})
		i += 1
	for item in stops:
		# The better item is always under cover. These never displace an old
		# pad ID. A map export keeps authority, markers and timers identical.
		arena.pads.append({"id": "%s_%03d" % [item[3], arena.pads.size()],
			"kind": item[3], "pos": _site(item, height)})


static func build(parent: Node3D, id: String, height: Callable) -> void:
	var art := preload("res://scripts/world/frontier_workshop.gd").new()
	for item in JAL if id == "jal" else WAFRA:
		var body := StaticBody3D.new()
		body.name = "Trail_%s_%d_%d" % [item[4] if item[4] else item[2], item[0], item[1]]
		body.set_meta(&"supply_stop", true)
		body.position = _site(item, height)
		body.rotation.y = item[5] * PI * 0.5
		parent.add_child(body)
		_cover(body, item[2])
		if DisplayServer.get_name() != "headless":
			art.dress(body, item)


static func _shape(body: StaticBody3D, pos: Vector3, shape: Shape3D, rotation := Vector3.ZERO) -> void:
	var node := CollisionShape3D.new()
	node.position = pos
	node.rotation = rotation
	node.shape = shape
	body.add_child(node)


static func _slab(body: StaticBody3D, center: Vector3, span: Vector3, angle := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = span
	_shape(body, center, shape, Vector3(0, 0, angle))


static func _tank(body: StaticBody3D, x: float, z: float, height: float, radius: float) -> void:
	var cylinder := CylinderShape3D.new()
	cylinder.height = height
	cylinder.radius = radius
	_shape(body, Vector3(x, height * 0.5, z), cylinder)


## Match the silhouette, while leaving a through route at least 12 m wide.
## Fine ropes, tassels, hay and rigging cannot snag a drifting car.
static func _cover(body: StaticBody3D, kind: String) -> void:
	match kind:
		"camp":
			for side: int in [-1, 1]:
				_slab(body, Vector3(side * 9.1, 2.1, 0), Vector3(0.55, 4.5, 19.6))
				_slab(body, Vector3(side * 8.0, 0.42, 0), Vector3(1.85, 0.88, 15.2))
				_slab(body, Vector3(side * 4.6, 5.75, 0), Vector3(9.9, 0.45, 20.5), -0.287 * side)
				_tank(body, -14.0 * side, 10.5 * side, 3.1, 1.63)
		"farm":
			for z: int in [-6, 6]:
				_tank(body, -11.8, z, 9.2 if z < 0 else 11.7, 4.18)
			_slab(body, Vector3(10.7, 1.05, 0), Vector3(5.6, 2.1, 18.0))
			_slab(body, Vector3(13.3, 3.7, 0), Vector3(0.36, 3.2, 18.0))
			_slab(body, Vector3(10.6, 5.23, 0), Vector3(8.8, 0.33, 20.4), 0.16)
			_slab(body, Vector3(9.2, 1.35, 13), Vector3(4.0, 2.7, 4.2))
		"pump":
			_slab(body, Vector3(-10.8, 1.05, 0), Vector3(6.7, 2.1, 17.0))
			_slab(body, Vector3(-10.8, 5.5, 0), Vector3(1.7, 7.0, 2.1))
			_slab(body, Vector3(-10.8, 9.5, 0), Vector3(1.7, 1.7, 13.8))
			_slab(body, Vector3(-10.8, 3.6, 5.5), Vector3(4.1, 3.2, 4.5))
			_tank(body, 11.5, -6.5, 7.7, 4.18)
			_tank(body, 11.5, 6.5, 6.4, 4.18)
			_tank(body, -15.8, -10, 18.5, 1.62)
		"dhow":
			# Taper both ends to the keel, including under the prow.
			var hull := ConvexPolygonShape3D.new()
			var points := PackedVector3Array()
			for z: int in [-14, -8, 0, 8, 14]:
				var width := 0.36 if absi(z) == 14 else (3.08 if z != 0 else 3.92)
				for side: int in [-1, 1]:
					points.append(Vector3(-11 + width * side, 3.82 + 0.012 * z * z, z))
					points.append(Vector3(-11 + width * 0.72 * side, 0, z))
			hull.points = points
			_shape(body, Vector3.ZERO, hull)
			_slab(body, Vector3(9.1, 1.07, -1), Vector3(4.1, 2.15, 18.6))
			for z: int in [-12, 10]:
				_tank(body, 9.1, z, 3.6, 1.44)

extends RefCounted
## A shared field for offline drivers and map pins. The collider supplies
## elevation samples, including graded clearings and driveable cuts. Ignore
## props small enough to dodge with the driver's short-range feelers.
const CACHE := &"frontier_routes"
const FILE := "res://assets/frontier/%s_routes.res"
# Bump when grading or connectivity rules change. Geometry is checked separately.
const VERSION := 1

var grid := AStarGrid2D.new()
var _aisles := {}
var _signature: PackedByteArray
var _step: float
var _n: int
var _mid: int


static func for_world(world: Node3D, radius: float):
	if world.has_meta(CACHE):
		return world.get_meta(CACHE)
	var ground := world.get_node_or_null("Ground")
	if not ground or ground.get_child_count() == 0:
		return null
	var routes := new()
	routes.build(ground.get_child(0), world, radius)
	world.set_meta(CACHE, routes)
	return routes


## Returns true on a cache hit. The same survey runs in the bake tool and
## whenever the playable scene no longer matches the checked-in routes.
func build(ground: CollisionShape3D, world: Node3D, radius: float, use_cache := true) -> bool:
	_step = ground.scale.x
	var terrain := ground.shape as HeightMapShape3D
	_n = terrain.map_width
	_mid = _n / 2
	grid.region = Rect2i(-_mid, -_mid, _n, _n)
	grid.cell_size = Vector2.ONE * _step
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	var heights := terrain.map_data
	var closed := PackedByteArray()
	closed.resize(_n * _n)
	_cover(world, heights, closed)
	var id: String = world.get_meta(&"map_id", "")
	if id in ["wafra", "jal"]:
		# Hash the actual footprint, not scene nodes or platform-specific
		# transforms. Any change to a blocked cell invalidates the survey.
		var digest := HashingContext.new()
		digest.start(HashingContext.HASH_SHA256)
		digest.update(var_to_bytes([VERSION, _n, _step, radius]))
		digest.update(heights.to_byte_array())
		digest.update(closed)
		_signature = digest.finish()
		if use_cache and ResourceLoader.exists(FILE % id) and _restore(load(FILE % id)):
			return true
	_survey(heights, closed, radius)
	return false


func _restore(pack: Resource) -> bool:
	if not pack or pack.get_meta(&"signature", PackedByteArray()) != _signature:
		return false
	# Exact positions and aisle directions at each covered supply stop.
	if pack.get_meta(&"aisles", {}) != _aisles:
		return false
	var spans: PackedVector3Array = pack.get_meta(&"spans", PackedVector3Array())
	var gaps: PackedInt32Array = pack.get_meta(&"gaps", PackedInt32Array())
	var weights: PackedFloat32Array = pack.get_meta(&"weights", PackedFloat32Array())
	if spans.is_empty() or gaps.is_empty() or gaps.size() != weights.size():
		return false
	for run in spans:
		grid.fill_solid_region(Rect2i(int(run.x), int(run.y), int(run.z), 1), true)
	# Only non-default slopes are stored, in row-major order.
	var i := 0
	for k in gaps.size():
		i += gaps[k]
		grid.set_point_weight_scale(Vector2i(i % _n - _mid, i / _n - _mid), weights[k])
	return true


func _survey(heights: PackedFloat32Array, closed: PackedByteArray, radius: float) -> void:
	var reach := pow((radius - 5.0) / _step, 2)
	for z in range(-_mid, _mid + 1):
		for x in range(-_mid, _mid + 1):
			var i := (z + _mid) * _n + x + _mid
			if x * x + z * z >= reach:
				closed[i] = 1
				continue
			# Godot's height samples are already divided by the grid pitch.
			# The worst adjacent grade catches a cliff even at a sharp crest.
			var h := heights[i]
			var dx := maxf(absf(h - heights[i - 1]), absf(h - heights[i + 1]))
			var dz := maxf(absf(h - heights[i - _n]), absf(h - heights[i + _n]))
			var slope2 := dx * dx + dz * dz
			if maxf(dx, dz) > 0.66:
				closed[i] = 1
			elif slope2 > 0.04:
				grid.set_point_weight_scale(Vector2i(x, z), 1.0 + slope2 * 2.5)
	_connect(closed)


func _cover(world: Node3D, heights: PackedFloat32Array, closed: PackedByteArray) -> void:
	for node: CollisionShape3D in world.find_children("*", "CollisionShape3D", true, false):
		var body := node.get_parent()
		if node.disabled or not body is StaticBody3D or body.has_meta("destructible") or body.name == &"ArenaBounds":
			continue
		if body.has_meta(&"supply_stop"):
			var site: Vector3 = body.global_position
			var aisle: Vector3 = body.global_basis.z
			_aisles[Vector2(site.x, site.z)] = Vector2(aisle.x, aisle.z)
		var shape := node.shape
		var half: Vector2
		var origin := node.global_position
		var bottom := origin.y
		if shape is ConvexPolygonShape3D and body.name == &"Outcrops":
			var radius2 := 0.0
			for v in shape.points:
				radius2 = maxf(radius2, v.x * v.x + v.z * v.z)
			half = Vector2.ONE * (sqrt(radius2) + 1.7)
		elif shape is CylinderShape3D:
			if shape.radius < 2.0:
				continue
			half = Vector2.ONE * (shape.radius + 2.0)
			bottom -= 0.5 * shape.height
		elif shape is BoxShape3D:
			# Decks, ramps, trim and canopies do not close the road below.
			if shape.size.y < 1.4 or absf(node.global_basis.y.y) < 0.99:
				continue
			var size: Vector3 = shape.size
			half = Vector2(size.x, size.z) * 0.5 + Vector2.ONE * 2.0
			bottom -= 0.5 * size.y
		else:
			continue
		var c := Vector2(origin.x, origin.z)
		var reach := Vector2.ONE * half.length()
		var lo := _cell(c - reach)
		var hi := _cell(c + reach)
		var yaw := node.global_rotation.y
		for z in range(lo.y, hi.y + 1):
			for x in range(lo.x, hi.x + 1):
				var i := (z + _mid) * _n + x + _mid
				if bottom > heights[i] * _step + 2.5:
					continue
				var delta := Vector2(x, z) * _step - c
				if not shape is BoxShape3D:
					if delta.length_squared() <= half.x * half.x:
						closed[i] = 1
				elif delta.rotated(yaw).abs().max(half) == half:
					closed[i] = 1


func _connect(closed: PackedByteArray) -> void:
	# Flood from the main through road. No unbounded searches for a
	# disconnected peak when a pursuit target jumps off the escarpment.
	var start := _mid * _n + _mid
	var queue := PackedInt32Array([start])
	closed[start] = 2
	var steps := PackedInt32Array([-1, 1, -_n, _n])
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		for delta in steps:
			var i := at + delta
			if closed[i] == 0:
				closed[i] = 2
				queue.append(i)
	for i in closed.size():
		if closed[i] != 2:
			grid.set_point_solid(Vector2i(i % _n - _mid, i / _n - _mid))


func _cell(p: Vector2) -> Vector2i:
	return Vector2i((p / _step).round()).clampi(-_mid, _mid)


func nearest(p: Vector2) -> Vector2i:
	var center := _cell(p)
	if not grid.is_point_solid(center):
		return center
	for r in range(1, _mid + 1):
		var best := INF
		var point: Vector2i
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1, 1 if absi(dx) == r else 2 * r):
				var cell := center + Vector2i(dx, dz)
				if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell):
					continue
				var d := p.distance_squared_to(Vector2(cell) * _step)
				if d < best:
					point = cell
					best = d
		if best < INF:
			return point
	return Vector2i.ZERO


## A cache under a canopy must be entered through one of its two
## open ends. Aiming for its centre too soon sends a car into the wall.
func approach(start: Vector2, goal: Vector2) -> Vector2:
	if goal not in _aisles:
		return goal
	var axis: Vector2 = _aisles[goal]
	var offset := start - goal
	var along := offset.dot(axis)
	if absf(offset.cross(axis)) < 8.0 or absf(along) > 42.0:
		return goal
	return goal + axis * (28.0 if along >= 0 else -28.0)


func path(start: Vector2, goal: Vector2) -> PackedVector2Array:
	return grid.get_point_path(nearest(start), nearest(goal))

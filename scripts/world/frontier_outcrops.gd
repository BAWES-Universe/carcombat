extends RefCounted
## Outcrops follow a contour or straddle a cut. The downhill shoulder is
## usually open. Collision and placement do not depend on graphics settings.
const STONE := preload("res://scripts/world/rock_survey.gd")
const STOPS := preload("res://scripts/world/frontier_stops.gd")
const BATCH := 650.0
var _height: Callable
var _jal: bool
var _rng := RandomNumberGenerator.new()
var _clear := PackedVector2Array()
var _sites := PackedVector2Array()
var _body: StaticBody3D
var _batches := {}


func build(parent: Node3D, map: MapDef, terrain: Callable) -> void:
	_height = terrain
	_jal = map.id == "jal"
	_rng.seed = 1881 if _jal else 306
	for row in map.spawns + map.pads + map.perches + map.waypoints:
		_clear.append(Vector2(row.pos.x, row.pos.z))
	_body = StaticBody3D.new()
	_body.name = "Outcrops"
	parent.add_child(_body)
	if _jal:
		# Drive the canyon floor or take the long grade between two passes.
		# Build broken runs along the cut rather than a regular avenue.
		for arm in 8:
			var axis := Vector2.RIGHT.rotated(arm * PI / 4)
			for side: int in [-1, 1]:
				for i in 5:
					var dist := _rng.randf_range(218, 666) if i < 3 else _rng.randf_range(1004, 1295)
					var start := axis * dist + axis.orthogonal() * side * _rng.randf_range(36, 92)
					_group(start, _rng.randf_range(10, 23), axis.angle(), true)
	# Independent outlying strata and scatter. Leave the bridge channels,
	# town aprons, grid, racing lines and crests unobstructed.
	for k in (380 if _jal else 266):
		var p := Vector2.RIGHT.rotated(_rng.randf_range(-PI, PI)) * sqrt(_rng.randf()) * (1344 if _jal else 1012)
		if not _jal and p.x < 0 and absf(p.y + 120) < 33:
			continue
		if not _jal and (absf(absf(p.x) - 224) < 39 or absf(p.y - 240) < 36 and p.x > 464):
			continue
		var edge := _rng.randf_range(4.2, 15.5 if _jal else 11.0)
		var gradient := Vector2(_y(p + Vector2(6, 0)) - _y(p - Vector2(6, 0)),
			_y(p + Vector2(0, 6)) - _y(p - Vector2(0, 6)))
		_group(p, edge, gradient.angle() + PI / 2, gradient.length() > 6.8)
	if DisplayServer.get_name() != "headless":
		_scatter(parent)


func _y(p: Vector2) -> float:
	return _height.call(p.x, p.y)


func _open(p: Vector2, margin: float) -> bool:
	var r := p.length()
	var a := p.abs()
	if STOPS.occupied("jal" if _jal else "wafra", p.x, p.y):
		return false
	if _jal:
		var axis := minf(a.x, a.y)
		var diag := absf(a.x - a.y) * 0.7071
		var crest := absf(axis * 0.92388 - maxf(a.x, a.y) * 0.38268)
		var ring := absf(r - 832.0)
		if minf(minf(axis, diag), minf(ring, crest)) < margin + 17 or r < 167 or r > 1360:
			return false
		if Vector2(ring, minf(axis, diag)).length() < margin + 122:
			return false
	else:
		var x := minf(a.x, absf(a.x - 480))
		var z := minf(a.y, absf(a.y - 480))
		if minf(absf(r - 792), minf(x, z)) < margin + 23 or r > 994 or maxf(x, z) < margin + 118:
			return false
		if absf(a.x - preload("res://scripts/world/wafra_land.gd").wadi(p.y)) < margin + 19:
			return false
	for marker in _clear:
		if p.distance_squared_to(marker) < (margin + 12) * (margin + 12):
			return false
	return true


func _group(p: Vector2, span: float, angle: float, cliff: bool) -> void:
	if not _open(p, span * 0.72):
		return
	for other in _sites:
		if p.distance_squared_to(other) < 52 * 52:
			return
	_sites.append(p)
	angle += _rng.randf_range(-0.31, 0.31)
	var count := _rng.randi_range(3, 5) if cliff else _rng.randi_range(1, 3)
	for j in count:
		var lane := Vector2.RIGHT.rotated(angle)
		var s := span * (1.0 if j == 0 else _rng.randf_range(0.26, 0.78))
		var offset := p
		if j:
			offset += lane * span * (0.5 + 0.26 * j) * (-1 if j % 2 else 1)
			offset += lane.orthogonal() * span * _rng.randf_range(-0.49, 0.49)
			if not _open(offset, s * 0.71):
				continue
		var broad := cliff and j < 2
		var kind := _rng.randi_range(4, 5) if broad else _rng.randi_range(0, 3)
		var h := s * _rng.randf_range(0.53, 1.02) if broad else s * _rng.randf_range(0.29, 0.77)
		var depth := s * _rng.randf_range(0.51, 0.9)
		var foot := Vector3(offset.x, _y(offset) - h * 0.22 - 0.28, offset.y)
		var spin := -angle + _rng.randf_range(-0.24, 0.24) + PI * (j % 2)
		var basis := Basis(Vector3.UP, spin).scaled_local(Vector3(s, h, depth))
		var transform := Transform3D(basis, foot)
		var shape := ConvexPolygonShape3D.new()
		var points: PackedVector3Array = STONE.hulls[kind]
		shape.points = Transform3D(basis, Vector3.ZERO) * points
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = foot
		_body.add_child(col)
		if DisplayServer.get_name() == "headless":
			continue
		var tile := Vector3i(floori(offset.x / BATCH), kind, floori(offset.y / BATCH))
		if not _batches.has(tile):
			_batches[tile] = []
		_batches[tile].append(transform)


func _scatter(parent: Node3D) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/shaders/frontier_rock.gdshader")
	material.set_shader_parameter("cliff", preload("res://assets/frontier/cliff_side_diff_1k.jpg"))
	material.set_shader_parameter("fissure", preload("res://assets/frontier/rock_face_03_diff_1k.jpg"))
	material.set_shader_parameter("jal", _jal)
	var scans: Array[Mesh] = []
	for model in STONE.NAMES:
		scans.append(load("res://assets/frontier/" + model + ".obj"))
	for key: Vector3i in _batches:
		var transforms: Array = _batches[key]
		var group := MultiMesh.new()
		group.mesh = scans[key.y]
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.instance_count = transforms.size()
		for i in transforms.size():
			group.set_instance_transform(i, transforms[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = group
		instance.material_override = material
		parent.add_child(instance)
	_scree(parent, material)


# Thin scales of weathered cap rock, embedded in the actual triangles.
# Limit their relief on traversable ground. The separate outcrops above
# provide all the substantial cover, with hulls on the client and server.
func _scree(parent: Node3D, material: ShaderMaterial) -> void:
	var shape: HeightMapShape3D = parent.get_node("Ground").get_child(0).shape
	var n := shape.map_width
	var h := shape.map_data
	var half := (n - 1) * 4
	var lean := PostFX.quality() == "performance"
	var tiles := {}
	var dice := RandomNumberGenerator.new()
	dice.seed = 1438
	for z in n - 1:
		for x in n - 1:
			var i := x + z * n
			var dx := h[i] - h[i + 1]
			var dz := h[i] - h[i + n]
			var grade := dx*dx + dz*dz
			if grade < 0.16 or dice.randf() * 0.78 > grade:
				continue
			var px := x * 8 - half
			var pz := z * 8 - half
			if px*px + pz*pz > (1946000 if _jal else 1150000):
				continue
			# Concentrate the exposed rock in seams, broken into runs by
			# side washes. Keep quiet stretches of sand between them.
			var joint := sin(px*.094 + pz*.036) + cos(pz*.124 - px*.05)
			if joint + .58*sin(h[i]*3.2) < .48:
				continue
			var tile := Vector2i(x / 22, z / 22)
			if not tiles.has(tile):
				tiles[tile] = []
			# The upper triangle meets its neighbour on x + z = 8 m.
			var u := dice.randf_range(1.1, 5.4)
			var v := dice.randf_range(0.9, 7.3 - u)
			var centre := Vector3(px + u, h[i]*8.0 - dx*u - dz*v, pz + v)
			var normal := Vector3(dx, 1, dz).normalized()
			var ledge := normal.cross(Vector3.UP).normalized()
			var slope := ledge.cross(normal)
			var plane := Basis(ledge, normal, slope)
			var exposure := smoothstep(.18, 1.25, grade)
			for j in (2 if lean else 3):
				var spin := dice.randf_range(-.08, .08) + PI * dice.randi_range(0,1)
				var scale := (1.0 if j == 0 else 0.6) * dice.randf_range(.68, 1.0)
				var length := (1.7 + 7.4 * exposure) * scale
				var thickness := (.2 + .74 * exposure) * scale
				var size := Vector3(length, thickness, length * dice.randf_range(.12, .37))
				var foot := centre - normal * thickness * .57
				var basis := plane.rotated(normal, spin).scaled_local(size)
				tiles[tile].append(Transform3D(basis, foot))
				centre += ledge * dice.randf_range(-.3, .3) * length + slope * scale * dice.randf_range(.8, 2.2)
	var detail: ShaderMaterial = material.duplicate()
	detail.set_shader_parameter("chips", true)
	var piece: Mesh = load("res://assets/frontier/talus.obj")
	for tile in tiles:
		var group := MultiMesh.new()
		group.mesh = piece
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.instance_count = tiles[tile].size()
		for i in group.instance_count:
			group.set_instance_transform(i, tiles[tile][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = group
		node.material_override = detail
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visibility_range_end = 273 if lean else 339
		parent.add_child(node)

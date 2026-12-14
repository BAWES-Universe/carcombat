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
var _layout := []
var _batches := {}


func build(parent: Node3D, map: MapDef, terrain: Callable) -> void:
	_jal = map.id == "jal"
	var body := StaticBody3D.new()
	body.name = "Outcrops"
	# Preserve collider order. Computing thousands of clearance checks
	# and exact slope probes per match cost more than drawing the map.
	var ground := parent.get_node("Ground").get_child(0) as CollisionShape3D
	var layout: Array = ground.shape.get_meta(&"outcrops", [])
	if layout.is_empty():
		layout = survey(map, terrain)
	var visible := DisplayServer.get_name() != "headless"
	for item: Array in layout:
		var kind: int = item[0]
		var transform: Transform3D = item[1]
		var foot := transform.origin
		var shape := ConvexPolygonShape3D.new()
		var points: PackedVector3Array = STONE.hulls[kind]
		shape.points = Transform3D(transform.basis, Vector3.ZERO) * points
		var col := CollisionShape3D.new()
		col.shape = shape
		col.position = foot
		body.add_child(col)
		if visible:
			var tile := Vector3i(floori(foot.x / BATCH), kind, floori(foot.z / BATCH))
			_batches.get_or_add(tile, []).append(transform)
	# Submit the complete compound body to the broad phase once.
	parent.add_child(body)
	if visible:
		_scatter(parent, ground.shape, ground.scale.x)


func survey(map: MapDef, terrain: Callable) -> Array:
	_layout.clear()
	_sites.clear()
	_clear.clear()
	_height = terrain
	_jal = map.id == "jal"
	_rng.seed = 1881 if _jal else 306
	for row in map.spawns + map.pads + map.perches + map.waypoints:
		_clear.append(Vector2(row.pos.x, row.pos.z))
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
	return _layout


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
		_layout.append([kind, transform])


func _scatter(parent: Node3D, ground: HeightMapShape3D, cell: float) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/shaders/frontier_rock.gdshader")
	material.set_shader_parameter("cliff", load("res://assets/frontier/cliff_side_diff_1k.jpg"))
	material.set_shader_parameter("fissure", load("res://assets/frontier/shale.png" if _jal else "res://assets/frontier/rock_face_03_diff_1k.jpg"))
	material.set_shader_parameter("jal", _jal)
	var region := "jal" if _jal else "wafra"
	material.set_shader_parameter("survey", load("res://assets/frontier/" + region + "_light.png"))
	var lean := PostFX.light_terrain()
	material.set_shader_parameter("lean", lean)
	var heights := ground.map_data if _jal else PackedFloat32Array()
	var n := ground.map_width
	var scans: Array[Mesh] = []
	for model in STONE.NAMES:
		scans.append(load("res://assets/frontier/" + model + ".obj"))
	for key: Vector3i in _batches:
		var transforms: Array = _batches[key]
		var group := MultiMesh.new()
		group.mesh = scans[key.y]
		group.transform_format = MultiMesh.TRANSFORM_3D
		group.use_custom_data = _jal
		group.instance_count = transforms.size()
		for i in transforms.size():
			group.set_instance_transform(i, transforms[i])
			if _jal:
				# Use the same central differences as FrontierSurface so
				# embedded scans share the light of the parent cliff.
				var point: Vector3 = transforms[i].origin
				var x := roundi(point.x / cell + (n - 1) * .5)
				var z := roundi(point.z / cell + (n - 1) * .5)
				var j := z*n + x
				var normal := Vector3(heights[j-1] - heights[j+1], 2.,
					heights[j-n] - heights[j+n]).normalized()
				group.set_instance_custom_data(i, Color(normal.x, normal.y, normal.z, 0.))
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = group
		instance.material_override = material
		if lean:
			# Earlier use of the imported scan LODs, same convex hull and
			# full visible range for cover and long-range targeting.
			instance.lod_bias = 0.5
		parent.add_child(instance)

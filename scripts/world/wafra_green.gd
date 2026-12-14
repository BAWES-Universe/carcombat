extends RefCounted
## The plantation and the survey's windbreaks supply collision and keep
## their own random stream. Every additional stem is decorative.
const LAND := preload("res://scripts/world/wafra_land.gd")
const PLANTS := preload("res://scripts/world/frontier_plants.gd")
const STOPS := preload("res://scripts/world/frontier_stops.gd")
const TILE := 192.0
const ROAD_APRON := 14.0  # 10 m of pavement + 4 m of gravel
const ROOT_MARGIN := ROAD_APRON + 2.0
var _rng := RandomNumberGenerator.new()
var _tree_cells := {}
var _parcels := {}
var _heights := PackedFloat32Array()
var _width := 0
var _material := ShaderMaterial.new()
var _detail := "medium"
var _shelter := {}
var _basins := {}
var _outcrops := {}
var _jal := false


func build(parent: Node3D, districts: Array, starts: Array) -> void:
	_read_ground(parent)
	_rng.seed = 947
	for d in districts:
		var centre := Vector3(d[1], 0, d[2])
		for s: int in [-1, 1]:
			for i in range(2, 7):
				_palm(centre + Vector3(16.8 * s, 0, -16 * i))
				if i != 5 or s > 0 or not centre.is_zero_approx():
					_palm(centre + Vector3(16 * i * s, 0, -16.8))
	# The date plantation. Leave the centre open along the cache route.
	for side: int in [-1, 1]:
		for i in 6:
			for j in 6:
				if side > 0 and (j in [2, 3] or (i == 0 and j == 0)):
					continue
				_palm(Vector3(-480 - 26 - i * 15, 0, (26 + j * 14.5) * side), 14.5)
	for i in 6:
		for j in 5:
			_palm(Vector3(-480 + 37 + i * 14, 0, 34 + j * 15), 15.0)
	# Shelter belts run down the edge of the floodplain and access roads.
	# The perimeter highway crosses these lines in several places.
	for s: int in [-1, 1]:
		for i in range(7, 39):
			if i % 6 == 0 or i in [16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26]:
				continue
			_windbreak(Vector3(19 * s, 0, i * 23))
			_windbreak(Vector3(18 * s, 0, -i * 23))
			_windbreak(Vector3(480 + 18 * s, 0, i * 23))
			_windbreak(Vector3(-480 + 18 * s, 0, -i * 23))
		for z: int in [-775, -630, -232, 368, 611, 766]:
			for i in 6:
				var b := z + i * 13
				_windbreak(Vector3((LAND.wadi(b) - 16) * s, 0, b))
	for seat in starts:
		var home: Vector3 = seat.pos
		var sign_x := signf(home.x)
		var sign_z := signf(home.z)
		for i in 4:
			var v := home + Vector3((18 + i * 8) * sign_x, 0, (19 + i * 5) * sign_z)
			var q := Vector2(v.x, v.z)
			# Keep the original random stream even where a shoulder
			# has been widened. Reserve fruiting dates for dry uplands.
			if absf(q.length() - 792) > 14:
				if _road_gap(q) < 28 or absf(absf(v.x) - LAND.wadi(v.z)) < 64:
					_windbreak(v)
				else:
					_palm(v)
	for cell in _tree_cells:
		var points: Array = _tree_cells[cell]
		var trunks := StaticBody3D.new()
		trunks.name = "DatePalms_%d_%d" % [cell.x, cell.y]
		for xf: Transform3D in points:
			var h := xf.basis.y.length() * 8.9
			var col := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.height = h
			cyl.radius = 0.47
			col.shape = cyl
			col.position = xf.origin + Vector3.UP * (h * 0.5)
			trunks.add_child(col)
		parent.add_child(trunks)
	if DisplayServer.get_name() == "headless":
		return
	_begin_garden(parent, false)
	for points: Array in _tree_cells.values():
		for palm: Transform3D in points:
			var q := Vector2(palm.origin.x, palm.origin.z)
			var kind := "shelter" if _shelter.has(q) else "palm"
			_add(kind, palm)
	_wadi()
	_steppe(1810, 1045)
	_date_farm()
	_irrigation()
	if _detail != "low":
		_margins()
	_finish(parent)


func _windbreak(p: Vector3) -> void:
	_shelter[Vector2(p.x, p.z)] = true
	_palm(p)


func _road_gap(q: Vector2) -> float:
	var m := q.abs()
	var near := m.min((m - Vector2.ONE * 480.0).abs())
	return minf(minf(near.x, near.y), absf(q.length() - 792))


func _palm(p: Vector3, pitch := 0.0) -> void:
	var h := _rng.randf_range(0.74, 1.48)
	var rot := Basis(Vector3.UP, _rng.randf() * TAU)
	var q := Vector2(p.x, p.z)
	# Reject the *whole* tree at a crossing, including its collider. Consume
	# both random values first so downstream trees keep their sizes and yaw.
	if _road_gap(q) < ROOT_MARGIN:
		return
	if pitch > 0:
		_basins[q] = pitch
	var tile := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if not _tree_cells.has(tile):
		_tree_cells[tile] = []
	_tree_cells[tile].append(Transform3D(rot.scaled_local(Vector3(1, h, 1)), _at(q)))


func _read_ground(parent: Node3D) -> void:
	# Use the same triangle for collision, shadow and stem even on headless
	# navigation bakes. Analytic noise can differ by nearly a metre mid-cell.
	var ground := parent.get_node("Ground")
	var shape: HeightMapShape3D = ground.get_child(0).shape
	_heights = shape.map_data
	_width = shape.map_width


func _begin_garden(parent: Node3D, jal: bool) -> void:
	_detail = PostFX.foliage()
	_jal = jal
	_rng.seed = 254 if jal else 1976
	if jal:
		_read_ground(parent)
	if _detail == "low":
		_material.shader = preload("res://scripts/shaders/wafra_sparse.gdshader")
	else:
		_material.shader = preload("res://scripts/shaders/wafra_green.gdshader")
	_material.set_shader_parameter("foliage", load("res://assets/textures/frontier_flora.png"))
	# A shallow survey slope can still have a freestanding outcrop on it.
	# Index the existing collision hull footprints once, before planting.
	var stones := parent.get_node_or_null("Outcrops")
	if stones:
		for col: CollisionShape3D in stones.get_children():
			var shape_3d := col.shape as ConvexPolygonShape3D
			if not shape_3d:
				continue
			var centre := Vector2(col.position.x, col.position.z)
			var footprint := Rect2(centre, Vector2.ZERO)
			for p: Vector3 in shape_3d.points:
				footprint = footprint.expand(centre + Vector2(p.x, p.z))
			footprint = footprint.grow(1.1)
			for x in range(floori(footprint.position.x / 32), floori(footprint.end.x / 32) + 1):
				for y in range(floori(footprint.position.y / 32), floori(footprint.end.y / 32) + 1):
					var key := Vector2i(x, y)
					if not _outcrops.has(key):
						_outcrops[key] = []
					_outcrops[key].append(footprint)


func _at(q: Vector2, max_grade := INF) -> Vector3:
	var grid := q * 0.125 + Vector2.ONE * ((_width - 1) * 0.5)
	var i := floori(grid.y) * _width + floori(grid.x)
	var uv := grid - grid.floor()
	var a := _heights[i]
	var b := _heights[i+1]
	var c := _heights[i+_width]
	var d := _heights[i+_width+1]
	# A root may straddle the cell diagonal. Check both triangles before
	# accepting a decorative plant. Height samples are already in cell units.
	if max_grade != INF:
		var slope := maxf(Vector2(b-a, c-a).length_squared(), Vector2(d-c, d-b).length_squared())
		if slope > max_grade * max_grade:
			return Vector3.INF
	var h := a + uv.x * (b-a) + uv.y * (c-a)
	if uv.x + uv.y > 1:
		h = d + (1.0 - uv.y) * (b-d) + (1.0 - uv.x) * (c-d)
	return Vector3(q.x, h * 8.0, q.y)


func _add(group: String, xf: Transform3D, card := Rect2()) -> void:
	if not _parcels.has(group):
		_parcels[group] = {}
	var cells: Dictionary = _parcels[group]
	var key := Vector2i(floori(xf.origin.x / TILE), floori(xf.origin.z / TILE))
	if not cells.has(key):
		cells[key] = []
	var batch: Array = cells[key]
	batch.append(xf)
	if group == "meadow":
		batch.append(Color(card.position.x / 1024, card.position.y / 1024,
				card.size.x / 1024, card.size.y / 1024))


func _plant(kind: String, q: Vector2, height: float, width: float, card := Rect2()) -> void:
	var basis := Basis(Vector3.UP, _rng.randf() * TAU)
	var orient := basis.scaled_local(Vector3(width, height, width))
	var limit := 0.26 if kind == "palm" else (0.61 if kind == "meadow" else 0.43)
	var sector := Vector2i(floori(q.x / 32), floori(q.y / 32))
	if _outcrops.has(sector):
		for bounds: Rect2 in _outcrops[sector]:
			if bounds.has_point(q):
				return
	var ground := _at(q, limit)
	if ground.is_finite():
		_add(kind, Transform3D(orient, ground), card)


func _tuft(q: Vector2, card: Rect2, size: float) -> void:
	_plant("meadow", q, size, size * _rng.randf_range(0.94, 1.48), card)


func _offset(radius: float) -> Vector2:
	return Vector2.RIGHT.rotated(_rng.randf() * TAU) * (sqrt(_rng.randf()) * radius)


func _clear(q: Vector2, margin: float) -> bool:
	# Leave pickups, main lanes, narrow gravel trails and jump approaches open.
	var r := q.length()
	var a := q.abs()
	if _jal:
		if minf(minf(a.x, a.y), absf(r - 832.0)) < margin or absf(a.x-a.y) < margin*1.42:
			return false
		if q.x > 0 and q.y < 0 and absf(minf(a.x, a.y)*0.924 - maxf(a.x, a.y)*0.383) < margin:
			return false
		if maxf(a.x, a.y) < 107 or (absf(r-832) < 111 and minf(minf(a.x, a.y), absf(a.x-a.y) * 0.707) < 107):
			return false
		return not STOPS.occupied("jal", q.x, q.y)
	var dx := minf(a.x, absf(a.x - 480))
	var dz := minf(a.y, absf(a.y - 480))
	if minf(dx, dz) < margin or maxf(dx, dz) < 110 or absf(r - 792) < margin:
		return false
	if q.x > 478 and absf(q.y - 240) < 25:
		return false
	return not STOPS.occupied("wafra", q.x, q.y)


func _steppe(samples: int, radius: float) -> void:
	# Wind-scattered saltbush, dry grass and an occasional umbrella thorn.
	# Tree layout is shared by every preset, including the laptop tier.
	_rng.seed = 211 if _jal else 334
	for i in samples:
		var q := _offset(radius)
		if _detail == "low" and i % 31 != 0:
			continue
		if not _clear(q, 23):
			continue
		var density := sin(q.x*0.046 + q.y*0.013) + cos(q.y*0.057)
		if i % 31 == 0 and density > 0.12 and _at(q).y < 20:
			_plant("acacia", q, _rng.randf_range(0.62, 1.11), 0.86)
		if _detail != "low":
			var saved := _rng.state
			if density > 0.36:
				_drift(q, false)
			else:
				_tuft(q, PLANTS.DESERT, _rng.randf_range(0.76, 1.21))
			_rng.state = saved


func _drift(q: Vector2, wet: bool) -> void:
	# Isolated tussocks follow the prevailing shamal, not a carpet of turf.
	var grass := PLANTS.TAMARISK if wet else PLANTS.DESERT
	var tangent := Vector2(0.92, 0.39).rotated(_rng.randf_range(-0.38, 0.38))
	var length := _rng.randf_range(2.6, 6.4)
	_tuft(q, PLANTS.SALTBUSH, _rng.randf_range(1.11, 1.82))
	for i in (5 if _detail == "high" else 2):
		var d := _rng.randf_range(-1, 1)
		var at := q + length * (tangent * d + tangent.orthogonal() * d*d * 0.43) + _offset(1.7)
		var size := (1.12 - 0.57 * absf(d)) * _rng.randf_range(0.68, 1.23)
		_tuft(at, grass, size)


func _margins() -> void:
	for site in (STOPS.JAL if _jal else STOPS.WAFRA):
		var center := Vector2(site[0], site[1])
		for i in 10:
			var at := center + Vector2.RIGHT.rotated(2.4 * i) * _rng.randf_range(45, 65)
			if _clear(at, 22):
				_drift(at, site[2] in ["dhow", "farm"])


func _wadi() -> void:
	for side: int in [-1, 1]:
		for i in 71:
			var z := -902.0 + 25.0 * i
			if cos(z * 0.057) < -0.38:
				continue
			var bank := 1 if (i/11)%2 else -1
			var center := Vector2(side * (LAND.wadi(z) + 39 * bank), z)
			_oasis(center, 13, 3, false)
	for s: int in [-1, 1]:
		for t: int in [-1, 1]:
			for origin in [Vector2(403*s, 186*t), Vector2(530*s, 645*t), Vector2(114*s, 549*t), Vector2(733*s, 43*t)]:
				_oasis(origin, 32, 12)


func _oasis(center: Vector2, radius: float, count: int, irrigated := true) -> void:
	for i in count:
		var q := center + _offset(radius)
		if not _clear(q, 30):
			continue
		var k := _rng.randf()
		if irrigated and k < 0.48 and (_jal or absf(absf(q.x) - LAND.wadi(q.y)) > 62):
			_plant("palm", q, _rng.randf_range(0.69, 1.18), _rng.randf_range(0.69, 1.01))
		elif k < 0.62:
			_plant("acacia", q, _rng.randf_range(0.63, 1.31), _rng.randf_range(0.79, 1.24))
		else:
			_plant("tamarisk", q, _rng.randf_range(0.55, 1.16), _rng.randf_range(0.51, 1.16))
		if _detail != "low" and i % 3 == 0:
			var saved := _rng.state
			_drift(q + _offset(3.5), true)
			_rng.state = saved


func _irrigation() -> void:
	# Four-metre harvester passes with three swaths cut for hay. The
	# last is half finished. Match tools/branding/frontier_pivot.py.
	_rng.seed = 312
	for s: int in [-1, 1]:
		for t: int in [-1, 1]:
			for row in range(-14, 15):
				if row in [-10, -9, -8, -2, -1, 0, 1]:
					continue
				var z := row * 4
				var extent := int(sqrt(58.0 * 58.0 - z*z))
				var growth := _rng.randf_range(.33, .50)
				# Broader interlocking fans instead of skipping plants at
				# random. A 3.5 m pitch keeps the old triangle budget.
				for step in range(-extent * 2, extent * 2 + 1, 7):
					var x := step * .5
					if row >= 8 and row <= 12 and x < 8:
						continue
					var r := Vector2(x, z).length()
					# Keep the A-frames' wheel tracks open.
					if absf(r - roundf(r / 20.0) * 20.0) < 1.67:
						continue
					var q := Vector2(s*(640 + x), t*(356 + z + _rng.randf_range(-.24, .24)))
					if _road_gap(q) < ROOT_MARGIN:
						continue
					var y := _at(q)
					# Shear along the ground to follow the contour. A long
					# patch drying out together reads better than visual noise.
					var dx := _at(q + Vector2.RIGHT).y - y.y
					var dz := _at(q + Vector2.DOWN).y - y.y
					var vigor := .96 + .24 * sin(.31*x + row*.78)
					var turn := _rng.randf_range(-.23, .23) + PI * (_rng.randi() % 2)
					var basis := Basis(Vector3(1, dx, 0), Vector3.UP * growth * vigor,
						Vector3(0, dz, 1)) * Basis(Vector3.UP, turn)
					basis = basis.scaled_local(Vector3(_rng.randf_range(1.17, 1.37), 1, _rng.randf_range(1.22, 1.45)))
					_add("lucerne", Transform3D(basis, y))


func _date_farm() -> void:
	# The level date farm uses earthen basins and drip emitters, not grass.
	# Connect neighbouring palms only, never crossing the pickup lanes.
	for q: Vector2 in _basins:
		var debris := _detail != "low" and hash(q) % 4 == 0
		_add("windfall" if debris else "basin", Transform3D(Basis.IDENTITY, _at(q)))
		var pitch: float = _basins[q]
		if _detail != "low" and _basins.has(q + Vector2.DOWN * pitch):
			var basis := Basis.IDENTITY.scaled(Vector3(1, 1, pitch))
			_add("hose", Transform3D(basis, _at(q)))


func _finish(parent: Node3D) -> void:
	var art := PLANTS.new()
	for kind: String in _parcels:
		var tree := kind in ["palm", "shelter", "acacia", "tamarisk"]
		var mesh := art.mesh(kind, _detail)
		var mat := _material.duplicate() as ShaderMaterial
		var reach := 205.0 if _detail == "high" else 142.0
		if tree:
			reach = 346.0 if _detail == "low" else (735.0 if _detail == "high" else 550.0)
		if _detail != "low":
			mat.set_shader_parameter("cards", kind == "meadow")
		mat.set_shader_parameter("dust", .21 if kind == "lucerne" else (.58 if _jal and tree else 0.))
		mat.set_shader_parameter("reach", reach)
		# Fade individual plants before the *nearest* corner of their parcel
		# reaches the limit, even from two cameras. No near/far mesh swap.
		for batch: Array in _parcels[kind].values():
			_batch(parent, kind, batch, mesh, mat, reach, tree)


func _batch(parent: Node3D, kind: String, plants: Array, mesh: Mesh, mat: Material,
		reach: float, shadows: bool) -> void:
	var cards := kind == "meadow"
	var crop := kind == "lucerne"
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.use_custom_data = cards
	# Compatibility reads black for a missing colour with INSTANCE_CUSTOM.
	batch.use_colors = cards or crop
	var stride := 2 if cards else 1
	batch.instance_count = plants.size() / stride
	for i in batch.instance_count:
		batch.set_instance_transform(i, plants[stride*i])
		if cards:
			batch.set_instance_custom_data(i, plants[stride*i + 1])
			batch.set_instance_color(i, Color.WHITE)
		elif crop:
			# Deep green new growth in the wake of the three-span boom.
			# Vary over several metres, never one random tint per shoot.
			var p: Vector3 = plants[i].origin
			var q := Vector2(p.x, p.z).abs() - Vector2(640, 356)
			var damp := .45 + .26*sin(q.x*.29 + q.y*.21) + .18*sin(q.y*.49 - q.x*.051)
			if q.x > 0:
				damp += .53 * (1. - smoothstep(1., 10., absf(q.y + q.x*6./19. + 2.)))
			batch.set_instance_color(i, Color.WHITE.lerp(Color("b9c4cf"), minf(1., damp)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = mat
	# Sparse parcels often contain a single plant. Use their actual
	# bounds so the GPU skips instances beyond the shader fade distance.
	node.visibility_range_end = reach + batch.get_aabb().size.length() * .5 + 1.
	node.extra_cull_margin = 0.25
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)

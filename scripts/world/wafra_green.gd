extends RefCounted
## The original date plantation supplies collision and keeps its own random
## stream. Every additional stem is decorative. Nothing is spawned per frame.
const LAND := preload("res://scripts/world/wafra_land.gd")
const PLANTS := preload("res://scripts/world/frontier_plants.gd")
const STOPS := preload("res://scripts/world/frontier_stops.gd")
const TILE := 192.0
var _rng := RandomNumberGenerator.new()
var _tree_cells := {}
var _parcels := {}
var _heights := PackedFloat32Array()
var _width := 0
var _material := ShaderMaterial.new()
var _lean := false
var _jal := false
var _roots := PackedByteArray()
var _res := 0


func build(parent: Node3D, districts: Array, starts: Array) -> void:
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
				_palm(Vector3(-480 - 26 - i * 15, 0, (26 + j * 14.5) * side))
	for i in 6:
		for j in 5:
			_palm(Vector3(-480 + 37 + i * 14, 0, 34 + j * 15))
	# Roadside groves between towns and in the floodplains. Distinct gaps
	# in each row give players the option to cross the highway at speed.
	for s: int in [-1, 1]:
		for i in range(7, 39):
			if i % 6 == 0 or i in [16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26]:
				continue
			_palm(Vector3(19 * s, 0, i * 23))
			_palm(Vector3(18 * s, 0, -i * 23))
			_palm(Vector3(480 + 18 * s, 0, i * 23))
			_palm(Vector3(-480 + 18 * s, 0, -i * 23))
		for z: int in [-775, -630, -232, 368, 611, 766]:
			for i in 6:
				var b := z + i * 13
				_palm(Vector3((LAND.wadi(b) - 16) * s, 0, b))
	for seat in starts:
		var home: Vector3 = seat.pos
		var sign_x := signf(home.x)
		var sign_z := signf(home.z)
		for i in 4:
			var v := home + Vector3((18 + i * 8) * sign_x, 0, (19 + i * 5) * sign_z)
			if absf(Vector2(v.x, v.z).length() - 792) > 14:
				_palm(v)
	for cell in _tree_cells:
		var points: Array = _tree_cells[cell]
		var trunks := StaticBody3D.new()
		trunks.name = "DatePalms"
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
			_add("palm", palm)
			_undergrowth(q, 6, true)
	_wadi()
	_irrigation()
	_steppe(3900, 1045)
	_margins()
	_finish(parent)


func _palm(p: Vector3) -> void:
	var h := _rng.randf_range(0.74, 1.48)
	var tile := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if not _tree_cells.has(tile):
		_tree_cells[tile] = []
	var rot := Basis(Vector3.UP, _rng.randf() * TAU)
	p.y = LAND.height(p.x, p.z)
	_tree_cells[tile].append(Transform3D(rot.scaled_local(Vector3(1, h, 1)), p))


func _begin_garden(parent: Node3D, jal: bool) -> void:
	_lean = PostFX.quality() == "performance"
	_jal = jal
	_rng.seed = 254 if jal else 1976
	_res = 1024 if _lean else 2048
	_roots.resize(_res * _res)
	# Use the exact triangles loaded into the heightmap. This both anchors
	# roots between the terrain samples and avoids repeating expensive noise.
	var ground := parent.get_node("Ground")
	var shape: HeightMapShape3D = ground.get_child(0).shape
	_heights = shape.map_data
	_width = shape.map_width
	_material.shader = preload("res://scripts/shaders/wafra_green.gdshader")
	_material.set_shader_parameter("foliage", preload("res://assets/textures/frontier_flora.png"))


func _at(q: Vector2) -> Vector3:
	var grid := q * 0.125 + Vector2.ONE * ((_width - 1) * 0.5)
	var i := floori(grid.y) * _width + floori(grid.x)
	var uv := grid - grid.floor()
	var a := _heights[i]
	var b := _heights[i+1]
	var c := _heights[i+_width]
	var h := a + uv.x * (b-a) + uv.y * (c-a)
	if uv.x + uv.y > 1:
		var d := _heights[i+_width+1]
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
	# Bilinear footprint into a world-space R8 soil mask. Deposits overlap
	# in groves and furrows. No per-plant ground decals or shadow geometry.
	var u := (xf.origin.x / 3072.0 + 0.5) * _res - 0.5
	var v := (xf.origin.z / 3072.0 + 0.5) * _res - 0.5
	var i := floori(v) * _res + floori(u)
	u -= floorf(u)
	v -= floorf(v)
	var shade := (183.0 if group == "meadow" else 484.0) * (0.5 if _lean else 1.0)
	_roots[i] = mini(255, _roots[i] + int(shade * (1.0-u)*(1.0-v)))
	_roots[i+1] = mini(255, _roots[i+1] + int(shade * u*(1.0-v)))
	i += _res
	_roots[i] = mini(255, _roots[i] + int(shade * (1.0-u)*v))
	_roots[i+1] = mini(255, _roots[i+1] + int(shade * u*v))
	if group == "meadow":
		batch.append(Color(card.position.x / 1024, card.position.y / 1024,
				card.size.x / 1024, card.size.y / 1024))


func _plant(kind: String, q: Vector2, height: float, width: float, card := Rect2()) -> void:
	var basis := Basis(Vector3.UP, _rng.randf() * TAU)
	var orient := basis.scaled_local(Vector3(width, height, width))
	_add(kind, Transform3D(orient, _at(q)), card)


func _tuft(q: Vector2, card: Rect2, size: float) -> void:
	var height := size * (1.9 if card == PLANTS.REED else 1.0)
	_plant("meadow", q, height, size * _rng.randf_range(0.94, 1.48), card)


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


func _undergrowth(q: Vector2, count: int, wet: bool) -> void:
	var bloom := PLANTS.YELLOW if _rng.randf() < 0.62 else PLANTS.LILAC
	for j in count:
		var at := q + _offset(3.2)
		var p := _rng.randf()
		var card := PLANTS.TAMARISK if wet else PLANTS.SALTBUSH
		if p < 0.26:
			card = bloom
		elif p < 0.61:
			card = PLANTS.REED if wet else PLANTS.DESERT
		_tuft(at, card, _rng.randf_range(0.56, 1.26))


func _steppe(samples: int, radius: float) -> void:
	# Wind-scattered shrubs and isolated umbrellas, with a contrasting
	# ribbon of straw and short-lived desert flowers along road shoulders.
	# Tree positions are identical across presets even with sparser grass.
	_rng.seed = 211 if _jal else 334
	for i in samples:
		var q := _offset(radius)
		if i % 4 == 0:
			var lane := _rng.randf_range(21, 31)
			q = Vector2(lane, _rng.randf_range(-radius, radius)).rotated(i * PI / 8.0)
		if not _clear(q, 19.0):
			continue
		var density := sin(q.x*0.046 + q.y*0.013) + cos(q.y*0.057)
		var flower := PLANTS.YELLOW if density > 0.45 else PLANTS.LILAC
		var tuft := PLANTS.DESERT if density < 0.75 else PLANTS.SALTBUSH
		if i % 31 == 0 and density > 0.12 and _at(q).y < 20:
			_plant("acacia", q, _rng.randf_range(0.62, 1.11), 0.86)
		var saved := _rng.state
		for j in _rng.randi_range(3, 6 if _lean else 9):
			var c := _rng.randf()
			var card := tuft
			if c < 0.2:
				card = PLANTS.SALTBUSH
			elif c < 0.42 and density > -0.55:
				card = flower
			_tuft(q + _offset(6.6), card, _rng.randf_range(0.55, 1.62))
		if i % 2 == 1 and not _lean:
			var size := _rng.randf_range(0.64, 1.57)
			_plant("scree", q, size, size)
		_rng.state = saved


func _drift(q: Vector2, wet: bool) -> void:
	# Sand collects against the windward side of shrubs. Dense at the root,
	# lower and sparser towards the tips of each crescent.
	var bloom := PLANTS.LILAC if wet else PLANTS.YELLOW
	var grass := PLANTS.TAMARISK if wet else PLANTS.DESERT
	var tangent := Vector2(0.92, 0.39).rotated(_rng.randf_range(-0.38, 0.38))
	var length := _rng.randf_range(3.7, 8.4)
	_tuft(q, PLANTS.SALTBUSH, _rng.randf_range(1.54, 2.04))
	for i in (8 if _lean else 14):
		var d := _rng.randf_range(-1, 1)
		var at := q + length * (tangent * d + tangent.orthogonal() * d*d * 0.43) + _offset(1.7)
		var size := (1.17 - 0.57 * absf(d)) * _rng.randf_range(0.71, 1.45)
		_tuft(at, bloom if i % 4 == 0 else grass, size)


func _margins() -> void:
	# Wreaths of dry scrub fade out into the sand around the small sites.
	for site in (STOPS.JAL if _jal else STOPS.WAFRA):
		var center := Vector2(site[0], site[1])
		for i in 14:
			var at := center + Vector2.RIGHT.rotated(2.4 * i) * _rng.randf_range(45, 65)
			if _clear(at, 22):
				_drift(at, site[2] in ["dhow", "farm"])
	# A chain of spring flowers on the back of the highway embankments.
	var radius := 832 if _jal else 792
	for i in 288:
		var at := Vector2.RIGHT.rotated(TAU * i / 288) * (radius + 32 * (-1 if i % 2 else 1))
		if _clear(at, 23):
			_drift(at, at.y > 240)


func _wadi() -> void:
	# Roots follow the dry river banks. Leave long gaps between copses.
	for side: int in [-1, 1]:
		for i in 94:
			var z := -902.0 + 19.0 * i
			if cos(z * 0.057) < -0.54:
				continue
			var bank := 1 if (i/11)%2 else -1
			var center := Vector2(side * (LAND.wadi(z) + 29 * bank), z)
			for j in 4:
				var q := center + _offset(19.0)
				if not _clear(q, 22):
					continue
				var k := _rng.randf()
				if k < 0.28:
					_plant("acacia", q, _rng.randf_range(0.82, 1.48), _rng.randf_range(0.76, 1.36))
				elif k < 0.81:
					_plant("tamarisk", q, _rng.randf_range(0.54, 1.08), _rng.randf_range(0.58, 1.14))
				_undergrowth(q, 8, true)
	for s: int in [-1, 1]:
		for t: int in [-1, 1]:
			for origin in [Vector2(403*s, 186*t), Vector2(530*s, 645*t), Vector2(114*s, 549*t), Vector2(733*s, 43*t)]:
				_oasis(origin, 42, 23)


func _oasis(center: Vector2, radius: float, count: int) -> void:
	for i in count:
		var q := center + _offset(radius)
		if not _clear(q, 19):
			continue
		var k := _rng.randf()
		if k < 0.53:
			_plant("palm", q, _rng.randf_range(0.57, 1.21), _rng.randf_range(0.61, 1.08))
		elif k < 0.72:
			_plant("acacia", q, _rng.randf_range(0.63, 1.31), _rng.randf_range(0.79, 1.24))
		else:
			_plant("tamarisk", q, _rng.randf_range(0.55, 1.16), _rng.randf_range(0.51, 1.16))
		_undergrowth(q, 15, true)


func _irrigation() -> void:
	# Round plots line up with the moving-truss irrigation rigs. The crop is
	# set just below a car window. It can be crossed at speed like tall grass.
	for s: int in [-1, 1]:
		for t: int in [-1, 1]:
			var pivot := Vector2(640 * s, 356 * t)
			for i in 22:
				var verge := pivot + Vector2.RIGHT.rotated(i * 2.4) * _rng.randf_range(66, 76)
				if _clear(verge, 22):
					_drift(verge, true)
			for r in range(5, 64, 2):
				var steps := roundi(TAU * r / (1.88 if _lean else 1.18))
				for j in steps:
					var q := pivot + Vector2.RIGHT.rotated(TAU * j / steps) * r
					if not _clear(q, 14):
						continue
					_tuft(q, PLANTS.CROP, _rng.randf_range(0.81, 1.37))
	# Harvest rows beside the windbreaks in the Date Groves district.
	for row in 22:
		for i in 45:
			var q := Vector2(-574 + i * 1.53, -98 + row * 2.45)
			_tuft(q, PLANTS.CROP, _rng.randf_range(0.77, 1.1))


func _finish(parent: Node3D) -> void:
	var roots := Image.create_from_data(_res, _res, false, Image.FORMAT_R8, _roots)
	roots.generate_mipmaps()
	var terrain: MeshInstance3D = parent.get_node("Ground").get_child(-1)
	terrain.material_override.set_shader_parameter("roots", ImageTexture.create_from_image(roots))
	var art := PLANTS.new()
	for kind: String in _parcels:
		var mesh := art.mesh(kind, false, _lean)
		var is_tree := kind in ["palm", "acacia", "tamarisk"]
		var near := 168.0 if _lean else 210.0
		var far := 506.0 if _lean else 675.0
		var mat := _material
		if kind == "meadow":
			mat = _material.duplicate()
			mat.set_shader_parameter("cover_limit", 115.0 if _lean else 178.0)
			near = 231.0 if _lean else 294.0
		elif kind == "scree":
			near = 182.0
		var lod := art.mesh(kind, true) if is_tree else null
		for batch: Array in _parcels[kind].values():
			var detail := _batch(parent, kind, batch, mesh, mat, 0, near, is_tree)
			if lod:
				var proxy := _batch(parent, kind, batch, lod, mat, near, far, false)
				proxy.custom_aabb = detail.get_aabb()


func _batch(parent: Node3D, kind: String, plants: Array, mesh: Mesh, mat: Material,
		first: float, last: float, shadows: bool) -> MultiMeshInstance3D:
	var cards := kind == "meadow"
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.use_colors = true
	batch.use_custom_data = cards
	var stride := 2 if cards else 1
	batch.instance_count = plants.size() / stride
	for i in batch.instance_count:
		var xf: Transform3D = plants[stride*i]
		batch.set_instance_transform(i, xf)
		if cards:
			batch.set_instance_custom_data(i, plants[stride*i + 1])
		var hue := fposmod(xf.origin.x * 0.397 + xf.origin.z * 0.713, 1.0)
		batch.set_instance_color(i, Color("e6efff").lerp(Color("ffe399"), hue))
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = mat
	node.visibility_range_begin = first
	node.visibility_range_end = last
	node.extra_cull_margin = 0.36
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

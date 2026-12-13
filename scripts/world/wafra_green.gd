extends RefCounted
## One handmade date palm (segmented bark, date clusters, arched fronds)
## and one saltbush. Grouped by land parcel to let the renderer cull whole
## rows outside the view. Palm trunks stop cars, low scrub brushes past.
const LAND := preload("res://scripts/world/wafra_land.gd")
const TILE := 192.0
var _rng := RandomNumberGenerator.new()
var _tree_cells := {}
var _scrub_cells := {}
var _tree: Mesh
var _grass: Mesh
var _material := ShaderMaterial.new()
var _height_at := LAND.height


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
	var hidden := DisplayServer.get_name() == "headless"
	if not hidden:
		_tree = _palm_mesh()
		_grass = _scrub_mesh()
		_material.shader = preload("res://scripts/shaders/wafra_green.gdshader")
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
		if not hidden:
			_batch(parent, points, _tree, 570, true)
	if hidden:
		return
	# Scatter clumps, not a uniform carpet. Keep tarmac and courts clear.
	for i in 1420:
		var v := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * (sqrt(_rng.randf()) * 1050)
		var dx := minf(absf(v.x), absf(absf(v.x) - 480))
		var dz := minf(absf(v.z), absf(absf(v.z) - 480))
		if minf(dx, dz) < 22 or maxf(dx, dz) < 110 or absf(v.length() - 792) < 22:
			continue
		for j in _rng.randi_range(4, 10):
			var p := v + Vector3(_rng.randf_range(-9, 9), 0, _rng.randf_range(-9, 9))
			var scale := _rng.randf_range(0.42, 1.95)
			_place(_scrub_cells, p, Vector3.ONE * scale)
	for cell in _scrub_cells:
		_batch(parent, _scrub_cells[cell], _grass, 187, false)


func _palm(p: Vector3) -> void:
	_place(_tree_cells, p, Vector3(1, _rng.randf_range(0.74, 1.48), 1))


func _place(groups: Dictionary, p: Vector3, scale: Vector3) -> void:
	var tile := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	if not groups.has(tile):
		groups[tile] = []
	var rot := Basis(Vector3.UP, _rng.randf() * TAU)
	p.y = _height_at.call(p.x, p.z)
	groups[tile].append(Transform3D(rot.scaled_local(scale), p))


func _batch(parent: Node3D, points: Array, mesh: Mesh, distance: float, shadows: bool) -> void:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = points.size()
	for i in points.size():
		batch.set_instance_transform(i, points[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = batch
	node.material_override = _material
	node.visibility_range_end = distance
	node.visibility_range_end_margin = 30
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)


func _add(st: SurfaceTool, p: Vector3, n: Vector3, tint: Color, u: float, v: float) -> void:
	st.set_normal(n)
	st.set_color(tint)
	st.set_uv(Vector2(u, v))
	st.add_vertex(p)


func _palm_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 7)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / 7)
		var n := (a + b).normalized()
		var tint := Color("aa7954") if i % 2 == 0 else Color("886442")
		var up := Vector3.UP * 9.45
		_add(st, a * 0.57 + Vector3.DOWN, n, tint.darkened(0.45), 0, -1)
		_add(st, a * 0.38 + up, n, tint, 1, -1)
		_add(st, b * 0.38 + up, n, tint, 1, -1)
		_add(st, b * 0.38 + up, n, tint, 1, -1)
		_add(st, b * 0.57 + Vector3.DOWN, n, tint.darkened(0.45), 0, -1)
		_add(st, a * 0.57 + Vector3.DOWN, n, tint.darkened(0.45), 0, -1)
		var fruit := Color("ec8912")
		_add(st, a * 1.14 + up, n, fruit, 0, -1)
		_add(st, n + up + Vector3.DOWN * 1.48, n, Color("b24616"), 0.27, -1)
		_add(st, b * 1.14 + up, n, fruit, 0, -1)
	for j in 17:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, j * 2.4)
		var tint := Color("5f9832").lerp(Color("bfac2c"), _rng.randf_range(0, 0.52))
		var h := (8.0 - j) * 0.41
		_leaf(st, Vector3.UP * 9.4, dir * (5.2 - absf(h) * 0.69) + Vector3.UP * h, 0.84, 2.3, tint, 4)
	return st.commit()


func _scrub_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 11:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var h := _rng.randf_range(0.54, 1.4)
		var tint := Color("626b2f").lerp(Color("ae853f"), _rng.randf())
		_leaf(st, Vector3.DOWN * 0.27, dir * (1.75 - h) + Vector3.UP * h, 0.33, 0.27, tint, 2)
	return st.commit()


func _leaf(st: SurfaceTool, start: Vector3, ray: Vector3, width: float, arch: float, tint: Color, parts: int) -> void:
	var side := ray.cross(Vector3.UP).normalized()
	var n := (Vector3.UP - ray.normalized() * 0.42).normalized()
	var a := start - side * width * 0.14
	var b := start + side * width * 0.14
	var prev := tint.darkened(0.66)
	for i in parts:
		var f := (i + 1.0) / parts
		var tip := start + ray * f + Vector3.UP * (4.0 * f * (1.0 - f) * arch)
		var w := side * width * (1.02 - absf(f - 0.5) * 1.92)
		var col := tint.lerp(Color("ccce56"), f * 0.26)
		_add(st, a, n, prev, -1, f - 1.0 / parts)
		_add(st, b, n, prev, 1, f - 1.0 / parts)
		_add(st, tip + w, n, col, 1, f)
		_add(st, tip + w, n, col, 1, f)
		_add(st, tip - w, n, col, -1, f)
		_add(st, a, n, prev, -1, f - 1.0 / parts)
		a = tip - w
		b = tip + w
		prev = col

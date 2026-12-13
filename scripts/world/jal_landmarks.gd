extends "res://scripts/world/coastal_kit.gd"
## Distant silhouettes, machinery and close trim. One batch per district.
## All solids are supplied by jal_districts, so display quality never affects play.
const GREEN := Color("047053")
const BLUE := Color("1469a9")
const OXBLOOD := Color("8a1730")
const GLAZE := Color("254055")
const BONE := Color("ead9ae")


func decorate(parent: Node3D, p: Vector3, i: int, s: int, t: int) -> void:
	if i in [0, 4, 7]:
		_gallery(p, i)
	match i:
		0: _tower(p, s == t)
		1: _array(parent, p, s, t)
		2: _majlis(p, s)
		3: _crusher(p, t)
		4: _sailcloth(p, s, t)
		5: _freight(p, s, t)
		6: _brine(p, s)
		7: _roadstop(p, s, t)
		8: _turbine(parent, p, s, t)


func _gallery(p: Vector3, i: int) -> void:
	var trim := GREEN if i == 0 else (BLUE if i == 4 else RED)
	for side: int in [-1, 1]:
		var a := p + Vector3(side * 11, 0, 0)
		box(a + Vector3.UP * 1.2, Vector3(3.21, 2.4, 26.3), trim)
		for j in 6:
			var v := a + Vector3(0, 4.85, j * 4.2 - 10.5)
			box(v, Vector3(3.18, 4.35, 3.75), WHITE)
			box(v, Vector3(3.26, 3.91, 3.27), GLAZE)
			box(v, Vector3(3.32, 3.99, 0.14), BRASS)
			box(v + Vector3.UP * 0.85, Vector3(3.41, 0.11, 3.43), INK)
			box(v + Vector3(-side * 5, 3, 0), Vector3(4, 0.19, 0.47), WHITE, Basis.IDENTITY, true)
		var edge := p + Vector3(0, 8.3, side * 14.2)
		box(edge, Vector3(28, 2.5, 0.45), trim)
		box(edge + Vector3.UP * 1.14, Vector3(28, 0.23, 0.49), WHITE)
		for j in range(-5, 6):
			var v := edge + Vector3(j * 2.4, 0, 0.3 * side)
			for dir in [-1, 1]:
				strut(v + Vector3.UP * 0.64, v + Vector3.RIGHT * dir * 0.83, 0.21, WHITE)
				strut(v + Vector3.DOWN * 0.64, v + Vector3.RIGHT * dir * 0.83, 0.21, WHITE)


func _tower(p: Vector3, tall: bool) -> void:
	var h := 20 if tall else 6
	box(p + Vector3.UP * (9 + h * 0.5), Vector3(15, h, 16), BONE)
	for side in [-1, 1]:
		for row in (4 if tall else 1):
			var v := p + Vector3.UP * (12 + row * 5)
			box(v + Vector3(0, 0, side * 8), Vector3(12, 3.47, 0.42), GLAZE)
			box(v + Vector3(side * 7.5, 0, 0), Vector3(0.42, 3.47, 14), GLAZE)
			box(v + Vector3.UP * 1.9, Vector3(17, 0.4, 18), WHITE)
			for k in range(-3, 4):
				box(v + Vector3(k * 2, 0, side * 8.16), Vector3(0.12, 3.4, 0.38), BRASS)
	var top := p + Vector3.UP * (9 + h)
	box(top, Vector3(17, 0.9, 18), GREEN)
	if tall:
		box(top + Vector3.UP * 4, Vector3(8, 8, 8), BONE)
		for i in 4:
			var rot := Basis(Vector3.UP, i * PI * 0.5)
			box(top + rot.z * 4 + Vector3.UP * 4, Vector3(6.5, 6, 0.32), INK, rot)
			for j in range(-2, 3):
				box(top + rot * Vector3(j * 1.3, 4, 4.22), Vector3(0.32, 6.4, 0.5), BONE, rot)
		box(top + Vector3.UP * 8, Vector3(9, 0.63, 9), WHITE)
	else:
		pipe(top, top + Vector3.UP * 4.3, 2.4, MARINE)


func _array(parent: Node3D, p: Vector3, s: int, t: int) -> void:
	# A parabolic reflector, open truss backing, tripod and central receiver.
	var apex := p + Vector3.UP * (29 if s == t else 24)
	var rot := Basis(Vector3.UP, s * 0.68) * Basis(Vector3.RIGHT, 0.61 + t * 0.26)
	pipe(p + Vector3.UP * 8, apex, 2.8, WHITE)
	pipe(p + Vector3.UP * 7, p + Vector3.UP * 13, 3.62, BLUE)
	pipe(apex + Vector3.DOWN * 3, apex, 4.8, STEEL)
	var receiver := apex + rot.y * 17
	box(receiver, Vector3(2, 3.4, 2), RUST, rot)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 24:
		var u := rot * Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 24.0)
		var v := rot * Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / 24.0)
		var edge := apex + u * 19.5 + rot.y * 6
		strut(apex - rot.y * 2, edge, 0.39, STEEL)
		strut(edge, apex + v * 19.5 + rot.y * 6, 0.65, BLUE)
		if i % 8 == 0:
			strut(edge, receiver, 0.36, INK)
		for j in 4:
			var a := j / 4.0
			var b := (j + 1) / 4.0
			var lo := apex + rot.y * 6 * a * a
			var hi := apex + rot.y * 6 * b * b
			for q in [lo + u * 19.5 * a, hi + v * 19.5 * b, hi + u * 19.5 * b]:
				st.add_vertex(q)
			if j:
				for q in [lo + u * 19.5 * a, lo + v * 19.5 * a, hi + v * 19.5 * b]:
					st.add_vertex(q)
	st.generate_normals()
	var dish := MeshInstance3D.new()
	dish.mesh = st.commit()
	var glaze := ArenaKit.mat(Color("d6e8ee"), 0.47, 0.25)
	glaze.cull_mode = BaseMaterial3D.CULL_DISABLED
	dish.material_override = glaze
	parent.add_child(dish)


func _majlis(p: Vector3, s: int) -> void:
	# Black goat-hair tent, cream and madder bands, warm suspended lights.
	for side: int in [-1, 1]:
		var line := p + Vector3(11 * side, 0, 0)
		for j in 12:
			box(line + Vector3.UP * (0.47 + 0.41 * j), Vector3(1.06, 0.16 if j % 2 else 0.28, 19.1),
					OXBLOOD if j % 3 else BONE)
		var fold := p + Vector3(6.1 * side, 7.43, 0)
		var rot := Basis(Vector3.BACK, -side * 0.27)
		box(fold, Vector3(13.6, 0.46, 21), INK, rot)
		for j in range(-5, 6):
			box(fold + Vector3(0, 0.22, 1.95 * j), Vector3(13.6, 0.19, 0.32), BONE if j % 2 else RED, rot)
		var peak := p + Vector3(0, 9.28, 10 * side)
		for j in range(-4, 5):
			var light := peak + Vector3(2.83 * j, -3.9 + 0.13 * j * j, 1.5 * side)
			box(light, Vector3(0.21, 0.48, 0.21), LIGHT, Basis.IDENTITY, true)
			strut(light, peak + Vector3(2.83 * j, -0.83 * absi(j), 0), 0.083, INK)
		var top := line + Vector3(0, 6.4, -9.5 * s)
		strut(top, top + Vector3.DOWN * 6.4, 0.34, BRASS)


func _crusher(p: Vector3, end: int) -> void:
	# Pair the crushing towers with a continuous overhead ore conveyor.
	box(p + Vector3.UP * 11.8, Vector3(16, 5, 16), CITRUS)
	box(p + Vector3.UP * 14.8, Vector3(14, 3, 14), INK)
	for s in [-1, 1]:
		for z in [-1, 1]:
			var v := p + Vector3(s * 6.8, 0, z * 7)
			strut(v, v + Vector3.UP * 29, 0.84, STEEL)
			var rear := v + Vector3(0, 0, -z * 14)
			for j in range(0, 26, 5):
				strut(v + Vector3.UP * j, rear + Vector3.UP * (j + 5), 0.43, STEEL)
	box(p + Vector3.UP * 26, Vector3(16, 6, 16), CITRUS)
	box(p + Vector3.UP * 27, Vector3(16.5, 2.8, 16.5), INK)
	box(p + Vector3.UP * 30, Vector3(17, 0.55, 17), CITRUS)
	if end < 0:
		return
	for s in [-1, 1]:
		var start := p + Vector3(3.5 * s, 22, 0)
		strut(start, start + Vector3.FORWARD * 112, 0.66, STEEL)
		strut(start + Vector3.UP * 4, start + Vector3(0, 4, -112), 0.66, CITRUS)
		for i in 28:
			var v := start + Vector3.FORWARD * i * 4
			var rise := Vector3.UP * 4
			strut(v + (rise if i % 2 else Vector3.ZERO), v + Vector3.FORWARD * 4 + (Vector3.ZERO if i % 2 else rise), 0.47, CITRUS)
	box(p + Vector3(0, 22, -56), Vector3(7.1, 1, 112), GLAZE)


func _sailcloth(p: Vector3, side: int, end: int) -> void:
	# Sail loft with an unfinished timber hull held in a cradle on the roof.
	var deck := p + Vector3.UP * 11
	for i in range(-6, 7):
		var u := i / 6.0
		var v := deck + Vector3(0, 1.8 * pow(absf(u), 4), 2 * i)
		var width := 5.0 - 3.9 * pow(absf(u), 4)
		for s in [-1, 1]:
			strut(v + Vector3.DOWN * 1.83, v + Vector3(width * s, 2.9, 0), 0.47, BRASS)
			if i < 6:
				for h in 4:
					var q := v + Vector3(width * s * (0.42 + h * 0.19), h - 0.36, 0)
					box(q, Vector3(0.6, 0.93, 2.11), RUST if h < 3 else WHITE)
	if end == side:
		pipe(deck, deck + Vector3.UP * 24, 0.27, BRASS)
		for s in [-1, 1]:
			strut(deck + Vector3.UP * 24, deck + Vector3(0, 4, s * 11), 0.12, INK)
			for i in 10:
				var length := (10 - i) * 1.96
				box(deck + Vector3(0, 3 + length * 0.5, (i + 0.55) * s), Vector3(0.14, length, 1.03), WHITE if i else MARINE)


func _freight(p: Vector3, s: int, t: int) -> void:
	var paint := BLUE if s == t else RUST
	for k in range(-1, 2):
		var side := p + Vector3(0, 3, 11.58 * k)
		box(side, Vector3(9.1, 6.05, 11.45), paint)
		for d in [-1, 1]:
			for j in 18:
				box(side + Vector3(4.58 * d, 0, 0.62 * j - 5.31), Vector3(0.22, 5.68, 0.27), paint.lightened(0.23))
			box(side + Vector3(0, 0, 5.78 * d), Vector3(9.19, 6.05, 0.21), INK)
			box(side + Vector3(0, 0, 5.9 * d), Vector3(8.63, 5.47, 0.19), paint)
	if s != t:
		return
	for j in [-1, 1]:
		var base := p + Vector3(0, 6, j * 11)
		strut(base, base + Vector3.UP * 19, 1.27, STEEL)
		strut(base, p + Vector3.UP * 24, 0.77, BLUE)
	box(p + Vector3.UP * 25, Vector3(5.4, 2, 32), BLUE)
	strut(p + Vector3(0, 27, 0), p + Vector3(0, 39, 28 * t), 1.7, CITRUS)
	strut(p + Vector3(0, 39, 28 * t), p + Vector3(0, 20, 28 * t), 0.18, INK)
	box(p + Vector3(0, 19, 28 * t), Vector3(0.66, 2, 2), CITRUS)


func _brine(p: Vector3, side: int) -> void:
	var cap := p + Vector3.UP * 14
	pipe(cap, cap + Vector3.UP * 19, 6.93, WHITE)
	for j in range(5):
		var v := cap + Vector3.UP * (5 * j)
		pipe(v, v + Vector3.UP, 7.11, MARINE)
	pipe(cap + Vector3.UP * 20, cap + Vector3.UP * 22.4, 5.26, INK)
	pipe(cap + Vector3.UP * 19, cap + Vector3.UP * 20, 7.12, WHITE)
	for n in range(2, 8):
		var v := p + Vector3.UP * n * 2
		box(v, Vector3(14.25, 0.24, 15.2), MARINE)
	if side > 0:
		for j: int in [0, 3]:
			var v := p + Vector3.UP * (18 + j)
			pipe(v, v + Vector3.LEFT * 78, 1, STEEL)
			for i in range(1, 12):
				var w := v + Vector3.LEFT * i * 6.5
				pipe(w, w + Vector3.LEFT * 0.5, 1.19, CITRUS)


func _roadstop(p: Vector3, s: int, t: int) -> void:
	for i in range(-6, 7):
		for end in [-1, 1]:
			box(p + Vector3(2 * i, 9.6, 14.42 * end), Vector3(2, 0.37, 0.17), INK if i % 2 else WHITE)
	var top := p + Vector3(11 * s, 22, 8 * t)
	pipe(top + Vector3.DOWN * 13, top, 0.61, STEEL)
	box(top, Vector3(2, 8, 9), RED)
	box(top, Vector3(2.14, 5.91, 7.68), WHITE)
	for i in 3:
		var q := top + Vector3(0, 0, 2 * i - 2)
		box(q, Vector3(2.22, 3.65, 1.17), RUST, Basis(Vector3.RIGHT, 0.42))


func _turbine(parent: Node3D, p: Vector3, s: int, t: int) -> void:
	var h := 63.0 if s == t else 50.0
	var hub := p + Vector3.UP * h
	pipe(p + Vector3.UP * 8, hub, 1.93, WHITE)
	pipe(p + Vector3.UP * 10, p + Vector3.UP * 15, 2.03, RED)
	box(hub, Vector3(4.1, 4.1, 10), WHITE)
	pipe(hub + Vector3.BACK * 4, hub + Vector3.BACK * 7, 2.48, RUST)
	# Three blades turn together without CPU updates or extra physics bodies.
	var rotor := MultiMeshInstance3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/jal_rotor.gdshader")
	mat.set_shader_parameter("hub", hub + Vector3.BACK * 6)
	var mm := MultiMesh.new()
	mm.mesh = _mesh.box
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 12
	for blade in 3:
		var b := Basis(Vector3.BACK, TAU * blade / 3 + t + s * 0.53)
		for j in 4:
			var size := Vector3(2.25 - 0.44 * j, 8, 0.49)
			mm.set_instance_transform(blade * 4 + j, Transform3D(b.scaled_local(size), b.y * (4 + j * 7.95)))
	rotor.multimesh = mm
	rotor.position = hub + Vector3.BACK * 6
	rotor.extra_cull_margin = 30
	rotor.material_override = mat
	parent.add_child(rotor)

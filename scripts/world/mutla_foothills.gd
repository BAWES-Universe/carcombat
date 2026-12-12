extends "res://scripts/world/coastal_kit.gd"

## Wind-cut ridgeline and the winter camp. These sit beyond the guardrail.
## All positions use the same seeded field, with a flat edge at the track.
const FABRIC := Color("312634")
const IVORY := Color("f9edcf")
const UMBER := Color("9f3a31")
const CONCRETE := Color("af987b")


func build(parent: Node3D, map_seed: int, ground: Callable) -> void:
	rng.seed = map_seed + 12
	_terraces(parent)
	_beacon(Vector3(-73, 0, -108), 58)
	_beacon(Vector3(108, 0, 80), 36)
	_transmission()
	_high_masts()
	_depot(Vector3(-37, 0, -123))
	_depot(Vector3(38, 0, 124))
	finish(parent, false)
	for angle in [28, 82, 123, 166, 211, 283, 321, 352]:
		var origin := ArenaKit.at(angle, 122)
		_camp(origin, Basis(Vector3.UP, -deg_to_rad(angle) - PI * 0.5))
		if angle == 123 or angle == 283:
			_flag(parent, origin + Vector3(10, 0, 5), 21.0)
	finish(parent, false)
	shoulders(ground)
	_scrub(parent)


func _terraces(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = 8084
	noise.frequency = 0.033
	var rings := [
		111,
		119,
		126,
		133,
		147,
		152,
		158,
		168,
		176,
		179,
		183,
		196,
		207,
		211,
		218,
		227,
		239,
		243,
		254,
		271,
		297,
		334,
		405
	]
	var profile := [
		-0.25,
		0.0,
		0.01,
		0.07,
		0.12,
		0.25,
		0.28,
		0.32,
		0.39,
		0.54,
		0.59,
		0.61,
		0.63,
		0.72,
		0.8,
		0.78,
		0.8,
		0.94,
		1,
		0.92,
		1,
		0.72,
		1.21
	]
	var cuts := 256 if PostFX.quality() != "performance" else 160
	for j in rings.size():
		for i in cuts:
			var angle := TAU * i / cuts
			var dir := Vector3(cos(angle), 0, sin(angle))
			var crest := 42.0 * smoothstep(-0.88, 0.43, -dir.z + dir.x * 0.22)
			var bias := noise.get_noise_2d(dir.x * 80, dir.z * 80)
			var rad: float = rings[j]
			var n := noise.get_noise_2d(dir.x * rad, dir.z * rad)
			var q := dir * (rad + clampf((rad - 126) / 20.0, 0, 1) * (n * 4.1 + bias * 10))
			var h: float = profile[j]
			q.y = h * (12 + crest) * (0.91 + 0.21 * bias + 0.085 * n)
			q.y += smoothstep(120, 147, rad) * n * 2.1
			st.add_vertex(q)
			if j > 0:
				var a := (j - 1) * cuts + i
				var b := (j - 1) * cuts + (i + 1) % cuts
				st.add_index(a)
				st.add_index(a + cuts)
				st.add_index(b)
				st.add_index(a + cuts)
				st.add_index(b + cuts)
				st.add_index(b)
	st.generate_normals()
	var ridge := MeshInstance3D.new()
	ridge.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/shaders/mutla_crest.gdshader")
	m.set_shader_parameter("rock", COARSE)
	m.set_shader_parameter("sand", preload("res://assets/textures/sand/diffuse.jpg"))
	ridge.material_override = m
	ridge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ridge)


func _beacon(p: Vector3, h: float) -> void:
	# Red and white lattice relay mast, dishes on offset support arms.
	for i in 13:
		var col := UMBER if i % 2 == 0 else WHITE
		var l := float(i) / 13
		var r0 := lerpf(3.5, 0.69, l)
		var r1 := r0 - (3.5 - 0.69) / 13
		for j in 3:
			var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * j / 3)
			var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (j + 1) / 3)
			var low := p + Vector3.UP * h * l
			var top := low + Vector3.UP * h / 13
			pipe(low + a * r0, top + a * r1, 0.19, col)
			pipe(low + a * r0, low + b * r0, 0.14, col)
			strut(low + a * r0, top + b * r1, 0.12, col)
			if i < 7:
				strut(low + b * r0, top + a * r1, 0.12, col)
	if h > 50:
		for i in 5:
			var p0 := p + Vector3.UP * (h - 6 - 3.6 * i)
			var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 3.9)
			pipe(p0, p0 + dir * 3.1, 0.16, STEEL)
			pipe(p0 + dir * 3.1, p0 + dir * 4.3, 1.58, WHITE)
			pipe(p0 + dir * 4.3, p0 + dir * 4.46, 1.19, CONCRETE)
	pipe(p + Vector3.UP * h, p + Vector3.UP * (h + 5.2), 0.12, WHITE)
	box(p + Vector3.UP * (h + 5.5), Vector3(0.67, 0.77, 0.67), RED, Basis.IDENTITY, true)


func _transmission() -> void:
	for s in [-1, 1]:
		var x: float = 144.0 * s
		for i in range(-3, 4):
			var p := Vector3(x, -2, i * 57)
			var h := 23 + 1.1 * absf(i)
			for k in [-1, 1]:
				var low := p + Vector3(k * 3.3, 0, 0)
				var high := p + Vector3(k * 0.8, h, 0)
				strut(low, high, 0.32, STEEL)
				for j in 7:
					var a := low.lerp(high, float(j) / 7)
					var b := low.lerp(high, float(j + 1) / 7)
					b.x = 2 * x - b.x
					strut(a, b, 0.19, STEEL)
				for j in 2:
					var y := h - 3 - j * 4.0
					var tip := p + Vector3(k * (5 + 2 * j), y, 0)
					strut(p + Vector3.UP * y, tip, 0.34, STEEL)
					strut(p + Vector3.UP * (y + 2), tip, 0.18, STEEL)
					pipe(tip, tip + Vector3.DOWN * 1.26, 0.18, INK)
					if i < 3:
						var last := tip + Vector3.DOWN * 1.26
						for step in 4:
							var t := (step + 1) * 0.25
							var q := tip + Vector3(0, -1.26 - 2.7 * sin(t * PI), 57 * t)
							strut(last, q, 0.075, INK)
							last = q


func _depot(p: Vector3) -> void:
	# The abandoned service block on the highway. Open bays under a broken roof.
	for i in 8:
		var col := CONCRETE if i % 2 else IVORY
		var origin := p + Vector3(4.55 * (i - 4), 0, 0)
		var h := 7.0 if i > 1 and i < 6 else 3.5
		box(origin + Vector3(0, h * 0.5, 0), Vector3(4.6, h, 6), col)
		for s in [-1, 1]:
			box(origin + Vector3(0, 1.56, s * 3.12), Vector3(3.34, 3.06, 0.25), INK if i % 3 else STEEL)
			box(origin + Vector3(0, 3.23, s * 3.69), Vector3(4.56, 0.45, 1.69), IVORY)
			if h > 4:
				box(origin + Vector3(0, 5.52, s * 3.1), Vector3(3.78, 1.87, 0.19), MARINE.darkened(0.41))
				for j in 6:
					box(origin + Vector3(0.67 * j - 1.66, 5.54, s * 3.47), Vector3(0.21, 2.47, 0.85), IVORY)
			if i > 0 and i < 6:
				box(origin + Vector3(2.23, 2.08, 7.5 * s), Vector3(0.48, 4.22, 0.52), CONCRETE)
				box(
					origin + Vector3(0, 4.31, 6 * s), Vector3(4.64, 0.37, 6.2), CONCRETE, Basis(Vector3.RIGHT, 0.07 * s)
				)
		if i == 5:
			pipe(origin + Vector3.UP * h, origin + Vector3.UP * (h + 2.1), 1.14, WHITE)
		if i % 3 == 0:
			for j in 4:
				var lo := origin + Vector3(j * 0.35, h, 1.8)
				pipe(lo, lo + Vector3(0.12, rng.randf_range(0.4, 1.48), 0), 0.068, RUST)


func _camp(p: Vector3, r: Basis) -> void:
	# Low, splayed goat-hair tent. Sadu bands, coloured doors, side ropes
	# and a second firelit awning give the roadside camps different silhouettes.
	var red := UMBER if rng.randf() < 0.6 else MARINE
	for i in 2:
		var width := 16.0 if i == 0 else rng.randf_range(7.0, 11.0)
		var q := p + r * Vector3(i * 15.4, 0, rng.randf_range(-1.7, 1.7))
		var b := r * Basis(Vector3.UP, 0.36 * i)
		box(q + b * Vector3(0, 1.32, 0), Vector3(width, 2.68, 7.2), FABRIC, b)
		for band in 9:
			box(
				q + b * Vector3(0, 0.47 + band * 0.239, 3.63),
				Vector3(width, 0.063 if band % 3 else 0.124, 0.07),
				red if band % 2 else IVORY,
				b
			)
		box(q + b * Vector3(0, 1.26, 3.72), Vector3(width * 0.29, 2.72, 0.18), INK, b)
		box(q + b * Vector3(0, 1.14, 3.83), Vector3(width * 0.22, 1.98, 0.1), LIGHT, b, true)
		for s in [-1, 1]:
			box(
				q + b * Vector3(0, 3.43, 2 * s),
				Vector3(width + 1.1, 0.22, 4.58),
				FABRIC,
				b * Basis(Vector3.RIGHT, s * 0.35)
			)
			for j in 6:
				box(
					q + b * Vector3(width * (j / 5.0 - 0.5), 3.56, 2 * s),
					Vector3(0.29, 0.095, 4.58),
					IVORY,
					b * Basis(Vector3.RIGHT, s * 0.35)
				)
				strut(
					q + b * Vector3(width * (j / 5.0 - 0.5), 2.58, 4 * s),
					q + b * Vector3(width * (j / 5.0 - 0.5), 0, 6.07 * s),
					0.064,
					STEEL
				)
	for j in 2:
		var apex := p + r * Vector3(-7.6 + 18 * j, 5.9, 6.9)
		pipe(apex + Vector3.DOWN * 6, apex, 0.10, IVORY)
	var last := p + r * Vector3(-7.6, 5.9, 6.9)
	for i in range(1, 19):
		var q := p + r * Vector3(-7.6 + i, 5.9 - 1.97 * sin(PI * i / 18.0), 6.9)
		strut(last, q, 0.07, INK)
		box(q, Vector3(0.16, 0.25, 0.16), LIGHT if i % 2 else WHITE, Basis.IDENTITY, true)
		last = q


func _flag(parent: Node3D, p: Vector3, h: float) -> void:
	pipe(p, p + Vector3.UP * h, 0.13, STEEL)
	var cloth := QuadMesh.new()
	cloth.size = Vector2(8.0, 4.0)
	cloth.subdivide_width = 24
	cloth.subdivide_depth = 8
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://scripts/shaders/mutla_flag.gdshader")
	cloth.material = shader
	var banner := MeshInstance3D.new()
	banner.mesh = cloth
	banner.position = p + Vector3(4, h - 2, 0)
	banner.extra_cull_margin = 1.4
	parent.add_child(banner)


func _scrub(parent: Node3D) -> void:
	var coarse := PostFX.quality() == "performance"
	for i in 180 if coarse else 420:
		var p := ArenaKit.at(rng.randf_range(0, 360), rng.randf_range(106.5, 125.0))
		var h := rng.randf_range(0.33, 0.95)
		for j in 5:
			var dir := Vector3(cos(j * 2.7), 0, sin(j * 2.7))
			var offset := dir * h * rng.randf_range(0.24, 0.59)
			var tint := Color("786533").lerp(Color("b4883e"), rng.randf())
			strut(p + offset * 0.55, p + offset * 1.9 + Vector3.UP * h * rng.randf_range(0.4, 1.0), h * 0.31, tint)
	finish(parent, false)


func _high_masts() -> void:
	# The characteristic crowns of luminaires above Kuwaiti motorways.
	for angle in [5, 51, 99, 142, 176, 220, 265, 296, 348]:
		var p := ArenaKit.at(angle, 115.5)
		var tip := p + Vector3.UP * rng.randf_range(20.0, 26.0)
		pipe(p, tip, 0.19, STEEL)
		pipe(p, p + Vector3.UP * 2.7, 0.38, CONCRETE)
		pipe(tip, tip + Vector3.UP * 0.75, 1.54, STEEL)
		for i in 8:
			var b := Basis(Vector3.UP, TAU * i / 8)
			var head := tip + b * Vector3(0, 0, 1.66)
			var tilt := b * Basis(Vector3.RIGHT, 0.47)
			box(head, Vector3(0.94, 0.4, 1.13), INK, tilt)
			box(head + tilt * Vector3.DOWN * 0.21, Vector3(0.82, 0.14, 0.88), WHITE, tilt, true)


func shoulders(ground: Callable) -> void:
	# Tufts and small gravel patches on the steep sides of the earthworks.
	# Short enough for vehicles to drive over when leaving the tarmac.
	for z_side in [-1, 1]:
		for x in [-17, 44]:
			for i in 46:
				var px: float = x + rng.randf_range(-2.4, 2.4)
				var pz: float = z_side * rng.randf_range(16.8, 40.0)
				var p: Vector3 = ground.call(px, pz, -0.12)
				var h := rng.randf_range(0.36, 0.69)
				var tint := Color("59442f").lerp(Color("977a37"), rng.randf())
				for j in 5:
					var delta := Vector3(cos(j * 2.51), 0, sin(j * 2.51)) * h * 0.57
					strut(p + delta * 0.2, p + delta + Vector3.UP * h * rng.randf_range(0.43, 0.96), 0.14, tint)
				box(p + Vector3.LEFT * 0.22, Vector3(h, h * 0.95, h * 0.79), CONCRETE, Basis(Vector3.FORWARD, h * 4))

extends RefCounted

## Shared world-space bedding and a broken rim of interlocking bluffs. The four
## gameplay rocks retain Canyon's original cylinders, including the hoodoo waist.
const WORKS := preload("res://scripts/world/oilworks.gd")
const SANDSTONE := preload("res://scripts/shaders/sandstone.gdshader")

var rng := RandomNumberGenerator.new()
var _lean := PostFX.quality() == "performance"
var stone := ShaderMaterial.new()
var rock := SurfaceTool.new()
var _count := 0
var scrub: Array[Transform3D] = []
var cactus: Array[Transform3D] = []
var scree: Array[Transform3D] = []


func build(parent: Node3D, seed_value: int, mesas: Array) -> void:
	rng.seed = seed_value
	stone.shader = SANDSTONE
	stone.set_shader_parameter("weather", preload("res://assets/textures/concrete/diffuse.jpg"))
	stone.set_shader_parameter("detail", preload("res://assets/textures/concrete/normal.jpg"))
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	for m in mesas:
		var centre := ArenaKit.at(m[0], m[1])
		var hoodoo: bool = m[4] == "hoodoo"
		var radius: float = m[2] * (0.85 if hoodoo else 1.08)
		var body := StaticBody3D.new()
		body.name = "Hoodoo" if hoodoo else "Mesa"
		body.position = centre
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius
		sh.height = m[3]
		cs.shape = sh
		cs.position = Vector3.UP * sh.height * 0.5
		body.add_child(cs)
		parent.add_child(body)
		_outcrop(centre, radius, sh.height, 1.0, 42, hoodoo, true)
		_foothills(centre, radius, 14 if hoodoo else 28)
	_finish(parent, true)

	# Within each quarter share the same buffers, so the far wall can be culled.
	for sector in 4:
		rock.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 8:
			var angle := 90.0 * sector + 11.25 * i + rng.randf_range(-3, 3)
			var radius := rng.randf_range(14, 24)
			# Set the back wall far enough out that even the widest flared toe
			# (1.45 times radius, stretched by up to 22%) clears the 92 m barrier.
			var centre := ArenaKit.at(angle, 94.0 + 1.78 * radius)
			var open := absf(sin(deg_to_rad(angle)))
			var height := rng.randf_range(29, 57) * smoothstep(0.17, 0.84, open)
			height += rng.randf_range(6, 12)
			_outcrop(centre, radius, height, rng.randf_range(0.9, 1.22), 32)
			var base := ArenaKit.at(angle + 4, 109)
			_outcrop(base, 8.8, height * 0.38, 1.16, 15)
			if height > 40.0 and i % 2 == 0:
				_outcrop(ArenaKit.at(angle - 4, 115), rng.randf_range(7, 10), height * 1.17, 0.9, 16)
			_foothills(base, 8.8, 5)
		_finish(parent, false)
	# Distant sandstone through the two open passes.
	rock.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var angle := (180 if i >= 6 else 0) + 11 * (i % 6) - 30
		_outcrop(
			ArenaKit.at(angle, rng.randf_range(213, 253)), rng.randf_range(18, 38), rng.randf_range(36, 85), 1.25, 14
		)
	_finish(parent, false)

	var shard := SphereMesh.new()
	shard.radial_segments = 4 if _lean else 6
	shard.rings = 1 if _lean else 2
	shard.radius = 0.6
	shard.height = 1.0
	_scatter(parent, shard, scree, stone)
	var yucca := _plant()
	var foliage := StandardMaterial3D.new()
	foliage.vertex_color_use_as_albedo = true
	foliage.vertex_color_is_srgb = true
	foliage.cull_mode = BaseMaterial3D.CULL_DISABLED
	_scatter(parent, yucca, scrub, foliage)
	_scatter(parent, _saguaro(), cactus, foliage)
	_trestle(parent)


func _finish(parent: Node3D, shadows: bool) -> void:
	rock.generate_normals()
	var geo := MeshInstance3D.new()
	geo.name = "Sandstone"
	geo.mesh = rock.commit()
	geo.material_override = stone
	if not shadows:
		geo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(geo)
	rock.clear()
	_count = 0


func _outcrop(
	p: Vector3, radius: float, height: float, stretch: float, sides: int, hoodoo := false, solid := false
) -> void:
	# Reuse vertical faults across layers, then offset individual ledges and caps.
	var levels := [0.0, 0.10, 0.17, 0.29, 0.31, 0.34, 0.49, 0.54, 0.69, 0.76, 0.78, 0.86, 0.94, 1.0]
	var profile := [1.15, 1.05, 1.0, 0.99, 1.02, 0.95, 0.93, 0.89, 0.91, 0.95, 0.88, 0.86, 0.88, 0.76]
	if hoodoo:
		profile = [1.28, 1.01, 0.89, 0.83, 0.89, 0.84, 0.78, 0.73, 0.69, 0.76, 1.19, 1.30, 1.23, 0.97]
	var start := rng.randf_range(0.0, TAU)
	var flutes := PackedFloat32Array()
	var peaks := PackedFloat32Array()
	for i in sides:
		var a := start + TAU * i / sides
		flutes.append(0.48 * sin(3 * a) + 0.19 * cos(8 * a) + rng.randf_range(-0.52, 0.53))
		peaks.append(rng.randf_range(-0.012, 0.012) + cos(4 * a) * 0.019)
	var first := _count
	for k in levels.size():
		var t: float = levels[k]
		for i in sides:
			var a := TAU * i / sides
			var flute := flutes[i]
			var deviation := 0.083 if solid else 0.22
			var r: float = radius * (profile[k] + flute * deviation + rng.randf_range(-0.03, 0.03))
			var h := t * height
			h += sin(a * 3.0 + t + start) * 0.15
			if not solid:
				h += height * t * (0.018 * flute + peaks[i] * t * t)
			if k == 0:
				h = -1.0
			var q := p + Vector3(r * cos(a), h, r * stretch * sin(a))
			var ao := clampf(0.66 + 0.47 * flute + rng.randf_range(-0.12, 0.12), 0.15, 1.0)
			rock.set_color(Color(ao, ao, ao))
			rock.add_vertex(q)
			if k > 0:
				var x := first + sides * (k - 1) + i
				var y := first + sides * (k - 1) + (i + 1) % sides
				rock.add_index(x)
				rock.add_index(y)
				rock.add_index(x + sides)
				rock.add_index(x + sides)
				rock.add_index(y)
				rock.add_index(y + sides)
	var cap := first + sides * levels.size()
	_count = cap + 1
	rock.set_color(Color.WHITE)
	rock.add_vertex(p + Vector3.UP * height)
	for i in sides:
		rock.add_index(cap)
		rock.add_index(cap - sides + i)
		rock.add_index(cap - sides + (i + 1) % sides)


func _foothills(p: Vector3, radius: float, count: int) -> void:
	for i in count:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, rng.randf_range(0, TAU))
		var base := p + dir * radius
		# All large stones stay embedded in the face. Fine scree extends into dust.
		var scale := rng.randf_range(0.5, 2.7)
		var rotation := Basis(Vector3.UP, i * 2.3).rotated(dir, rng.randf_range(-0.6, 0.6))
		scree.append(Transform3D(rotation.scaled_local(Vector3(scale, scale * 0.8, scale * 0.66)), base))
		for j in 6:
			var bits := rng.randf_range(0.06, 0.5)
			var off := dir.rotated(Vector3.UP, rng.randf_range(-0.75, 0.75)) * rng.randf_range(0.3, 4.8)
			# Keep random consumption identical on all presets so the silhouettes agree.
			if not _lean or j < 2:
				scree.append(Transform3D(rotation.scaled_local(Vector3(bits, bits * 0.55, bits * 0.8)), base + off))
		var size := rng.randf_range(0.45, 1.38)
		scrub.append(
			Transform3D(Basis(Vector3.UP, i).scaled_local(Vector3.ONE * size), base + dir * rng.randf_range(0.8, 2.9))
		)

		# Leave the driving lanes clear. Tall cacti sit on the far side of the barrier.
		if p.length() > 95 and i < (1 if _lean else 3):
			cactus.append(
				Transform3D(
					Basis(Vector3.UP, i + base.z).scaled_local(Vector3.ONE * size),
					p - p.normalized() * 11.0 + Vector3(i * 2.1 - 2.1, 0, 0)
				)
			)


func _saguaro() -> ArrayMesh:
	# Ribbed trunks with curved elbows and offset, rounded tips.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for branch in [-1, 0, 1]:
		var rings: Array[Vector2] = [Vector2(0, -0.2), Vector2(0, 4.37)]
		var radius := 0.29
		if branch != 0:
			radius = 0.20
			rings = [
				Vector2(0, 1.56 + branch * 0.37),
				Vector2(branch * 0.61, 1.66 + branch * 0.37),
				Vector2(branch * 0.84, 1.92 + branch * 0.37),
				Vector2(branch * 0.92, 3.26 + branch * 0.34)
			]
		rings.append(rings[-1] + Vector2(0, radius * 0.71))
		rings.append(rings[-1] + Vector2(0, radius * 0.29))
		for j in range(1, rings.size()):
			var offset_a := Vector3(rings[j - 1].x, rings[j - 1].y, 0)
			var offset_b := Vector3(rings[j].x, rings[j].y, 0)
			var ra := radius * 0.74 if j == rings.size() - 1 else radius
			var rb := 0.0 if j == rings.size() - 1 else radius * 0.74 if j == rings.size() - 2 else radius
			for i in 12:
				var a := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 12)
				var b := Vector3.RIGHT.rotated(Vector3.UP, (i + 1) * TAU / 12)
				st.set_color(Color("647736") if i % 2 else Color("456137"))
				ArenaMesh._quad(
					st, offset_a + a * ra, offset_a + b * ra, offset_b + b * rb, offset_b + a * rb, (a + b).normalized()
				)
	return st.commit()


func _plant() -> ArrayMesh:
	# Folded, tapering leaves, with a rust-coloured dried skirt at the roots.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaves := 12 if _lean else 32
	for i in leaves:
		var t := float(i) / leaves
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * 2.4)
		var shoulder := dir * 0.35 * (1.0 - t) + Vector3.UP * (0.12 + t * 0.32)
		var tip := dir * 0.80 * (1.0 - t) + Vector3.UP * (0.14 + 0.87 * t)
		var edge := dir.cross(Vector3.UP) * 0.072
		var tint := Color("b6914a") if t < 0.2 else Color("5f6934").lerp(Color("a4aa63"), t)
		for s in [-1, 1]:
			var folded := shoulder + Vector3.UP * 0.061
			st.set_color(tint.darkened(0.1 if s == -1 else 0.34))
			ArenaMesh._quad(st, Vector3.ZERO, shoulder + edge * s, tip, folded, Vector3.UP)
	return st.commit()


func _scatter(parent: Node3D, shape: Mesh, points: Array[Transform3D], mat: Material) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = shape
	mm.instance_count = points.size()
	for i in points.size():
		mm.set_instance_transform(i, points[i])
	var group := MultiMeshInstance3D.new()
	group.multimesh = mm
	group.material_override = mat
	if _lean:
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(group)


func _trestle(parent: Node3D) -> void:
	# A disused elevated ore railway between the two rims of the west pass.
	var kit := WORKS.new()
	var iron := Color("4a3531")
	var rust := Color("a64620")
	for i in 6:
		var x := -129.0
		var z := (i - 2.5) * 28.0
		kit.box(Vector3(x, 29, z), Vector3(6, 1.6, 28), iron)
		for s in [-1, 1]:
			var sx: float = x + s * 2.5
			kit.beam(Vector3(sx, 29, z - 14), Vector3(sx, 37, z - 8), 0.57, rust)
			kit.beam(Vector3(sx, 37, z - 8), Vector3(sx, 37, z + 8), 0.57, rust)
			kit.beam(Vector3(sx, 37, z + 8), Vector3(sx, 29, z + 14), 0.57, rust)
			for j in 4:
				var p := z - 8 + j * 4
				kit.beam(Vector3(sx, 29, p), Vector3(sx, 37, p), 0.25, rust)
				kit.beam(Vector3(sx, 29, p), Vector3(sx, 37, p + 4), 0.23, rust)
			var foot := Vector3(sx, 0, z - 14)
			kit.box(foot + Vector3.UP * 14, Vector3(1.2, 29, 2), iron)
			for k in 4:
				kit.beam(foot + Vector3.UP * k * 7, foot + Vector3(-5 * s, 7 * k + 7, 0), 0.36, rust)
	kit.flush(parent)

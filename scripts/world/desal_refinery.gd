extends "res://scripts/world/coastal_kit.gd"

## Seawater intake station. Decorative hardware uses the existing tanks as anchors.
## Keep gantries, drums, trusses and piping beyond the arena's collision wall.
const VESSEL := preload("res://scripts/shaders/desal_shell.gdshader")
const MIST := preload("res://scripts/shaders/desal_steam.gdshader")
const DANGER := Color("ee4a12")
const ENAMEL := Color("a7b6b0")
const DARK := Color("28363d")
const PIPE := Color("14788c")
const FOG := Color("cdeeff")

var _root: Node3D
var _steam: ShaderMaterial


static func coating(tower := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = VESSEL
	m.set_shader_parameter("pavement", COARSE)
	m.set_shader_parameter("grain", GRAIN)
	m.set_shader_parameter("tower", tower)
	return m


static func current(parent: Node3D, h: float) -> void:
	# Segmented ribbons react to the existing hazard parent. Their visual crackle is
	# shader-only and never participates in the hazard volume or its network clock.
	var pulse := ShaderMaterial.new()
	pulse.shader = preload("res://scripts/shaders/desal_surge.gdshader")
	var mesh := QuadMesh.new()
	mesh.size = Vector2(121, 3.6)
	for j in 9:
		var arc := MeshInstance3D.new()
		arc.mesh = mesh
		arc.material_override = pulse
		arc.position = Vector3(0, h + 1.5, (j - 4) * 2.05)
		arc.rotation.x = -0.64 if j % 2 else 0.38
		arc.rotation.y = (j - 4) * 0.011
		arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(arc)


func build(parent: Node3D) -> void:
	_root = parent
	_steam = ShaderMaterial.new()
	_steam.shader = MIST
	_steam.set_shader_parameter("noise_map", COARSE)
	var sphere := SphereMesh.new()
	sphere.radial_segments = 24
	sphere.rings = 12
	_mesh.reservoir = sphere
	_mats.reservoir = _mats.pipe
	_mesh.tower = _cooling_shell()
	_mats.tower = coating(true)
	for i in 4:
		_bank(i)
		_reservoir(Basis(Vector3.UP, i * PI * 0.5))
		finish(parent, false)
	# Plant signature. Three cooling towers, air-cooled banks and red-tipped stacks.
	for p in [Vector3(-27, 0, -145), Vector3(26, 0, -151), Vector3(-31, 0, 144)]:
		_cooling(p)
	for side in [-1, 1]:
		for j in 3:
			var p := Vector3(side * (109 + j * 8), 0, side * (53 - j * 10))
			_chimney(p, 40 + j * 7)
	finish(parent, false)
	for side in [-1, 1]:
		_intakes(side)
	_telegraph()
	finish(parent)


func _telegraph() -> void:
	for side in [-1, 1]:
		# Recessed sensor strips replace the floating yellow warning cubes.
		for j in 15:
			var p := Vector3(-58 + j * (116.0 / 14.0), 0.036, side * 19.8)
			box(p, Vector3(2.0, 0.048, 0.76), INK)
			box(p + Vector3.UP * 0.03, Vector3(1.58, 0.034, 0.24), DANGER)
		var center := Vector3(-5, 0, side * 28)
		for k in 6:
			box(center + Vector3.UP * (0.3 + k * 0.44), Vector3(1.25, 0.067, 1.25), STEEL)
		box(center + Vector3.UP * 3.51, Vector3(1.42, 0.13, 1.42), CITRUS)
		# Baked chevrons point each bank at its switch without extra HUD labels.
		for s in [-1, 1]:
			for i in 3:
				var tip := Vector3(0, 0.049, side * (30 + i * 1.51))
				strut(tip, tip + Vector3(s * 1.04, 0, side * 0.81), 0.083, CITRUS)
		for j in 20:
			var x := -52.0 + j * 5.4
			box(Vector3(x, 0.021, side * 22.4), Vector3(2.4, 0.04, 0.16), WHITE)


# Red-banded spherical pressure vessels mark the corners between pump houses.
func _reservoir(rot: Basis) -> void:
	var forward := (rot.x - rot.z).normalized()
	for j in 2:
		var r := 11.0 - j * 3.0
		var base := forward * 123 + forward.cross(Vector3.UP) * (j - 0.5) * 23.0
		var core := base + Vector3.UP * (r + 7.0)
		instance(&"reservoir", core, Basis.IDENTITY.scaled(Vector3.ONE * 2 * r), ENAMEL)
		for k in 16:
			var dir := Vector3.BACK.rotated(Vector3.UP, TAU * k / 16)
			var next := Vector3.BACK.rotated(Vector3.UP, TAU * (k + 1) / 16)
			var foot := base + dir * (r - 0.65)
			var top := core + dir * (r - 0.65)
			pipe(foot, top, 0.46, STEEL)
			strut(foot, top + (next - dir) * (r - 0.65) - Vector3.UP * 4, 0.27, DARK)
			strut(core + dir * r, core + next * r, 0.96, DANGER)
			strut(core + dir * r + Vector3.UP, core + next * r + Vector3.UP, 0.29, INK)
		pipe(core, core + Vector3.UP * (r + 1.9), 1.72, STEEL)
		box(core + Vector3.UP * (r + 2.36), Vector3.ONE * 1.2, RED, Basis.IDENTITY, true)
		pipe(base, base + Vector3.UP * 8, 1.32, PIPE)


func _bank(i: int) -> void:
	var yaw := Basis(Vector3.UP, PI * 0.5 * i)
	var side := yaw.x
	var out := yaw.z
	var center := out * -106
	# Long intake pipe bridge, carried by braced steel piers.
	for j in 9:
		var foot := center + side * (j - 4) * 15.0
		box(foot + Vector3.UP * 0.6, Vector3(2.2, 1.2, 3.6), ENAMEL, yaw)
		for k in [-1, 1]:
			var p: Vector3 = foot + out * k * 1.31
			box(p + Vector3.UP * 5, Vector3(0.64, 10, 0.7), STEEL, yaw)
			strut(p + Vector3.UP * 5, p + side * 3.6 + Vector3.UP * 9.0, 0.36, STEEL)
			strut(p + Vector3.UP * 5, p - side * 3.6 + Vector3.UP * 9.0, 0.36, STEEL)
		box(foot + Vector3.UP * 9.5, Vector3(3.0, 1, 4.8), DANGER, yaw)
		box(foot + Vector3.UP * 12.23, Vector3(1.28, 0.18, 0.29), LIGHT, yaw, true)
	for j in 2:
		var p := center + Vector3.UP * 10.97 + out * (j * 2.05 - 1.0)
		pipe(p - side * 63, p + side * 63, 0.92, PIPE if j else STEEL)
		for k in 18:
			var q := p + side * (k - 8.5) * 7.0
			pipe(q, q + side * 0.54, 1.04, BRASS)
	for j in 4:
		var p := center - out * 15 + side * (j - 1.5) * 31
		var height := 13.0 + 4.2 * ((j + i) % 3)
		_hall(p, yaw, height)
	for j in 3:
		var p := center - out * 28 + side * ((i % 2 - 0.5) * 118 + (j - 1) * 11)
		var h := 23 + j * 4
		pipe(p, p + Vector3.UP * h, 4.3, ENAMEL)
		for y in [5, h - 5, h - 1]:
			pipe(p + Vector3.UP * y, p + Vector3.UP * (y + 0.91), 4.47, DANGER)
		pipe(p + Vector3.UP * h, p + Vector3.UP * (h + 2), 1.1, STEEL)
		pipe(p + Vector3.UP * (h + 2), p + Vector3.UP * (h + 3), 1.41, INK)
		strut(p + side * 4.3, p + side * 4.3 + Vector3.UP * h, 0.32, BRASS)


func _hall(p: Vector3, yaw: Basis, h: float) -> void:
	var front := p + yaw.z * 8.15
	box(p + Vector3.UP * h * 0.5, Vector3(29.8, h, 16), STEEL, yaw)
	box(p + Vector3.UP * h, Vector3(30.8, 0.75, 17), ENAMEL, yaw)
	for j in 8:
		var a := front + yaw.x * (j - 3.5) * 3.76
		box(a + Vector3.UP * h * 0.5, Vector3(0.3, h, 0.56), DARK, yaw)
		box(a + Vector3.UP * h, Vector3(1.43, 1.93, 1.7), DARK, yaw)
		var b := a + yaw.x * 1.88
		box(b + Vector3.UP * (h - 2.55), Vector3(3.66, 2.6, 0.23), INK, yaw)
		for k in 2:
			box(
				b + yaw.z * 0.16 + Vector3.UP * (h - 3.01 + k * 0.88),
				Vector3(3.32, 0.64, 0.17),
				LIGHT if (j + k) % 5 else FOG,
				yaw,
				true
			)
		for k in 3:
			box(b + Vector3.UP * (h - 4.9 - k * 0.58), Vector3(3.5, 0.2, 0.36), ENAMEL, yaw)
	box(front + Vector3.UP * (h - 0.65), Vector3(30.2, 0.86, 0.3), RUST, yaw)
	for j in 3:
		var cap := p + yaw.x * (j - 1) * 8.7 + Vector3.UP * (h + 0.6)
		box(cap + Vector3.UP, Vector3(6.8, 2.4, 9.0), DARK, yaw)
		box(cap + Vector3.UP * 2.3, Vector3(7.3, 0.33, 9.34), STEEL, yaw)
		for k in 4:
			box(cap + yaw.z * 4.61 + Vector3.UP * (k * 0.46), Vector3(6.46, 0.25, 0.16), INK, yaw)


func _chimney(p: Vector3, h: float) -> void:
	pipe(p, p + Vector3.UP * h, 1.87, ENAMEL)
	for i in 5:
		var base := p + Vector3.UP * (h - 2 - i * 5)
		pipe(base, base + Vector3.UP * 2, 1.91, RUST)
		pipe(base, base + Vector3.UP * 0.23, 2.3, STEEL)
	box(p + Vector3.UP * (h + 0.21), Vector3(0.83, 0.47, 0.83), RED, Basis.IDENTITY, true)
	_vapour(p + Vector3.UP * (h - 0.55), 11.0, 27.0)


func _cooling(base: Vector3) -> void:
	instance(&"tower", base, Basis.IDENTITY, Color.WHITE)
	for j in 32:
		var a := Vector3.RIGHT.rotated(Vector3.UP, j * TAU / 32.0)
		var b := Vector3.RIGHT.rotated(Vector3.UP, (j + 1) * TAU / 32.0)
		strut(base + a * 20, base + b * 19 + Vector3.UP * 5, 0.71, STEEL)
		strut(base + b * 20, base + a * 19 + Vector3.UP * 5, 0.71, STEEL)
		strut(base + a * 12 + Vector3.UP * 44, base + b * 12 + Vector3.UP * 44, 0.62, ENAMEL)
		if j % 4 == 0:
			box(base + a * 12 + Vector3.UP * 44.6, Vector3.ONE * 0.52, DANGER, Basis.IDENTITY, true)
	_vapour(base + Vector3.UP * 41.5, 43, 53)


# An analytical hyperboloid waist lets the cooling tower catch light on both curves.
func _cooling_shell() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 48
	const LAYERS := 14
	for j in LAYERS + 1:
		var v := j / float(LAYERS)
		var radius := 10 + 19 * (v - 0.69) * (v - 0.69)
		for k in SEGMENTS + 1:
			var u := k / float(SEGMENTS)
			var r := Vector3.RIGHT.rotated(Vector3.UP, TAU * u)
			st.set_uv(Vector2(u, v))
			st.set_normal((r - Vector3.UP * (v - 0.69) * 0.97).normalized())
			st.add_vertex(r * radius + Vector3.UP * (5 + 39 * v))
	for j in LAYERS:
		for k in SEGMENTS:
			var a := j * (SEGMENTS + 1) + k
			for idx in [a, a + SEGMENTS + 1, a + 1, a + 1, a + SEGMENTS + 1, a + SEGMENTS + 2]:
				st.add_index(idx)
	st.generate_tangents()
	return st.commit()


func _vapour(p: Vector3, w: float, h: float) -> void:
	var node := MeshInstance3D.new()
	var billboard := QuadMesh.new()
	billboard.size = Vector2(w, h)
	node.mesh = billboard
	node.position = p + Vector3.UP * h * 0.5
	node.extra_cull_margin = 30
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = _steam
	_root.add_child(node)


func _intakes(sign_x: int) -> void:
	var east := Vector3.RIGHT * sign_x
	for k in range(-1, 2):
		var mouth := east * 96.0 + Vector3(0, 2.3, k * 6)
		pipe(mouth, mouth + east * 18, 2.1, PIPE)
		pipe(mouth - east * 0.4, mouth + east * 1.43, 2.2, INK)
		for j in 9:
			box(mouth + Vector3(0, 0, (j - 4) * 0.45) - east * 0.48, Vector3(0.24, 4.4, 0.13), STEEL)
		for j in 16:
			var a := mouth + Vector3.UP.rotated(Vector3.RIGHT, j * TAU / 16) * 2.2 - east * 0.67
			var b := mouth + Vector3.UP.rotated(Vector3.RIGHT, (j + 1) * TAU / 16) * 2.2 - east * 0.67
			strut(a, b, 0.34, CITRUS)


func dress_tank(body: Node3D, index: int) -> void:
	# Vessel ID and work lamps face inwards along the line to the island centre.
	var dir := (-body.position).normalized()
	var tangent := dir.cross(Vector3.UP)
	var yaw := atan2(dir.x, dir.z)
	lettering(body, "D - 0%d" % (index + 1), dir * 7.25 + Vector3.UP * 7.16, yaw, 1.47, WHITE)
	for i in 24:
		var a := dir.rotated(Vector3.UP, (i - 0.5) * TAU / 24)
		var b := dir.rotated(Vector3.UP, (i + 0.5) * TAU / 24)
		var ledge := Vector3.UP * 10.1
		strut(a * 7.35 + ledge, a * 7.35 + ledge + Vector3.UP * 1.22, 0.088, CITRUS)
		for h in [0.0, 0.65, 1.22]:
			strut(a * 7.35 + ledge + Vector3.UP * h, b * 7.35 + ledge + Vector3.UP * h, 0.095, CITRUS)
		strut(a * 7.2 + ledge, b * 7.2 + ledge, 0.37, STEEL)
		if i % 6 == 0:
			strut(a * 7.43 + ledge, b * 7.43 + ledge, 0.16, FOG, true)
			strut(a * 7.1 + Vector3.UP * 0.28, b * 7.1 + Vector3.UP * 0.28, 0.22, BRASS)
	# Ladder and side conduits.
	for k in [-1, 1]:
		var base: Vector3 = tangent * 7.29 + dir * 0.54 * k
		strut(base, base + Vector3.UP * 11.4, 0.11, CITRUS)
	for j in 25:
		var mid := tangent * 7.29 + Vector3.UP * (0.46 * j)
		strut(mid - dir * 0.59, mid + dir * 0.59, 0.091, STEEL)
	for side in [-1, 1]:
		var p := dir.rotated(Vector3.UP, side * 0.76) * 7.19
		pipe(p, p + Vector3.UP * 10.58, 0.31, PIPE)
		for j in range(1, 5):
			pipe(p + Vector3.UP * (j * 2), p + Vector3.UP * (j * 2 + 0.22), 0.42, BRASS)
		pipe(p + Vector3.UP * 10.47, p * 0.44 + Vector3.UP * 12.48, 0.27, PIPE)
	pipe(Vector3.UP * 11.93, Vector3.UP * 13.87, 1.3, STEEL)
	pipe(Vector3.UP * 13.5, Vector3.UP * 13.87, 1.52, RUST)
	box(Vector3.UP * 14.2, Vector3.ONE * 0.56, DANGER, Basis.IDENTITY, true)
	finish(body)

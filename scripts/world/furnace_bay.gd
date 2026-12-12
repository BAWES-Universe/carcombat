extends RefCounted
class_name FurnaceBay

## All the static steelwork, seating and lights share a handful of instanced draws.
const WIDTH := 38.0  # half width
const END := 59.0  # goal line
const POST := 14.0
const DEPTH := 9.0
const BAR := 11.0
const ROOF := 30.0
const CUT := 12.0
const COLORS := [Color("10d4ff"), Color("ff5c18")]
const STEEL := Color("172037")
const SILVER := Color("58637a")
const WHITE := Color("ffeacb")
const RED := Color("c23924")

var _root: Node3D
var _rng := RandomNumberGenerator.new()
var _batches := {}
var _walls := StaticBody3D.new()


func build(parent: Node3D, map_seed: int) -> void:
	_root = parent
	_rng.seed = map_seed
	_walls.name = "Boards"
	parent.add_child(_walls)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	parent.add_child(ground)
	_solid(Vector3(0, -1, 0), Vector3(100, 2, 150), 0, ground)
	_solid(Vector3(0, ROOF + 1, 0), Vector3(100, 2, 150))
	var field := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(100, 150)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/pitch.gdshader")
	mat.set_shader_parameter("concrete", preload("res://assets/textures/concrete/diffuse.jpg"))
	mat.set_shader_parameter("grain", preload("res://assets/textures/concrete/normal.jpg"))
	mat.set_shader_parameter("cyan", COLORS[0])
	mat.set_shader_parameter("orange", COLORS[1])
	plane.material = mat
	field.mesh = plane
	ground.add_child(field)
	_quay()
	for s in [-1, 1]:
		_goal(s)
		_stands(s)
		_port(s)
	_flush()


func _solid(p: Vector3, size: Vector3, yaw := 0.0, body := _walls) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = p
	col.rotation.y = yaw
	body.add_child(col)


func _box(pos: Vector3, size: Vector3, color: Color, glow := false, rot := Basis.IDENTITY) -> void:
	if not _batches.has(glow):
		_batches[glow] = []
	_batches[glow].append([Transform3D(rot.scaled_local(size), pos), color])


func _beam(a: Vector3, b: Vector3, thickness: float, color: Color, glow := false) -> void:
	var d := b - a
	_box(
		(a + b) / 2,
		Vector3(thickness, thickness, d.length()),
		color,
		glow,
		Basis(Quaternion(Vector3.BACK, d.normalized()))
	)


func _flush() -> void:
	for glow in _batches:
		var batch: Array = _batches[glow]
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_colors = true
		m.mesh = BoxMesh.new()
		m.instance_count = batch.size()
		for i in batch.size():
			m.set_instance_transform(i, batch[i][0])
			m.set_instance_color(i, batch[i][1])
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		if glow:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(1.65, 1.65, 1.65)
		var node := MultiMeshInstance3D.new()
		node.multimesh = m
		if glow:
			node.material_override = mat
		else:
			var steel := ShaderMaterial.new()
			steel.shader = preload("res://scripts/shaders/harbour_steel.gdshader")
			steel.set_shader_parameter("grit", preload("res://assets/textures/concrete/diffuse.jpg"))
			node.material_override = steel
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(node)


func _sign(msg: String, p: Vector3, yaw: float, color: Color, scale: float) -> void:
	var label := Label3D.new()
	label.font = HudIcons.display_font()
	label.font_size = 96
	label.pixel_size = scale / 96.0
	label.text = msg
	label.modulate = color
	label.outline_size = 0
	label.position = p
	label.rotation.y = yaw
	_root.add_child(label)


## Each board has a tall clear upper panel. Cut-off corners keep the ball in play.
func _board(p: Vector3, length: float, angle: float, color: Color) -> void:
	var basis := Basis(Vector3.UP, angle)
	_solid(p + Vector3.UP * ROOF / 2, Vector3(length + 0.1, ROOF, 1), angle)
	_box(p + Vector3.UP * 1.5, Vector3(length, 3, 1), STEEL, false, basis)
	for y in [0.25, 2.85, 9.0]:
		_box(p + Vector3.UP * y, Vector3(length, 0.13, 1.1), color, true, basis)
	for i in int(length / 3):
		var x := (i + 0.5) * 3 - length / 2
		_box(
			p + basis.x * x + Vector3.UP * 1.52,
			Vector3(0.34, 1.95, 1.05),
			color,
			true,
			basis * Basis(Vector3.BACK, 0.55)
		)
		if i % 2 == 0:
			_box(p + basis.x * x + Vector3.UP * 6, Vector3(0.13, 6, 0.15), SILVER, false, basis)


func _goal(s: int) -> void:
	var c: Color = COLORS[0 if s == 1 else 1]
	var z := END * s
	var back := (END + DEPTH) * s
	for x in [-1, 1]:
		_board(Vector3((WIDTH + 0.5) * x, 0, (END - CUT) * s / 2), END - CUT, PI / 2, c)
		_board(
			Vector3((WIDTH - CUT / 2 + 0.35) * x, 0, (END - CUT / 2 + 0.35) * s), CUT * sqrt(2.0) + 1, PI / 4 * x * s, c
		)
		_board(Vector3((POST + WIDTH - CUT) * x / 2, 0, z + 0.5 * s), WIDTH - CUT - POST, 0, c)
		_solid(Vector3((POST + 0.5) * x, BAR / 2, (back + z) / 2), Vector3(1, BAR, DEPTH))
		_box(Vector3((POST + 0.5) * x, BAR / 2, z), Vector3(1, BAR, 1), c, true)
		_box(Vector3((POST + 1.5) * x, BAR / 2, z), Vector3(0.7, BAR, 1.1), STEEL)
		for y in [1, 4, 7, 10]:
			_box(Vector3(x * POST, y, (back + z) / 2), Vector3(0.13, 0.13, DEPTH), c, true)
		_flood(Vector3(28 * x, 23, 65 * s))
	_solid(Vector3(0, (ROOF + BAR) / 2, (back + z) / 2), Vector3(2 * POST, ROOF - BAR, DEPTH))
	_solid(Vector3(0, BAR / 2, back + 0.5 * s), Vector3(POST * 2, BAR, 1))
	_box(Vector3(0, BAR + 0.5, z), Vector3(32, 1, 1), c, true)
	_box(Vector3(0, 14, z + 0.5 * s), Vector3(32, 4, 1), STEEL)
	_box(Vector3(0, 16, z + 0.5 * s), Vector3(32, 0.18, 1), c, true)
	_sign("F U R N A C E   //   0%d" % (1 if s == 1 else 2), Vector3(0, 14, z - 0.12 * s), PI if s == 1 else 0, c, 2.65)
	_box(Vector3(0, BAR / 2, back + 0.3 * s), Vector3(28, BAR, 0.5), STEEL)
	for i in range(-14, 15):
		_box(Vector3(i, BAR / 2, back), Vector3(0.046, BAR, 0.06), c, true)
	for i in range(1, 12):
		_box(Vector3(0, i, back), Vector3(28, 0.046, 0.06), c, true)
	_box(Vector3(0, 0.035, z), Vector3(28, 0.06, 0.38), c, true)
	for x in [-10, 10]:
		var light := OmniLight3D.new()
		light.light_color = c
		light.light_energy = 5.0
		light.omni_range = 20.0
		light.position = Vector3(x, 4, z)
		_root.add_child(light)


func _flood(p: Vector3) -> void:
	_box(p / Vector3(1, 2, 1), Vector3(0.65, p.y, 0.65), STEEL)
	var b := Basis.looking_at(-p.normalized())
	_box(p, Vector3(10, 4, 0.8), STEEL, false, b)
	for i in 8:
		for j in 3:
			_box(p + b * Vector3((i - 3.5) * 1.18, (j - 1) * 1.2, -0.47), Vector3(0.98, 0.98, 0.16), WHITE, true, b)


func _stands(s: int) -> void:
	for i in 13:
		var p := Vector3(s * (42 + i * 1.3), 2 + i * 0.78, 0)
		_box(p, Vector3(1.4, 1.2, 100), STEEL)
		for j in 120:
			if j % 20 < 2:
				continue
			var col: Color = COLORS[0 if j > 60 else 1]
			var lit := _rng.randf() < 0.11
			var seat := p + Vector3(0, 0.68, (j - 60) * 0.82)
			var h := _rng.randf_range(0.62, 1.12)
			var shirt := col.darkened(_rng.randf_range(0.10, 0.72))
			_box(seat + Vector3.UP * h * 0.4, Vector3(0.42, h, 0.56), shirt)
			_box(seat + Vector3.UP * (h * 0.9 + 0.13), Vector3(0.31, 0.32, 0.31), SILVER)
			if lit:
				_box(seat + Vector3(0, 1.82, 0.29), Vector3(0.14, 0.41, 0.18), WHITE, true)
	# Two banks of roof trusses with team-coloured leading edges.
	for side in [-1, 1]:
		var light: Color = COLORS[0 if side == 1 else 1]
		_box(Vector3(54 * s, 18, side * 25), Vector3(15, 0.36, 50), STEEL)
		_box(Vector3(46 * s, 17.95, side * 25), Vector3(0.36, 0.45, 50), light, true)
		_box(Vector3(46 * s, 16.3, side * 25), Vector3(0.36, 0.14, 50), SILVER)
		for i in 20:
			var p := Vector3(46 * s, 16.3, side * 2.5 * i)
			var q := p + Vector3(0, 1.7, 1.25 * side)
			_beam(p, q, 0.16, SILVER)
			_beam(q, p + Vector3(0, 0, side * 2.5), 0.16, SILVER)
			if i % 4 == 0:
				_beam(p, p + Vector3(15 * s, 1.7, 0), 0.29, STEEL)
				_beam(p + Vector3(15 * s, 1.7, 0), p + Vector3(15 * s, -6, 0), 0.44, STEEL)
	for y in [12, 16]:
		_box(Vector3(59 * s, y, 0), Vector3(1, 0.24, 104), WHITE, true)
	_box(Vector3(59 * s, 14, 0), Vector3(0.8, 4, 104), STEEL)
	for i in [-1, 0, 1]:
		_sign("JUNKYARD  HEAT", Vector3(58 * s, 14, i * 34), -PI / 2 * s, WHITE, 2.85)
		_flood(Vector3(54 * s, 24, i * 37))


func _quay() -> void:
	var ocean := MeshInstance3D.new()
	var water := PlaneMesh.new()
	water.size = Vector2(520, 520)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/harbour.gdshader")
	water.material = mat
	ocean.mesh = water
	ocean.position.y = -3.4
	_root.add_child(ocean)
	_box(Vector3(0, -2.7, 0), Vector3(178, 5, 211), STEEL)
	for s in [-1, 1]:
		_box(Vector3(0, -2.7, 175 * s), Vector3(460, 4.6, 110), STEEL)
		_box(Vector3(175 * s, -2.7, 0), Vector3(110, 4.6, 250), STEEL)
		for i in range(-87, 88, 6):
			_box(Vector3(i, 0.05, 104 * s), Vector3(3, 0.16, 0.33), WHITE, true)
			for j in _rng.randi_range(1, 3):
				var paint: Color = [RED, Color("255669"), Color("bc7a20")][_rng.randi_range(0, 2)]
				_box(Vector3(i, j * 2.7 + 1.2, 85 * s), Vector3(5.9, 2.63, 3), paint)
				_box(Vector3(i, j * 2.7 + 2.42, 85 * s), Vector3(5.93, 0.12, 3.1), SILVER)
		for i in range(-48, 49, 6):
			_box(Vector3(s * 55, 1, i), Vector3(29, 2, 0.35), STEEL)
			_beam(Vector3(s * 41, 1, i), Vector3(61 * s, 12, i), 0.38, SILVER)
			_beam(Vector3(s * 61, 0, i), Vector3(61 * s, 12, i), 0.46, STEEL)


## Distant skyline, stacks with obstruction lights and cantilever container cranes.
func _port(s: int) -> void:
	for i in 74:
		var a := _rng.randf_range(0, PI)
		var p := Vector3(cos(a), 0, sin(a) * s) * _rng.randf_range(130, 210)
		var h := _rng.randf_range(10, 45)
		_box(p + Vector3.UP * h / 2, Vector3(12, h + 8, 11), STEEL)
		_box(p + Vector3.UP * (h + 5), Vector3(8, 2, 7), STEEL)
		if i % 4 == 0:
			_box(p + Vector3.UP * (h + 8), Vector3(0.3, 6, 0.3), SILVER)
			_box(p + Vector3.UP * (h + 11), Vector3(0.6, 0.6, 0.6), Color.ORANGE_RED, true)
		for j in int(h / 12):
			if _rng.randf() < 0.6:
				_box(p + Vector3.UP * (12 * j + 2), Vector3(12.1, 0.20, 11.1), WHITE.darkened(0.4), true)
	for i in 6:
		var p := Vector3(79 * s, 0, (i - 3) * 19)
		var h := _rng.randf_range(29, 58)
		for j in 9:
			_box(p + Vector3.UP * (j + 0.5) * h / 9, Vector3(3, h / 9, 3), RED if j % 2 == 0 else SILVER)
		_box(p + Vector3.UP * h, Vector3(2, 0.48, 2), Color("ff370d"), true)
	for x in [-55, 54]:
		var p := Vector3(x, 0, 98 * s)
		var top := p + Vector3.UP * 43
		var elbow := p + Vector3.UP * 28
		var hook := elbow + Vector3(-27 * s, 7, 0)
		for k in [-1, 1]:
			_beam(p + Vector3(9 * k, 0, 0), elbow + Vector3(4 * k, 0, 0), 1.4, RED)
			_beam(elbow + Vector3(4 * k, 0, 0), top, 1.2, RED)
		_beam(elbow + Vector3(12 * s, 0, 0), elbow, 2, RED)
		_beam(elbow, hook, 1.5, RED)
		_beam(top, hook, 0.19, STEEL)
		_beam(top, elbow + Vector3(12 * s, 0, 0), 0.22, STEEL)
		_beam(hook, hook - Vector3.UP * 13, 0.17, STEEL)
		_box(hook - Vector3.UP * 14, Vector3(7, 2.5, 3), RED)
		_box(top, Vector3(0.8, 0.65, 0.8), Color.ORANGE_RED, true)

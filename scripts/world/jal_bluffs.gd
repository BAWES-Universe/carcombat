extends RefCounted
## Wind-cut limestone outcrops. Alternating the clusters on either side
## of each cut gives cars short stretches of cover and gaps to turn out.
const LAND := preload("res://scripts/world/jal_land.gd")
const HIGH := [0.0, 0.31, 0.34, 0.38, 0.46, 0.7, 0.81, 0.83, 0.97, 1.0]
const WIDTH := [1.32, 1.04, 0.96, 0.93, 0.9, 0.83, 0.93, 0.88, 0.78, 0.64]
const SIDES := 12
var _st: SurfaceTool
var _body: StaticBody3D
var _rng := RandomNumberGenerator.new()
var _visible := DisplayServer.get_name() != "headless"


func build(parent: Node3D) -> void:
	_rng.seed = 752
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/mutla_crest.gdshader")
	mat.set_shader_parameter("rock", preload("res://assets/textures/concrete/diffuse.jpg"))
	mat.set_shader_parameter("sand", preload("res://assets/textures/sand/diffuse.jpg"))
	for arm in 8:
		_body = StaticBody3D.new()
		_body.name = "Bluffs"
		parent.add_child(_body)
		if _visible:
			_st = SurfaceTool.new()
			_st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var direction := Vector2.RIGHT.rotated(arm * PI / 4)
		var sign_side := 1 if arm % 2 else -1
		for radius: int in [210, 317, 407, 541, 628, 974, 1130, 1270]:
			var point := direction * radius + direction.orthogonal() * sign_side * _rng.randf_range(33, 47)
			var h := _rng.randf_range(7, 16)
			var width := _rng.randf_range(8, 14)
			_tor(point, width, h)
			_tor(point - direction * (width + 3), width * 0.58, h * 0.51)
			sign_side *= -1
		# Higher crowns are visible over the central basin from the road.
		for radius: int in [276, 455, 1090, 1320]:
			var crest := direction.rotated(PI / 8) * radius
			var width := _rng.randf_range(10, 19)
			var h := _rng.randf_range(10, 23)
			_tor(crest, width, h)
			_tor(crest + direction.orthogonal() * width, 0.53 * width, 0.68 * h)
		if _visible:
			_st.generate_normals()
			var rock := MeshInstance3D.new()
			rock.mesh = _st.commit()
			rock.material_override = mat
			parent.add_child(rock)


func _tor(point: Vector2, radius: float, h: float) -> void:
	var p := LAND.at(point.snapped(Vector2.ONE * LAND.CELL))
	var col := CollisionShape3D.new()
	var rock := CylinderShape3D.new()
	rock.radius = radius * 0.94
	rock.height = h + 6
	col.position = p + Vector3.UP * (h - 6) * 0.5
	col.shape = rock
	_body.add_child(col)
	if not _visible:
		return
	# Keep drawing and headless physics in lockstep. No RNG in the mesh pass.
	var points := PackedVector3Array()
	for row in HIGH.size():
		for j in SIDES:
			var angle := TAU * j / SIDES
			var scale := 1.0 + 0.1 * sin(angle * 5 + p.z) + 0.04 * cos(row * 2 + j + p.x)
			var reach := float(WIDTH[row]) * scale * radius
			var lift := -11.0 if row == 0 else h * float(HIGH[row]) + sin(angle + p.z) * 0.62
			points.append(p + Vector3(cos(angle) * reach, lift, sin(angle) * reach))
	for row in HIGH.size() - 1:
		for j in SIDES:
			var a := row * SIDES + j
			var b := row * SIDES + (j + 1) % SIDES
			for v in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
				_st.add_vertex(points[v])
	for j in SIDES:
		_st.add_vertex(p + Vector3.UP * h)
		_st.add_vertex(points[j - SIDES])
		_st.add_vertex(points[(j + 1) % SIDES - SIDES])

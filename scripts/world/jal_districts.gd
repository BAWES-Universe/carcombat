extends "res://scripts/world/coastal_kit.gd"
## Permanent cover, drive-through landmarks and two elevated combat lanes.
const LAND := preload("res://scripts/world/jal_land.gd")
const PLASTER := Color("ce9254")
const TENT := Color("372637")
var _body: StaticBody3D
var _road: ShaderMaterial


func build(parent: Node3D, districts: Array) -> void:
	_road = LAND.surface()
	_road.set_shader_parameter("viaduct", true)
	var details := preload("res://scripts/world/jal_landmarks.gd").new()
	var visible := DisplayServer.get_name() != "headless"
	for i in districts.size():
		var d: Array = districts[i]
		var p := LAND.at(Vector2(d[1], d[2]))
		_body = StaticBody3D.new()
		_body.name = d[0]
		_body.position = p
		parent.add_child(_body)
		if i in [0, 5]:
			_span(parent, p, i == 5)
		for side: int in [-1, 1]:
			for end: int in [-1, 1]:
				# Keep the ring highway and all eight approaches clear.
				var q := p + Vector3(56 * side, 0, 56 * end)
				if i in [2, 4, 6, 8]:
					q = p + Vector3(39 * side, 0, 83 * end)
				_site(q, i)
				if visible:
					details.decorate(parent, q, i, side, end)
		details.finish(parent)
		finish(parent)


func _block(p: Vector3, size: Vector3, tint: Color) -> void:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = p - _body.position
	_body.add_child(collision)
	box(p, size, tint)


func _span(parent: Node3D, p: Vector3, cable: bool) -> void:
	ArenaKit.box_body(parent, "Flyover", p + Vector3.UP * 9.5, Vector3(22, 1, 128), _road)
	for side: int in [-1, 1]:
		var ramp := StaticBody3D.new()
		ramp.name = "OnRamp"
		ramp.position = p + Vector3(0, -0.08, 92 * side)
		ramp.rotation.y = PI if side < 0 else 0
		var mesh := MeshInstance3D.new()
		mesh.mesh = ArenaMesh.wedge(22, 56, 10.08)
		mesh.material_override = _road
		ramp.add_child(mesh)
		var col := CollisionShape3D.new()
		col.shape = mesh.mesh.create_convex_shape()
		ramp.add_child(col)
		parent.add_child(ramp)
		for end: int in [-1, 1]:
			var foot := p + Vector3(side * 11, 0, 35 * end)
			var h := 64.0 if cable else 9.0
			_block(foot + Vector3.UP * (h * 0.5), Vector3(3, h, 4), WHITE)
			box(foot + Vector3.UP * 3, Vector3(3.2, 2, 4.2), MARINE)
			if cable:
				for k in 6:
					var top := foot + Vector3.UP * (40 + k * 4)
					for direction: int in [-1, 1]:
						pipe(top, foot + Vector3(0, 10, direction * end * (7 + k * 4)), 0.22, WHITE)
				strut(foot + Vector3.UP * 59, foot + Vector3(-11 * side, 59, 0), 2.6, WHITE)
		for j in range(-3, 4):
			if j == 0:
				continue
			var q := p + Vector3(10.65 * side, 10.48, 18 * j)
			_block(q, Vector3(0.7, 1, 16), WHITE)
			box(q, Vector3(0.73, 0.4, 16), MARINE if cable else CITRUS)
		for end: int in [-1, 1]:
			var a := p + Vector3(side * 10.76, 0, 120 * end)
			var b := p + Vector3(side * 10.76, 10, 64 * end)
			strut(a, b, 0.31, CITRUS, true)
			for j in 6:
				var v := a.lerp(b, 0.18 + j * 0.14) + Vector3.UP * 0.12
				strut(v, v + Vector3(-3.3 * side, -0.36, 2 * end), 0.32, WHITE)


func _site(p: Vector3, i: int) -> void:
	match i:
		0, 4, 7:
			for s: int in [-1, 1]:
				_block(p + Vector3(s * 11, 4, 0), Vector3(3, 8, 26), PLASTER)
			_block(p + Vector3.UP * 8.6, Vector3(27, 1.2, 28), MARINE)
		1, 8:
			_block(p + Vector3.UP * 6, Vector3(5, 12, 5), WHITE)
		2:
			for s: int in [-1, 1]:
				_block(p + Vector3(s * 11, 2.75, 0), Vector3(1, 5.5, 19), TENT)
			_block(p + Vector3.UP * 5.8, Vector3(24, 0.6, 19), TENT)
		3, 6:
			_block(p + Vector3.UP * 7, Vector3(14, 14, 15), WHITE)
		5:
			_block(p + Vector3.UP * 3, Vector3(9, 6, 35), RUST)

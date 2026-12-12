extends "res://scripts/world/coastal_kit.gd"
## Retired parcel freighter. Longitudinal sections define both the skin and
## collision. Its underbelly is a real east/west passage between the bogies.
const SHELL := Color("eee6d8")
const LIVERY := Color("034659")
const FIN := Color("008b84")
const BURNT := Color("e95418")
const PLEXI := Color("162d3e")
const TIRE := Color("17202d")
# Axial stations in metres, along Z. Centre height and section radius.
const SECTIONS := [
	Vector3(-40.0, 9.6, 0.25),
	Vector3(-39, 9.6, 2.1),
	Vector3(-37, 9.99, 3.35),
	Vector3(-34, 10.45, 4.3),
	Vector3(-30, 10.8, 5.0),
	Vector3(-26, 10.8, 5.3),
	Vector3(17, 10.8, 5.3),
	Vector3(23, 11.2, 4.85),
	Vector3(29, 12.3, 3.54),
	Vector3(35, 13.3, 2.07),
	Vector3(39, 14.1, 0.75)
]
var _skin := SurfaceTool.new()


func build(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Freighter965"
	body.position = Vector3(84, 0, 60)
	parent.add_child(body)
	_skin.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cabin(body)
	_gear(body, 0, -27)
	for s: int in [-1, 1]:
		_gear(body, 5.0 * s, 9)
		_wing(body, s)
		_motor(body, s * 15.0)
	_tail(body)
	var skin := MeshInstance3D.new()
	skin.mesh = _skin.commit()
	var paint := ArenaKit.mat(Color.WHITE, 0.34, 0.22)
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	skin.material_override = paint
	body.add_child(skin)
	finish(body)


func _solid(body: StaticBody3D, points: PackedVector3Array) -> void:
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	cs.shape = shape
	body.add_child(cs)


func _circle(station: Vector3, angle: float) -> Vector3:
	return Vector3(cos(angle) * station.z, station.y + sin(angle) * station.z, station.x)


func _cabin(body: StaticBody3D) -> void:
	for k in SECTIONS.size() - 1:
		var a: Vector3 = SECTIONS[k]
		var b: Vector3 = SECTIONS[k + 1]
		var hull := PackedVector3Array()
		for i in 32:
			var t := i * TAU / 32
			var u := (i + 1) * TAU / 32
			var normal := Vector3(cos(t), sin(t), 0.0)
			var col := SHELL
			if sin(t + TAU / 64) < -0.18:
				col = LIVERY
			if i in [15, 0]:
				col = BURNT
			if i in [16, 31]:
				col = FIN
			if i in [2, 3, 12, 13] and k in [2, 3]:
				col = PLEXI
			_skin.set_color(col)
			ArenaMesh._quad(_skin, _circle(a, t), _circle(a, u), _circle(b, u), _circle(b, t), normal)
			if i % 3 == 0:
				hull.append(_circle(a, t))
				hull.append(_circle(b, t))
			if k == 0 or k == SECTIONS.size() - 2:
				var end := a if k == 0 else b
				var c := Vector3(0, end.y, end.x)
				ArenaMesh._quad(
					_skin, _circle(end, t), _circle(end, u), c, c, Vector3.FORWARD if k == 0 else Vector3.BACK
				)
		_solid(body, hull)
	for s: int in [-1, 1]:
		# Cockpit mullions, freight doors and small seal windows.
		for z in [-36.3, -34.5, -32.2]:
			var st := (
				SECTIONS[2].lerp(SECTIONS[3], (z + 37.0) / 3.0)
				if z < -34
				else SECTIONS[3].lerp(SECTIONS[4], (z + 34.0) / 4.0)
			)
			var lo := _circle(st, PI * 0.122)
			var hi := _circle(st, PI * 0.25)
			lo.x *= s
			hi.x *= s
			strut(lo, hi, 0.16, WHITE)
		for j in 24:
			var z := -24 + j * 1.68
			if abs(z + 17) < 2.5 or abs(z - 6) < 2.8:
				continue
			box(Vector3(s * 5.19, 11.97, z), Vector3(0.15, 0.83, 0.53), PLEXI, Basis(Vector3.BACK, s * 0.21))
		for z in [-17, 6]:
			for edge: int in [-1, 1]:
				strut(Vector3(s * 5.2, 9.96, z + edge * 2.41), Vector3(s * 5.1, 12.0, z + edge * 2.41), 0.24, BRASS)
				box(Vector3(s * 5.09, 12.42, z + edge * 1.4), Vector3(0.19, 0.44, 0.75), PLEXI)
			box(Vector3(s * 5.32, 10.14, z), Vector3(0.09, 0.4, 4.9), SHELL)
		lettering(body, "SAFAT   EXPRESS", Vector3(5.21 * s, 13.09, -7.6), s * PI * 0.5, 1.64, LIVERY)


# Extruded swept surfaces, shared collision at the actual wing height.
func _blade(body: StaticBody3D, quad: PackedVector3Array, thickness: Vector3, tint: Color) -> void:
	var high := PackedVector3Array()
	var points := PackedVector3Array()
	for p in quad:
		high.append(p + thickness)
		points.append(p)
		points.append(p + thickness)
	_solid(body, points)
	_skin.set_color(tint)
	ArenaMesh._quad(_skin, quad[0], quad[1], quad[2], quad[3], -thickness)
	ArenaMesh._quad(_skin, high[0], high[1], high[2], high[3], thickness)
	var origin := (quad[0] + quad[1] + quad[2] + quad[3]) * 0.25
	for i in 4:
		var j := (i + 1) % 4
		ArenaMesh._quad(_skin, quad[i], quad[j], high[j], high[i], (quad[i] + quad[j]) * 0.5 - origin)


func _wing(body: StaticBody3D, s: int) -> void:
	var a := Vector3(s * 3, 8.6, -10)
	var b := Vector3(s * 40, 12.3, 9.5)
	var c := Vector3(s * 40, 12.3, 13.8)
	var d := Vector3(s * 3, 8.6, 10)
	_blade(body, [a, b, c, d], Vector3.UP * 0.87, SHELL)
	_blade(body, [b, c, c + Vector3(s * 1.3, 4.9, 1.7), b + Vector3(s * 1.3, 4.9, 3.1)], Vector3.RIGHT * s * 0.31, FIN)
	strut(a, b, 0.52, STEEL)
	for f in [0.3, 0.48, 0.67, 0.88]:
		var p := d.lerp(c, f)
		strut(p - Vector3.BACK * 5, p + Vector3.BACK * 1.3, 0.61, STEEL)
		strut(p, p + Vector3.BACK * 1.4, 0.32, LIVERY)
	for f in [0.08, 0.24]:
		strut(d.lerp(a, f) + Vector3.UP * 0.86, c.lerp(b, f) + Vector3.UP * 0.86, 0.13, LIVERY)
	box(b + Vector3.UP * 0.3, Vector3.ONE * 0.58, RED if s < 0 else Color("28f894"), Basis.IDENTITY, true)


func _tail(body: StaticBody3D) -> void:
	_blade(
		body,
		[Vector3(-0.45, 14, 17), Vector3(-0.45, 29, 32), Vector3(-0.45, 29, 38), Vector3(-0.45, 14, 36)],
		Vector3.RIGHT * 0.9,
		LIVERY
	)
	for s: int in [-1, 1]:
		_blade(
			body,
			[Vector3(0, 13.8, 25), Vector3(15 * s, 16, 35), Vector3(15 * s, 16, 38), Vector3(0, 13.8, 33)],
			Vector3.UP * 0.65,
			SHELL
		)
		for i in 3:
			var z := 20 + i * 2
			strut(Vector3(0.47 * s, 16.1, z), Vector3(0.47 * s, 28.9, z + 12.8), 0.63, [BRASS, WHITE, BURNT][i])
		lettering(body, "965", Vector3(0.65 * s, 18.9, 32), s * PI / 2, 2.7, WHITE)


func _motor(body: StaticBody3D, x: float) -> void:
	var center := Vector3(x, 7.25, -7)
	pipe(center, center + Vector3.BACK * 7.5, 2.55, FIN)
	pipe(center - Vector3.BACK * 0.2, center + Vector3.BACK * 0.48, 2.69, SHELL)
	pipe(center - Vector3.BACK * 0.32, center + Vector3.BACK * 0.2, 2.31, INK)
	pipe(center + Vector3.BACK * 7.5, center + Vector3.BACK * 9, 2, STEEL)
	pipe(center + Vector3.BACK * 8.6, center + Vector3.BACK * 9.2, 1.7, TIRE)
	for i in 18:
		var rot := Basis(Vector3.BACK, TAU * i / 18)
		box(center + rot * Vector3(0, 1.18, -0.34), Vector3(0.15, 1.89, 0.1), STEEL, rot * Basis(Vector3.BACK, 0.26))
	pipe(center - Vector3.BACK * 0.59, center, 0.48, SHELL)
	var points := PackedVector3Array()
	for i in 12:
		var v := Basis(Vector3.BACK, TAU * i / 12) * Vector3.RIGHT * 2.62
		points.append(center + v)
		points.append(center + v + Vector3.BACK * 9)
	_solid(body, points)


func _gear(body: StaticBody3D, x: float, z: float) -> void:
	var p := Vector3(x, 0, z)
	pipe(p + Vector3.UP * 0.94, p + Vector3.UP * 7.5, 0.46, STEEL)
	strut(p + Vector3.UP * 2.25, p + Vector3(0, 7, -4.5), 0.28, WHITE)
	box(p + Vector3.UP * 3.76, Vector3(1.6, 1.67, 0.71), LIVERY)
	for s: int in [-1, 1]:
		for j: int in [-1, 1]:
			var a := p + Vector3(0.42 * s, 1.1, 1.17 * j)
			pipe(a, a + Vector3.RIGHT * s * 0.72, 1.1, TIRE)
			pipe(a, a + Vector3.RIGHT * s * 0.79, 0.69, STEEL)
	var col := CollisionShape3D.new()
	var hull := BoxShape3D.new()
	hull.size = Vector3(2.25, 6, 4.4)
	col.shape = hull
	col.position = p + Vector3.UP * 3
	body.add_child(col)

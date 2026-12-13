extends RefCounted
## Mesh pen in site-local metres. Bake each silhouette and its small detailing
## separately, once per archetype. No draws per bolt, beam, tassel or plank.

enum { PAINT, IRON, WOOD, TENT, SADU, GLOW, CANVAS, CANDY, WARNING, CORD, ENAMEL, GALVANIZED }
enum { STILL, BEAM, ROD, FLY, SAIL }

const UP := Vector3.UP
const RED := Color("a5311a")
const DARK := Color("252222")
const BLACK := Color("1b1917")
const BONE := Color("eadab0")
const SLATE := Color("344444")
const BRASS := Color("dea444")
const RUST := Color("834127")
const OAK := Color("96582e")
const SUN := Color("ffb636")
const COPPER := Color("ba6027")

class Layer:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var tags := PackedVector2Array()
	var colors := PackedColorArray()

	func bake() -> ArrayMesh:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = points
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_INDEX] = indices
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_TEX_UV] = tags
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		return mesh


var shell := Layer.new()
var fine := Layer.new()
var pen := shell
var motion := STILL


func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, finish := PAINT) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var i := pen.points.size()
	var tri := d == a or d == c
	for point: Vector3 in [a, b, c] if tri else [a, b, c, d]:
		pen.points.append(point)
		pen.normals.append(normal)
		pen.colors.append(tint)
		pen.tags.append(Vector2(finish, motion))
	pen.indices.append(i)
	pen.indices.append(i + 1)
	pen.indices.append(i + 2)
	if not tri:
		pen.indices.append(i)
		pen.indices.append(i + 2)
		pen.indices.append(i + 3)


func timber(p: Vector3, size: Vector3, tint: Color, finish := WOOD, axes := Basis.IDENTITY) -> void:
	var edges := [axes.x * size.x * 0.5, axes.y * size.y * 0.5, axes.z * size.z * 0.5]
	for i in 3:
		var u: Vector3 = edges[(i + 1) % 3]
		var v: Vector3 = edges[(i + 2) % 3]
		for signum: int in [-1, 1]:
			var o: Vector3 = p + edges[i] * signum
			face(o - u - v, o - u + v, o + u + v, o + u - v, tint, finish)


func rail(a: Vector3, b: Vector3, width: float, tint: Color, finish := IRON) -> void:
	var span := b - a
	timber((a + b) * 0.5, Vector3(width, width, span.length()), tint, finish,
		Basis(Quaternion(Vector3.BACK, span.normalized())))


func tube(a: Vector3, b: Vector3, radius: float, tint: Color, end_radius := -1.0,
		sides := 8, finish := IRON, caps := true) -> void:
	var axis := Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	var u := axis.x
	if end_radius < 0:
		end_radius = radius
	for step in sides:
		var angle := (step + 1.0) * TAU / sides
		var v := axis.x * cos(angle) + axis.z * sin(angle)
		face(a + u * radius, a + v * radius, b + v * end_radius, b + u * end_radius, tint, finish)
		if caps:
			face(a, a + v * radius, a + u * radius, a, tint, finish)
			face(b, b + u * end_radius, b + v * end_radius, b, tint, finish)
		u = v


func cable(a: Vector3, b: Vector3, radius: float, tint: Color, sag := 0.0) -> void:
	var p := a
	var segments := 1 if is_zero_approx(sag) else 6
	for i in segments:
		var t := (i + 1.0) / segments
		var q := a.lerp(b, t) - UP * (sag * 4.0 * t * (1.0 - t))
		tube(p, q, radius, tint, radius, 4, CORD, false)
		p = q


func lathe(p: Vector3, contour: Array, tint: Color, sides := 10, finish := IRON) -> void:
	# [height, radius] pairs in ascending order.
	for i in range(0, contour.size() - 2, 2):
		tube(p + UP * contour[i], p + UP * contour[i + 2], contour[i + 1],
			tint, contour[i + 3], sides, finish, false)


func pennant(p: Vector3, h: float, tint: Color) -> void:
	tube(p, p + UP * h, 0.085, SLATE, 0.06)
	motion = FLY
	var tip := p + UP * (h - 0.15)
	for i in 6:
		var a := tip + Vector3(i * 0.62, -0.12 * i, sin(i) * 0.38)
		var b := tip + Vector3((i + 1) * 0.62, -0.12 * (i + 1), sin(i + 1) * 0.38)
		face(a, b, b-UP*(5.1-i)*0.23, a-UP*(6.1-i)*0.23, BONE if i == 1 else tint, CANVAS if i == 1 else ENAMEL)
	motion = STILL


func cistern(base: Vector3, r: float, h: float, tint: Color, stripe: Color, taper: float) -> void:
	pen = shell
	var top := base + UP * h
	tube(base - UP * 0.25, top, r, tint, r, 18, GALVANIZED, false)
	tube(top, top + UP * taper, r + 0.085, tint.darkened(0.21), 0.60, 18, IRON, false)
	tube(top + UP * taper, top + UP * (taper + 0.35), 0.62, SLATE)
	tube(top + UP * (taper + 0.35), top + UP * (taper + 0.49), 0.83, stripe, 0.42)
	for row: int in [0, 1]:
		var at := base + UP * h * (0.7 + row * 0.12)
		tube(at, at + UP * h * (0.09 - row * 0.065), r + 0.025, stripe, r + 0.025, 18, IRON, false)
	tube(base - UP * 0.24, base + UP * 0.31, r + 0.12, SLATE, -1, 18, PAINT)
	pen = fine
	for i in int(h * 1.3):
		var y := i * 0.77 + 0.29
		tube(base + UP * y, base + UP * (y + 0.067), r + 0.055, tint.darkened(0.22), -1, 18, IRON, false)
	for i in 18:
		var radial := Vector3.RIGHT.rotated(UP, i * TAU / 18.0)
		rail(top + radial * (r + 0.04), top + UP * taper + radial * 0.61, 0.057, tint)
		rail(base + radial * (r + 0.03), top + radial * (r + 0.03), 0.044, tint.darkened(0.1))
	var ladder := base + Vector3(0, 0, (r + 0.26) * signf(base.z))
	for side: int in [-1, 1]:
		var side_rail := ladder + Vector3(side * 0.48, 0, 0)
		rail(side_rail, side_rail + UP * (h + 0.94), 0.085, stripe)
		for i in int(h * 0.5):
			var bolt := side_rail + UP * (i * 2 + 0.4)
			rail(bolt, bolt - Vector3(0, 0, 0.39 * signf(base.z)), 0.064, RUST)
	for i in int((h + 0.58) * 2.6):
		var mid := ladder + UP * (i * 0.38 + 0.45)
		rail(mid - Vector3(0.5, 0, 0), mid + Vector3(0.5, 0, 0), 0.062, BONE)
	pen = shell

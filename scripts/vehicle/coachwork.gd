extends RefCounted

## The six keepsakes from Night Shift, built directly in GLB-local coordinates.
## Each design is baked once into one shared, opaque mesh. No extra processing
## node, lights, collision, bones, shadow passes or scene-wide material overrides.
const FINISH := preload("res://scripts/vehicle/coachwork.gdshader")
const TAR := Color("151824")
const IRON := Color("3e475680")
const STEEL := Color("a7bfd380")
const SILVER := Color("edf6fb80")
const COPPER := Color("db511380")
const BRASS := Color("ffac2980")
const RED := Color("e71909")
const AMBER := Color("ff730800")
const SIDES := [-1.0, 1.0]

static var _meshes: Dictionary[String, ArrayMesh] = {}
static var _finish: ShaderMaterial
static var reduced_motion := false

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _pivots := PackedVector2Array()
var _pivot := Vector2.ZERO


static func sync_motion() -> void:
	reduced_motion = UserSettings.reduced_motion
	_finish.set_shader_parameter("motion", not reduced_motion)


static func install(body: Node3D, id: String) -> void:
	if not _meshes.has(id):
		if not _finish:
			_finish = ShaderMaterial.new()
			_finish.shader = FINISH
			sync_motion()
		_meshes[id] = new()._build(id)
	var kit := MeshInstance3D.new()
	kit.name = "Keepsake"
	kit.mesh = _meshes[id]
	kit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	kit.visibility_range_end = 48.0
	kit.visibility_range_end_margin = 3.0
	body.add_child(kit)


func _build(id: String) -> ArrayMesh:
	match id:
		"hero": _pistons()
		"raider": _delivery()
		"scrap": _recovery()
		"desert": _camp()
		"police": _fishing()
		"toxic": _motor()
		_: _pistons()  # A new roster entry can ship before its custom keepsake.
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _pivots
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _finish)
	return mesh


## Ghalia. A pair of oversize pistons welded into the cage like a V engine.
## One is scorched where it seized, the other machined bright in the shop.
func _pistons() -> void:
	_box(Vector3(0, 0.80, 1.15), Vector3(0.72, 0.19, 0.27), IRON)
	for side: float in SIDES:
		var pin := Vector3(side * 0.13, 0.83, 1.15)
		var crown := Vector3(side * 0.69, 1.54, 1.02)
		var axis := (crown - pin).normalized()
		var skirt := crown - axis * 0.36
		_tube(pin, skirt, 0.104, BRASS, 6, 0.061)
		var channel := Vector3.BACK * 0.025
		_tube(pin + channel, skirt + channel, 0.073, IRON, 6, 0.040)
		_tube(pin, pin + Vector3.BACK * 0.15, 0.145, STEEL)
		_tube(pin, pin + Vector3.BACK * 0.17, 0.079, TAR, 6)
		_tube(pin, pin + Vector3.BACK * 0.18, 0.049, BRASS, 6)
		_tube(skirt, crown, 0.19, COPPER if side < 0 else STEEL, 10)
		_tube(skirt, skirt + axis * 0.035, 0.193, IRON, 10)
		for distance in [0.05, 0.13]:
			var ring: Vector3 = crown - axis * distance
			_tube(ring, ring - axis * 0.036, 0.199, TAR, 10)
		_tube(crown, crown + axis * 0.035, 0.197, BRASS, 10)
		_tube(crown, crown + axis * 0.041, 0.146, TAR if side < 0 else IRON, 10)
		_tube(crown, crown + axis * 0.048, 0.108, IRON if side < 0 else STEEL, 10)
		var wrist := skirt + axis * 0.10
		_tube(wrist, wrist + Vector3.BACK * 0.199, 0.069, TAR, 8)
		_tube(wrist, wrist + Vector3.BACK * 0.204, 0.043, BRASS, 6)


## Mishal. A delivery trunk with speed arrows on swept end plates. A vacuum
## flask with a D handle sits beside two lidded karak cups in a clamped rack.
func _delivery() -> void:
	const AQUA := Color("03cad700")
	const PLUM := Color("300d48")
	_box(Vector3(0, 0.91, 1.16), Vector3(1.10, 0.56, 0.55), PLUM)
	_box(Vector3(0, 1.18, 1.16), Vector3(1.16, 0.09, 0.60), TAR)
	_box(Vector3(0, 1.12, 1.16), Vector3(1.12, 0.04, 0.58), AQUA)
	for side: float in SIDES:
		_box(Vector3(side * 0.40, 0.95, 1.16), Vector3(0.09, 0.53, 0.58), BRASS)
		_box(Vector3(side * 0.40, 1.04, 1.46), Vector3(0.13, 0.095, 0.035), IRON)
		# The express mark repeats on the trunk and the two wing tips.
		for k in 2:
			var nose := Vector3(side * 0.56, 0.91, 0.92 + 0.18 * k)
			for sign_y: float in SIDES:
				_tube(nose, nose + Vector3(0, sign_y * 0.12, 0.12), 0.04, BRASS, 4)
		var x := side * 1.03
		_plate([Vector3(x, 1.10, 1.83), Vector3(x, 1.15, 2.29),
			Vector3(x, 1.66, 2.40), Vector3(x, 1.54, 2.07)], Vector3(side * 0.06, 0, 0), PLUM)
		var tip := Vector3(side * 1.10, 1.36, 2.04)
		for k in 2:
			var color := AQUA if k == 0 else Color("ff307f00")
			for sign_y: float in SIDES:
				_tube(tip, tip + Vector3(0, sign_y * 0.125, 0.14), 0.038, color, 4)
			tip.z += 0.128
	var flask := Vector3(-0.18, 1.20, 1.12)
	_tube(flask, flask + Vector3.UP * 0.40, 0.14, BRASS, 10)
	for height in [0.15, 0.33]:
		var band: Vector3 = flask + Vector3.UP * height
		_tube(band, band + Vector3.UP * 0.034, 0.146, PLUM, 10)
	_tube(flask, flask + Vector3.UP * 0.43, 0.09, TAR)
	_tube(flask + Vector3.UP * 0.42, flask + Vector3.UP * 0.51, 0.115, STEEL)
	for y in [1.30, 1.52]:
		_box(Vector3(-0.36, y, 1.12), Vector3(0.23, 0.04, 0.055), TAR)
	_box(Vector3(-0.46, 1.41, 1.12), Vector3(0.042, 0.22, 0.055), TAR)
	for x in [0.12, 0.36]:
		var cup := Vector3(x, 1.22, 1.12)
		_tube(cup, cup + Vector3.UP * 0.23, 0.075, Color("f9206d"), 8, 0.105)
		_tube(cup + Vector3.UP * 0.23, cup + Vector3.UP * 0.27, 0.11, SILVER)
		_tube(cup, cup + Vector3.UP * 0.11, 0.117, TAR)
	_box(Vector3(0.075, 1.25, 1.12), Vector3(0.84, 0.065, 0.32), IRON)


## Rashed. A hazard-striped gantry over the Shuwaikh winch. Red hook
## rides between the existing rails, secured at the bottom to the drum.
func _recovery() -> void:
	for side: float in SIDES:
		var bearing := Vector3(side * 0.41, 1.60, 1.72)
		_tube(Vector3(side * 0.57, 0.93, 1.08), bearing, 0.086, IRON, 6)
		_tube(Vector3(side * 0.40, 0.94, 2.22), bearing, 0.082, BRASS, 6)
		_tube(bearing, bearing + Vector3.RIGHT * side * 0.16, 0.10, STEEL)
		var lamp := Vector3(side * 0.51, 1.72, 1.72)
		_tube(lamp, lamp + Vector3.UP * 0.13, 0.086, AMBER, 8, 0.073)
	_box(Vector3(0, 1.64, 1.72), Vector3(1.12, 0.20, 0.23), TAR)
	for k in 6:
		var a := Vector3(-0.55 + k * 0.175, 1.54, 1.84)
		_plate([a, a + Vector3(0.093, 0, 0), a + Vector3(0.19, 0.20, 0),
			a + Vector3(0.097, 0.20, 0)], Vector3(0, 0, -0.25), Color("ffac04"))
	_tube(Vector3(0, 1.62, 1.78), Vector3(0, 1.62, 2.02), 0.105, STEEL)
	var neck := Vector3(0, 1.62, 2.05)
	_tube(neck, neck + Vector3.DOWN * 0.16, 0.083, RED)
	_tube(neck + Vector3.BACK * 0.09, neck + Vector3.FORWARD * 0.09, 0.11, RED)
	_tube(neck + Vector3.BACK * 0.10, neck, 0.060, BRASS, 6)
	var point := neck + Vector3.DOWN * 0.14
	for i in 10:
		var angle := deg_to_rad(50.0 + 27.0 * i)
		var end := Vector3(-0.18 * cos(angle), 1.29 + 0.18 * sin(angle), 2.05)
		_tube(point, end.lerp(point, -0.28), 0.065 if i < 9 else 0.043, RED, 6,
			0.015 if i == 9 else -1.0)
		point = end
	_tube(point, neck - Vector3.UP * 0.18, 0.017, STEEL, 6)
	_tube(Vector3(0, 1.11, 2.05), Vector3(0, 0.98, 2.32), 0.036, STEEL, 6)


## Hessa. Six amber solar lamps for the ridge, plus a red woven camp roll.
func _camp() -> void:
	for side: float in SIDES:
		_tube(Vector3(side * 0.66, 1.18, 0.87), Vector3(side * 0.72, 1.40, 0.87), 0.046, IRON)
		_tube(Vector3(side * 0.72, 1.40, 0.87), Vector3(0, 1.57, 0.87), 0.055, IRON)
		for k in 3:
			var lens := Vector3(side * (0.139 + 0.27 * k), 1.55 - 0.062 * k, 0.87)
			_tube(lens + Vector3.FORWARD * 0.11, lens + Vector3.BACK * 0.11, 0.143, TAR, 10)
			_tube(lens + Vector3.FORWARD * 0.13, lens + Vector3.BACK * 0.13, 0.117, BRASS)
			_tube(lens + Vector3.FORWARD * 0.143, lens + Vector3.BACK * 0.143, 0.090, AMBER)
	var roll := Vector3(0, 1.23, 1.26)
	_tube(roll - Vector3.RIGHT * 0.73, roll + Vector3.RIGHT * 0.73, 0.137, Color("c22a19"), 10)
	for side: float in SIDES:
		var outward := Vector3.RIGHT * side
		_tube(roll, roll + outward * 0.74, 0.088, TAR)
		_tube(roll, roll + outward * 0.75, 0.051, Color("c22a19"))
		for x in [0.15, 0.53]:
			_tube(roll + outward * x, roll + outward * (x + 0.084), 0.15, TAR)
			_tube(roll + outward * (x + 0.028), roll + outward * (x + 0.056), 0.16, Color("ffe2b4"))
	# A repeat of the woven diamonds on her race wrap.
	for i in 3:
		var center := roll + Vector3(0.38 * (i - 1), 0.015, 0.139)
		_diamond(center, 0.131, TAR)
		_diamond(center + Vector3.BACK * 0.004, 0.091, Color("ffe2b4"))
		_diamond(center + Vector3.BACK * 0.008, 0.042, RED)


func _diamond(center: Vector3, size: float, color: Color) -> void:
	var dx := Vector3.RIGHT * size
	var dy := Vector3(0, 0.78, -0.10) * size
	_triangle(center - dx, center + dy, center + dx, color)
	_triangle(center - dx, center + dx, center - dy, color)


## Bader. Two splayed rods and red floats flank his bait cooler. The silver
## pomfret on the back has the deep diamond body and forked tail of a zubaidi.
func _fishing() -> void:
	_box(Vector3(0, 1.24, 1.51), Vector3(0.90, 0.36, 0.54), Color("07507b"))
	_box(Vector3(0, 1.43, 1.51), Vector3(0.95, 0.095, 0.58), SILVER)
	for side: float in SIDES:
		_box(Vector3(side * 0.32, 1.27, 1.51), Vector3(0.056, 0.44, 0.60), TAR)
		_box(Vector3(side * 0.32, 1.33, 1.82), Vector3(0.089, 0.08, 0.035), BRASS)
		_box(Vector3(side * 0.32, 1.33, 1.84), Vector3(0.049, 0.035, 0.015), IRON)
		var butt := Vector3(side * 0.43, 0.99, 1.48)
		var tip := Vector3(side * 1.03, 2.00, 1.95)
		var pole := tip - butt
		_tube(butt, tip, 0.045, IRON, 6, 0.015)
		_tube(butt, butt + pole * 0.33, 0.060, Color("b66930"), 6)
		var reel := butt + pole * 0.38
		_tube(reel, reel + Vector3.BACK * 0.125, 0.112, BRASS, 10)
		_tube(reel, reel + Vector3.BACK * 0.134, 0.064, TAR)
		_tube(reel, reel + Vector3.BACK * 0.155, 0.025, STEEL, 6)
		for t in [0.53, 0.78, 0.97]:
			_tube(butt + pole * t, butt + pole * (t + 0.045), 0.036, SILVER, 6)
		var bob := tip + Vector3(-0.085 * side, -0.28, 0)
		_pivot = Vector2(tip.x, tip.y)
		_tube(tip, bob, 0.009, STEEL, 4)
		_tube(bob, bob + Vector3.UP * 0.12, 0.063, RED, 8, 0.023)
		_tube(bob, bob - Vector3.UP * 0.10, 0.063, SILVER, 8, 0.012)
		_pivot = Vector2.ZERO
	var eye := Vector3(0.12, 1.24, 1.82)
	_plate([Vector3(-0.12, 1.22, 1.79), Vector3(-0.02, 1.36, 1.79),
		Vector3(0.13, 1.30, 1.79), Vector3(0.21, 1.22, 1.79),
		Vector3(0.03, 1.10, 1.79)], Vector3.BACK * 0.03, SILVER)
	for side: float in SIDES:
		_plate([Vector3(-0.23, 1.22 + side * 0.11, 1.79), Vector3(-0.19, 1.22, 1.79),
			Vector3(-0.055, 1.22, 1.79)], Vector3.BACK * 0.03, STEEL)
	_tube(eye, eye + Vector3.BACK * 0.01, 0.025, TAR, 6)
	_triangle(Vector3(-0.06, 1.26, 1.827), Vector3(0.07, 1.22, 1.827),
		Vector3(-0.015, 1.19, 1.827), STEEL)


## Noor. Exposed octagonal stator between the recovery tanks, with orange
## high-voltage leads and an illuminated cell at the heart of the windings.
func _motor() -> void:
	const CELL := Color("70ef0500")
	var hub := Vector3(0, 1.40, 1.46)
	for side: float in SIDES:
		var socket := Vector3(side * 0.67, 1.15, 1.29)
		var elbow := socket + Vector3(0, 0.36, 0.0)
		_tube(socket, elbow, 0.05, RED, 6)
		_tube(elbow, hub, 0.05, RED, 6)
		_tube(socket, socket + Vector3.UP * 0.15, 0.085, IRON)
		_tube(hub, Vector3(side * 0.46, 1.15, 1.79), 0.07, IRON, 6)
	_tube(hub + Vector3.FORWARD * 0.24, hub + Vector3.BACK * 0.24, 0.34, IRON, 12)
	_tube(hub + Vector3.FORWARD * 0.26, hub + Vector3.BACK * 0.26, 0.277, CELL, 12)
	_tube(hub + Vector3.FORWARD * 0.28, hub + Vector3.BACK * 0.28, 0.218, TAR, 12)
	_tube(hub + Vector3.FORWARD * 0.30, hub + Vector3.BACK * 0.30, 0.137, BRASS, 6)
	_tube(hub + Vector3.FORWARD * 0.32, hub + Vector3.BACK * 0.32, 0.091, IRON, 6)
	_pivot = Vector2(hub.x, hub.y)
	for i in 6:
		var spoke := Vector3.UP.rotated(Vector3.FORWARD, TAU * i / 6)
		for side: float in SIDES:
			var root := hub + Vector3.BACK * side * 0.275
			_tube(root + spoke * 0.13, root + spoke * 0.29 + spoke.cross(Vector3.BACK) * 0.08,
				0.04, STEEL, 4)
	_pivot = Vector2.ZERO
	for i in 8:
		var radial := Vector3.UP.rotated(Vector3.FORWARD, TAU * (i + 0.5) / 8.0)
		var coil := hub + radial * 0.33
		var tangent := radial.cross(Vector3.BACK)
		for k in 3:
			var wire := coil + tangent * (k - 1) * 0.063
			_tube(wire + Vector3.FORWARD * 0.205, wire + Vector3.BACK * 0.205, 0.071, COPPER, 6)
		_tube(coil + Vector3.FORWARD * 0.223, coil + Vector3.BACK * 0.223, 0.095, BRASS, 6)


# Geometry helpers. All normals are flat. The outlines are convex, in either
# winding, and the second face can taper for the flasks, floats and rods.
func _plate(outline: PackedVector3Array, offset: Vector3, color: Color, taper := 1.0) -> void:
	var normal := (outline[1] - outline[0]).cross(outline[2] - outline[0])
	if normal.dot(offset) < 0:
		outline.reverse()
	var far := outline.duplicate()
	var center := Vector3.ZERO
	if taper != 1.0:
		for p in outline:
			center += p
		center /= outline.size()
	for i in far.size():
		far[i] = center + (outline[i] - center) * taper + offset
	for i in outline.size():
		var j := (i + 1) % outline.size()
		_triangle(outline[i], far[i], far[j], color)
		_triangle(outline[i], far[j], outline[j], color)
		if i > 0 and j != 0:
			_triangle(outline[0], outline[i], outline[j], color)
			_triangle(far[0], far[j], far[i], color)


func _tube(a: Vector3, b: Vector3, radius: float, color: Color, sides := 8, tip := -1.0) -> void:
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.y) > 0.99 else Vector3.UP).normalized() * radius
	var v := axis.cross(u)
	var outline := PackedVector3Array()
	for i in sides:
		var angle := TAU * i / sides
		outline.append(a + u * cos(angle) + v * sin(angle))
	_plate(outline, b - a, color, tip / radius if tip > 0 else 1.0)


func _box(center: Vector3, size: Vector3, color: Color) -> void:
	var corner := center - size * 0.5
	var dx := Vector3.RIGHT * size.x
	var dy := Vector3.UP * size.y
	_plate([corner, corner + dx, corner + dx + dy, corner + dy], Vector3.BACK * size.z, color)


func _triangle(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	for vertex in [a, b, c]:
		_vertices.append(vertex)
		_normals.append(normal)
		_colors.append(color)
		_pivots.append(_pivot)

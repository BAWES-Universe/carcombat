extends "res://scripts/world/trail_mesh.gd"
## Tiny matching bronze falcon trophies. A clue in the name at Falcon Hill,
## the other half in a camp on the far side of Wafra. Look beside the coffee.
const GILT := Color("dc9c44")
const PATINA := Color("446461")
const SHADE := Color("754225")
const CREAM := Color("f2d89b")


func _orb(p: Vector3, scale: Vector3, tint: Color, angle := 0.0, steps := 8) -> void:
	var tilt := Basis(Vector3.BACK, angle)
	for i in steps:
		var v := Vector3.RIGHT.rotated(UP, TAU * i / steps)
		var w := v.rotated(UP, TAU / steps)
		var a := p - tilt.y * scale.y
		var b := a
		for j in 6:
			var t := (j + 1.0) * PI / 6.0
			var c := p + tilt * ((v * sin(t) - UP * cos(t)) * scale)
			var d := p + tilt * ((w * sin(t) - UP * cos(t)) * scale)
			if not j:
				face(a, c, d, a, tint, IRON)
			else:
				face(a, c, d, b, tint, IRON)
			a = c
			b = d


func _wing(side: int) -> void:
	_orb(Vector3(0.121, 0.997, side * 0.188), Vector3(0.46, 0.216, 0.148), SHADE, -0.75)
	for row in 3:
		for i in 4:
			# Overlapping, tapered primaries with a lighter edge on each.
			var root := Vector3(-0.087 + 0.072 * i, 1.15 - 0.121 * row, (0.279 - 0.022 * row) * side)
			var shift := Vector3(0.046, 0.042, 0.016 * side)
			var point := root + Vector3(0.46 + row * 0.027, -0.37 - 0.11 * row, -side * 0.061)
			face(root - shift, root + shift, point, root - shift, SHADE, IRON)
			face(root - shift, root - shift * 0.59, point, root - shift, GILT, IRON)
	# Engraved chevrons on the breast.
	for i in 4:
		var a := Vector3(-0.263 + 0.054 * i, 1.12 - i * 0.088, 0)
		var b := a + Vector3(0.077, 0.044, 0.13 * side)
		face(a, b, b - UP * 0.019, a - UP * 0.04, SHADE, IRON)


func build() -> void:
	var p := Vector3.ZERO
	lathe(p, [0, 0.33, 0.066, 0.31, 0.12, 0.19, 0.41, 0.11, 0.47, 0.25], PATINA, 12)
	tube(p + UP * 0.45, p + UP * 0.517, 0.26, GILT, -1, 12)
	for i in 5:
		var z := (i - 2) * 0.053
		var tail := Vector3(0.54, 0.567, z)
		tube(Vector3(0.18, 0.95, z), tail, 0.046, SHADE, 0.038, 5)
		tube(tail, tail + Vector3(0.08, -0.08, 0), 0.038, CREAM, 0.035, 5)
	_orb(Vector3(0, 1, 0), Vector3(0.306, 0.428, 0.263), GILT, 0.46, 12)
	_orb(Vector3(-0.15, 1.276, 0), Vector3(0.24, 0.198, 0.217), CREAM, 0.0, 12)
	_orb(Vector3(-0.143, 1.38, 0), Vector3(0.241, 0.214, 0.222), SHADE, 0.0, 12)
	for side: int in [-1, 1]:
		_wing(side)
		var eye := Vector3(-0.293, 1.411, 0.156 * side)
		_orb(eye, Vector3(0.061, 0.068, 0.043), SUN)
		_orb(eye + Vector3(-0.014, 0.0, 0.025 * side), Vector3(0.043, 0.046, 0.027), BLACK)
		_orb(eye + Vector3(-0.042, 0.025, 0.041 * side), Vector3.ONE * 0.012, BONE)
		tube(eye, eye + Vector3(0.063, -0.193, 0.041 * side), 0.054, SHADE, 0.009)
		var claw := Vector3(0, 0.54, 0.091 * side)
		tube(claw, claw + Vector3(0.117, 0.25, 0), 0.04, BRASS, 0.071)
		for i in 3:
			tube(claw, claw + Vector3(-0.194, -0.041, (i - 1) * 0.061), 0.028, GILT, 0.011)
	tube(Vector3(-0.344, 1.356, 0), Vector3(-0.464, 1.323, 0), 0.094, BRASS, 0.059)
	tube(Vector3(-0.464, 1.323, 0), Vector3(-0.463, 1.226, 0), 0.057, PATINA, 0.003)

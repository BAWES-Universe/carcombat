extends "res://scripts/world/trail_mesh.gd"
## Winter camp. The curved, woven goat-hair roof is lashed over a ridge pole.
## Follow the lantern strings to the still-warm coffee hearth.


func _canopy(x: float, z: float) -> Vector3:
	var hang := sin(PI * absf(z) * 2.0 / 10.25)
	var scallop := hang * hang
	var width := absf(x) / 9.2
	return Vector3(x, 7.12 - 2.62 * width - 0.28 * scallop - sin(PI * width) * 0.42, z)


func _hearth(p: Vector3) -> void:
	lathe(p, [0, 0.55, 0.44, 0.73, 0.57, 0.79, 0.62, 0.77], Color("57362b"), 14)
	tube(p + UP * 0.52, p + UP * 0.56, 0.75, Color("df310d"), -1, 12, GLOW)
	for i in 13:
		var v := Vector3.RIGHT.rotated(UP, i * 2.4)
		var seed := p + UP * 0.55 + v * (0.52 - 0.14 * (i % 3))
		tube(seed, seed + v * 0.073 + UP * 0.11, 0.16, BLACK, 0.09, 5)
	for side: int in [-1, 1]:
		var shift := Vector3(side * 0.22, 0.66, 0.0)
		rail(p + shift + Vector3(0, 0, -0.84), p + shift + Vector3(0, 0, 0.84), 0.07, BLACK)
	_dallah(p + UP * 0.71, 1.0)


func _dallah(p: Vector3, size: float) -> void:
	# Flared base, narrow neck, bulb lid, finial, long curved spout and handle.
	var profile := [0, 0.21, 0.08, 0.24, 0.29, 0.28, 0.49, 0.13, 0.66, 0.19,
		0.69, 0.22, 0.79, 0.17, 0.92, 0.04, 0.98, 0.062, 1.03, 0.006]
	for i in profile.size():
		profile[i] *= size
	lathe(p, profile, BRASS, 12)
	var prev := p + Vector3(0.17, 0.36, 0) * size
	for i in 5:
		var t := (i + 1.0) / 5.0
		var q := p + Vector3(0.17 + t * 0.46, 0.36 + sqrt(t) * 0.55, 0) * size
		tube(prev, q, size * (0.164 - 0.15 * t), BRASS, size * (0.14 - 0.13 * t), 7, IRON, false)
		prev = q
	prev = p + Vector3(-0.21, 0.32, 0) * size
	for i in 7:
		var a := (i + 1.0) * PI / 7.0
		var q := p + Vector3(-0.21 - 0.24 * sin(a), 0.51 - 0.19 * cos(a), 0) * size
		cable(prev, q, 0.035, BRASS)
		prev = q


func _drapes(side: int) -> void:
	pen = shell
	for i in 7:
		var x := i * 9.2 * side / 7.0
		var xx := (i + 1) * 9.2 * side / 7.0
		for j in 20:
			var z := (j - 10) * 1.025
			face(_canopy(x, z), _canopy(x, z + 1.025), _canopy(xx, z + 1.025),
				_canopy(xx, z), Color("2a201e"), TENT)
		for end: int in [-1, 1]:
			var a := _canopy(x, 10.25 * end)
			var b := _canopy(xx, 10.25 * end)
			face(a, b, b - UP * 0.89, a - UP * 0.89, RED, SADU)
			pen = fine
			for k in 5:
				var tip := a.lerp(b, k * 0.2) - UP * 0.84
				tube(tip, tip - UP * (0.22 if k % 2 else 0.16), 0.027, BONE, 0.065, 5, CORD, false)
			pen = shell
	for i in 20:
		var a := _canopy(side * 9.2, (i - 10) * 1.025)
		var b := _canopy(side * 9.2, (i - 9) * 1.025)
		var wave := Vector3(side * 0.125 * sin(i * 1.6), 0, 0)
		var wave2 := Vector3(side * 0.125 * sin((i + 1) * 1.6), 0, 0)
		face(a, b, Vector3(side * 9.1, -0.18, b.z) + wave2, Vector3(side * 9.1, -0.18, a.z) + wave, BLACK, TENT)
		face(a, b, b + Vector3(side * 0.38, -0.63, 0), a + Vector3(side * 0.38, -0.63, 0), RED, SADU)
	# Low woven divans and padded backrests.
	for i in 7:
		var p := Vector3(8 * side, 0.41, (i - 3) * 2.18)
		timber(p, Vector3(1.87, 0.84, 2.16), RED, SADU)
		timber(p + Vector3(0.65 * side, 0.8, 0), Vector3(0.49, 0.88, 2.15), RED, SADU,
			Basis(Vector3.BACK, -0.16 * side))
		if i % 2 == 0:
			timber(p + Vector3(0.18 * side, 0.69, 0.41), Vector3(0.52, 0.56, 0.93), RED if i == 2 else BRASS,
				CANVAS if i == 2 else ENAMEL, Basis(Vector3.BACK, -0.32 * side))
	# Hardwood poles and lowered lighting strand on each side.
	for i in 5:
		var foot := Vector3(side * 9.08, 0, (i - 2) * 5.125)
		var pole := foot + UP * 4.88
		tube(foot, pole, 0.165, OAK, 0.125, 8, WOOD)
		var anchor := foot + Vector3(3.86 * side, 0, (i - 2) * 0.75)
		if i != (0 if side>0 else 4):
			tube(anchor, anchor + UP * 0.46, 0.085, OAK, 0.062, 6, WOOD)
			cable(pole - UP * 0.39, anchor + UP * 0.3, 0.045, BONE, 0.075)
		rail(pole - UP * 0.51, Vector3(0, 6.97, foot.z), 0.16, OAK, WOOD)
	for i in 2:
		var a := Vector3(6.7 * side, 4.84, 10.25 * i - 10.25)
		var b := a + Vector3(0, 0, 10.25)
		cable(a, b, 0.025, BLACK, 0.56)
		for k in 9:
			var t := (k + 0.5) / 9.0
			var p := a.lerp(b, t) - UP * 2.24 * t * (1 - t)
			tube(p, p - UP * 0.14, 0.055, BLACK)
			tube(p - UP * 0.14, p - UP * 0.34, 0.137, SUN, 0.095, 6, GLOW)
	pen = fine
	for i in 2:
		var center := Vector3(6.31 * side, 0.019, 4.0 * (1 - i * 2))
		timber(center, Vector3(2.3, 0.025, 5.7), RED, SADU)
		for signum: int in [-1, 1]:
			var end := center + Vector3(0, 0, signum * 2.82)
			for k in 20:
				var tip := end + Vector3(0.115 * (k - 9.5), 0, 0)
				cable(tip, tip + Vector3(0, 0, 0.155 * signum), 0.021, BONE)
	_hearth(Vector3(side * 6.09, 0, 4.2 * side))
	_dallah(Vector3(side * 7.52, 0.85, -2.21 * side), 0.76)
	pen = shell


func build() -> void:
	for side: int in [-1, 1]:
		_drapes(side)
		cistern(Vector3(-14 * side, 0, 10.5 * side), 1.63, 3.1, Color("bfcdc3"), Color("2b8183"), 0.22)
	rail(Vector3(0, 7.08, -10.8), Vector3(0, 7.08, 10.8), 0.235, OAK, WOOD)
	pennant(Vector3(9.08, 0, 10.25), 10.9, RED)
	pennant(Vector3(-9.08, 0, -10.25), 8.4, RED)

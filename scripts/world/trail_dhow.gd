extends "res://scripts/world/trail_mesh.gd"
## A beached pearling boom and the remains of its repair jetty. The teak hull
## is lofted from tapering cross-sections. Both mast stays lead to the cache.

const TURQUOISE := Color("148984")
const TAR := Color("372722")


func _hull(z: float, layer: float, side: int, lift := 0.0) -> Vector3:
	var r := absf(z / 14.0)
	var flare := 0.65 + 0.35 * sin(layer * PI * 0.55)
	var x := (3.92 - 1.96 * r * r - 1.6 * r * r * r * r) * flare + lift
	return Vector3(-11.0 + x * side, -0.41 + (4.23 + 0.012 * z * z) * layer, z)


func _keel(side: int) -> void:
	var planks := ["552e20","6f3c24","814827","8f4d29","75472e","a56333",
		"9c562c","ac6439","955a38","845231","c68547","283e43","167975","e0ab5b"]
	for i in 20:
		var z := (i - 10) * 1.4
		var w := z + 1.4
		for j in 14:
			var layer := j / 14.0
			var upper := (j + 1) / 14.0
			var tint := Color(planks[j]).darkened(0.08 * sin(i * 2.7 + j))
			face(_hull(z, layer, side), _hull(z, upper, side), _hull(w, upper, side),
				_hull(w, layer, side), tint, ENAMEL if j == 12 else WOOD)
		for row: float in [0.27, 0.72, 0.92, 1.0]:
			rail(_hull(z, row, side, 0.047), _hull(w, row, side, 0.047), 0.146,
				BONE if row == 0.92 else TAR, WOOD)
		if side < 0:
			face(_hull(z, 1, -1), _hull(z, 1, 1), _hull(w, 1, 1), _hull(w, 1, -1), OAK, WOOD)
		pen = fine
		var top := _hull(z, 1, side, 0.13)
		rail(top, top + UP * 0.51, 0.125, TAR, WOOD)
		rail(top + UP * 0.47, _hull(w, 1, side, 0.13) + UP * 0.47, 0.097, OAK, WOOD)
		for row: float in [0.33, 0.68, 0.82, 0.965]:
			var plug := _hull(z, row, side, 0.03)
			tube(plug, plug + Vector3(side * 0.088, 0, 0), 0.064, TAR, 0.043, 5)
		pen = shell
	if side > 0:
		return
	for end: int in [-1, 1]:
		var tip := Vector3(-11, 6.17, 14 * end)
		rail(Vector3(-11, -0.36, 14 * end), tip, 0.68, TAR, WOOD)
		rail(tip, tip + Vector3(0, 2.35, end * 2.29), 0.46, OAK, WOOD)
		rail(tip + Vector3(0, 1.72, end * 1.66), tip + Vector3(0, 2.21, end * 2.14), 0.475, BONE, WOOD)


func _leech(u: float, v: float) -> Vector3:
	var raised := Vector3(-10.83, 23.0, -8.0)
	var low := Vector3(-10.83, 6.4, 10.76)
	var tip := Vector3(-10.67, 6.02, -9.8)
	var q := raised.lerp(low, u)
	var r := tip.lerp(low, u)
	var pos := q.lerp(r, v)
	pos.x += (sin(v * PI) * 2.1 + sin(v * PI * 7.0) * 0.1) * (1.0 - u)
	pos.z += 0.54 * sin(v * PI) * (1.0 - u)
	pos.y -= 0.23 * sin(u * PI * 8.0) * v
	return pos


func _lateen() -> void:
	var high := Vector3(-11, 21.5, 0.2)
	tube(Vector3(-11, 3.6, 1.4), high, 0.29, OAK, 0.16, 10, WOOD)
	var yard_a := _leech(0, 0) + Vector3(-0.14, 1.64, -1.86)
	var yard_b := _leech(1, 0) + Vector3(-0.14, -1.26, 1.41)
	tube(yard_a, yard_b, 0.137, OAK, 0.224, 8, WOOD)
	for end: int in [-1, 1]:
		cable(high - UP * 1.0, Vector3(-11, 7.74, 15.6 * end), 0.057, TAR, 0.44)
		for side: int in [-1, 1]:
			cable(high - UP * 2.8, _hull(4.2 * end, 1, side), 0.046, TAR, 0.12)
	cable(high - UP * 0.37, yard_a, 0.078, BONE)
	cable(high - UP * 0.24, yard_b, 0.054, BONE, 0.95)
	cable(yard_a, Vector3(-11, 7.54, -15.2), 0.059, TAR, 0.18)
	# Bleached canvas with seams, sun-faded repairs and missing reef points.
	motion = SAIL
	for i in 16:
		for j in 16:
			if j >= 15 and i in [0, 3, 4, 7] or j >= 14 and i == 4:
				continue
			var u := i / 16.0
			var v := j / 16.0
			var c := Color("f5e3b8").darkened(0.046 * sin(2.4 * i) + 0.12 * v)
			if i == 1 or i == 2 and j == 8:
				c = RED
			if j == 11 and i in [4, 8, 9] or j == 10 and i == 8:
				c = Color("9e794f")
			face(_leech(u, v), _leech(u, v + 0.0625), _leech(u + 0.0625, v + 0.0625), _leech(u + 0.0625, v),
				c, ENAMEL if i == 1 else CANVAS)
			if i % 2 == 0:
				pen = fine
				cable(_leech(u, v), _leech(u, v + 0.0625), 0.022, OAK)
				pen = shell
	for i in 10:
		var top := _leech(i / 10.0, 0)
		# Tie the loose cords to intact cloth, including the torn edge.
		var bottom := _leech(i / 10.0, 0.875 if i<5 else 1.0)
		cable(top, top + Vector3(-0.18, 0.27, 0.155), 0.051, BONE)
		cable(bottom, bottom - UP * (0.35 + 0.3 * cos(i)), 0.038, TAR)
	motion = STILL
	pennant(high, 1.93, TURQUOISE)


func _cabin() -> void:
	# Shaded stern with tambour shutters, rails and turquoise trim.
	for side: int in [-1, 1]:
		for i in 5:
			var p := Vector3(-11 + 1.78 * side, 4.14, 4.2 + 1.24 * i)
			rail(p, p + UP * 2.95, 0.18, TAR, WOOD)
			if i != 4:
				timber(p + Vector3(0, 0.89, 0.61), Vector3(0.12, 1.82, 1.22), TURQUOISE, WOOD)
				pen = fine
				for j in 5:
					timber(p + Vector3(0, 2.03 + 0.17 * j, 0.61), Vector3(0.095, 0.143, 1.18), BRASS, WOOD)
				pen = shell
		var corner := Vector3(-11, 7.22, 6.68)
		rail(Vector3(-11 + 2.12 * side, 6.93, 3.52), Vector3(-11 + 2.12 * side, 6.93, 9.84), 0.24, TURQUOISE, WOOD)
		timber(corner + Vector3(1.12 * side, -0.12, 0), Vector3(2.29, 0.13, 6.32), BONE, CANVAS,
			Basis(Vector3.BACK, side*-0.12))


func _jetty() -> void:
	for i in 22:
		var beam := Vector3(9.1 + 0.09 * sin(i), 1.98, -9.91 + i * 0.848)
		timber(beam, Vector3(4.3, 0.29, 0.837), OAK.darkened(0.11 * sin(i * 3.9)), WOOD)
	for side: int in [-1, 1]:
		for row in 5:
			rail(Vector3(9.1 + side * 1.97, 0.144 + row * 0.38, -10.25),
				Vector3(9.1 + side * 1.97, 0.144 + row * 0.38, 8.28), 0.36, TAR.lightened(0.044 * row), WOOD)
		for i in 6:
			var post := Vector3(9.1 + side * 2.1, -0.3, -10.11 + i * 3.64)
			tube(post, post + UP * 2.97, 0.22, OAK, 0.168, 8, WOOD)
			tube(post + UP * 2.44, post + UP * 2.65, 0.20, BONE)
		var drum := Vector3(9.1, 0, -1 + 11 * side)
		tube(drum - UP * 0.17, drum + UP * 3.64, 1.42, TURQUOISE, 1.42, 12)
		tube(drum + UP * 2.98, drum + UP * 3.31, 1.46, BONE, -1, 12)
		tube(drum + UP * 3.65, drum + UP * 3.89, 1.61, TAR, 1.53, 12)
		pen = fine
		for row in 7:
			tube(drum + UP * (1.33 + row * 0.12), drum + UP * (1.44 + row * 0.12), 1.51, BONE, -1, 12, CORD, false)
		pen = shell
	# Floats, net and hand-woven conical fish traps drying on the planks.
	for i in 2:
		var p := Vector3(10.53, 2, -7.76 + i * 12.35)
		tube(p, p + UP * 3.84, 0.12, OAK, -1, 7, WOOD)
	cable(Vector3(10.53, 5.69, -7.76), Vector3(10.53, 5.69, 4.59), 0.049, BONE, 1.06)
	pen = fine
	for i in 40:
		var t := i / 39.0
		var p := Vector3(10.53, 5.69 - 4.24 * t * (1.0 - t), -7.76 + 12.35 * t)
		var q := Vector3(10.38, 2.14, p.z)
		for side: int in [-1, 1]:
			cable(p, q + Vector3(0, 0, side * 1.34), 0.023, SLATE)
		if i % 3 == 0:
			tube(p - UP * 0.14, p + UP * 0.14, 0.13, COPPER if i % 2 else BONE, 0.105)
	for i in 5:
		var p := Vector3(8.1, 2.11, -7.84 + i * 3.3)
		for j in 14:
			var v := Vector3.RIGHT.rotated(UP, TAU * j / 14.0)
			cable(p + v * 1.0, p + UP * 1.59 + v * 0.29, 0.037, OAK)
			for y: float in [0.12, 0.45, 0.86, 1.12, 1.57]:
				var u := v * (1.0 - y * 0.447)
				cable(p + UP * y + u, p + UP * y + u.rotated(UP, TAU / 14.0), 0.032, BONE)
	pen = shell


func build() -> void:
	for side: int in [-1, 1]:
		_keel(side)
	_cabin()
	_lateen()
	_jetty()

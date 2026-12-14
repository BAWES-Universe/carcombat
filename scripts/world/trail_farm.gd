extends "res://scripts/world/trail_mesh.gd"
## Wafra produce stop. Follow the peaked silos and conveyor bridge, slip past
## the market awning for supplies, or double back behind the stacked hay rolls.

const SAGE := Color("60826a")
const ZINC := Color("afbdb8")
const PRODUCE := [Color("c03317"), Color("c68518"), Color("548036"), Color("6b3826")]


func _bale(center: Vector3, r: float) -> void:
	var straw := Color("ce9140")
	var a := center - Vector3(1.95, 0, 0)
	var b := center + Vector3(1.95, 0, 0)
	tube(a, b, r, straw, -1, 15, WOOD)
	for side: int in [-1, 1]:
		var offset := Vector3(side * 1.41, 0, 0)
		tube(center + offset, center + offset * 0.89, r + 0.026, SAGE, -1, 15, CORD, false)
		pen = fine
		for ring in 3:
			var o := center + Vector3(side * (1.96 + 0.003 * ring), 0, 0)
			tube(o, o + Vector3(side * 0.003, 0, 0), r * (0.81 - 0.26 * ring),
				Color("c58638") if ring % 2 == 0 else Color("d8a551"), -1, 15, WOOD)
		pen = shell


func _silos() -> void:
	cistern(Vector3(-11.8, 0, -6), 4.18, 9.2, Color("dbcaaa"), SAGE, 1.94)
	cistern(Vector3(-11.8, 0, 6), 4.18, 11.7, ZINC, RED, 2.06)
	for side: int in [-1, 1]:
		var a := Vector3(-11.8 + 0.88 * side, 12.1, -6)
		var b := Vector3(-11.8 + 0.88 * side, 14.86, 6)
		rail(a, b, 0.19, RUST)
		rail(a + UP, b + UP, 0.13, RUST)
		for i in 9:
			var p := a.lerp(b, i / 9.0)
			var q := a.lerp(b, (i + 1.0) / 9.0)
			rail(p, q + UP, 0.106, RUST)
			rail(p + UP, q, 0.106, RUST)
		for j in 2:
			var head := a if j == 0 else b
			rail(head + UP, head - UP * 2.06, 0.217, RUST)
			var rod := head + Vector3(side * 2.39, -2.44, 0)
			cable(head + UP, rod, 0.055, DARK)
	rail(Vector3(-11.8, 12.51, -6), Vector3(-11.8, 15.27, 6), 0.76, SAGE)
	var apex := Vector3(-11.8, 15.36, 6)
	tube(apex, apex + UP * 0.34, 0.28, DARK)
	tube(apex + UP * 0.34, apex + UP * 0.73, 0.23, RED, 0.17, 6, GLOW)


func _fruit_bin(p: Vector3, type: int) -> void:
	# Half-open crates with fresh painted corner reinforcements.
	timber(p + UP * 0.16, Vector3(1.59, 0.32, 1.97), RUST, WOOD)
	for side: int in [-1, 1]:
		for i in 2:
			var y := 0.28 + i * 0.21
			rail(p + Vector3(-0.85, y, 1.05 * side), p + Vector3(0.85, y, 1.05 * side), 0.17, OAK, WOOD)
			rail(p + Vector3(0.85 * side, y, -1.05), p + Vector3(0.85 * side, y, 1.05), 0.17, BRASS, WOOD)
		for end: int in [-1, 1]:
			var foot := p + Vector3(side * 0.77, 0, end * 0.96)
			rail(foot, foot + UP * 0.67, 0.15, BONE, WOOD)
	pen = fine
	for i in 4:
		for j in 5:
			var seed := p + Vector3(-0.53 + i * 0.35, 0.36 + 0.046 * cos(i + 3.8 * j) + 0.093 * i, -0.75 + j * 0.38)
			var tint: Color = PRODUCE[type].lightened(0.03 * sin(i * 2.4 + j))
			var mid := seed + UP * 0.21
			tube(seed, mid, 0.09, tint, 0.192, 6, PAINT, false)
			tube(mid, mid + UP * 0.157, 0.192, tint, 0.036, 6, PAINT, false)
			tube(mid + UP * 0.155, mid + UP * 0.206, 0.081, SAGE, 0.024, 4, PAINT, false)
	pen = shell


func _dates(p: Vector3, index: int) -> void:
	pen = fine
	for j in 4:
		var a := p + UP * (0.19 + j * 0.073)
		var r := 0.367 + j * 0.022
		tube(a, a + UP * 0.036, r, OAK if j % 2 else BONE, r + 0.012, 9, CORD, false)
	var colors := [Color("7d2915"), Color("db8826"), Color("ac4821")]
	# Short yellow khalal and ripened brown dates in alternating baskets.
	for j in 14:
		var seed := p + UP * (0.72 - 0.011 * j) + Vector3.RIGHT.rotated(UP, j * 2.4) * sqrt(j / 14.0) * 0.35
		var tint: Color = colors[index % 3].lightened(0.065 * sin(j * 1.8))
		var mid := seed + UP * 0.08
		tube(seed - UP * 0.056, mid, 0.039, tint, 0.092, 5, PAINT, false)
		tube(mid, seed + UP * 0.156, 0.092, tint, 0.006, 5, PAINT, false)
	if index % 3 == 1:
		var loop := Vector3(7.02, 4.51, p.z)
		for j in 5:
			var tip := loop + Vector3(0.15 * sin(j * 2.4), -0.88 - j * 0.068, 0.205 * cos(j * 2.4))
			cable(loop, tip, 0.018, BRASS)
			for k in 5:
				var fruit := loop.lerp(tip, 0.42 + k * 0.146)
				var tint: Color = colors[(j + k / 2) % 3]
				tube(fruit, fruit - UP * 0.109, 0.087, tint, 0.072, 6, PAINT, false)
				tube(fruit - UP * 0.109, fruit - UP * 0.176, 0.072, tint, 0.005, 6, PAINT, false)
	pen = shell


func _canvas(x: float, z: float) -> Vector3:
	return Vector3(x, 5.23 + (x - 10.6) * 0.16 + 0.095 * cos(z * 3.7), z)


func _market() -> void:
	# Curved scallops and stitched panels over a palm-wood slatted stand.
	for i in 48:
		var z := (i - 24) * 0.425
		var w := z + 0.425
		var a := _canvas(6.2, z)
		var b := _canvas(6.2, w)
		face(a, b, _canvas(15, w), _canvas(15, z), RED, CANDY)
		face(a, b, b - UP * 0.56, a - UP * 0.56, RED if (i / 2) % 2 == 1 else BONE, CANVAS)
		rail(Vector3(13.38, -0.2, z * 0.88), Vector3(13.38, 5.67, z * 0.88),
			0.31, OAK.lightened(0.1 * cos(i * 2.4)), WOOD)
	for i in 7:
		var z := (i - 3) * 3.0
		for x: float in [7.95, 13.38]:
			var end := _canvas(x, z)
			tube(Vector3(x, -0.21, z), end + UP * 0.25, 0.14, OAK, 0.108, 8, WOOD)
		rail(_canvas(6.2, z) - UP * 0.14, _canvas(15, z) - UP * 0.14, 0.177, OAK, WOOD)
		rail(Vector3(13.36, 4.13, z), Vector3(11.82, 5.29, z), 0.126, RUST, WOOD)
	for i in 8:
		var p := Vector3(10.7, -0.11 + i * 0.28, 0)
		timber(p, Vector3(5.6, 0.281, 17.97), SAGE.lightened(0.095 * sin(i)), WOOD)
	timber(Vector3(10.7, 2.04, 0), Vector3(5.86, 0.18, 18.31), OAK, WOOD)
	for i in 8:
		_fruit_bin(Vector3(8.85, 2.13, -7.83 + i * 2.24), i % 4)
		# Woven baskets hanging by their rope loops.
		var p := Vector3(8.54, 3.53 - 0.18 * cos(i * 3.51), -7.46 + i * 2.13)
		lathe(p, [0, 0.086, 0.11, 0.32, 0.51, 0.44, 0.59, 0.49], BRASS, 9, WOOD)
		tube(p + UP * 0.51, p + UP * 0.548, 0.486, PRODUCE[(i + 1) % 4])
		for side: int in [-1, 1]:
			cable(p + Vector3(0.41 * side, 0.58, 0), _canvas(p.x, p.z), 0.025, BONE)
		_dates(p, i)
		# Scratched timber rails on the sliding lower doors.
		var corner := Vector3(7.83, 0, -8.92 + i * 2.23)
		rail(corner, corner + UP * 2.03, 0.156, OAK, WOOD)
		if i % 2:
			rail(corner + UP * 0.19, corner + Vector3(0, 1.89, 2.24), 0.128, BRASS, WOOD)
		else:
			rail(corner + UP * 1.89, corner + Vector3(0, 0.19, 2.24), 0.128, BRASS, WOOD)
	for y: float in [0.19, 1.89]:
		rail(Vector3(7.81, y, -9.0), Vector3(7.81, y, 9.0), 0.133, OAK, WOOD)
	pennant(Vector3(13.27, 0, 9), 8.3, SAGE)


func build() -> void:
	_silos()
	_market()
	_bale(Vector3(9.2, 0.93, 11.91), 1.01)
	_bale(Vector3(9.2, 0.93, 14.06), 1.01)
	_bale(Vector3(9.2, 2.53, 12.96), 0.91)

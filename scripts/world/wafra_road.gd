extends "res://scripts/world/coastal_kit.gd"
## Lightweight roadside dressing. Keep furniture away from the live lanes.
## The close batches are independent from the long-range landmark silhouettes.

const BLUE := Color("1556a0")
const GREEN := Color("017848")
const BLACK := Color("0e1a1f")
const LAMP := Color("fffacb")
const CREAM_TONE := Color("bf9766")


func build(parent: Node3D, districts: Array) -> void:
	if DisplayServer.get_name() == "headless":
		return
	rng.seed = 543
	for i in districts.size():
		var p := Vector3(districts[i][1], 0, districts[i][2])
		for side: int in [-1, 1]:
			for j in range(-4, 5):
				if j == 0:
					continue
				var v := p + Vector3(12.1 * side, 0, j * 23)
				_lamp(v, Vector3.LEFT * side)
				if i in [0, 3, 4]:
					_lamp(p + Vector3(j * 23, 0, 12.1 * side), Vector3.FORWARD * side)
				if abs(j) > 1:
					_kerb(v, Vector3.BACK)
			if i in [0, 3, 4]:
				_flag(p + Vector3(side * 13, 0, 14), 14)
				_flag(p + Vector3(side * 13, 0, -14), 14)
		if i == 0:
			_market(p)
		if i in [0, 1, 4, 7]:
			_balconies(p + Vector3(22, 0, 32), 3 if i == 0 else 2)
			_balconies(p + Vector3(-30, 0, 23), 1)
		if i in [2, 3, 5, 6, 8]:
			_hedges(p)
		_flush(parent, 202)
	# Highway 306. The first junction is visible before its market sign.
	for end: int in [-1, 1]:
		for z in [125, 407, 604]:
			_gantry(parent, Vector3(0, 0, end * z))
		_flush(parent, 410)
		for z: int in [-480, 0, 480]:
			_poles(Vector3(480 * end, 0, z), end)
			_flush(parent, 390)
		_wadi(end)
		_flush(parent, 210)


func _flush(parent: Node3D, dist: int) -> void:
	var first := parent.get_child_count()
	finish(parent, false)
	for i in range(first, parent.get_child_count()):
		var node: MultiMeshInstance3D = parent.get_child(i)
		node.visibility_range_end = dist
		node.visibility_range_end_margin = 18


func _market(p: Vector3) -> void:
	# A pair of strings of buntings, with produce crates against the walls.
	for k in [23, 46]:
		var a := p + Vector3(-k, 9.5, -12.1)
		var b := p + Vector3(-k, 9.5, 12.1)
		for i in 16:
			var t := i / 16.0
			var here := a.lerp(b, t) + Vector3.DOWN * sin(t * PI) * 1.6
			var f := t + 1.0 / 16
			var there := a.lerp(b, f) + Vector3.DOWN * sin(f * PI) * 1.6
			strut(here, there, 0.07, BLACK)
			var tone: Color = [GREEN, WHITE, RUST, WHITE][i % 4]
			box(here + Vector3.DOWN * 0.42, Vector3(0.09, 0.85, 0.72), tone, Basis(Vector3.BACK, 0.24))
	for corner: Vector3 in [Vector3(-32, 0, -28), Vector3(-64, 0, -28), Vector3(32, 0, 45), Vector3(64, 0, 45)]:
		for j in range(-2, 3):
			for stack in rng.randi_range(1, 3):
				var v := p + corner + Vector3(j * 1.3, stack * 0.69 + 0.35, 1.9)
				box(v, Vector3(1.2, 0.58, 1.24), BRASS)
				box(v + Vector3.UP * 0.26, Vector3(1.22, 0.11, 1.26), RUST)
				var tint: Color = [RED, CITRUS, GREEN][(j + 2) % 3]
				for m in 3:
					box(v + Vector3((m - 1) * 0.35, 0.31, 0), Vector3(0.31, 0.26, 1.04), tint)


func _balconies(p: Vector3, floors: int) -> void:
	for i in floors:
		var level := 4.4 * i
		for s: int in [-1, 1]:
			var v := p + Vector3(8.6 * s, level + 0.91, 0)
			box(v + Vector3.DOWN * 0.65, Vector3(1.36, 0.29, 15.4), CREAM_TONE)
			box(v + Vector3(0.71 * s, 0.21, 0), Vector3(0.13, 0.12, 15.4), STEEL)
			for n in 19:
				box(v + Vector3(0.71 * s, -0.18, 0.84 * n - 7.56), Vector3(0.1, 0.91, 0.11), STEEL)
			for z in [-1, 1]:
				var unit := v + Vector3(0, 2.1, 2.6 * z)
				box(unit, Vector3(0.73, 1, 1.31), WHITE)
				box(unit + Vector3(0.38 * s, 0, 0), Vector3(0.06, 0.74, 1.06), STEEL)
	for j in range(-4, 5):
		box(p + Vector3(j * 1.63, 4.5 * floors + 0.25, -9.23), Vector3(1.12, 0.47, 0.19), RUST)




func _hedges(p: Vector3) -> void:
	for s: int in [-1, 1]:
		if absf((p + Vector3(s * 96, 0, -79)).length() - 792) <= 28:
			continue
		for i in 5:
			var v := p + Vector3(s * 96, 0, -87 + i * 4)
			box(v + Vector3.UP * 2.48, Vector3(1.69, 0.68, 3.65), GREEN)
			for j in 7:
				var a := v + Vector3(rng.randf_range(-0.91, 0.91), 2.91, rng.randf_range(-1.41, 1.41))
				box(a, Vector3(1, rng.randf_range(0.6, 1.4), 0.83), GREEN.lerp(BRASS, rng.randf_range(0.1, 0.6)), Basis(Vector3.UP, rng.randf()))


func _lamp(p: Vector3, inward: Vector3) -> void:
	var neck := p + Vector3.UP * 9.5
	var head := neck + inward * 3.6 + Vector3.UP * 1.27
	strut(p, neck, 0.24, STEEL)
	strut(p, p + Vector3.UP * 1.2, 0.48, BLACK)
	strut(neck, head, 0.2, STEEL)
	strut(head - inward * 0.5, head + inward * 1.74, 0.45, BLACK)
	strut(head + Vector3.DOWN * 0.19, head + inward * 1.56 + Vector3.DOWN * 0.19, 0.22, LAMP, true)


func _kerb(p: Vector3, along: Vector3) -> void:
	for j in 12:
		var v := p + along * (j * 1.8 - 9.9)
		box(v + Vector3.UP * 0.095, Vector3(0.53, 0.19, 1.81), CITRUS if j % 2 == 0 else BLACK)


func _flag(p: Vector3, h: float) -> void:
	var peak := p + Vector3.UP * h
	strut(p, peak + Vector3.UP * 0.41, 0.14, INK)
	for j in 14:
		var q := peak + Vector3(0.33 * j + 0.18, -0.25 * j / 14.0, 0.41 * sin(j * 0.56))
		for k in 3:
			var tint: Color = [GREEN, WHITE, Color("be202a")][k]
			box(q + Vector3.DOWN * (k + 0.5) * 0.78, Vector3(0.42, 0.8, 0.12), tint, Basis(Vector3.UP, -cos(0.56 * j) * 0.6))
		if j < 4:
			box(q + Vector3.DOWN * 1.17, Vector3(0.41, 2.34 - j * 0.48, 0.22), BLACK, Basis(Vector3.UP, -cos(0.56 * j) * 0.6))


func _gantry(parent: Node3D, p: Vector3) -> void:
	for s: int in [-1, 1]:
		strut(p + Vector3(s * 12, 0, 0), p + Vector3(s * 12, 12, 0), 0.54, STEEL)
		box(p + Vector3(0, 10.5 + s, 0), Vector3(24, 0.4, 0.5), INK)
		var v := p + Vector3(s * 4.7, 10.5, 0.51 * s)
		box(v, Vector3(11.26, 4.57, 0.4), WHITE)
		box(v + Vector3(0, 0, 0.16 * s), Vector3(11, 4.34, 0.24), BLUE)
		box(v + Vector3(-2.8 * s, 0, 0.25 * s), Vector3(4, 3.2, 0.15), CITRUS)
		lettering(parent, "306", v + Vector3(-2.8 * s, 0, 0.39 * s), 0 if s > 0 else PI, 2.0, BLACK)
		parent.get_child(-1).visibility_range_end = 250
		var tip := v + Vector3(s * 2.42, 1.45, 0.38 * s)
		strut(tip, tip + Vector3.DOWN * 3, 0.36, WHITE, true)
		for j in [-1, 1]:
			strut(tip, tip + Vector3(j * 1.23, -1.23, 0), 0.36, WHITE, true)


func _poles(p: Vector3, side: int) -> void:
	for i in range(-4, 5):
		var x := p.x + 16 * side
		var z := p.z + 54 * i
		if absf(Vector2(x, z).length() - 792) < 12:
			continue
		var head := Vector3(x, 16, z)
		strut(head + Vector3.DOWN * 16, head, 0.24, BRASS)
		for j: int in [0, 1]:
			var arm := head + Vector3.DOWN * j * 1.55
			strut(arm + Vector3.LEFT * 2.2, arm + Vector3.RIGHT * 2.2, 0.27, INK)
			if i == 4 or absf(Vector2(x, z + 54).length() - 792) < 12:
				continue
			var anchor := arm + Vector3.RIGHT * (j * 3.7 - 1.85)
			var mid := anchor + Vector3(0, -1.67, 27)
			strut(anchor, mid, 0.09, BLACK)
			strut(mid, anchor + Vector3.BACK * 54, 0.09, BLACK)


func _wadi(side: int) -> void:
	for z in [-480, 0, 480]:
		for x in [-19, 19]:
			var base := Vector3(side * 224 + x, -9, z)
			for i in range(5):
				var v := base + Vector3.UP * (i * 1.38 + 0.8)
				box(v, Vector3(2.15, 0.67, 16.1), BLACK if i % 2 == 0 else CITRUS)
		for sign_z in [-1, 1]:
			for j in 6:
				var c := Vector3(224 * side, -1.22, z + 9.83 * sign_z)
				box(c + Vector3(-12.5 + j * 5, 0, 0), Vector3(2, 0.34, 0.24), LAMP, Basis.IDENTITY, true)

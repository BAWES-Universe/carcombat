extends "res://scripts/world/corniche_district.gd"

## Pearl Passage. Two through bays cross a covered trading street. Four
## entrances on the long walls plus two end gates stay clear of shop dressing.
const WOOD := Color("5f3629")
const LIME := Color("f7eace")
const TEAL := Color("049394")


func _souk(parent: Node3D) -> void:
	var rug := ShaderMaterial.new()
	rug.shader = preload("res://scripts/shaders/retro_weave.gdshader")
	_mesh.rug = _mesh.box
	_mats.rug = rug
	for side in [-1, 1]:
		_wind_tower(Vector3(side * 31, 11, -79.5), Basis.IDENTITY)
		for x in [-1, 1]:
			var lo := Vector3(side * 26 + 5.76 * x, 0.1, -44)
			var hi := Vector3(lo.x, 4.93, -66)
			strut(lo, hi, 0.16, Color("ffb43a"), true)
		var gate := Vector3(34 * side, 0, -74)
		var facing := Basis(Vector3.UP, side * PI / 2)
		_portal(gate, facing, 10.3)
		# Carved double shutters in each blind end bay. Low brass studs,
		# coloured glass and a shaded lintel catch the side light.
		for wing in [-1, 1]:
			var bay := gate + Vector3(0, 0, wing * 6.58)
			box(bay + facing.z * 0.05 + Vector3.UP * 2.21, Vector3(2.75, 4.36, 0.19), WOOD, facing)
			for leaf: int in [-1, 1]:
				var panel := bay + facing.x * (0.63 * leaf) + facing.z * 0.17
				box(panel + Vector3.UP * 1.68, Vector3(1.19, 3.35, 0.12), TEAL.darkened(0.55), facing)
				for row in 3:
					box(
						panel + Vector3.UP * (0.59 + row * 1.06) + facing.z * 0.05,
						Vector3(0.88, 0.83, 0.1),
						MARINE,
						facing
					)
				for j in 6:
					var stud := panel + facing.z * 0.13 + facing.x * leaf * 0.46
					box(stud + Vector3.UP * (0.37 + j * 0.5), Vector3.ONE * 0.068, BRASS, facing, true)
			for j in range(-2, 3):
				var inset := bay + facing.z * 0.18 + facing.x * j * 0.48 + Vector3.UP * 3.85
				box(inset, Vector3(0.29, 0.29, 0.09), LIGHT, facing * Basis(Vector3.BACK, PI / 4), true)
			box(bay + Vector3.UP * 4.33, Vector3(2.88, 0.18, 0.73), BRASS, facing)
			_lantern(bay + facing.z * 0.52 + Vector3.UP * 3.61)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color("ffc48a")
		lamp.light_energy = 3.7
		lamp.omni_range = 11
		lamp.position = gate + facing.z * 3.4 + Vector3.UP * 4.4
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 35
		lamp.distance_fade_length = 12
		parent.add_child(lamp)
		lettering(parent, "PEARL   PASSAGE", gate + Vector3(side * 0.26, 4.54, 0), side * PI / 2, 0.61, WHITE)
		for face in [-1, 1]:
			_portal(Vector3(12 * side, 0, -74 + face * 8), Basis(Vector3.UP, 0 if face == 1 else PI), 12.0)
	# Traditional closed shopfronts on the south and the sea-facing side of the arcade.
	for i in 3:
		var x := (i - 1) * 3.88
		_stall(Vector3(x, 0, -65.97), Basis.IDENTITY, [MARINE, PLUM, RUST][i], true)
		lettering(parent, ["COFFEE", "965", "DATES"][i], Vector3(x, 4.22, -65.74), 0, 0.52, WHITE)
	for i in 17:
		var x := (i - 8) * 3.96
		if absf(x) > 5.0 and absf(x) < 18.0:
			continue
		var rot := Basis(Vector3.UP, PI)
		var front := Vector3(x, 0, -79.12)
		var dye: Color = [PLUM, MARINE, RUST, BRASS][i % 4]
		_stall(front, Basis.IDENTITY, dye, false)
		_stall(Vector3(x, 0, -82.05), rot, dye, false)
		_stall(Vector3(x, 0, -68.88), rot, [RUST, MARINE, PLUM][i % 3], false)
		_goods(front, Basis.IDENTITY, dye, i)
		_goods(Vector3(x, 0, -68.88), rot, TEAL, i + 1)
	# Overhead beams, turnbuckles, warm hanging lanterns and a two-colour inlaid floor.
	for i in range(-8, 9):
		var x := 4.04 * i
		box(Vector3(x, 4.20, -74), Vector3(0.28, 0.22, 10.42), WOOD)
		for side in [-1, 1]:
			_lantern(Vector3(x, 3.85, -74 + side * 3.10))
			box(Vector3(x, 0.025, -74 + side * 3.38), Vector3(3.75, 0.02, 0.26), TEAL if i % 2 else SAND)
			box(Vector3(x, 0.035, -74 + side * 3.38), Vector3(0.36, 0.03, 0.36), BRASS, Basis(Vector3.UP, PI / 4))
	for x in [-24, -8, 8, 24]:
		var light := OmniLight3D.new()
		light.light_energy = 4.3
		light.light_color = Color("ffbe75")
		light.omni_range = 11
		light.position = Vector3(x, 3.3, -74)
		light.distance_fade_enabled = true
		light.distance_fade_begin = 29.0
		light.distance_fade_length = 18.0
		parent.add_child(light)


func _goods(p: Vector3, rot: Basis, dye: Color, n: int) -> void:
	if n % 2:
		# Striped wool and folded rugs hang vertically over a timber rail.
		for j in [-1, 0, 1]:
			var top := p + rot * Vector3(j * 0.98, 1.72 + 0.16 * j, 0.29)
			instance(&"rug", top, rot.scaled_local(Vector3(0.92, 2.34, 0.08)), dye if j else RUST)
			for k in 8:
				box(top + rot * Vector3(k * 0.115 - 0.41, -1.26, 0), Vector3(0.032, 0.18, 0.03), LIME)
		return
	box(p + rot * Vector3(0, 0.42, 0.54), Vector3(3.45, 0.84, 0.81), WOOD)
	box(p + rot * Vector3(0, 0.89, 0.54), Vector3(3.53, 0.1, 0.85), BRASS)
	for j in 5:
		var base := p + rot * Vector3((j - 2) * 0.65, 0.93, 0.58)
		pipe(base, base + Vector3.UP * 0.22, 0.30, SAND)
		var color: Color = [Color("b62611"), CITRUS, Color("d18945"), Color("83903b"), PLUM][(n + j) % 5]
		for k in 4:
			var bottom := base + Vector3.UP * (0.22 + 0.07 * k)
			pipe(bottom, bottom + Vector3.UP * 0.08, 0.27 - k * 0.06, color)


func _lantern(p: Vector3) -> void:
	pipe(p, p + Vector3.UP * 0.4, 0.045, WOOD)
	box(p, Vector3(0.24, 0.41, 0.24), LIGHT, Basis(Vector3.UP, PI / 4), true)
	for side in [-1, 1]:
		box(p + Vector3.UP * side * 0.22, Vector3(0.37, 0.06, 0.37), BRASS)


func _portal(p: Vector3, rot: Basis, width: float) -> void:
	box(p + rot * Vector3(0, 4.54, 0.08), Vector3(width, 0.84, 0.28), MARINE, rot)
	box(p + rot * Vector3(0, 4.16, 0.25), Vector3(width, 0.11, 0.12), LIGHT, rot, true)
	for side in [-1, 1]:
		var edge: Vector3 = p + rot.x * (width * 0.5) * side
		box(edge + Vector3.UP * 2.0, Vector3(0.34, 4.0, 0.41), LIME, rot)
		for j in 4:
			box(edge + rot * Vector3(-side * j * 0.27, 3.07 + 0.28 * j, 0), Vector3(0.39, 0.68, 0.42), SAND, rot)
		box(edge + rot * Vector3(-side * 0.14, 1.39, 0.26), Vector3(0.085, 2.68, 0.09), LIGHT, rot, true)

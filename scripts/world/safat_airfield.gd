extends "res://scripts/world/corniche_district.gd"
## A fictional landing strip between Kuwait City's edge and the desert.
## All markings use world metres. District batches share the same material.
# Hand-drawn Kufic sign. الصفاة
const SAFAT := [
	[35, 6, 35, 0],
	[32, 6, 32, 0, 11, 0, 11, 6],
	[28, 0, 28, 2, 27, 3, 25, 3, 21, 0, 21, 2],
	[18, 0, 18, 3, 15, 3, 15, 0],
	[16.5, 5],
	[7, 3, 7, 0, 2, 0, 2, 2, 4, 3, 7, 3],
	[3.2, 5],
	[5.8, 5]
]
const OBSERVER := Vector3(98, 0, -59)
const ICE := Color("3adbfb")
const COBALT := Color("0f445d")
const AMBER := Color("ef7630")
const OBSTACLES := [
	[OBSERVER, 8],
	[Vector3(-100, 0, -59), 10],
	[Vector3(-83, 0, 48), 11],
	[Vector3(-83, 0, 76), 11],
	[Vector3(84, 0, 33), 4],
	[Vector3(84, 0, 69), 7],
	[Vector3(108, 0, 43), 8],
	[Vector3(29, 0, 7), 5],
	[Vector3(-29, 0, 7), 5]
]
var _road: Material
var _lean := false


func build(parent: Node3D, map_seed: int) -> void:
	rng.seed = map_seed
	_lean = PostFX.quality() == "performance"
	var road := ShaderMaterial.new()
	road.shader = preload("res://scripts/shaders/safat_runway.gdshader")
	road.set_shader_parameter("concrete", COARSE)
	road.set_shader_parameter("grit", GRAIN)
	_road = road
	var ground := ArenaKit.box_body(parent, "Ground", Vector3(0, -2, 0), Vector3(3200, 4, 3200), _road)
	ground.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_terminal(parent)
	_depot(parent)
	preload("res://scripts/world/safat_freighter.gd").new().build(parent)
	_tower(parent)
	_strip(parent)
	_apron(parent)
	_horizon(parent)


func _block(parent: Node3D, pos: Vector3, size: Vector3, tint: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	box(pos, size, tint)


func _ramp(parent: Node3D, x: float, toe: float, lip: float, h: float, width: float, launch := false) -> void:
	var body := StaticBody3D.new()
	body.name = "BoardingRamp"
	body.position = Vector3(x, -0.065, (toe + lip) * 0.5)
	body.rotation.y = PI if toe < lip else 0.0
	var mesh := MeshInstance3D.new()
	mesh.mesh = ArenaMesh.wedge(width, absf(toe - lip), h + 0.08)
	mesh.material_override = _road
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	col.shape = mesh.mesh.create_convex_shape()
	body.add_child(col)
	parent.add_child(body)
	var a := Vector3(x, 0, toe)
	var b := Vector3(x, h, lip)
	var color := CITRUS if launch else ICE
	for side: int in [-1, 1]:
		var edge := Vector3.RIGHT * (width * 0.5 - 0.18) * side
		strut(a + edge, b + edge, 0.27, color, true)
		strut(a + edge + Vector3.DOWN * 0.38, b + edge + Vector3.DOWN * 0.38, 0.6, COBALT)
		for f in [0.26, 0.47, 0.68]:
			var p := a.lerp(b, f) + Vector3.UP * 0.06
			strut(p, p + Vector3.RIGHT * 4 * side + (a - b).normalized() * 2.8, 0.39, WHITE, true)
		if launch:
			# Follow the gold power-pad colour up to the wing. Recessed
			# threshold lamps converge at the lip. All in the apron batches.
			for i in 5:
				var lead := a + Vector3.FORWARD * (4 + 5 * i) + edge * (1.0 + i * 0.12)
				box(lead, Vector3(0.36, 0.26, 1.7), INK)
				box(lead + Vector3.UP * 0.15, Vector3(0.28, 0.11, 1.5), CITRUS, Basis.IDENTITY, true)
			for f in [0.83, 0.90, 0.96]:
				var tip := a.lerp(b, f) + Vector3.UP * 0.05
				strut(tip, tip + edge * 0.6 + (a - b).normalized() * 1.65, 0.35, CITRUS, true)
			var post := b + edge
			box(post, Vector3(0.38, 2.7, 0.4), INK)
			box(post + Vector3.UP, Vector3(0.41, 0.63, 0.44), CITRUS, Basis.IDENTITY, true)


func _terminal(parent: Node3D) -> void:
	ArenaKit.box_body(parent, "Departures", Vector3(0, 9.5, -59), Vector3(152, 1, 38), _road)
	for s: int in [-1, 1]:
		_ramp(parent, s * 66, 10, -40, 10, 18)
		_ramp(parent, s * 66, -128, -78, 10, 18)
		_block(parent, Vector3(s * 24, 4.5, -59), Vector3(14, 9, 38), COBALT)
		_block(parent, Vector3(s * 61.5, 4.5, -59), Vector3(29, 9, 38), STEEL)
		for z in [-40, -78]:
			var outer := 1 if z == -40 else -1
			for x in [17, 31, 47, 76]:
				var p := Vector3(s * x, 4.5, z)
				box(p, Vector3(0.77, 9, 1), WHITE)
				for i in 6:
					box(p + Vector3.UP * (i * 0.57 - 4), Vector3(0.82, 0.29, 1.05), AMBER if i % 2 else INK)
			for y in [3.8, 6.7]:
				for x in [19, 22, 25, 28, 49, 52, 55, 58, 61, 64, 67, 70, 73]:
					var q := Vector3(s * x, y, z)
					box(q, Vector3(2.86, 2.7, 0.34), COBALT.lightened(rng.randf() * 0.32))
					box(q + Vector3.UP * 1.23, Vector3(2.91, 0.07, 0.4), WHITE)
			var sign := Vector3(s * 24, 5.2, z + outer * 0.45)
			box(sign, Vector3(12.2, 3.1, 0.55), INK)
			preload("res://scripts/world/kuwait_signs.gd").paint(
				self, SAFAT, sign + Vector3.BACK * outer * 0.41, 0 if outer > 0 else PI, Vector2(10.5, 2.6), WHITE
			)
			if s == 1:
				box(Vector3(0, 8.2, z), Vector3(33, 2, 0.85), INK)
				lettering(
					parent,
					"SAFAT   /   ARRIVALS",
					Vector3(0, 8.2, z + outer * 0.46),
					0 if outer > 0 else PI,
					1.74,
					WHITE
				)
			box(Vector3(s * 38, 9.62, z), Vector3(76, 0.74, 0.56), BRASS)
			box(Vector3(s * 38, 9.82, z), Vector3(76, 0.11, 0.62), CITRUS, Basis.IDENTITY, true)
		for x in [13, 34, 44]:
			for j in 6:
				var p := Vector3(x * s, 8.96, -74 + j * 6)
				box(p, Vector3(0.38, 0.5, 4), INK)
				box(p + Vector3.DOWN * 0.25, Vector3(0.24, 0.12, 3.88), ICE, Basis.IDENTITY, true)
		for x in [17, 31, 47]:
			for z in range(-76, -41, 3):
				var p := Vector3(x * s, 4.4, z)
				box(p, Vector3(0.43, 8.8, 0.28), WHITE)
				box(p + Vector3.UP * 1.95, Vector3(0.47, 2.83, 0.31), ICE, Basis.IDENTITY, true)
	for i in 3:
		_arch(parent, (i - 1) * 50)
	finish(parent)


func _depot(parent: Node3D) -> void:
	ArenaKit.box_body(parent, "Maintenance", Vector3(-83, 6.6, 62), Vector3(32, 0.8, 42), _road)
	for s: int in [-1, 1]:
		_block(parent, Vector3(-83, 3.1, 62 + s * 14.5), Vector3(32, 6.2, 13), RUST)
		_ramp(parent, -83, 62 + s * 54, 62 + s * 21, 7, 16)
		for j in 12:
			var q := Vector3(-98 + j * 2.7, 2.94, 62 + s * 8)
			box(q, Vector3(0.26, 6.1, 0.52), STEEL)
			box(q + Vector3.UP * 1.93, Vector3(0.31, 0.71, 0.56), LIGHT, Basis.IDENTITY, true)
		var entrance := Vector3(-83 + s * 16, 5.62, 62)
		box(entrance, Vector3(1.15, 1.7, 16), INK)
		lettering(parent, "MRO  /  02", entrance + Vector3.RIGHT * s * 0.59, s * PI / 2, 1.72, CITRUS)
		for d in [-1, 1]:
			var door := Vector3(-83 + s * 16, 2.54, 62 + d * 14.5)
			box(door, Vector3(0.43, 5.03, 9.13), STEEL)
			for j in 12:
				box(door + Vector3.UP * (j * 0.42 - 2.3), Vector3(0.47, 0.12, 9), INK)
			box(door + Vector3.UP * 1.24, Vector3(0.55, 0.65, 9), COBALT)
			for a in [-1, 1]:
				box(door + Vector3.BACK * 4.8 * a, Vector3(0.6, 5.13, 0.37), WHITE)
			box(door + Vector3.UP * 2.89, Vector3(0.83, 0.23, 9.8), WHITE, Basis.IDENTITY, true)
			box(Vector3(-83 + 12 * s, 3.1, 62 + 21 * d), Vector3(7.28, 3, 0.24), INK)
			for j in 4:
				box(Vector3(-85.6 + j * 1.74 + 12 * s, 3.1, 62 + 21 * d), Vector3(1.52, 2.6, 0.35), MARINE)
		box(Vector3(-83 + 15.9 * s, 6.98, 62), Vector3(0.33, 0.2, 42), CITRUS, Basis.IDENTITY, true)
	finish(parent)


func shutter(parent: Node3D, side: int) -> Destructible:
	var gate := Destructible.new()
	gate.name = "EastBaggage" if side > 0 else "WestBaggage"
	gate.weapon_name = "Baggage Gate"
	gate.position = Vector3(side * 39, 0, -40.5)
	gate.catch_radius = 7.0
	gate.blast_radius = 13.0
	gate.max_hp = 2.0
	gate.respawn_s = 0.0
	gate.intact = Node3D.new()
	gate.add_child(gate.intact)
	_block(gate.intact, Vector3(0, 4.5, 0), Vector3(16, 9, 0.8), RED)
	for i in 9:
		box(Vector3(0, i + 0.2, 0), Vector3(16, 0.08, 0.86), INK)
	for s: int in [-1, 1]:
		for i in 12:
			box(Vector3(i * 1.3 - 7.2, 1.3, s * 0.44), Vector3(0.66, 1.93, 0.1), CITRUS, Basis(Vector3.BACK, -0.39))
		lettering(gate.intact, "BAGGAGE", Vector3(0, 5.3, 0.56 * s), 0 if s > 0 else PI, 2.3, WHITE)
	finish(gate.intact)
	gate.wreck = Node3D.new()
	for s: int in [-1, 1]:
		box(Vector3(7.92 * s, 4.5, 0), Vector3(0.21, 9, 1.5), ICE, Basis.IDENTITY, true)
	finish(gate.wreck)
	parent.add_child(gate)
	return gate


# Three daylight bays. The ribs spring in pairs off tapered columns. Open
# coffers break the sunlight into stripes as you race along the upper deck.
func _arch(parent: Node3D, x: float) -> void:
	for z: int in [-77, -59, -41]:
		for side: int in [-1, 1]:
			var base := Vector3(x + side * 25, 10, z)
			if x < 50 and side > 0:
				continue
			ArenaKit.cyl_body(parent, "CanopyPier", base, 0.7, 6, ArenaKit.mat(WHITE), 10)
			for s: int in [-1, 1]:
				strut(base, base + Vector3(s * 3.0, 8.4, 0), 0.91, WHITE)
				strut(base + Vector3.UP * 1.4, base + Vector3(s * 1.5, 6.9, 0), 0.72, WHITE)
			box(base + Vector3.UP * 1.1, Vector3(1.42, 0.3, 1.42), CITRUS, Basis.IDENTITY, true)
	var vault := StaticBody3D.new()
	vault.name = "Canopy"
	parent.add_child(vault)
	for i in 20:
		var a := float(i) / 20
		var b := float(i + 1) / 20
		var left := Vector3(x - 25 + a * 50, 16 + sin(PI * a) * 12, -59)
		var right := Vector3(x - 25 + b * 50, 16 + sin(PI * b) * 12, -59)
		var roll := Basis(Vector3.BACK, atan2(right.y - left.y, right.x - left.x))
		var middle := (left + right) * 0.5
		var depth := 43.0 + 8.0 * sin((a + b) * PI * 0.5)
		var roof := CollisionShape3D.new()
		var shell := BoxShape3D.new()
		shell.size = Vector3(left.distance_to(right), 0.62, depth)
		roof.shape = shell
		roof.transform = Transform3D(roll, middle)
		vault.add_child(roof)
		for z in [-1, 1]:
			var edge: Vector3 = middle + Vector3.BACK * z * depth * 0.5
			var width := left.distance_to(right) + 0.15
			box(edge, Vector3(width + 0.3, 1.1, 0.61), WHITE, roll)
			box(edge + Vector3.UP * 0.28, Vector3(width + 0.23, 0.13, 0.72), CITRUS, roll, true)
			var len_z := depth * 0.5 - (6.0 if i % 3 == 1 else 0.0)
			box(edge - Vector3.BACK * z * len_z * 0.5, Vector3(width, 0.45, len_z), BRASS if i % 3 else WHITE, roll)
			box(edge - Vector3.BACK * z * 8.8, Vector3(width * 0.84, 0.6, 12), Color("244755"), roll)
			strut(left + Vector3.BACK * 18 * z, right + Vector3.BACK * 18 * z, 0.89, WHITE)
		strut(left, right, 0.86, WHITE)
		box(left + Vector3.DOWN * 0.21, Vector3(0.35, 0.65, depth), WHITE, roll)
		if not _lean:
			for end in [-1, 1]:
				strut(left + Vector3.DOWN * 0.35, right + Vector3(0, -0.35, end * 18), 0.18, WHITE)


func _tower(parent: Node3D) -> void:
	var p := OBSERVER
	ArenaKit.cyl_body(parent, "Control", p, 5.1, 46, ArenaKit.mat(WHITE), 16)
	for ring in [
		[0, 9, 7, 4, COBALT],
		[4, 7, 5.1, 3, BRASS],
		[31, 5, 8, 8, WHITE],
		[38, 7, 11, 3, BRASS],
		[41, 10, 12, 6, COBALT],
		[47, 13, 12, 1, WHITE],
		[48, 9, 7, 2, STEEL]
	]:
		ArenaKit.mesh_cyl(parent, p + Vector3.UP * ring[0], ring[2], ring[1], ring[3], ArenaKit.mat(ring[4]), 24)
	for i in 24:
		var v := ArenaKit.at(15 * i, 1.0)
		strut(p + v * 10.0 + Vector3.UP * 41, p + v * 12 + Vector3.UP * 47, 0.26, WHITE)
		strut(p + v * 5.2 + Vector3.UP * 4, p + v * 5.2 + Vector3.UP * 33, 0.43, BRASS if i % 2 else WHITE)
		box(
			p + v * 11 + Vector3.UP * 40.5,
			Vector3(0.37, 0.42, 2.84),
			AMBER,
			Basis(Vector3.UP, -deg_to_rad(15 * i)),
			true
		)
	pipe(p + Vector3.UP * 50, p + Vector3.UP * 61, 0.47, WHITE)
	box(p + Vector3.UP * 61, Vector3.ONE * 0.9, RED, Basis.IDENTITY, true)
	var radar := Node3D.new()
	radar.name = "Radar"
	radar.position = p + Vector3.UP * 54
	parent.add_child(radar)
	finish(parent)
	box(Vector3.ZERO, Vector3(16, 0.8, 1.5), RUST)
	for i in 17:
		strut(Vector3(i - 8, 0, 0), Vector3(i - 8, 3.5, -0.9), 0.24, WHITE if i % 2 else AMBER)
	box(Vector3(0, 3.5, -0.9), Vector3(16, 0.33, 0.4), WHITE)
	finish(radar, false)
	if parent.is_inside_tree():
		var motion := radar.create_tween().set_loops()
		motion.tween_property(radar, "rotation:y", TAU, 7.0).from(0.0)


func _strip(parent: Node3D) -> void:
	for s: int in [-1, 1]:
		for z in range(-174, 175, 6):
			var p := Vector3(15.3 * s, 0.06, z)
			box(p, Vector3(0.53, 0.16, 0.61), INK)
			box(p + Vector3.UP * 0.12, Vector3(0.43, 0.13, 0.52), ICE if abs(z) < 144 else RED, Basis.IDENTITY, true)
		for x in range(-13, 14, 2):
			box(Vector3(x, 0.13, s * 161), Vector3(1, 0.2, 0.43), MARINE, Basis.IDENTITY, true)
	finish(parent, false)


func _apron(parent: Node3D) -> void:
	# Jump to the outer wing, then bank off it into the southern taxiway.
	_ramp(parent, 108, 9, 55, 10.2, 10, true)
	# Short rolling-stock cover on either side of the final circle. Keep the
	# entire centreline available to cars headed straight for arrivals.
	for s: int in [-1, 1]:
		var p := Vector3(s * 29, 0, 7)
		_block(parent, p + Vector3.UP * 1.23, Vector3(4.9, 1.75, 10), BRASS)
		_block(parent, p + Vector3(0, 2.72, -1.93), Vector3(4.21, 1.31, 5.7), INK)
		_block(parent, p + Vector3(0, 2.66, 3.31), Vector3(4.63, 2.72, 3.15), COBALT)
		box(p + Vector3(0, 4.1, 3.31), Vector3(5, 0.32, 3.49), WHITE)
		box(p + Vector3(0, 4.5, 3.31), Vector3(1.42, 0.49, 0.65), AMBER, Basis.IDENTITY, true)
		for d in [-1, 1]:
			for z in [-3.52, -1.63, 3.39]:
				var wheel := p + Vector3(2.44 * d, 0.87, z)
				pipe(wheel - Vector3.RIGHT * d * 0.57, wheel + Vector3.RIGHT * d * 0.35, 0.87, INK)
				pipe(wheel, wheel + Vector3.RIGHT * d * 0.38, 0.51, WHITE)
			for z in [1.66, 4.92]:
				box(p + Vector3(2.18 * d, 2.99, z), Vector3(0.27, 2.11, 0.27), WHITE)
			box(p + Vector3(1.55 * d, 1.54, 5), Vector3(0.99, 0.38, 0.2), LIGHT, Basis.IDENTITY, true)
			for j in 3:
				box(p + Vector3(1.07 * d, 2.84, j * 2 - 3.85), Vector3(2, 1.41, 1.84), [MARINE, INK, RUST][j])
		finish(parent)
	var hangar := Vector3(-100, 0, -59)
	ArenaKit.cyl_body(parent, "WaterTank", hangar, 9, 13, ArenaKit.mat(WHITE), 30)
	for y in [1.0, 2.1, 10.4, 11.5, 12.6]:
		pipe(hangar + Vector3.UP * y, hangar + Vector3.UP * (y + 0.47), 9.23, AMBER if y > 10 else INK)
	_flag(parent, hangar + Vector3.UP * 13, 22)
	finish(parent)


func _flag(parent: Node3D, p: Vector3, h: float) -> void:
	pipe(p, p + Vector3.UP * h, 0.17, STEEL)
	var cloth := QuadMesh.new()
	cloth.size = Vector2(12.0, 6.0)
	cloth.subdivide_width = 24
	cloth.subdivide_depth = 8
	var shader := ShaderMaterial.new()
	shader.shader = preload("res://scripts/shaders/mutla_flag.gdshader")
	cloth.material = shader
	var banner := MeshInstance3D.new()
	banner.mesh = cloth
	banner.position = p + Vector3(6, h - 3, 0)
	banner.extra_cull_margin = 1.4
	parent.add_child(banner)


func _horizon(parent: Node3D) -> void:
	_mesh.windows = _mesh.box
	_mats.windows = ShaderMaterial.new()
	_mats.windows.shader = preload("res://scripts/shaders/corniche_glass.gdshader")
	_mesh.leaves = _leaves()
	_mats.leaves = ShaderMaterial.new()
	_mats.leaves.shader = FABRIC
	# Kuwait City to the north. Look back over the freighter toward desert
	# and low industrial sheds. District batches stay out of shadow passes.
	for i in 24:
		var p := Vector3(-470 + i * 39, 0, rng.randf_range(-416, -305))
		var h := rng.randf_range(31, 96) + (52 if i % 7 == 3 else 0)
		if absf(p.x) < 176:
			h *= 0.5
		_highrise(p, Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)), rng.randf_range(19, 28), h, i)
		if i % 8 == 7:
			finish(parent, false)
	for i in 36:
		var yaw := Basis(Vector3.UP, deg_to_rad(10 * i))
		var p := yaw.z * rng.randf_range(252, 295)
		var height := rng.randf_range(8, 19)
		if i % 4 == 0 or i % 9 == 1:
			for j in 3:
				var tank := p + yaw.x * (j - 1) * 13
				var top := tank + Vector3.UP * (height + 3 * j)
				pipe(tank, top, 6, WHITE)
				pipe(top, top + Vector3.UP, 6.2, AMBER)
				pipe(top + Vector3.UP, top + Vector3.UP * 1.6, 4.7, INK)
				pipe(tank - yaw.z * 6.1, top - yaw.z * 6.1, 0.41, STEEL)
			continue
		box(p + Vector3.UP * height * 0.5, Vector3(40, height, 35), WHITE if i % 3 else RUST, yaw)
		box(p + Vector3.UP * height, Vector3(41, 0.71, 36), STEEL, yaw)
		box(p - yaw.z * 17.53 + Vector3.UP * height * 0.4, Vector3(32, height * 0.8, 1), STEEL, yaw)
		box(p - yaw.z * 18 + Vector3.UP * height * 0.71, Vector3(39, height * 0.12, 0.6), COBALT, yaw)
		for j in 7:
			box(
				p - yaw.z * 18.4 + yaw.x * (j - 3) * 4.5 + Vector3.UP * height * 0.84,
				Vector3(3.1, 0.16, 0.21),
				LIGHT,
				yaw,
				true
			)
		if i % 2 == 0:
			_palm(yaw.z * 209, rng.randf_range(11, 15))
			if not _lean:
				_palm(yaw.z * 213 + yaw.x * 11, rng.randf_range(8, 11))
		elif i % 3 == 0:
			pipe(yaw.z * 208, yaw.z * 208 + Vector3.UP * 29, 0.41, INK)
			box(yaw.z * 208 + Vector3.UP * 29, Vector3(8, 2.4, 1.7), STEEL, yaw)
			for j in 6:
				box(yaw.z * 207 + yaw.x * (j - 2.5) * 1.24 + Vector3.UP * 29, Vector3(0.94, 1.97, 1), WHITE, yaw, true)
		if i % 6 == 5:
			finish(parent, false)
	finish(parent, false)

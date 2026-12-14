extends "res://scripts/world/coastal_kit.gd"
## The farm belt. Coordinates are metres relative to the crossroads.
const LAND := preload("res://scripts/world/wafra_land.gd")
const BLUE := Color("2379ad")
const CREAM := Color("f2c282")
const LIME := Color("93b050")
var _body: StaticBody3D
var _road: Material
var _spray: ArrayMesh


func build(parent: Node3D, districts: Array, starts: Array) -> void:
	rng.seed = 306
	_road = LAND.surface()
	for i in districts.size():
		var d: Array = districts[i]
		var p := Vector3(d[1], 0, d[2])
		if i > 4:
			_fuel(parent, p + Vector3(44, 0, 24), i)
		_new_body(parent, p, d[0])
		_deck(parent, p + Vector3(-48, 0, 56))
		_district(parent, p, i, d[0])
		_perimeter(p, i)
		finish(parent)
	for z: int in [-480, 0, 480]:
		for side: int in [-1, 1]:
			_bridge(parent, Vector3(side * 224, 0, z))
		finish(parent)
	_backcountry(parent, starts)
	for side: int in [-1, 1]:
		for end: int in [-1, 1]:
			_pivot(parent, Vector3(640 * side, 0, 356 * end))
		finish(parent)


func _fuel(parent: Node3D, p: Vector3, i: int) -> void:
	var depot := Destructible.new()
	depot.name = "Pump%d" % i
	depot.position = p
	depot.max_hp = 3
	depot.blast_radius = 22
	depot.catch_radius = 4
	depot.weapon_name = "Diesel"
	depot.respawn_s = 90
	depot.intact = Node3D.new()
	depot.add_child(depot.intact)
	ArenaKit.cyl_body(depot.intact, "Fuel", Vector3.ZERO, 2.6, 6, ArenaKit.mat(RUST))
	ArenaKit.mesh_cyl(depot.intact, Vector3(0, 3.4, 0), 2.64, 2.64, 1.3, ArenaKit.mat(CITRUS))
	ArenaKit.mesh_cyl(depot.intact, Vector3(0, 6, 0), 0.55, 2.6, 0.9, ArenaKit.mat(INK))
	parent.add_child(depot)


func _new_body(parent: Node3D, p: Vector3, tag: String) -> void:
	_body = StaticBody3D.new()
	_body.name = tag
	_body.position = p
	parent.add_child(_body)


func _block(p: Vector3, size: Vector3, tint: Color) -> CollisionShape3D:
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	collision.position = p - _body.position
	_body.add_child(collision)
	box(p, size, tint)
	return collision


func _bridge(parent: Node3D, p: Vector3) -> void:
	_new_body(parent, p, "WadiBridge")
	var road := ArenaKit.box_body(parent, "Causeway", p + Vector3.DOWN * 0.36, Vector3(128, 0.72, 20), _road)
	road.set_meta(&"rival_road", true)
	for s: int in [-1, 1]:
		_block(p + Vector3(19 * s, -4.8, 0), Vector3(2.1, 9, 16), CREAM)
		box(p + Vector3(19 * s, -1.72, 0), Vector3(5.7, 1.3, 19.8), WHITE)
		box(p + Vector3(0, -1.12, 8.9 * s), Vector3(106, 0.8, 1.7), INK)
		box(p + Vector3(0, -0.37, 10 * s), Vector3(127, 0.72, 0.12), WHITE)
		for i in range(-4, 5):
			# Breaks in the parapet let drivers jump straight into the channel.
			if i == 0 or abs(i) == 3:
				continue
			var v := p + Vector3(i * 12, 0.5, 9.91 * s)
			_block(v, Vector3(12, 1, 0.72), WHITE)
			box(v, Vector3(12, 0.32, 0.74), BLUE)
			for x in range(-5, 6, 2):
				box(v + Vector3(x, 0, 0), Vector3(0.4, 0.31, 0.8), LIGHT, Basis.IDENTITY, true)


func _deck(parent: Node3D, p: Vector3) -> void:
	# A loading dock with a north-south tunnel. The ramps meet flush at
	# roof level. Corner posts provide cover without sealing off the yard.
	# Only the deck is a road. Its posts and the nearby pallet stacks
	# share the same StaticBody3D, so mark the individual shape.
	var deck := _block(p + Vector3.UP * 5.56, Vector3(24, 0.88, 22), CREAM)
	deck.set_meta(&"rival_road", true)
	for side: int in [-1, 1]:
		for z: int in [-1, 1]:
			_block(p + Vector3(10 * side, 2.57, 9 * z), Vector3(2.2, 5.2, 2.2), INK)
			box(p + Vector3(10 * side, 1.3, 9 * z), Vector3(2.3, 1.45, 2.3), CITRUS)
		box(p + Vector3(0, 5.51, 11.01 * side), Vector3(24.2, 0.62, 0.22), RUST)
		var ramp := StaticBody3D.new()
		ramp.name = "DockRamp"
		ramp.set_meta(&"rival_road", true)
		ramp.position = p + Vector3(24 * side, -0.07, 0)
		ramp.rotation.y = side * PI / 2.0
		var mesh := MeshInstance3D.new()
		mesh.mesh = ArenaMesh.wedge(22, 24, 6.08)
		mesh.material_override = _road
		ramp.add_child(mesh)
		var col := CollisionShape3D.new()
		col.shape = mesh.mesh.create_convex_shape()
		ramp.add_child(col)
		parent.add_child(ramp)
		var a := p + Vector3(36 * side, 0, 0)
		var b := p + Vector3(12 * side, 6, 0)
		for edge: int in [-1, 1]:
			var offset := Vector3(0, 0, 10.75 * edge)
			strut(a + offset, b + offset, 0.38, CITRUS, true)
			for f in [0.38, 0.54, 0.7]:
				var q := a.lerp(b, f) + Vector3.UP * 0.075
				strut(q, q + Vector3.BACK * 5.0 * edge + (a - b).normalized() * 2, 0.34, WHITE, true)


func _district(parent: Node3D, p: Vector3, i: int, title: String) -> void:
	var west := p + Vector3(-48, 0, -48)
	var east := p + Vector3(48, 0, -48)
	var yard := p + Vector3(48, 0, 66)
	var trim: Color = [MARINE, LIME, BLUE, RED, CITRUS, RUST, BLUE, MARINE, RED][i]
	if i in [0, 3, 4, 6, 8]:
		_hall(parent, west, trim, title)
	if i in [0, 1, 4, 7]:
		_villa(p + Vector3(22, 0, 32), 3 if i == 0 else 2, trim)
		_villa(p + Vector3(-30, 0, 23), 1, RUST)
	match i:
		0:
			_water(east + Vector3(26, 0, -15), 50)
			_water(east + Vector3(22, 0, 22), 35)
			_water(east + Vector3(-13, 0, -33), 43)
			_hall(parent, yard, RUST, "PRODUCE")
			_villa(p + Vector3(-86, 0, -26), 2, BLUE)
		1:
			_hall(parent, east, LIME, "DATES")
		2:
			for x in [-1, 1]:
				for j in [-1, 1]:
					_polyhouse(p + Vector3(x * 48 + j * 20, 0, -48))
			_water(yard, 30)
		3, 8:
			for x in [-1, 1]:
				for j in 3:
					_silo(east + Vector3(x * 22, 0, j * 18 - 18), 37 if i == 3 else 17, trim)
			_hall(parent, yard, trim, "BAY 02")
		4:
			_hall(parent, east, BLUE, "306")
			_mast(yard, 68)
		5:
			_mast(west + Vector3(-19, 0, 7), 51)
			_hall(parent, east, RUST, "NORTH")
			for j in 3:
				_silo(yard + Vector3(18 * j - 18, 0, 0), 12, RUST)
		6:
			_water(yard, 45)
			_mast(east + Vector3(17, 0, -6), 59)
			_silo(east + Vector3(-20, 0, -8), 15, BLUE)
		7:
			for x in [-1, 1]:
				for side in [-1, 1]:
					_villa(p + Vector3(x * 48 + side * 22, 0, -38), rng.randi_range(1, 3), trim)
			_villa(yard, 2, BLUE)


func _hall(parent: Node3D, p: Vector3, trim: Color, title: String) -> void:
	# A 32 x 46 m covered sorting hall with an open cross aisle. Cantilever
	# awnings, enamel fascia and two different roof lines on the road side.
	_block(p + Vector3.UP * 9.5, Vector3(34, 1.2, 48), trim)
	box(p + Vector3.UP * 8.9, Vector3(32, 0.51, 46), INK)
	for side: int in [-1, 1]:
		for front: int in [-1, 1]:
			var v := p + Vector3(side * 14.5, 0, front * 15.0)
			_block(v + Vector3.UP * 4.6, Vector3(3, 9.2, 14), WHITE)
			box(v + Vector3.UP, Vector3(3.3, 2, 14.16), trim)
			for n in 6:
				var a := v + Vector3(0, 0, -6 + 2.4 * n)
				box(a + Vector3.UP * 4.2, Vector3(3.24, 4.36, 1.99), INK)
				box(a + Vector3.UP * 4.35, Vector3(3.27, 3.6, 1.7), BLUE.darkened(0.36))
			strut(v + Vector3.UP * 4.4, v + Vector3(-side * 6.5, 8.85, 0), 0.6, trim)
		var fascia := p + Vector3(0, 8.6, 24 * side)
		box(fascia, Vector3(34, 3, 0.44), trim)
		box(fascia + Vector3.DOWN * 1.48, Vector3(34, 0.13, 0.54), WHITE, Basis.IDENTITY, true)
		if title == "WAFRA MARKET":
			# الوفرة
			var wafra := [
				[31, 6, 31, 0], [28, 6, 28, 0, 21, 0, 21, 3, 24, 3, 24, -1, 22, -3, 20, -3],
				[18, 0, 18, 3, 15, 3, 15, 0, 18, 0], [16.5, 5],
				[15, 0, 11, 0, 11, 2], [11, 0, 11, -1, 9, -3, 7, -3],
				[4, 3, 4, 0, 0, 0, 0, 1, 2, 3, 4, 3], [1, 5], [3, 5]
			]
			preload("res://scripts/world/kuwait_signs.gd").paint(self, wafra, fascia + Vector3(-9 * side, 0, side * 0.32), 0 if side > 0 else PI, Vector2(10, 2.28), WHITE)
			fascia.x += 5.8 * side
		lettering(parent, title, fascia + Vector3(0, 0, side * 0.31), 0 if side > 0 else PI, 2.45, Color.WHITE)
		parent.get_child(-1).visibility_range_end = 240
		for i in 7:
			var sign := p + Vector3(side * 19, 6.7, -18 + i * 6)
			box(sign, Vector3(7.4, 0.28, 6.05), trim if i % 2 == 0 else WHITE, Basis(Vector3.BACK, -0.16 * side))
			strut(sign + Vector3(-3 * side, -2, 0), sign + Vector3(1.6 * side, -0.3, 0), 0.21, STEEL)
		for j in 5:
			box(p + Vector3(side * 9, 8.58, -19 + j * 9.6), Vector3(1, 0.15, 4.2), WHITE, Basis.IDENTITY, true)
	for j in 8:
		box(p + Vector3(0, 10.3, j * 6 - 21), Vector3(34, 0.5, 0.26), STEEL)


func _villa(p: Vector3, floors: int, trim: Color) -> void:
	# Plaster farmhouses with shaded window recesses, parapets, shutters,
	# twin rooftop tanks and a covered diwaniya at ground level.
	var h := 4.4 * floors
	var render := WHITE.lerp(CREAM, rng.randf())
	_block(p + Vector3.UP * h * 0.5, Vector3(16, h, 18), render)
	for side: int in [-1, 1]:
		for f in floors:
			var v := p + Vector3(8 * side, 2.3 + 4.4 * f, 0)
			var edge := p + Vector3(0, 2.3 + 4.4 * f, side * 9)
			for i in range(-1, 2):
				box(v + Vector3(0, 0, i * 5), Vector3(0.24, 2.28, 3.6), INK)
				box(v + Vector3(side * 0.09, 0, i * 5), Vector3(0.12, 1.93, 2.9), Color("36616a"))
				box(v + Vector3(side * 0.12, 0, i * 5), Vector3(0.3, 2.3, 0.15), WHITE)
				box(edge + Vector3(i * 4.3, 0, 0), Vector3(2.95, 2.64, 0.24), trim)
				box(edge + Vector3(i * 4.3, 0, side * 0.1), Vector3(2.2, 2.4, 0.14), INK)
			box(v + Vector3.UP * 1.42, Vector3(2.5, 0.34, 18.5), trim)
			box(edge + Vector3.UP * 1.46, Vector3(16, 0.45, 2), render)
		box(p + Vector3(side * 7.86, h, 0), Vector3(0.28, 1.8, 18), render)
		box(p + Vector3(0, h, side * 8.9), Vector3(16, 1.8, 0.32), render)
		var tank := p + Vector3(3.5 * side, h, 3)
		pipe(tank, tank + Vector3.UP * 2.5, 1.7, MARINE)
		pipe(tank + Vector3.UP * 2.35, tank + Vector3.UP * 2.6, 1.75, INK)
	box(p + Vector3(0, h + 1.75, -4), Vector3(7.4, 3.5, 4.3), render)
	box(p + Vector3(0, h + 3.4, -4), Vector3(8, 0.58, 4.9), trim)
	box(p + Vector3(0, 2, -9.25), Vector3(3, 4.2, 0.65), RUST)
	for j in 7:
		box(p + Vector3(2.25 * j - 6.75, 4, -10.9), Vector3(2.27, 0.23, 4.2), trim if j % 2 == 0 else WHITE, Basis(Vector3.RIGHT, -0.18))


func _water(p: Vector3, h: float) -> void:
	# Flared blue cup, concrete shaft and faceted glaze courses, inspired
	# by Kuwait's mushroom water towers.
	_block(p + Vector3.UP * h * 0.5, Vector3(5, h, 5), CREAM)
	pipe(p, p + Vector3.UP * h, 3.5, WHITE)
	var neck := p + Vector3.UP * (h - 14)
	for i in 11:
		var v := neck + Vector3.UP * i
		pipe(v, v + Vector3.UP * 1.05, 4.8 + i * 0.96, BLUE.lerp(MARINE, i / 11.0))
	for i in 24:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 24.0)
		strut(neck + dir * 4.8, neck + dir * 14.6 + Vector3.UP * 10.6, 0.49, BLUE.lightened(0.28))
	pipe(neck + Vector3.UP * 11, neck + Vector3.UP * 13.9, 14.7, BLUE)
	pipe(neck + Vector3.UP * 13.72, neck + Vector3.UP * 14.32, 14.83, WHITE)
	pipe(neck + Vector3.UP * 14.31, neck + Vector3.UP * 15, 8.9, BLUE)


func _polyhouse(p: Vector3) -> void:
	_block(p + Vector3.UP * 2.35, Vector3(15, 4.7, 58), Color("739899"))
	for s: int in [-1, 1]:
		var rot := Basis(Vector3.BACK, -s * 0.41)
		box(p + Vector3(3.75 * s, 6.15, 0), Vector3(8.35, 0.5, 58), Color("a8d4c9"), rot)
		for i in 17:
			var post := p + Vector3(7.5 * s, 0, i * 3.6 - 28.8)
			box(post + Vector3.UP * 2.4, Vector3(0.29, 4.8, 0.28), WHITE)
			box(post + Vector3(-3.7 * s, 6.15, 0), Vector3(8.48, 0.72, 0.27), WHITE, rot)
		box(p + Vector3(0, 3, s * 29), Vector3(6, 6, 0.4), MARINE)
		for j in 6:
			box(p + Vector3(0, 4.9 + j * 0.48, s * 28.84), Vector3(14.8 - j * 2.4, 0.5, 0.38), WHITE)


func _silo(p: Vector3, h: float, trim: Color) -> void:
	ArenaKit.cyl_body(_body, "Silo", p - _body.position, 7.2, h, ArenaKit.mat(WHITE))
	for i in 7:
		var v := p + Vector3.UP * (h * i / 7.0)
		pipe(v, v + Vector3.UP * (0.87 if i > 0 else 2.4), 7.55, trim)
	pipe(p + Vector3.UP * h, p + Vector3.UP * (h + 1.2), 7.6, STEEL)
	strut(p + Vector3.BACK * 7.6, p + Vector3(0, h + 1.2, 7.6), 0.52, trim)


func _mast(p: Vector3, h: float) -> void:
	_block(p + Vector3.UP * 2.2, Vector3(10, 4.4, 10), STEEL)
	for i in 4:
		var dir := Vector3(1, 0, 1).rotated(Vector3.UP, i * PI / 2.0)
		var a := p + dir * 4.6
		var b := p + dir * 1.6 + Vector3.UP * h
		strut(a, b, 0.56, RUST)
		for j in 8:
			var edge := a.lerp(b, (j + 1) / 8.0)
			var end := p + (edge - p).rotated(Vector3.UP, PI / 2.0)
			strut(edge, end, 0.4, WHITE)
			strut(a.lerp(b, j / 8.0), end, 0.28, WHITE if j % 2 == 0 else RED)
	box(p + Vector3.UP * h, Vector3(6.4, 1.1, 6.4), STEEL)
	box(p + Vector3.UP * (h + 4), Vector3(0.6, 8, 0.6), WHITE)
	box(p + Vector3.UP * (h + 8), Vector3.ONE * 1.4, RED, Basis.IDENTITY, true)


func _perimeter(p: Vector3, i: int) -> void:
	# Alternating gaps in the windbreaks keep the side yards accessible.
	for side: int in [-1, 1]:
		for j in [-79, -22, 77]:
			var v := p + Vector3(96 * side, 0, j)
			if absf(v.length() - 792) > 28:
				_wall(v, true)
		if i != 1:
			_wall(p + Vector3(62 * side, 0, -94), false)
		if i == 0 or i == 4:
			for j in 3:
				var stack := p + Vector3(74 * side, 0, 13 + 7 * j)
				_block(stack + Vector3.UP * 1.2, Vector3(5.1, 2.4, 4.2), BRASS)
				for n in 4:
					box(stack + Vector3.UP * (0.23 + n * 0.63), Vector3(5.2, 0.16, 4.3), RUST)


func _wall(p: Vector3, along_z: bool) -> void:
	var size := Vector3(1.2, 4.65, 20) if along_z else Vector3(20, 4.65, 1.2)
	var across := Vector3.BACK if along_z else Vector3.RIGHT
	_block(p + Vector3.DOWN * 0.3, size, CREAM)
	box(p + Vector3.UP * 2, Vector3(size.x + 0.08, 0.23, size.z + 0.08), MARINE)
	for i in [-1, 0, 1]:
		box(p + across * (i * 9.4), Vector3(1.43, 4.4, 1.44), WHITE)


func _backcountry(parent: Node3D, starts: Array) -> void:
	# A well head, a shaded utility hut or a stock pen beside each grid
	# slot. All sit off-axis, leaving a run at the first cache.
	for i in starts.size():
		var home: Vector3 = starts[i].pos
		var along_x := absf(home.x) > absf(home.z)
		var offset := Vector3(-26, 0, 32) if along_x else Vector3(32, 0, -26)
		var p := home + offset * home.sign()
		p.y = LAND.height(p.x, p.z)
		_new_body(parent, p, "Homestead")
		if i % 3 == 0:
			_block(p, Vector3(9, 11, 9), CREAM)
			box(p + Vector3.UP * 5.6, Vector3(11, 0.57, 11), RUST)
			box(p + Vector3.UP * 3, Vector3(9.15, 1.48, 9.15), INK)
			pipe(p + Vector3.UP * 5.8, p + Vector3.UP * 8.5, 1.6, MARINE)
		elif i % 3 == 1:
			_block(p, Vector3(5, 10, 5), INK)
			pipe(p, p + Vector3.UP * 8.9, 3.8, STEEL)
			pipe(p + Vector3.UP * 8.3, p + Vector3.UP * 9.4, 3.8, CITRUS)
			pipe(p + Vector3.UP * 9.4, p + Vector3.UP * 9.9, 1.2, RUST)
		else:
			_wall(p, along_x)
		if i % 8 == 7:
			finish(parent)
	for side: int in [-1, 1]:
		_new_body(parent, Vector3(0, 0, side * 262), "Weighbridge")
		for j: int in [-1, 1]:
			_wall(Vector3(j * 14, 0, side * 262 + 14 * j), true)
			_wall(Vector3(j * 14, 0, side * 262 - 45 * j), true)
			_wall(Vector3(309 * side, 0, 14 * j), false)
			_wall(Vector3(139 * side, 0, 14 * j), false)
			_wall(Vector3(480 * j + 15, 0, 242 * side), true)
			var mast := Vector3(j * 32, 0, side * 262 - 21 * j)
			mast.y = LAND.height(mast.x, mast.z)
			_mast(mast, 26)
		finish(parent)


func _pivot(parent: Node3D, p: Vector3) -> void:
	# A galvanised centre-pivot irrigator on mobile A-frames. Keep the
	# original four posts and all clearances on the drive-through route.
	_new_body(parent, p, "Pivot")
	var detail := not PostFX.light_terrain()
	var emitters := PackedVector3Array()
	var last := Vector3.ZERO
	var zinc := Color("b9b6aa")
	var axle := Vector3(19 * signf(p.x), 0, -6 * signf(p.z)).normalized()
	var travel := axle.cross(Vector3.UP)
	for i in 4:
		var q := p + Vector3(19 * i * signf(p.x), 0, -6 * i * signf(p.z))
		q.y = LAND.height(q.x, q.z)
		var v := q + Vector3.UP * 7.5
		_block(q + Vector3.UP * 3.2, Vector3(1.8, 8.4, 1.8), Color("658079"))
		box(q + Vector3.UP * 7.1, Vector3(2.25, .65, 2.25), STEEL)
		for y in [2.5, 5.8]:
			box(q + Vector3.UP * y, Vector3(1.92, .17, 1.92), zinc)
		if i == 0:
			box(q + Vector3.UP, Vector3(2.7, 2.3, 2.7), Color("95816c"))
			pipe(q - axle * 1.4, v - axle * 1.4, .42, MARINE)
			pipe(v - axle * 1.4, v, .42, MARINE)
			box(q + Vector3.UP * 3.1, Vector3(2., 1., 2.), CITRUS)
		else:
			var a := v - Vector3.UP * .24
			for side in [-1, 1]:
				var hub: Vector3 = q + travel * (2.1 * side)
				hub.y = LAND.height(hub.x, hub.z) + 1.03
				pipe(hub - axle*.42, hub + axle*.42, 1.17, Color("262427"))
				pipe(hub - axle*.48, hub + axle*.48, .66, zinc)
				pipe(hub - axle*.53, hub + axle*.53, .36, RUST)
				strut(hub, q + Vector3.UP, .37, STEEL)
				strut(hub, a, .21, zinc)
				if detail:
					for k in 14:
						var spoke := travel.rotated(axle, TAU*k/14.0)
						var lug := hub + spoke*1.155
						strut(lug - axle*.42, lug + axle*.42, .115, Color("312f2f"))
			pipe(last, v, .24, zinc)
			for j in 10:
				var u := j*.1
				var top := last.lerp(v,u)
				var next := last.lerp(v,u+.1)
				var lower := top - Vector3.UP * (1.8 * sin(u*PI))
				var lower_end := next - Vector3.UP * (1.8 * sin((u+.1)*PI))
				strut(lower, lower_end, .126, STEEL)
				if j != 9:
					strut(lower, next, .095, zinc)
				if j % 2 == 1:
					pipe(top - .245*axle, top + .245*axle, .30, STEEL)
					if detail:
						var hose := top + .5*travel
						var head := hose + 2.9*Vector3.DOWN
						strut(top,hose,.074,INK)
						strut(hose,head,.074,INK)
						pipe(head,head + Vector3.DOWN*.16,.19,CITRUS)
						emitters.append(head + Vector3.DOWN*.16)
		last = v
	if detail and PostFX.foliage() != "low" and DisplayServer.get_name() != "headless":
		_sprinklers(parent, emitters)


func _sprinklers(parent: Node3D, heads: PackedVector3Array) -> void:
	# All 15 emitters draw together. Reuse the near-plant shader and
	# let each camera cull the whole boom independently, with no updates.
	if not _spray:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 48:
			var angle := i * 2.399963
			var radius := 1.85 + .71 * sin(4.15 * i)
			st.set_normal(Vector3(cos(angle), 0., sin(angle)))
			st.set_uv2(Vector2(i / 48., radius))
			st.set_color(Color("c7e3fa"))
			for corner in [Vector2(-.018, -.041), Vector2(.018, -.041), Vector2(0, .06)]:
				st.set_uv(corner)
				st.add_vertex(Vector3.ZERO)
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/shaders/wafra_green.gdshader")
		mat.set_shader_parameter("reach", 76.)
		st.set_material(mat)
		_spray = st.commit()
		_spray.custom_aabb = AABB(Vector3(-3,-5,-3), Vector3(6,6,6))
	var group := MultiMesh.new()
	group.transform_format = MultiMesh.TRANSFORM_3D
	group.mesh = _spray
	group.instance_count = heads.size()
	for i in heads.size():
		group.set_instance_transform(i, Transform3D(Basis.IDENTITY, heads[i]))
	var drops := MultiMeshInstance3D.new()
	drops.multimesh = group
	drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drops.visibility_range_end = 112.
	parent.add_child(drops)

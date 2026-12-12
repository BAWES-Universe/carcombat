extends "res://scripts/world/coastal_kit.gd"
## Shuwaikh's customs store and container terminal. Only slabs, buttresses,
## ramps and cargo faces carry collision. District batches handle the rest.

const SIGNS := preload("res://scripts/world/kuwait_signs.gd")
const COBALT := Color("0e4265")
const BLUE := Color("20719a")
const MINT := Color("60eacd")
const ORANGE := Color("eb5b12")
const PALETTE := [
	Color("c84826"),
	Color("0d838b"),
	Color("265698"),
	Color("901f36"),
	Color("e9dbbb"),
	Color("e8a62c"),
	Color("798343"),
	Color("597285"),
	Color("c95830"),
	Color("153456")
]
const PIER := preload("res://scripts/shaders/shuwaikh_apron.gdshader")
const TRADE := preload("res://scripts/shaders/shuwaikh_freight.gdshader")

var lean := false
var _road: ShaderMaterial


func build(parent: Node3D, map_seed: int) -> void:
	rng.seed = map_seed
	lean = PostFX.quality() == "performance"
	_mesh.freight = BoxMesh.new()
	var material := ShaderMaterial.new()
	material.shader = TRADE
	material.set_shader_parameter("wear", COARSE)
	_mats.freight = material
	_road = ShaderMaterial.new()
	_road.shader = PIER
	_road.set_shader_parameter("aggregate", COARSE)
	_road.set_shader_parameter("rough_normal", GRAIN)
	var pier := ArenaKit.cyl_body(parent, "Ground", Vector3(0, -5, 0), 106.5, 5, _road, 96)
	pier.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_store(parent)
	_stack(parent)
	_crossing(parent)
	_quay(parent)
	_background(parent)


func _solid(parent: Node3D, p: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = p
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	return body


func _freight(p: Vector3, size: Vector3, tone: Color, angle := 0.0) -> void:
	instance(&"freight", p, Basis(Vector3.UP, angle).scaled_local(size), tone)


func _hue() -> Color:
	return PALETTE[rng.randi_range(0, PALETTE.size() - 1)]


func _slope(parent: Node3D, x: float, near_z: float, far_z: float, h: float, width: float) -> void:
	var run := absf(far_z - near_z)
	var body := StaticBody3D.new()
	body.name = "LoadingRamp"
	body.position = Vector3(x, -0.065, (near_z + far_z) * 0.5)
	body.rotation.y = PI if near_z < far_z else 0.0
	var shape := ArenaMesh.wedge(width, run, h + 0.08)
	var mesh := MeshInstance3D.new()
	mesh.mesh = shape
	mesh.material_override = _road
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	col.shape = shape.create_convex_shape()
	body.add_child(col)
	parent.add_child(body)
	var toe := Vector3(x, 0, near_z)
	var lip := Vector3(x, h, far_z)
	for side: int in [-1, 1]:
		var edge := Vector3.RIGHT * (width * 0.5 - 0.21) * side
		strut(toe + edge, lip + edge, 0.18, CITRUS)
		strut(toe + edge * 1.01 - Vector3.UP * 0.35, lip + edge * 1.01 - Vector3.UP * 0.35, 0.57, COBALT)
		for i in 13:
			var p := toe.lerp(lip, (i + 0.5) / 13.0) + edge
			box(p + Vector3.UP * 0.08, Vector3(0.28, 0.14, 0.62), MINT, Basis.IDENTITY, true)
		for i in range(1, 7):
			var p := toe.lerp(lip, i / 7.0) + Vector3.RIGHT * width * 0.5 * side
			box(p * Vector3(1, 0.5, 1), Vector3(0.17, maxf(0.2, p.y - 0.4), 0.62), STEEL)
			box(p * Vector3(1, 0.5, 1), Vector3(0.21, 0.18, 0.64), CITRUS)
	# Directional arrows lie flat on the slope, never catch a wheel.
	for i in [0.35, 0.55, 0.75]:
		var head := toe.lerp(lip, i) + Vector3.UP * 0.042
		for side: int in [-1, 1]:
			strut(head, head + Vector3.RIGHT * side * 3.2 + (toe - lip).normalized() * 2.0, 0.39, MINT, true)


func _lamp(parent: Node3D, p: Vector3, col: Color, energy: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = energy
	light.omni_range = 12
	light.distance_fade_enabled = true
	light.distance_fade_begin = 24
	light.distance_fade_length = 14
	light.position = p
	parent.add_child(light)


func _store(parent: Node3D) -> void:
	# Bond store B-7. The two straight doors line up with the tunnel
	# through the reefer stacks on the opposite side of the yard.
	ArenaKit.box_body(parent, "BondRoof", Vector3(-47, 8.7, 0), Vector3(36, 0.6, 48), _road)
	for s: int in [-1, 1]:
		_slope(parent, -56, 62 * s, 24 * s, 9, 15)
		var outside_x: float = -47 + s * 18
		for q: int in [-1, 1]:
			var at := Vector3(outside_x - s * 0.25, 4.2, q * 16)
			_solid(parent, at, Vector3(0.5, 8.4, 16))
			box(at, Vector3(0.47, 8.4, 16), Color("a6b6be"))
			box(at + Vector3.DOWN * 2.7, Vector3(0.54, 3, 16), COBALT)
			# Northlights across both sides. The lower glazing is tinted.
			for y in [4.93, 6.81]:
				box(at + Vector3.UP * (y - 4.2), Vector3(0.51, 1.55, 16), Color("204461"))
				for i in 7:
					var p := Vector3(outside_x + s * 0.02, y, q * (9.34 + i * 2.22))
					box(p, Vector3(0.09, 1.23, 1.97), Color("5191a1").darkened(rng.randf() * 0.33))
					box(p + Vector3.UP * 0.14, Vector3(0.13, 0.065, 2), STEEL)
			for i in 4:
				box(Vector3(outside_x, 4.28, q * (8.25 + i * 5.1)), Vector3(0.86, 8.6, 0.39), BLUE)
			for i in 5:
				box(Vector3(outside_x, 0.6 + 0.49 * i, q * 8.23), Vector3(0.92, 0.32, 0.51), CITRUS)
		box(Vector3(outside_x, 8.41, 0), Vector3(0.88, 0.99, 48), COBALT)
		box(Vector3(outside_x, 8.88, 0), Vector3(1, 0.17, 48), MINT, Basis.IDENTITY, true)
		var porch := Vector3(outside_x, 6.85, 0)
		box(porch, Vector3(0.52, 2.12, 16), BLUE)
		_solid(parent, porch, Vector3(0.6, 2.12, 16))
		box(porch + Vector3.DOWN, Vector3(0.85, 0.2, 16), CITRUS, Basis.IDENTITY, true)
		var fascia := porch + Vector3.RIGHT * s * 0.39
		SIGNS.paint(self, SIGNS.SHUWAIKH, fascia - Vector3.BACK * s * 4.67, s * PI / 2, Vector2(5.64, 1.51), WHITE)
		lettering(parent, "SHUWAIKH  /  07", fascia + Vector3.BACK * s * 2.96, s * PI / 2, 1.03, WHITE)
		# End walls leave a 14 m opening next to the roof approaches.
		for wx in [[-56, 18], [-31, 4]]:
			var center := Vector3(wx[0], 4.2, s * 23.75)
			box(center, Vector3(wx[1], 8.4, 0.52), WHITE)
			_solid(parent, center, Vector3(wx[1], 8.4, 0.5))
			for i in range(1, wx[1] * 2):
				box(Vector3(wx[0] - wx[1] * 0.5 + i * 0.5, 5.3, s * 23.47), Vector3(0.08, 5.2, 0.14), STEEL)
		var ticket := Vector3(-40, 7.33, s * 23.75)
		box(ticket, Vector3(14, 2.16, 0.53), COBALT)
		_solid(parent, ticket, Vector3(14, 2.16, 0.5))
		lettering(parent, "BOND   /   07", ticket + Vector3.BACK * s * 0.29, PI if s < 0 else 0, 1.5, WHITE)
		for i: int in [-1, 1]:
			box(Vector3(-40 + i * 7.15, 3, s * 23.76), Vector3(0.36, 6, 0.85), CITRUS)
			box(Vector3(-40 + i * 7.15, 4.23, s * 24.23), Vector3(0.22, 3.4, 0.14), MINT, Basis.IDENTITY, true)
		_lamp(parent, Vector3(-46, 5, 14 * s), Color("9fdfff"), 3.6)
	# Warren trusses, sprinkler mains, luminaires. Clear height >6m.
	for i in range(-2, 3):
		var z := i * 9.5
		box(Vector3(-47, 7.54, z), Vector3(35.9, 0.23, 0.35), STEEL)
		for j in 12:
			var p := Vector3(-65 + 3 * j, 7.54, z)
			strut(p, p + Vector3(1.5, 0.86, 0), 0.15, STEEL)
			strut(p + Vector3(1.5, 0.86, 0), p + Vector3(3, 0, 0), 0.15, STEEL)
		for x in [-58, -48, -36]:
			box(Vector3(x, 7.35, z), Vector3(4.9, 0.22, 0.71), INK)
			box(Vector3(x, 7.23, z), Vector3(4.52, 0.12, 0.55), Color("dbf7ff"), Basis.IDENTITY, true)
	for x in [-61, -52, -34]:
		pipe(Vector3(x, 7, -23.5), Vector3(x, 7, 23.5), 0.13, RUST)
	for s: int in [-1, 1]:
		var p := Vector3(-58, 1.33, s * 17.5)
		_solid(parent, p + Vector3.UP * 1.33, Vector3(10, 5.32, 7.6))
		for i in 3:
			for j in 2:
				_freight(p + Vector3(0, 2.66 * j, 2.54 * (i - 1)), Vector3(9.99, 2.64, 2.52), _hue())
		# Shaded recess next to the cargo is a second route to repairs.
		for x in [-63, -49]:
			box(Vector3(x, 0.012, s * 16), Vector3(0.21, 0.024, 15), CITRUS)
	finish(parent)


func _stack(parent: Node3D) -> void:
	# A north ramp and a south jump. The concealed east tunnel houses a
	# power pickup that can't be seen from the roof.
	_slope(parent, 47, -62, -24, 9, 16)
	_slope(parent, 47, 59, 34, 7, 16)
	for side: int in [-1, 1]:
		_solid(parent, Vector3(47, 4.4, side * 16), Vector3(36, 8.8, 16))
		for x in 3:
			for z in 6:
				for y in 3:
					_freight(
						Vector3(35 + x * 12, 1.47 + 2.93 * y, side * (9.33 + z * 2.667)),
						Vector3(11.98, 2.92, 2.64),
						_hue()
					)
		box(Vector3(47, 7.81, side * 7.97), Vector3(36, 0.65, 0.72), MARINE)
		for x in [29, 41, 53, 65]:
			box(Vector3(x, 4.4, side * 8.03), Vector3(0.34, 8.8, 0.38), INK)
			for i in 5:
				box(Vector3(x, 0.8 + i * 0.54, side * 8), Vector3(0.42, 0.27, 0.48), CITRUS)
		for i in range(1, 9):
			box(Vector3(29 + i * 4, 7.4, side * 7.91), Vector3(2.9, 0.22, 0.5), MINT, Basis.IDENTITY, true)
		var p := Vector3(47 + side * 18, 7.72, 0)
		box(p, Vector3(0.38, 1.55, 16), COBALT)
		_solid(parent, p, Vector3(0.38, 1.55, 16))
		lettering(parent, "COLD STORE   /   02", p + Vector3.RIGHT * side * 0.22, side * PI / 2, 1.25, WHITE)
	_lamp(parent, Vector3(47, 5, 0), MINT, 5)
	ArenaKit.box_body(parent, "ReeferDeck", Vector3(47, 8.89, 0), Vector3(36, 0.22, 48), _road)
	for i in 7:
		box(Vector3(29 + i * 6, 8.46, 0), Vector3(0.42, 0.68, 16), STEEL)
	for s: int in [-1, 1]:
		for x in [30.0, 63.6]:
			box(Vector3(x, 8.87, 16 * s), Vector3(2.43, 0.31, 15.87), CITRUS)
	for i in 9:
		box(Vector3(40 + i * 1.77, 9.045, 23.74), Vector3(1, 0.09, 0.56), MINT, Basis.IDENTITY, true)
	finish(parent)


func _truss(origin: Vector3, width: float) -> void:
	for side: int in [-1, 1]:
		var a := origin + Vector3(-width * 0.5, -1.82, side * 7.88)
		box(a + Vector3.RIGHT * width * 0.5, Vector3(width, 0.26, 0.5), COBALT)
		box(a + Vector3(width * 0.5, 1.38, 0), Vector3(width, 0.26, 0.57), ORANGE)
		box(a + Vector3(width * 0.5, 1.76, 0), Vector3(width, 0.14, 0.48), MINT, Basis.IDENTITY, true)
		for i in 7:
			var p := a + Vector3.RIGHT * width * i / 7
			var mid := p + Vector3(width / 14, 1.42, 0)
			strut(p, mid, 0.23, CITRUS)
			strut(mid, p + Vector3.RIGHT * width / 7, 0.23, CITRUS)


func _crossing(parent: Node3D) -> void:
	for s: int in [-1, 1]:
		var center := Vector3(19.5 * s, 9, 0)
		ArenaKit.box_body(parent, "Skyroad", center + Vector3.DOWN * 0.31, Vector3(19, 0.62, 16), _road)
		_truss(center, 19)
		for z: int in [-1, 1]:
			var p := Vector3(11 * s, 0, z * 11)
			_solid(parent, p + Vector3.UP * 15, Vector3(1.5, 30, 1.5))
			box(p + Vector3.UP * 15, Vector3(1.53, 30, 1.53), CITRUS)
			box(p + Vector3.UP, Vector3(1.77, 2, 1.77), INK)
			for i in 6:
				box(p + Vector3.UP * (0.36 + i * 0.46), Vector3(1.81, 0.24, 1.81), ORANGE)
			box(p + Vector3.UP * 29.92, Vector3(2, 0.36, 2), Color("ff4422"), Basis.IDENTITY, true)
			box(p + Vector3(0, 7, -z * 1.5), Vector3(1.5, 1, 4), STEEL)
			strut(p + Vector3.UP * 4, p + Vector3(0, 7, -z * 3.2), 0.52, STEEL)
			# Yellow crane rails and access ladders. Two opposing legs carry
			# the services. Their black cables lead up to the operator's cab.
			for j: int in [-1, 1]:
				box(p + Vector3(j * 0.72, 16, 0), Vector3(0.12, 26, 1.74), ORANGE)
				for y in [3, 8, 15, 21, 25, 29]:
					box(p + Vector3(j * 0.8, y, 0), Vector3(0.21, 0.32, 1.8), STEEL)
			if s == z:
				var foot := p + Vector3(0, 0.75, z * 1.01)
				for j: int in [-1, 1]:
					box(foot + Vector3(j * 0.47, 13, 0), Vector3(0.11, 26, 0.11), STEEL)
					pipe(p + Vector3(j * 0.29, 0, -z * 0.87), p + Vector3(j * 0.29, 26, -z * 0.87), 0.11, INK)
				for i in 52:
					box(foot + Vector3.UP * i * 0.5, Vector3(0.94, 0.082, 0.1), STEEL)
				for i in 12:
					box(foot + Vector3(0, 0.5 + i * 2, -z * 0.15), Vector3(1.33, 0.17, 0.48), STEEL)
				var cab := p + Vector3(s * 2.41, 23.45, z * 0.5)
				box(cab, Vector3(3.25, 3.46, 4.66), CITRUS)
				box(cab, Vector3(3.31, 1.96, 4.72), COBALT)
				box(cab + Vector3.UP * 1.72, Vector3(3.7, 0.22, 5.1), WHITE)
				box(cab + Vector3.DOWN * 1.87, Vector3(4.45, 0.27, 5.72), STEEL)
				for i in 4:
					box(cab + Vector3(0, 0, -2.32 + i * 1.55), Vector3(3.35, 2.18, 0.13), STEEL)
				strut(cab + Vector3.DOWN * 2.1, p + Vector3.UP * 18, 0.36, ORANGE)
				for j: int in [-1, 1]:
					var spot := cab + Vector3(j, -1.08, z * 2.41)
					box(spot, Vector3(0.84, 0.52, 0.36), STEEL)
					box(spot + Vector3.BACK * z * 0.18, Vector3(0.74, 0.4, 0.07), WHITE, Basis.IDENTITY, true)
		box(Vector3(11 * s, 26, 0), Vector3(1.5, 1.9, 22), ORANGE)
		box(Vector3(0, 26, 11 * s), Vector3(22, 2, 1.95), COBALT)
		lettering(parent, "SHUWAIKH   /   03", Vector3(0, 26, s * 12.04), PI if s < 0 else 0, 1.72, WHITE)
		# A sequence of rollers, each in a paired bearing.
		for x in [-8, 8]:
			pipe(Vector3(x, 27, s * 10), Vector3(x, 27, s * 12), 0.97, ORANGE)
			pipe(Vector3(x, 27, s * 10), Vector3(x, 27, s * 12.27), 0.48, STEEL)
		for col in 9:
			var p := Vector3(-10 + col * 2.5, 28.8, s * 11.8)
			strut(p, p + Vector3.DOWN * 1.92, 0.074, ORANGE)
		box(Vector3(0, 28.8, s * 11.8), Vector3(22, 0.09, 0.09), CITRUS)
	finish(parent)


func suspended(intact: Node3D, wreck: Node3D, winch: Vector3, level: float) -> Node3D:
	var latch := Vector3.UP * 1.88
	_solid(intact, latch, Vector3(6.4, 3.76, 4.4))
	box(latch, Vector3(6.4, 3.76, 4.4), RED)
	for side: int in [-1, 1]:
		for j: int in [-1, 1]:
			box(latch + Vector3(j * 3.08, 0, side * 2.14), Vector3(0.27, 3.91, 0.32), CITRUS)
			for h in [0.3, 3.51]:
				box(Vector3(0, h, side * 2.21), Vector3(6.36, 0.19, 0.2), LIGHT, Basis.IDENTITY, true)
		lettering(intact, "DROP", latch + Vector3.BACK * side * 2.23, PI if side < 0 else 0, 1.66, WHITE)
		# White chevrons are painted on the switch housing, not HUD text.
		for i in 3:
			for z: int in [-1, 1]:
				var p := Vector3(side * 3.25, 0.69 + i, 0)
				strut(p, p + Vector3(0, 0.73, z * 1.39), 0.22, LIGHT, true)
	for s: int in [-1, 1]:
		for z: int in [-1, 1]:
			var p := Vector3(s * 8, 21, z * 7) - winch
			strut(p, p + Vector3(0, 5, z * 3.8), 0.098, INK)
	# Both branches share the same local origin, the bridge is 9m above
	# the road once the suspended 20m centre section is down.
	var hang := Vector3.UP * 21 - winch
	ArenaKit.box_body(intact, "Cargo", hang + Vector3.DOWN * 0.31, Vector3(20, 0.62, 16), _road)
	_truss(hang, 20)
	finish(intact)
	var deck := Node3D.new()
	deck.name = "DropSpan"
	deck.position = Vector3.UP * level - winch
	wreck.add_child(deck)
	ArenaKit.box_body(deck, "Span", Vector3.DOWN * 0.31, Vector3(20, 0.62, 16), _road)
	_truss(Vector3.ZERO, 20)
	finish(deck)
	return deck


func _quay(parent: Node3D) -> void:
	var sea := ShaderMaterial.new()
	sea.shader = preload("res://scripts/shaders/shuwaikh_sea.gdshader")
	sea.set_shader_parameter("current", GRAIN)
	var waterline := ArenaKit.mesh_box(parent, Vector3(0, -2.15, 0), Vector3(930, 0.25, 930), sea)
	waterline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Quayside hardware behind the barrier. Fix the lamps to the mooring
	# posts rather than adding dozens of real lights to the harbour.
	for i in 48:
		var a := TAU * i / 48
		var r := Basis(Vector3.UP, -a)
		var p := r.x * 107
		box(p, Vector3(1.2, 2.35, 1.24), STEEL, r)
		box(p + Vector3.UP, Vector3(1.42, 0.26, 1.46), CITRUS, r)
		if i % 3 == 0:
			var top := p + Vector3.UP * 15.5
			pipe(p, top, 0.21, STEEL)
			strut(top - r.x * 2, top + r.x * 2, 0.27, STEEL)
			for s: int in [-1, 1]:
				box(top + r.x * s * 1.82, Vector3(1.32, 0.43, 1.31), INK, r)
				box(top + r.x * s * 1.82 - Vector3.UP * 0.21, Vector3(1.13, 0.15, 1.12), WHITE, r, true)
		if i % 6 == 1:
			_ensign(parent, p, 10.5, 5.6)
	finish(parent, false)
	# Two lanes of rolled steel and reefer containers outside the track.
	for side: int in [-1, 1]:
		for i in 7:
			var p := Vector3(side * 116, -2, 16 * i - 37)
			box(p, Vector3(22, 4, 17), STEEL)
			for j in 3:
				for k in rng.randi_range(1, 4):
					_freight(
						p + Vector3(side * (j * 2.6 - 6), 3.36 + 2.73 * k, 0), Vector3(12, 2.71, 2.55), _hue(), PI / 2
					)
	finish(parent, false)


func _ensign(parent: Node3D, p: Vector3, h: float, w: float) -> void:
	var top := p + Vector3.UP * h
	pipe(p, top, 0.093, STEEL)
	var flag := PlaneMesh.new()
	flag.orientation = PlaneMesh.FACE_Z
	flag.size = Vector2(w, w / 2)
	flag.subdivide_width = 12
	flag.subdivide_depth = 3
	var fabric := ShaderMaterial.new()
	fabric.shader = preload("res://scripts/shaders/shuwaikh_ensign.gdshader")
	flag.material = fabric
	var mi := MeshInstance3D.new()
	mi.mesh = flag
	mi.position = top + Vector3(w / 2, -w / 4 - 0.23, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _background(parent: Node3D) -> void:
	# Berthed ship with two shoreside cranes. Keep machinery on the
	# unplayable side of the boundary so the whole rim remains raceable.
	box(Vector3(0, -4, -120), Vector3(209, 8, 25), STEEL)
	box(Vector3(0, -4, 147), Vector3(440, 8, 84), STEEL)
	for s: int in [-1, 1]:
		_shiploader(parent, Vector3(s * 54, 0, -118), false)
		_shiploader(parent, Vector3(s * 125, 0, 57), true)
	_ship(parent, Vector3(-1, 0, -154))
	_tug(parent, Vector3(-89, 0, -85), 1)
	_tug(parent, Vector3(90, 0, -73), -1)
	_silos(parent, Vector3(65, 0, 131))
	_sheds(parent, Vector3(-61, 0, 134))
	_town(parent)


func _shiploader(parent: Node3D, p: Vector3, side: bool) -> void:
	var b := Basis(Vector3.UP, signf(-p.x) * PI / 2 if side else 0.0)
	# Twin sea-rail legs, cross bracing and suspended operator cabin.
	for s: int in [-1, 1]:
		var base := p + b.x * 11 * s
		for j: int in [-1, 1]:
			var shoe := base + b.z * j * 8.0
			box(shoe + Vector3.UP * 1.5, Vector3(3.5, 3.0, 5), COBALT, b)
			strut(shoe + Vector3.UP * 2, base + b.z * j * 3 + Vector3.UP * 34, 2.5, ORANGE)
			strut(shoe + Vector3.UP * 2, base - b.z * j * 4.3 + Vector3.UP * 17, 0.51, RED)
			strut(base + b.z * j * 4.3 + Vector3.UP * 16, base - b.z * j * 3 + Vector3.UP * 34, 0.45, ORANGE)
			for k in 3:
				box(shoe + Vector3.UP * (0.5 + 0.81 * k), Vector3(3.6, 0.32, 5.09), CITRUS, b)
		var apex := base + Vector3.UP * 58
		strut(base + Vector3.UP * 34, apex, 1.9, ORANGE)
		var corner := base + b.z * 16 + Vector3.UP * 34
		strut(corner, apex, 1.22, ORANGE)
		strut(base + b.z * 27 + Vector3.UP * 34, apex, 0.37, STEEL)
		box(apex, Vector3(1.96, 0.83, 2), Color("ff3a09"), b, true)
		for j in 2:
			var track := base + Vector3.UP * (34 + j * 3.3) - b.z * 13
			box(track, Vector3(1.55, 0.96, 86), ORANGE, b)
			strut(apex, track - b.z * (16 + j * 26), 0.24, STEEL)
		var start := base + b.z * 30 + Vector3.UP * 34
		for k in 18:
			var q := start - b.z * k * 4.76
			strut(q, q - b.z * 2.38 + Vector3.UP * 3.3, 0.36, CITRUS)
			strut(q - b.z * 4.76, q - b.z * 2.38 + Vector3.UP * 3.3, 0.36, CITRUS)
		for h in [17, 34, 37.3, 58]:
			box(p + Vector3.UP * h, Vector3(24, 1.42, 1.87), RED, b)
		box(base + Vector3.UP * 36 + b.z * 19, Vector3(5, 6, 12), WHITE, b)
		box(base + Vector3.UP * 36.7 + b.z * 19, Vector3(5.25, 2, 12.29), COBALT, b)
		box(base + Vector3.UP * 39.3 + b.z * 19, Vector3(5.2, 0.59, 12.32), ORANGE, b)
	for d in [-46, -24, 10, 27]:
		box(p + Vector3.UP * 34 - b.z * d, Vector3(24, 1.4, 1.3), ORANGE, b)
	# Open truss and hook with four cables on the outer jib.
	var lift := p - b.z * 39
	for j: int in [-1, 1]:
		for k: int in [-1, 1]:
			var point := lift + b.x * 5 * j + b.z * k
			strut(lift + b.x * 7 * j + b.z * k + Vector3.UP * 34, point + Vector3.UP * 23, 0.09, STEEL)
	_freight(lift + Vector3.UP * 21.7, Vector3(12, 2.72, 2.5), _hue(), b.get_euler().y)
	if not side:
		box(p + Vector3(0, 17, 1.12), Vector3(20, 3.9, 0.65), COBALT)
		lettering(parent, "SHUWAIKH", p + Vector3(0, 17, 1.5), 0, 3.06, WHITE)
	finish(parent, false)


func _ship(parent: Node3D, p: Vector3) -> void:
	# Bow pinches in to a stem. Dark blue hull with the oxide stripe
	# meeting the animated water, white bridge aft and deck stacked high.
	box(p + Vector3.UP * 2, Vector3(133, 11, 24), COBALT)
	box(p + Vector3.UP * 7.54, Vector3(133, 0.42, 24.5), WHITE)
	box(p - Vector3.UP * 1.56, Vector3(133, 2.4, 24.4), RUST)
	for i in 12:
		var x := 67 + i * 1.8
		var w := 24 - 0.14 * i * i
		box(p + Vector3(x, 2, 0), Vector3(2, 11, w), COBALT)
		box(p + Vector3(x, 7.54, 0), Vector3(2, 0.42, w), WHITE)
	for i in 7:
		for j in 4:
			for k in rng.randi_range(2, 5):
				_freight(p + Vector3(i * 12.14 - 28, 9.15 + 2.71 * k, j * 5.5 - 8), Vector3(12, 2.69, 5.48), _hue())
	var house := p + Vector3(-52, 7.5, 0)
	box(house + Vector3.UP * 7.8, Vector3(16, 16, 19), WHITE)
	for i in 5:
		var deck := house + Vector3.UP * (2.8 + i * 2.67)
		box(deck, Vector3(16.3, 0.32, 20), STEEL)
		for k in 5:
			box(deck + Vector3(k * 2.84 - 5.68, 0.93, 9.56), Vector3(1.48, 0.91, 0.2), COBALT)
	box(house + Vector3.UP * 17, Vector3(17, 3.2, 25), COBALT)
	box(house + Vector3.UP * 18.6, Vector3(17.6, 0.45, 26), WHITE)
	box(house + Vector3(-3, 20, 0), Vector3(6, 6, 5), RUST)
	box(house + Vector3(-3, 23, 0), Vector3(6, 1.9, 5), INK)
	_ensign(parent, house + Vector3(6, 18.8, 0), 9, 8)
	lettering(parent, "BUBIYAN    •    KW", p + Vector3(47, 4.12, 12.05), 0, 3.0, WHITE)
	finish(parent, false)


func _silos(parent: Node3D, p: Vector3) -> void:
	# Pale ranks of grain silos and the covered conveyor head.
	for i in 12:
		var at := p + Vector3((i - 5.5) * 7, 0, 0)
		var h := 34.0 if i < 7 else 25.0
		pipe(at, at + Vector3.UP * h, 3.55, Color("daceb5"))
		for y in [2, 4, h - 4, h - 1]:
			pipe(at + Vector3.UP * y, at + Vector3.UP * (y + 0.66), 3.64, COBALT)
		if i == 7:
			box(at + Vector3.UP * 23, Vector3(11, 46, 14), WHITE)
			for j in 9:
				box(at + Vector3(0, 7 + 4.4 * j, -7.1), Vector3(9, 1.9, 0.21), COBALT)
	box(p + Vector3(-17.55, 35, 0), Vector3(50, 2.84, 4.7), BLUE)
	box(p + Vector3(28.2, 26.5, 0), Vector3(36, 3, 4), STEEL)
	finish(parent, false)


func _sheds(parent: Node3D, p: Vector3) -> void:
	for i in 6:
		var center := p + Vector3(16 * (i - 2), 0, 0)
		box(center + Vector3.UP * 6.3, Vector3(15.93, 12.6, 33), WHITE)
		for s: int in [-1, 1]:
			box(center + Vector3(s * 4.12, 13.85, 0), Vector3(8.76, 0.49, 34.2), COBALT, Basis(Vector3.BACK, -s * 0.32))
			box(center + Vector3(s * 4.12, 3.8, -16.6), Vector3(6.9, 7.6, 0.47), STEEL)
			for j in 8:
				box(center + Vector3(s * 4.12, 0.75 + j * 0.82, -16.85), Vector3(6.88, 0.16, 0.14), INK)
		for j in 7:
			box(center + Vector3((j - 3) * 2.14, 9.67, -16.59), Vector3(1.76, 2.3, 0.19), BLUE)
		lettering(parent, "%02d" % (i + 1), center + Vector3(0, 5.41, -16.6), PI, 1.58, INK)
	box(p + Vector3(8, 13.03, -17.1), Vector3(68, 4.72, 0.52), ORANGE)
	lettering(parent, "K U W A I T    /    C U S T O M S", p + Vector3(8, 13, -17.43), PI, 4.29, WHITE)
	finish(parent, false)


func _town(parent: Node3D) -> void:
	# A distant city beyond the working port, leaving the northern gulf open.
	box(Vector3(0, -3, 235), Vector3(650, 6, 141), STEEL)
	for i in 44:
		var p := Vector3(rng.randf_range(-267, 268), 0, rng.randf_range(201, 271))
		var h := rng.randf_range(22, 74)
		var w := rng.randf_range(12, 25)
		var ink := COBALT.lerp(WHITE, rng.randf_range(0.24, 0.73))
		box(p + Vector3.UP * h / 2, Vector3(w, h, w), ink)
		box(p + Vector3.UP * h, Vector3(0.53 * w, 4, 0.55 * w), STEEL)
		var floors := 6 if lean else 13
		for k in floors:
			var y: float = h * (k + 0.5) / floors
			box(p + Vector3.UP * y, Vector3(w + 0.15, 0.52 * h / floors, w + 0.18), ink.lerp(COBALT, 0.74))
	if not lean:
		finish(parent, false)
	# Slim communications tower with a saucer deck and striped mast.
	var tip := Vector3(-43, 0, 216)
	pipe(tip, tip + Vector3.UP * 118, 4.22, WHITE)
	for i in 8:
		var r := 10.0 + 6.0 * sin(i * PI / 7)
		pipe(tip + Vector3.UP * (81 + 2 * i), tip + Vector3.UP * (83 + 2 * i), r, COBALT if i in [3, 4] else WHITE)
	for i in 11:
		pipe(tip + Vector3.UP * (112 + 4 * i), tip + Vector3.UP * (116 + 4 * i), 1.21, WHITE if i % 2 == 0 else RED)
	# Layered taper, offset fins and the split crown of a sculptural tower.
	var high := Vector3(89, 0, 253)
	for i in 28:
		var t := i / 28.0
		var top := high + Vector3(6 * sin(t * PI), 2.3 + i * 4.6, 0)
		var b := Basis(Vector3.UP, t * 1.1)
		box(top, Vector3(27 - 5 * t, 4.64, 24), BLUE, b)
		box(top - b.z * 12 - b.x * 11, Vector3(5, 4.8, 4), WHITE, b)
		box(top + b.x * 11, Vector3(3.8, 4.9, 25), WHITE, b)
		box(top + Vector3.UP * 2.35, Vector3(27.4 - 5 * t, 0.42, 24.3), STEEL, b)
	finish(parent, false)


func _tug(parent: Node3D, p: Vector3, direction: int) -> void:
	# Twin-stack harbour tugs with fenders, towing drum and signal mast.
	box(p, Vector3(19, 4.5, 8), MARINE)
	box(p + Vector3.UP * 2.28, Vector3(20, 0.54, 8.17), INK)
	box(p + Vector3.DOWN * 1.7, Vector3(19.2, 1.3, 8.1), RED)
	for i in 4:
		var bow := p + Vector3.RIGHT * direction * (9.8 + i)
		box(bow, Vector3(1.1, 4.5, 7.7 - i), MARINE)
		box(bow + Vector3.UP * 2.28, Vector3(1.1, 0.56, 8.1 - i), INK)
	var house := p + Vector3(direction * 3, 4.26, 0)
	box(house, Vector3(9, 3.55, 6.8), WHITE)
	box(house + Vector3.UP * 2.28, Vector3(6.8, 1.33, 5.5), COBALT)
	box(house + Vector3.UP * 3.5, Vector3(7.6, 1.7, 6.6), BLUE)
	box(house + Vector3.UP * 4.43, Vector3(8, 0.43, 6.9), WHITE)
	for j: int in [-1, 1]:
		for i in 6:
			var tyre := p + Vector3(-7.5 + i * 3, 0.62, j * 3.96)
			pipe(tyre, tyre + Vector3.BACK * j * 0.58, 1.03, INK)
			pipe(tyre + Vector3.BACK * j * 0.5, tyre + Vector3.BACK * j * 0.63, 0.48, STEEL)
			box(house + Vector3(-3.61 + i * 1.44, 3.48, j * 3.3), Vector3(0.14, 1.71, 0.16), WHITE)
		var stack := p + Vector3(direction * -3, 2.4, j * 2.44)
		pipe(stack, stack + Vector3.UP * 5, 0.79, ORANGE)
		pipe(stack + Vector3.UP * 5, stack + Vector3.UP * 6, 0.82, INK)
	var drum := p + Vector3(-direction * 6.4, 3.5, 0)
	pipe(drum + Vector3.FORWARD * 2, drum + Vector3.BACK * 2, 1.2, STEEL)
	_ensign(parent, house + Vector3.UP * 4.63, 5.1, 3.2)
	finish(parent, false)

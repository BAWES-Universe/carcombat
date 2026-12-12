extends "res://scripts/world/coastal_kit.gd"

## Cut and cover motorway, old service canopy, and a shuttered workshop.
## Only collision bodies are separate. Facings and painted trim are instanced.
const SIGNS := preload("res://scripts/world/kuwait_signs.gd")
const CREAM := Color("e3c9a1")
const TAN := Color("a47954")
const GREEN := Color("006c5c")
const BLACK := Color("282426")
const TILE := Color("296388")
const ROAD := preload("res://scripts/shaders/mutla_tarmac.gdshader")
var tarmac := ShaderMaterial.new()


func _init() -> void:
	super()
	tarmac.shader = ROAD
	tarmac.set_shader_parameter("concrete", COARSE)
	tarmac.set_shader_parameter("sand", preload("res://assets/textures/sand/diffuse.jpg"))
	tarmac.set_shader_parameter("grain", GRAIN)


func build(parent: Node3D, map_seed: int, ground: Callable) -> void:
	rng.seed = map_seed
	_flyover(parent)
	_canopy(parent)
	_kickers(parent)
	preload("res://scripts/world/mutla_foothills.gd").new().build(parent, map_seed, ground)
	finish(parent)


func _block(parent: Node3D, p: Vector3, size: Vector3, col: Color, id: String) -> void:
	var body := StaticBody3D.new()
	body.name = id
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.position = p
	parent.add_child(body)
	box(p, size, col)


func _flyover(parent: Node3D) -> void:
	# Slab meets the plateau at x=-26 and x=48. Both slope starts are flush.
	var deck := ArenaKit.box_body(parent, "Route80", Vector3(11, 7.0, 0), Vector3(74, 1.03, 28), tarmac)
	deck.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# Concrete soffit masks the asphalt on the underside of the deck slab.
	box(Vector3(11, 6.47, 0), Vector3(73.95, 0.12, 27.96), TAN)
	for pier in [-20, 16, 41]:
		var x := float(pier)
		_block(parent, Vector3(x, 1.35, 0), Vector3(4.0, 10.3, 28.0), TAN, "Abutment")
		# Glazed blue lower courses, expansion joints and light strips
		# distinguish the service channel from the main road.
		for side in [-1, 1]:
			var blue := TILE if x < 0 or x == 16 and side < 0 else RUST
			var edge_x: float = x + 2.04 * side
			box(Vector3(edge_x, 0, 0), Vector3(0.12, 3.1, 28), blue)
			box(Vector3(edge_x, 1.62, 0), Vector3(0.12, 0.16, 28), CREAM)
			for j in 7:
				var centre := Vector3(edge_x, 3.57, j * 4.0 - 12)
				box(centre, Vector3(0.13, 3.63, 0.16), BLACK)
				box(centre + Vector3(0.1 * side, 0.97, 0), Vector3(0.18, 0.43, 3.6), BLACK)
				box(
					centre + Vector3(0.18 * side, 0.97, 0),
					Vector3(0.13, 0.19, 3.2),
					LIGHT if blue == RUST else WHITE,
					Basis.IDENTITY,
					true
				)
				box(centre + Vector3(0.06 * side, -2.8, 0), Vector3(0.11, 0.23, 1.54), WHITE)
		for edge in [-1, 1]:
			box(Vector3(x, 6, 14.11 * edge), Vector3(5.3, 0.95, 0.28), CREAM)
			box(Vector3(x, 2.25, 14.16 * edge), Vector3(4.22, 6.5, 0.34), CREAM)
			for i in 10:
				var pos := Vector3(x - 1.74 + i * 0.386, 2.34, edge * 14.35)
				box(pos, Vector3(0.17, 6.3, 0.09), TAN)
			for side in [-1, 1]:
				var p := Vector3(x + 1.76 * side, 2.8, 14.46 * edge)
				box(p, Vector3(0.59, 5.56, 0.32), BLACK)
				for j in 8:
					box(
						p + Vector3(0, -2.36 + j * 0.67, 0.17 * edge),
						Vector3(0.7, 0.32, 0.045),
						CITRUS,
						Basis(Vector3.BACK, 0.55 * side),
						true
					)
	for face in [-1, 1]:
		var z: float = 14.0 * face
		# Expansion joints, edge reflectors and a stripe of woven al-sadu.
		box(Vector3(11, 6.75, z), Vector3(74, 1.38, 0.24), CREAM)
		box(Vector3(11, 6.76, z + 0.14 * face), Vector3(74, 0.68, 0.12), RUST)
		for i in 37:
			var x := i * 2.0 - 25.0
			box(Vector3(x, 6.76, z + 0.21 * face), Vector3(0.48, 0.48, 0.032), WHITE, Basis(Vector3.BACK, PI * 0.25))
			box(Vector3(x, 6.76, z + 0.24 * face), Vector3(0.23, 0.23, 0.04), BLACK, Basis(Vector3.BACK, PI * 0.25))
			for side in [-1, 1]:
				box(
					Vector3(x + side * 0.57, 6.76, z + 0.21 * face),
					Vector3(0.17, 0.61, 0.038),
					BLACK,
					Basis(Vector3.BACK, 0.58 * side)
				)
			box(
				Vector3(x, 7.44, z + 0.16 * face),
				Vector3(0.53, 0.09, 0.08),
				LIGHT if i % 2 else WHITE,
				Basis.IDENTITY,
				true
			)
		for x in [-11, 11, 22, 35]:
			for i in 3:
				var p := Vector3(x, 5.94, face * (2.5 + i * 4.4))
				box(p, Vector3(0.78, 0.24, 2.14), STEEL)
				box(
					p + Vector3.DOWN * 0.14, Vector3(0.55, 0.08, 1.84), WHITE if x < 12 else LIGHT, Basis.IDENTITY, true
				)
		_overhead(parent, face)
	# Recessed I-girders have no collision. The ceiling edge remains visible at speed.
	for i in range(-12, 13, 4):
		box(Vector3(11, 6.15, i), Vector3(69, 0.68, 0.26), STEEL)
		box(Vector3(11, 5.82, i), Vector3(69, 0.16, 0.85), TAN)
	for x in [0, 28]:
		var light := OmniLight3D.new()
		light.light_color = Color("98d7ff") if x == 0 else Color("ffac56")
		light.light_energy = 3.9
		light.position = Vector3(x, 3.7, 0)
		light.omni_range = 16.0
		light.distance_fade_enabled = true
		light.distance_fade_begin = 40.0
		light.distance_fade_length = 14.0
		parent.add_child(light)


func _overhead(parent: Node3D, face: int) -> void:
	var z := 14.42 * face
	var yaw := 0.0 if face == 1 else PI
	var label := "ABDALI" if face == 1 else "AL JAHRA"
	# Two high-contrast turn boards suspended on the bridge fascia.
	box(Vector3(0, 5.34, z), Vector3(18.0, 2.85, 0.21), WHITE)
	box(Vector3(0, 5.34, z + 0.113 * face), Vector3(17.74, 2.56, 0.063), GREEN)
	var arabic := SIGNS.ABDALI if face == 1 else SIGNS.JAHRA
	SIGNS.paint(self, arabic, Vector3(-1.45 * face, 5.87, z + 0.209 * face), yaw, Vector2(5.84, 1.24), WHITE)
	lettering(parent, label, Vector3(-1.45 * face, 4.73, z + 0.17 * face), yaw, 1.39, WHITE)
	box(Vector3(5.22 * face, 5.34, z + 0.15 * face), Vector3(3.04, 2.25, 0.08), TILE)
	lettering(parent, "80", Vector3(5.22 * face, 5.34, z + 0.21 * face), yaw, 1.97, Color.WHITE)
	for s in [-1, 1]:
		var p := Vector3(7.61 * s, 5.33, z + 0.17 * face)
		box(p, Vector3(0.18, 1.51, 0.04), WHITE, Basis.IDENTITY, true)
		for d in [-1, 1]:
			box(p + Vector3(d * 0.22, 0.47, 0), Vector3(0.17, 0.79, 0.05), WHITE, Basis(Vector3.BACK, 0.72 * d), true)
	# Galvanised ribs and mounting brackets on the back of each sign.
	for y in [4.5, 6.2]:
		box(Vector3(0, y, z - 0.2 * face), Vector3(17.91, 0.16, 0.22), STEEL)
	for x in [-7.5, -2.5, 2.5, 7.5]:
		box(Vector3(x, 5.7, z - 0.34 * face), Vector3(0.18, 3.0, 0.22), STEEL)
		strut(Vector3(x, 4.5, z - 0.35 * face), Vector3(x, 6.1, z - 2.5 * face), 0.14, STEEL)
	# Yellow clearance markings hanging on the inner portal.
	for i in 20:
		var p := Vector3(18.62 + i, 5.3, z)
		box(p, Vector3(1.02, 0.53, 0.12), BLACK)
		box(p + Vector3(0, 0, 0.07 * face), Vector3(0.42, 0.64, 0.06), CITRUS, Basis(Vector3.BACK, -0.54))


func gate(parent: Node3D, x: float) -> Destructible:
	# One entrance is always open. The south shortcut becomes a second lane.
	var d := Destructible.new()
	d.name = "ServiceGate"
	d.position = Vector3(x, 0, 13)
	d.max_hp = 2
	d.blast_radius = 15
	d.catch_radius = 9.6
	d.weapon_name = "Service Gate"
	d.respawn_s = 45
	var g := Node3D.new()
	g.name = "Door"
	d.add_child(g)
	d.intact = g
	_block(g, Vector3(0.5, 3, 0), Vector3(21.0, 6.1, 0.54), RUST, "Shutter")
	for i in 26:
		var y := 0.15 + i * 0.224
		box(Vector3(0.5, y, 0.285), Vector3(20.88, 0.119, 0.085), TAN)
	for s in [-1, 1]:
		for i in 3:
			var p := Vector3(s * (2.55 + 1.55 * i), 2.76, 0.38)
			for side in [-1, 1]:
				box(
					p + Vector3(0, side * 0.91, 0),
					Vector3(1.02, 2.85, 0.13),
					BLACK,
					Basis(Vector3.BACK, side * s * -0.69)
				)
				box(
					p + Vector3(0, side * 0.91, 0.072),
					Vector3(0.63, 2.55, 0.084),
					LIGHT,
					Basis(Vector3.BACK, side * s * -0.69),
					true
				)
		box(Vector3(s * 7.78, 3, 0.43), Vector3(0.36, 5.98, 0.18), BLACK)
		box(Vector3(s * 8.41, 3, 0.46), Vector3(0.6, 1.72, 0.26), RED, Basis.IDENTITY, true)
		box(Vector3(0.5, 2.8 + s * 2.22, 0.4), Vector3(20.88, 0.31, 0.13), BLACK)
	lettering(g, "2", Vector3(0, 2.74, 0.5), 0.0, 2.63, WHITE)
	finish(g)
	var broken := Node3D.new()
	broken.name = "Open"
	d.wreck = broken
	for i in 31:
		var x0 := i * 0.641 - 9.4
		var len := rng.randf_range(0.21, 1.42)
		box(
			Vector3(x0, 6.3 - len * 0.5, 0.0),
			Vector3(0.64, len, 0.38),
			RUST.darkened(rng.randf() * 0.9),
			Basis(Vector3.RIGHT, rng.randf_range(-0.61, 0.5))
		)
	for s in [-1, 1]:
		box(Vector3(s * 8.4, 4.56, 0), Vector3(0.68, 1.35, 0.26), Color("42e69b"), Basis.IDENTITY, true)
	finish(broken)
	parent.add_child(d)
	return d


func _kickers(parent: Node3D) -> void:
	# Opposed ramps jump across the two approaches to the underpass.
	for s in [-1, 1]:
		var p := Vector3(-s * 18, 0, s * 64)
		Junkyard._ramp(parent, p, -90 * s, 20.0, 12.0, 4.0)
		var pitch := Basis(Vector3.UP, -PI * 0.5 * s) * Basis(Vector3.RIGHT, atan2(4.0, 20.0))
		var origin := p + Vector3.UP * 2.05
		for side in [-1, 1]:
			box(origin + pitch * Vector3(5.45 * side, 0.26, 0), Vector3(0.88, 0.04, 20.3), BLACK, pitch)
			for i in 12:
				box(
					origin + pitch * Vector3(5.45 * side, 0.29, 9.4 - i * 1.7),
					Vector3(0.49, 0.034, 1.04),
					LIGHT,
					pitch,
					true
				)
			for i in 4:
				var k := Vector3(1.82 * side, 0.29, 7 - i * 4.5)
				box(origin + pitch * k, Vector3(4.68, 0.05, 1.29), BLACK, pitch * Basis(Vector3.UP, -0.53 * side))
				box(
					origin + pitch * (k + Vector3.UP * 0.046),
					Vector3(4.31, 0.03, 0.73),
					CITRUS,
					pitch * Basis(Vector3.UP, -0.53 * side),
					true
				)


func _canopy(parent: Node3D) -> void:
	# A drive-through service island on the plateau.
	for dx in [-1, 1]:
		for dz in [-1, 1]:
			var pos := Vector3(-38 + dx * 10, 10.74, dz * 11)
			_block(parent, pos, Vector3(1.27, 6.66, 1.3), CREAM, "CanopyLeg")
			box(pos + Vector3.DOWN * 2.5, Vector3(1.32, 1.5, 1.38), TILE)
			box(pos + Vector3.UP * 2.46, Vector3(1.78, 0.54, 1.79), RUST)
			for d in [-1, 1]:
				strut(pos + Vector3.UP * 1.45, pos + Vector3(d * 2.6, 3.38, 0), 0.29, TAN)
				strut(pos + Vector3.UP * 1.45, pos + Vector3(0, 3.38, d * 2.6), 0.29, TAN)
	_block(parent, Vector3(-38, 14.23, 0), Vector3(27.2, 0.63, 29.6), TAN, "Canopy")
	box(Vector3(-38, 14.51, 0), Vector3(27.59, 0.94, 29.92), TILE)
	box(Vector3(-38, 14.84, 0), Vector3(27.65, 0.16, 29.97), LIGHT, Basis.IDENTITY, true)
	for s in [-1, 1]:
		var anchor := Vector3(-38, 14.62, s * 14.96)
		for k in range(-12, 13):
			if abs(k) > 6:
				box(
					anchor + Vector3(k, -0.06, 0),
					Vector3(0.45, 0.56, 0.12),
					WHITE if abs(k) % 2 == 0 else RUST,
					Basis(Vector3.BACK, signi(k) * 0.53)
				)
		# Cantilevered roof truss and rain channel at each end.
		for dx in [-1, 1]:
			var rim := anchor + Vector3(dx * 10, -1.17, -1.3 * s)
			box(rim, Vector3(6.5, 0.18, 0.18), STEEL)
			for k in range(6):
				strut(rim + Vector3(k - 3, 0, 0), rim + Vector3(k - 2, 0.62, 0), 0.13, TILE)
			box(Vector3(-38 + dx * 10.64, 10.9, s * 11.62), Vector3(0.28, 6.81, 0.28), BRASS)
		box(Vector3(-38, 14.68, s * 14.96), Vector3(12, 2.33, 0.24), CREAM)
		lettering(parent, "MUTLA", Vector3(-38, 14.74, s * 15.15), 0.0 if s == 1 else PI, 2.26, RED)
		for k in 7:
			box(Vector3(-38 + 4 * k - 12, 13.78, s * 8), Vector3(1.8, 0.15, 0.55), WHITE, Basis.IDENTITY, true)

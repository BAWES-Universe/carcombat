extends Node
class_name Junkyard

## Builds the Kuwait desert junkyard arena in code: sand ground, container ring,
## tire stacks, oil drums, concrete barriers, wreck piles, distant dunes.

const CONTAINER := Vector3(2.44, 2.59, 6.06)

static func build(parent: Node3D, seed_value: int = 1234) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_ground(parent)
	_ring(parent, rng)
	_landmarks(parent)
	_ramps(parent)
	_scatter(parent, rng)
	_dunes(parent, rng)
	# Visual-only dressing (no collision): pad, fence, floodlights, tyre walls, drifts, sign.
	ArenaDressing.build(parent, rng, _sand_mat(),
		_pbr("concrete", Vector3(1.0, 1.0, 1.0), true, Color(0.85, 0.82, 0.76), 1.0))


static func _mat(color: Color, roughness: float = 0.9, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


static func _pbr(label: String, uv_scale: Vector3, triplanar: bool = false,
		tint: Color = Color.WHITE, rough_mult: float = 1.0) -> StandardMaterial3D:
	# CC0 PBR sets from Poly Haven (albedo + roughness + normal + AO) at assets/textures/<label>/.
	var m := StandardMaterial3D.new()
	var base := "res://assets/textures/%s/" % label
	if ResourceLoader.exists(base + "diffuse.jpg"):
		m.albedo_texture = load(base + "diffuse.jpg")
	if ResourceLoader.exists(base + "rough.jpg"):
		m.roughness_texture = load(base + "rough.jpg")
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if ResourceLoader.exists(base + "normal.jpg"):
		m.normal_enabled = true
		m.normal_texture = load(base + "normal.jpg")
		m.normal_scale = 0.35
	if ResourceLoader.exists(base + "ao.jpg"):
		m.ao_enabled = true
		m.ao_texture = load(base + "ao.jpg")
		m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.albedo_color = tint
	m.roughness = rough_mult
	m.uv1_scale = uv_scale
	m.uv1_triplanar = triplanar
	# Anisotropic filtering: triplanar normals aliased badly at grazing angles without it.
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


static func _brighten(c: Color, mul: float) -> Color:
	return Color(minf(c.r * mul, 1.0), minf(c.g * mul, 1.0), minf(c.b * mul, 1.0), c.a)


static func _sand_mat() -> StandardMaterial3D:
	return _pbr("sand", Vector3(240.0, 240.0, 1.0), false, Color(1.0, 0.76, 0.52), 1.0)


static func _model(parent: Node3D, id: String, pos: Vector3, yaw_deg: float,
		target_height: float) -> Node3D:
	# Loads a CC0 glTF prop, scales it by its measured bounds, and puts its base on the ground.
	var path := "res://assets/models/%s/%s.gltf" % [id, id]
	if not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = load(path)
	var node: Node3D = packed.instantiate()
	add_holder(parent, node, pos, yaw_deg, target_height)
	return node


static func add_holder(parent: Node3D, node: Node3D, pos: Vector3, yaw_deg: float,
		target_height: float) -> void:
	var aabb := AABB()
	var first := true
	for mi in _mesh_instances(node):
		var b: AABB = mi.mesh.get_aabb()
		var t: Transform3D = mi.transform
		var world: AABB = t * b
		aabb = world if first else aabb.merge(world)
		first = false
	var s := 1.0
	if not first and aabb.size.y > 0.001:
		s = target_height / aabb.size.y
	node.scale = Vector3.ONE * s
	var holder := Node3D.new()
	holder.position = pos + Vector3(0.0, -aabb.position.y * s, 0.0)
	holder.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	holder.add_child(node)
	parent.add_child(holder)


static func _mesh_instances(node: Node) -> Array:
	var out: Array = []
	if node is MeshInstance3D and node.mesh != null:
		out.append(node)
	for c in node.get_children():
		out.append_array(_mesh_instances(c))
	return out


static func _ground(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1200.0, 0.6, 1200.0)
	mesh.mesh = box
	mesh.material_override = _sand_mat()
	mesh.position = Vector3(0.0, -0.3, 0.0)
	body.add_child(mesh)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1200.0, 0.6, 1200.0)
	cs.shape = shape
	cs.position = Vector3(0.0, -0.3, 0.0)
	body.add_child(cs)
	parent.add_child(body)


static func _container(parent: Node3D, pos: Vector3, yaw_deg: float, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	var mesh := MeshInstance3D.new()
	# Issue #2: real corrugation in one ArrayMesh (one draw call), collider stays a box.
	mesh.mesh = ArenaMesh.container(CONTAINER, 12)
	mesh.material_override = _container_mat(color)
	body.add_child(mesh)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = CONTAINER
	cs.shape = shape
	body.add_child(cs)
	parent.add_child(body)


static var _cmats := {}
static func _container_mat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _cmats.has(key):
		var m := _pbr("rust_iron", Vector3(0.45, 0.45, 0.45), true, _brighten(color, 1.9), 0.95)
		m.normal_scale = 0.5
		_cmats[key] = m
	return _cmats[key]


static func _ring(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var colors := [
		Color(0.44, 0.17, 0.07),
		Color(0.10, 0.21, 0.33),
		Color(0.20, 0.24, 0.12),
		Color(0.40, 0.28, 0.12),
		Color(0.22, 0.22, 0.23),
	]
	var ring := Node3D.new()
	ring.name = "ContainerRing"
	parent.add_child(ring)
	var count := 22
	for i in count:
		var a := TAU * float(i) / float(count)
		var r := 56.0 + rng.randf_range(-3.0, 3.0)
		var pos := Vector3(cos(a) * r, CONTAINER.y * 0.5, sin(a) * r)
		var yaw := rad_to_deg(a) + 90.0 + rng.randf_range(-8.0, 8.0)
		_container(ring, pos, yaw, colors[rng.randi() % colors.size()])
		if rng.randf() < 0.35:
			var stack := pos + Vector3(0.0, CONTAINER.y, 0.0)
			_container(ring, stack, yaw + rng.randf_range(-6.0, 6.0), colors[rng.randi() % colors.size()])


static func _tire_stack(parent: Node3D, pos: Vector3) -> void:
	# Real CC0 tyre models, stacked, with one cheap cylinder collider for all three.
	var body := StaticBody3D.new()
	body.position = pos
	for i in 3:
		var tyre := _model(body, "old_tyre", Vector3(0.0, float(i) * 0.30, 0.0), float(i) * 37.0, 0.34)
		if tyre == null:
			var mesh := MeshInstance3D.new()
			var torus := TorusMesh.new()
			torus.inner_radius = 0.36
			torus.outer_radius = 0.62
			mesh.mesh = torus
			mesh.material_override = _mat(Color(0.09, 0.09, 0.10), 0.95)
			mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			mesh.position = Vector3(0.0, 0.16 + float(i) * 0.32, 0.0)
			body.add_child(mesh)
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.60
	cyl.height = 0.90
	cs.shape = cyl
	cs.position = Vector3(0.0, 0.45, 0.0)
	body.add_child(cs)
	parent.add_child(body)


static func _drum(parent: Node3D, pos: Vector3, burning: bool = false) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var barrel := _model(body, "barrel_03", Vector3.ZERO, pos.x * 7.0, 0.92)
	if barrel == null:
		var mesh := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.30
		cyl.bottom_radius = 0.30
		cyl.height = 0.88
		mesh.mesh = cyl
		mesh.material_override = _mat(Color(0.38, 0.30, 0.16), 0.72, 0.4)
		mesh.position = Vector3(0.0, 0.44, 0.0)
		body.add_child(mesh)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.31
	shape.height = 0.90
	cs.shape = shape
	cs.position = Vector3(0.0, 0.45, 0.0)
	body.add_child(cs)
	if burning:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.52, 0.18)
		light.light_energy = 2.2
		light.omni_range = 6.0
		light.position = Vector3(0.0, 1.2, 0.0)
		body.add_child(light)
	parent.add_child(body)


static func _clutter(parent: Node3D, kind: String, pos: Vector3, yaw_deg: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var heights := {"wooden_crate_01": 0.55, "metal_jerrycan": 0.48, "portable_generator": 0.62, "rusted_wheel_rim_01": 0.62}
	var h: float = heights.get(kind, 0.55)
	var node := _model(body, kind, Vector3.ZERO, yaw_deg, h)
	if node == null:
		body.queue_free()
		return
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(h * 1.1, h, h * 0.8)
	cs.shape = shape
	cs.position = Vector3(0.0, h * 0.5, 0.0)
	body.add_child(cs)
	parent.add_child(body)


static func _barrier(parent: Node3D, pos: Vector3, yaw_deg: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	var size := Vector3(0.62, 0.85, 2.2)
	var mesh := MeshInstance3D.new()
	mesh.mesh = ArenaMesh.jersey(size.z)
	mesh.material_override = _pbr("concrete", Vector3(0.8, 0.8, 0.8), true, Color(0.88, 0.86, 0.80), 1.0)
	body.add_child(mesh)
	var stripe := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(0.2, 0.12, size.z + 0.01)
	stripe.mesh = sb
	stripe.material_override = _mat(Color(0.85, 0.12, 0.06), 0.7)
	stripe.position = Vector3(0.0, 0.76, 0.0)
	body.add_child(stripe)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = Vector3(0.0, size.y * 0.5, 0.0)
	body.add_child(cs)
	parent.add_child(body)


static func _wreck(parent: Node3D, pos: Vector3, yaw_deg: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	if ResourceLoader.exists("res://assets/models/car_hero/car_hero_body.glb"):
		var burnt := _pbr("rust_iron", Vector3(0.6, 0.6, 0.6), true, Color(0.42, 0.26, 0.18), 1.0)
		var hull: Node3D = (load("res://assets/models/car_hero/car_hero_body.glb") as PackedScene).instantiate()
		for mi in _mesh_instances(hull):
			mi.material_override = burnt
		hull.position = Vector3(0.0, 0.36, 0.0)
		hull.rotation_degrees = Vector3(3.0, 0.0, 6.0)
		body.add_child(hull)
		var cs0 := CollisionShape3D.new()
		var shape0 := BoxShape3D.new()
		shape0.size = Vector3(1.85, 1.2, 4.2)
		cs0.shape = shape0
		cs0.position = Vector3(0.0, 0.6, 0.0)
		body.add_child(cs0)
		parent.add_child(body)
		return
	var shell := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.8, 0.75, 4.1)
	shell.mesh = box
	shell.material_override = _pbr("rust_iron", Vector3(1.6, 1.0, 1.0), false, Color(0.72, 0.40, 0.26), 0.95)
	shell.position = Vector3(0.0, 0.45, 0.0)
	shell.rotation_degrees = Vector3(4.0, 0.0, 7.0)
	body.add_child(shell)
	var cabin := MeshInstance3D.new()
	var cab := BoxMesh.new()
	cab.size = Vector3(1.5, 0.5, 1.7)
	cabin.mesh = cab
	cabin.material_override = _mat(Color(0.22, 0.14, 0.10), 0.85, 0.2)
	cabin.position = Vector3(0.0, 1.0, 0.5)
	body.add_child(cabin)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.85, 1.2, 4.2)
	cs.shape = shape
	cs.position = Vector3(0.0, 0.6, 0.0)
	body.add_child(cs)
	parent.add_child(body)


static func _landmarks(parent: Node3D) -> void:
	# Composed set piece ahead of spawn (spawn faces -Z from z=+6) so the first
	# screenshot reads as a junkyard, not an empty plane.
	var g := Node3D.new()
	g.name = "Landmarks"
	parent.add_child(g)
	_container(g, Vector3(-9.0, CONTAINER.y * 0.5, -22.0), 12.0, Color(0.55, 0.24, 0.12))
	_container(g, Vector3(-9.0, CONTAINER.y * 1.5, -22.0), 26.0, Color(0.14, 0.28, 0.40))
	_container(g, Vector3(11.0, CONTAINER.y * 0.5, -26.0), -18.0, Color(0.28, 0.30, 0.19))
	_tire_stack(g, Vector3(-2.5, 0.0, -14.0))
	_tire_stack(g, Vector3(-3.4, 0.0, -16.2))
	_tire_stack(g, Vector3(3.2, 0.0, -18.5))
	_drum(g, Vector3(2.0, 0.0, -12.5), true)
	_drum(g, Vector3(2.9, 0.0, -13.4))
	_drum(g, Vector3(-6.5, 0.0, -9.0))
	_barrier(g, Vector3(6.0, 0.0, -8.0), 20.0)
	_barrier(g, Vector3(7.2, 0.0, -10.4), 20.0)
	_wreck(g, Vector3(-12.0, 0.0, -14.0), 34.0)
	_wreck(g, Vector3(14.0, 0.0, -6.0), -62.0)
	_clutter(g, "portable_generator", Vector3(-13.0, 0.0, -12.0), 20.0)
	_clutter(g, "wooden_crate_01", Vector3(12.0, 0.0, -9.0), -15.0)
	_clutter(g, "wooden_crate_01", Vector3(12.6, 0.0, -10.4), 32.0)
	_clutter(g, "metal_jerrycan", Vector3(-11.5, 0.0, -18.0), 70.0)
	_corridor(g)


static func _corridor(parent: Node3D) -> void:
	# Thin, wide gate: props sit outside a clear 20 m lane so you can experiment down the
	# middle without clipping something every second.
	var g := Node3D.new()
	g.name = "Corridor"
	parent.add_child(g)
	for side in [-1.0, 1.0]:
		_container(g, Vector3(15.0 * side, CONTAINER.y * 0.5, -30.0), 10.0 * side, Color(0.10, 0.21, 0.33))
		_container(g, Vector3(15.0 * side, CONTAINER.y * 1.5, -30.0), 18.0 * side, Color(0.40, 0.28, 0.12))
		_container(g, Vector3(19.0 * side, CONTAINER.y * 0.5, -46.0), -8.0 * side, Color(0.44, 0.17, 0.07))
		_tire_stack(g, Vector3(12.5 * side, 0.0, -16.0))
		_drum(g, Vector3(11.5 * side, 0.0, -22.0))
		_barrier(g, Vector3(11.0 * side, 0.0, -36.0), 14.0 * side)
		_wreck(g, Vector3(14.0 * side, 0.0, -40.0), 25.0 * side)


static func _ramp(parent: Node3D, pos: Vector3, yaw_deg: float, length: float, width: float, rise: float) -> void:
	# An inclined box: rotating +X raises the -Z (far) end, so a ramp yawed 0 launches a car
	# that drives toward -Z. Long and shallow beats steep and short — steep ramps catch the
	# chassis on the lip instead of launching it.
	var body := StaticBody3D.new()
	body.position = pos + Vector3(0.0, rise * 0.5 + 0.05, 0.0)
	body.rotation_degrees = Vector3(rad_to_deg(atan2(rise, length)), yaw_deg, 0.0)

	var thick := 0.5
	var size := Vector3(width, thick, sqrt(length * length + rise * rise))
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _pbr("concrete", Vector3(2.5, 2.5, 2.5), false, Color(0.70, 0.66, 0.58), 0.95)
	body.add_child(mesh)

	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)

	# Rust-striped lip so the launch edge is readable at speed.
	var lip := MeshInstance3D.new()
	var lip_box := BoxMesh.new()
	lip_box.size = Vector3(width, 0.18, 0.9)
	lip.mesh = lip_box
	lip.material_override = _hazard_mat()
	lip.position = Vector3(0.0, thick * 0.5, -size.z * 0.5 + 0.45)
	body.add_child(lip)

	parent.add_child(body)
	# Solid wedge under the slab so ramps read as earthworks, not floating plates. It also has
	# collision: with a visual-only wedge, cars (and bots) drove into the hollow under the slab
	# and wedged there for 30 s. The wedge top sits 0.25 m under the slab, so wheels still ride
	# the slab and launches are unchanged.
	var under_body := StaticBody3D.new()
	under_body.name = "RampWedge"
	under_body.position = pos
	under_body.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	var under := MeshInstance3D.new()
	under.mesh = ArenaMesh.wedge(width * 0.97, length * 0.98, maxf(rise - 0.25, 0.1))
	under.material_override = _pbr("concrete", Vector3(0.5, 0.5, 0.5), true, Color(0.62, 0.56, 0.48), 1.0)
	under_body.add_child(under)
	var ucs := CollisionShape3D.new()
	ucs.shape = under.mesh.create_convex_shape()
	under_body.add_child(ucs)
	parent.add_child(under_body)


static var _hazard: StandardMaterial3D
static func _hazard_mat() -> StandardMaterial3D:
	if _hazard:
		return _hazard
	var img := Image.create(64, 8, false, Image.FORMAT_RGB8)
	for x in 64:
		for y in 8:
			var on := ((x + y * 2) / 8) % 2 == 0
			img.set_pixel(x, y, Color(0.95, 0.70, 0.05) if on else Color(0.05, 0.05, 0.05))
	_hazard = StandardMaterial3D.new()
	_hazard.albedo_texture = ImageTexture.create_from_image(img)
	_hazard.uv1_scale = Vector3(3.0, 1.0, 1.0)
	_hazard.roughness = 0.6
	return _hazard


static func _ramps(parent: Node3D) -> void:
	var g := Node3D.new()
	g.name = "Ramps"
	parent.add_child(g)
	# Straight-ahead kicker down the spawn lane, then a mirrored pair for figure-8 jumps.
	_ramp(g, Vector3(0.0, 0.0, -52.0), 0.0, 16.0, 12.0, 2.8)
	_ramp(g, Vector3(-26.0, 0.0, -14.0), 34.0, 13.0, 9.0, 2.2)
	_ramp(g, Vector3(26.0, 0.0, -14.0), -34.0, 13.0, 9.0, 2.2)
	# Low approach ramp behind spawn so reversing into a jump is possible.
	_ramp(g, Vector3(0.0, 0.0, 30.0), 180.0, 13.0, 11.0, 1.9)


static func _scatter(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var g := Node3D.new()
	g.name = "Scatter"
	parent.add_child(g)
	var placed := 0
	var tries := 0
	while placed < 16 and tries < 300:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(34.0, 54.0)
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		if p.length() < 30.0:
			continue
		var roll := rng.randf()
		if roll < 0.26:
			_tire_stack(g, p)
		elif roll < 0.5:
			_drum(g, p, rng.randf() < 0.12)
		elif roll < 0.62:
			_barrier(g, p, rng.randf() * 180.0)
		elif roll < 0.78:
			_clutter(g, "wooden_crate_01", p, rng.randf() * 360.0)
		elif roll < 0.88:
			_clutter(g, "metal_jerrycan", p, rng.randf() * 360.0)
		elif roll < 0.95:
			_clutter(g, "portable_generator", p, rng.randf() * 360.0)
		else:
			_wreck(g, p, rng.randf() * 360.0)
		placed += 1


static func _dunes(parent: Node3D, rng: RandomNumberGenerator) -> void:
	# Rounded crests, half-buried, far out. Boxes read as flat plates on the horizon at
	# this angle; scaled spheres read as dunes.
	var g := Node3D.new()
	g.name = "Dunes"
	parent.add_child(g)
	var mat := _mat(Color(0.48, 0.38, 0.25), 1.0)
	for i in 34:
		var a := TAU * float(i) / 34.0 + rng.randf_range(-0.09, 0.09)
		var r := rng.randf_range(210.0, 460.0)
		var mesh := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		var rad := rng.randf_range(45.0, 115.0)
		sphere.radius = rad
		sphere.height = rad * 2.0
		sphere.radial_segments = 10
		sphere.rings = 6
		mesh.mesh = sphere
		mesh.material_override = mat
		var yscale := rng.randf_range(0.10, 0.22)
		mesh.scale = Vector3(1.0, yscale, rng.randf_range(0.6, 1.1))
		mesh.position = Vector3(cos(a) * r, -rad * yscale * 0.45, sin(a) * r)
		g.add_child(mesh)
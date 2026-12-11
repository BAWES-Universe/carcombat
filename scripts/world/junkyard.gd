extends Node
class_name Junkyard

## Builds the Kuwait desert junkyard arena in code.
##
## Arena v2 (#23), laid out for speed and for fighting over pickups (Twisted Metal style):
##  - THE CROWN: a raised 16 x 16 m concrete platform in the centre, 4 ramps (N/E/S/W). The power
##    missile sits on top: the most exposed spot on the map holds the best weapon.
##  - Inner cover: 4 container + barrier pieces on the diagonals (r~30), so the cardinal lanes
##    from the ramps stay open and the centre has something to break line of sight.
##  - Six container islands at r~62 with wide gaps (the old closed ring + tyre walls are gone),
##    a perimeter loop lane from r~68 to the wall at 98, and two tangential jump ramps on it.
##  - The north kicker lane (Crown -> kicker -> outer loop) is one flowing line.
##  - The south sector (60-125 deg) is a deliberately open floor (also where the tools test).
## Angles below are degrees on the XZ plane: position = (cos a, 0, sin a) * r, so 90 = +Z (south
## of the start), 270 = -Z (north, towards the arena sign).

const CONTAINER := Vector3(2.44, 2.59, 6.06)

const CROWN_HALF := 8.0          ## half-size of the central platform
const CROWN_H := 2.6             ## platform top height (matches the ramp lip)
const CROWN_RAMP_LEN := 12.0
const CROWN_RAMP_RISE := 2.3
const CROWN_RAMP_W := 9.0
## Outer ring of container islands: [angle_deg, radius, stacked(0..2), yaw offset]
const ISLANDS := [[35.0, 62.0, 1, 0.0], [145.0, 62.0, 2, 0.0], [185.0, 63.0, 0, 0.0],
	[235.0, 62.0, 1, 0.0], [287.0, 63.0, 0, 0.0], [345.0, 62.0, 1, 0.0]]
## Tangential jump ramps on the outer loop: [angle_deg, radius] (launch counter-clockwise).
const LOOP_JUMPS := [[200.0, 82.0], [320.0, 82.0]]
## Tyre walls (visual + one collider each), beside the islands: [angle_deg, radius]
const TYRE_WALLS := [[43.5, 61.0], [136.5, 61.0], [193.5, 62.0], [353.5, 61.0]]
## Fixed pickup spots (#23): [kind, Vector3]. Best weapon on the most exposed spot.
const PICKUP_SPOTS := [
	["power", Vector3(0.0, CROWN_H, 0.0)],          # top of the Crown
	["homing", Vector3(30.0, 0.0, 0.0)],            # east lane, foot of the east ramp
	["freeze", Vector3(-30.0, 0.0, 0.0)],           # west lane
	["napalm", Vector3(0.0, 0.0, -30.0)],           # north lane, between Crown and kicker
	["heat", Vector3(0.0, 0.0, 34.0)],              # south lane
	["heat", Vector3(-17.0, 0.0, 29.4)],            # south-west inner
	["heat", Vector3(17.0, 0.0, -29.4)],            # north-east inner
	["mines", Vector3(-62.0, 0.0, -51.7)],          # loop: landing of the 200 deg jump
	["homing", Vector3(77.0, 0.0, -28.0)],          # loop: landing of the 320 deg jump
	["repair", Vector3(-60.6, 0.0, 42.4)],          # behind the 145 deg island (tower)
	["repair", Vector3(-19.2, 0.0, -71.5)],         # beside the kicker landing
	["shield", Vector3(60.6, 0.0, 42.4)],           # behind the 35 deg island
	["mines", Vector3(0.0, 0.0, -74.0)],            # kicker landing: jump in, grab, get out
]

static func build(parent: Node3D, seed_value: int = 1234) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_ground(parent)
	_islands(parent)
	_crown(parent)
	_inner_cover(parent)
	_ramps(parent)
	_props(parent)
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
	# North kicker (lands ~35 m on, well short of the wall), across the north lane, up and over into the loop.
	_ramp(g, Vector3(0.0, 0.0, -40.0), 0.0, 16.0, 12.0, 2.8)
	# Tangential jumps on the outer loop (launch counter-clockwise, land on a pickup).
	for j in LOOP_JUMPS:
		var a := deg_to_rad(float(j[0]))
		var p := Vector3(cos(a), 0.0, sin(a)) * float(j[1])
		_ramp(g, p, 180.0 - float(j[0]), 13.0, 9.0, 2.2)


## Central raised platform with a ramp on each side. A ramp yawed `y` raises its far end toward
## (-sin y, 0, -cos y), so it sits on the opposite side of the platform at (sin y, 0, cos y) * d.
static func _crown(parent: Node3D) -> void:
	var g := Node3D.new()
	g.name = "Crown"
	parent.add_child(g)
	var body := StaticBody3D.new()
	body.name = "CrownDeck"
	body.position = Vector3(0.0, CROWN_H * 0.5, 0.0)
	var size := Vector3(CROWN_HALF * 2.0, CROWN_H, CROWN_HALF * 2.0)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = _pbr("concrete", Vector3(0.35, 0.35, 0.35), true, Color(0.80, 0.76, 0.68), 1.0)
	body.add_child(mesh)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	# Hazard trim on the four top edges (gaps where the ramps land) and rusted steel skirts.
	var steel := _pbr("rust_iron", Vector3(0.5, 0.5, 0.5), true, Color(0.62, 0.40, 0.28), 0.95)
	for k in 4:
		var yaw := float(k) * PI * 0.5
		var out := Vector3(sin(yaw), 0.0, cos(yaw))
		var side := Vector3(cos(yaw), 0.0, -sin(yaw))
		for sgn in [-1.0, 1.0]:
			var trim := MeshInstance3D.new()
			var tb := BoxMesh.new()
			var seg := (CROWN_HALF * 2.0 - CROWN_RAMP_W) * 0.5
			tb.size = Vector3(seg, 0.14, 0.5)
			trim.mesh = tb
			trim.material_override = _hazard_mat()
			trim.position = out * (CROWN_HALF - 0.25) + side * sgn * (CROWN_RAMP_W * 0.5 + seg * 0.5) \
				+ Vector3(0.0, CROWN_H * 0.5 + 0.07, 0.0)
			trim.rotation.y = yaw
			body.add_child(trim)
		var skirt := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(CROWN_HALF * 2.0 + 0.3, CROWN_H * 0.55, 0.12)
		skirt.mesh = sb
		skirt.material_override = steel
		skirt.position = out * (CROWN_HALF + 0.06) + Vector3(0.0, -CROWN_H * 0.2, 0.0)
		skirt.rotation.y = yaw
		body.add_child(skirt)
	# Corner beacons: tall orange lamps so the Crown reads from anywhere in the arena.
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.12
			pm.bottom_radius = 0.16
			pm.height = 3.2
			pm.radial_segments = 6
			post.mesh = pm
			post.material_override = steel
			post.position = Vector3(cx * (CROWN_HALF - 0.4), CROWN_H * 0.5 + 1.6, cz * (CROWN_HALF - 0.4))
			body.add_child(post)
			var lamp := MeshInstance3D.new()
			var lm := SphereMesh.new()
			lm.radius = 0.28
			lm.height = 0.56
			lamp.mesh = lm
			var em := StandardMaterial3D.new()
			em.albedo_color = Color(1.0, 0.55, 0.12)
			em.emission_enabled = true
			em.emission = Color(1.0, 0.5, 0.1)
			em.emission_energy_multiplier = 5.0
			lamp.material_override = em
			lamp.position = post.position + Vector3(0.0, 1.7, 0.0)
			body.add_child(lamp)
	g.add_child(body)
	var d := CROWN_HALF + CROWN_RAMP_LEN * 0.5
	for k in 4:
		var yaw_deg := float(k) * 90.0
		var y := deg_to_rad(yaw_deg)
		_ramp(g, Vector3(sin(y), 0.0, cos(y)) * d, yaw_deg, CROWN_RAMP_LEN, CROWN_RAMP_W, CROWN_RAMP_RISE)


static func _islands(parent: Node3D) -> void:
	var colors := [Color(0.44, 0.17, 0.07), Color(0.10, 0.21, 0.33), Color(0.20, 0.24, 0.12),
		Color(0.40, 0.28, 0.12), Color(0.22, 0.22, 0.23)]
	var g := Node3D.new()
	g.name = "ContainerIslands"
	parent.add_child(g)
	var i := 0
	for isl in ISLANDS:
		var a := deg_to_rad(float(isl[0]))
		var r := float(isl[1])
		var stacked := int(isl[2])
		var yaw := -float(isl[0]) + float(isl[3])   # long side tangential (cover, not a wall)
		var radial := Vector3(cos(a), 0.0, sin(a))
		var p := radial * r
		# Two containers side by side (radially), the outer one a touch longer-looking via yaw.
		_container(g, p + Vector3(0.0, CONTAINER.y * 0.5, 0.0), yaw, colors[i % colors.size()])
		_container(g, p + radial * 2.6 + Vector3(0.0, CONTAINER.y * 0.5, 0.0), yaw + 4.0,
			colors[(i + 2) % colors.size()])
		for s in stacked:
			_container(g, p + radial * 1.3 + Vector3(0.0, CONTAINER.y * (1.5 + float(s)), 0.0),
				yaw - 7.0 + float(s) * 11.0, colors[(i + 1 + s) % colors.size()])
		i += 1


static func _inner_cover(parent: Node3D) -> void:
	# One container + two jersey barriers on each diagonal: breaks sightlines across the centre
	# without blocking the ramp lanes (cardinals) or the spawn points (multiples of 30 deg).
	var g := Node3D.new()
	g.name = "InnerCover"
	parent.add_child(g)
	var cols := [Color(0.55, 0.24, 0.12), Color(0.14, 0.28, 0.40), Color(0.28, 0.30, 0.19), Color(0.40, 0.28, 0.12)]
	for k in 4:
		var deg := 45.0 + 90.0 * float(k)
		var a := deg_to_rad(deg)
		var radial := Vector3(cos(a), 0.0, sin(a))
		var tang := Vector3(-sin(a), 0.0, cos(a))
		_container(g, radial * 31.0 + Vector3(0.0, CONTAINER.y * 0.5, 0.0), -deg, cols[k])
		_barrier(g, radial * 27.5 + tang * 4.5, -deg + 30.0)
		_barrier(g, radial * 27.5 - tang * 4.5, -deg - 30.0)


static func _props(parent: Node3D) -> void:
	# A handful of deliberate props tucked against cover, never in a driving line.
	var g := Node3D.new()
	g.name = "Props"
	parent.add_child(g)
	for isl in ISLANDS:
		var a := deg_to_rad(float(isl[0]))
		var radial := Vector3(cos(a), 0.0, sin(a))
		var tang := Vector3(-sin(a), 0.0, cos(a))
		var base := radial * (float(isl[1]) + 1.3)
		_drum(g, base + tang * 4.6, int(isl[0]) % 2 == 1)
		_drum(g, base + tang * 4.9 + radial * 0.8)
		_tire_stack(g, base - tang * 4.8)
	_wreck(g, Vector3(cos(deg_to_rad(165.0)), 0.0, sin(deg_to_rad(165.0))) * 64.0, 70.0)
	_wreck(g, Vector3(cos(deg_to_rad(310.0)), 0.0, sin(deg_to_rad(310.0))) * 64.0, -20.0)
	_clutter(g, "portable_generator", Vector3(cos(deg_to_rad(35.0)), 0.0, sin(deg_to_rad(35.0))) * 66.5, 20.0)
	_clutter(g, "wooden_crate_01", Vector3(cos(deg_to_rad(235.0)), 0.0, sin(deg_to_rad(235.0))) * 66.5, -15.0)


## Bot routing (#23): a goal on the Crown is reached via the nearest ramp, never by driving into
## the platform wall. Returns the point to steer at this tick (the goal itself when no detour).
static func route(pos: Vector3, goal: Vector3) -> Vector3:
	var on_deck := absf(goal.x) < CROWN_HALF + 0.5 and absf(goal.z) < CROWN_HALF + 0.5
	if not on_deck:
		return goal
	if pos.y > CROWN_H * 0.6 and absf(pos.x) < CROWN_HALF + 1.0 and absf(pos.z) < CROWN_HALF + 1.0:
		return goal   # already up there
	var best_axis := Vector3.ZERO
	var best_d := INF
	for k in 4:
		var y := deg_to_rad(float(k) * 90.0)
		var axis := Vector3(sin(y), 0.0, cos(y))
		var foot := axis * (CROWN_HALF + CROWN_RAMP_LEN + 4.0)
		var d := Vector2(pos.x - foot.x, pos.z - foot.z).length()
		if d < best_d:
			best_d = d
			best_axis = axis
	var flat := Vector3(pos.x, 0.0, pos.z)
	var along := flat.dot(best_axis)
	var lateral := (flat - best_axis * along).length()
	if lateral < CROWN_RAMP_W * 0.35 and along > CROWN_HALF - 1.0 and along < CROWN_HALF + CROWN_RAMP_LEN + 8.0:
		return best_axis * (CROWN_HALF * 0.3) + Vector3(0.0, CROWN_H, 0.0)   # lined up: climb
	return best_axis * (CROWN_HALF + CROWN_RAMP_LEN + 6.0)                     # get to the foot first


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
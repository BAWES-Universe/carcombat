extends RefCounted
class_name ArenaKit

## Shared building blocks for the TM/V8-inspired maps (flare_field, corniche, desal): solid boxes
## and cylinders, a smooth heightfield ground (hills, berms, sunken channels that the Rocket
## League-style handling can ride), simple materials and bot-route helpers. Deterministic: no
## randomness here; maps pass their own seeded RNG where they want jitter.

static func at(angle_deg: float, r: float, y := 0.0) -> Vector3:
	var a := deg_to_rad(angle_deg)
	return Vector3(cos(a) * r, y, sin(a) * r)


static func mat(col: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m


static func glow(col: Color, energy := 3.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


static func mesh_box(parent: Node3D, pos: Vector3, size: Vector3, m: Material, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


static func mesh_cyl(parent: Node3D, base: Vector3, r_top: float, r_bot: float, h: float, m: Material, segs := 20) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	mi.mesh = cm
	mi.material_override = m
	mi.position = base + Vector3(0.0, h * 0.5, 0.0)
	parent.add_child(mi)
	return mi


## Solid box on collision layer 1. `pos` is the box centre.
static func box_body(parent: Node3D, body_name: String, pos: Vector3, size: Vector3, m: Material,
		rot_deg := Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = pos
	body.rotation_degrees = rot_deg
	mesh_box(body, Vector3.ZERO, size, m)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
	return body


## Solid upright cylinder standing on `base`.
static func cyl_body(parent: Node3D, body_name: String, base: Vector3, radius: float, height: float,
		m: Material, segs := 24) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = base
	mesh_cyl(body, Vector3.ZERO, radius, radius, height, m, segs)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(cs)
	parent.add_child(body)
	return body


## Smooth terrain from a height function h(x, z) over [-half, half]^2 with `cell` metre spacing:
## a HeightMapShape3D collider plus a matching mesh, in one StaticBody3D named "Ground" (map_test
## treats Ground as floor, not as an obstacle). Flat boxes fill the world outside the square.
static func heightfield(parent: Node3D, half: float, cell: float, height_fn: Callable, m: Material,
		outer_mat: Material = null) -> StaticBody3D:
	var n := int(round(half * 2.0 / cell)) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for iz in n:
		for ix in n:
			var x := -half + ix * cell
			var z := -half + iz * cell
			heights[iz * n + ix] = float(height_fn.call(x, z))
	var body := StaticBody3D.new()
	body.name = "Ground"
	# Collision: the shape is 1 unit per cell, so scale the node uniformly by `cell` and store
	# heights divided by `cell`.
	var hs := HeightMapShape3D.new()
	hs.map_width = n
	hs.map_depth = n
	var scaled := PackedFloat32Array()
	scaled.resize(n * n)
	for i in n * n:
		scaled[i] = heights[i] / cell
	hs.map_data = scaled
	var cs := CollisionShape3D.new()
	cs.shape = hs
	cs.scale = Vector3(cell, cell, cell)
	body.add_child(cs)
	# Mesh with smooth normals from central differences.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz in n:
		for ix in n:
			var h := heights[iz * n + ix]
			var hl := heights[iz * n + maxi(ix - 1, 0)]
			var hr := heights[iz * n + mini(ix + 1, n - 1)]
			var hd := heights[maxi(iz - 1, 0) * n + ix]
			var hu := heights[mini(iz + 1, n - 1) * n + ix]
			st.set_normal(Vector3(hl - hr, 2.0 * cell, hd - hu).normalized())
			var x := -half + ix * cell
			var z := -half + iz * cell
			st.set_uv(Vector2(x, z) * 0.1)
			st.add_vertex(Vector3(x, h, z))
	for iz in n - 1:
		for ix in n - 1:
			var a := iz * n + ix
			var b := a + 1
			var c := a + n
			var d := c + 1
			st.add_index(a); st.add_index(b); st.add_index(c)
			st.add_index(b); st.add_index(d); st.add_index(c)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	parent.add_child(body)
	# Outside the square: four flat slabs (visual + collision), top at y = 0.
	var om: Material = outer_mat if outer_mat != null else m
	var far := 600.0
	var w := far - half
	for k in 4:
		var size := Vector3(far * 2.0, 0.6, w) if k < 2 else Vector3(w, 0.6, half * 2.0)
		var sgn := -1.0 if k % 2 == 0 else 1.0
		var c := Vector3(0.0, -0.3, sgn * (half + w * 0.5)) if k < 2 else Vector3(sgn * (half + w * 0.5), -0.3, 0.0)
		var slab := box_body(parent, "GroundOuter%d" % k, c, size, om)
		slab.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return body


static func smooth01(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Bot hint: steer around the first circular obstacle [centre, radius] on the line to the goal.
static func detour(pos: Vector3, goal: Vector3, obstacles: Array, margin := 3.0) -> Vector3:
	var d := Vector3(goal.x - pos.x, 0.0, goal.z - pos.z)
	var len := d.length()
	if len < 0.5:
		return goal
	var dir := d / len
	var best_t := INF
	var out := goal
	for o in obstacles:
		var c: Vector3 = o[0]
		var rad: float = float(o[1]) + margin
		var to_c := Vector3(c.x - pos.x, 0.0, c.z - pos.z)
		var t := to_c.dot(dir)
		if t <= 0.0 or t > len + rad:
			continue
		var perp := to_c - dir * t
		if perp.length() >= rad or to_c.length() < rad * 0.8:
			continue
		if t < best_t:
			best_t = t
			var away := -perp.normalized() if perp.length() > 0.01 else Vector3(-dir.z, 0.0, dir.x)
			out = c + away * (rad + 5.0)
	return out


## Every live combatant's car within `r` of `p` (flat distance when `flat`), as [combatant].
static func combatants_near(tree: SceneTree, p: Vector3, r: float, flat := false) -> Array:
	var out: Array = []
	for c in tree.get_nodes_in_group("combatant"):
		if not c.alive or c.car == null:
			continue
		var q: Vector3 = c.car.global_position
		var d := Vector2(q.x - p.x, q.z - p.z).length() if flat else q.distance_to(p)
		if d <= r:
			out.append(c)
	return out

extends RefCounted
class_name ArenaDressing

## Set dressing that turns the sand plane into a designed arena. Visual only, except one box
## collider per tyre wall (they sit in the container-ring gaps, where cars would otherwise
## drive straight through them).
##  - concrete centre pad with painted hazard ring
##  - chain-link perimeter fence on the arena wall (ArenaBounds.RADIUS) with posts, one MultiMesh each
##  - six floodlight towers aimed at the centre
##  - a few half-buried tyre walls beside the container islands (Junkyard.TYRE_WALLS; MultiMesh of
##    the CC0 Poly Haven tyre), each with one box collider so cars can't ghost through them
##  - sand drifts banked against the container islands (arena v2 has no closed ring, #23)
##  - arena sign

## The fence stands on the gameplay wall so what you see is what stops you.
const FENCE_R := ArenaBounds.RADIUS


static func build(parent: Node3D, rng: RandomNumberGenerator, sand_mat: Material, concrete_mat: Material) -> void:
	var g := Node3D.new()
	g.name = "Dressing"
	parent.add_child(g)
	_pad(g, concrete_mat)
	_fence(g)
	_floodlights(g)
	_tyre_walls(g, rng)
	_drifts(g, rng, sand_mat)
	_sign(g)


static func _pad(g: Node3D, concrete_mat: Material) -> void:
	var pad := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 22.0
	cm.bottom_radius = 22.6
	cm.height = 0.04
	cm.radial_segments = 8
	cm.rings = 1
	pad.mesh = cm
	var m: StandardMaterial3D = concrete_mat.duplicate()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.18, 0.18, 0.18)
	m.albedo_color = Color(0.78, 0.74, 0.68)
	pad.material_override = m
	pad.position = Vector3(0.0, -0.005, 0.0)
	pad.rotation_degrees.y = 22.5
	g.add_child(pad)
	# painted hazard ring
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 21.0
	tm.outer_radius = 21.6
	tm.rings = 64
	tm.ring_segments = 4
	ring.mesh = tm
	ring.scale = Vector3(1.0, 0.02, 1.0)
	ring.position = Vector3(0.0, 0.017, 0.0)
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.95, 0.66, 0.08)
	rm.roughness = 0.8
	ring.material_override = rm
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(ring)


static func _chainlink_texture() -> ImageTexture:
	var s := 64
	var img := Image.create(s, s, true, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for i in s:
		for w in 2:
			var a := (i + w) % s
			img.set_pixel(a, i, Color(0.72, 0.72, 0.70, 1))
			img.set_pixel(s - 1 - a, i, Color(0.62, 0.62, 0.60, 1))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _fence(g: Node3D) -> void:
	var height := 3.4
	var spacing := 4.0
	var count := int(TAU * FENCE_R / spacing)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = _chainlink_texture()
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fm.alpha_scissor_threshold = 0.4
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	fm.metallic = 0.7
	fm.roughness = 0.5
	fm.uv1_scale = Vector3(spacing * 3.0, height * 3.0, 1.0)
	fm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	quad.material = fm
	var panels := MultiMesh.new()
	panels.transform_format = MultiMesh.TRANSFORM_3D
	panels.mesh = quad
	panels.instance_count = count
	var posts := MultiMesh.new()
	posts.transform_format = MultiMesh.TRANSFORM_3D
	var pm := CylinderMesh.new()
	pm.top_radius = 0.05
	pm.bottom_radius = 0.06
	pm.height = height + 0.4
	pm.radial_segments = 6
	pm.rings = 1
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.32, 0.30, 0.28)
	pmat.metallic = 0.8
	pmat.roughness = 0.5
	pm.material = pmat
	posts.mesh = pm
	posts.instance_count = count
	for i in count:
		var a0 := TAU * float(i) / float(count)
		var a1 := TAU * float(i + 1) / float(count)
		var p0 := Vector3(cos(a0), 0.0, sin(a0)) * FENCE_R
		var p1 := Vector3(cos(a1), 0.0, sin(a1)) * FENCE_R
		var mid := (p0 + p1) * 0.5 + Vector3(0.0, height * 0.5, 0.0)
		var dir := (p1 - p0)
		var x := dir.normalized()
		var basis := Basis(x * dir.length(), Vector3.UP * height, x.cross(Vector3.UP))
		panels.set_instance_transform(i, Transform3D(basis, mid))
		posts.set_instance_transform(i, Transform3D(Basis(), p0 + Vector3(0.0, (height + 0.4) * 0.5, 0.0)))
	var pi := MultiMeshInstance3D.new()
	pi.name = "FencePanels"
	pi.multimesh = panels
	pi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(pi)
	var po := MultiMeshInstance3D.new()
	po.name = "FencePosts"
	po.multimesh = posts
	g.add_child(po)


static func _floodlights(g: Node3D) -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.36, 0.35, 0.33)
	steel.metallic = 0.8
	steel.roughness = 0.45
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(1.0, 0.95, 0.85)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.9, 0.72)
	lamp.emission_energy_multiplier = 6.0
	for i in 6:
		var a := TAU * (float(i) + 0.5) / 6.0
		var base := Vector3(cos(a), 0.0, sin(a)) * (FENCE_R + 2.0)
		var tower := Node3D.new()
		tower.name = "Floodlight_%d" % i
		tower.position = base
		g.add_child(tower)
		tower.look_at_from_position(base, Vector3(0.0, 0.0, 0.0), Vector3.UP)
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.18
		cm.bottom_radius = 0.32
		cm.height = 16.0
		cm.radial_segments = 8
		pole.mesh = cm
		pole.material_override = steel
		pole.position = Vector3(0.0, 8.0, 0.0)
		tower.add_child(pole)
		var frame := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.6, 1.6, 0.25)
		frame.mesh = bm
		frame.material_override = steel
		frame.position = Vector3(0.0, 16.4, -0.3)
		frame.rotation_degrees.x = -18.0
		tower.add_child(frame)
		for k in 6:
			var l := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(0.95, 0.6, 0.06)
			l.mesh = lm
			l.material_override = lamp
			l.position = Vector3(-1.15 + float(k % 3) * 1.15, 16.05 + float(k / 3) * 0.72, -0.48)
			l.rotation_degrees.x = -18.0
			tower.add_child(l)
		var spot := SpotLight3D.new()
		spot.light_color = Color(1.0, 0.88, 0.70)
		spot.light_energy = 6.0
		spot.spot_range = 95.0
		spot.spot_angle = 32.0
		spot.spot_attenuation = 0.6
		spot.shadow_enabled = false
		spot.position = Vector3(0.0, 16.0, -0.8)
		spot.rotation_degrees.x = -14.0
		tower.add_child(spot)


static func _tyre_mesh() -> Array:
	var path := "res://assets/models/old_tyre/old_tyre.gltf"
	if not ResourceLoader.exists(path):
		return []
	var root: Node = (load(path) as PackedScene).instantiate()
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D and n.mesh:
			var mesh: Mesh = n.mesh
			root.free()
			return [mesh, mesh.get_aabb()]
		stack.append_array(n.get_children())
	root.free()
	return []


static func _tyre_walls(g: Node3D, rng: RandomNumberGenerator) -> void:
	var tm := _tyre_mesh()
	if tm.is_empty():
		return
	var mesh: Mesh = tm[0]
	var aabb: AABB = tm[1]
	# tyre stood on its tread, half buried: scale so diameter ~1.2 m
	var dia := maxf(aabb.size.x, aabb.size.z)
	var s := 1.2 / maxf(dia, 0.001)
	var xforms: Array[Transform3D] = []
	var walls := StaticBody3D.new()
	walls.name = "TyreWallColliders"
	g.add_child(walls)
	var wall_shape := BoxShape3D.new()
	wall_shape.size = Vector3(1.2, 1.3, 7.0)
	for tw in Junkyard.TYRE_WALLS:
		var a := deg_to_rad(float(tw[0]))
		var wr := float(tw[1])
		var wcs := CollisionShape3D.new()
		wcs.shape = wall_shape
		wcs.transform = Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a), 0.0, sin(a)) * wr + Vector3(0.0, 0.65, 0.0))
		walls.add_child(wcs)
		for k in 7:
			var off := (float(k) - 3.0) * 0.95
			var tang := Vector3(-sin(a), 0.0, cos(a))
			var r := wr + rng.randf_range(-0.15, 0.15)
			var p := Vector3(cos(a), 0.0, sin(a)) * r + tang * off
			# tyre axis faces the arena; bury the lower third
			var yaw := Basis(Vector3.UP, -a)
			var bb := yaw * Basis(Vector3.FORWARD, PI * 0.5).scaled(Vector3.ONE * s)
			bb = bb * Basis(Vector3.UP, rng.randf() * TAU)
			xforms.append(Transform3D(bb, p + Vector3(0.0, 0.35, 0.0) - bb * aabb.get_center()))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "TyreWalls"
	mi.multimesh = mm
	g.add_child(mi)


static func _drifts(g: Node3D, rng: RandomNumberGenerator, sand_mat: Material) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 12
	sm.rings = 6
	var mat: StandardMaterial3D = sand_mat.duplicate()
	mat.uv1_scale = Vector3(6.0, 6.0, 1.0)
	sm.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sm
	mm.instance_count = Junkyard.ISLANDS.size() * 5
	for i in mm.instance_count:
		var isl: Array = Junkyard.ISLANDS[i / 5]
		var a := deg_to_rad(float(isl[0])) + (float(i % 5) - 2.0) * 0.045 + rng.randf_range(-0.01, 0.01)
		var r := float(isl[1]) + 4.6 + rng.randf_range(0.0, 1.0)
		var p := Vector3(cos(a), 0.0, sin(a)) * r
		var b := Basis(Vector3.UP, -a).scaled(Vector3(rng.randf_range(1.0, 1.5), rng.randf_range(0.28, 0.42), rng.randf_range(2.2, 3.4)))
		mm.set_instance_transform(i, Transform3D(b, p + Vector3(0.0, -0.08, 0.0)))
	var mi := MultiMeshInstance3D.new()
	mi.name = "SandDrifts"
	mi.multimesh = mm
	g.add_child(mi)


static func _sign(g: Node3D) -> void:
	var lbl := Label3D.new()
	lbl.text = "JUNKYARD HEAT"
	if ResourceLoader.exists("res://assets/fonts/kenney_future.ttf"):
		lbl.font = load("res://assets/fonts/kenney_future.ttf")
	lbl.font_size = 160
	lbl.pixel_size = 0.012
	lbl.outline_size = 24
	lbl.modulate = Color(1.0, 0.62, 0.12)
	lbl.outline_modulate = Color(0.08, 0.05, 0.03)
	lbl.shaded = false
	lbl.double_sided = false
	lbl.position = Vector3(0.0, 7.6, -FENCE_R)
	g.add_child(lbl)
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(17.0, 3.0, 0.3)
	board.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.11, 0.10)
	m.metallic = 0.6
	m.roughness = 0.6
	board.material_override = m
	board.position = Vector3(0.0, 7.6, -FENCE_R - 0.25)
	g.add_child(board)
	for sx in [-1.0, 1.0]:
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.3, 6.2, 0.3)
		leg.mesh = lm
		leg.material_override = m
		leg.position = Vector3(6.5 * sx, 3.1, -FENCE_R - 0.3)
		g.add_child(leg)

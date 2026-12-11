extends RefCounted
class_name CombatFX

## Procedural combat effects: explosion stack (#5), impact sparks (#4), muzzle flash, tracers,
## smoke trails and wreck fire. No textures or assets — gradients, quads and lights only, so
## everything renders identically on the Compatibility renderer used for capture.

static var _soft: GradientTexture2D
static var _mats := {}


static func soft_texture() -> GradientTexture2D:
	if _soft == null:
		var grad := Gradient.new()
		grad.set_color(0, Color(1, 1, 1, 1))
		grad.add_point(0.45, Color(1, 1, 1, 0.55))
		grad.set_color(grad.get_point_count() - 1, Color(1, 1, 1, 0))
		_soft = GradientTexture2D.new()
		_soft.gradient = grad
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(1.0, 0.5)
		_soft.width = 64
		_soft.height = 64
	return _soft


## Billboard particle material. additive=true for fire/flash, false for smoke.
static func particle_mat(additive: bool, textured: bool = true) -> StandardMaterial3D:
	var key := "%s_%s" % [additive, textured]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	if textured:
		m.albedo_texture = soft_texture()
	m.disable_receive_shadows = true
	_mats[key] = m
	return m


static func glow_mat(color: Color, energy: float = 4.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.disable_receive_shadows = true
	return m


static func _ramp(stops: Array) -> Gradient:
	# stops: [[offset, Color], ...]
	var g := Gradient.new()
	g.set_offset(0, stops[0][0])
	g.set_color(0, stops[0][1])
	g.set_offset(1, stops[stops.size() - 1][0])
	g.set_color(1, stops[stops.size() - 1][1])
	for i in range(1, stops.size() - 1):
		g.add_point(stops[i][0], stops[i][1])
	return g


static func _curve(points: Array) -> Curve:
	var c := Curve.new()
	for p in points:
		c.add_point(Vector2(p[0], p[1]))
	return c


static func burst(parent: Node, pos: Vector3, opts: Dictionary) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = opts.get("one_shot", true)
	p.emitting = true
	p.amount = opts.get("amount", 24)
	p.lifetime = opts.get("lifetime", 0.8)
	p.explosiveness = opts.get("explosiveness", 1.0)
	p.randomness = 0.4
	p.local_coords = false
	var quad := QuadMesh.new()
	var sz: float = opts.get("size", 1.0)
	quad.size = Vector2(sz, sz)
	quad.material = particle_mat(opts.get("additive", true), opts.get("textured", true))
	p.mesh = quad
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = opts.get("radius", 0.4)
	p.direction = opts.get("direction", Vector3.UP)
	p.spread = opts.get("spread", 180.0)
	p.initial_velocity_min = opts.get("vel_min", 2.0)
	p.initial_velocity_max = opts.get("vel_max", 8.0)
	p.gravity = opts.get("gravity", Vector3.ZERO)
	p.damping_min = opts.get("damping", 2.0)
	p.damping_max = opts.get("damping", 2.0) * 1.5
	p.scale_amount_min = opts.get("scale_min", 0.8)
	p.scale_amount_max = opts.get("scale_max", 1.6)
	p.scale_amount_curve = opts.get("scale_curve", _curve([[0.0, 0.4], [0.25, 1.0], [1.0, 1.3]]))
	p.color_ramp = opts.get("ramp", _ramp([[0.0, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0)]]))
	if opts.has("stretch"):
		# Velocity-aligned streaks (sparks, shrapnel): a thin unshaded box, Y along velocity.
		p.particle_flag_align_y = true
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, opts["stretch"], 0.05)
		bm.material = _streak_mat()
		p.mesh = bm
	if not p.one_shot:
		# Compatibility renderer draws particles that haven't been emitted yet as black quads at
		# the emitter; pre-warm continuous emitters so every particle is live from frame one.
		p.preprocess = p.lifetime
	parent.add_child(p)
	p.global_position = pos
	if p.one_shot:
		_free_after(p, p.lifetime + 0.3)
	return p


static func _streak_mat() -> StandardMaterial3D:
	if _mats.has("streak"):
		return _mats["streak"]
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.disable_receive_shadows = true
	_mats["streak"] = sm
	return sm


static func _free_after(n: Node, secs: float) -> void:
	# A child Timer dies with its owner, so nothing dangles if the node is freed first.
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = secs
	t.autostart = true
	t.timeout.connect(n.queue_free)
	n.add_child(t)


static func flash_light(parent: Node, pos: Vector3, color: Color, energy: float, rng: float,
		secs: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	parent.add_child(l)
	l.global_position = pos
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, secs).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(l.queue_free)
	return l


## The full M2 stack at `pos`: flash → fireball → smoke plume → shockwave ring → debris → light.
## `scale` 1.0 = rocket impact, ~1.8 = car destroyed.
static func explosion(parent: Node, pos: Vector3, scale: float = 1.0) -> void:
	var s := scale
	# 1. White-hot core flash (very short, big).
	burst(parent, pos + Vector3.UP * 0.4, {"amount": 6, "lifetime": 0.18, "size": 4.5 * s,
		"vel_min": 0.0, "vel_max": 0.5, "radius": 0.2 * s, "scale_min": 0.8, "scale_max": 1.2,
		"scale_curve": _curve([[0.0, 0.6], [0.3, 1.0], [1.0, 0.2]]),
		"ramp": _ramp([[0.0, Color(1, 1, 0.9, 1)], [1.0, Color(1, 0.7, 0.3, 0)]])})
	# 2. Fireball: additive, orange → deep red, rising and expanding.
	burst(parent, pos + Vector3.UP * 0.6, {"amount": int(36 * s), "lifetime": 0.9, "size": 1.9 * s,
		"vel_min": 3.0 * s, "vel_max": 9.0 * s, "radius": 0.6 * s, "damping": 5.0,
		"gravity": Vector3(0, 3.5, 0),
		"ramp": _ramp([[0.0, Color(1.0, 0.95, 0.7, 1)], [0.2, Color(1.0, 0.6, 0.15, 0.95)],
			[0.6, Color(0.8, 0.22, 0.05, 0.6)], [1.0, Color(0.2, 0.05, 0.02, 0)]])})
	# 3. Smoke plume: dusty, alpha-blended, slow, rises. Kept light and sparse on purpose: dozens
	# of overlapping dark quads stacked into an opaque black ball under the Compatibility renderer.
	# The scale curve (not just the alpha ramp) keeps it invisible until the fireball has read.
	burst(parent, pos + Vector3.UP * 1.4, {"amount": int(12 * s), "lifetime": 3.0, "size": 2.6 * s,
		"additive": false, "vel_min": 1.2, "vel_max": 3.5 * s, "radius": 1.2 * s, "damping": 1.2,
		"gravity": Vector3(0.6, 2.4, 0), "explosiveness": 1.0,
		"scale_curve": _curve([[0.0, 0.0], [0.2, 0.05], [0.45, 1.0], [1.0, 2.0]]),
		"ramp": _ramp([[0.0, Color(0.62, 0.56, 0.48, 0.0)], [0.25, Color(0.62, 0.56, 0.48, 0.0)],
			[0.45, Color(0.58, 0.53, 0.46, 0.42)], [1.0, Color(0.7, 0.66, 0.6, 0)]])})
	# 4. Sparks / hot shrapnel streaks with gravity.
	burst(parent, pos + Vector3.UP * 0.5, {"amount": int(40 * s), "lifetime": 1.1, "stretch": 0.9,
		"vel_min": 10.0, "vel_max": 26.0 * s, "radius": 0.3, "damping": 0.6,
		"gravity": Vector3(0, -14, 0), "scale_min": 0.7, "scale_max": 1.3,
		"scale_curve": _curve([[0.0, 1.0], [1.0, 0.3]]),
		"ramp": _ramp([[0.0, Color(1, 0.95, 0.7, 1)], [0.6, Color(1, 0.5, 0.1, 1)], [1.0, Color(0.8, 0.2, 0.05, 0)]])})
	# 5. Ground dust skirt.
	burst(parent, pos + Vector3.UP * 0.2, {"amount": int(18 * s), "lifetime": 1.8, "size": 2.2 * s,
		"additive": false, "direction": Vector3.UP, "spread": 85.0, "vel_min": 6.0, "vel_max": 12.0 * s,
		"radius": 0.5, "damping": 4.0, "gravity": Vector3(0, -1.0, 0),
		"ramp": _ramp([[0.0, Color(0.78, 0.64, 0.45, 0.7)], [1.0, Color(0.78, 0.64, 0.45, 0)]])})
	# 6. Shockwave ring.
	_shockwave(parent, pos, s)
	# 7. Light burst.
	flash_light(parent, pos + Vector3.UP * 1.5, Color(1.0, 0.62, 0.25), 9.0 * s, 16.0 * s, 0.7)
	# 8. Debris bodies (auto-freed at 8 s).
	_debris(parent, pos, int(clampf(2.0 + 2.0 * s, 2.0, 5.0)), s)


static func _shockwave(parent: Node, pos: Vector3, s: float) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.93
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 6
	ring.mesh = torus
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1.0, 0.75, 0.45, 0.55)
	ring.material_override = m
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(ring)
	ring.global_position = pos + Vector3.UP * 0.35
	ring.scale = Vector3(0.5, 0.25, 0.5)
	var tw := ring.create_tween().set_parallel(true)
	tw.tween_property(ring, "scale", Vector3(8.0 * s, 0.4, 8.0 * s), 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.4).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)


static func _debris(parent: Node, pos: Vector3, count: int, s: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.1, 0.09)
	mat.roughness = 0.8
	mat.metallic = 0.4
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.35, 0.05)
	mat.emission_energy_multiplier = 0.8
	for i in count:
		var b := RigidBody3D.new()
		b.collision_layer = 4
		b.collision_mask = 1
		b.mass = 8.0
		var size := Vector3(randf_range(0.25, 0.7), randf_range(0.08, 0.25), randf_range(0.3, 0.9)) * clampf(s, 0.8, 1.5)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		b.add_child(mi)
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		b.add_child(cs)
		parent.add_child(b)
		b.global_position = pos + Vector3(randf_range(-0.6, 0.6), 0.8 + randf() * 0.6, randf_range(-0.6, 0.6))
		var dir := Vector3(randf_range(-1, 1), randf_range(0.8, 1.6), randf_range(-1, 1)).normalized()
		b.linear_velocity = dir * randf_range(8.0, 16.0) * s
		b.angular_velocity = Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))
		_free_after(b, 8.0)


## Impact sparks at a hit point, kicked along the surface normal (#4).
static func sparks(parent: Node, pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.8, 0.4)) -> void:
	var n := normal if normal.length() > 0.1 else Vector3.UP
	burst(parent, pos, {"amount": 10, "lifetime": 0.35, "stretch": 0.45, "direction": n, "spread": 55.0,
		"vel_min": 6.0, "vel_max": 16.0, "radius": 0.05, "damping": 1.0, "gravity": Vector3(0, -12, 0),
		"scale_curve": _curve([[0.0, 1.0], [1.0, 0.2]]),
		"ramp": _ramp([[0.0, Color(1, 1, 0.85, 1)], [1.0, Color(color.r, color.g * 0.6, color.b * 0.3, 0)]])})
	burst(parent, pos, {"amount": 2, "lifetime": 0.08, "size": 0.9, "vel_min": 0.0, "vel_max": 0.1,
		"radius": 0.01, "ramp": _ramp([[0.0, Color(1, 0.9, 0.6, 1)], [1.0, Color(1, 0.6, 0.2, 0)]])})


static func dust_puff(parent: Node, pos: Vector3) -> void:
	burst(parent, pos, {"amount": 5, "lifetime": 0.6, "size": 0.8, "additive": false, "vel_min": 1.0,
		"vel_max": 3.0, "radius": 0.1, "direction": Vector3.UP, "spread": 50.0,
		"ramp": _ramp([[0.0, Color(0.8, 0.66, 0.48, 0.6)], [1.0, Color(0.8, 0.66, 0.48, 0)]])})


static func muzzle_flash(parent: Node3D, local_pos: Vector3) -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.7, 0.7)
	var m := particle_mat(true)
	qm.material = m
	q.mesh = qm
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(q)
	q.position = local_pos
	q.rotation.z = randf() * TAU
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.albedo_texture = soft_texture()
	mm.albedo_color = Color(1.0, 0.75, 0.3, 1.0)
	q.material_override = mm
	_free_after(q, 0.05)


## Persistent emitter (rocket trail, wreck fire, damage smoke). Caller owns it.
static func trail(kind: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.emitting = true
	var quad := QuadMesh.new()
	if kind == "rocket":
		p.amount = 70
		p.lifetime = 1.6
		quad.size = Vector2(0.9, 0.9)
		quad.material = particle_mat(false)
		p.initial_velocity_min = 0.3
		p.initial_velocity_max = 1.2
		p.spread = 180.0
		p.gravity = Vector3(0, 0.8, 0)
		p.scale_amount_curve = _curve([[0.0, 0.4], [1.0, 2.6]])
		p.color_ramp = _ramp([[0.0, Color(1.0, 0.75, 0.4, 0.9)], [0.08, Color(0.85, 0.82, 0.78, 0.7)],
			[1.0, Color(0.8, 0.78, 0.74, 0)]])
	elif kind == "fire":
		p.amount = 36
		p.lifetime = 0.7
		quad.size = Vector2(1.1, 1.1)
		quad.material = particle_mat(true)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.7, 0.2, 1.4)
		p.direction = Vector3.UP
		p.spread = 15.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.5
		p.gravity = Vector3(0, 2.0, 0)
		p.scale_amount_curve = _curve([[0.0, 0.5], [0.4, 1.0], [1.0, 0.2]])
		p.color_ramp = _ramp([[0.0, Color(1.0, 0.85, 0.4, 1)], [0.4, Color(1.0, 0.4, 0.08, 0.85)],
			[1.0, Color(0.3, 0.05, 0.0, 0)]])
	else:  # "smoke": damage smoke / wreck smoke column
		p.amount = 40
		p.lifetime = 2.4
		quad.size = Vector2(1.3, 1.3)
		quad.material = particle_mat(false)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.4
		p.direction = Vector3.UP
		p.spread = 20.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.0
		p.gravity = Vector3(0.5, 1.5, 0)
		p.scale_amount_curve = _curve([[0.0, 0.4], [1.0, 2.2]])
		p.color_ramp = _ramp([[0.0, Color(0.12, 0.11, 0.1, 0.0)], [0.15, Color(0.13, 0.12, 0.11, 0.7)],
			[1.0, Color(0.3, 0.28, 0.26, 0)]])
	p.mesh = quad
	# Compatibility draws not-yet-emitted particles as black quads at the emitter (the black
	# "ball" that trailed rockets). Pre-warm so every particle is live from the first frame.
	p.preprocess = p.lifetime
	return p


## Tracer: a thin glowing streak aligned to travel; projectile owns and moves it.
static func tracer_mesh(color: Color, length: float = 3.2) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.07, length)
	mi.mesh = bm
	mi.material_override = glow_mat(color, 6.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

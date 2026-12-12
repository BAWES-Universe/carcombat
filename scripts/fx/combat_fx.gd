extends RefCounted
class_name CombatFX

## Procedural combat effects: explosion stack (#5), impact sparks (#4), muzzle flash, tracers,
## smoke trails and wreck fire. All the cloud layers share the same small noise texture.
const ART := preload("res://scripts/fx/shot_art.gd")
const WRECK := preload("res://scripts/fx/wreck_shell.gd")
const COMBUSTION := preload("res://scripts/shaders/combustion.gdshader")
static var _field: ImageTexture
static var _metal: ArrayMesh

static var _soft: GradientTexture2D
static var _mats := {}
static var _streak_meshes := {}
static var _growth: Curve
static var _fade: Gradient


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


## Synchronous, tiled and seeded. Pre-warmed once by the first tyre emitter during load.
static func cloud_mat(phase: int = 0) -> ShaderMaterial:
	if _mats.has(phase):
		return _mats[phase]
	if _field == null:
		var noise := FastNoiseLite.new()
		noise.seed = 249
		noise.frequency = 0.037
		noise.fractal_octaves = 5
		noise.fractal_gain = 0.57
		var img := noise.get_seamless_image(192, 192)
		img.generate_mipmaps()
		_field = ImageTexture.create_from_image(img)
	var m := ShaderMaterial.new()
	m.shader = COMBUSTION
	m.set_shader_parameter("turbulence", _field)
	m.set_shader_parameter("phase", phase)
	_mats[phase] = m
	return m


static func wreck_mesh() -> MeshInstance3D:
	cloud_mat()
	return WRECK.create(_field)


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
		c.max_value = maxf(c.max_value, p[1])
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
	# Bursts stay at their point of impact. Godot may emit on enter_tree,
	# before the first global transform notification, so set the origin first.
	p.local_coords = p.one_shot
	if opts.has("stretch"):
		p.particle_flag_align_y = true
		p.mesh = _streak(opts.get("width", 0.034), opts.stretch)
	else:
		var quad := QuadMesh.new()
		var sz: float = opts.get("size", 1.0)
		quad.size = Vector2(sz, sz)
		if opts.has("cloud"):
			quad.material = cloud_mat(opts.cloud)
			p.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
		else:
			quad.material = particle_mat(opts.get("additive", true), opts.get("textured", true))
		p.mesh = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	if not _growth:
		_growth = _curve([[0.0, 0.4], [0.25, 1.0], [1.0, 1.3]])
		_fade = _ramp([[0.0, Color.WHITE], [1.0, Color(1, 1, 1, 0)]])
	p.scale_amount_curve = opts.get("scale_curve", _growth)
	p.color_ramp = opts.get("ramp", _fade)
	if not p.one_shot:
		# Compatibility renderer draws particles that haven't been emitted yet as black quads at
		# the emitter; pre-warm continuous emitters so every particle is live from frame one.
		p.preprocess = p.lifetime
	p.position = parent.to_local(pos) if parent is Node3D else pos
	parent.add_child(p)
	if p.one_shot:
		_free_after(p, p.lifetime + 0.3)
	return p


## Sparks share a single velocity-aligned mesh per size. Keep a hard limit
## in case procedural effects start asking for continuously varying widths.
static func _streak(width: float, length: float) -> BoxMesh:
	var key := Vector2(width, length)
	if _streak_meshes.has(key):
		return _streak_meshes[key]
	var bm := BoxMesh.new()
	bm.size = Vector3(width, length, width)
	bm.material = _streak_mat()
	if _streak_meshes.size() < 24:
		_streak_meshes[key] = bm
	return bm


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


## One shock flash, a rolling column of fuel, a low pressure skirt and two
## showers of different weights. Dense fights retain the flash and column even
## when the secondary effects budget runs out.
static func explosion(parent: Node, pos: Vector3, scale: float = 1.0, accent := Color(1.0, 0.49, 0.13)) -> void:
	var s := scale
	var event := Node3D.new()
	parent.add_child(event)
	event.add_to_group("blast_fx")
	_free_after(event, 2.65)
	var active := parent.get_tree().get_node_count_in_group("blast_fx")
	var lean := UserSettings.quality == "performance" or "--quality=performance" in OS.get_cmdline_user_args()
	var full := active <= (3 if lean else 5)
	var centre := pos + Vector3.UP * (0.52 * s)
	if full:
		cloud_mat()
		ART.pressure(event, pos, s, accent, _field)
	_flash(event, centre, accent, 8.4 * s, 0.19)
	burst(event, centre, {"cloud": 1, "amount": 10 if full else 5, "lifetime": 1.9, "size": 3.32 * s,
		"vel_min": 2.0 * s, "vel_max": 5.55 * s, "radius": 0.55 * s, "damping": 3.8 * s, "spread": 89.0,
		"gravity": Vector3(1.5, 5.9, 0), "scale_min": 0.84, "scale_max": 1.28,
		"scale_curve": _curve([[0.0, 0.29], [0.13, 1.02], [0.58, 1.32], [1.0, 1.58]]),
		"ramp": _ramp([[0.0, accent], [0.31, accent], [0.61, Color(accent, 0.59)],
			[1.0, Color(accent, 0)]])})
	# Long, narrow tracer streaks followed by buoyant glowing cinders.
	burst(event, centre, {"amount": int((36 if full else 14) * s), "lifetime": 0.88, "stretch": 1.45, "width": 0.046,
		"vel_min": 8.0, "vel_max": 22.0 * s, "radius": 0.3, "damping": 5.0, "spread": 98.0,
		"gravity": Vector3(0, -22, 0), "scale_min": 0.5, "scale_max": 1.25,
		"scale_curve": _curve([[0.0, 0.4], [0.15, 1.0], [1.0, 0.12]]),
		"ramp": _ramp([[0.0, Color(1, 1, 0.9, 1)], [0.6, accent], [1.0, Color(1, 0.22, 0.05, 0)]])})
	if full:
		burst(event, centre, {"amount": int(43 * s), "lifetime": 2.25, "stretch": 0.13, "width": 0.052,
			"vel_min": 4.5, "vel_max": 12.0 * s, "radius": 0.55, "damping": 3.2, "spread": 85.0,
			"gravity": Vector3(0.8, -9, 0), "scale_min": 0.5, "scale_max": 1.18,
			"ramp": _ramp([[0.0, Color(1, 0.92, 0.6, 1)], [0.4, accent.darkened(0.1)],
				[1.0, Color(1, 0.1, 0.01, 0)]])})
		_shockwave(event, pos, s)
	if active <= 5:
		flash_light(event, centre + Vector3.UP, accent, 13.0 * s, 13.0 * s, 0.98)
	_debris(parent, pos, int(clampf(2.0 + 2.0 * s, 2.0, 5.0)), s)


## Rotate a planar burst into the horizontal plane for a low skirt of dust.
static func _shockwave(parent: Node, pos: Vector3, s: float) -> void:
	var p := burst(parent, pos, {"cloud": 0, "amount": 12, "lifetime": 1.01, "size": 2.32 * s,
		"vel_min": 10.0 * s, "vel_max": 16.0 * s, "radius": 0.04, "damping": 19.0 * s,
		"direction": Vector3.RIGHT, "spread": 180.0, "gravity": Vector3(0.1, 0.5, 0.0),
		"scale_curve": _curve([[0.0, 0.15], [0.22, 0.66], [1.0, 1.46]]),
		"ramp": _ramp([[0.0, Color(1, 0.85, 0.51, 1)], [0.26, Color(0.95, 0.78, 0.58, 0.51)],
			[1.0, Color(0.5, 0.4, 0.3, 0)]])})
	p.rotation.x = PI * 0.5
	p.particle_flag_disable_z = true


static func _debris(parent: Node, pos: Vector3, count: int, s: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.8
	mat.metallic = 0.4
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.32, 0.04)
	mat.emission_energy_multiplier = 0.48
	var cool := parent.create_tween()
	cool.tween_property(mat, "emission_energy_multiplier", 0.0, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for i in count:
		var b := RigidBody3D.new()
		b.collision_layer = 4
		b.collision_mask = 1
		b.mass = 8.0
		var size := Vector3(randf_range(0.25, 0.7), randf_range(0.08, 0.25), randf_range(0.3, 0.9)) * clampf(s, 0.8, 1.5)
		var mi := MeshInstance3D.new()
		mi.mesh = _plate()
		mi.scale = size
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
		if i < 2 and s > 1.3 and parent.get_tree().get_node_count_in_group("blast_fx") <= 4:
			_ember_tail(b)
		_free_after(b, 8.0)


## Torn strip of armour. Geometry is shared across blasts, and the collision
## shapes remain the same simple proxies as before.
static func _plate() -> ArrayMesh:
	if _metal:
		return _metal
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var points := [
		Vector3(-0.5, -0.48, 0.44), Vector3(-0.3, 0.4, 0.12),
		Vector3(-0.41, 0.16, -0.42), Vector3(-0.18, 0.07, -0.2),
		Vector3(-0.08, -0.14, -0.48), Vector3(0.43, 0.14, -0.4),
		Vector3(0.25, 0.49, -0.12), Vector3(0.5, -0.38, -0.16),
		Vector3(0.42, -0.47, 0.5), Vector3(0.06, 0.2, 0.35)
	]
	for i in points.size():
		st.set_color(Color(0.11, 0.08, 0.05))
		st.add_vertex(Vector3.ZERO)
		st.set_color(Color(0.46, 0.34, 0.19) if i < 5 else Color(0.24, 0.25, 0.28))
		st.add_vertex(points[i - 1])
		st.add_vertex(points[i])
	st.generate_normals()
	_metal = st.commit()
	return _metal


## Two incandescent fragments shed a short-lived wake as they tumble away.
static func _ember_tail(body: RigidBody3D) -> void:
	var p := burst(body, body.global_position, {"amount": 22, "lifetime": 0.48, "size": 0.78, "cloud": 1,
		"radius": 0.15, "one_shot": false, "explosiveness": 0.0, "vel_min": 0.4, "vel_max": 1.7,
		"scale_curve": _curve([[0.0, 0.95], [0.38, 0.86], [1.0, 1.44]]),
		"ramp": _ramp([[0.0, Color(1, 0.83, 0.34, 0.82)], [0.5, Color(1, 0.33, 0.075, 0.48)],
			[1.0, Color(1, 0.14, 0.01, 0)]])})
	var tw := p.create_tween()
	tw.tween_interval(0.72)
	tw.tween_callback(func(): p.emitting = false)
	_free_after(p, 1.25)


## Impact sparks at a hit point, kicked along the surface normal (#4).
static func sparks(parent: Node, pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.8, 0.4)) -> void:
	var n := normal if normal.length() > 0.1 else Vector3.UP
	burst(parent, pos, {"amount": 12, "lifetime": 0.38, "stretch": 0.76, "width": 0.048, "direction": n, "spread": 69.0,
		"vel_min": 6.0, "vel_max": 16.0, "radius": 0.05, "damping": 1.0, "gravity": Vector3(0, -12, 0),
		"scale_curve": _curve([[0.0, 1.0], [1.0, 0.2]]),
		"ramp": _ramp([[0.0, Color(1, 1, 0.85, 1)], [0.44, color], [1.0, Color(color.r, color.g * 0.6, color.b * 0.3, 0)]])})
	_flash(parent, pos + n * 0.16, color, 2.7, 0.114)


static func dust_puff(parent: Node, pos: Vector3) -> void:
	burst(parent, pos, {"amount": 5, "lifetime": 0.6, "size": 1.05, "cloud": 0, "vel_min": 1.0,
		"vel_max": 3.0, "radius": 0.1, "direction": Vector3.UP, "spread": 50.0,
		"ramp": _ramp([[0.0, Color(0.8, 0.66, 0.48, 0.6)], [1.0, Color(0.8, 0.66, 0.48, 0)]])})


static func muzzle_flash(parent: Node3D, local_pos: Vector3, accent := Color(1.0, 0.75, 0.3), size := 1.0) -> void:
	_flash(parent, parent.to_global(local_pos - Vector3.BACK * 0.12), accent, 2.36 * size, 0.076)


static func _flash(parent: Node, pos: Vector3, accent: Color, width: float, duration: float) -> void:
	var q := ART.lens(ART.Shape.FLASH, accent, width)
	parent.add_child(q)
	q.global_position = pos
	var tw := q.create_tween()
	tw.tween_property(q, "scale", q.scale * 0.03, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(q.queue_free)


## Persistent emitter (rocket trail, wreck fire, damage smoke). Caller owns it.
static func trail(kind: String, accent := Color(1.0, 0.75, 0.4)) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.local_coords = false
	p.emitting = true
	var quad := QuadMesh.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.draw_order = CPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	if kind == "rocket":
		p.amount = 38
		p.lifetime = 1.15
		quad.size = Vector2(1.33, 1.33)
		quad.material = cloud_mat()
		p.initial_velocity_min = 0.3
		p.initial_velocity_max = 1.2
		p.spread = 180.0
		p.gravity = Vector3(0, 0.8, 0)
		p.scale_amount_curve = _curve([[0.0, 0.4], [1.0, 2.6]])
		p.color_ramp = _ramp([[0.0, Color(accent, 0.43)], [0.14, Color(0.85, 0.82, 0.78, 0.55)],
			[0.45, Color(0.64, 0.60, 0.56, 0.34)], [1.0, Color(0.8, 0.78, 0.74, 0)]])
	elif kind == "fire":
		p.amount = 17
		p.lifetime = 0.79
		quad.size = Vector2(1.45, 2.78)
		quad.material = cloud_mat(2)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(0.7, 0.2, 1.4)
		p.direction = Vector3.UP
		p.spread = 15.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.5
		p.gravity = Vector3(0, 2.0, 0)
		p.scale_amount_curve = _curve([[0.0, 0.5], [0.26, 1.0], [0.69, 0.74], [1.0, 0.16]])
		p.color_ramp = _ramp([[0.0, Color(1.0, 0.85, 0.4, 1)], [0.4, Color(1.0, 0.4, 0.08, 0.85)],
			[1.0, Color(0.3, 0.05, 0.0, 0)]])
	else:  # "smoke": damage smoke / wreck smoke column
		p.amount = 23
		p.lifetime = 2.75
		quad.size = Vector2(1.63, 1.63)
		quad.material = cloud_mat()
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.4
		p.direction = Vector3.UP
		p.spread = 20.0
		p.initial_velocity_min = 1.5
		p.initial_velocity_max = 3.0
		p.gravity = Vector3(1.55, 1.65, 0.17)
		p.scale_amount_curve = _curve([[0.0, 0.4], [1.0, 2.2]])
		p.color_ramp = _ramp([[0.0, Color(0.12, 0.11, 0.1, 0.0)], [0.15, Color(0.24, 0.225, 0.214, 0.82)],
			[1.0, Color(0.3, 0.28, 0.26, 0)]])
	p.mesh = quad
	# Compatibility draws not-yet-emitted particles as black quads at the emitter (the black
	# "ball" that trailed rockets). Pre-warm so every particle is live from the first frame.
	p.preprocess = p.lifetime
	return p


## Tracer: a thin glowing streak aligned to travel; projectile owns and moves it.
static func tracer_mesh(color: Color, length: float = 3.2) -> MeshInstance3D:
	return ART.lens(ART.Shape.TRACER, color, 0.60, length)

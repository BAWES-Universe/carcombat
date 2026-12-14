extends RefCounted

## An anchored warning, then a moving crest. World-space bursts never carry
## collision layers. Caching the six profiles keeps a 32-car field inexpensive.
const FX := preload("res://scripts/fx/combat_fx.gd")
const ECHO := preload("res://scripts/fx/signature_echo.gd")
const FIELD := preload("res://scripts/shaders/signature_field.gdshader")
const MOTIFS := {"hero": 1, "police": 2, "desert": 3, "toxic": 4, "scrap": 5, "raider": 6}
const SEGMENTS := 48
const RELEASE := 1.82
static var _meshes := {}


static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, u: float, bottom: float, top: float) -> void:
	st.set_uv(Vector2(u, bottom))
	st.add_vertex(a)
	st.set_uv(Vector2(u, top))
	st.add_vertex(b)


static func _mist(world: Node3D, at: Vector3, ink: Color, count: int, speed: float, radius: float) -> void:
	var p := FX.burst(world, at, {"amount": count, "lifetime": 0.65, "radius": radius,
		"vel_min": speed, "vel_max": speed * 1.5, "spread": 180.0, "direction": Vector3.RIGHT,
		"stretch": 0.72, "width": 0.044, "gravity": Vector3.ZERO, "damping": speed * 0.7,
		"ramp": FX._ramp([[0.0, Color.WHITE], [0.31, ink], [1.0, Color(ink, 0.0)]])})
	p.rotation.x = PI * 0.5
	p.particle_flag_disable_z = true


## A short suspension between the ignition and the outward rush. Drive only
## the debris and the visible wave with this clock. The rim, camera, shield,
## vehicle, network and simulation all keep real time in both seats.
static func release_phase(seconds: float) -> float:
	if seconds <= 0.13:
		return lerpf(0.0, 0.235, maxf(0.0, seconds) / 0.13)
	if seconds <= 0.46:
		return lerpf(0.235, 0.268, (seconds - 0.13) / 0.33)
	if seconds <= 1.05:
		return lerpf(0.268, 0.72, (seconds - 0.46) / 0.59)
	return lerpf(0.72, 1.0, minf(1.0, (seconds - 1.05) / (RELEASE - 1.05)))


static func _clock(t: float) -> float:
	return release_phase(t * RELEASE)


static func _mount(world: Node3D, at: Vector3, mesh: ArrayMesh, ink: Color,
		shape: int, count: int, seconds: float, stretch := false) -> MeshInstance3D:
	var field := MeshInstance3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = FIELD
	mat.set_shader_parameter("turbulence", FX.cloud_mat().get_shader_parameter("turbulence"))
	mat.set_shader_parameter("ink", ink)
	mat.set_shader_parameter("shape", shape)
	mat.set_shader_parameter("repeat_count", float(count))
	mat.set_shader_parameter("still", UserSettings.reduced_motion)
	field.mesh = mesh
	field.material_override = mat
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	field.position = world.to_local(at)
	world.add_child(field)
	var tw := field.create_tween()
	if stretch:
		tw.tween_method(func(t: float): mat.set_shader_parameter("phase", release_phase(t)), 0.0, RELEASE, RELEASE)
	else:
		tw.tween_method(func(weight: float): mat.set_shader_parameter("phase", weight), 0.0, 1.0, seconds)
	tw.tween_callback(field.queue_free)
	return field


static func telegraph(world: Node3D, variant: String, center: Vector3, radius: float, delay: float) -> MeshInstance3D:
	if radius <= 0:
		return null
	var tone: Color = CarRoster.info(variant).accent
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var space := world.get_world_3d().direct_space_state
	# Sample the outside only, once per cast. Stay on the originating deck
	# near bridges. A narrow apron reads clearly through dust and on tarmac.
	var probe := PhysicsRayQueryParameters3D.new()
	probe.collision_mask = 1
	var rim := PackedVector3Array()
	for i in SEGMENTS:
		var angle := TAU * i / SEGMENTS
		var p := Vector3(sin(angle), 0.0, cos(angle)) * radius
		probe.from = center + p + Vector3.UP * 2.2
		probe.to = center + p - Vector3.UP * 5.6
		var hit := space.intersect_ray(probe)
		p.y = hit.position.y - center.y + 0.11 if hit else -0.45
		rim.append(p)
	for i in SEGMENTS + 1:
		var p := rim[i % SEGMENTS]
		_strip(st, p * 0.78, p, float(i) / SEGMENTS, -1.0, 0.0)
	# Reverse around the rim, degenerating the connecting triangles.
	st.set_uv(Vector2(1, 0))
	st.add_vertex(rim[0])
	for i in range(SEGMENTS, -1, -1):
		var p := rim[i % SEGMENTS]
		_strip(st, p, p + Vector3.UP * 0.85, float(i) / SEGMENTS, 0.0, 1.0)
	# The rim owns the entire warning so a canceled cast disappears as a unit.
	var ring := _mount(world, center, st.commit(), tone, 0, SEGMENTS, delay)
	# The core identifies the stationary origin after the attacker boosts away.
	var heart := _mount(ring, center, _crest(0), tone, 0, 12, delay)
	heart.scale = Vector3(2.76, 0.68, 2.76)
	if not UserSettings.reduced_motion:
		heart.create_tween().tween_property(heart, "rotation:y", -0.72, delay)
		FX.burst(ring, center + Vector3.UP * 0.65, {"amount": 23, "radius": 2.1,
			"direction": Vector3.UP, "vel_min": 2.0, "vel_max": 6.5, "spread": 12.0, "lifetime": delay,
			"stretch": 0.56, "width": 0.047, "ramp": FX._ramp([[0, tone], [0.68, Color.WHITE], [1, Color(tone, 0)]])})
	return ring


static func _crest(shape: int) -> ArrayMesh:
	if _meshes.has(shape):
		return _meshes[shape]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in SEGMENTS + 1:
		var u := float(i) / SEGMENTS
		var n := Vector3(sin(TAU * u), 0, cos(TAU * u))
		var bottom := n
		var top := n + Vector3.UP
		if shape == 1:
			top += n * 0.14 + Vector3.UP * (0.23 * sin(12.0 * TAU * u))
		if shape == 3:
			top += n * 0.48
		if shape == 4:
			top -= n * 0.12
		if shape == 6:
			# Twin trails, never a veil across the driver's line of sight.
			var z := 1.0 + absf(2.0 * u - 1.0) * 6.0
			var x := signf(0.5 - u) * (1.15 + 0.26 * z)
			if i == SEGMENTS / 2:
				continue
			bottom = Vector3(x, -0.41, z)
			top = bottom + Vector3(x * 0.21, 1.25, 0.0)
			if i == SEGMENTS / 2 + 1:
				_strip(st, bottom, bottom, u, 0.0, 0.0)
			if i == SEGMENTS / 2 - 1:
				_strip(st, bottom, top, u, 0.0, 1.0)
				_strip(st, top, top, u, 1.0, 1.0)
				continue
		_strip(st, bottom, top, u, 0.0, 1.0)
	_meshes[shape] = st.commit()
	return _meshes[shape]


## One cached strip of faceted Sadu diamonds. Distinct radii and launch
## heights, all spun by a single transform. No transparent full-screen pass.
static func _scatter(world: Node3D, center: Vector3, radius: float, tone: Color, shape: int) -> void:
	if not _meshes.has("scatter"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 88:
			var t := float(i) * 2.399963
			var n := Vector3(sin(t), 0.0, cos(t))
			var pos := n * (0.68 + sin(t * 3.4) * 0.28) + Vector3.UP * sin(4.7 * t) * 0.72
			var span := Vector3.UP * (0.04 + 0.026 * cos(2.3 * t)) + n * 0.018
			var edge := n.cross(Vector3.UP) * 0.007
			for sign_i in [-1.0, 1.0]:
				st.set_color(Color.WHITE if sign_i < 0 else Color(0.61, 0.49, 0.42))
				st.add_vertex(pos + span * sign_i)
				st.add_vertex(pos + edge)
				st.add_vertex(pos - edge)
		_meshes.scatter = st.commit()
	var cloud := _mount(world, center, _meshes.scatter, tone, 7, 0, RELEASE, true)
	var reach := maxf(8.0, radius)
	var inward := shape == 4
	var y := cloud.position.y
	cloud.scale = Vector3.ONE * 0.02
	cloud.create_tween().tween_method(func(t: float) -> void:
		var u := release_phase(t)
		var r := 1.7 + reach * (1.0 - u if inward else u)
		cloud.scale = Vector3(r, lerpf(1.0, 3.6, smoothstep(0.0, 0.48, u)), r)
		cloud.position.y = y + (5.6 - 9.0 * u if inward else 13.0 * u - 14.5 * u * u)
		cloud.rotation.y = u * (2.6 if shape == 3 else -0.98),
		0.0, RELEASE, RELEASE)


static func break_wave(world: Node3D, car: Node3D, variant: String, center: Vector3, radius: float, near: bool) -> void:
	var ink: Color = CarRoster.info(variant).accent
	var shape: int = MOTIFS.get(variant, 1)
	var base := center - Vector3.UP * 0.47
	var motion := not UserSettings.reduced_motion
	if near and motion:
		FX.flash_light(world, center + Vector3.UP * 1.35, ink, 6.25, 12.0, 0.4)
		_scatter(world, center, radius, ink, shape)
		ECHO.play(world, car, center, shape, radius)
	if shape == 5 or shape == 6:
		_guard(car, shape, ink, motion)
		return
	var stretch := near and motion
	var crest := _mount(world, base, _crest(shape), ink, shape, SEGMENTS, 0.76, stretch)
	var h: float = [0.0, 2.35, 1.55, 3.4, 2.1][shape]
	var inward := shape == 4
	var r := radius / 1.48 if shape == 3 else radius
	crest.scale = Vector3(r, h, r) if inward or not motion else Vector3(1.9, h, 1.9)
	if motion:
		var start := crest.scale
		var target := 1.7 if inward else r
		var seconds := RELEASE if stretch else 0.76
		crest.create_tween().tween_method(func(t: float) -> void:
			var u := _clock(t) if stretch else t
			var rise := 1.0 - pow(1.0 - minf(u * 1.26, 1.0), 2)
			crest.rotation.y = (-1.3 if shape == 3 else 0.32) * rise
			crest.scale = start.lerp(Vector3(target, h * 1.25, target), rise),
			0.0, 1.0, seconds)
	if not near or not motion:
		return
	match shape:
		1:  # Red Tide. Cast a low fan of hot metal below the body of the wave.
			_mist(world, base + Vector3.UP * 0.4, Color("ff7525"), 70, 23.0, 1.3)
			var flame := FX.burst(world, center, {"amount": 22, "cloud": 1, "size": 2.58,
				"lifetime": 0.76, "radius": 1.35, "direction": Vector3.RIGHT, "spread": 180,
				"gravity": Vector3.ZERO, "vel_min": 15, "vel_max": 24, "damping": 15,
				"ramp": FX._ramp([[0, Color("ff5724")], [1, Color(1, 0.24, 0.06, 0)]])})
			flame.rotation.x = PI * 0.5
			flame.particle_flag_disable_z = true
		2:  # Whiteout. Separate fins grow out of the cold front.
			_mist(world, center, ink, 48, 24, 2.0)
			_ice(world, base, radius)
		3:  # Sirocco. Peel a second, counter-rotating wisp off the top.
			var dust := _mount(world, center, _crest(shape), ink, shape, SEGMENTS, 0.85)
			dust.scale = Vector3(2.8, 1.4, 2.8)
			var gust := dust.create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			gust.tween_property(dust, "scale", Vector3(r * 0.8, 2.4, r * 0.8), 0.72)
			gust.tween_property(dust, "position:y", dust.position.y + 2.4, 0.81)
			gust.tween_property(dust, "rotation:y", 1.6, 0.79)
			_mist(world, center, ink, 40, 20, 2.0)
		4:  # Black Rain. Condensate falls from a wide field as the rim retracts.
			FX.burst(world, center + Vector3.UP * 8, {"amount": 95, "radius": 8.0,
				"direction": Vector3.DOWN, "lifetime": 0.85, "vel_min": 11, "vel_max": 20,
				"spread": 12, "stretch": 1.38, "width": 0.055, "gravity": Vector3.DOWN * 20.0,
				"ramp": FX._ramp([[0.0, Color.WHITE], [0.33, ink], [1.0, Color(ink, 0)]])})


static func _guard(car: Node3D, shape: int, color: Color, motion: bool) -> void:
	if shape == 6:
		if motion:
			_mount(car, car.global_position, _crest(shape), color, shape, 10, 1.48)
		return
	var plates := _mount(car, car.global_position, _crest(5), color, shape, 12, 0.94)
	plates.position.y = -0.45
	plates.scale = Vector3(2.42, 0.92, 3.55)
	if motion:
		var weld := plates.create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		weld.tween_property(plates, "scale", Vector3(1.46, 1.16, 2.62), 0.55)
		weld.tween_property(plates, "position:y", -0.2, 0.49)


static func _ice(world: Node3D, base: Vector3, radius: float) -> void:
	if not _meshes.has("fins"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in SEGMENTS:
			var t := TAU * i / SEGMENTS
			var n := Vector3(sin(t), 0, cos(t))
			var side := n.cross(Vector3.UP) * 0.025
			var foot := n * 0.91
			var tip := n * 1.06 + Vector3.UP * (1.05 + 0.48 * sin(i * 11.4))
			for sign_i in [-1.0, 1.0]:
				st.set_color(Color("1e73a1") if sign_i < 0 else Color("6bdafd"))
				st.add_vertex(foot + side * sign_i)
				st.add_vertex(n)
				st.set_color(Color.WHITE)
				st.add_vertex(tip)
		_meshes.fins = st.commit()
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ice := MeshInstance3D.new()
	ice.mesh = _meshes.fins
	ice.material_override = mat
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(ice)
	ice.global_position = base
	ice.scale = Vector3(2.0, 0.16, 2.0)
	var rise := ice.create_tween()
	rise.tween_method(func(t: float) -> void:
		var u := release_phase(t)
		var k := 1.0 - pow(1.0 - minf(u * 1.26, 1.0), 2)
		ice.scale = Vector3(1.9, 0.16, 1.9).lerp(Vector3(radius, 1.55, radius), k)
		mat.albedo_color.a = 1.0 - smoothstep(0.48, 0.94, u),
		0.0, RELEASE, RELEASE)
	rise.tween_callback(ice.queue_free)

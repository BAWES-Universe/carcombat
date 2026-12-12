extends Node3D

## A single reusable mesh grows out of the fenders. A second pass over the
## existing body gives every car its own silhouette and leaves the paint intact.
const FX := preload("res://scripts/fx/combat_fx.gd")
const ICE := preload("res://scripts/shaders/ice_prism.gdshader")
const FROST := preload("res://scripts/shaders/hoarfrost.gdshader")
const COLD := Color("63e5ff")

static var _clusters: ArrayMesh
static var _lance: ArrayMesh
static var _cracks: ImageTexture
static var _splinter: ArrayMesh
var _coat := ShaderMaterial.new()
var _prisms := ShaderMaterial.new()
var _parts: Array[MeshInstance3D] = []
var _age := 0.0


## Called as part of the first combat loadout so the first hit doesn't
## generate a noise field and thousands of vertices in the same frame.
static func prewarm() -> void:
	if _cracks == null:
		var field := FastNoiseLite.new()
		field.seed = 965
		field.fractal_type = FastNoiseLite.FRACTAL_NONE
		field.noise_type = FastNoiseLite.TYPE_CELLULAR
		field.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		field.frequency = 0.062
		var img := field.get_seamless_image(192, 192)
		img.generate_mipmaps()
		_cracks = ImageTexture.create_from_image(img)
		_clusters = _crown()


func _ready() -> void:
	var car := get_parent() as Node3D
	prewarm()
	_coat.shader = FROST
	_coat.set_shader_parameter("seams", _cracks)
	_coat.set_shader_parameter("noise_field", FX.cloud_mat().get_shader_parameter("turbulence"))
	var visual := car.get_node_or_null("Visual/Body")
	if visual:
		for part in [visual] + visual.find_children("*", "MeshInstance3D", true, false):
			if part is MeshInstance3D and part.material_overlay == null:
				_parts.append(part)
				part.material_overlay = _coat
	_prisms.shader = ICE
	var shell := MeshInstance3D.new()
	shell.mesh = _clusters
	shell.material_override = _prisms
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)
	advance(0.0, 1.0)
	var fog := FX.burst(self, global_position, {"cloud": 0, "amount": 11, "lifetime": 0.86,
		"size": 1.12, "vel_min": 0.2, "vel_max": 1.5, "gravity": Vector3.UP * 1.5,
		"one_shot": false, "explosiveness": 0.0, "radius": 1.5, "spread": 88.0,
		"ramp": FX._ramp([[0.0, Color(0.27, 0.81, 1, 0)], [0.32, Color(0.64, 0.94, 1, 0.63)],
			[1.0, Color(0.44, 0.84, 1, 0)]])})
	fog.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fog.emission_box_extents = Vector3(1.35, 0.32, 2.2)
	spray(car.get_parent(), global_position, 16)


func advance(delta: float, left: float) -> void:
	_age += delta
	var growth := minf(1.0, 0.21 + _age * 3.6)
	var thaw := 1.0 - smoothstep(0.0, 0.28, left)
	_coat.set_shader_parameter("growth", growth)
	_coat.set_shader_parameter("thaw", thaw)
	_prisms.set_shader_parameter("growth", growth)
	_prisms.set_shader_parameter("thaw", thaw)


func shatter() -> void:
	spray(get_parent().get_parent(), global_position, 36)
	_restore()
	queue_free()


func _exit_tree() -> void:
	_restore()


func _restore() -> void:
	for part in _parts:
		if is_instance_valid(part) and part.material_overlay == _coat:
			part.material_overlay = null
	_parts.clear()


static func spray(world: Node, at: Vector3, count: int) -> void:
	if _splinter == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_crystal(st, Vector3.DOWN * 0.15, Vector3.UP * 0.41, 0.082)
		_splinter = st.commit()
		var mat := ShaderMaterial.new()
		mat.shader = ICE
		_splinter.surface_set_material(0, mat)
	var shards := FX.burst(world, at, {"amount": count, "lifetime": 0.65, "vel_min": 2.0,
		"vel_max": 9.5, "gravity": Vector3.DOWN * 15.0, "spread": 88.0,
		"radius": 1.4 if count > 20 else 0.5,
		"scale_curve": FX._curve([[0.0, 0.57], [0.22, 1.0], [1.0, 0.0]])})
	shards.mesh = _splinter
	shards.angular_velocity_min = -730.0
	shards.angular_velocity_max = 730.0
	shards.particle_flag_align_y = true
	FX.flash_light(world, at + Vector3.UP, COLD, 5.0, 7.0, 0.28)


static func lance() -> MeshInstance3D:
	if _lance == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_crystal(st, Vector3(0, 0, 0.42), Vector3.FORWARD * 1.72, 0.35)
		for i in 5:
			var d := Vector3.UP.rotated(Vector3.FORWARD, TAU * i / 5.0)
			_crystal(st, Vector3.ZERO, d * 0.58 + Vector3.BACK * 1.35, 0.139)
		_lance = st.commit()
		var mat := ShaderMaterial.new()
		mat.shader = ICE
		_lance.surface_set_material(0, mat)
	var prism := MeshInstance3D.new()
	prism.mesh = _lance
	prism.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return prism


static func _crown() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 965
	for side in [-1.0, 1.0]:
		# Fans of splinters around the four wheel arches.
		for wheel in [-1.38, 1.42]:
			for i in 8:
				var z := rng.randf_range(-0.55, 0.55)
				var base := Vector3(side * 0.93, -0.26, wheel + z)
				var axis := Vector3(side * rng.randf_range(0.36, 0.85), rng.randf_range(0.5, 1.39), z)
				_crystal(st, base, axis, rng.randf_range(0.10, 0.25), rng.randf() * 0.19)
		for i in 8:
			var along := rng.randf_range(-1.7, 1.85)
			var base := Vector3(side * 0.67, 0.28 if absf(along) > 0.86 else 0.83, along)
			var axis := Vector3(side * rng.randf_range(0.09, 0.52), rng.randf_range(0.34, 0.9), 0.3)
			_crystal(st, base, axis, rng.randf_range(0.085, 0.19), 0.18 + rng.randf() * 0.23)
		for i in 8:
			var base := Vector3(rng.randf_range(-1.0, 1.0), 0.0, 2.0 * side)
			var axis := Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(0.26, 0.67), side * 0.57)
			_crystal(st, base, axis, rng.randf_range(0.084, 0.18), rng.randf() * 0.3)
	return st.commit()


## Faceted hexagonal prism with a tapered apex, barycentric edges and a root
## shared by all its triangles. No per-crystal nodes, tweens or collision.
static func _crystal(st: SurfaceTool, root: Vector3, axis: Vector3, r: float, delay := 0.0) -> void:
	var radial := axis.cross(Vector3.RIGHT).normalized() * r
	var n := axis.normalized()
	st.set_uv(Vector2(root.x, root.z))
	st.set_uv2(Vector2(root.y, delay))
	for i in 6:
		var a := radial.rotated(n, TAU * i / 6.0)
		var b := radial.rotated(n, TAU * (i + 1) / 6.0)
		var a1 := root + axis * 0.64 + a * 0.7
		var b1 := root + axis * 0.64 + b * 0.7
		_face(st, root + a, root + b, b1, 0.0, 0.0, 0.64)
		_face(st, root + a, b1, a1, 0.0, 0.64, 0.64)
		_face(st, a1, b1, root + axis, 0.64, 0.64, 1.0)


static func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, t0: float, t1: float, t2: float) -> void:
	st.set_normal((b - a).cross(c - a).normalized())
	st.set_color(Color(1, 0, 0, t0))
	st.add_vertex(a)
	st.set_color(Color(0, 1, 0, t1))
	st.add_vertex(b)
	st.set_color(Color(0, 0, 1, t2))
	st.add_vertex(c)

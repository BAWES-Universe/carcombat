extends MeshInstance3D

## One cached mesh of flame roots and cinders. Each camera expands the roots
## independently. No particles to simulate, even in a field of overlapping pools.
const FLAME := preload("res://scripts/shaders/fire_front.gdshader")
const BURN_TAIL := 0.71
static var _layouts := {}
var _mat := ShaderMaterial.new()
var _age := 0.0
var _left := 0.0
var _vehicle := false


func ignite(noise_field: Texture2D, seconds: float, radius := 0.0) -> void:
	_vehicle = radius == 0.0
	_left = BURN_TAIL if _vehicle else seconds
	name = "BurnWake" if _vehicle else "FlameFront"
	var lean := UserSettings.quality == "performance" or "--quality=performance" in OS.get_cmdline_user_args()
	mesh = _layout(_vehicle, lean)
	custom_aabb = AABB(Vector3(-4, -3, -5), Vector3(8, 9, 10)).grow(radius)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	material_override = _mat
	_mat.shader = FLAME
	_mat.set_shader_parameter("turbulence", noise_field)
	_mat.set_shader_parameter("radius", radius)
	_mat.set_shader_parameter("clock", Vector2(0.0, _left))


func rekindle() -> void:
	# Refresh the same moving flame on every confirmed damage tick.
	_left = BURN_TAIL


func _physics_process(delta: float) -> void:
	_age += delta
	_left -= delta
	if _vehicle:
		if _left <= 0.0:
			queue_free()
			return
		var body := get_parent() as RigidBody3D
		if body:
			_mat.set_shader_parameter("drag", (-body.linear_velocity * 0.038).limit_length(1.75))
	_mat.set_shader_parameter("clock", Vector2(_age, _left))


static func _layout(vehicle: bool, lean: bool) -> ArrayMesh:
	var key := Vector2i(int(vehicle), int(lean))
	if _layouts.has(key):
		return _layouts[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 965
	var count := (6 if lean else 10) if vehicle else (21 if lean else 34)
	var embers := (7 if lean else 14) if vehicle else (14 if lean else 29)
	for i in count + embers:
		var seed_value := rng.randf()
		var root: Vector3
		var size: Vector2
		if vehicle:
			# Wheel arches, sills and exhaust. Leave a clear gap above the roof.
			var along := floorf((i % count) * 0.5) / (count * 0.5 - 1.0)
			root = Vector3(1.05 if i % 2 == 1 else -1.05, -0.24 + seed_value * 0.3, lerpf(-1.54, 1.72, along))
			size = Vector2(0.94, rng.randf_range(1.22, 2.04))
		else:
			# A coarse outer ring, smaller tongues just inside the perimeter.
			var angle := i * 2.39996 + seed_value * 0.17
			root = Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(0.54, 0.88)
			size = Vector2(2.72 if lean else 2.32, rng.randf_range(1.95, 3.68))
		if i >= count:
			# A negative height tags the small cinders for the vertex shader.
			size = Vector2(0.046, -0.153) * rng.randf_range(0.69, 1.32)
		st.set_color(Color(seed_value, rng.randf(), 0, 1))
		st.set_uv2(size)
		for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
			st.set_uv(corner)
			st.add_vertex(root)
		for idx in [0, 1, 2, 1, 3, 2]:
			st.add_index(4 * i + idx)
	_layouts[key] = st.commit()
	return _layouts[key]

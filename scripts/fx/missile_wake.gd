extends MeshInstance3D
## A continuous stroke through the last 0.3 seconds of flight. CPU particle
## emission alone leaves metre-long gaps at 24–30 fps. This strips those gaps
## out of turns, including for both of the split-screen cameras.
const WAKE := preload("res://scripts/shaders/missile_wake.gdshader")
const SAMPLES := 19
static var _strip: ArrayMesh
var _points := PackedVector3Array()
var _mat: ShaderMaterial


func ignite(parent: Node, origin: Vector3, color: Color, size: float, field: Texture2D) -> void:
	if _strip == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in SAMPLES:
			for edge in [0.0, 1.0]:
				st.set_uv(Vector2(i / float(SAMPLES - 1), edge))
				st.add_vertex(Vector3(i, edge, 0.0))
		_strip = st.commit()
	mesh = _strip
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = WAKE
	_mat.set_shader_parameter("ink", color)
	_mat.set_shader_parameter("span", size)
	_mat.set_shader_parameter("field", field)
	material_override = _mat
	# The projectile owns the plume until impact. Ignore parent rotation.
	# Culling extent includes bends. Projectile speed never exceeds
	# 52 m/s + 0.5 times car speed for these missile families.
	custom_aabb = AABB(-Vector3.ONE * 28.0, Vector3.ONE * 56.0)
	top_level = true
	position = origin
	parent.add_child(self)
	_points.resize(SAMPLES)
	_points.fill(origin)
	advance(origin)


func advance(tail: Vector3) -> void:
	for i in range(SAMPLES - 1, 0, -1):
		_points[i] = _points[i - 1]
	_points[0] = tail
	_mat.set_shader_parameter("path", _points)
	global_position = tail


func dissipate() -> void:
	var tw := create_tween()
	tw.tween_method(func(t): _mat.set_shader_parameter("cooling", t), 0.0, 1.0, 0.32)
	tw.tween_callback(queue_free)

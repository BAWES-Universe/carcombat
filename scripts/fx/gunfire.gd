extends RefCounted

## A single quad in flight. One shared surface for the white impact
## flash and twelve fragments, without an emitter or a light per hit.
const ART := preload("res://scripts/fx/shot_art.gd")
const BURST := preload("res://scripts/shaders/gun_sparks.gdshader")
const FRAGMENTS := 12
static var _burst: ArrayMesh


static func tracer(color: Color) -> MeshInstance3D:
	var node := ART.lens(color, 0.60, 3.2)
	node.name = "Tracer"
	return node


static func _impact_mesh() -> ArrayMesh:
	if not _burst:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in FRAGMENTS + 1:
			for corner in [Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN, Vector2.ONE]:
				st.set_uv(corner)
				st.set_uv2(Vector2(i, 0))
				st.add_vertex(Vector3(corner.x, corner.y, 0))
			for j in [0, 1, 2, 1, 3, 2]:
				st.add_index(i * 4 + j)
		_burst = st.commit()
	return _burst


static func impact(parent: Node, point: Vector3, normal: Vector3, armor: bool) -> void:
	var node := MeshInstance3D.new()
	node.name = "Ricochet"
	node.mesh = _impact_mesh()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(-Vector3.ONE * 6.0, Vector3.ONE * 12.0)
	var mat := ShaderMaterial.new()
	mat.shader = BURST
	mat.set_shader_parameter("ink", Color(1.0, 0.8, 0.4) if armor else Color(1.0, 0.7, 0.3))
	mat.set_shader_parameter("armor", armor)
	mat.set_shader_parameter("muted", UserSettings.reduced_motion)
	mat.render_priority = 1
	node.material_override = mat
	var axis := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var up := Vector3.RIGHT if absf(axis.y) > 0.98 else Vector3.UP
	parent.add_child(node)
	node.global_transform = Transform3D(Basis.looking_at(-axis, up), point)
	var tw := node.create_tween()
	tw.tween_method(func(t): mat.set_shader_parameter("age", t), 0.0, 0.32, 0.32)
	tw.tween_callback(node.queue_free)

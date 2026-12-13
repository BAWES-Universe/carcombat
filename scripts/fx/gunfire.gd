extends RefCounted

## One reusable surface for each stage. No per-spark nodes, physics,
## dynamic lights or random draws from the simulation.
const ROUND := preload("res://scripts/shaders/hot_tracer.gdshader")
const BURST := preload("res://scripts/shaders/gun_sparks.gdshader")
const LENGTH := 13.0
enum Event { MUZZLE, ARMOR, WORLD }
static var _meshes := {}
static var _round_mat: ShaderMaterial


static func _cards(count: int) -> MeshInstance3D:
	if not _meshes.has(count):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in count:
			for v in [0, 1, 2, 1, 3, 2]:
				var uv := Vector2(v % 2, v / 2)
				st.set_uv(uv)
				st.set_uv2(Vector2(i, 0))
				st.add_vertex(Vector3(uv.x, uv.y, 0))
		_meshes[count] = st.commit()
	var node := MeshInstance3D.new()
	node.mesh = _meshes[count]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func tracer() -> MeshInstance3D:
	if not _round_mat:
		_round_mat = ShaderMaterial.new()
		_round_mat.shader = ROUND
		_round_mat.render_priority = 1
	var node := _cards(2)
	node.name = "Tracer"
	node.material_override = _round_mat
	# Local +Z points back along the segment already swept. The shader
	# uses its length as reach and the transverse scale as brightness.
	node.custom_aabb = AABB(Vector3(-2, -2, -0.2), Vector3(4, 4, 1.4))
	node.scale.z = 0.001
	return node


static func afterglow(node: MeshInstance3D, world: Node, point: Vector3) -> void:
	node.reparent(world)
	node.global_position = point
	# No bright head after contact. A short residual line keeps point-blank
	# hits and low frame rates legible without extending through the wall.
	node.scale.x = 0.72
	var tw := node.create_tween()
	tw.tween_property(node, "scale:x", 0.001, 0.056)
	tw.tween_callback(node.queue_free)


static func burst(parent: Node, point: Vector3, direction: Vector3, event: Event) -> void:
	var muzzle := event == Event.MUZZLE
	var node := _cards(7 if muzzle else 15)
	node.name = "Muzzle" if muzzle else "Ricochet"
	var mat := ShaderMaterial.new()
	mat.shader = BURST
	mat.set_shader_parameter("field", CombatFX.cloud_mat().get_shader_parameter("turbulence"))
	mat.set_shader_parameter("kind", event)
	mat.set_shader_parameter("muted", UserSettings.reduced_motion)
	mat.set_shader_parameter("seed", fposmod(point.dot(Vector3(0.13, 0.71, 0.39)), 1.0))
	mat.render_priority = 1
	node.material_override = mat
	node.custom_aabb = AABB(-Vector3.ONE * 5.0, Vector3.ONE * 10.0)
	var axis := direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	var up := Vector3.RIGHT if absf(axis.y) > 0.98 else Vector3.UP
	parent.add_child(node)
	node.global_transform = Transform3D(Basis.looking_at(-axis, up), point + axis * 0.07)
	var tw := node.create_tween()
	tw.tween_method(func(t): mat.set_shader_parameter("age", t), 0.0, 1.0, 0.082 if muzzle else 0.28)
	tw.tween_callback(node.queue_free)

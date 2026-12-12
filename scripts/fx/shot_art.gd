extends RefCounted
## View-facing flare and ignition streaks, plus a single shared low-poly dart
## per missile family. All effect geometry is visual, outside collision queries.
const LENS := preload("res://scripts/shaders/shot_lens.gdshader")
const WAVE := preload("res://scripts/shaders/pressure.gdshader")
enum Shape { TRACER, TAIL, FLASH }
static var _quad: QuadMesh
static var _inks := {}
static var _bodies := {}


static func _instance(geometry: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = geometry
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _panel() -> MeshInstance3D:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	return _instance(_quad)


## CPU bounds cover the width and length even when the shader turns the
## quad into a ribbon running down local +Z.
static func lens(kind: Shape, color: Color, width: float, reach: float = 1.0) -> MeshInstance3D:
	var mi := _panel()
	var key := Vector2i(kind, color.to_rgba32() >> 8)
	var mat: ShaderMaterial = _inks.get(key)
	if not mat:
		mat = ShaderMaterial.new()
		mat.shader = LENS
		mat.set_shader_parameter("kind", kind)
		mat.set_shader_parameter("ink", color)
		# Visible above our own smoke, still occluded by scenery.
		mat.render_priority = 1
		if _inks.size() < 64:
			_inks[key] = mat
	mi.material_override = mat
	mi.scale = Vector3(width, width, reach)
	mi.custom_aabb = AABB(-Vector3.ONE * 0.75, Vector3.ONE * 1.5)
	return mi


## A glowing skirt fronts the physical dust kicked up by detonation. Use a
## real world-space plane, visible from all players' cameras and depth tested.
static func pressure(parent: Node, pos: Vector3, size: float, accent: Color, noise: Texture2D) -> void:
	var pane := _panel()
	var mat := ShaderMaterial.new()
	mat.shader = WAVE
	mat.set_shader_parameter("ink", accent)
	mat.set_shader_parameter("field", noise)
	pane.material_override = mat
	pane.rotation.x = -PI * 0.5
	pane.scale = Vector3.ONE * size * 2.0
	parent.add_child(pane)
	pane.global_position = pos + Vector3.UP * 0.14
	var tw := pane.create_tween()
	tw.tween_property(pane, "scale", Vector3.ONE * size * 18.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(t): mat.set_shader_parameter("age", t), 0.0, 1.0, 0.55)
	tw.tween_callback(pane.queue_free)


static func missile(family: String, accent: Color) -> MeshInstance3D:
	if not _bodies.has(family):
		_bodies[family] = _dart(family, accent)
	return _instance(_bodies[family])


static func _facet(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## Cut a dart silhouette, twin luminous bands and swept fins into one mesh.
## Homing rounds have three vanes and Power gets a wider, blunt gold nose.
static func _dart(family: String, accent: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var power := family == "POWER"
	var bands := [Vector2(0.0, -0.80), Vector2(0.15 if power else 0.10, -0.43),
		Vector2(0.16, -0.32), Vector2(0.16, -0.22), Vector2(0.16, 0.29),
		Vector2(0.16, 0.38), Vector2(0.11, 0.57), Vector2(0.0, 0.57)]
	var metal := Color("404760")
	var paint := [accent, Color("231e29"), accent, metal, accent, Color("191620"), Color.WHITE]
	for i in 12:
		var axis := Vector3.RIGHT.rotated(Vector3.BACK, TAU * i / 12.0)
		var next := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (i + 1) / 12.0)
		for j in paint.size():
			var a: Vector2 = bands[j]
			var b: Vector2 = bands[j+1]
			var from := Vector3.BACK * a.y
			var to := Vector3.BACK * b.y
			if a.x > 0.0:
				_facet(st, from + axis * a.x, to + axis * b.x, from + next * a.x, paint[j])
			if b.x > 0.0:
				_facet(st, to + axis * b.x, to + next * b.x, from + next * a.x, paint[j])
		if i % (4 if family == "HOMING" else 3) == 0:
			var tip := Vector3.BACK * 0.62 + axis * (0.49 if power else 0.39)
			var root := Vector3.FORWARD * 0.17 + axis * 0.15
			var base := Vector3.BACK * 0.46 + axis * 0.12
			_facet(st, root, base, tip, metal)
			_facet(st, root, tip, tip - Vector3.BACK * 0.16, accent)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.34
	mat.metallic = 0.31
	st.set_material(mat)
	return st.commit()

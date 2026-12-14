extends RefCounted
## View-facing flare and ignition streaks, plus a single shared low-poly dart
## per missile family. All effect geometry is visual, outside collision queries.
const LENS := preload("res://scripts/shaders/shot_lens.gdshader")
const TRACER := preload("res://scripts/shaders/hot_tracer.gdshader")
const WAVE := preload("res://scripts/shaders/pressure.gdshader")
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


static func lens(color: Color, width: float, reach := 0.0) -> MeshInstance3D:
	var mi := _panel()
	var streak := reach > 0.0
	var key := Vector2i(int(streak), color.to_rgba32() >> 8)
	var mat: ShaderMaterial = _inks.get(key)
	if not mat:
		mat = ShaderMaterial.new()
		mat.shader = TRACER if streak else LENS
		mat.set_shader_parameter("ink", color)
		# Visible above our own smoke, still occluded by scenery.
		mat.render_priority = 1
		if _inks.size() < 64:
			_inks[key] = mat
	mi.material_override = mat
	mi.scale = Vector3(width, width, reach if streak else 1.0)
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
	var node := _instance(_bodies[family])
	# Bounds include the view-dependent wing span.
	node.custom_aabb = AABB(Vector3(-2, -2, -2.6), Vector3(4, 4, 3.6))
	return node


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
	var bands := [Vector2(0.0, -1.12), Vector2(0.22 if power else 0.12, -0.59),
		Vector2(0.23, -0.32), Vector2(0.23, -0.22), Vector2(0.23, 0.29),
		Vector2(0.23, 0.38), Vector2(0.11, 0.57), Vector2(0.0, 0.57)]
	var metal := Color("202539")
	var paint := [accent, Color("231e29"), accent, metal, accent, Color("191620"), Color.WHITE]
	if family == "ROCKET":
		# The long rearward X read like a cursor in the chase view.
		# Round out the silhouette with a dark collar and a bright band.
		bands = [Vector2(0.0, -1.12), Vector2(0.21, -0.77), Vector2(0.28, -0.58),
			Vector2(0.28, -0.46), Vector2(0.28, 0.12), Vector2(0.35, 0.25),
			Vector2(0.35, 0.51), Vector2(0.26, 0.57), Vector2(0.0, 0.57)]
		paint = [accent, Color("333546"), Color("eadab8"), metal, accent, Color("342935"), accent, Color.WHITE]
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
	# The old paper-thin fins vanished when viewed from the back. Give
	# them a dark trailing face and a strip of paint along the wing tip.
	var vanes := 3 if family == "HOMING" else 4
	for i in vanes:
		var angle := TAU * i / vanes + (PI * 0.25 if family == "ROCKET" else 0.0)
		var radial := Vector3.UP.rotated(Vector3.BACK, angle)
		var side := radial.cross(Vector3.BACK)
		var tip := radial * (0.86 if family == "HOMING" else 0.66) + Vector3.BACK * 0.72
		var base := radial * 0.19 + Vector3.BACK * 0.45
		var root := base + Vector3.FORWARD * 0.72
		for sign_x in [-1.0, 1.0]:
			var edge := side * float(sign_x)
			var a := base + edge * 0.14
			var b := tip + edge * 0.075
			var c := b + Vector3.FORWARD * 0.24
			_facet(st, a, b, c, accent)
			_facet(st, a, c, root, metal)
			_facet(st, a, root, base, metal)
			_facet(st, a, base, tip, metal)
			_facet(st, a, tip, b, metal)
			_facet(st, b, tip, c, accent)
			_facet(st, c, tip, tip + Vector3.FORWARD * 0.24, accent)
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/arcade_dart.gdshader")
	st.set_material(mat)
	return st.commit()

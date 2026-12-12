extends MeshInstance3D
## Six points, a dark enamel band and two bright rims. One instanced marker per
## match. Its axis is fixed to the sky even when the marked driver is tumbling.
const GOLD := Color("ffba23")
const LIGHT := Color("ffe288")
const EDGE := Color("b3490e")
const INK := Color("201720")
const SIDES := 12


func _ready() -> void:
	name = "BountyCrown"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SIDES:
		var a := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / SIDES)
		var b := Vector3.RIGHT.rotated(Vector3.UP, TAU * (i + 1) / SIDES)
		var va := a * 0.8
		var vb := b * 0.8
		var bright := i % 2 == 0
		_strip(surface, va, vb, va + Vector3.UP * 0.10, vb + Vector3.UP * 0.10, LIGHT)
		_strip(
			surface, va + Vector3.UP * 0.10, vb + Vector3.UP * 0.10, va + Vector3.UP * 0.22, vb + Vector3.UP * 0.22, INK
		)
		var ta := a * 0.89 + Vector3.UP * 0.46
		var tb := b * 0.89 + Vector3.UP * 0.46
		_strip(surface, va + Vector3.UP * 0.22, vb + Vector3.UP * 0.22, ta, tb, GOLD if bright else EDGE)
		surface.set_color(LIGHT if bright else GOLD)
		surface.add_vertex(ta)
		surface.add_vertex(tb)
		surface.add_vertex((a if bright else b) * 1.13 + Vector3.UP * 1.13)
	mesh = surface.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.45, 1.45, 1.45)
	material_override = mat


func _strip(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	st.set_color(color)
	for p in [a, b, c, b, d, c]:
		st.add_vertex(p)


func place(driver, clock: float) -> void:
	visible = is_instance_valid(driver)
	if visible:
		global_position = driver.car.global_position + Vector3.UP * (3.3 + 0.14 * sin(clock * 3.5))
		rotation.y = clock * 1.25

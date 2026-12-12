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


## Hover this far above the crowned car's roof (crown base), plus a small bob.
const ROOF_GAP := 0.32
var _roof_of := {}   ## car instance id -> roof height above the car origin (m)


func place(driver, clock: float) -> void:
	visible = is_instance_valid(driver)
	if visible:
		var car: Node3D = driver.car
		var roof := _roof(car)
		# Ride the roof in the car's own up axis so the crown stays on it over bumps and ramps,
		# but keep the crown itself upright.
		var up := car.global_transform.basis.y.normalized()
		if up.y < 0.3:
			up = Vector3.UP   # tumbling or upside down: hover straight above instead
		global_position = car.global_position + up * roof + Vector3.UP * (ROOF_GAP + 0.08 * sin(clock * 3.5))
		rotation = Vector3(0, clock * 1.25, 0)


## Highest point of the car's visible body in its local frame, measured once per car.
func _roof(car: Node3D) -> float:
	var id := car.get_instance_id()
	if _roof_of.has(id):
		return _roof_of[id]
	var top := -INF
	var inv := car.global_transform.affine_inverse()
	# Only bodywork belongs in the roof measurement. A muzzle flare can
	# briefly extend a metre above the roof, especially on the first kill.
	var body := car.get_node_or_null("Visual")
	if body == null:
		body = car  # Primitive fallback cars have no Visual subtree.
	for m in body.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi == null or not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var bb: AABB = (inv * mi.global_transform) * mi.get_aabb()
		if bb.size.length() > 12.0:   # skip effect / shadow helpers
			continue
		top = maxf(top, bb.end.y)
	if not is_finite(top) or top < 0.4 or top > 3.5:
		top = 1.5
	_roof_of[id] = top
	return top

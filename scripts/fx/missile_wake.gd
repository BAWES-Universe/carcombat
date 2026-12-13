extends MeshInstance3D

## One draw per shot, including the hot core, contrail and the light at its
## leading end. Record in world space at the simulation rate, not render FPS.
const WAKE := preload("res://scripts/shaders/missile_wake.gdshader")
const SAMPLES := 25
enum Style { ROCKET, HOMING, POWER, ICE, EMBER }

static var _strips := {}
var _points := PackedVector3Array()
var _mat: ShaderMaterial


static func _mesh(twin: bool) -> ArrayMesh:
	if _strips.has(twin):
		return _strips[twin]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	# UV.x increases from the shot back through its history. Draw oldest
	# first, then the two vane tracks (Homing only), then the ignition.
	for layer in [0, 1, 2, 3]:
		if not twin and layer in [1, 2]:
			continue
		var steps := 1 if layer == 3 else SAMPLES - 1
		for i in range(steps, -1, -1):
			for edge in 2:
				var uv := Vector2(float(i) / steps, edge)
				st.set_uv(uv)
				st.set_uv2(Vector2(layer, 0))
				st.add_vertex(Vector3(uv.x, uv.y, 0))
			if i > 0:
				for offset in [0, 1, 2, 1, 3, 2]:
					st.add_index(base + offset)
			base += 2
	_strips[twin] = st.commit()
	return _strips[twin]


func ignite(parent: Node3D, origin: Vector3, style: Style, body_scale := 1.0) -> void:
	mesh = _mesh(style == Style.HOMING)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = WAKE
	_mat.set_shader_parameter("style", style)
	_mat.set_shader_parameter("body_scale", body_scale)
	_mat.set_shader_parameter("field", CombatFX.cloud_mat().get_shader_parameter("turbulence"))
	# The flare must read against transparent smoke and floating pickup art.
	# All three layers still depth test against cars, terrain and cover.
	_mat.render_priority = 2
	material_override = _mat
	# Four tenths of a second at up to 85 + 0.3 * boost speed, plus spread.
	custom_aabb = AABB(-Vector3.ONE * 48.0, Vector3.ONE * 96.0)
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


func dissipate(world: Node) -> void:
	# Detach before the owner goes away. The bright head vanishes on the
	# hit tick, leaving just a short, cooling trace of the approach.
	reparent(world)
	_mat.set_shader_parameter("spent", true)
	var tw := create_tween()
	tw.tween_method(func(t): _mat.set_shader_parameter("cooling", t), 0.0, 1.0, 0.32)
	tw.tween_callback(queue_free)

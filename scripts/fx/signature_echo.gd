extends MeshInstance3D
## The second beat of a signature. All airborne streamers in a cast share
## one draw. No collision shapes, screen capture, particles or light nodes.
const INK := preload("res://scripts/shaders/signature_echo.gdshader")
const GROUP := &"signature_echoes"
const SECONDS := [0.0, 3.12, 2.48, 3.0, 2.64, 1.78, 2.0]
const STREAMS := 18
const STEPS := 22
static var _loom: ArrayMesh

var _age := 0.0
var _span := 0.0
var _ink: ShaderMaterial


## UV describes the cross-section of a trailing strand. UV2 distinguishes
## the lanes. The vertex shader directs the same topology through six paths.
static func _mesh() -> ArrayMesh:
	if _loom:
		return _loom
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in STREAMS:
		var hash_i := fposmod(0.618034 * i, 1.0)
		var start := i * (STEPS + 1) * 2
		for j in STEPS + 1:
			for k in 2:
				st.set_uv(Vector2(float(j) / STEPS, k))
				st.set_uv2(Vector2(i, hash_i))
				st.add_vertex(Vector3(j, k, i))
			if j > 0:
				var a := start + (j - 1) * 2
				for offset in [0, 1, 2, 2, 1, 3]:
					st.add_index(a + offset)
	_loom = st.commit()
	_loom.custom_aabb = AABB(Vector3(-24, -5, -24), Vector3(48, 20, 48))
	return _loom


static func play(world: Node3D, car: Node3D, center: Vector3, shape: int, radius: float) -> void:
	if UserSettings.reduced_motion or DisplayServer.get_name() == "headless":
		return
	# Hold down transparent overdraw during mass casts. This layer never
	# contains the tell, the active guard or the damage confirmation.
	var lean := UserSettings.quality == "performance" or "--quality=performance" in OS.get_cmdline_user_args()
	var budget := 2 if lean else 4
	if world.get_tree().get_node_count_in_group(GROUP) >= budget:
		return
	var echo := new()
	echo.mesh = _mesh()
	echo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	echo._ink = ShaderMaterial.new()
	echo._ink.shader = INK
	echo._ink.set_shader_parameter("kit", shape)
	echo._ink.set_shader_parameter("reach", radius)
	echo._ink.set_shader_parameter("turbulence", CombatFX.cloud_mat().get_shader_parameter("turbulence"))
	echo.material_override = echo._ink
	echo._span = SECONDS[shape]
	if radius > 0.0:
		world.add_child(echo)
		echo.global_position = center
	else:
		car.add_child(echo)
	echo.add_to_group(GROUP)


func _process(delta: float) -> void:
	_age += delta
	if _age >= _span or UserSettings.reduced_motion:
		queue_free()
		return
	_ink.set_shader_parameter("phase", _age / _span)

extends RefCounted

## The existing hero car stripped down to a buckled, burned-out chassis.
## All surviving surfaces and wheel positions are baked once into a single
## shared mesh. The game still uses its original simple cover collision.
const CHAR := preload("res://scripts/shaders/charred.gdshader")
const CINDERS := preload("res://scripts/shaders/cinder_bed.gdshader")
static var _shell: ArrayMesh
static var _scorch: PlaneMesh


static func create(field: Texture2D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	if _shell == null:
		_shell = _bake(field)
		_scorch = PlaneMesh.new()
		_scorch.size = Vector2(5.3, 7.35)
		var mat := ShaderMaterial.new()
		mat.shader = CINDERS
		mat.set_shader_parameter("field", field)
		_scorch.material = mat
	mi.mesh = _shell
	# The collision husk settles 35 cm above the ground. Keep the
	# contact burn level even when the shell tips on its axle.
	var bed := MeshInstance3D.new()
	bed.mesh = _scorch
	bed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(bed)
	bed.ready.connect(func():
		bed.global_transform = Transform3D(Basis(Vector3.UP, mi.global_rotation.y),
			mi.global_position - Vector3.UP * 0.323)
	, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	return mi


static func _bake(field: Texture2D) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append(st, CarVisual.BODY_PATH, [Transform3D.IDENTITY])
	var wheels: Array[Transform3D] = []
	for mount in CarVisual.WHEEL_XZ:
		var side := signf(mount.x)
		var rot := Basis(Vector3.UP, PI if side < 0 else 0.0)
		rot = rot.rotated(Vector3.BACK, side * (0.5 if mount.y < 0 else -0.15))
		wheels.append(Transform3D(rot.scaled(Vector3(0.96, 0.76, 0.97)), Vector3(mount.x, -0.05, mount.y)))
	_append(st, CarVisual.WHEEL_PATH, wheels)
	var mat := ShaderMaterial.new()
	mat.shader = CHAR
	mat.set_shader_parameter("turbulence", field)
	st.set_material(mat)
	return st.commit()


static func _append(st: SurfaceTool, path: String, transforms: Array) -> void:
	var scene := load(path) as PackedScene
	var root := scene.instantiate()
	for part in root.find_children("*", "MeshInstance3D", true, false):
		var src: Mesh = part.mesh
		for i in src.get_surface_count():
			var mat := src.surface_get_material(i)
			# Blown-out windows and torn-off armour expose the cage.
			if mat and mat.resource_name in ["Glass", "Gunmetal", "Armor", "LightHead", "LightTail"]:
				continue
			for xf in transforms:
				st.append_from(src, i, xf * part.transform)
	root.free()

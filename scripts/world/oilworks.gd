extends RefCounted

## Visual kit shared by the two oil fields. The large structures are assembled in
## local frames and baked into batches of steelwork, cylinders and lamp lenses.
const GROUND := preload("res://scripts/shaders/oil_ground.gdshader")
const BURNER := preload("res://scripts/shaders/oil_flame.gdshader")
const STEEL := Color("403e42")
const RUST := Color("923b20")
const GOLD := Color("f0a22a")
const WHITE := Color("e8d6bf")
const LIGHT := Color("ffad52")
const SIGNAL := Color("ff320e")
const EMERALD := Color("419083")

var frame := Transform3D.IDENTITY
var batches := {}
static var _noise: Texture2D


static func floor_mat(refinery: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GROUND
	m.set_shader_parameter("sand", preload("res://assets/textures/sand/diffuse.jpg"))
	m.set_shader_parameter("sand_bumps", preload("res://assets/textures/sand/normal.jpg"))
	m.set_shader_parameter("tarmac", preload("res://assets/textures/concrete/diffuse.jpg"))
	m.set_shader_parameter("refinery", refinery)
	m.set_shader_parameter("earth", Color("ecd5b1") if refinery else Color("e9a67f"))
	m.set_shader_parameter("seal", Color("967753") if refinery else Color("8f7775"))
	return m


static func flame(parent: Node3D, base: Vector3, width: float, height: float, soot := 1.0) -> void:
	if not _noise:
		var noise := FastNoiseLite.new()
		noise.seed = 421
		noise.frequency = 0.054
		noise.fractal_octaves = 4
		var img := noise.get_seamless_image(128, 128)
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	var jet := MeshInstance3D.new()
	var ribbon := QuadMesh.new()
	ribbon.size = Vector2(width * 3.0, height * 3.1)
	var mat := ShaderMaterial.new()
	mat.shader = BURNER
	mat.set_shader_parameter("turbulence", _noise)
	mat.set_shader_parameter("phase", base.x * 0.3 + base.z)
	mat.set_shader_parameter("soot", soot)
	ribbon.material = mat
	jet.mesh = ribbon
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.position = base + Vector3.UP * (ribbon.size.y * 0.5 - 0.25)
	jet.extra_cull_margin = width * 1.5
	parent.add_child(jet)


func box(pos: Vector3, size: Vector3, color: Color, luminous := false, basis := Basis.IDENTITY) -> void:
	_add("lamp" if luminous else "steel", pos, basis.scaled_local(size), color)


func stack(pos: Vector3, radius: float, height: float, color: Color) -> void:
	_add("pipe", pos + Vector3.UP * height * 0.5, Basis.from_scale(Vector3(radius, height, radius)), color)


func beam(a: Vector3, b: Vector3, width: float, color: Color, depth := 0.0) -> void:
	var delta := b - a
	var axis := Basis(Quaternion(Vector3.BACK, delta.normalized()))
	box((a + b) * 0.5, Vector3(width, depth if depth > 0 else width, delta.length()), color, false, axis)


func _add(kind: String, pos: Vector3, basis: Basis, color: Color) -> void:
	if not batches.has(kind):
		batches[kind] = []
	batches[kind].append([frame * Transform3D(basis, pos), color])


func flush(parent: Node3D, shadows := false) -> void:
	for kind in batches:
		var items: Array = batches[kind]
		var mesh := MultiMesh.new()
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_colors = true
		if kind == "pipe":
			var pipe := CylinderMesh.new()
			pipe.radial_segments = 12
			pipe.rings = 0
			pipe.top_radius = 1
			pipe.bottom_radius = 1
			pipe.height = 1
			mesh.mesh = pipe
		else:
			mesh.mesh = BoxMesh.new()
		mesh.instance_count = items.size()
		for i in items.size():
			mesh.set_instance_transform(i, items[i][0])
			mesh.set_instance_color(i, items[i][1])
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.68
		mat.metallic = 0.36
		if kind == "lamp":
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(2.4, 2.4, 2.4)
		var batch := MultiMeshInstance3D.new()
		batch.multimesh = mesh
		batch.material_override = mat
		if kind == "lamp" or not shadows:
			batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(batch)
	batches.clear()
	frame = Transform3D.IDENTITY

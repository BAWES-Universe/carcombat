extends RefCounted
## Static, collision-free parts of the two waterfront maps. One GPU batch per material,
## shape and district. Detail in the distance never enters the shadow passes.
const COARSE := preload("res://assets/textures/concrete/diffuse.jpg")
const GRAIN := preload("res://assets/textures/concrete/normal.jpg")
const WHITE := Color("fbe4bb")
const INK := Color("192434")
const LIGHT := Color("ffb659")
const MARINE := Color("16868a")
const RUST := Color("ae462e")
const STEEL := Color("48596a")
const BRASS := Color("c4843a")
const RED := Color("fb4626")
const CITRUS := Color("ffc032")

var rng := RandomNumberGenerator.new()
var _groups := {}
var _mesh := {}
var _mats := {}


static func paving(plant: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/shaders/coastal_paving.gdshader")
	m.set_shader_parameter("pavement", COARSE)
	m.set_shader_parameter("grain", GRAIN)
	m.set_shader_parameter("plant", plant)
	return m


static func water(brine: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/shaders/coastal_water.gdshader")
	m.set_shader_parameter("grain", GRAIN)
	m.set_shader_parameter("brine", brine)
	return m


func _init() -> void:
	_mesh.box = BoxMesh.new()
	var cyl := CylinderMesh.new()
	cyl.radial_segments = 7 if PostFX.quality() == "performance" else 12
	cyl.rings = 0
	cyl.height = 1
	_mesh.pipe = cyl
	var shell := ShaderMaterial.new()
	shell.shader = preload("res://scripts/shaders/coastal_shell.gdshader")
	shell.set_shader_parameter("pavement", COARSE)
	_mats.box = shell
	_mats.pipe = shell
	var glow := StandardMaterial3D.new()
	glow.vertex_color_use_as_albedo = true
	glow.vertex_color_is_srgb = true
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.85, 1.85, 1.85)
	_mats.light = glow
	_mesh.light = _mesh.box


func instance(key: StringName, p: Vector3, basis: Basis, col: Color) -> void:
	if not _groups.has(key):
		_groups[key] = []
	_groups[key].append([Transform3D(basis, p), col])


func box(p: Vector3, size: Vector3, col: Color, rot := Basis.IDENTITY, lit := false) -> void:
	instance(&"light" if lit else &"box", p, rot.scaled_local(size), col)


func strut(a: Vector3, b: Vector3, width: float, color: Color, lit := false) -> void:
	var dir := b - a
	box(
		(a + b) * 0.5,
		Vector3(width, width, dir.length()),
		color,
		Basis(Quaternion(Vector3.BACK, dir.normalized())),
		lit
	)


func pipe(a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var dir := b - a
	var rot := Basis(Quaternion(Vector3.UP, dir.normalized()))
	instance(&"pipe", (a + b) * 0.5, rot.scaled_local(Vector3(r * 2, dir.length(), r * 2)), col)


func finish(parent: Node3D, shadows := true) -> void:
	for key in _groups:
		var group: Array = _groups[key]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.use_colors = true
		batch.mesh = _mesh[key]
		batch.instance_count = group.size()
		for i in group.size():
			batch.set_instance_transform(i, group[i][0])
			batch.set_instance_color(i, group[i][1])
		var node := MultiMeshInstance3D.new()
		node.multimesh = batch
		node.material_override = _mats[key]
		if not shadows or key == &"light":
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(node)
	_groups.clear()


func lettering(parent: Node3D, text: String, p: Vector3, yaw: float, size: float, col: Color) -> void:
	var label := Label3D.new()
	label.font = HudIcons.display_font()
	label.text = text
	label.font_size = 80
	label.pixel_size = size / 80.0
	label.outline_size = 0
	label.position = p
	label.rotation.y = yaw
	label.modulate = col
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)

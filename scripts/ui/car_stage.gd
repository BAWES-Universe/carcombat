extends SubViewport
class_name CarStage

## A tiny isolated 3D "photo studio" (own World3D) that renders one or more CarVisual models for
## UI: the HUD portrait, the car-select turntable and the results podium (#32). The arena world is
## never touched, so lights and cameras here cannot leak into the game.
##
##     var st := CarStage.new(); st.size = Vector2i(256, 256); add_child(st)
##     st.add_car("raider", Vector3.ZERO, 0.6)   # returns the CarVisual
##     texture_rect.texture = st.get_texture()

var cam: Camera3D
var key: DirectionalLight3D
var cars: Array = []
var root3d: Node3D
var _studio: Environment
var _bay_stencil: Label3D
var _rim_mat: StandardMaterial3D
var _side_light: OmniLight3D


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root3d = Node3D.new()
	root3d.name = "Stage"
	add_child(root3d)
	var env := Environment.new()
	_studio = env
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.5, 0.48)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 3.0
	var we := WorldEnvironment.new()
	we.environment = env
	root3d.add_child(we)
	key = DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, -35, 0)
	key.light_color = Color(1.0, 0.86, 0.7)
	key.light_energy = 2.2
	root3d.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-15, 150, 0)
	rim.light_color = Color(1.0, 0.45, 0.15)
	rim.light_energy = 2.6
	root3d.add_child(rim)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-10, 60, 0)
	fill.light_color = Color(0.5, 0.6, 0.9)
	fill.light_energy = 0.6
	root3d.add_child(fill)
	cam = Camera3D.new()
	cam.fov = 32.0
	cam.current = true
	root3d.add_child(cam)
	look(Vector3(4.6, 2.1, 5.2), Vector3(0, 0.35, 0))


func look(from: Vector3, at: Vector3) -> void:
	cam.position = from
	if not from.is_equal_approx(at):
		cam.look_at_from_position(from, at, Vector3.UP)


func add_car(variant: String, pos: Vector3 = Vector3.ZERO, yaw: float = 0.0, paint = null) -> Node3D:
	var v: Node3D
	if CarVisual.is_available():
		v = CarVisual.new()
		v.variant = variant
	else:
		v = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.0, 0.8, 4.2)
		(v as MeshInstance3D).mesh = bm
	v.position = pos
	v.rotation.y = yaw
	root3d.add_child(v)
	if paint != null and v.has_method("set_paint"):
		v.set_paint(paint)
	cars.append(v)
	return v


func clear_cars() -> void:
	for c in cars:
		if is_instance_valid(c):
			c.queue_free()
	cars.clear()


## Simple dark plinth / podium block under a car.
func add_block(pos: Vector3, size: Vector3, col: Color, emit: Color = Color.BLACK) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.6
	m.metallic = 0.4
	if emit != Color.BLACK:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = 1.6
	mi.material_override = m
	mi.position = pos
	root3d.add_child(mi)
	return mi


func add_disc(pos: Vector3, radius: float, h: float, col: Color, glow: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius * 1.04
	cm.height = h
	cm.radial_segments = 48
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.6
	m.roughness = 0.45
	mi.material_override = m
	mi.position = pos
	root3d.add_child(mi)
	var rim := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = radius * 0.98
	tm.outer_radius = radius * 1.04
	rim.mesh = tm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = glow
	rim.material_override = gm
	_rim_mat = gm
	rim.position = pos + Vector3(0, h * 0.5, 0)
	root3d.add_child(rim)
	return mi


## Car select only. The tiny HUD and lobby portraits keep the original three-light rig.
## One shadow caster. A batch of painted steel and a second batch of strip lights make
## up the service bay, independent of the currently loaded arena.
func add_garage() -> void:
	transparent_bg = false
	cam.fov = 32.0
	look(Vector3(1.67, 1.96, 9.85), Vector3(1.67, 0.74, 0))
	key.rotation_degrees = Vector3(-52, 30, 0)
	key.light_energy = 2.5
	key.light_color = Color("d5e7ff")
	key.shadow_enabled = true
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 16
	key.shadow_bias = 0.085
	key.shadow_normal_bias = 1.6
	var env := _studio
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("070d14")
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("111629")
	sky_mat.sky_horizon_color = Color("acd1ed")
	sky_mat.ground_horizon_color = Color("dcb687")
	sky_mat.ground_bottom_color = Color("0e1721")
	sky.sky_material = sky_mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_color = Color("8393b1")
	env.ambient_light_energy = 0.38
	env.glow_enabled = msaa_3d != Viewport.MSAA_DISABLED
	env.glow_intensity = 0.42
	var floor_mesh := add_block(Vector3(0, -0.48, 0), Vector3(24, 0.5, 26), Color("323641"))
	var finish: StandardMaterial3D = floor_mesh.material_override
	finish.albedo_texture = preload("res://assets/textures/concrete/diffuse.jpg")
	finish.normal_enabled = true
	finish.normal_texture = preload("res://assets/textures/concrete/normal.jpg")
	finish.uv1_scale = Vector3(4, 4, 1)
	finish.roughness = 0.41
	add_disc(Vector3(0, -0.106, 0), 2.96, 0.21, Color("252e38"), Color("e86a20"))
	var beams: Array = []
	var lights: Array = []
	# Steel shutters, painted gantry rails and light boxes along the back wall.
	for i in range(-4, 6):
		var x := i * 1.78
		var panel := Color("253144") if i % 2 == 0 else Color("1f2b39")
		beams.append([Vector3(x, 2.78, -5), Vector3(1.76, 6.22, 0.15), panel])
		beams.append([Vector3(x - 0.86, 2.78, -4.84), Vector3(0.08, 6.22, 0.24), Color("131b24")])
		for j in range(1, 6):
			beams.append([Vector3(x, j * 0.82, -4.91), Vector3(1.73, 0.052, 0.033), Color("080a0d")])
		for y in [0.18, 3.5, 4.2]:
			lights.append([Vector3(x, y, -4.74), Vector3(1.68, 0.05, 0.05), Color("ff7022") if y < 1 else Color("98dafa")])
	for side in [-1, 1]:
		var x: float = 3.73 * side
		beams.append([Vector3(x, 2.7, -3.1), Vector3(0.58, 6, 0.64), Color("121a26")])
		beams.append([Vector3(x, 0.6, -3.1), Vector3(0.84, 1.68, 0.84), Color("c85418")])
		for j in 5:
			beams.append([Vector3(x, 0.26 + j * 0.21, -2.66), Vector3(0.78, 0.12, 0.025), Color("131927")])
		for j in 3:
			lights.append([Vector3(x - side * j * 0.12, 2.75, -2.75), Vector3(0.063, 2.45, 0.064), Color("b9edff")])
		for j in 10:
			beams.append([Vector3(x, -0.20, j - 3.0), Vector3(0.27, 0.02, 0.55), Color("ff8a36")])
	for i in 44:
		var a := TAU * i / 44
		beams.append([Vector3(2.70 * sin(a), 0.005, 2.70 * cos(a)), Vector3(0.042, 0.012, 0.26), Color("a2a7a3"), a])
	_batch(beams, false)
	_batch(lights, true)
	var stencil := Label3D.new()
	_bay_stencil = stencil
	stencil.text = "KWT    /    27"
	stencil.font = HudIcons.display_font()
	stencil.font_size = 162
	stencil.outline_size = 0
	stencil.modulate = Color("8ca0b2")
	stencil.pixel_size = 0.0044
	stencil.position = Vector3(0.15, 2.9, -4.68)
	root3d.add_child(stencil)
	for side in [-1, 1]:
		var light := OmniLight3D.new()
		light.position = Vector3(side * 3.3, 2.3, -1.6)
		light.light_color = Color("74d6fc") if side == -1 else Color("ff6a19")
		light.omni_range = 6.5
		light.light_energy = 5.5
		root3d.add_child(light)
		if side == 1:
			_side_light = light


## The industrial stencil and floor halo use the car's painted number and colors.
func set_bay(variant: String, pearl: bool) -> void:
	var info := CarRoster.info(variant)
	var tint: Color = Color("7be9e5") if pearl else info.accent
	_bay_stencil.text = "KWT    /    %02d" % info.number
	_bay_stencil.modulate = Color("9eabbf").lerp(tint, 0.28)
	_rim_mat.albedo_color = tint
	_side_light.light_color = tint


func _batch(parts: Array, lit: bool) -> void:
	var batch := MultiMeshInstance3D.new()
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.64
	mat.metallic = 0.38
	if lit:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mat.emission = Color.WHITE
		mat.emission_energy_multiplier = 2.2
	var box := BoxMesh.new()
	box.material = mat
	var mm := MultiMesh.new()
	mm.mesh = box
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.instance_count = parts.size()
	for i in parts.size():
		var elt: Array = parts[i]
		var axes := Basis(Vector3.UP, elt[3] if elt.size() > 3 else 0.0)
		mm.set_instance_transform(i, Transform3D(axes.scaled_local(elt[1]), elt[0]))
		mm.set_instance_color(i, elt[2])
	batch.multimesh = mm
	root3d.add_child(batch)

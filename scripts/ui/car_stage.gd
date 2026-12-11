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


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_2X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root3d = Node3D.new()
	root3d.name = "Stage"
	add_child(root3d)
	var env := Environment.new()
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
	rim.position = pos + Vector3(0, h * 0.5, 0)
	root3d.add_child(rim)
	return mi

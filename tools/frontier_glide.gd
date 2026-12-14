extends SceneTree
## Repeat the Living Frontiers camera moves at 24 fps. Use --write-movie
## and select the route after a double dash, e.g. -s tools/frontier_glide.gd -- wafra.
var camera: Camera3D
var tick := 0
var region: String
var start: Vector3
var finish: Vector3
var frames: int


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0] in ["wafra", "jal"]:
		quit(1)
		return
	region = args[0]
	frames = 108 if region == "wafra" else 72
	var world := Node3D.new()
	root.add_child(world)
	var env := MapRegistry.build_environment(MapRegistry.get_def(region), world)
	MapRegistry.load_map(region, world)
	camera = Camera3D.new()
	camera.far = 1700
	camera.fov = 55
	world.add_child(camera)
	camera.current = true
	PostFX.apply.call_deferred(env.environment, camera)
	var land = load("res://scripts/world/" + region + "_land.gd")
	if region == "wafra":
		start = Vector3(-544, 2.43 + land.height(-544, -103), -103)
		finish = Vector3(-544, 6.2 + land.height(-544, -45), -45)
	else:
		start = Vector3(-889, 4.5 + land.height(-889, -883), -883)
		finish = Vector3(-829, 23.2 + land.height(-829, -834), -834)


func _process(_delta: float) -> bool:
	if not camera:
		return true
	var u := tick / float(frames)
	var p := start.lerp(finish, u)
	var target: Vector3
	if region == "wafra":
		p.y -= 1.21 * sin(u * PI)
		p.x += 1.42 * sin(u * PI)
		target = p + Vector3(17.0 + sin(PI * u) * 2.0, 3.0 + u * 5.0, 62.0)
	else:
		target = Vector3(-791 + 56 * u, 23 + u * 24, -856 + 55 * u)
	camera.look_at_from_position(p, target, Vector3.UP)
	tick += 1
	return tick > frames

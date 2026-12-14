extends SceneTree
## Film two unassisted routes on the same map and vehicle scenes used in game.
## godot --path . --fixed-fps 24 --write-movie jump.avi -s tools/frontier_flow.gd -- wafra
## Pass jal for the climb. Only the camera moves by script, the driver holds W.

var _car
var _camera: Camera3D
var _route: String
var _tick := 0
var _preroll := 0
var _heading := Vector3.RIGHT


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_route = args[0] if args else "wafra"
	if _route not in ["jal", "wafra"]:
		printerr("Expected wafra or jal")
		quit(1)
		return
	if "--preroll" in args:
		# Optional faster scout recording. Trim off the repeated frames
		# during acceleration, 5.5 s for Jal or 2.5 s for Wafra at 24 fps.
		_preroll = 128 if _route == "jal" else 56
	var world := Node3D.new()
	root.add_child(world)
	var light := MapRegistry.build_environment(MapRegistry.get_def(_route), world)
	MapRegistry.load_map(_route, world)
	var origin := Vector3(512, 1.3, 240)
	if _route == "jal":
		_heading = Vector3.RIGHT.rotated(Vector3.UP, PI / 8)
		origin = _heading * 835
		origin.y = preload("res://scripts/world/jal_land.gd").height(origin.x, origin.z) + 1.3
	var audio := AudioDirector.new()
	audio.name = "AudioDirector"
	world.add_child(audio)
	_car = load("res://scenes/car/car.tscn").instantiate()
	_car.transform = Transform3D(Basis.looking_at(_heading), origin)
	_car.set_meta("visual_variant", "raider" if _route == "wafra" else "hero")
	world.add_child(_car)
	_car.use_override = true
	_car.override_in = {"throttle": 1.0, "steer": 0.0, "jump": false, "nitro": false,
			"handbrake": false, "pitch": 0.0, "roll": 0.0}
	_camera = Camera3D.new()
	_camera.far = 1700.0 if _route == "jal" else 1200.0
	world.add_child(_camera)
	_camera.current = true
	PostFX.apply.call_deferred(light.environment, _camera)


func _process(_dt: float) -> bool:
	# Let the mixer release the looping engine voices before closing the
	# movie. Hold the last rendered frame while the scene is removed.
	var end := 256 if _route == "jal" else 183
	if _tick >= end:
		if _tick == end:
			RenderingServer.set_render_loop_enabled(false)
			_camera.get_parent().queue_free()
		_tick += 1
		return _tick > end + 2
	var p: Vector3 = _car.global_position
	var eye: Vector3
	var target: Vector3
	var side := _heading.cross(Vector3.UP)
	if _route == "wafra":
		var move := smoothstep(562, 640, p.x)
		var land := smoothstep(648, 754, p.x)
		var high := move - land
		var angle := 0.25 + high * 1.13 + land * 0.13
		var reach := 7.7 + high * 3.0
		eye = p + (-_heading * cos(angle) - side * sin(angle)) * reach
		eye.y += 2.05 - 2.58 * (smoothstep(597, 627, p.x) - smoothstep(634, 677, p.x))
		target = p + _heading * (1.45 + 0.8 * high) + Vector3.UP * (0.77 - 0.54 * high)
		_camera.fov = 43 + high * 2
	else:
		var span := _heading.dot(p)
		var move := smoothstep(888, 1124, span)
		var angle := 0.52 + 2.1 * move
		var reach := 8.6 + sin(move * PI) * 2.7
		eye = p - (_heading * cos(angle) + side * sin(angle)) * reach
		eye.y += 1.8 + 0.94 * move
		target = p + _heading * (1.0 - move) + Vector3.UP * (0.9 - move * 0.62)
		_camera.fov = 46 + move * 5
	_camera.look_at_from_position(eye, target, Vector3.UP)
	if _preroll:
		RenderingServer.set_render_loop_enabled(_tick == 0 or _tick >= _preroll)
	if _tick % 24 == 0:
		print("DRIVE ", _route, " ", _tick, " pos=", p, " km/h=", _car.linear_velocity.length() * 3.6,
				" wheels=", _car.grounded_wheels)
	_tick += 1
	return false

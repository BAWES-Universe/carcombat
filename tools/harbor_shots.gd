extends SceneTree
## Godot 4.6.3, --fixed-fps 60 -s tools/harbor_shots.gd -- /tmp/harbor
## Stages locations and advances the route in a live Corniche round.
var _scene
var _cam: Camera3D
var _out: String

func _initialize() -> void:
	_run.call_deferred()


func _frame(file: String, eye: Vector3, into: Vector3, fov: float) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(eye, into, Vector3.UP)
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(_out.path_join(file + ".jpg"), 0.96)
	print("HARBOR_SHOT ", file, " draw calls ",
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


func _run() -> void:
	_out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_out)
	_scene = load("res://main.tscn").instantiate()
	_scene.game_options = {"map": "corniche", "bots": 0, "seed": 965, "countdown": 0.0,
		"autostart": true, "career": false, "variant": "hero", "weather": "clear"}
	root.add_child(_scene)
	current_scene = _scene
	_cam = Camera3D.new()
	_cam.far = 400.0
	root.add_child(_cam)
	_cam.current = true
	await process_frame
	_scene.game.flow.tick(16.0)
	for n in _scene.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	var car = _scene.car
	car.freeze = true
	car.rotation.y = PI
	car.global_position = Vector3(46, 2.2, 26)
	await _frame("promenade", Vector3(57, 6.5, 16), Vector3(20, 17, 63), 55)
	await _frame("bay", Vector3(16, 11.8, 83), Vector3(1, 32, 174), 67)
	await _frame("passage", Vector3(-14, 2, -49), Vector3(-10, 2, -74), 53)
	var run = _scene.get_node_or_null("Corniche/PearlRun")
	if run:
		car.global_position = Vector3(-12, 1, -74)
		await _frame("under", Vector3(-12, 2.6, -79), Vector3(-13, 1.8, -50), 61)
		run._route_ui.get_parent().visible = true
		_scene.game.hud.visible = true
		car.global_position = Vector3(-46, 2.36, 25)
		_scene.cam.current = true
		_scene.cam.snap_to_target()
		await _frame("gate", Vector3(-46, 4.6, 16), Vector3(-46, 6, 56), 62)
		_cam.current = true
		_scene.game.hud.visible = false
		car.global_position = Vector3(-46, 4.6, 53.8)
		await physics_frame
		await physics_frame
		await physics_frame
		car.global_position.z = 54.2
		await physics_frame
		await physics_frame
		if not _scene.game.player.get_meta("pearl_run", false):
			push_error("Staged crossing did not trigger the celebration")
			quit(1)
			return
		run.advance_show(1.8)
		await _frame("return", Vector3(-43, 5.7, 46), Vector3(-29, 26, 145), 61)
		run._route_ui.get_parent().visible = false
		await _frame("festival", Vector3(4, 7.5, 87), Vector3(-4, 36, 168), 62)
	quit()

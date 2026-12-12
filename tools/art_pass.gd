extends SceneTree

## Contact sheet source frames at repeatable positions, without editing any maps.
## Run with --fixed-fps 10 -s tools/art_pass.gd -- /tmp/art [map ids ...]
var views := {
	"mutla": [Vector3(32, 10, 49), Vector3(0, 6, -18)],
	"souq": [Vector3(0, 4.6, 39), Vector3(0, 7, -8)],
	"shuwaikh": [Vector3(36, 15, 55), Vector3(0, 11, -12)],
	"junkyard": [Vector3(34, 6.5, 30), Vector3(0, 3, -8)],
	"canyon": [Vector3(46, 6, 22), Vector3(-3, 5, -4)],
	"flare_field": [Vector3(53, 5, 60), Vector3(53, 6, -5)],
	"corniche": [Vector3(-46, 4, -71), Vector3(0, 1, -75)],
	"desal": [Vector3(13, 6, -62), Vector3(12, 6, 0)],
	"furnace": [Vector3(22, 6, 0), Vector3(-5, 8, -52)]
}
var directory: String
var maps: PackedStringArray


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	directory = args[0] if args.size() else "/tmp/art"
	DirAccess.make_dir_recursive_absolute(directory)
	maps = args.slice(1) if args.size() > 1 else MapRegistry.ids()
	_run.call_deferred()


func _run() -> void:
	for id in maps:
		if id.begins_with("--"):
			continue
		var m = load("res://main.tscn").instantiate()
		m.game_options = {"map": id, "seed": 414, "autostart": true, "countdown": 300.0}
		root.add_child(m)
		current_scene = m
		for layer in m.find_children("*", "CanvasLayer", true, false):
			layer.hide()
		var cam := Camera3D.new()
		cam.fov = 57.0
		m.add_child(cam)
		cam.current = true
		cam.look_at_from_position(views[id][0], views[id][1], Vector3.UP)
		for i in 5:
			for layer in m.find_children("*", "CanvasLayer", true, false):
				layer.hide()
			await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		frame.save_png(directory.path_join(id + ".png"))
		print(
			"FRAME ",
			id,
			" draws=",
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			" tris=",
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		)
		m.queue_free()
		await process_frame
		await process_frame
	quit()

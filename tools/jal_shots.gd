extends SceneTree
## Reproduce the location photography with a real renderer. Append shot IDs
## after the output folder, e.g. "span basin". For the menu thumb, resize
## jal_span.jpg to 640x360 (ImageMagick, -resize 640x360 -quality 95).
## xvfb-run -a godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/jal_shots.gd -- /tmp
const SHOTS := {
	"span": [Vector3(108, 42, 716), Vector3(-1, 19, 842), 42.0],
	"camp": [Vector3(474, 30, -600), Vector3(590, 32, -578), 52.0],
	"gate": [Vector3(-112, 4, 3), Vector3(0, 9, -9), 55.0],
	"array": [Vector3(8, 53, -662), Vector3(0, 46, -832), 44.0],
	"wind": [Vector3(-453, 51, -414), Vector3(-592, 75, -592), 47.0],
	"basin": [Vector3(0, 3, 440), Vector3(-44, 15, 72), 53.0],
	"ridges": [Vector3(-872, 129, 430), Vector3(-240, 10, 120), 48.0],
	"coast": [Vector3(64, 32, 1220), Vector3(33, 10, 1400), 54.0],
	"net": [Vector3(470, 17, 574), Vector3(612, 7, 576), 48.0],
	"taper": [Vector3(684, 11, 480), Vector3(636, 4, 538), 54.0],
	"salt": [Vector3(-706, 15, 587), Vector3(-589, 8, 599), 48.0],
	"quarry": [Vector3(716, 13, -5), Vector3(847, 14, -12), 49.0],
	"outpost": [Vector3(-738, 6, 3), Vector3(-907, 8, 9), 55.0]
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var dir := args[0] if not args.is_empty() else "/tmp"
	if DisplayServer.get_name() == "headless":
		push_error("Use a renderer for photography")
		quit(1)
		return
	var world := Node3D.new()
	root.add_child(world)
	var light := MapRegistry.build_environment(MapRegistry.get_def("jal"), world)
	MapRegistry.load_map("jal", world)
	var camera := Camera3D.new()
	camera.far = 1100 if PostFX.quality() == "performance" else 1700
	world.add_child(camera)
	PostFX.apply(light.environment, camera)
	for id in SHOTS:
		if args.size() > 1 and id not in args and not args[1].begins_with("--"):
			continue
		var shot: Array = SHOTS[id]
		camera.look_at_from_position(shot[0], shot[1], Vector3.UP)
		camera.fov = shot[2]
		await process_frame
		await RenderingServer.frame_post_draw
		var picture := root.get_texture().get_image()
		if picture.save_jpg(dir.path_join("jal_" + id + ".jpg"), 0.94) != OK:
			quit(1)
			return
		print("JAL_CAPTURE ", id, " draw_calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()

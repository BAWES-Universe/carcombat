extends SceneTree
## Reproducible location scout. Cameras are relative to the same survey points
## in both builds so a taller ridge never buries the photographer.
## godot --path . -s tools/frontier_photos.gd -- jal /tmp/output [names ...]
## Add --frames=9 to log build, first readback and median static draw +
## synchronous readback after two additional warmups. Use --disable-render-loop
## and identical renderer, resolution and cameras for all revisions.
const VIEWS := {
	"jal": {
		"wash": [731, -25, 4, 680, -51, 4, 63],
		"fall": [1110, -17, 8, 1104, -128, -13, 62],
		"scree": [-1136, -25, 7, -1088, -80, 2, 59],
		"fork": [-891, -863, 9, -864, -952, -13, 60],
		"scar": [305, 366, 9, 376, 296, 25, 51],
		"pitch": [-1253, -205, 11, -1208, -288, -28, 63],
		"canyon": [745, -60, 5, 680, -88, -15, 59],
		"hill": [-532, -320, 5, -560, -312, 4, 55],
		"falcon": [-179.3, -1008.6, 2.55, -176.3, -1009.66, 1.79, 49],
		"dhow": [269, 1307, 5, 280, 1280, 3, 54],
		"flint": [-859, -881, 7, -727, -855, 4, 58],
		"terrace": [-537, -628, 8, -416, -552, 7, 57],
		"split": [418, -28, 6, 544, -112, 4, 57],
		"ravine": [892, -671, 12, 952, -584, 8, 57],
		"wall": [982, -274, 12, 1136, -344, 13, 51],
		"divide": [898, -380, 16, 1100, -460, 4, 56],
		"crest": [-176, -423, 6, -435, -596, 7, 53],
		"oasis": [9, 1008, 5, 62, 1064, 8, 49],
		"oil": [530, 294, 5, 560, 320, 4, 48],
		"pass": [0, -150, 4, 38, -395, 25, 57],
		"span": [108, 716, 42, -1, 842, 19, 42],
		"bend": [-204, -204, 6, -350, -320, 12, 59],
		"high": [-527, -329, 8, -560, -312, 3, 46],
		"wind": [-450, -450, 19, -592, -592, 46, 54],
		"wadi": [0, 352, 4, 88, 275, 8, 54],
		"salt": [-709, 574, 12, -589, 592, 8, 48],
		"rise": [664, 0, 7, 554, -47, 10, 57],
		"bay": [265, 1255, 5, 280, 1280, 3, 58],
		"basin": [-330, 202, 64, -40, -125, 20, 52],
		"quarry": [713, -6, 13, 843, -2, 10, 52],
		"array": [7, -673, 22, 0, -832, 24, 52],
	},
	"wafra": {
		"bark": [-465.3, -65.4, 1.59, -462.9, -63.9, 2.4, 61],
		"fallow": [662, 335, 63, 633, 364, 8, 72],
		"spray": [698, 361, 1.45, 679, 367, 1.5, 69],
		"beam": [-318, -679, 4, -307, -658, 11, 57],
		"farm": [347, -228, 6, 312, -232, 6, 53],
		"orchard": [-547, -96, 4, -511, -11, 5, 56],
		"crown": [-510, -117, 9, -507, -88, 10, 45],
		"crop": [676, 388, 8, 618, 340, 4, 55],
		"phoenix": [-468, -52, 2.3, -463, -63, 10, 56],
		"palms": [254, 666, 4, 273, 718, 5, 53],
		"grove": [-326, 5, 4, -496, -22, 4, 51],
		"camp": [-347, -210, 6, -320, -232, 3, 48],
		"wadi": [224, 69, 5, 224, 2, 7, 54],
		"pivot": [561, 354, 9, 656, 358, 1, 56],
		"wells": [-334, -681, 6, -304, -672, 4, 54],
		"market": [-4, 134, 7, 4, 0, 5, 47],
		"fields": [92, -240, 61, 388, -358, 8, 41],
		"flight": [516, 240, 5, 679, 245, 5, 54],
		"shop": [291, -204, 6, 312, -232, 4, 56],
		"canal": [-276, 352, 10, -218, 471, 9, 53],
	}
}

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or not args[0] in VIEWS or DisplayServer.get_name() == "headless":
		quit(1)
		return
	var id := args[0]
	DirAccess.make_dir_recursive_absolute(args[1])
	var frames := 0
	for arg in args:
		if arg.begins_with("--frames="):
			frames = clampi(int(arg.get_slice("=", 1)), 0, 300)
	var first := true
	var started := Time.get_ticks_usec()
	var mem := OS.get_static_memory_usage()
	var world := Node3D.new()
	root.add_child(world)
	var light := MapRegistry.build_environment(MapRegistry.get_def(id), world)
	var t0 := Time.get_ticks_msec()
	MapRegistry.load_map(id, world)
	print("BUILD_MS ", Time.get_ticks_msec() - t0)
	var camera := Camera3D.new()
	camera.far = 1100 if PostFX.quality() == "performance" else 1700
	world.add_child(camera)
	PostFX.apply(light.environment, camera)
	var survey = load("res://scripts/world/" + id + "_land.gd")
	for name in VIEWS[id]:
		if args.size() > 2 and name not in args and not args[2].begins_with("--"):
			continue
		var s: Array = VIEWS[id][name]
		var eye := Vector3(s[0], s[2] + survey.height(s[0], s[1]), s[1])
		var target := Vector3(s[3], s[5] + survey.height(s[3], s[4]), s[4])
		camera.look_at_from_position(eye, target, Vector3.UP)
		camera.fov = s[6]
		await process_frame
		RenderingServer.force_draw(false)
		var photo := root.get_texture().get_image()
		if first:
			print("FIRST_MS ", (Time.get_ticks_usec()-started)/1000, " static_MiB ", OS.get_static_memory_usage()/1048576, " delta_MiB ", (OS.get_static_memory_usage()-mem)/1048576)
			first = false
		if frames > 0:
			var times := []
			for i in frames + 2:
				await process_frame
				var start := Time.get_ticks_usec()
				RenderingServer.force_draw(false)
				photo = root.get_texture().get_image()
				if i >= 2:
					times.append(snappedf((Time.get_ticks_usec() - start) / 1000.0, 0.1))
			times.sort()
			print("MS ", name, " ", times[frames / 2], " sorted=", times)
		if photo.save_jpg(args[1].path_join(id + "_" + name + ".jpg"), 0.96) != OK:
			quit(1)
			return
		print("PHOTO ", name, " calls=", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), " tris=", root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
	quit()

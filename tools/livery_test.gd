extends SceneTree

## Run with --headless --fixed-fps 60. For a six-car contact sheet, use the
## Compatibility renderer without --headless and append
## -- /tmp/garage.jpg [rear] [factory]. Reports factory vs. wrap draw counts.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _paint(skin: CarVisual) -> ShaderMaterial:
	for node in skin.body.find_children("*", "MeshInstance3D"):
		for i in node.mesh.get_surface_count():
			var original: Material = node.mesh.surface_get_material(i)
			if original and original.resource_name == "Paint":
				return node.get_surface_override_material(i)
	return null


func _run() -> void:
	var stage := CarStage.new()
	root.add_child(stage)
	var skin := stage.add_car("hero") as CarVisual
	var peer := stage.add_car("hero") as CarVisual
	var peer_paint := _paint(peer)
	var peer_color: Color = peer._material_for("Rim").albedo_color
	for id in CarRoster.ORDER:
		skin.apply_variant(id)
		var start := _paint(skin)
		var body := skin.body
		var marker := skin.get_muzzle("MG_R")
		var pieces := body.find_children("*", "MeshInstance3D")
		skin.set_pearl(true)
		skin.set_night(true)
		var wrap := _paint(skin)
		_check(skin.night and not skin.pearl and wrap != null and wrap != start, id + " equips over Pearl")
		if wrap:
			var texture: Texture2D = wrap.get_shader_parameter("wrap_tex")
			_check(texture != null and texture.resource_path.ends_with("/%s.png" % id), id + " uses its own atlas")
		_check(body == skin.body and marker == skin.get_muzzle("MG_R") and marker != null
			and pieces == body.find_children("*", "MeshInstance3D"), id + " reuses mesh and firing anchors")
		_check(_paint(peer) == peer_paint and peer._material_for("Rim").albedo_color == peer_color,
			"shared GLB unchanged on other seat")
		skin.set_night(true)
		_check(_paint(skin) == wrap, id + " equip is idempotent")
		skin.set_pearl(true)
		_check(skin.pearl and not skin.night and _paint(skin) == start, id + " switches back to Pearl")
		skin.set_night(true)
		skin.set_paint(Color.BLUE)
		_check(not skin.night and _paint(skin) == start and start.get_shader_parameter("paint_color") == Color.BLUE,
			id + " team paint takes priority")
		skin.set_night(true)
		skin.set_night(false)
		_check(not skin.night and not skin.pearl and _paint(skin) == start
			and skin._material_for("Rim").albedo_color == peer_color, id + " restores stock materials")
		skin.set_night(true)
	stage.clear_cars()
	await process_frame
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		await _sheet(stage, args[0], args.has("rear"), args.has("factory"))
	stage.queue_free()
	await process_frame
	print("LIVERY_DONE fails=", failures, " variants=", CarRoster.ORDER.size())
	quit(failures)


func _sheet(stage: CarStage, path: String, rear: bool, factory: bool) -> void:
	stage.size = Vector2i(800, 450)
	stage.add_garage()
	if rear:
		stage.look(Vector3(0, 4.13, 7.16), Vector3(0, 0.54, 0))
	else:
		stage.look(Vector3(0, 3.79, 6.92), Vector3(0, 0.56, 0))
	var board := Image.create(2400, 900, false, Image.FORMAT_RGB8)
	for i in CarRoster.ORDER.size():
		var id: String = CarRoster.ORDER[i]
		stage.set_bay(id, false)
		var skin := stage.add_car(id, Vector3(0, 0.54, 0), -0.85 if rear else 2.34) as CarVisual
		for enabled in [false, true]:
			skin.set_night(enabled)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			print(id, " night=", enabled, " draws=",
				RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
				" primitives=", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
			if enabled != factory:
				var image := stage.get_texture().get_image()
				image.convert(Image.FORMAT_RGB8)
				board.blit_rect(image, Rect2i(Vector2i.ZERO, stage.size), Vector2i(i % 3 * 800, i / 3 * 450))
		stage.clear_cars()
	_check(board.save_jpg(path, 0.95) == OK, "save contact sheet")

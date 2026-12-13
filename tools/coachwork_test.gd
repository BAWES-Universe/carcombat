extends SceneTree

## Headless integrity and budget test. With a renderer, append
## -- /tmp/coachwork.jpg [front] [factory] for a six-car garage proof
## and per-car draw deltas with only the keepsake toggled.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failures += 1


func _run() -> void:
	var stage := CarStage.new()
	root.add_child(stage)
	var driver := stage.add_car("hero") as CarVisual
	var seen := []
	var finish: ShaderMaterial
	for id in CarRoster.ORDER:
		driver.apply_variant(id)
		var kit := driver.body.get_node_or_null("Keepsake") as MeshInstance3D
		if not kit:
			_check(false, id + " has no keepsake")
			continue
		var other := stage.add_car(id) as CarVisual
		var peer := other.body.get_node("Keepsake") as MeshInstance3D
		var mesh := kit.mesh as ArrayMesh
		_check(not seen.has(mesh), id + " has its own silhouette")
		seen.append(mesh)
		_check(mesh == peer.mesh and kit != peer, id + " instances share geometry")
		_check(kit.get_child_count() == 0 and not kit.get_script(), id + " purely visual leaf")
		_check(kit.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and kit.visibility_range_end > 0 and kit.visibility_range_end <= 50, id + " culls distant detail")
		_check(mesh.get_surface_count() == 1, id + " single surface")
		if not finish:
			finish = mesh.surface_get_material(0)
		_check(finish == mesh.surface_get_material(0), id + " shared finish")
		var pivots: PackedVector2Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var animated := pivots.count(Vector2.ZERO) < pivots.size()
		_check(animated == (id in ["police", "toxic"]), id + " animation pivots")
		var triangles := mesh.surface_get_array_len(0) / 3
		_check(triangles > 0 and triangles <= 1200, id + " detail budget")
		var bounds := mesh.get_aabb()
		_check(bounds.position.z > 0.5 and bounds.end.z < 2.5 and bounds.position.x > -1.15
			and bounds.end.x < 1.15 and bounds.end.y < 2.1, id + " stays behind the roof mounts")
		var anchor := driver.get_muzzle("MG_R")
		driver.set_night(true)
		driver.set_pearl(true)
		driver.set_paint(Color.BLUE)
		_check(kit.mesh == mesh and kit.get_surface_override_material(0) == null
			and anchor and driver.get_muzzle("MG_R") == anchor, id + " survives paint changes")
		print(id, " triangles=", triangles, " bounds=", bounds)
	var old_motion := UserSettings.reduced_motion
	for reduced in [true, false, old_motion]:
		UserSettings.reduced_motion = reduced
		await process_frame
		await process_frame
		_check(finish.get_shader_parameter("motion") == (not reduced), "live motion setting")
	stage.clear_cars()
	await process_frame
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		await _sheet(stage, args[0], args.has("front"), args.has("factory"))
	stage.queue_free()
	await process_frame
	print("COACHWORK_DONE fails=", failures, " variants=", seen.size())
	quit(failures)


func _sheet(stage: CarStage, path: String, front: bool, factory: bool) -> void:
	stage.size = Vector2i(800, 480)
	stage.add_garage()
	stage.look(Vector3(0, 3.12, 7.75), Vector3(0, 1.01, 0))
	var board := Image.create(2400, 960, false, Image.FORMAT_RGB8)
	for i in CarRoster.ORDER.size():
		var id: String = CarRoster.ORDER[i]
		stage.set_bay(id, false)
		var driver := stage.add_car(id, Vector3(0, 0.54, 0), 2.55 if front else -0.51) as CarVisual
		driver.set_night(not factory)
		var kit := driver.body.get_node("Keepsake") as MeshInstance3D
		var baseline := 0
		for enabled in [false, true]:
			kit.visible = enabled
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
			if enabled:
				print(id, " draws=", baseline, " + ", draws - baseline)
				var image := stage.get_texture().get_image()
				image.convert(Image.FORMAT_RGB8)
				board.blit_rect(image, Rect2i(Vector2i.ZERO, stage.size), Vector2i(i % 3 * 800, i / 3 * 480))
			else:
				baseline = draws
		stage.clear_cars()
	_check(board.save_jpg(path, 0.95) == OK, "save contact sheet")

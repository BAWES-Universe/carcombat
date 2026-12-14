extends SceneTree
## Run with -- --shots=/existing/dir under a GL renderer to save the views.
const PREFS := preload("res://scripts/ui/garage_prefs.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
var failures := 0
var folder := ""
var launches := 0


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func pad(button: int, device: int) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.device = device
	event.pressed = true
	return event


func click(point: Vector2) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	return event


func frame(id: String) -> void:
	await process_frame
	await process_frame
	if folder:
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_jpg(folder.path_join(id + ".jpg"), 0.94) == OK, "render " + id)


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			folder = arg.trim_prefix("--shots=")
	UITheme.apply(root)
	PASS.save_path = "user://garage-test-%d.cfg" % OS.get_process_id()
	PASS._record = ConfigFile.new()
	PASS.book().set_value("career", "xp", 800)
	PASS.book().set_value("driver_police", "wins", 1)
	var ids := {}
	for id in CarRoster.ORDER:
		for finish in CarRoster.FINISHES:
			var token := CarRoster.wire(id, finish)
			check(not ids.has(token) and CarRoster.from_wire(token) == id and CarRoster.wire_finish(token) == finish,
				"unique round-trip " + token)
			ids[token] = true
	check(not CarRoster.valid_wire("armor_night") and not CarRoster.valid_wire("fake"), "reject malformed tokens")
	var bay := CarSelect.new()
	bay.configure({"mode":"royale", "map":"jal"}, false)
	root.add_child(bay)
	bay.select(CarRoster.ORDER.find("desert"))
	await frame("solo")
	check(bay._stages.size() == 1 and bay.variant() == "desert", "one studio")
	var n := bay.index
	bay.handle(click(bay._hits.next.get_center()))
	check(bay.index == n + 1, "pointer arrow picks next")
	bay.handle(click(bay._hits.finish.get_center()))
	check(bay.finish_name() == "PEARL" and PREFS.saved_wire(0).is_empty(), "preview does not commit")
	bay.handle(click(bay._hits.finish.get_center()))
	check(bay.finish_name() == "NIGHT", "earned wrap")
	bay.hide()
	check(bay._stages.is_empty(), "hidden garage releases studio")
	bay.queue_free()
	await process_frame
	bay = CarSelect.new()
	bay.configure({"mode":"clash", "coop":true, "map":"shuwaikh"}, true)
	root.add_child(bay)
	bay.chosen.connect(func(_v): launches += 1)
	bay.connect_pads([12, 13])
	bay.select(CarRoster.ORDER.find("police"), 1)
	bay.handle(pad(JOY_BUTTON_Y, 13))
	bay.handle(pad(JOY_BUTTON_Y, 13))
	bay.handle(pad(JOY_BUTTON_Y, 12))
	check(bay.wire(1) == "police_night" and bay.wire() == "hero_pearl", "two independent finishes")
	bay.handle(pad(JOY_BUTTON_A, 13))
	await frame("coop")
	check(bay.locked[1] and not bay.locked[0] and launches == 0, "one driver waits")
	bay.handle(pad(JOY_BUTTON_B, 13))
	bay.select(CarRoster.ORDER.find("police"))
	bay.handle(pad(JOY_BUTTON_Y, 12))
	check(bay.finish_name() == "PEARL" and bay.finish_name(1) == "NIGHT", "same driver, different paint")
	bay.connect_pads([12])
	bay.handle(pad(JOY_BUTTON_A, 12))
	check(not launches and not bay._seat_notice().is_empty(), "missing P2 prevents start")
	bay.connect_pads([12, 13])
	bay.handle(pad(JOY_BUTTON_A, 13))
	bay.handle(pad(JOY_BUTTON_A, 12))
	bay.handle(pad(JOY_BUTTON_A, 12))
	check(launches == 1 and bay._stages.size() == 2, "only one launch")
	PASS._record = null
	check(PREFS.saved_wire(0) == "police_pearl" and PREFS.saved_wire(1) == "police_night", "independent picks survive reload")
	PASS.book().set_value("driver_police", "wins", 0)
	check(PREFS.saved_wire(1) == CarRoster.wire("police"), "lost unlock falls back to factory")
	bay.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PASS.save_path))
	await _prefetch()
	print("GARAGE_DONE fails=", failures)
	quit(int(failures != 0))


# Exercise the real threaded loader on headless CI without driving the
# graphics-only hook on every other Garage test.
func _prefetch() -> void:
	var loader := preload("res://scripts/maps/arena_preload.gd")
	var valid := loader.paths("../../main", false).is_empty()
	for id in MapRegistry.MAPS:
		for lean in [false, true]:
			var paths := loader.paths(id, lean)
			for path in paths:
				if not ResourceLoader.exists(path) or paths.count(path) != 1:
					printerr("Invalid prefetch ", path)
					valid = false
				if lean and path.ends_with("cliff_side_nor_gl_1k.jpg"):
					valid = false
	check(valid, "allowlisted maps and preset-specific assets")
	var current := MapRegistry.current
	var bay := CanvasLayer.new()
	root.add_child(bay)
	var batch := loader.new()
	batch.begin(bay, "wafra")
	var expected := batch._waiting.size()
	var until := Time.get_ticks_msec() + 10000
	while batch._keep.size() < expected and Time.get_ticks_msec() < until:
		await process_frame
		OS.delay_msec(1)
		if batch._pending.size() > loader.LIMIT:
			check(false, "prefetch queue bound")
			break
	check(expected > 0 and batch._keep.size() == expected and MapRegistry.current == current,
		"selection caches the chosen terrain without switching worlds")
	var path := loader.SURFACE.TILES % ["wafra", loader.SURFACE.tile_size("wafra", PostFX.light_terrain())]
	var staged := ResourceLoader.get_cached_ref(path).get_instance_id() if ResourceLoader.has_cached(path) else 0
	bay.free()
	await process_frame
	check(ResourceLoader.has_cached(path) and load(path).get_instance_id() == staged,
		"resource cache survives the scene handoff")
	await process_frame
	await process_frame
	check(not is_instance_valid(batch), "release extra references after handoff")
	bay = CanvasLayer.new()
	root.add_child(bay)
	batch = loader.new()
	batch.begin(bay, "jal")
	await process_frame
	await process_frame
	bay.hide()
	until = Time.get_ticks_msec() + 10000
	while is_instance_valid(batch) and Time.get_ticks_msec() < until:
		await process_frame
		OS.delay_msec(1)
	bay.free()
	check(not is_instance_valid(batch) and MapRegistry.current == current, "Back drains requests without a world change")

	# An online host can change course while an earlier request is still
	# in flight. Only retain files wanted by the latest venue.
	var list := Control.new()
	root.add_child(list)
	batch = loader.new()
	batch.begin(list, "jal", 1.0)
	await process_frame
	await process_frame
	check(batch._keep.is_empty() and batch._pending.is_empty(), "skip browsing past an online arena")
	batch.select("wafra")
	await process_frame
	await process_frame
	batch.select("safat")
	until = Time.get_ticks_msec() + 10000
	while (not batch._waiting.is_empty() or not batch._pending.is_empty()) and Time.get_ticks_msec() < until:
		await process_frame
		OS.delay_msec(1)
	var next := loader.paths("safat", false)
	var exact := batch._keep.size() == next.size()
	for file in next:
		if not ResourceLoader.has_cached(file) or ResourceLoader.get_cached_ref(file) not in batch._keep:
			exact = false
	check(exact and MapRegistry.current == current, "changing destinations drops the old requests")
	list.free()
	await process_frame
	await process_frame
	await process_frame
	check(not is_instance_valid(batch), "online panel exit releases the previous arena")
	bay = CanvasLayer.new()
	root.add_child(bay)
	batch = loader.new()
	batch.begin_grid(bay)
	check(batch._waiting == loader.grid() and batch._waiting.size() == CarRoster.ORDER.size() + 1,
		"network lobby stages only the vehicle kits and wheels")
	bay.free()
	await process_frame
	await process_frame
	await process_frame
	check(not is_instance_valid(batch), "immediate room exit cancels a deferred batch")

	# Simulate quitting immediately after the first two reads started.
	bay = CanvasLayer.new()
	root.add_child(bay)
	batch = loader.new()
	batch.begin_grid(bay)
	await process_frame
	batch._process(0.0)
	check(batch.is_inside_tree() and batch._pending.size() == loader.LIMIT, "mid-read shutdown fixture")
	var jobs := batch._pending.duplicate()
	batch.free()
	bay.free()
	for job in jobs:
		check(job.result != null, "shutdown joins a pending read")

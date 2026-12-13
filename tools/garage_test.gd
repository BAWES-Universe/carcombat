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
	print("GARAGE_DONE fails=", failures)
	quit(int(failures != 0))

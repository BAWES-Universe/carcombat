extends SceneTree
## Run with a fresh user-data folder. Exercise the same path as a player on
## the built-in controller. Keep image readbacks outside the timed sections.
## godot --path . -s tools/benchmark_test.gd -- --capture-dir=/tmp/captures
const RUN := preload("res://scripts/ui/benchmark.gd")
const SHUTDOWN := preload("res://scripts/audio/audio_shutdown.gd")
var _dir := ""
var _fails := 0


func _initialize() -> void:
	_test.call_deferred()


func _tap(code: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 6
		event.button_index = code
		event.pressed = down
		root.push_input(event)


func _check(condition: bool, label: String) -> bool:
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		_fails += 1
	return condition


func _photo(name: String) -> void:
	if _dir:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		_check(image.save_jpg(_dir.path_join(name + ".jpg"), .95) == OK, "saved " + name)


func _test() -> void:
	if DisplayServer.get_name() == "headless":
		print("Needs a display. For the headless checks, use steam_diagnostics_test.gd.")
		quit(1)
		return
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):
			_dir = arg.trim_prefix("--capture-dir=")
	change_scene_to_file("res://main.tscn")
	await scene_changed
	await process_frame
	var title := current_scene.get_node("TitleScreen")
	title._on_settings()
	await process_frame
	_tap(JOY_BUTTON_DPAD_UP)
	_tap(JOY_BUTTON_A)
	await process_frame
	var panel = title._settings._support
	if not _check(panel and panel.visible and not panel._run.disabled, "benchmark available at title"):
		quit(_fails)
		return
	for i in 3:
		_tap(JOY_BUTTON_DPAD_DOWN)
	_check(root.gui_get_focus_owner() == panel._run, "controller reaches the benchmark")
	await _photo("start")
	_tap(JOY_BUTTON_A)
	await scene_changed
	var run := current_scene as RUN
	if not _check(run != null, "benchmark replaces the title scene"):
		quit(_fails)
		return
	var deadline := Time.get_ticks_msec() + 240000
	while run._phase != RUN.Phase.RESULTS and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(run._phase == RUN.Phase.RESULTS, "reached results before timeout"):
		quit(_fails)
		return
	var report := run._report
	_check(not run._interrupted and report.rows.size() == RUN.STAGES.size(), "all sections measured")
	_check(report.rows.all(func(r): return r.frames > 0 and r.fps > 0 and r.p99 <= r.worst), "valid samples")
	_check([0, 2, 4].all(func(i): return report.rows.size() > i and report.rows[i].ms > 0), "three map loads measured")
	_check(report.errors == 0, "no new engine errors")
	print(report.text())
	await _photo("results")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	var button := root.gui_get_focus_owner() as Button
	if not _check(button and button.text == "RUN AGAIN", "controller reaches retry"):
		quit(_fails)
		return
	_tap(JOY_BUTTON_A)
	await scene_changed
	run = current_scene as RUN
	if _check(run != null, "retry available"):
		run._interrupt()
		_check(run._interrupted and run._phase == RUN.Phase.RESULTS, "no partial result after focus change")
		_tap(JOY_BUTTON_B)
		await scene_changed
		_check(current_scene.has_node("TitleScreen"), "controller backs out to title")
	await SHUTDOWN.release(self, current_scene)
	print("BENCHMARK_DONE fails=", _fails)
	quit(_fails)

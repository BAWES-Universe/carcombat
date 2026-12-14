extends SceneTree
## godot --headless --path . -s tools/steam_diagnostics_test.gd
## Use an isolated data home. No clipboard or file manager actions during tests.

const DIAG := preload("res://scripts/steam/steam_diagnostics.gd")
const PRIVATE := "private-test-value"
const BENCH := preload("res://scripts/steam/benchmark_report.gd")
var _failures := 0
var _backup := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	print(("PASS " if ok else "FAIL ") + message)
	if not ok:
		_failures += 1


func _tap(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 6
		event.button_index = button
		event.pressed = pressed
		root.push_input(event)


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIAG.DIR))
	for path in [DIAG.MARKER, DIAG.LAST, DIAG.REPORT, UserSettings.PATH]:
		for suffix in ["", ".tmp"]:
			var full: String = path + suffix
			_backup[full] = FileAccess.get_file_as_bytes(full) if FileAccess.file_exists(full) else null
	var cfg := ConfigFile.new()
	cfg.set_value("online", "host", PRIVATE)
	cfg.set_value("video", "frame_limit", 7)
	cfg.set_value("video", "vsync", "invalid")
	cfg.save(UserSettings.PATH)
	UserSettings.load_settings()
	_check(UserSettings.vsync and UserSettings.frame_limit == 0, "malformed settings use shipped defaults")
	UserSettings.reset_defaults()
	_test_storage_failure()
	_diagnostics()
	_benchmark()
	await _menu()
	await _title_alerts()
	DIAG.finish()
	_check(not FileAccess.file_exists(DIAG.MARKER) and DIAG.has_previous(), "clean exit removes marker and keeps last incident")
	DIAG.start()
	_check(not DIAG.interrupted, "clean exit does not trigger another alert")
	DIAG.finish()
	for path in _backup:
		if _backup[path] != null:
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_buffer(_backup[path])
			file.close()
		elif FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("STEAM_DIAGNOSTICS_DONE fails=", _failures)
	quit(_failures)


func _title_alerts() -> void:
	const FIRST := preload("res://scripts/game/first_drive.gd")
	const DEMO := preload("res://scripts/ui/demo_sampler.gd")
	# Both title variants see the same interrupted session. Removing either
	# hub ends it, so keep both alive through the four-second notice.
	var hubs := Node.new()
	root.add_child(hubs)
	for demo in [false, true]:
		var hub := preload("res://scripts/steam/steam_hub.gd").new()
		hub._demo = demo
		hubs.add_child(hub)
		await process_frame
		var card := DEMO.BADGE if demo else FIRST.INVITE
		var target := "demo badge" if demo else "First Drive"
		_check(is_instance_valid(hub._alert) and hub._alert.visible
			and not hub._alert.get_rect().intersects(card), "recovery banner clears " + target)
	await create_timer(4.1).timeout
	for hub in hubs.get_children():
		_check(is_instance_valid(hub._alert) and not hub._alert.visible, "recovery banner clears itself")
	hubs.free()


func _test_storage_failure() -> void:
	var staging := ProjectSettings.globalize_path(UserSettings.PATH + ".tmp")
	var prior := FileAccess.get_file_as_bytes(UserSettings.PATH)
	if DirAccess.make_dir_absolute(staging) == OK:
		UserSettings.frame_limit = 40
		UserSettings.save_settings()
		_check(UserSettings.save_error != OK and FileAccess.get_file_as_bytes(UserSettings.PATH) == prior,
			"failed staged write preserves prior settings")
		DirAccess.remove_absolute(staging)
		UserSettings.reset_defaults()
		_check(UserSettings.save_error == OK, "settings writes recover after storage is restored")


func _diagnostics() -> void:
	var old := DIAG.snapshot()
	old.merge({"script_errors": 3, "mode": "royale", "map": "wafra", "steam": true, "fps": 45,
		"pads": 1, "source": "net_session.gd", "line": 123, "token": PRIVATE, "host": PRIVATE, "pid": 0, "serial": [PRIVATE]}, true)
	DIAG._write(DIAG.MARKER, JSON.stringify(old))
	DIAG.start()
	DIAG.start()
	_check(DIAG.interrupted and DIAG.has_previous(), "unclean shutdown recovered exactly once")
	_check("royale" in DIAG.report(true) and "Script 3" in DIAG.report(true), "incident preserves game state and counts")
	_check(PRIVATE not in FileAccess.get_file_as_string(DIAG.LAST) and "pid" not in DIAG._read(DIAG.LAST),
		"incident drops unknown fields and process ID")
	var invalid := DIAG._clean({"engine": PRIVATE, "mode": PRIVATE, "map": {"name": PRIVATE},
		"os": PRIVATE, "version": "1.2.3-" + PRIVATE, "height": -5, "pads": PRIVATE})
	_check(PRIVATE not in JSON.stringify(invalid) and invalid.height == 0, "modified reports cannot inject arbitrary strings")
	DIAG.platform(true, true)
	DIAG._counter._log_error(PRIVATE, "res://" + PRIVATE + "/steam_hub.gd", 17,
		PRIVATE, PRIVATE, false, Logger.ERROR_TYPE_SCRIPT, [])
	_check("steam_hub.gd" in DIAG.report() and "line 17" in DIAG.report(), "only known script name and line reported")
	_check("Script 1" in DIAG.report() and "Steam active" in DIAG.report() and "Deck yes" in DIAG.report(),
		"current report uses error counts and Steam flags")
	DIAG._checkpoint()
	_check(PRIVATE not in DIAG.report() and PRIVATE not in FileAccess.get_file_as_string(DIAG.MARKER),
		"no raw errors or host in marker or shareable report")
	DIAG.platform(false, false)


func _benchmark() -> void:
	_check(BENCH.adapter_label("NVIDIA GeForce RTX 4090 " + PRIVATE, "NVIDIA") == "NVIDIA RTX 4090",
		"graphics report keeps the known model and drops arbitrary text")
	_check(BENCH.software_renderer("llvmpipe (LLVM)") and BENCH.software_renderer("Microsoft Basic Render Driver"),
		"software rendering is labelled separately")
	var bench := BENCH.new()
	var dt := PackedInt64Array()
	dt.resize(100)
	dt.fill(16000)
	dt[2] = 51000
	dt[3] = 120000
	bench.add("SAMPLE", dt, 2300)
	var row: Dictionary = bench.rows[0]
	_check(row.p50 == 16.0 and row.p95 == 16.0 and row.p99 == 51.0 and row.worst == 120.0,
		"percentiles include stalls")
	_check(row.hitches == 2 and is_equal_approx(row.fps, 100.0 / 1.739) and row.ms == 2300,
		"frame rate uses total wall time and reports startup separately")


func _menu() -> void:
	UITheme.apply(root)
	var screen := SettingsMenu.new()
	root.add_child(screen)
	await process_frame
	await process_frame
	_tap(JOY_BUTTON_DPAD_UP)
	_check(root.gui_get_focus_owner() == screen._support_button, "D-pad up from graphics reaches support")
	_tap(JOY_BUTTON_A)
	var panel := screen._support
	if not is_instance_valid(panel):
		_check(false, "controller opens support")
		screen.queue_free()
		return
	await process_frame
	_check(panel.visible and not screen._panel.visible and panel._previous, "support starts with interrupted run")
	_check(panel._run.disabled, "benchmark locked outside the title")
	await _capture()
	_tap(JOY_BUTTON_A)
	_check(not panel._previous and panel._preview.text == DIAG.report(), "controller swaps back to live report")
	panel._save()
	_check(FileAccess.get_file_as_string(DIAG.REPORT) == panel._preview.text + "\n", "saved file matches preview exactly")
	_tap(JOY_BUTTON_RIGHT_SHOULDER)
	_check(screen._tab == 0, "support isolates control tabs")
	panel._limit.grab_focus()
	for _i in 3:
		_tap(JOY_BUTTON_A)
	_tap(JOY_BUTTON_DPAD_RIGHT)
	_tap(JOY_BUTTON_A)
	UserSettings.load_settings()
	_check(UserSettings.frame_limit == 45 and not UserSettings.vsync, "Deck-friendly 45 FPS and V-sync persist")
	UserSettings.driver_captions = false
	UserSettings.volumes.music = 0.5
	UserSettings.rebind("jump", false, KEY_F)
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	_check(UserSettings.driver_captions and UserSettings.reduced_motion and UserSettings.rumble == 0,
		"comfort preset reduces motion, adds captions and disables rumble")
	_tap(JOY_BUTTON_DPAD_DOWN)
	_tap(JOY_BUTTON_A)
	UserSettings.load_settings()
	_check(UserSettings.vsync and UserSettings.frame_limit == 60 and not UserSettings.fullscreen
		and UserSettings.quality == "performance", "safe display persists across reload")
	_check(UserSettings.volumes.music == 0.5 and UserSettings.display_key("jump") == KEY_F,
		"display changes preserve custom volume and controls")
	var cfg := ConfigFile.new()
	_check(cfg.load(UserSettings.PATH) == OK and cfg.get_value("online", "host") == PRIVATE,
		"settings writes preserve other sections")
	_tap(JOY_BUTTON_B)
	_check(screen._panel.visible and root.gui_get_focus_owner() == screen._support_button, "back restores focus")
	screen._reset.grab_focus()
	_tap(JOY_BUTTON_A)
	_check(UserSettings.frame_limit == 60, "one press cannot wipe custom settings")
	_tap(JOY_BUTTON_DPAD_RIGHT)
	screen._reset.grab_focus()
	_tap(JOY_BUTTON_A)
	_check(UserSettings.frame_limit == 60, "moving away cancels reset")
	_tap(JOY_BUTTON_A)
	_check(UserSettings.frame_limit == 0 and UserSettings.vsync, "confirmed reset restores shipped pacing")
	_tap(JOY_BUTTON_B)
	await process_frame
	_check(not is_instance_valid(screen), "controller closes settings normally")


func _capture() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir=") and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var path := arg.trim_prefix("--capture-dir=").path_join("support.jpg")
			_check(root.get_texture().get_image().save_jpg(path, 0.94) == OK, "saved support preview")

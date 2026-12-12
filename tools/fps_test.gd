extends SceneTree
# FPS overlay test (#28). Headless-safe:
#   godot --headless --path . -s tools/fps_test.gd      (exit code = failures)
# Default off, F3-equivalent toggle shows + persists, settings flag syncs
# live, frame history fills and worst-frame tracks, toggle back off restores
# the saved setting to off so the test leaves no trace in user://settings.cfg.

var _scene
var _fps
var _fails := 0
var _step := 0
var _wait := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		_fails += 1


func _saved_show_fps() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(UserSettings.PATH) != OK:
		return false
	return bool(cfg.get_value("graphics", "show_fps", false))


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(_scene)


func _process(_delta: float) -> bool:
	if _wait > 0:
		_wait -= 1
		return false
	_wait = 10
	match _step:
		0:
			_fps = _scene.get_node_or_null("FpsOverlay")
			_check(_fps is FpsOverlay, "fps overlay present")
			if _fps == null:
				print("FPS_DONE fails=", _fails + 1)
				quit(_fails + 1)
				return true
			# Force the known starting state regardless of this box's cfg.
			UserSettings.show_fps = false
			UserSettings.save_settings()
			_wait = 5
		1:
			_check(not _fps.is_showing(), "overlay hidden when setting is off (default)")
			_check(not _saved_show_fps(), "off state persisted")
			_fps.toggle()
			_check(_fps.is_showing(), "toggle shows the overlay")
			_check(UserSettings.show_fps, "toggle flips the setting")
			_check(_saved_show_fps(), "on state persisted to settings.cfg")
			_wait = 30
		2:
			_check(_fps._frames.size() > 5, "frame history fills while showing (%d)" % _fps._frames.size())
			_check(_fps._smooth_ms > 0.0, "smoothed frame time is live (%.2f ms)" % _fps._smooth_ms)
			_check(_fps.worst_ms() >= _fps._smooth_ms * 0.5, "worst frame tracked (%.2f ms)" % _fps.worst_ms())
			_check(FpsOverlay.fps_color(60.0) != FpsOverlay.fps_color(20.0),
				"fps colour bands differ (60 vs 20)")
			# Settings-menu path: flip only the flag, overlay must follow.
			UserSettings.show_fps = false
			UserSettings.save_settings()
			_wait = 5
		3:
			_check(not _fps.is_showing(), "overlay follows the settings flag live")
			_check(not _saved_show_fps(), "setting restored to off after test")
			print("FPS_DONE fails=", _fails)
			quit(_fails)
			return true
	_step += 1
	return false

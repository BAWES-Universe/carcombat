extends SceneTree
# Pause menu evidence frame (#26): start a round, let it run, open pause, capture.
# Usage: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
#          --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/pause_shot.gd
# Writes shot_pause.png in the project root (gitignored). Exit code = failures.

var _scene = null
var _t := 0.0
var _opened := false
var _fails := 0


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"bots": 3, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0}
	root.add_child(_scene)


func _process(delta: float) -> bool:
	_t += delta
	var game = _scene.get_node_or_null("Game")
	if game == null:
		return false
	if not _opened and _t > 2.0:
		_opened = true
		_t = 0.0
		var pause = _scene.get_node_or_null("PauseMenu")
		if pause == null or not pause.open_pause():
			print("FAIL pause did not open for the shot")
			_fails += 1
		return false
	if _opened and _t > 0.5:
		var img: Image = root.get_texture().get_image()
		if img == null:
			print("FAIL no image (dummy renderer; drop --headless)")
			_fails += 1
		else:
			img.save_png("res://shot_pause.png")
			print("PAUSE_SHOT res://shot_pause.png")
		print("PAUSE_SHOT_DONE fails=", _fails)
		quit(_fails)
		return true
	if _t > 10.0:
		print("PAUSE_SHOT_DONE fails=1 (timeout)")
		quit(1)
		return true
	return false

extends SceneTree
# FPS overlay evidence frame (#28): start a round, switch the overlay on,
# let the graph fill, capture. Restores the saved setting to off afterwards.
# Usage: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
#          --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/fps_shot.gd
# Writes shot_fps.png in the project root (gitignored). Exit code = failures.

var _scene = null
var _t := 0.0
var _on := false
var _fails := 0


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"bots": 3, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0}
	root.add_child(_scene)


func _process(delta: float) -> bool:
	_t += delta
	if not _on and _t > 3.0:
		_on = true
		_t = 0.0
		var fps = _scene.get_node_or_null("FpsOverlay")
		if fps == null:
			print("FAIL no FpsOverlay node")
			_fails += 1
		else:
			if not UserSettings.show_fps:
				fps.toggle()
		return false
	if _on and _t > 4.0:
		var img: Image = root.get_texture().get_image()
		if img == null:
			print("FAIL no image (dummy renderer; drop --headless)")
			_fails += 1
		else:
			img.save_png("res://shot_fps.png")
			print("FPS_SHOT res://shot_fps.png")
		# Leave the box's saved setting as we found it: off.
		UserSettings.show_fps = false
		UserSettings.save_settings()
		print("FPS_SHOT_DONE fails=", _fails)
		quit(_fails)
		return true
	if _t > 12.0:
		print("FPS_SHOT_DONE fails=1 (timeout)")
		quit(1)
		return true
	return false

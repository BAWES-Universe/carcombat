extends SceneTree
# Gameplay clip of one map: autopilot player + 4 bots, chase camera, round running.
#   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility \
#     --rendering-driver opengl3 --write-movie /tmp/clip.avi --fixed-fps 30 -s tools/map_clip.gd -- --map=desal [--secs=30]
var _scene
var _t := 0.0
var _secs := 30.0

func _initialize() -> void:
	var id := "desal"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			id = a.substr(6)
		elif a.begins_with("--secs="):
			_secs = float(a.substr(7))
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"map": id, "bots": 4, "autostart": true, "countdown": 0.5, "hitstop": false,
		"player_autopilot": true, "kill_target": 99, "round_time": 999.0}
	root.add_child(_scene)

func _process(delta: float) -> bool:
	_t += delta
	if _t >= _secs:
		quit(0)
		return true
	return false

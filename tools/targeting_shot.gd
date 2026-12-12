extends SceneTree
## Targeting captures: a bot parked ahead of the player; frames while the lock settles and once locked.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/targeting_shot.gd -- --out=DIR
var _scene
var _game
var _t := 0.0
var _out := "res://"
var _shots := {0.55: "acquire", 1.6: "locked", 2.3: "hits"}
var _placed := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	_scene = load("res://main.tscn").instantiate()
	_scene.game_options = {"map": "junkyard", "bots": 1, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0, "seed": 5}
	root.add_child(_scene)

func _process(delta: float) -> bool:
	_game = _scene.get_node_or_null("Game")
	if _game == null or _game.bots.is_empty():
		return false
	var p = _game.player
	var b = _game.bots[0]
	if not _placed or _t < 0.5:
		_placed = true
		var xf: Transform3D = p.car.global_transform
		var fwd := -xf.basis.z
		b.car.global_transform = Transform3D(xf.basis, xf.origin + fwd * 24.0 + xf.basis.x * 4.0)
		b.car.linear_velocity = Vector3.ZERO
		var brain = b.car.get_node_or_null("Brain")
		if brain:
			brain.enabled = false
		p.car.linear_velocity = Vector3.ZERO
		p.health = p.max_health
	_t += delta
	if _t > 1.7 and _t < 2.3 and p.has_method("fire_rocket"):
		p.want_mg = true
	for k in _shots.keys():
		if _t >= k:
			var img := root.get_viewport().get_texture().get_image()
			img.save_png(_out + "/" + _shots[k] + ".png")
			print("SHOT ", _shots[k])
			_shots.erase(k)
	if _shots.is_empty():
		quit(0)
		return true
	return false

extends SceneTree
## Real-time director for Godot Movie Maker. No goal injection or ball motion overrides.
## Use --fixed-fps 24 --write-movie /tmp/Furnace.avi -s tools/heatball_clip.gd
var t := 0.0
var shot: Camera3D
var part := 0


func _initialize() -> void:
	var m = load("res://main.tscn").instantiate()
	m.game_options = {"mode": "heatball", "seats": "solo", "countdown": 3.7, "seed": 42, "player_autopilot": true}
	root.add_child(m)
	current_scene = m


func _process(delta: float) -> bool:
	if not is_instance_valid(current_scene):
		return false
	var g: HeatballMode = current_scene.game
	t += delta
	if part == 0:
		if not shot:
			g.hud.hide()
			shot = Camera3D.new()
			shot.fov = 56
			current_scene.add_child(shot)
			shot.current = true
		var b := smoothstep(0, 2.6, t)
		shot.look_at_from_position(Vector3(24, 6, 15).lerp(Vector3(-2, 1.8, 6), b), Vector3(0, 2.6, 0))
		if t > 2.65:
			shot.queue_free()
			g.cam.current = true
			g.hud.show()
			part = 1
	elif part == 1 and t > 6.85:
		MatchMenu.launch(
			self, {"mode": "heatball", "seats": "duel", "countdown": 1.0, "seed": 42, "player_autopilot": true}
		)
		t = 0
		part = 2
	elif part == 2:
		# Let P1 win the second kickoff by holding P2 for the first 0.6s of live play.
		g.cars[1].use_override = t < 1.6
		if t > 5.85:
			quit()
	return false

extends SceneTree
## Reproduce the gameplay takes using Movie Maker. E.g.
## --fixed-fps 24 --write-movie /tmp/yard.avi -s tools/visual_clip.gd -- junkyard
## First take stages a weakened opponent on the jump line. All motion, hits, score
## and destruction after setup are simulated by the game. Flare Field and the
## split-screen kickoff use AI. In the three establishing shots the director
## controls the camera and triggers the level's collapse and electrical surge.
var arena := "junkyard"
var time := 0.0
var shot: Camera3D


func _initialize() -> void:
	if OS.get_cmdline_user_args().size():
		arena = OS.get_cmdline_user_args()[0]
	var m = load("res://main.tscn").instantiate()
	m.game_options = {
		"map": arena,
		"autostart": true,
		"bots": 4,
		"countdown": 0.0,
		"hitstop": false,
		"seed": 42,
		"player_autopilot": true
	}
	if arena == "junkyard":
		m.game_options.merge({"player_autopilot": false, "bots": 1}, true)
	elif arena == "furnace":
		m.game_options.merge({"mode": "heatball", "seats": "duel", "countdown": 1.0}, true)
	root.add_child(m)
	current_scene = m
	if arena in ["desal", "corniche", "canyon"]:
		shot = Camera3D.new()
		shot.fov = 58
		m.add_child(shot)


func _process(delta: float) -> bool:
	var g = current_scene.game
	time += delta
	if arena == "junkyard":
		var player = g.player
		var rival = g.bots[0]
		if time <= delta:
			player.read_player_input = false
			player.car.use_override = true
			player.car.heat = 74.0
			player.car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.3, -18))
			rival.car.get_node("Brain").enabled = false
			rival.car.global_transform = Transform3D(Basis(Vector3.UP, -1.5), Vector3(1.6, 0.95, -42))
			rival.health = 44
			rival.shield = 0
		player.car.override_in = {
			"throttle": 1.0 if time < 3.2 else 0.15,
			"steer": -0.8 if time > 3.1 else 0.0,
			"handbrake": time > 3.1,
			"nitro": time > 1.25 and time < 1.67
		}
		player.want_mg = time > 0.42 and time < 1.15
		player.want_rocket = time > 0.82 and time < 0.94
		if time > 4.1:
			print("Take complete at ", player.car.global_position, " kills=", player.kills)
			quit()
	elif arena == "furnace":
		g.cars[1].use_override = time < 1.6
		if time > 5.85:
			quit()
	elif shot:
		if time <= delta:
			shot.current = true
			if arena == "desal":
				get_first_node_in_group("map_hazard_zone").trigger(null, true)
		for layer in current_scene.find_children("*", "CanvasLayer", true, false):
			layer.hide()
		if arena == "corniche":
			shot.look_at_from_position(
				Vector3(27 + time * 6, 6 + time * 1.8, 1 - time * 11), Vector3(0, 10 - 3 * time, -40 - 4 * time)
			)
			if time > 0.85 and time - delta <= 0.85:
				get_first_node_in_group("map_destructible").break_now()
			if time > 2.75:
				quit()
		elif arena == "desal":
			shot.look_at_from_position(Vector3(50 - time * 16, 2.9 - time * 1.7, 3), Vector3(0, 1, 0))
			if time > 1.9:
				quit()
		else:
			shot.look_at_from_position(Vector3(51 - time * 12, 9 - time * 3, 24 + time * 3), Vector3(-3, 4, -4))
			if time > 1.8:
				quit()
	elif time > 5.25:
		quit()
	return false

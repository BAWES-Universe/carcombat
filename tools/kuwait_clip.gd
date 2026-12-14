extends SceneTree
## Reproducible 24 fps Movie Maker takes. Input and starting positions are
## staged. Driving, pickup claims, combat and scoring use actual match logic.
## --fixed-fps 24 --write-movie /tmp/port.avi -s tools/kuwait_clip.gd -- port
var take: String
var time := 0.0
var scene
var shot: Camera3D


func _initialize() -> void:
	if "--field" in OS.get_cmdline_user_args():
		if not preload("res://tools/steam_scene.gd").install():
			quit(1)
			return
		process_frame.connect(preload("res://tools/steam_scene.gd").mute_score)
	take = OS.get_cmdline_user_args()[0]
	scene = load("res://main.tscn").instantiate()
	var arena: String = {
		"port": "shuwaikh",
		"rush": "souq",
		"jump": "mutla",
		"cut": "mutla",
		"market": "corniche",
		"clash": "souq",
		"bounty": "souq",
		"launch": "shuwaikh"
	}[take]
	var mode: String = {"rush": "rush", "clash": "clash", "bounty": "bounty"}.get(take, "deathmatch")
	scene.game_options = {
		"map": arena,
		"mode": mode,
		"seed": 42,
		"autostart": true,
		"hitstop": false,
		"bots": 2 if take == "clash" else 1,
		"player_autopilot": take == "clash",
		"countdown": 0.0
	}
	root.add_child(scene)
	current_scene = scene


func _process(dt: float) -> bool:
	if has_meta(&"exiting"):
		return false
	var g = scene.game
	var car = scene.car
	if time == 0.0:
		if take != "clash":
			car.use_override = true
			car.heat = 80
		if take not in ["clash", "rush"]:
			g.player.read_player_input = false
			var rival = g.bots[0]
			rival.car.get_node("Brain").enabled = false
			if take == "bounty":
				g.bounty.award(g.combatants, rival, g.player)
				car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 47))
				rival.car.global_transform = Transform3D(Basis(Vector3.UP, -1.5), Vector3(1.2, 0.95, 18))
				rival.health = 45
				rival.shield = 0
			elif take == "port":
				shot = Camera3D.new()
				shot.fov = 61
				scene.add_child(shot)
				shot.current = true
			elif take == "launch":
				car.global_transform = Transform3D(Basis.IDENTITY, Vector3(47, 1.3, 86))
			elif take == "market":
				car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-50, 1.3, -74))
			elif take == "cut":
				car.global_transform = Transform3D(Basis.IDENTITY, Vector3(28, 1.2, 53))
			elif take == "jump":
				car.global_transform = Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-67, 1.5, 64))
	time += dt
	if take == "port":
		for layer in scene.find_children("*", "CanvasLayer", true, false):
			layer.hide()
		shot.look_at_from_position(Vector3(22 - time * 7, 14 - time * 1.6, 48 - time * 6), Vector3(0, 12, -6))
	if take in ["port", "cut"]:
		var at := 0.75 if take == "port" else 1.5
		if time >= at and time - dt < at:
			get_first_node_in_group("map_destructible").break_now()
	if take == "bounty":
		g.player.want_mg = time > 0.48 and time < 1.24
		g.player.want_rocket = time > 0.94 and time < 1.09
	if take != "clash":
		car.override_in = {
			"throttle": 1.0, "nitro": (take == "jump" and time > 1.0) or (take == "bounty" and time > 1.58 and time < 2)
		}
	var duration: float = {
		"rush": 4.55,
		"jump": 4.12,
		"port": 2.85,
		"clash": 5.1,
		"bounty": 3.45,
		"launch": 4.5,
		"cut": 3.45,
		"market": 3.86
	}[take]
	if time > duration:
		print("Take ", take, " complete at ", car.global_position)
		if take == "bounty":
			print("Score ", g.score_for(g.player))
		preload("res://scripts/audio/audio_shutdown.gd").request(self, scene)
	return false

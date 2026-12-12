extends SceneTree
## Repeatable live-game capture. Use --fixed-fps 24 --write-movie /tmp/reel.avi
## -s tools/long_road_clip.gd -- grid | market | duel | ridge | atlas | bridge
## Grid uses the standard spawn and bots. The other takes stage a starting
## position and scripted driving inputs. Market cuts to the final 3s of truce.
var scene
var take := "grid"
var frame := 0
var aerial: Camera3D
var rack: SpecialWeapons


func _initialize() -> void:
	if OS.get_cmdline_user_args().size():
		take = OS.get_cmdline_user_args()[0]
	scene = load("res://main.tscn").instantiate()
	scene.game_options = {
		"map": "safat" if take == "grid" else "wafra", "mode": "royale",
		"seed": 965, "variant": "hero", "countdown": 0.2, "autostart": true,
		"hitstop": false, "career": false
	}
	if take == "duel":
		scene.game_options.merge({"bots": 2, "seed": 966}, true)
	root.add_child(scene)
	current_scene = scene


func _stage() -> void:
	var g = scene.game
	var car = scene.car
	car.use_override = true
	g.player.read_player_input = false
	if take == "grid":
		return
	if take == "ridge":
		aerial = Camera3D.new()
		aerial.far = 2400
		aerial.fov = 62.0
		scene.add_child(aerial)
		aerial.make_current()
		for layer in scene.find_children("*", "CanvasLayer", true, false):
			layer.hide()
		return
	var pos := Vector3(-139, 1.25, 0)
	if take == "duel":
		pos = Vector3(-79, 0.95, 0)
		for bot in g.bots:
			bot.car.get_node("Brain").enabled = false
			bot.car.use_override = true
			bot.car.linear_velocity = Vector3.ZERO
			bot.car.angular_velocity = Vector3.ZERO
			bot.car.override_in = {}
		g.bots[0].car.global_transform = Transform3D(Basis(Vector3.UP, 0.4), Vector3(-61, 1, -0.5))
		g.bots[0].health = 66
		g.bots[1].car.global_position = Vector3(-190, 3, 0)
		rack = SpecialWeapons.of(g.player)
		for kind in ["freeze", "homing", "power", "mines"]:
			rack.give(kind)
		rack.select("freeze")
	if take == "bridge":
		pos = Vector3(-120, 1.25, 56)
	car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), pos)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.heat = 90
	g.cam.snap_to_target()
	var cut := 0.0 if take == "atlas" else (17.0 if take == "market" else 24.0)
	if take == "duel":
		cut = 346.0
		g._last_tick = int(cut)
	g.flow.tick(cut)
	g.time_left -= cut


func _process(_dt: float) -> bool:
	var last := 155
	if take == "duel":
		last = 138
	if take == "market":
		last = 234
	elif take == "atlas":
		last = 68
	elif take == "ridge":
		last = 93
	if frame > last:
		return true
	if frame == 8:
		_stage()
	if frame >= 8:
		if take == "duel":
			if frame == 21 or frame == 54:
				rack.fire()
			if frame == 43:
				rack.select("power")
			scene.car.override_in = {"throttle": float(frame >= 71), "nitro": frame > 99}
			if frame % 12 == 0:
				print("DUEL ", frame, " ", rack.current, " hp ", scene.game.bots[0].health,
					" frost ", SpecialWeapons.of(scene.game.bots[0]).frozen, " KOs ", scene.game.player.kills)
		elif aerial:
			aerial.global_position = Vector3(-168 + frame * 1.42, 104 - frame * 0.67, 160 - frame * 0.8)
			aerial.look_at(Vector3(12, 4, -22))
		else:
			scene.car.override_in = {"throttle": float(take != "atlas"),
				"nitro": (take == "market" and frame > 94) or (take == "bridge" and frame > 29)}
			scene.game.player.want_mg = take == "grid"
			if take == "atlas" and frame in [16, 43]:
				var key := InputEventKey.new()
				key.physical_keycode = KEY_M
				key.keycode = KEY_M
				key.pressed = frame == 16
				Input.parse_input_event(key)
		if frame % 24 == 0:
			print("FRAME ", frame, " at ", scene.car.position, " draws ",
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				" visible primitives ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if frame == last:
		scene.queue_free()
	frame += 1
	return false

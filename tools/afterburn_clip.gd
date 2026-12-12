extends SceneTree
## Repeatable game captures. Run with Movie Maker --fixed-fps 24 --write-movie /tmp/take.avi
## -s tools/afterburn_clip.gd -- runway, seats or ice. Poses, equipment and inputs are staged.
## The ice take uses a close camera and hides the HUD.
var scene
var seats := false
var ice := false
var closeup: Camera3D
var frame := 0
var rival
var gun
var second


func _initialize() -> void:
	ice = OS.get_cmdline_user_args().has("ice")
	seats = OS.get_cmdline_user_args().has("seats")
	scene = load("res://main.tscn").instantiate()
	scene.game_options = {
		"map": "souq" if seats else "safat", "mode": "clash" if seats else "deathmatch",
		"bots": 0 if seats else 1, "seed": 965, "variant": "hero",
		"countdown": 0.0, "autostart": true, "hitstop": false, "career": false
	}
	root.add_child(scene)
	current_scene = scene


func _stage() -> void:
	var g = scene.game
	rival = g.seats[1] if seats else g.bots[0]
	if not seats:
		rival.car.get_node("Brain").enabled = false
	for c in [g.player, rival]:
		c.car.use_override = true
		c.read_player_input = false
		c.car.heat = 88
		c.shield = 0
		c.car.linear_velocity = Vector3.ZERO
		c.car.angular_velocity = Vector3.ZERO
	gun = SpecialWeapons.of(g.player)
	second = SpecialWeapons.of(rival)
	for kind in ["freeze", "homing", "power", "napalm", "mines"]:
		gun.give(kind)
	gun.select("homing")
	if seats:
		second.give("mines")
		second.give("napalm")
		rival.car.heat = 14
	else:
		scene.car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1, 99))
		rival.car.global_transform = Transform3D(Basis(Vector3.UP, 2.1), Vector3(0.8, 1, 85))
		rival.health = 82
		g.cam.snap_to_target()
		if ice:
			closeup = Camera3D.new()
			closeup.fov = 39.0
			scene.add_child(closeup)
			closeup.make_current()
			for layer in scene.find_children("*", "CanvasLayer", true, false):
				layer.hide()


func _process(_dt: float) -> bool:
	var last := 70 if seats else (94 if ice else 157)
	if frame > last:
		return true
	if frame == 3:
		_stage()
	if frame >= 3:
		var c = scene.game.player
		var burn := frame > 96 or (seats and frame > 42)
		scene.car.override_in = {"throttle": float(frame > 88 or seats), "nitro": burn}
		if seats:
			rival.car.override_in = {"throttle": 1.0, "steer": 0.16}
			if frame == 24:
				second.cycle()
			if frame == 33:
				gun.cycle()
			if frame == 45:
				second.fire()
		else:
			if ice:
				var pos: Vector3 = rival.car.global_position + Vector3.UP * 0.68
				closeup.global_position = pos + Vector3(-3.5 + frame * 0.05, 1.35, 6.25)
				closeup.look_at(pos)
				rival._tag_visible(false)
			c.want_mg = not ice and frame >= 45 and frame < 64
			if frame == 14:
				gun.cycle()
			if frame == 23:
				gun.fire()
			if not ice and frame == 51:
				gun.cycle(-1)
			if not ice and frame == 60:
				gun.cycle(-1)
			if not ice and frame == 68:
				gun.fire()
			if not ice and frame == 84:
				c.fire_rocket()
		if frame % 12 == 0:
			print("TAKE ", frame, "  ", gun.current, " hp ", rival.health,
				" frozen ", second.frozen, " heat ", scene.car.heat, "  ", scene.car.position,
				" calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	if frame == last:
		scene.queue_free()
	frame += 1
	return false

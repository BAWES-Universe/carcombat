extends SceneTree
## Matched combat footage. Same arena, real HUD/mixer and fixed camera on
## both revisions. The drivers are parked to isolate timing and feedback.
## godot --path . --rendering-method gl_compatibility --fixed-fps 24 \
##   --write-movie /tmp/gulf.avi -s tools/gulf_flight.gd -- --quality=performance

var _scene
var _frame := 0
var _shots := ""


func _initialize() -> void:
	# For stills only, replace --write-movie PATH with --disable-render-loop
	# and pass --shots=DIR as an additional user argument.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=")
	_scene = load("res://main.tscn").instantiate()
	_scene.game_options = {"map": "mutla", "bots": 1, "autostart": true, "countdown": 0.0,
		"hitstop": false, "kill_target": 99, "round_time": 999.0, "seed": 5, "career": false}
	root.add_child(_scene)


func _park(c: Combatant, x: float, yaw: float) -> void:
	c.car.global_transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(x, 0.65, 78))
	c.car.linear_velocity = Vector3.ZERO
	c.car.angular_velocity = Vector3.ZERO
	c.car.freeze = true
	c.car.use_override = true
	c.car.set_physics_process(false)
	c.read_player_input = false
	c.shield = 0.0


func _process(_dt: float) -> bool:
	var game = _scene.get_node_or_null("Game")
	if game == null or game.bots.is_empty():
		return false
	var p: Combatant = game.player
	var rival: Combatant = game.bots[0]
	var rack := SpecialWeapons.of(p)
	_frame += 1
	if _frame == 1:
		rival.car.get_node("Brain").enabled = false
		_scene.get_node("AudioDirector")._dice.seed = 965
		_park(p, -42.0, -PI * 0.5)
		_park(rival, -12.0, PI * 0.5)
		p.car.add_heat(100.0)
		var cam: Camera3D = _scene.cam
		cam.set_process(false)
		cam.set_physics_process(false)
		cam.look_at_from_position(Vector3(-49.5, 3.15, 85.5), Vector3(-35, 1.65, 78))
		cam.fov = 46
	if _frame == 23:
		print("Rocket ", p.fire_rocket(), " hp=", rival.health)
	if _frame == 43:
		rack.give("napalm")
	if _frame == 48:
		if p.car.input_source is LocalCarInput:
			p.car.input_source.loadout.selected = "napalm"
		rack.select("napalm")
	if _frame == 57:
		print("Napalm ", rack.fire(), " hp=", rival.health)
	if not _shots.is_empty() and _frame in [30, 64, 75, 96]:
		RenderingServer.force_draw()
		var name := "%s/flight-%02d.png" % [_shots, _frame]
		var result := root.get_texture().get_image().save_png(name)
		print("GULF_FLIGHT ", name, " result=", result, " hp=", rival.health)
		if result != OK:
			quit(1)
			return false
	if _frame == 100:
		print("End hp=", rival.health)
		quit()
	return false

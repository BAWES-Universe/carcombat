extends SceneTree
## Offline art direction for the store team. See docs/STEAM_STORE.md.
## The camera, inputs and starting grid are staged. Projectile flight, collisions,
## tyre slip, boost, scoring, lights, weather and post effects belong to the game.
const BEATS := {
	"runway": {"map": "safat", "still": 2.02},
	"clash": {"map": "safat", "mode": "clash", "still": 2.08},
	"market": {"map": "souq", "still": 1.85, "variant": "police"},
	"kickoff": {"map": "furnace", "mode": "heatball", "still": 1.43},
	"ramp": {"map": "junkyard", "still": 1.44},
	"ridge": {"map": "jal", "mode": "royale", "still": 1.64, "variant": "raider"},
	"frontier": {"map": "wafra", "mode": "royale", "still": 2.5, "variant": "desert"},
}
var _beat := "runway"
var _out := "user://steam-shots"
var _still := -1.0
var _clean := false
var _track := false
var _movie := false
var _end := 5.0
var _scene
var _game
var _lens: Camera3D
var _age := 0.0
var _staged := false
var _fired := false
var _warm := false


# The replay can run without attached hardware. Keep the live seat's
# binding resolution so the second rack displays controller prompts.
class SecondSeat extends LocalCarInput:
	func drive(car) -> Dictionary:
		return car.override_in

	func prompt_device() -> int:
		return 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--beat="):
			_beat = arg.trim_prefix("--beat=")
		elif arg.begins_with("--quality="):
			continue  # PostFX preset
		elif arg.begins_with("--at="):
			_still = arg.trim_prefix("--at=").to_float()
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg == "--clean":
			_clean = true
		elif arg == "--track":
			_track = true
			_clean = true
		elif arg.begins_with("--end="):
			_end = clampf(arg.trim_prefix("--end=").to_float(), 1.0, 5.0)
		elif arg == "--movie":
			_movie = true
		else:
			_fail("Unknown option " + arg)
			return
	if DisplayServer.get_name() == "headless":
		_fail("Capture needs a display and a renderer.")
		return
	if not BEATS.has(_beat) or (_track and _beat != "runway"):
		_fail("Choose one of %s. --track requires runway." % [BEATS.keys()])
		return
	var cue: Dictionary = BEATS[_beat]
	if _still < 0:
		_still = cue.still
	if not _movie and not (_still >= 0.1 and _still <= 5.0):
		_fail("Still time must be between 0.1 and 5 seconds.")
		return
	# Mirror the public Steam field package, even in editor captures.
	if not preload("res://tools/steam_scene.gd").install():
		_fail("Missing field art")
		return
	UserSettings.driver_voices = false
	UserSettings.driver_captions = false
	_scene = load("res://main.tscn").instantiate()
	var opts := {
		"mode": cue.get("mode", "deathmatch"), "map": cue.map, "autostart": true,
		"career": false, "countdown": 0.0, "seed": 965, "hitstop": false, "weather": "clear"
	}
	if _beat == "kickoff":
		opts.merge({"seats": "solo", "player_autopilot": true})
	elif _beat == "clash":
		opts.merge({"bots": 0, "rivals": ["hero", "raider"]})
	else:
		opts["variant"] = cue.get("variant", "hero")
		if _beat == "ridge":
			opts["seed"] = 966
			opts["bots"] = 3
		elif _beat != "frontier":
			opts["bots"] = 1 if _beat == "runway" else 3
	_scene.game_options = opts
	root.add_child(_scene)
	current_scene = _scene


func _fail(message: String) -> void:
	printerr("CAPTURE_FAILED ", message)
	quit(1)


func _place(c, pos: Vector3, speed: float) -> void:
	c.read_player_input = false
	c.car.use_override = true
	var brain = c.car.get_node_or_null("Brain")
	if brain:
		brain.enabled = false
	c.car.global_transform = Transform3D(Basis.IDENTITY, pos)
	c.car.linear_velocity = Vector3.FORWARD * speed
	c.car.angular_velocity = Vector3.ZERO
	c.car.override_in = {"throttle": 0.0}
	c.car.heat = 85.0


func _stage() -> void:
	preload("res://tools/steam_scene.gd").mute_score()
	_game = _scene.game
	if not is_instance_valid(_game):
		_fail("Could not start an offline match")
		return
	_staged = true
	# No voice lines, captions, notifications or diagnostic overlays in a reel.
	UserSettings.driver_voices = false
	UserSettings.driver_captions = false
	_scene.get_node("FpsOverlay").hide()
	if _clean:
		for layer in _scene.find_children("*", "CanvasLayer", true, false):
			layer.hide()
	if _beat == "kickoff":
		return
	var p = _game.player
	match _beat:
		"runway", "clash":
			_place(p, Vector3(-9, 0.69, 150), 12.0)
			_place(_game.combatants[1], Vector3(-6, 0.69, 120), 7.0)
			var rack := SpecialWeapons.of(p)
			rack.give("napalm")
			rack.select("napalm")
			if _beat == "clash":
				var second := SecondSeat.new()
				second.seat = 1
				_game.seats[1].car.input_source = second
				_game.seats[1].car.use_override = false
				_game.cameras[1].seat_controls = second
				_game.cameras[1].snap_to_target()
		"market":
			_place(p, Vector3(29, 0.69, 70), 8.0)
		"ramp":
			_place(p, Vector3(0, 0.69, -23), 10.0)
		"ridge":
			# Stage the closing eye on the approach to the Sky Array. Advance
			# exposure with the clock so the cut doesn't replay all storm ticks.
			_game.flow.tick(380.0)
			_game.time_left = _game.round_time - 380.0
			_game._last_tick = 380
			_game._update_deployment()
			_place(p, Vector3(-5, 26.69, -632), 26.0)
			_place(_game.bots[0], Vector3(-4, 26.69, -672), 15.0)
			_place(_game.bots[1], Vector3(6, 26.69, -646), 23.0)
			_place(_game.bots[2], Vector3(-12, 26.69, -660), 12.0)
			for foe in _game.bots:
				foe.shield = 0
				foe.car.override_in = {"throttle": 0.43}
			var rack := SpecialWeapons.of(p)
			rack.give("homing")
			rack.select("homing")
		"frontier":
			_place(p, Vector3(0, 0.69, 132), 18.0)
	_game.cam.snap_to_target()
	if _track:
		_lens = Camera3D.new()
		_scene.add_child(_lens)
		_lens.make_current()


func _physics_process(delta: float) -> bool:
	if not _staged or not is_instance_valid(_scene):
		return false
	_age += delta
	if _beat == "kickoff":
		return false
	var p = _game.player
	match _beat:
		"runway", "clash":
			p.car.override_in = {"throttle": 0.40 if _age < 2.35 else 1.0}
			_game.combatants[1].car.override_in = {"throttle": 0.4}
			p.want_mg = _age >= 0.25 and _age < 1.44
			if not _fired and _age >= 1.62:
				_fired = SpecialWeapons.of(p).fire()
				if not _fired:
					_fail("Napalm release blocked")
		"market":
			p.car.override_in = {"throttle": 1.0, "nitro": _age > 1.1 and _age < 2.0}
		"ramp":
			p.car.override_in = {"throttle": 1.0}
		"ridge":
			p.car.override_in = {"throttle": 0.75, "nitro": _age > 1.98 and _age < 2.52}
			p.want_mg = _age > 0.4 and _age < 1.92
			if _age >= 1.12 and not _fired:
				_fired = SpecialWeapons.of(p).fire()
		"frontier":
			p.car.override_in = {"throttle": 1.0, "nitro": _age > 1.85 and _age < 2.9}
	return false


func _process(_delta: float) -> bool:
	if not is_instance_valid(_scene):
		return _staged
	if not _staged:
		_stage()
	if _lens:
		var pos: Vector3 = _game.player.car.global_position
		var t := smoothstep(0.1, 4.85, _age)
		_lens.fov = lerpf(38.0, 47.0, t)
		_lens.look_at_from_position(pos + Vector3(-11, 3, 7).lerp(Vector3(-6, 2.4, 5), t),
			pos + Vector3(0, 0.6, -6.0))
	if _movie:
		if _age >= _end:
			# Release active emitters and mixer voices before closing the writer.
			_scene.queue_free()
	elif _age >= _still:
		_save()
	elif not _warm:
		# Initialize the viewport pair for --disable-render-loop users.
		RenderingServer.force_draw(false)
		_warm = true
	return false


func _save() -> void:
	if _clean:
		for layer in _scene.find_children("*", "CanvasLayer", true, false):
			layer.hide()
	RenderingServer.force_draw(false)
	var frame := root.get_texture().get_image()
	var folder := ProjectSettings.globalize_path(_out)
	if not frame or frame.is_empty() or DirAccess.make_dir_recursive_absolute(folder) != OK:
		_fail("Missing image or unwritable output folder")
		return
	var style := "track" if _track else ("clean" if _clean else "hud")
	var path := folder.path_join("%s-%s-%04d.jpg" % [_beat, style, roundi(_still * 1000.0)])
	if frame.save_jpg(path, 0.97) != OK:
		_fail("Could not write " + path)
		return
	print("CAPTURE_OK ", path, " ", frame.get_size(), " at ", _age)
	_scene.queue_free()

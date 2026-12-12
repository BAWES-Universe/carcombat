extends SceneTree
## Targeting captures on open ground. Places the player and a bot face to face on a clear lane
## after the chase camera has settled, then captures lock acquire, locked, hits, the off-screen
## lock arrow and couch split-screen.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##   -s tools/targeting_shot.gd -- --out=DIR [--split]
var _scene
var _game
var _t := 0.0
var _out := "res://"
var _split := false
var _ready := false
var _staged := false
var _saved := {}
var _side_cam: Camera3D
var _acq_seen := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
		elif a == "--split":
			_split = true
	_scene = load("res://main.tscn").instantiate()
	if _split:
		_scene.game_options = {"map": "souq", "mode": "clash", "bots": 2, "autostart": true, "countdown": 0.0,
			"hitstop": false, "seed": 5}
	else:
		_scene.game_options = {"map": "mutla", "bots": 1, "autostart": true, "countdown": 0.0, "hitstop": false,
			"kill_target": 99, "round_time": 999.0, "seed": 5}
	root.add_child(_scene)

func _place(car, pos: Vector3, look_at: Vector3) -> void:
	car.global_transform = Transform3D(Basis.looking_at(Vector3(look_at.x - pos.x, 0, look_at.z - pos.z), Vector3.UP), pos)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO

func _park_away() -> void:
	# Before staging, keep the bot out of the lock cone so the lock starts on cue.
	var p = _game.player
	var bot = _game.bots[0]
	_place(p.car, Vector3(-48, 1.4, 62), Vector3(20, 0, 62))
	_place(bot.car, Vector3(-80, 1.4, 62), Vector3(-90, 0, 62))
	bot.car.get_node("Brain").enabled = false
	p.car.use_override = true
	p.read_player_input = false

func _setup() -> void:
	if _split:
		var a = _game.seats[0]
		var b = _game.seats[1]
		_place(a.car, Vector3(-60, 1.5, 30), Vector3(-20, 0, 30))
		_place(b.car, Vector3(-44, 1.5, 33), Vector3(-80, 0, 30))
		return
	var p = _game.player
	var bot = _game.bots[0]
	_place(p.car, Vector3(-48, 1.4, 62), Vector3(20, 0, 62))
	_place(bot.car, Vector3(-22, 1.4, 64), Vector3(-48, 0, 62))

func _physics_process(_d: float) -> bool:
	if not _ready or _game == null or _split:
		return false
	var p = _game.player
	p.want_mg = _t > 3.4 and _t < 4.3
	p.want_rocket = _t > 3.9 and _t < 4.0
	return false

func _process(delta: float) -> bool:
	_game = _scene.get_node_or_null("Game")
	if _game == null:
		return false
	if _split and (_game.get("seats") == null or _game.seats.size() < 2):
		return false
	if not _split and _game.bots.is_empty():
		return false
	if not _ready:
		_ready = true
		if _split:
			_setup()
		else:
			_park_away()
		return false
	_t += delta
	if _split:
		if _t < 0.5:
			_setup()
		if _t > 1.2 and _t < 2.0:
			for s in _game.seats:
				s.want_mg = true
		if _t >= 2.2 and not _saved.has("splitscreen"):
			_save("splitscreen")
		if _t > 2.4:
			quit(0)
			return true
		return false
	if _t < 1.6:
		_park_away()
		return false
	if not _staged:
		_staged = true
		_setup()
	if _t < 1.75:
		_setup()
	var p = _game.player
	if _acq_seen and not _saved.has("acquire") and _t >= 1.97:
		_save("acquire")
	if not _acq_seen and p.target != null and p.lock_strength() > 0.2 and p.lock_strength() < 0.85:
		_acq_seen = true   # capture on the next frame, after the overlay has redrawn
	if _t >= 3.2 and not _saved.has("locked"):
		_save("locked")
	if _t >= 4.25 and not _saved.has("hits"):
		_save("hits")
	if _t >= 4.9 and _side_cam == null:
		# Swing the view 90 degrees off the nose, as a fast camera whip would: the lock stays on
		# the bot ahead while it leaves the frame.
		_side_cam = Camera3D.new()
		_scene.add_child(_side_cam)
		var car = p.car
		var right: Vector3 = car.global_transform.basis.x
		_side_cam.look_at_from_position(car.global_position - right * 8.0 + Vector3.UP * 3.0,
			car.global_position + right * 10.0 + Vector3.UP * 1.0)
		_side_cam.current = true
	if _t >= 5.2 and not _saved.has("offscreen"):
		_save("offscreen")
		quit(0)
		return true
	return false

func _save(name: String) -> void:
	_saved[name] = true
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(_out + "/" + name + ".png")
	var p = _game.player if not _split else _game.seats[0]
	var extra := ""
	if not _split and _game.hud != null and _game.hud._reticle != null:
		extra = " numbers=%d state=%s live_target=%s" % [_game.hud._reticle._numbers.size(), _game.state, _game.hud._reticle._target()]
	print("SHOT ", name, " t=", snappedf(_t, 0.01), " target=", p.target.display_name if p.target != null else "none",
		" lock=", snappedf(p.lock_strength(), 0.01), extra)

extends SceneTree
## ~10 s targeting clip on Mutla's open north road: lock acquire, locked, MG/rocket hits, a kill,
## then the bot drives across and the player turns so the lock leaves the frame.
## xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##   --write-movie /tmp/targeting.avi --fixed-fps 30 -s tools/targeting_clip.gd
var _scene
var _game
var _t := 0.0
var _ready := false
var _staged := false

func _initialize() -> void:
	_scene = load("res://main.tscn").instantiate()
	_scene.game_options = {"map": "mutla", "bots": 1, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0, "seed": 5}
	root.add_child(_scene)

func _place(car, pos: Vector3, look_at: Vector3) -> void:
	car.global_transform = Transform3D(Basis.looking_at(Vector3(look_at.x - pos.x, 0, look_at.z - pos.z), Vector3.UP), pos)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO

func _park(behind: bool) -> void:
	var p = _game.player
	var bot = _game.bots[0]
	_place(p.car, Vector3(-48, 1.4, 62), Vector3(20, 0, 62))
	if behind:
		_place(bot.car, Vector3(-80, 1.4, 62), Vector3(-90, 0, 62))
	else:
		_place(bot.car, Vector3(-20, 1.4, 63), Vector3(-48, 0, 62))
	bot.car.get_node("Brain").enabled = false
	p.car.use_override = true
	p.read_player_input = false

func _physics_process(_d: float) -> bool:
	if not _ready or _game == null:
		return false
	var p = _game.player
	var bot = _game.bots[0]
	p.want_mg = (_t > 3.6 and _t < 5.2) or (_t > 6.0 and _t < 7.6)
	p.want_rocket = (_t > 5.3 and _t < 5.4) or (_t > 7.0 and _t < 7.1)
	if _t > 7.8:
		# Bot crosses in front; player turns with it, then the bot slips past the nose.
		bot.car.use_override = true
		bot.car.override_in = {"throttle": 0.8, "steer": 0.0, "handbrake": false, "nitro": false}
	if _t > 8.6:
		p.car.override_in = {"throttle": 0.3, "steer": -0.35 if _t < 9.4 else 0.6, "handbrake": false, "nitro": false}
	return false

func _process(delta: float) -> bool:
	_game = _scene.get_node_or_null("Game")
	if _game == null or _game.bots.is_empty():
		return false
	if not _ready:
		_ready = true
		_park(true)
		return false
	_t += delta
	if _t < 1.4:
		_park(true)
	elif not _staged:
		_staged = true
		_park(false)
	if _t > 10.5:
		quit(0)
		return true
	return false

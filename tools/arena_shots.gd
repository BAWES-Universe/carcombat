extends SceneTree
# Evidence captures for arena v2 + special weapons (#23). Needs a real renderer (no --headless):
#   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 \
#     --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/arena_shots.gd -- <outdir>
# Clip mode (orbiting camera over a live 6-car brawl, specials on), e.g. 30 fps movie:
#   ... --write-movie /tmp/clip.avi --fixed-fps 30 -s tools/arena_shots.gd -- <outdir> clip
# Timeline runs on physics time, so slow software rendering does not shift the shots.

var _scene
var _game
var _cam: Camera3D
var _t := 0.0
var _out := "res://"
var _clip := false
var _queue: Array = []       ## [time, callable]
var _pending_shot := ""
var _pending_frames := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0].rstrip("/") + "/"
	_clip = "clip" in args
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"bots": 5, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0}
	root.add_child(_scene)
	_cam = Camera3D.new()
	_cam.fov = 60.0
	_cam.far = 900.0
	_scene.add_child(_cam)
	print("ARENA_SHOTS_START out=", _out, " clip=", _clip)


func _look(from: Vector3, at: Vector3, fov: float = 60.0) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(from, at, Vector3.UP)
	_cam.current = true


func _place(c, pos: Vector3, yaw: float) -> void:
	c.car.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	c.car.linear_velocity = Vector3.ZERO
	c.car.angular_velocity = Vector3.ZERO


func _setup() -> void:
	var p = _game.player
	p.read_player_input = false
	p.car.use_override = true
	if _clip:
		# Let the player car fight too: give it a bot brain for the clip.
		var brain := BotDriver.new()
		p.car.add_child(brain)
		_queue = [[36.0, "done"]]
		return
	_queue = [[1.2, "overview"], [1.6, "pad_power"], [2.0, "pad_homing"], [2.2, "duel_power"],
		[3.0, "fire"], [3.45, "shot_power"], [5.5, "duel_napalm"], [5.8, "fire"], [7.3, "shot_napalm"],
		[8.0, "duel_freeze"], [8.3, "fire"], [8.9, "shot_freeze"], [9.6, "done"]]


func _job(name: String) -> void:
	var p = _game.player
	var b = _game.bots[0]
	var sp = SpecialWeapons.of(p)
	match name:
		"overview":
			_look(Vector3(62.0, 58.0, 88.0), Vector3(0.0, 0.0, -6.0), 62.0)
			_shoot("tm_overview.png")
		"pad_power":
			_look(Vector3(7.5, 5.2, 9.5), Vector3(0.0, 3.4, 0.0), 58.0)
			_shoot("tm_pad_power.png")
		"pad_homing":
			_look(Vector3(39.0, 3.0, 6.0), Vector3(30.0, 1.6, 0.0), 58.0)
			_shoot("tm_pad_homing.png")
		"duel_power":
			_duel(p, b, 40.0)
			sp.give("power")
		"duel_napalm":
			_duel(p, b, 26.0)
			sp.give("napalm")
			sp.select("napalm")
		"duel_freeze":
			_duel(p, b, 22.0)
			sp.give("freeze")
			sp.select("freeze")
		"fire":
			print("ARENA_FIRE ", sp.current, " ok=", sp.fire())
		"shot_power":
			_shoot("tm_power_missile.png")
		"shot_napalm":
			_shoot("tm_napalm.png")
		"shot_freeze":
			_shoot("tm_freeze.png")
		"done":
			_done()


func _shoot(file: String) -> void:
	_pending_shot = file
	_pending_frames = 3
	Engine.time_scale = 0.0     # hold the moment until the frame is on screen


func _duel(p, b, dist: float) -> void:
	_scene.cam.current = true
	_place(p, Vector3(-dist * 0.5 - 10.0, 1.0, 68.0), -PI * 0.5)
	_place(b, Vector3(dist * 0.5 - 10.0, 1.0, 71.0), -PI * 0.5 + 0.5)
	b.car.get_node("Brain").enabled = false
	b.health = b.max_health
	b.shield = 0.0
	p.shield = 999.0
	for i in range(1, _game.bots.size()):
		var o = _game.bots[i]
		if o.car.global_position.distance_to(p.car.global_position) < 45.0:
			_place(o, o.car.global_position + Vector3(0.0, 0.0, -60.0), 0.0)


func _done() -> void:
	print("ARENA_SHOTS_DONE")
	quit(0)


func _physics_process(delta: float) -> bool:
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		if _game == null or _game.bots.is_empty():
			return false
		_setup()
		return false
	_t += delta
	if _clip:
		# Slow orbit, high enough to read the layout, low enough to see the fights.
		var a := _t * 0.22 + 0.6
		_look(Vector3(cos(a) * 78.0, 38.0, sin(a) * 78.0), Vector3(0.0, 2.0, 0.0), 58.0)
	while _queue.size() > 0 and _t >= float(_queue[0][0]):
		_job(String(_queue.pop_front()[1]))
	return false


func _process(_delta: float) -> bool:
	if _pending_shot != "":
		_pending_frames -= 1
		if _pending_frames > 0:
			return false
		var img: Image = root.get_texture().get_image()
		if img == null:
			print("ARENA_SHOTS_FAIL no image (drop --headless)")
		else:
			img.save_png(_out + _pending_shot)
			print("ARENA_SHOT ", _out + _pending_shot, " ", img.get_width(), "x", img.get_height())
		_pending_shot = ""
		Engine.time_scale = 1.0
	return false

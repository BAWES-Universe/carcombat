extends SceneTree
# Evidence captures for the visual-first UI (#32): main menu, car select, HUD mid-fight, results.
# Needs a real renderer (no --headless):
#   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 \
#     --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/ui_shots.gd -- <outdir>
# Timeline runs on physics time so slow software rendering does not shift the shots.

var _scene
var _game
var _front
var _t := 0.0
var _out := "res://"
var _queue: Array = []
var _pending := ""
var _wait := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0].rstrip("/") + "/"
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"title_screen": true, "bots": 5, "countdown": 1.0, "hitstop": false,
		"kill_target": 10, "round_time": 180.0, "player_autopilot": true}
	root.add_child(_scene)
	_queue = [[2.5, "shot:menu"], [2.6, "select"], [4.2, "shot:select"], [4.3, "go"],
		[13.0, "arm"], [15.4, "stage"], [16.0, "shot:hud_a"], [19.0, "arm"], [20.4, "stage"], [21.0, "shot:hud_b"],
		[23.4, "stage"], [24.0, "shot:hud_c"],
		[24.5, "end"], [27.0, "shot:results"], [27.5, "done"]]
	print("UI_SHOTS_START out=", _out)


func _physics_process(delta: float) -> bool:
	_t += delta
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		_front = _scene.get_node_or_null("TitleScreen")
	while _queue.size() > 0 and _t >= _queue[0][0] and _pending == "":
		var step: String = _queue.pop_front()[1]
		if step.begins_with("shot:"):
			if _game and _game.player:
				var tg = _game.player.target
				print("UI_TARGET ", tg.display_name if tg else "none", " lock_range=", _game.player.lock_range)
			_pending = step.trim_prefix("shot:")
			_wait = 3
		elif step == "select":
			_front = _scene.get_node_or_null("TitleScreen")
			if _front:
				_front.open_car_select()
				_front._select.select(1)
		elif step == "go":
			if _front and is_instance_valid(_front) and _front._select:
				_front._select.confirm()
		elif step == "arm":
			var p = _game.player
			var sp := SpecialWeapons.of(p)
			sp.give("homing")
			sp.give("napalm")
			sp.give("freeze")
			sp.select("homing")
			p.car.heat = 75.0
			_game.hud.on_pickup("homing", p, p.car.global_position)
			if _game.kill_log.size() < 3:
				var b = _game.bots
				_game.hud.on_kill(b[0], b[1], "homing")
				_game.hud.on_kill(b[2], p, "ROCKET")
				_game.hud.on_kill(b[3], b[4], "MG")
				p.kills = maxi(p.kills, 3)
				b[1].kills = maxi(b[1].kills, 4)
		elif step == "stage":
			# Put an enemy in the lock cone ~24 m ahead so the reticle, its name chip and health show.
			var p = _game.player
			var b = _game.bots[0]
			for cand in _game.bots:
				if cand.alive:
					b = cand
					break
			if not p.alive:
				p.respawn()
			var xf: Transform3D = p.car.global_transform
			var fwd := -xf.basis.z
			fwd.y = 0.0
			fwd = fwd.normalized()
			b.car.global_transform = Transform3D(xf.basis, xf.origin + fwd * 24.0 + Vector3.UP * 0.5)
			b.car.linear_velocity = p.car.linear_velocity
			b.health = b.max_health * 0.55
			print("UI_STAGE bot=", b.display_name, " alive=", b.alive, " d=", b.car.global_position.distance_to(p.car.global_position))
		elif step == "end":
			_game._end_round()
		elif step == "done":
			print("UI_SHOTS_DONE")
			return true
	return false


func _process(_delta: float) -> bool:
	if _pending != "":
		_wait -= 1
		if _wait <= 0:
			var img: Image = root.get_texture().get_image()
			if img == null:
				print("UI_SHOT_FAIL no image (drop --headless)")
			else:
				var path := _out + "ui_" + _pending + ".png"
				img.save_png(path)
				print("UI_SHOT ", path, " ", img.get_width(), "x", img.get_height())
			_pending = ""
	return false

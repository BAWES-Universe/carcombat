extends SceneTree
# Kill-cam check (#18): kill the player with a bot parked nearby, assert the camera leaves the wreck
# for a death shot, capture it, then assert it cuts back behind the respawned car.
# Usage: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
#          --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/kill_cam_shot.gd
# Exit code = failures. Writes kill_cam.png in the project root (gitignored).

var _scene = null
var _game = null
var _t := 0.0
var _killed := false
var _shot := false
var _fails := 0
var _bot = null


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"bots": 1, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0}
	root.add_child(_scene)


func _check(ok: bool, what: String) -> void:
	print(("  PASS " if ok else "  FAIL "), what)
	if not ok:
		_fails += 1


func _process(delta: float) -> bool:
	_t += delta
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		return false
	var cam = _game.cam
	var pl = _game.player
	if not _killed and _t > 1.5:
		_killed = true
		_t = 0.0
		_bot = _game.bots[0]
		_bot.brain_off() if _bot.has_method("brain_off") else null
		var pc: RigidBody3D = pl.car
		# Bot 16 m off the player's right-hand side, facing in; both stopped.
		_bot.car.global_transform = Transform3D(Basis.IDENTITY, pc.global_position + Vector3(16, 0.5, 4))
		_bot.car.linear_velocity = Vector3.ZERO
		_check(not cam.kc_active, "no kill-cam while alive")
		var before: Vector3 = cam.global_position
		pl.take_hit({"attacker": _bot, "amount": 9999.0, "point": pc.global_position, "normal": Vector3.UP,
			"dir": Vector3.LEFT, "impulse": Vector3.ZERO, "weapon": "MG"})
		_check(not pl.alive, "player died")
		_check(cam.kc_active, "kill-cam starts on player death")
		return false
	if _killed and not _shot and _t >= 0.9:
		_shot = true
		var wreck: Vector3 = pl.car.global_position
		_check(cam.kc_active, "kill-cam still running 0.9 s after death")
		print("KC_CAM dist_to_blast=", "%.1f" % cam.global_position.distance_to(wreck))
		img_save("res://kill_cam.png")
	if _killed and _shot and pl.alive and _t >= 2.4:
		_check(not cam.kc_active, "kill-cam ends on respawn")
		var behind: float = cam.global_position.distance_to(pl.car.global_position)
		_check(behind < 12.0, "camera is back on the respawned car (%.1f m)" % behind)
		print("KILLCAM_DONE fails=", _fails)
		quit(_fails)
		return true
	if _t > 8.0:
		print("KILLCAM_DONE fails=", _fails + 1, " (timeout)")
		quit(1)
		return true
	return false


func img_save(path: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("KC_NOIMAGE renderer is dummy; drop --headless")
		return
	img.save_png(path)
	print("KC_SHOT ", path)

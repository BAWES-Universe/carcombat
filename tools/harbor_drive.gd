extends SceneTree
## Continuous Pearl Run. Spawn under the souq, steer normally through the
## district, drive off the kicker, then brake to look up at the show.
## xvfb-run -a godot --path . --rendering-method gl_compatibility --rendering-driver opengl3 \
##   --fixed-fps 24 --write-movie /tmp/pearl.avi -s tools/harbor_drive.gd
var _scene
var _car
var _elapsed := 0.0
var _frame := 0


func _initialize() -> void:
	_scene = load("res://main.tscn").instantiate()
	_scene.game_options = {"map": "corniche", "bots": 0, "seed": 965, "countdown": 0,
		"autostart": true, "career": false, "variant": "hero", "weather": "clear"}
	root.add_child(_scene)


func _physics_process(dt: float) -> bool:
	if not _car:
		_car = _scene.get_node_or_null("Car")
		if not _car:
			return false
		_car.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(-12, 0.98, -80))
		_car.use_override = true
		_scene.cam.snap_to_target()
		return false
	_elapsed += dt
	_frame += 1
	var pos: Vector3 = _car.global_position
	var speed: float = _car.forward_speed
	var z := pos.z + clampf(0.45 * speed, 8.0, 16.0)
	var x := -12.0 - 34.0 * smoothstep(-51.0, 7.0, z)
	var aim: Vector3 = _car.to_local(Vector3(x, pos.y, z))
	var steer := clampf(atan2(-aim.x, -aim.z) * 2.2, -1.0, 1.0)
	var throttle := 0.85 if pos.z < -23 else 1.0
	if pos.z > -4 and pos.z < 34:
		throttle = clampf((28.5 - speed) * 0.4, -1, 1)
	if pos.z > 54:
		throttle = -1.0 if speed > 1 else 0.0
		steer = 0.0
	if _elapsed > 6.0 and _elapsed <= 7.2:
		var turn := smoothstep(6.0, 7.2, _elapsed) - smoothstep(6.0, 7.2, _elapsed - dt)
		_scene.cam.mouse_look(Vector2(-178, -109) * turn)
	_car.override_in = {"throttle": throttle, "steer": steer, "nitro": false, "handbrake": false}
	if _frame % 15 == 0:
		print("Drive %.2f  (%.1f,%.1f,%.1f)  speed %.1f m/s  steer %.2f" % [
			_elapsed, pos.x, pos.y, pos.z, speed, steer])
	# Movie Maker mixes on the frame clock. Stop live loops before the
	# final frames so the mixer releases their playback references on exit.
	if _elapsed > 8.62 and _elapsed - dt <= 8.62:
		for kind in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
			for voice in _scene.find_children("*", kind, true, false):
				voice.stop()
		_scene.process_mode = Node.PROCESS_MODE_DISABLED
	if _elapsed > 8.75:
		var success: bool = _scene.game.player.get_meta("pearl_run", false)
		print("PEARL_DELIVERY ", success)
		quit(0 if success else 1)
	return false

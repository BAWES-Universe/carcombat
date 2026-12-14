extends SceneTree

## Match footage and physics measurements. Run from either build with
## --fixed-fps 24 --resolution 960x540 --write-movie /tmp/crossing.avi
## -s tools/tide_crossing.gd -- --quality=performance
## Three independent crossings of the same 12 m fire patch on Safat's runway.
## Or run --headless --fixed-fps 60 -s tools/tide_crossing.gd -- --jump-sweep
## for 27 physical jumps. Shift takeoff by 50 ms per pass at three speeds.
const CENTRE := Vector3(0, 0, 37)


func _initialize() -> void:
	_play.call_deferred()


func _play() -> void:
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = {"map": "safat", "countdown": 0.0, "autostart": true,
		"bots": 1, "seed": 965, "career": false, "hitstop": false}
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	await physics_frame
	var game: GameMode = scene.get_node("Game")
	var viewer: Combatant = game.player
	var car: CarController = viewer.car
	var source: Combatant = game.bots[0]
	source.car.get_node("Brain").enabled = false
	source.car.freeze = true
	source.car.global_position = Vector3(-108, 1, 132)
	source.car.set_physics_process(false)
	scene.get_node("AudioDirector")._dice.seed = 965
	game.flow.time_in_state = 15.0
	car.use_override = true
	viewer.read_player_input = false
	var sweep := "--jump-sweep" in OS.get_cmdline_user_args()
	var runs := 27 if sweep else 3
	var cleared := 0
	for run in runs:
		var speed := 41 if run == 0 else 140
		var jump := run == 2
		var offset := 17.0 if run == 0 else 43.0
		var length := 168 if run == 0 else 126
		var jump_at := 26.0
		if sweep:
			speed = [116, 140, 160][floori(run / 9.0)]
			jump = true
			offset = 64.0
			length = 160
			jump_at = speed / 3.6 * (0.45 + 0.05 * (run % 9))
		viewer.shield = 0
		viewer.health = viewer.max_health
		car.global_transform = Transform3D(Basis.IDENTITY, CENTRE + Vector3(0, 0.7, offset))
		car.linear_velocity = Vector3.FORWARD * speed / 3.6
		car.angular_velocity = Vector3.ZERO
		car.override_in = {"throttle": 0.02, "jump": false}
		game.cam.snap_to_target()
		var pool := SpecialOrdnance.spawn(SpecialOrdnance.FIRE_POOL, source, CENTRE, Vector3.ZERO)
		scene.add_child(pool)
		var entry := 0.0
		var low := 100.0
		for tick in length:
			var dz := car.global_position.z - CENTRE.z
			car.override_in.throttle = clampf((0.025 if speed == 41 else 0.18) + (speed + car.linear_velocity.z * 3.6) * 0.11, 0.011, 1.0)
			if jump and dz < jump_at:
				car.override_in.jump = true
			if absf(dz) < 6:
				if entry == 0.0:
					entry = -car.linear_velocity.z * 3.6
				low = minf(low, car.global_position.y)
			await physics_frame
		if entry > 0.0 and viewer.health == viewer.max_health:
			cleared += 1
		print("TIDE_CROSS run=%d jump=%s entry=%.2f low=%.2f dmg=%.2f end_z=%.2f lead=%.2f" % [
			run, jump, entry, low, viewer.max_health - viewer.health, car.global_position.z,
			jump_at / (speed / 3.6) if jump else 0.0])
		pool.queue_free()
	if sweep:
		print("TIDE_JUMP clears=%d attempts=%d" % [cleared, runs])
	scene.queue_free()
	await process_frame
	await process_frame
	quit()

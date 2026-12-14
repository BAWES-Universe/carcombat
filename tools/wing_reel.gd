extends SceneTree
## Reproduce the held-jump pass at Safat. Run either build with this script
## and --write-movie /tmp/wing.avi --fixed-fps 30 --resolution 1280x720.
func _initialize() -> void:
	if "--field" in OS.get_cmdline_user_args():
		if not preload("res://tools/steam_scene.gd").install():
			quit(1)
			return
		process_frame.connect(preload("res://tools/steam_scene.gd").mute_score)
	_run.call_deferred()


func _run() -> void:
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = {"map": "safat", "countdown": 0.0, "bots": 0,
		"autostart": true, "seed": 965, "career": false}
	root.add_child(scene)
	current_scene = scene
	await physics_frame
	await physics_frame
	var game = scene.get_node("Game")
	var car: CarController = scene.get_node("Car")
	var slot: Dictionary = game.pickups.slot_by_id("power_4")
	car.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(108, 1.35, -12))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.use_override = true
	car.heat = 100.0
	car.override_in = {"throttle": 1.0, "nitro": true}
	game.cam.snap_to_target()
	for tick in 192:
		var p := car.global_position
		if p.z >= 47:
			car.override_in.jump = true
		if p.z >= 73:
			car.override_in.nitro = false
		if tick % 6 == 0 or absf(p.z - 67) < 6:
			print("WING tick=%d speed=%.1f z=%.2f height=%.2f ammo=%d ready=%s" % [
				tick, car.speed_kmh, p.z, p.y - slot.position.y, SpecialWeapons.of(game.player).count("power"), slot.ready])
		await physics_frame
	scene.queue_free()
	await process_frame
	quit()

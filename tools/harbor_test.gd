extends SceneTree
## Godot 4.6 --headless --fixed-fps 60 -s tools/harbor_test.gd
const RUN := preload("res://scripts/world/corniche_run.gd")
var _failed := false


func _initialize() -> void:
	_play.call_deferred()


func _check(ok: bool, desc: String) -> void:
	if not ok:
		_failed = true
		push_error("Harbor failed: " + desc)
	else:
		print("OK ", desc)


func _logic() -> void:
	var r := RUN.Rider.new()
	r.step(Vector3(12, 6, -74), 0.1)
	_check(r.timer == 0, "a rooftop pickup cannot activate Pearl Passage")
	r.step(Vector3(-12, 1, -74), 0.1)
	r.step(Vector3(-12, 1, -74), 15.1)
	_check(r.timer == 0, "the clock expires without refreshing inside the passage")
	r.step(Vector3(-12, 1, -66), 0.1)
	r.step(Vector3(12, 1, -74), 0.1)
	_check(r.timer == 15, "either entrance rearms the run")
	r.step(Vector3(46, 1, 53), 0.1)
	r.step(Vector3(46, 1, 55), 0.1)
	r.step(Vector3(46, 4, 53), 0.1)
	_check(not r.finished, "flat and reverse crossings are ignored")
	r.step(Vector3(46, 4, 57), 0.1)
	_check(r.finished, "the airborne crossing is swept across the frame")


func _play() -> void:
	_logic()
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = {"map": "corniche", "bots": 0, "seed": 965, "countdown": 0.0,
		"autostart": true, "career": false, "weather": "clear"}
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var game = scene.game
	var run = scene.get_node("Corniche/PearlRun")
	var car = scene.car
	_check(run.find_children("*", "CollisionObject3D", true, false).is_empty() and
		scene.get_node("Corniche/KuwaitTowers").find_children("*", "CollisionObject3D", true, false).is_empty(),
		"no new collision or trigger bodies")
	car.use_override = true
	car.rotation = Vector3(0, PI, 0)
	car.global_position = Vector3(-12, 1, -74)
	for i in 3:
		await physics_frame
	_check(run._ring.visible, "live player under the souq opens the airborne gates")
	# Isolate the approach without steering corrections. Let the actual
	# vehicle drive the kicker so the finish plane can't drift out of reach.
	car.global_position = Vector3(-46, 1, -35)
	car.rotation = Vector3(0, PI, 0)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.override_in.throttle = 1.0
	for i in 300:
		await physics_frame
		if car.global_position.z > 54.0:
			break
	await physics_frame  # SceneTree.physics_frame precedes the course tick.
	print("Kicker crossing ", car.global_position, " velocity ", car.linear_velocity)
	_check(car.airborne and game.player.get_meta("pearl_run", false), "unmodified car clears a seafront ring")
	_check(not run._ring.visible, "gates retire on completion")
	game.start_round()
	for i in 3:
		await physics_frame
	_check(not game.player.get_meta("pearl_run", false), "a new round clears the keepsake flag")
	unload_current_scene()
	await process_frame
	await _split()
	print("HARBOR TEST ", "FAILED" if _failed else "PASSED")
	quit(1 if _failed else 0)


func _split() -> void:
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = {"mode": "clash", "map": "corniche", "bots": 0, "seed": 965,
		"countdown": 0.0, "autostart": true, "career": false, "weather": "clear"}
	root.add_child(scene)
	current_scene = scene
	await process_frame
	var run = scene.get_node("Corniche/PearlRun")
	var seats = scene.game.seats
	for seat in seats:
		seat.car.freeze = true
	seats[0].car.global_position = Vector3(0, 1, 0)
	seats[1].car.global_position = Vector3(-12, 1, -74)
	for i in 3:
		await physics_frame
	_check(run._riders.size() == 2 and run._riders[0].timer == 0 and run._riders[1].timer > 0,
		"Couch Clash seats have independent passage timers")
	var motion := UserSettings.reduced_motion
	UserSettings.reduced_motion = true
	for z in [53.0, 54.5]:
		seats[1].car.global_position = Vector3(46, 3, z)
		for i in 3:
			await physics_frame
	_check(seats[1].get_meta("pearl_run", false) and not seats[0].get_meta("pearl_run", false),
		"only the correct seat gets the crossing")
	_check(run._show < 0 and not run._stars.visible, "reduced motion still delivers without fireworks")
	UserSettings.reduced_motion = motion
	# Exercise the actual shared result with a scratch profile.
	var pass_book := preload("res://scripts/game/driver_pass.gd")
	pass_book.save_path = "user://harbor-test-%d.cfg" % OS.get_process_id()
	pass_book._record = ConfigFile.new()
	scene.game.options.career = true
	seats[1].kills = 2
	scene.game._end_round()
	var receipt: Dictionary = scene.get_node("Intermission").finish()
	_check(receipt.get("pearl_run", false) and pass_book.value("pearl_run") == 1, "P2 can earn the profile keepsake")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(pass_book.save_path))
	unload_current_scene()
	await process_frame

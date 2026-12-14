extends SceneTree
## Compare the same staged pickup sequence on both builds. Run at 24 fps with
## --write-movie /tmp/rack.avi -s tools/rack_reel.gd -- /tmp/rack [split]
## Inject damage receipts to reach the unlock at the same frame on each build.
const PAD := 9


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() else "user://rack"
	var split := "split" in args
	var scene := load("res://main.tscn").instantiate() as Node
	var options := {"map": "safat", "mode": "clash" if split else "deathmatch",
		"bots": 0 if split else 1, "seed": 965, "variant": "hero",
		"countdown": 0.0, "autostart": true, "hitstop": false, "career": false}
	if split:
		options.rivals = ["hero", "police"]
	scene.set("game_options", options)
	root.add_child(scene)
	current_scene = scene
	await process_frame
	await process_frame
	var game = scene.get("game")
	var driver: Combatant = game.player
	var rival: Combatant = game.seats[1] if split else game.bots[0]
	if not split:
		rival.car.get_node("Brain").enabled = false
		rival.car.use_override = true
	else:
		var pair: Array[int] = [-1, PAD]
		for seat in game.seats:
			seat.car.input_source._pair = pair
		UserSettings.prompt_style = "playstation"
	game.flow.tick(20.0)
	driver.car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 1, 99))
	rival.car.global_transform = Transform3D(Basis(Vector3.UP, 2.1), Vector3(0.8, 1, 84))
	for person in [driver, rival]:
		person.car.heat = 62
		person.shield = 0
		person.car.linear_velocity = Vector3.ZERO
		person.car.angular_velocity = Vector3.ZERO
	if split:
		for cam in game.cameras:
			cam.snap_to_target()
	else:
		game.cam.snap_to_target()
	for frame in 68:
		if frame == 3:
			SpecialWeapons.of(driver).give("napalm")
			driver.hit_dealt.emit({"amount": 27.0})
			if split:
				SpecialWeapons.of(rival).give("mines")
				SpecialWeapons.of(rival).give("freeze")
		if frame == 19:
			SpecialWeapons.of(driver).give("homing")
		if frame == 29:
			driver.hit_dealt.emit({"amount": 38.0})
			if split:
				rival.hit_dealt.emit({"amount": 65.0})
		if frame == 52:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_WHEEL_UP
			event.pressed = true
			Input.parse_input_event(event)
			Input.flush_buffered_events()
		await RenderingServer.frame_post_draw
		if frame in [14, 43, 59]:
			root.get_texture().get_image().save_png(path + "-%d.png" % frame)
	quit()

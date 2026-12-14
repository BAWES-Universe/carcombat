extends SceneTree
## Record the complete 7-minute clock without needing a server or GPU capture card.
## Run from a clean profile. One image per second by default, every physics tick.
## godot --disable-render-loop --fixed-fps 60 -s tools/couch_capture.gd -- --out=/tmp/crown --quality=performance
## ffmpeg -framerate 8 -i /tmp/crown/%05d.jpg -pix_fmt yuv420p crown-8x.mp4
## These are synthetic inputs, not hardware validation. Do not change the
## match clock, damage, bot code, positions, camera or end conditions.
var folder := ""
var step := 60
var arena := "wafra"
var mode := "royale"
var scene
var game
var previous := {}
var presses := [0, 0]
var distance := [0.0, 0.0]
var watched := [0, 0]
var stuck := [0, 0]
var rewind := [0, 0]
var samples := 0


func _initialize() -> void:
	_run.call_deferred()


func _button(id: int, key: JoyButton, down: bool) -> void:
	var bind := Vector2i(id, key)
	if previous.get(bind, false) == down:
		return
	previous[bind] = down
	var event := InputEventJoypadButton.new()
	event.button_index = key
	event.pressed = down
	event.device = id
	Input.parse_input_event(event)
	presses[id] += 1


func _axis(id: int, key: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.axis = key
	event.axis_value = value
	event.device = id
	Input.parse_input_event(event)
	presses[id] += 1


# Ten samples per second to steer the two local seats. Turn toward the
# nearest rival, take a run at the centre when isolated, reverse off cover.
func _drive(i: int, tick: int) -> void:
	var person: Combatant = game.seats[i]
	var car: CarController = person.car
	if not person.alive:
		_button(i, JOY_BUTTON_LEFT_SHOULDER, false)
		_button(i, JOY_BUTTON_RIGHT_SHOULDER, false)
		_button(i, JOY_BUTTON_DPAD_RIGHT, tick % 540 == 30 + i * 180)
		_button(i, JOY_BUTTON_RIGHT_STICK, tick % 720 == 120 + i * 360)
		return
	var pos := car.global_position
	var best := INF
	var goal := Vector3.ZERO
	for rival: Combatant in game.combatants:
		if person == rival or not rival.alive or Combatant.allied(person, rival):
			continue
		var d := pos.distance_to(rival.car.global_position)
		if d < best:
			best = d
			goal = rival.car.global_position + rival.car.linear_velocity * minf(0.43, d / 112.0)
	if best > 120 and pos.length() > 290:
		goal = Vector3.ZERO
	var local := car.to_local(goal)
	var angle := atan2(local.x, -local.z)
	var turn := clampf(angle * 1.48, -1, 1)
	stuck[i] = stuck[i] + 1 if tick > 450 and car.linear_velocity.length() < 3.0 else 0
	if stuck[i] >= 12 and tick >= rewind[i]:
		rewind[i] = tick + 84
		stuck[i] = 0
	var backing: bool = tick < rewind[i]
	_axis(i, JOY_AXIS_LEFT_X, -turn * 0.65 if backing else turn)
	_axis(i, JOY_AXIS_TRIGGER_RIGHT, 0.0 if backing else (0.63 if absf(angle) > 0.9 else 1.0))
	_axis(i, JOY_AXIS_TRIGGER_LEFT, float(backing))
	_button(i, JOY_BUTTON_LEFT_SHOULDER, best < 125 and absf(angle) < 0.72)
	_button(i, JOY_BUTTON_RIGHT_SHOULDER, best < 125 and absf(angle) < 0.5 and tick % 60 == 0)
	_button(i, JOY_BUTTON_B, absf(angle) < 0.29 and best > 48.0)
	_button(i, JOY_BUTTON_A, tick % 2340 == 330 + i * 108 or tick == rewind[i] + 30)
	distance[i] += car.linear_velocity.length() * 0.1


func _snapshot(tick: int) -> bool:
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false)
		var file := folder.path_join("%05d.jpg" % samples)
		if root.get_texture().get_image().save_jpg(file, 0.93) != OK:
			return false
	for i in 2:
		if game.cameras[i].watching:
			watched[i] += 1
	print("FRAME ", samples, " tick=", tick, " remaining=", snappedf(game.time_left, 0.01),
		" alive=", game.storm.survivors().size(), " targets=", game.cameras[0].target.name, "/", game.cameras[1].target.name)
	samples += 1
	return true


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--map": arena = value
			"--mode": mode = value
			"--out": folder = value
			"--step": step = clampi(int(value), 1, 120)
	if arena not in ["wafra", "jal"] or mode not in ["royale", "duos"] or folder.is_empty() or DirAccess.make_dir_recursive_absolute(folder) != OK:
		push_error("Expected --out=/absolute/directory [--map=jal] [--mode=duos] [--step=60]")
		quit(2)
		return
	scene = load("res://main.tscn").instantiate()
	scene.game_options = {"mode": mode, "map": arena, "seats": "coop" if mode == "duos" else "duel",
		"garage_ids": ["hero", "police"], "devices": [0, 1], "autostart": true, "bots": 30,
		"seed": 965, "career": false}
	root.add_child(scene)
	current_scene = scene
	game = scene.game
	if game.combatants.size() != 32 or game.bots.size() != 30 or game.cameras.size() != 2 or MatchAuthority.current().is_networked():
		quit(1)
		return
	var pads := UITheme.PADS
	pads._families[0] = pads.native_family("DualSense", "", {"vendor_id": 0x054c})
	pads._families[1] = pads.native_family("Xbox 360", "", {"vendor_id": 0x045e})
	for i in 2:
		var controls: SeatInput = game.seats[i].car.input_source
		controls._pair = SeatInput.assign([0, 1], [0, 1])
		controls._using_keyboard = false
		game.cameras[i].get_viewport().render_target_update_mode = SubViewport.UPDATE_ALWAYS
		print("SYNTHETIC ", i, " ", controls.device(), " ", pads.label("START", i))
	print("OFFLINE ", arena, " ", mode, " seats=2 bots=30 seconds=", game.round_time)
	var ended := 0
	for tick in 28000:
		await physics_frame
		if tick % 6 == 0 and game.state != GameMode.ENDED:
			_drive(0, tick)
			_drive(1, tick)
			Input.flush_buffered_events()
		if game.state == GameMode.ENDED:
			ended += 1
		if tick % step == 0 and tick > 0 and not _snapshot(tick):
			quit(1)
			return
		if ended >= 180:
			break
	print("RESULT ticks=", Engine.get_physics_frames(), " ended=", ended > 0, " frames=", samples,
		" events=", presses, " metres=", distance, " watched=", watched,
		" ranks=", [game.score_for(game.seats[0]), game.score_for(game.seats[1])], " kills=", game.kill_log.size())
	scene.queue_free()
	await process_frame
	quit(int(ended == 0 or minf(distance[0], distance[1]) < 100.0))

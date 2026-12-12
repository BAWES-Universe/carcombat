extends SceneTree
## Publish carcombat to a local SpacetimeDB and run without --fixed-fps:
## godot --headless --path . -s tools/online_controls_test.gd [-- --port=3000]
## Two ephemeral clients. A host observes server rows from a guest running
## the game. Only the path between pads is staged. Fire, selection and camera
## input go through the normal event path, with no bot or override input.

var host := NetSession.new()
var game: OnlineMode
var received: Array[String] = []
var ids: Array[int] = []
var failures := 0


func _initialize() -> void:
	var port := 3000
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.substr(7))
	host.host = "http://127.0.0.1:%d" % port
	host.arena_id = "furnace"
	host.player_name = "OBSERVER"
	host.one_time_token = true
	_run.call_deferred()


func _check(ok: bool, message: String) -> bool:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1
	return ok


func _until(condition: Callable, message: String, seconds := 10) -> bool:
	var deadline := Time.get_ticks_msec() + seconds * 1000
	while not condition.call() and Time.get_ticks_msec() < deadline:
		await process_frame
	return _check(condition.call(), message)


func _tap(event: InputEvent) -> void:
	for value in [true, false]:
		event.pressed = value
		Input.parse_input_event(event.duplicate())
		Input.flush_buffered_events()


func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	_tap(event)


func _mouse(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	_tap(event)


func _pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 8
	event.button_index = button
	_tap(event)


## Move within the speed limit on the open pitch. Pickups must still come
## back through the server's position checks and the guest's subscription.
func _collect(goal: Vector3, collected: Callable, message: String, seconds := 10) -> bool:
	var car := game.player_car
	var deadline := Time.get_ticks_msec() + seconds * 1000
	# Stay on the pad until the row returns. A correction or recoil can
	# move us off it even after the client has made its first claim.
	while not collected.call() and Time.get_ticks_msec() < deadline:
		var distance := goal - car.global_position
		distance.y = 0
		# Script the pose, avoiding dependence on which way the randomly
		# assigned car is facing or the lateral grip of the chosen chassis.
		car.global_position += distance.limit_length(18.0 / Engine.physics_ticks_per_second)
		car.linear_velocity = Vector3.ZERO
		await physics_frame
	car.linear_velocity = Vector3.ZERO
	if not collected.call():
		print("collection timeout at ", car.global_position, " goal ", goal, " snaps=", game.snaps)
	return _check(collected.call(), message)


func _run() -> void:
	root.add_child(host)
	if not await _until(func(): return host.match_state == CarcombatTypes.MatchState.Lobby, "room opened"):
		quit(1)
		return
	MatchMenu.launch(self, {
		"map": host.arena_id,
		"online": {"host": host.host, "create": false, "one_time_token": true,
			"name": "DRIVER", "code": NetSession.room_code(host.match_id)}
	})
	await scene_changed
	game = current_scene.game
	if not await _until(func(): return game.session.mp_id > 0 and game.remotes.has(host.mp_id), "guest joined"):
		quit(1)
		return
	host.fire_row.connect(func(row):
		if row.shooter_mp == game.session.mp_id:
			received.append(row.weapon)
			ids.append(row.shot_id))
	# Test the shipped bindings without overwriting a local settings file.
	UserSettings.key_overrides.clear()
	UserSettings.pad_overrides.clear()
	UserSettings.apply_controls()
	host.set_ready(true)
	game.lobby.set_ready(true)
	if await _until(func(): return game.state == GameMode.PLAYING, "live match"):
		await _exercise()
	await game.session.leave(true)
	await host.leave(true)
	print("ONLINE_CONTROLS_DONE received=", received, " failures=", failures)
	quit(failures)


## Press and release both controls before the next physics tick. The game
## must emit two projectiles with distinct IDs and the host must receive
## both rows. MG rounds inside one 0.95 s burst otherwise share a server ID.
func _pair(pad: bool, expected: String) -> void:
	var seq: int = game.player.shot_seq
	var n := received.size()
	if pad:
		_pad(JOY_BUTTON_LEFT_SHOULDER)
		_pad(JOY_BUTTON_RIGHT_SHOULDER)
	else:
		_mouse(MOUSE_BUTTON_LEFT)
		_mouse(MOUSE_BUTTON_RIGHT)
	await physics_frame
	await physics_frame
	_check(game.player.shot_seq == seq + 2, "simultaneous trigger taps fired twice")
	if not await _until(func(): return received.size() >= n + 2, "host received both shots"):
		return
	_check(received.slice(n) == ["mg", expected] and ids.slice(n) == [seq + 1, seq + 2],
		"server confirmed distinct MG and %s shots" % expected)


func _exercise() -> void:
	var driver := game.player_car.active_input() as LocalCarInput
	var before: bool = game.cam.target_cam
	_key(KEY_E)
	await _until(func(): return game.cam.target_cam != before, "E toggled target cam")
	_pad(JOY_BUTTON_RIGHT_STICK)
	await _until(func(): return game.cam.target_cam == before, "stick click restored chase cam")
	_mouse(MOUSE_BUTTON_LEFT)
	_mouse(MOUSE_BUTTON_RIGHT)
	if not await _collect(Vector3(0, 0, 18), func(): return not game.player.ceasefire \
		and game.player_car.heat >= 20, "server credited Heat", 20):
		return
	_check(received.is_empty(), "camera and deployment generated no shots")
	_check(driver.loadout.selected == "rocket", "rocket ready on the second trigger")
	await _pair(false, "rocket")
	var next_burst := Time.get_ticks_msec() + 1100
	var rack := SpecialWeapons.of(game.player)
	if not await _collect(Vector3.ZERO, func(): return rack.count("power") == 1, "server issued power missile"):
		return
	_check(driver.loadout.selected == "rocket", "incoming inventory preserved selection")
	_key(KEY_2)
	_check(driver.loadout.selected == "power", "number key selected power")
	_mouse(MOUSE_BUTTON_WHEEL_UP)
	_check(driver.loadout.selected == "rocket", "wheel returned to rocket")
	_pad(JOY_BUTTON_DPAD_RIGHT)
	_check(driver.loadout.selected == "power", "D-pad selected power")
	while Time.get_ticks_msec() < next_burst:
		await process_frame
	await _pair(true, "power")
	await _until(func(): return driver.loadout.selected == "rocket" and rack.count("power") == 0 \
		and host.player(game.session.mp_id).ammo_power == 0, "host and guest confirmed depletion")

	# A host wreck drops two salvage, enough for one speed tier. The same
	# number key that selected power must still leave those funds intact.
	host.report_self_destruct()
	if not await _until(func(): return not game.session.salvage_drops().is_empty(), "host wreck dropped salvage"):
		return
	var drop = game.session.salvage_drops()[0]
	if not await _collect(Vector3(drop.x, drop.y, drop.z),
			func(): return game.upgrades_ui.can_buy("speed"), "guest earned a tier"):
		return
	_key(KEY_2)
	await physics_frame
	await physics_frame
	_check(game.upgrades_ui.bought == 0 and driver.loadout.selected == "rocket", "number row cannot spend salvage")
	_key(KEY_G)
	await _until(func():
		var tier = host.client.db.car_upgrade.first_by_mp_id(game.session.mp_id)
		return tier and tier.speed == 1 and game.upgrades_ui.level("speed") == 1,
		"upgrade key spent salvage on speed for both clients")

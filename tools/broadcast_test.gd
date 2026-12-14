extends SceneTree
## godot --headless --fixed-fps 60 -s tools/broadcast_test.gd
## Use actual camera projection and split seats. No pixel reads required.
const CHASE := preload("res://scripts/camera/chase_camera.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failures += int(not ok)


func _frames(count: int) -> void:
	for tick in count:
		await process_frame


func _pad(id: int, button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = id
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _arrow(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()


# Axis-aligned chassis envelope in metres. The projection includes the roof
# and rear bumper, the parts most likely to obscure the road or clip.
func _coverage(cam: CHASE) -> float:
	var top := INF
	var bottom := -INF
	for x in [-1, 1]:
		for z in [-2.225, 2.225]:
			for y in [-0.65, 1.2]:
				var point := Vector3(x, y, z)
				if cam.is_position_behind(point):
					return INF
				var pixel := cam.unproject_position(point)
				top = minf(pixel.y, top)
				bottom = maxf(pixel.y, bottom)
	return (bottom - top) / cam.get_viewport().get_visible_rect().size.y


func _framing() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 360)
	root.add_child(vp)
	var car := Node3D.new()
	vp.add_child(car)
	var cam := CHASE.new()
	cam.target = car
	cam.seat_controls = SeatInput.new(0, true)
	cam.fov_base = 52.0
	cam.fov_max = 63.0
	cam.distance = 9.0
	vp.add_child(cam)
	cam.current = true
	cam.snap_to_target()
	await _frames(2)
	var driving := _coverage(cam)
	cam.start_kill_cam(Vector3.ZERO)
	await _frames(50)
	_check(_coverage(cam) < 0.26, "wide, stable death orbit")
	cam.watch_car(car)
	var open := _coverage(cam)
	_check(open < 0.24 and open > 0.13 and driving > open, "room to read the chase on the first frame")
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 8, 1)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0, 0, 3.4)
	vp.add_child(wall)
	await _frames(4)
	var cover := _coverage(cam)
	var high := cam.global_position
	await _frames(64)
	_check(cover < 0.3 and high.y > 12.0 and high.is_equal_approx(cam.global_position),
		"watch over 4 m cover without clipping into the subject or bobbing")
	cam.return_to_driver(car)
	await _frames(4)
	_check(cam.global_position.y > 7.0 and cam.is_position_in_frustum(Vector3.ZERO),
		"a barrier against the rear bumper cannot hide the driving seat")
	cam.watch_car(car)
	wall.queue_free()
	await _frames(60)
	_check(is_equal_approx(open, _coverage(cam)), "ease back to normal follow after clearing cover")
	print("BROADCAST_FRAME height_pct drive=%.2f watch=%.2f cover=%.2f" % [driving * 100, open * 100, cover * 100])
	vp.queue_free()
	await process_frame


func _split(mode: String) -> void:
	var crown := mode == "royale"
	var scene = load("res://main.tscn").instantiate()
	scene.game_options = {"mode": mode, "seats": "duel", "countdown": 0.0, "map": "safat" if crown else "junkyard",
		"seed": 965, "bots": 4 if crown else 2, "autostart": true, "career": false, "hitstop": false}
	root.add_child(scene)
	var game = scene.game
	if not game.get("cameras") or game.cameras.size() != 2:
		_check(false, mode + " launched in split")
		scene.queue_free()
		await process_frame
		return
	var a: Combatant = game.seats[0]
	var b: Combatant = game.seats[1]
	for c in game.seats:
		c.car.input_source._pair = SeatInput.allocate([7, 11], [7, 11])
	for bot in game.bots:
		bot.car.get_node("Brain").enabled = false
	game.flow.tick(22.0)
	await _frames(4)
	var killer: Combatant = game.bots[0]
	var cam: CHASE = game.cameras[1]
	b.take_hit({"attacker": killer, "weapon": "MG", "amount": 300.0})
	await _frames(4)
	_check(not b.alive and cam.kc_active and not game.cam.kc_active, mode + " death is seat-local")
	_pad(7, JOY_BUTTON_DPAD_LEFT)
	_arrow(KEY_RIGHT)
	_pad(12, JOY_BUTTON_DPAD_RIGHT)
	_check(cam.kc_active and not cam.watching, mode + " ignores the keyboard, P1 and an unpaired pad for P2")
	if crown:
		await _frames(84)
		_check(game.storm.watching_guest == a and cam.target == a.car, "guest auto-cut to survivor")
	_pad(11, JOY_BUTTON_DPAD_LEFT)
	await _frames(2)
	var last: Combatant = game.bots.back()
	_check(cam.watching and cam.target == last.car and game.cam.target == a.car, mode + " P2 wraps back to the last bot")
	_check((last._tag.layers & cam.cull_mask) == 0 and (last._tag.layers & game.cam.cull_mask) != 0,
		mode + " hide the subject label on the observer's screen only")
	_pad(11, JOY_BUTTON_RIGHT_STICK)
	await _frames(4)
	_check(cam.wide_view and not game.cam.wide_view and not cam.target_cam, mode + " high view isolated from rival cam")
	if crown:
		last.take_hit({"attacker": killer, "weapon": "MG", "amount": 300.0})
		await _frames(3)
		_check(cam.target == a.car and cam.wide_view, "new subject after a KO keeps the chosen lens")
		a.take_hit({"attacker": killer, "weapon": "MG", "amount": 300.0})
		_arrow(KEY_RIGHT)
		await _frames(3)
		_check(game.cam.target == killer.car and cam.target == killer.car, "two independent observers")
		_check(killer._tag.layers == 0, "both viewers can follow a bot without a duplicate floating plate")
		_arrow(KEY_RIGHT)
		_check(game.cam.target == game.bots[1].car and cam.target == killer.car, "arrow cycles only P1")
		_check((killer._tag.layers & cam.cull_mask) == 0 and (killer._tag.layers & game.cam.cull_mask) != 0,
			"leaving a shared subject restores only one seat's plate")
		game.start_round()
		await _frames(3)
	else:
		await _frames(126)
	_check(b.alive and cam.target == b.car and not cam.watching and not cam.wide_view,
		mode + " restart or respawn restores the driving rig")
	_check(last._tag.layers == 1 and killer._tag.layers == 1, mode + " respawn restores world plates")
	scene.queue_free()
	await _frames(3)


func _run() -> void:
	await _framing()
	await _split("clash")
	await _split("royale")
	print("BROADCAST_DONE failures=", failures)
	quit(int(failures > 0))

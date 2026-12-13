extends SceneTree

## godot --headless --fixed-fps 60 -s tools/clash_test.gd
## Drive the real local input, physics and scene replacement paths.
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("CLASH: " + what)


func _key(code: Key, down := true) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _p1_fire(down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _p2(button: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 8
	event.button_index = button
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _throttle(value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 8
	event.axis = JOY_AXIS_TRIGGER_RIGHT
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _check_sights(field: PickupField, p1: Combatant, p2: Combatant, a: Camera3D, b: Camera3D) -> void:
	# Both seats see the same world and badge material. Losing one lock
	# must not make a pickup obscure the other seat's target.
	var previous = p1.target
	var other = p2.target
	var badges: ShaderMaterial = field.slot_by_id("homing_1").icon.material_override
	p1.target = p2
	p2.target = p1
	field.set_sight(0, a, p1)
	field.set_sight(1, b, p2)
	var focus: Vector4 = badges.get_shader_parameter("focus_b")
	_check(focus.w == 1.0 and badges.get_shader_parameter("focus_a") != focus, "distinct pickup sightlines")
	p1.target = null
	field.set_sight(0, a, p1)
	_check(badges.get_shader_parameter("focus_a") == Vector4.ZERO
		and badges.get_shader_parameter("focus_b") == focus, "P1 losing lock preserves P2 sightline")
	p1.target = previous
	p2.target = other
	field.set_sight(0, a, p1)
	field.set_sight(1, b, p2)


func _run() -> void:
	var opts := {"mode": "clash", "map": "junkyard", "countdown": 3.0, "kill_target": 2, "bots": 0, "seed": 44}
	MatchMenu.launch(self, opts)
	await _frames(6)
	var g = current_scene.game
	_check(g.combatants.size() == 2 and g.seats.size() == 2, "duel roster")
	var p1: Combatant = g.seats[0]
	var p2: Combatant = g.seats[1]
	for seat in [p1, p2]:
		seat.car.input_source._pair = SeatInput.allocate([8], [])
	var cam1: Camera3D = g.cameras[0]
	var cam2: Camera3D = g.cameras[1]
	_check(cam1.get_viewport() != cam2.get_viewport() and cam1.get_world_3d() == cam2.get_world_3d(), "split world")
	_check_sights(g.pickups, p1, p2, cam1, cam2)
	_check(not p1.read_player_input and not p2.read_player_input, "countdown weapons")
	g.countdown_left = 0.001
	await _frames(4)
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE, false)
	_check(paused, "pause")
	current_scene.get_node("MatchMenu").resume()
	_p1_fire(true)
	_p1_fire(true, MOUSE_BUTTON_RIGHT)
	_p2(JOY_BUTTON_LEFT_SHOULDER, true)
	_p2(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _frames(4)
	_check(g.ceasefire_left() > 0 and p1.shot_seq == 0 and p2.shot_seq == 0, "deployment blocks both triggers and seats")
	_p1_fire(false)
	_p1_fire(false, MOUSE_BUTTON_RIGHT)
	_p2(JOY_BUTTON_LEFT_SHOULDER, false)
	_p2(JOY_BUTTON_RIGHT_SHOULDER, false)
	g.flow.tick(12.0)
	await _frames(3)
	_p1_fire(true)
	_p1_fire(true, MOUSE_BUTTON_RIGHT)
	_p2(JOY_BUTTON_RIGHT_STICK, true)
	_throttle(1.0)
	await _frames(4)
	_check(p1.shots_fired > 0 and p1.get_rocket_cooldown() > 0 and p2.shot_seq == 0, "P1 fires MG and rocket together")
	_check(not g.cameras[0].target_cam and g.cameras[1].target_cam, "P2 target cam")
	_check(
		p1.car.input_source.drive(p1.car).throttle == 0 and p2.car.input_source.drive(p2.car).throttle > 0,
		"P2 throttle"
	)
	_p1_fire(false)
	_p1_fire(false, MOUSE_BUTTON_RIGHT)
	_p2(JOY_BUTTON_RIGHT_STICK, false)
	_throttle(0.0)
	_p2(JOY_BUTTON_LEFT_SHOULDER, true)
	await _frames(4)
	_check(p2.shots_fired > 0, "P2 fire")
	var pad: Dictionary = g.pickups.slot_by_id("homing_1")
	p2.car.global_position = pad.position + Vector3.UP
	await _frames(4)
	var sp := SpecialWeapons.of(p2)
	_check(not pad.ready and sp.count("homing") > 0, "P2 pickup")
	var n := sp.count("homing")
	var fired := p2.shots_fired
	_p2(JOY_BUTTON_DPAD_LEFT, true)
	_p2(JOY_BUTTON_DPAD_LEFT, false)
	_check(p2.car.input_source.loadout.selected == "homing", "P2 cycles to the pickup")
	_p2(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _frames(8)
	_p2(JOY_BUTTON_RIGHT_SHOULDER, false)
	_p2(JOY_BUTTON_LEFT_SHOULDER, false)
	_check(sp.count("homing") < n, "P2 special")
	_check(p2.shots_fired > fired, "P2 MG keeps firing through a cycle and special")
	var hit := {"amount": 150.0, "attacker": p1}
	p2.take_hit(hit)
	_check(p1.kills == 1 and g.cameras[1].kc_active and not g.cameras[0].kc_active, "KO and victim camera")
	await _frames(130)
	_check(p2.alive and not g.cameras[1].kc_active, "respawn")
	p2.shield = 0
	p2.take_hit(hit)
	_check(g.winner == p1 and g.series.get("P1") == 1, "win")
	p1.take_hit({"amount": 200.0, "attacker": p2})
	_check(p2.kills == 0, "end locks scores")
	await _frames(32)
	_key(KEY_ENTER)
	_key(KEY_ENTER, false)
	await _frames(6)
	g = current_scene.game
	_check(
		g.series.get("P1") == 1 and g.seats[0].kills == 0 and g.pickups.slot_by_id("homing_1").ready, "clean rematch"
	)
	g.countdown_left = 0.001
	g.time_left = 0.001
	await _frames(5)
	g.flow.tick(12.0)
	await _frames(2)
	_check(g.overtime, "tie goes to overtime")
	g.seats[0].take_hit({"amount": 200.0, "attacker": g.seats[1]})
	_check(g.winner == g.seats[1] and g.series.get("P2") == 1, "decider")
	await _frames(32)
	_key(KEY_TAB)
	_key(KEY_TAB, false)
	await _frames(6)
	g = current_scene.game
	_check(g.series.get("P1") == 1 and g.map.id != "junkyard", "rotate")
	opts.bots = 2
	opts.countdown = 0.0
	MatchMenu.launch(self, opts)
	await _frames(6)
	g = current_scene.game
	_check(g.bots.size() == 2 and g.combatants.size() == 4 and g.state == GameMode.PLAYING, "four-car FFA")
	unload_current_scene()
	await _frames(3)
	print("CLASH_DONE failures=", failures)
	quit(int(failures > 0))

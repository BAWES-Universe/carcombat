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
	_check(g.combatants.all(func(c): return c.team == 0), "FFA seats remain independent")
	await _coop()
	await _cup()
	await _night_crew()
	unload_current_scene()
	await _frames(3)
	print("CLASH_DONE failures=", failures)
	quit(int(failures > 0))


func _coop() -> void:
	MatchMenu.launch(self, {"mode": "clash", "map": "junkyard", "seed": 44, "coop": true,
		"countdown": 0.0, "kill_target": 2, "career": false})
	await _frames(6)
	var g = current_scene.game
	var p1: Combatant = g.seats[0]
	var p2: Combatant = g.seats[1]
	_check(g.bots.size() == 2 and Combatant.allied(p1, p2) and Combatant.allied(g.bots[0], g.bots[1])
		and not Combatant.allied(p1, g.bots[0]), "split co-op 2v2")
	_check(g.combatants.all(func(c): return SpecialWeapons.of(c).signature != null),
		"both teams have signature moves")
	_check(p1.car.global_position.distance_to(p2.car.global_position)
		< p1.car.global_position.distance_to(g.bots[0].car.global_position), "team grid")
	var before := p2.health
	p2.take_hit({"amount": 250.0, "attacker": p1})
	_check(p2.health == before and p1.find_target() != p2 and p1.kills == 0, "allies immune and never locked")
	for bot in g.bots:
		var ai = bot.car.get_node("Brain")
		ai._pick_target()
		_check(ai.goal_target in g.seats, "AI hunts opposing drivers")
	p1.set_meta("team_points", -1)
	p2.set_meta("team_points", 3)
	g.bots[0].set_meta("team_points", 2)
	_check(OnlineMode.team_scores(g.combatants) == Vector2i(3, 2),
		"online score uses inherited seat points without negative debt")
	g.bots[0].take_hit({"amount": 250.0, "attacker": p1})
	_check(g.team_score(1) == 1 and g.state == GameMode.PLAYING, "co-op first point")
	g.bots[1].take_hit({"amount": 250.0, "attacker": p2})
	_check(g.state == GameMode.ENDED and g.series.get("CREW") == 1 and g.team_score(1) == 2,
		"individual KOs pool into a shared victory")
	g.start_round()
	await _frames(6)
	g = current_scene.game
	_check(g.coop and g.series.get("CREW") == 1 and g.team_score(1) == 0, "team tally survives rematch")
	g.seats[1].kills = 1
	g.bots[1].kills = 1
	g.time_left = 0.0
	await _frames(2)
	_check(g.overtime and g.state == GameMode.PLAYING, "tied team scores enter sudden death")
	g.seats[0].take_hit({"amount": 250.0, "attacker": g.bots[0]})
	_check(g.state == GameMode.ENDED and g.series.get("RIVALS") == 1 and g.winner in g.bots,
		"rivals can win sudden death")


func _cup() -> void:
	var stage := preload("res://scripts/game/split_cup.gd").stage(0)
	stage.countdown = 0.0
	stage.garage_ids = ["desert", "raider"]
	MatchMenu.launch(self, stage)
	await _frames(6)
	var g = current_scene.game
	g.seats[0].kills = g.kill_target - 1
	g.bots[0].take_hit({"amount": 250.0, "attacker": g.seats[0]})
	_check(g.winner == g.seats[0], "Final Call first stage")
	g.start_round()
	await _frames(6)
	g = current_scene.game
	_check(g.options.split_cup == 1 and g.options.cup_scores[0] > g.options.cup_scores[1]
		and g.options.garage_ids == stage.garage_ids, "points and drivers carry into Bounty")
	g.countdown_left = 0.001
	await _frames(3)
	g.flow.tick(12.0)
	await _frames(3)
	g.bots[0].take_hit({"amount": 250.0, "attacker": g.seats[0]})
	await _frames(2)
	_check(g.hud._marked == g.seats[0], "crown follows P1")
	g.seats[0].take_hit({"amount": 250.0, "attacker": g.seats[1]})
	_check(g.score_for(g.seats[1]) == 3, "P2 gets triple for the mark")
	g.time_left = 0.001
	await _frames(3)
	_check(g.winner == g.seats[1], "Bounty ranks on points instead of KOs")
	g.start_round()
	await _frames(6)
	g = current_scene.game
	_check(g.options.split_cup == 2 and g.map.id == "safat" and g.seats.size() == 2
		and g.combatants.size() == 12, "Final Call ends in a split Safat storm")


func _night_crew() -> void:
	const NIGHT := preload("res://scripts/game/night_shift.gd")
	var garage := CarSelect.new()
	garage.configure({"mode": "clash", "night_crew": true}, true)
	garage.connect_pads([8])
	garage.select(CarRoster.ORDER.size() - 1, 1)
	for i in NIGHT.CASES.size():
		garage.select(i)
		var opts := NIGHT.crew(garage.variant())
		_check(opts.map == NIGHT.CASES[garage.variant()].map and not opts.career and not opts.has("night_duel"),
			"co-op chapter tracks P1 only")
	garage.select(NIGHT.CASES.size())
	_check(garage.variant() == "hero" and garage.variant(1) == CarRoster.ORDER.back(), "P1 wraps, P2 keeps any driver")
	garage.free()
	var wins := CarRoster.PASS.record("hero", "wins")
	var crew := NIGHT.crew("hero")
	crew.garage_ids = ["hero", "toxic"]
	crew.countdown = 0.0
	MatchMenu.launch(self, crew)
	await _frames(6)
	var g = current_scene.game
	_check(g.coop and g.bots[0].car.get_meta("visual_variant") == "toxic"
		and g.bots[1].car.get_meta("visual_variant") not in crew.garage_ids, "rival stays even if P2 mirrors them")
	_check(SpecialWeapons.of(g.seats[1]).count("napalm") == 1, "backup gets the home gift")
	g.seats[0].kills = g.kill_target - 1
	g.bots[0].take_hit({"amount": 250.0, "attacker": g.seats[1]})
	await _frames(32)
	_check(g.hud.chapter_art != null and CarRoster.PASS.record("hero", "wins") == wins,
		"shared chapter ending without a solo unlock")
	_key(KEY_ENTER)
	_key(KEY_ENTER, false)
	_check(g.hud.chapter_art == null and g.state == GameMode.ENDED, "chapter leads to podium")

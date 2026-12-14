extends DeathmatchMode
## Short local rounds on one physics world. Duel, four-way FFA or two against AI.
## Players bank series wins until they leave. A tied clock goes to sudden death.
const CHASE := preload("res://scripts/camera/chase_camera.gd")
const VIEWS := preload("res://scripts/game/local_view.gd")
const OVERLAY := preload("res://scripts/ui/clash_hud.gd")
const NIGHT := preload("res://scripts/game/night_shift.gd")
const CREW := 1
const RIVALS := 2

var seats: Array[Combatant] = []
var cameras: Array[CHASE] = []
var series := {}
var overtime := false
var coop := false
var chapter := {}
var bounty
var _crown
var _leaving := false


func mode_id() -> String:
	return "clash"


func _ready() -> void:
	NetIds.clear()
	match_seed = MatchRng.reseed(int(options.get("seed", 0)))
	coop = options.get("coop", false)
	if options.get("night_crew", false):
		chapter = NIGHT.CASES[options.variant]
	if options.get("bounty", false):
		bounty = preload("res://scripts/game/bounty_board.gd").new()
		_crown = preload("res://scripts/ui/bounty_crown.gd").new()
		_crown.hide()
		main.add_child(_crown)
	if coop or options.has("rivals"):
		options["rivals"] = options.get("garage_ids", options.get("rivals", ["hero", "raider"]))
	kill_target = options.get("kill_target", 10 if coop else 5)
	round_time = options.get("round_time", 180.0 if coop else 120.0)
	series = options.get("series", {}).duplicate()
	add_to_group("explosion_listener")
	_build_spawn_points()
	for i in 2:
		var car: CarController = player_car if i == 0 else CAR_SCENE.instantiate()
		var id := local_driver(options, i)
		if i == 1:
			car.name = "SecondCar"
			car.set_meta("visual_variant", id if id else "raider")
			main.add_child(car)
		var person := COMBATANT.new()
		person.display_name = "P%d" % (i + 1)
		person.is_player = true
		person.color = FurnaceBay.COLORS[i]
		if coop:
			person.team = CREW
			person.color = Color("5bf2ff") if i == 0 else Color("60a6ff")
		person.spawn_provider = _spawn_for
		car.add_child(person)
		_wire(person)
		seats.append(person)
		var visual := car.get_node("Visual") as CarVisual
		if id:
			dress_seat(car, i)
			visual.set_team_accent(person.color)
		else:
			visual.set_paint(person.color.darkened(0.15))
		# Every combat seat has a signature. Split drivers stay on equal
		# armor and speed, even when both choose the same car.
		CarRoster.equip_signature(person, id if id else ("raider" if i else "hero"))
		car.input_source = SeatInput.new(i, true, options.get("devices", []))
		if options.get("player_autopilot", false):
			car.add_child(BOT.new())
	player = seats[0]
	if coop:
		_spawn_rivals()
	else:
		for i in clampi(int(options.get("bots", 0)), 0, 2):
			_spawn_bot(BOT_DEFS[i * 2], i)
	pickups = PICKUP_FIELD.new()
	main.add_child(pickups)
	main.hud.hide()
	hud = OVERLAY.new()
	hud.game = self
	main.add_child(hud)
	pickups.picked.connect(hud.on_pickup)
	start_round()
	# Set up chase views after the cars are in their final spawn positions.
	for i in 2:
		cameras.append(VIEWS.chase(self, i, seats[i].car))
	cam.queue_free()
	cam = cameras[0]
	main.cam = cam


func _spawn_rivals() -> void:
	# Rotate through the other Night Shift drivers on rematch.
	var field := CarRoster.ORDER.filter(func(id): return id not in options.rivals)
	if chapter:
		field.erase(chapter.rival)
	for i in 2:
		var id: String = field[posmod(match_seed + i, field.size())]
		if chapter and i == 0:
			id = chapter.rival
		var model := NIGHT.rival(id, BOT_DEFS[i])
		model.color = Color("ff9147") if i == 0 else Color("ff6056")
		model.paint = model.color.darkened(0.28)
		_spawn_bot(model, i)
		bots.back().team = RIVALS


func _starting_grid() -> Array[Vector3]:
	if coop:
		var crew := GRID.spread(map.spawn_points(MapDef.GROUP_TEAM_A), 2)
		var rivals := GRID.spread(map.spawn_points(MapDef.GROUP_TEAM_B), 2)
		if crew.size() == 2 and rivals.size() == 2:
			return crew + rivals
	return super._starting_grid()


func start_round() -> void:
	if _leaving:
		return
	if state == ENDED and options.has("split_cup"):
		_leaving = true
		preload("res://scripts/game/split_cup.gd").advance(self)
		return
	if round_index > 0:
		# Rebuild the world so falling buildings, old mines, husks and active
		# hazards cannot score in the new round. Only series wins carry over.
		_replay(map.id)
		return
	super.start_round()
	if chapter:
		for c in combatants:
			_equip_crew(c)
	if state == COUNTDOWN:
		pickups.set_physics_process(false)
		for c in combatants:
			c.shield = INF


func _begin_fight() -> void:
	flow.go(PLAYING)
	_update_deployment()
	_set_frozen(false, true)
	pickups.set_physics_process(true)
	for p in seats:
		p.read_player_input = not options.get("player_autopilot", false)
	for c in combatants:
		c.shield = 0.0
		c.car.add_heat(40.0)
	if not _rolling:
		hud.cue("kickoff")


func _process(delta: float) -> void:
	_clock += delta
	flow.tick(delta)
	if bounty:
		hud._marked = bounty.marked(combatants) if state == PLAYING else null
		_crown.place(hud._marked, _clock)
	if state == COUNTDOWN:
		var previous := ceili(countdown_left)
		countdown_left -= delta
		if countdown_left <= 0:
			_begin_fight()
		elif previous != ceili(countdown_left):
			hud.cue("tick")
	elif state == PLAYING:
		_update_deployment()
		for c in combatants:
			BOUNDS.clamp_body(c.car)
		time_left = maxf(0, time_left - delta)
		if time_left <= 0 and not overtime:
			_resolve_clock()


func team_score(team: int) -> int:
	var total := 0
	for c in combatants:
		if c.team == team:
			total += c.kills
	return total


func series_key(c: Combatant) -> String:
	if coop:
		return "CREW" if c.team == CREW else "RIVALS"
	return c.display_name


func score_for(c) -> int:
	return bounty.score_for(c) if bounty else c.kills


func _ranks_before(a, b) -> bool:
	if bounty:
		return bounty.ranks_before(a, b)
	if coop and a.team != b.team:
		var diff := team_score(a.team) - team_score(b.team)
		return diff > 0 if diff != 0 else a.team < b.team
	return super._ranks_before(a, b)


func _on_kill_scored(victim, killer, weapon: String) -> void:
	if bounty:
		if killer != null and score_for(killer) >= kill_target:
			_end_round()
	elif not coop:
		super._on_kill_scored(victim, killer, weapon)
	elif killer != null and team_score(killer.team) >= kill_target:
		_end_round()


func _resolve_clock() -> void:
	var ranked := standings()
	var tied: bool = team_score(CREW) == team_score(RIVALS) if coop else score_for(ranked[0]) == score_for(ranked[1])
	if tied:
		overtime = true
	else:
		_end_round()


func _on_died(victim, killer, weapon: String) -> void:
	if state != PLAYING:
		return
	var i := seats.find(victim)
	if i >= 0:
		cameras[i].start_kill_cam(victim.car.global_position, killer.car if killer else null)
	kill_log.append({"killer": killer, "victim": victim, "weapon": weapon, "t": _clock})
	if bounty:
		bounty.award(combatants, killer, victim)
	hud.on_kill(victim, killer)
	if overtime:
		_resolve_clock()
	else:
		_on_kill_scored(victim, killer, weapon)


func _equip_crew(who: Combatant) -> void:
	var home: Dictionary = chapter if who in seats else NIGHT.CASES[chapter.rival]
	SpecialWeapons.of(who).give(home.gift, 1)


func _on_respawned(who) -> void:
	if chapter and state == PLAYING:
		_equip_crew(who)
	var i := seats.find(who)
	if i >= 0:
		cameras[i].end_kill_cam()


func _on_hit(info: Dictionary, victim) -> void:
	VIEWS.hit_feedback(self, info, victim)


func on_explosion(pos: Vector3, scale: float, _by) -> void:
	VIEWS.shake_nearby(self, pos, scale)


func _end_round() -> void:
	if state != PLAYING:
		return
	super._end_round()
	var key := series_key(winner)
	series[key] = int(series.get(key, 0)) + 1
	# Protect the tally from in-flight shots after the final knockout.
	for c in combatants:
		c.read_player_input = false
		c.respawn_enabled = false
		c.shield = INF
	pickups.set_physics_process(false)
	hud.cue("goal")
	if chapter and winner in seats:
		hud.show_chapter()


func _unhandled_input(event: InputEvent) -> void:
	if state != ENDED or flow.time_in_state < 0.45 or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if chapter and hud.chapter_art:
			hud.chapter_art = null
			return
		start_round()
	elif (
		(event is InputEventKey and event.physical_keycode == KEY_TAB)
		or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_Y)
	):
		get_viewport().set_input_as_handled()
		if chapter:
			if winner in seats:
				hud.show_chapter()
			return
		if options.has("split_cup"):
			_replay(map.id)
			return
		if options.get("demo", false):
			get_tree().change_scene_to_file("res://main.tscn")
			return
		var choices := MapRegistry.maps_for_mode(mode_id())
		_replay(choices[(choices.find(map) + 1) % choices.size()].id)


func _replay(id: String) -> void:
	if _leaving:
		return
	_leaving = true
	var opts := options.duplicate()
	opts["devices"] = [seats[0].car.input_source.device(), seats[1].car.input_source.device()]
	opts.merge({"mode": mode_id(), "map": id, "series": series, "seed": match_seed + 1}, true)
	MatchMenu.launch(get_tree(), opts)

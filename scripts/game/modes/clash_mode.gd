extends DeathmatchMode
## Short local rounds on one physics world. Duel, four-way FFA or two against AI.
## Players bank series wins until they leave. A tied clock goes to sudden death.
const CHASE := preload("res://scripts/camera/chase_camera.gd")
const SEAT := preload("res://scripts/input/clash_input.gd")
const OVERLAY := preload("res://scripts/ui/clash_hud.gd")
const CREW := 1
const RIVALS := 2

var seats: Array[Combatant] = []
var cameras: Array[CHASE] = []
var series := {}
var overtime := false
var coop := false
var _leaving := false


func mode_id() -> String:
	return "clash"


func _ready() -> void:
	NetIds.clear()
	match_seed = MatchRng.reseed(int(options.get("seed", 0)))
	coop = options.get("coop", false)
	if coop and not options.has("rivals"):
		# The two split-screen chassis already correspond to these drivers.
		# Give both seats their portraits and signatures, just like the AI.
		options["rivals"] = ["hero", "raider"]
	kill_target = options.get("kill_target", 10 if coop else 5)
	round_time = options.get("round_time", 180.0 if coop else 120.0)
	series = options.get("series", {}).duplicate()
	add_to_group("explosion_listener")
	_build_spawn_points()
	for i in 2:
		var car: CarController = player_car if i == 0 else CAR_SCENE.instantiate()
		if i == 1:
			car.name = "SecondCar"
			car.set_meta("visual_variant", "raider")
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
		if options.has("rivals"):
			# Equal chassis for both seats. Keep the P1/P2 identity even in mirror matches.
			var id: String = options.rivals[i]
			car.set_meta("visual_variant", id)
			visual.apply_variant(id)
			if coop or options.rivals[1-i] == id:
				visual.set_paint(person.color.darkened(0.15))
			else:
				CarRoster.paint_driver(visual, id)
			CarRoster.equip_signature(person, id)
		else:
			visual.set_paint(person.color.darkened(0.15))
		car.input_source = SEAT.new(i, true, options.get("devices", []))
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
		_add_view(i, seats[i].car)
	cam.queue_free()
	cam = cameras[0]
	main.cam = cam


func _spawn_rivals() -> void:
	# Rotate through the other Night Shift drivers on rematch.
	var field := CarRoster.ORDER.filter(func(id): return id not in options.rivals)
	for i in 2:
		var id: String = field[posmod(match_seed + i, field.size())]
		var model := preload("res://scripts/game/night_shift.gd").rival(id, BOT_DEFS[i])
		model.color = Color("ff9147") if i == 0 else Color("ff6056")
		model.paint = model.color.darkened(0.28)
		_spawn_bot(model, i)
		bots.back().team = RIVALS
		CarRoster.equip_signature(bots.back(), id)


func _starting_grid() -> Array[Vector3]:
	if coop:
		var crew := GRID.spread(map.spawn_points(MapDef.GROUP_TEAM_A), 2)
		var rivals := GRID.spread(map.spawn_points(MapDef.GROUP_TEAM_B), 2)
		if crew.size() == 2 and rivals.size() == 2:
			return crew + rivals
	return super._starting_grid()


func _add_view(i: int, car: CarController) -> void:
	var panel := SubViewportContainer.new()
	panel.stretch = true
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_right = 1.0
	panel.anchor_top = i * 0.5
	panel.anchor_bottom = panel.anchor_top + 0.5
	add_child(panel)
	var view := SubViewport.new()
	view.world_3d = main.get_world_3d()
	view.scaling_3d_scale = get_viewport().scaling_3d_scale
	view.audio_listener_enable_3d = i == 0
	panel.add_child(view)
	var camera := CHASE.new()
	camera.target = car
	camera.seat_controls = car.input_source
	camera.fov_base = 52.0
	camera.fov_max = 63.0
	camera.distance = 9.0
	view.add_child(camera)
	camera.global_position = car.global_position + car.global_basis.z * camera.distance + Vector3.UP * camera.height
	camera.look_at(car.global_position + Vector3.UP)
	camera.current = true
	cameras.append(camera)


func start_round() -> void:
	if round_index > 0:
		# Rebuild the world so falling buildings, old mines, husks and active
		# hazards cannot score in the new round. Only series wins carry over.
		_replay(map.id)
		return
	super.start_round()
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


func _ranks_before(a, b) -> bool:
	if coop and a.team != b.team:
		var diff := team_score(a.team) - team_score(b.team)
		return diff > 0 if diff != 0 else a.team < b.team
	return super._ranks_before(a, b)


func _on_kill_scored(victim, killer, weapon: String) -> void:
	if not coop:
		super._on_kill_scored(victim, killer, weapon)
	elif killer != null and team_score(killer.team) >= kill_target:
		_end_round()


func _resolve_clock() -> void:
	var ranked := standings()
	var tied: bool = team_score(CREW) == team_score(RIVALS) if coop else ranked[0].kills == ranked[1].kills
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
	hud.on_kill(victim, killer)
	if overtime:
		_resolve_clock()
	else:
		_on_kill_scored(victim, killer, weapon)


func _on_respawned(who) -> void:
	var i := seats.find(who)
	if i >= 0:
		cameras[i].end_kill_cam()


func _on_hit(info: Dictionary, victim) -> void:
	if state != PLAYING or info.get("amount", 0) <= 0:
		return
	var i := seats.find(victim)
	if i >= 0:
		cameras[i].add_shake(0.08 if info.get("weapon") == "MG" else 0.24)
		hud.damage[i] = 0.3
	var source := seats.find(info.get("attacker"))
	if source >= 0:
		hud.confirm[source] = 0.15
		hud.on_hit_dealt(source, victim, info)


func on_explosion(pos: Vector3, scale: float, _by) -> void:
	# There is no root camera with a shared world. Shake by seat distance
	# and never slow down the other player's physics during a local hit.
	for camera in cameras:
		var dist: float = pos.distance_to(camera.global_position)
		camera.add_shake(clampf(1.0 - dist / 36, 0, 1) * scale * 0.5)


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


func _unhandled_input(event: InputEvent) -> void:
	if state != ENDED or flow.time_in_state < 0.45 or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		start_round()
	elif (
		(event is InputEventKey and event.physical_keycode == KEY_TAB)
		or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_Y)
	):
		get_viewport().set_input_as_handled()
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

extends "res://scripts/game/modes/royale_mode.gd"
## Two local drivers, one offline MatchAuthority. Share the solo storm,
## pickups, damage and placement rules. No network session, even for Duos.
const CHASE := preload("res://scripts/camera/chase_camera.gd")
const VIEWS := preload("res://scripts/game/local_view.gd")
const SPLIT_HUD := preload("res://scripts/ui/online_split_hud.gd")
const DUOS := preload("res://scripts/game/duos.gd")
const RESCUES := preload("res://scripts/game/local_rescues.gd")
const FRONTIER_GRID := 32

var seats: Array[Combatant] = []
var cameras: Array[CHASE] = []
var rescues: RESCUES
var _leaving := false
var _detail_clock := 0.0
var _focus: Array = [null, null]


func mode_id() -> String:
	return "duos" if options.get("mode") == "duos" else "royale"


func _ready() -> void:
	NetIds.clear()
	match_seed = MatchRng.reseed(int(options.get("seed", 0)))
	_frontier = RULES.is_frontier(map.id)
	round_time = maxf(1.0, options.get("round_time", RULES.duration(_frontier)))
	add_to_group("explosion_listener")
	_spawn_points = map.spawn_points(MapDef.GROUP_FFA)
	var limit := mini(FRONTIER_GRID if _frontier else FIELD_SIZE, _spawn_points.size())
	var rivals := clampi(int(options.get("bots", limit - 2)), 2, limit - 2)
	if mode_id() == "duos":
		rivals -= rivals % 2
	options.bots = rivals
	_build_field(rivals)
	pickups = PICKUP_FIELD.new()
	main.add_child(pickups)
	salvage = SalvageField.new()
	salvage.game = self
	main.add_child(salvage)
	main.hud.hide()
	hud = SPLIT_HUD.new()
	hud.game = self
	main.add_child(hud)
	pickups.picked.connect(hud.on_pickup)
	for i in 2:
		cameras.append(VIEWS.chase(self, i, seats[i].car))
	cam.queue_free()
	cam = cameras[0]
	main.cam = cam
	setup_storm()
	if mode_id() == "duos":
		rescues = RESCUES.new(self)
	for c in combatants:
		var brain := c.car.get_node_or_null("Brain") as BotDriver
		if brain:
			brain.storm = storm
			if rescues:
				brain.wing = DUOS.partner(self, c)
	start_round()


func _build_field(count: int) -> void:
	# Draw each remaining lead once, then rotate through the invited
	# roster without changing which chassis/special each rival drives.
	var regulars := CarRoster.ORDER.duplicate()
	for i in 2:
		var id := local_driver(options, i)
		if not id:
			id = CarRoster.ORDER[i]
		regulars.erase(id)
		var car: CarController = player_car if not i else CAR_SCENE.instantiate()
		if i:
			car.name = "SecondCar"
			car.set_meta("visual_variant", id)
			main.add_child(car)
		car.input_source = SeatInput.new(i, true, options.get("devices", []))
		var person := COMBATANT.new()
		person.is_player = true
		person.display_name = "P%d" % (i + 1)
		person.color = FurnaceBay.COLORS[i]
		person.spawn_provider = _spawn_for
		car.add_child(person)
		seats.append(person)
		_wire(person)
		CarRoster.apply(car, person, id, local_finish(i, id))
		if options.get("player_autopilot", false):
			car.add_child(BOT.new())
	player = seats[0]
	for i in count:
		var model: Dictionary = BOT_DEFS[i % BOT_DEFS.size()].duplicate()
		var kit: String
		var guest := ""
		if i < regulars.size():
			kit = regulars[i]
		else:
			var slot := i - regulars.size()
			var kit_index := slot % CarRoster.ORDER.size()
			kit = CarRoster.ORDER[kit_index]
			guest = INVITED.invitation(kit_index, match_seed, slot / CarRoster.ORDER.size())
		var info := CarRoster.info(kit)
		model.merge({"variant": kit, "name": info.driver, "color": info.accent,
			"paint": info.accent.darkened(0.28)}, true)
		_spawn_invitee(model, i, guest)
	if mode_id() == "duos":
		for i in combatants.size():
			var c: Combatant = combatants[i]
			c.team = 1 + i / 2
			c.color = DUOS.color(c.team)
			c.car.get_node("Visual").set_team_accent(c.color)


func _starting_grid() -> Array[Vector3]:
	if not rescues or not _frontier:
		return super._starting_grid()
	# Each of the 32 surveyed FFA points on both frontiers has a companion
	# team start on the same clearing, 24 m away. Use those authored lanes
	# rather than estimating terrain height or colliding with unmarked props.
	var lanes := map.spawn_points(MapDef.GROUP_TEAM_A) + map.spawn_points(MapDef.GROUP_TEAM_B)
	var grid: Array[Vector3] = []
	for p in GRID.spread(_spawn_points, combatants.size() / 2):
		var nearest := 0
		for j in range(1, lanes.size()):
			if p.distance_squared_to(lanes[j]) < p.distance_squared_to(lanes[nearest]):
				nearest = j
		grid.append(p)
		grid.append(lanes.pop_at(nearest))
	return grid


func start_round() -> void:
	if _leaving:
		return
	if state == ENDED and options.has("split_cup"):
		_leaving = true
		load("res://scripts/game/split_cup.gd").advance(self)
		return
	if state == ENDED and not options.get("player_autopilot", false):
		# Start a fresh world for a real rematch (buildings and hazards too).
		_leaving = true
		var next := options.duplicate()
		next.devices = [seats[0].car.input_source.device(), seats[1].car.input_source.device()]
		next.seed = match_seed + 1
		MatchMenu.launch(get_tree(), next)
		return
	if rescues:
		rescues.reset()
	super.start_round()
	for i in 2:
		seats[i].read_player_input = state == PLAYING and not options.get("player_autopilot", false)
		cameras[i].target = seats[i].car
		cameras[i].end_kill_cam(true)
		cameras[i].snap_to_target()
	pickups.set_physics_process(state == PLAYING)


func _process(delta: float) -> void:
	if state == ENDED:
		# Results owns confirmation for both seats, with a short input guard.
		flow.tick(delta)
		return
	super._process(delta)
	if _frontier and DisplayServer.get_name() != "headless":
		_update_detail(delta)


# Skip subpixel wheel articulation, afterburn and tyre spray across
# the valley. Keep car silhouettes, headlights, trails on the ground,
# weapons, collision, input, AI and every physics tick at full rate.
func _update_detail(delta: float) -> void:
	_detail_clock -= delta
	if _detail_clock > 0 and _focus[0] == cameras[0].target and _focus[1] == cameras[1].target:
		return
	_detail_clock = 0.2
	for i in 2:
		_focus[i] = cameras[i].target
	for bot in bots:
		var car: CarController = bot.car
		var visual := car.get_node("Visual") as CarVisual
		var reach := 195.0 if visual.is_processing() else 170.0
		var near := false
		for camera in cameras:
			if camera.target == car or camera.global_position.distance_squared_to(car.global_position) < reach * reach:
				near = true
				break
		visual.set_process(near)
		var tires := car.get_node("TireFX") as TireFX
		tires.set_distant(not near)


func _begin_fight() -> void:
	flow.go(PLAYING)
	_update_deployment()
	_set_frozen(false, true)
	pickups.set_physics_process(true)
	for p in seats:
		p.read_player_input = not options.get("player_autopilot", false)
	for c in combatants:
		c.respawn_enabled = false
	if not _rolling:
		hud.cue("kickoff")


func _step_clock(delta: float) -> void:
	super._step_clock(delta)
	if rescues and state == PLAYING:
		rescues.advance(delta)


func _on_died(victim, killer, weapon: String) -> void:
	if state != PLAYING:
		return
	var i := seats.find(victim)
	if i >= 0:
		cameras[i].start_kill_cam(victim.car.global_position, killer.car if killer and killer != victim else null)
	salvage.add_drop(victim.car.global_position)
	kill_log.append({"killer": killer, "victim": victim, "weapon": weapon, "t": _clock})
	hud.on_kill(victim, killer)
	_on_kill_scored(victim, killer, weapon)


func _on_kill_scored(victim, killer, weapon: String) -> void:
	if not rescues:
		super._on_kill_scored(victim, killer, weapon)
		return
	var ally: Combatant = DUOS.partner(self, victim)
	if ally.alive or score_for(victim):
		return
	var remaining := DUOS.teams_alive(storm.survivors())
	_placements[victim.net_id] = remaining + 1
	_placements[ally.net_id] = remaining + 1
	# Reserve the squad placement before settling a pending knock. The
	# second death callback must not place the same pair twice.
	rescues.expire(ally)
	if remaining <= 1:
		_end_round()


func _place_survivors() -> void:
	if not rescues:
		super._place_survivors()
		return
	# Tiebreak at time-up follows the server: total health, KOs, team ID.
	var squads := []
	for i in range(0, combatants.size(), 2):
		var a: Combatant = combatants[i]
		var b: Combatant = combatants[i + 1]
		if a.alive or b.alive:
			squads.append({"first": a, "second": b, "health": a.health + b.health,
				"kills": a.kills + b.kills, "net_id": a.team})
	squads.sort_custom(RULES.strongest_first)
	for i in squads.size():
		_placements[squads[i].first.net_id] = i + 1
		_placements[squads[i].second.net_id] = i + 1


func _end_round() -> void:
	if state != PLAYING:
		return
	super._end_round()
	for p in seats:
		p.read_player_input = false
	pickups.set_physics_process(false)
	hud.cue("goal")


func _on_hit(info: Dictionary, victim) -> void:
	VIEWS.hit_feedback(self, info, victim)


func on_explosion(pos: Vector3, scale: float, _by) -> void:
	VIEWS.shake_nearby(self, pos, scale)

extends GameMode
## Dust Crown. Local elimination and storm hits go through the existing hit authority.
## Network matches have a different GameMode and get all verdicts from SpacetimeDB.
const RULES := preload("res://scripts/game/storm_rules.gd")
const FIELD_SIZE := 12

const FRONTIER_SIZE := 16
const INVITED := preload("res://scripts/game/challengers.gd")
var _frontier := false
var _placements := {}
var _last_tick := 0


func mode_id() -> String:
	return "royale"


func _ready() -> void:
	if map == null:
		map = MapRegistry.active()
	_frontier = RULES.is_frontier(map.id)
	options["round_time"] = maxf(1.0, options.get("round_time", RULES.duration(_frontier)))
	super._ready()
	setup_storm()
	for c in combatants:
		var brain := c.car.get_node_or_null("Brain") as BotDriver
		if brain:
			brain.storm = storm


func _build_spawn_points() -> void:
	super._build_spawn_points()
	var seats := FRONTIER_SIZE if _frontier else FIELD_SIZE
	# Some arenas (e.g. Furnace) have fewer than 12 FFA slots. Supplement
	# these with distinct team starts, never stack cars on the same spawn.
	for s in map.spawns:
		if _spawn_points.size() >= seats:
			break
		if not _spawn_points.any(func(p): return p.distance_to(s.pos) < 6.0):
			_spawn_points.append(s.pos)
	options["bots"] = clampi(
		options.get("bots", seats - 1), 1, mini(seats, _spawn_points.size()) - 1
	)


func _spawn_bot(def: Dictionary, i: int) -> void:
	# Maintain the original vehicles, stats and bot skills. Leave the five
	# story rivals intact. Fill team duplicates with invited drivers.
	var guest := ""
	var kit: int = CarRoster.ORDER.find(def.variant)
	var tour := options.get("tour") is int
	var player_kit: String = options.get("variant", "hero")
	if i < BOT_DEFS.size():
		if not tour:
			if def.variant == player_kit:
				guest = INVITED.invitation(kit, match_seed, 0)
			else:
				var regular := CarRoster.info(def.variant)
				def = def.duplicate()
				def.merge({"name": regular.driver, "color": regular.accent,
					"paint": regular.accent.darkened(0.3)}, true)
	else:
		var slot := i - BOT_DEFS.size()
		kit = slot % CarRoster.ORDER.size()
		var variant: String = CarRoster.ORDER[kit]
		var info := CarRoster.info(variant)
		def = def.duplicate()
		def.merge({"name": info.driver, "variant": variant}, true)
		if not tour and slot == 0 and variant != player_kit:
			# The first five stock bots drive the other five cars.
			def.merge({"color": info.accent, "paint": info.accent.darkened(0.3)}, true)
		else:
			guest = INVITED.invitation(kit, match_seed, 1 + slot / CarRoster.ORDER.size())
	_spawn_invitee(def, i, guest)


func _spawn_invitee(def: Dictionary, i: int, guest: String) -> void:
	if guest:
		var pilot := INVITED.info(guest)
		def = def.duplicate()
		def.merge({"name": pilot.driver.capitalize(), "color": pilot.accent, "paint": pilot.paint}, true)
	super._spawn_bot(def, i)
	if guest:
		var driver: Combatant = bots.back()
		INVITED.enroll(driver, guest)
		INVITED.livery(driver.car.get_node_or_null("Visual"), guest)


func start_round() -> void:
	var previous := round_index
	super.start_round()
	if previous == round_index:
		return  # Advanced to the next tournament stage.
	_placements.clear()
	_last_tick = 0
	for c in combatants:
		c.respawn_enabled = false
	if storm:
		storm.reset()
		if cam:
			cam.snap_to_target()


func _begin_fight() -> void:
	super._begin_fight()
	for c in combatants:
		c.respawn_enabled = false
	if not _rolling:
		hud.flash_message("LAST CAR STANDING", Color("ffcb55"), 1.35, "", "crown")


func score_for(c) -> int:
	return _placements.get(c.net_id, 0)


func _ranks_before(a, b) -> bool:
	if score_for(a) != score_for(b):
		return score_for(a) < score_for(b)
	return RULES.strongest_first(a, b)


func _on_kill_scored(victim, _killer, _weapon: String) -> void:
	if state != PLAYING:
		return
	_placements[victim.net_id] = combatants.size() - _placements.size()
	if _placements.size() >= combatants.size() - 1:
		_end_round()


func _step_clock(delta: float) -> void:
	super._step_clock(delta)
	# Integrate whole seconds. Keep the hit sequence identical across rendering rates.
	var ticks := floori(round_time - maxf(0.0, time_left))
	while _last_tick < ticks and state == PLAYING:
		_last_tick += 1
		_apply_exposure(_last_tick * RULES.duration(_frontier) / round_time)


func _apply_exposure(age: float) -> void:
	var radius := map.bounds_radius * RULES.fraction(age, _frontier)
	var center := RULES.eye(match_seed + round_index - 1, map.bounds_radius, radius, map.id)
	var exposed := []
	for c in combatants:
		if c.alive and RULES.flat(c.car.global_position).distance_to(center) > radius:
			exposed.append(c)
	# A simultaneous wipe awards the crown to the best survivor at tick start.
	exposed.sort_custom(RULES.strongest_first)
	exposed.reverse()
	for c in exposed:
		if state != PLAYING:
			break
		c.take_hit({"weapon": "STORM", "amount": RULES.damage(age, _frontier)})


func _place_survivors() -> void:
	# First reserve scores for any survivors, highest health, kills, then lowest ID.
	var order := standings()
	for i in order.size():
		_placements[order[i].net_id] = i + 1


func _end_round() -> void:
	_place_survivors()
	super._end_round()
	for c in combatants:
		c.respawn_enabled = false
		if c.alive:
			c.shield = INF  # a projectile in flight can't change the result

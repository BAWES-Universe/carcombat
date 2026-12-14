extends Node
class_name GameMode

## Base for every game mode (multiplayer plan step 2). Owns the round loop on a MatchState
## (Lobby -> Countdown -> Live -> Results), the bots, spawn points, kill feed, camera shake,
## local-only hitstop, stable net ids and the match seed. A mode subclass supplies the rules:
## mode_id(), how a kill scores (_on_kill_scored) and how players rank (_ranks_before).
## Deathmatch: scripts/game/modes/deathmatch_mode.gd. Create modes with GameMode.create(id).
## Tools/tests that instance main.tscn get the plain sandbox unless they pass options.

const CAR_SCENE := preload("res://scenes/car/car.tscn")
const COMBATANT := preload("res://scripts/combat/combatant.gd")
const BOT := preload("res://scripts/ai/bot_driver.gd")
const HUD := preload("res://scripts/ui/combat_hud.gd")
const GRID := preload("res://scripts/game/spawn_grid.gd")
const ROLLING_START := preload("res://scripts/ui/rolling_start.gd")
const BOUNDS := preload("res://scripts/world/arena_bounds.gd")
const PICKUP_FIELD := preload("res://scripts/game/pickups.gd")

## Historical names for the MatchState phases (HUD, front end and tests use these).
const MENU := MatchState.LOBBY
const COUNTDOWN := MatchState.COUNTDOWN
const PLAYING := MatchState.LIVE
const ENDED := MatchState.RESULTS

## Registered modes: id -> script path. A map lists the ids it supports (MapDef.modes).
const MODES := {
	"night_duel": "res://scripts/game/modes/night_duel.gd",
	"royale": "res://scripts/game/modes/royale_mode.gd",
	"rush": "res://scripts/game/modes/rush_mode.gd",
	"bounty": "res://scripts/game/modes/bounty_mode.gd",
	"clash": "res://scripts/game/modes/clash_mode.gd",
	"heatball": "res://scripts/game/modes/heatball_mode.gd",
	"deathmatch": "res://scripts/game/modes/deathmatch_mode.gd",
	"online": "res://scripts/game/modes/online_mode.gd",   ## online deathmatch (SpacetimeDB)
}

## variant = hero-car paint/wear preset (scripts/vehicle/car_visual.gd); paint = body colour that
## matches the bot's name colour in the HUD, scoreboard and kill feed.
const BOT_DEFS := [
	{"name": "VIPER", "color": Color(0.20, 0.75, 0.30), "variant": "toxic", "paint": Color(0.22, 0.55, 0.08),
		"aggression": 1.2, "aim": 0.8, "reaction": 0.22},
	{"name": "RAZOR", "color": Color(0.20, 0.50, 0.95), "variant": "police", "paint": Color(0.07, 0.20, 0.55),
		"aggression": 0.9, "aim": 1.0, "reaction": 0.30},
	{"name": "SCORCH", "color": Color(0.75, 0.25, 0.85), "variant": "raider", "paint": Color(0.36, 0.08, 0.42),
		"aggression": 1.4, "aim": 0.6, "reaction": 0.20},
	{"name": "DUNE", "color": Color(0.95, 0.80, 0.20), "variant": "desert", "paint": Color(0.78, 0.60, 0.16),
		"aggression": 1.0, "aim": 0.7, "reaction": 0.35},
	{"name": "JACKAL", "color": Color(0.90, 0.20, 0.20), "variant": "scrap", "paint": Color(0.55, 0.08, 0.06),
		"aggression": 1.1, "aim": 0.9, "reaction": 0.26},
]

var main: Node3D
var player_car: RigidBody3D
var cam
## Options (set before add_child): bots:int, menu:bool, autostart:bool, player_autopilot:bool,
## kill_target:int, round_time:float, hitstop:bool, countdown:float, seed:int (0/absent = random)
var options := {}

## The round's phase machine. `state` mirrors it read-only (int, compare against MENU/... or
## MatchState.*); change it only through flow.go() (start_round/_begin_fight/_end_round do).
var flow := MatchState.new()
var state: int:
	get:
		return flow.state
## Match seed (MatchRng). Same seed + same inputs = same bot choices, spawns and spread.
var match_seed := 0
var round_index := 0
var player
var combatants: Array = []
var bots: Array = []
var hud
var salvage: SalvageField
var storm   ## Shared game/online presentation. Only Dust Crown creates one.
var pickups = null          ## PickupField: Heat/repair/shield crates around the arena (#9)
var time_left := 0.0
var countdown_left := 0.0
var kill_target := 10
var round_time := 300.0
var winner = null
var kill_log: Array = []   ## [{killer, victim, weapon, t}]
## ENTER starts the round from the menu. The front end (#32) turns this off while it shows the
## car select, so ENTER there confirms a car instead of skipping straight to the countdown.
var menu_enter_starts := true

var _rolling := false
var _deployment_hud: CanvasLayer
var _clock := 0.0
var _enter_was := false
var reading_chapter := false
var _spawn_points: Array[Vector3] = []
## The loaded MapDef (spawns, pads, zones, bounds). Set from MapRegistry when not given.
var map: MapDef = null


## New mode instance for `id` (unknown ids fall back to deathmatch with a warning).
static func create(id: String, split := false) -> GameMode:
	if split and id == "rush":
		return load("res://scripts/game/modes/split_rush.gd").new()
	if id == "duos" or (split and id == "royale"):
		return load("res://scripts/game/modes/split_royale_mode.gd").new()
	var path: String = MODES.get(id, "")
	if path == "":
		push_warning("unknown game mode '%s', using deathmatch" % id)
		path = MODES["deathmatch"]
	return load(path).new()


## Match options are a snapshot of the choices, independent of later
## changes to the local profile. Legacy story and replay options still work.
static func local_driver(opts: Dictionary, seat: int) -> String:
	var ids: Array = opts.get("garage_ids", opts.get("rivals", []))
	var id: String = ids[seat] if seat < ids.size() else (opts.get("variant", "") if seat == 0 else "")
	return id if id in CarRoster.CARS else ""


func local_finish(seat: int, id: String) -> String:
	var finishes: Array = options.get("garage_finishes", [])
	return finishes[seat] if seat < finishes.size() else preload("res://scripts/ui/garage_prefs.gd").paint(id, seat)


## Match scenes that share a chassis also share the cosmetic-only path.
## Do not call CarRoster.apply here. It changes armor, speed and signatures.
func dress_seat(car: CarController, seat: int) -> void:
	var id := local_driver(options, seat)
	if id:
		car.set_meta("visual_variant", id)
		CarRoster.paint_finish(car.get_node_or_null("Visual"), id, local_finish(seat, id))


## Mode id this loop implements; a map lists the modes it supports (MapDef.modes). Override.
func mode_id() -> String:
	return "base"


func _ready() -> void:
	add_to_group("explosion_listener")
	add_to_group("rocket_listener")
	kill_target = options.get("kill_target", 10)
	round_time = options.get("round_time", 300.0)
	match_seed = MatchRng.reseed(int(options.get("seed", 0)))
	NetIds.clear()
	if map == null:
		map = MapRegistry.active()
	if not map.supports(mode_id()):
		push_warning("map '%s' does not list mode '%s'" % [map.id, mode_id()])
	_build_spawn_points()

	player = COMBATANT.new()
	player.is_player = true
	player.display_name = options.get("player_name", "YOU")
	player.color = Color(1.0, 0.55, 0.15)
	player.spawn_provider = _spawn_for
	player_car.add_child(player)
	_wire(player)
	if options.get("player_autopilot", false):
		var brain := BOT.new()
		player_car.add_child(brain)
	else:
		player.read_player_input = true

	# In Final Call the same opponents race all three stages, led by the
	# chosen driver's rival. Extra Dust Crown entrants keep their callsigns.
	var field := []
	if options.get("tour") is int and options.get("variant") in CarRoster.ORDER:
		var stories := preload("res://scripts/game/night_shift.gd")
		var rival: String = stories.CASES[options.variant].rival
		field = [rival]
		for id in CarRoster.ORDER:
			if id != options.variant and id != rival:
				field.append(id)
		options.player_name = CarRoster.info(options.variant).driver
		player.display_name = options.player_name
	var n: int = options.get("bots", 4 if field.is_empty() else field.size())
	for i in n:
		var model: Dictionary = BOT_DEFS[i % BOT_DEFS.size()]
		if i < field.size():
			model = preload("res://scripts/game/night_shift.gd").rival(field[i], model)
		_spawn_bot(model, i)

	hud = HUD.new()
	hud.name = "CombatHUD"
	hud.game = self
	main.add_child.call_deferred(hud)

	pickups = PICKUP_FIELD.new()
	main.add_child(pickups)
	if not self is OnlineMode:
		# Only solo combat uses the Garage stats. Flight School teaches
		# handling on the same stock car as the time trial and Heatball.
		if options.get("drills", false):
			dress_seat(player_car, 0)
		elif options.has("variant"):
			CarRoster.apply(player_car, player, options.variant, local_finish(0, options.variant))
		else:
			CarRoster.equip_signature(player, "hero")
		salvage = SalvageField.new()
		salvage.game = self
		main.add_child(salvage)

	if options.get("autostart", false):
		start_round()
	else:
		_set_frozen(true, false)


func _spawn_bot(def: Dictionary, i: int) -> void:
	var car: RigidBody3D = CAR_SCENE.instantiate()
	car.name = "Bot_" + def.name
	car.transform = map.bot_start(i)
	car.set_meta("visual_variant", def.variant)
	main.add_child(car)
	var vis = car.get_node_or_null("Visual")
	if vis:
		vis.set_paint(def.paint)
	var c = COMBATANT.new()
	c.display_name = def.name
	c.max_health *= CarRoster.health_mult(def.variant)
	c.color = def.color
	c.spawn_provider = _spawn_for
	car.add_child(c)
	var brain = BOT.new()
	brain.aggression = def.aggression
	brain.aim_skill = def.aim
	brain.reaction = def.reaction
	car.add_child(brain)
	_wire(c)
	if not options.get("drills", false):
		CarRoster.equip_signature(c, def.variant)
	bots.append(c)


func _wire(c, net_id := 0) -> void:
	combatants.append(c)
	c.ceasefire = _rolling
	# Stable net id: player slot 1, bots 2.. in spawn order (NetIds).
	c.net_id = net_id if net_id else combatants.size()
	NetIds.register(c.net_id, c)
	c.died.connect(_on_died)
	c.respawned.connect(_on_respawned)
	c.hit_taken.connect(_on_hit.bind(c))


## Spawns come from the loaded map (#33): free-for-all uses its "ffa" group. A team mode would
## read map.spawn_points(MapDef.GROUP_TEAM_A / GROUP_TEAM_B); zones via map.zone(name).
func _build_spawn_points() -> void:
	_spawn_points = map.spawn_points(MapDef.GROUP_FFA)


func _is_clear(p: Vector3, ignore: RigidBody3D) -> bool:
	var space := main.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 1.6, 6.0)
	q.shape = box
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.5)
	q.collision_mask = 1
	if ignore:
		q.exclude = [ignore.get_rid()]
	for h in space.intersect_shape(q, 4):
		var col = h.get("collider")
		if col != null and col.name != "Ground":
			return false
	return true


## Prefer a clear pad outside all live firing lanes. Walls interrupt a lane.
## In a saturated arena keep the driver protected while they move off the pad.
func _spawn_for(who) -> Transform3D:
	var space := main.get_world_3d().direct_space_state
	var threats: Array[Vector3] = []
	for c in combatants:
		if c != who and c.alive:
			threats.append(c.car.global_position)
	var best := _spawn_points[0]
	var best_score := -INF
	var protected_start := false
	for p in _spawn_points:
		var nearest := INF
		var exposed := false
		for c in combatants:
			if c == who or not c.alive:
				continue
			nearest = minf(nearest, p.distance_to(c.car.global_position))
			if not exposed and not COMBATANT.allied(c, who):
				exposed = GRID.in_sights(p, c.car, space)
		var crowded := nearest < GRID.SAFE_GAP
		var clear := _is_clear(p, who.car)
		var score := minf(nearest, 500.0) + MatchRng.value() * 2
		if exposed:
			score -= 1000
		if crowded:
			score -= 2000
		if not clear:
			score -= 4000
		if score > best_score:
			best_score = score
			best = p
			protected_start = exposed or crowded or not clear
	who.spawn_shield = 4.0 if protected_start else 1.5
	return GRID.facing(best, threats, MatchRng.sign_coin(), space, who.car)


func deployment_time() -> float:
	# Scripted instant-action scenes skip both countdown and deployment.
	if not options.has("online") and float(options.get("countdown", 3.0)) <= 0.0:
		return 0.0
	return 20.0 if mode_id() in ["royale", "duos"] and preload("res://scripts/game/storm_rules.gd").is_frontier(map.id) else 12.0


func ceasefire_left() -> float:
	if state != PLAYING:
		return 0.0
	return maxf(0.0, deployment_time() - flow.time_in_state)


func _update_deployment() -> void:
	var locked := state == COUNTDOWN or ceasefire_left() > 0.0
	if locked == _rolling:
		return
	_rolling = locked
	for c in combatants:
		c.ceasefire = locked
	if locked and not _deployment_hud and DisplayServer.get_name() != "headless":
		_deployment_hud = ROLLING_START.new(self)
		add_child(_deployment_hud)


func setup_storm() -> void:
	if storm == null:
		storm = preload("res://scripts/game/crown_storm.gd").new(self)
		add_child(storm)


func _starting_grid() -> Array[Vector3]:
	return GRID.spread(_spawn_points, combatants.size())


func start_round() -> void:
	if state == ENDED and options.get("tour") is int:
		main.get_node("Intermission").advance()
		return
	winner = null
	round_index += 1
	if round_index > 1:
		# Restart reuses this world. A mine must never outlive its round.
		for shot in get_tree().get_nodes_in_group("round_ordnance"):
			if main.is_ancestor_of(shot):
				shot.queue_free()
		for c in combatants:
			var inventory := c.car.get_node_or_null("Specials") as SpecialWeapons
			if inventory:
				inventory.reset_for_round()
		# Each round replays from its own derived seed, so round N is reproducible on its own.
		MatchRng.reseed(match_seed + round_index - 1)
	if cam and cam.has_method("end_kill_cam"):
		cam.end_kill_cam(true)
	if salvage:
		salvage.reset()
	kill_log.clear()
	if pickups:
		pickups.reset()
	time_left = round_time
	var pts := _starting_grid()
	var space := main.get_world_3d().direct_space_state
	for i in combatants.size():
		var c = combatants[i]
		var p := pts[i % pts.size()]
		c.reset_for_round(GRID.facing(p, pts, MatchRng.sign_coin(), space, c.car))
	if cam and cam.has_method("snap_to_target"):
		cam.snap_to_target()
	countdown_left = options.get("countdown", 3.0)
	if countdown_left > 0.0:
		flow.go(COUNTDOWN)
		_update_deployment()
		_set_frozen(true, true)
	else:
		_begin_fight()


func _begin_fight() -> void:
	flow.go(PLAYING)
	_update_deployment()
	_set_frozen(false, true)
	player.read_player_input = not options.get("player_autopilot", false)
	if hud and not _rolling and not options.get("drills", false):
		hud.flash_message("FIGHT!", Color(1.0, 0.6, 0.15), 1.0)


func _set_frozen(frozen: bool, include_player: bool) -> void:
	for c in combatants:
		if c.is_player and not include_player:
			continue
		c.car.input_enabled = not frozen
		c.respawn_enabled = not frozen
		c.want_mg = false
		c.want_rocket = false
		var brain = c.car.get_node_or_null("Brain")
		if brain:
			brain.enabled = not frozen
	# Weapons stay cold in the menu and countdown; the player may still drive around.
	player.read_player_input = not options.get("player_autopilot", false) and state == PLAYING and not frozen


func _process(delta: float) -> void:
	_clock += delta
	flow.tick(delta)
	var enter := Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER)
	var enter_pressed := enter and not _enter_was
	_enter_was = enter

	if state == MENU or state == ENDED:
		if enter_pressed and not reading_chapter and (state == ENDED or menu_enter_starts):
			start_round()
		return
	if state == COUNTDOWN:
		countdown_left -= delta
		if countdown_left <= 0.0:
			_begin_fight()
		return
	if state == PLAYING:
		_update_deployment()
		for c in combatants:
			BOUNDS.clamp_body(c.car)
		_step_clock(delta)
		if time_left <= 0.0 and state == PLAYING:
			_end_round()


func _step_clock(delta: float) -> void:
	time_left -= delta


func _end_round() -> void:
	flow.go(ENDED)
	var ranked := standings()
	winner = ranked[0] if ranked.size() > 0 else null
	for c in combatants:
		c.want_mg = false
		c.want_rocket = false
		var rack := c.car.get_node_or_null("Specials") as SpecialWeapons
		if rack:
			rack.cancel_signature()
		var brain = c.car.get_node_or_null("Brain")
		if brain:
			brain.enabled = false
		c.car.input_enabled = false
		c.respawn_enabled = true


## Combatants best-first by the mode's ranking.
func standings() -> Array:
	var arr := combatants.duplicate()
	arr.sort_custom(_ranks_before)
	return arr


## Mode rule: does `a` rank above `b`? Override.
func _ranks_before(a, b) -> bool:
	return a.kills > b.kills


## Mode rule: a kill was scored (killer may be null). Override to end the round on a target.
func _on_kill_scored(_victim, _killer, _weapon: String) -> void:
	pass


func combatant_by_net_id(id: int):
	for c in combatants:
		if c.net_id == id:
			return c
	return null


## Kill-cam (#18): the player's death frames the blast and the killer rather than the wreck.
func _on_respawned(who) -> void:
	if who == player and cam and cam.has_method("end_kill_cam"):
		cam.end_kill_cam(true)


func _on_died(victim, killer, weapon: String) -> void:
	if victim == player and cam and cam.has_method("start_kill_cam"):
		var kcar = killer.car if (killer != null and is_instance_valid(killer) and killer != victim) else null
		cam.start_kill_cam(victim.car.global_position, kcar)
	if salvage and state == PLAYING:
		salvage.add_drop(victim.car.global_position)
	kill_log.append({"killer": killer, "victim": victim, "weapon": weapon, "t": _clock})
	if hud:
		hud.on_kill(victim, killer, weapon)
	if killer == player or victim == player:
		_hitstop(0.06)
	_on_kill_scored(victim, killer, weapon)


func _on_hit(info: Dictionary, victim) -> void:
	if victim == player and cam:
		var w: String = info.get("weapon", "")
		cam.add_shake(0.08 if w == "MG" else (0.25 if w == "RAM" else 0.0))
	if hud:
		hud.on_hit(info)


func on_explosion(pos: Vector3, _scale: float, _by) -> void:
	# Camera shake for explosions comes from AudioDirector.play_explosion (one source, no
	# double shake); here we only add the brief hitstop for blasts right next to the camera.
	if cam == null:
		return
	if cam.global_position.distance_to(pos) < 14.0:
		_hitstop(0.035)


func on_rocket_fired(shooter, rocket) -> void:
	if hud:
		hud.on_rocket(shooter, rocket)


## Hitstop is for the local player only: callers fire it only when the local player killed, died
## or a blast went off next to the local camera. Offline the whole sim pauses (the one human is the
## only viewer, unchanged feel). Online, pausing Engine.time_scale would desync this client from
## everyone else, so only the local camera holds for the same moment.
func _hitstop(secs: float) -> void:
	if not options.get("hitstop", true):
		return
	if MatchAuthority.current().is_networked():
		if cam and cam.has_method("hold"):
			cam.hold(secs)
		return
	Engine.time_scale = 0.05
	get_tree().create_timer(secs, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

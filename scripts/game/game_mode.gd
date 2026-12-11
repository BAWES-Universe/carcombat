extends Node
class_name GameMode

## Deathmatch round loop: menu → countdown → fight (first to N kills or the clock) → results →
## restart. Owns the bots, spawn points, kill feed, camera shake and hitstop reactions.
## Tools/tests that instance main.tscn get the plain sandbox unless they pass options.

const CAR_SCENE := preload("res://scenes/car/car.tscn")
const COMBATANT := preload("res://scripts/combat/combatant.gd")
const BOT := preload("res://scripts/ai/bot_driver.gd")
const HUD := preload("res://scripts/ui/combat_hud.gd")
const BOUNDS := preload("res://scripts/world/arena_bounds.gd")
const PICKUP_FIELD := preload("res://scripts/game/pickups.gd")

const MENU := 0
const COUNTDOWN := 1
const PLAYING := 2
const ENDED := 3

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
## kill_target:int, round_time:float, hitstop:bool, countdown:float
var options := {}

var state := MENU
var player
var combatants: Array = []
var bots: Array = []
var hud
var pickups = null          ## PickupField: Heat/repair/shield crates around the arena (#9)
var time_left := 0.0
var countdown_left := 0.0
var kill_target := 10
var round_time := 180.0
var winner = null
var kill_log: Array = []   ## [{killer, victim, weapon, t}]
## ENTER starts the round from the menu. The front end (#32) turns this off while it shows the
## car select, so ENTER there confirms a car instead of skipping straight to the countdown.
var menu_enter_starts := true

var _clock := 0.0
var _enter_was := false
var _r_was := false
var _spawn_points: Array[Vector3] = []
## The loaded MapDef (spawns, pads, zones, bounds). Set from MapRegistry when not given.
var map: MapDef = null
## Mode id this loop implements; a map lists the modes it supports (MapDef.modes).
const MODE_ID := "deathmatch"


func _ready() -> void:
	add_to_group("explosion_listener")
	add_to_group("rocket_listener")
	kill_target = options.get("kill_target", 10)
	round_time = options.get("round_time", 180.0)
	if map == null:
		map = MapRegistry.active()
	if not map.supports(MODE_ID):
		push_warning("map '%s' does not list mode '%s'" % [map.id, MODE_ID])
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

	var n: int = options.get("bots", 4)
	for i in n:
		_spawn_bot(BOT_DEFS[i % BOT_DEFS.size()], i)

	hud = HUD.new()
	hud.name = "CombatHUD"
	hud.game = self
	main.add_child.call_deferred(hud)

	pickups = PICKUP_FIELD.new()
	main.add_child(pickups)

	if options.get("autostart", false):
		start_round()
	else:
		state = MENU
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
	c.color = def.color
	c.spawn_provider = _spawn_for
	car.add_child(c)
	var brain = BOT.new()
	brain.aggression = def.aggression
	brain.aim_skill = def.aim
	brain.reaction = def.reaction
	car.add_child(brain)
	_wire(c)
	bots.append(c)


func _wire(c) -> void:
	combatants.append(c)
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


## Respawn at the clear spawn point furthest from every living enemy, facing the centre.
func _spawn_for(who) -> Transform3D:
	var best := _spawn_points[randi() % _spawn_points.size()]
	var best_score := -INF
	for p in _spawn_points:
		if not _is_clear(p, who.car):
			continue
		var nearest := INF
		for c in combatants:
			if c == who or not c.alive:
				continue
			nearest = minf(nearest, p.distance_to(c.car.global_position))
		var score := nearest + randf() * 8.0
		if score > best_score:
			best_score = score
			best = p
	var to_c := -Vector3(best.x, 0, best.z).normalized()
	var yaw := atan2(-to_c.x, -to_c.z)
	return Transform3D(Basis(Vector3.UP, yaw + randf_range(-0.4, 0.4)), best)


func start_round() -> void:
	winner = null
	if cam and cam.has_method("end_kill_cam"):
		cam.end_kill_cam(true)
	kill_log.clear()
	if pickups:
		pickups.reset()
	time_left = round_time
	# Spread everyone over distinct spawn points.
	var pts := _spawn_points.duplicate()
	pts.shuffle()
	var k := 0
	for c in combatants:
		var p: Vector3 = pts[k % pts.size()]
		k += 1
		var to_c := -Vector3(p.x, 0, p.z).normalized()
		c.reset_for_round(Transform3D(Basis(Vector3.UP, atan2(-to_c.x, -to_c.z)), p))
	countdown_left = options.get("countdown", 3.0)
	if countdown_left > 0.0:
		state = COUNTDOWN
		_set_frozen(true, true)
	else:
		_begin_fight()


func _begin_fight() -> void:
	state = PLAYING
	_set_frozen(false, true)
	player.read_player_input = not options.get("player_autopilot", false)
	if hud:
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
	var enter := Input.is_physical_key_pressed(KEY_ENTER) or Input.is_physical_key_pressed(KEY_KP_ENTER)
	var rkey := Input.is_physical_key_pressed(KEY_R)
	var enter_pressed := enter and not _enter_was
	var r_pressed := rkey and not _r_was
	_enter_was = enter
	_r_was = rkey

	if state == MENU or state == ENDED:
		if enter_pressed and (state == ENDED or menu_enter_starts):
			start_round()
		return
	if state == COUNTDOWN:
		countdown_left -= delta
		if countdown_left <= 0.0:
			_begin_fight()
		return
	if state == PLAYING:
		if r_pressed and not options.get("player_autopilot", false):
			start_round()
			return
		time_left -= delta
		for c in combatants:
			BOUNDS.clamp_body(c.car)
		if time_left <= 0.0:
			_end_round()


func _end_round() -> void:
	state = ENDED
	var ranked := standings()
	winner = ranked[0] if ranked.size() > 0 else null
	for c in combatants:
		c.want_mg = false
		c.want_rocket = false
		var brain = c.car.get_node_or_null("Brain")
		if brain:
			brain.enabled = false
		c.car.input_enabled = false
		c.respawn_enabled = true


func standings() -> Array:
	var arr := combatants.duplicate()
	arr.sort_custom(func(a, b):
		if a.kills != b.kills:
			return a.kills > b.kills
		return a.deaths < b.deaths)
	return arr


## Kill-cam (#18): the player's death frames the blast and the killer rather than the wreck.
func _on_respawned(who) -> void:
	if who == player and cam and cam.has_method("end_kill_cam"):
		cam.end_kill_cam(true)


func _on_died(victim, killer, weapon: String) -> void:
	if victim == player and cam and cam.has_method("start_kill_cam"):
		var kcar = killer.car if (killer != null and is_instance_valid(killer) and killer != victim) else null
		cam.start_kill_cam(victim.car.global_position, kcar)
	kill_log.append({"killer": killer, "victim": victim, "weapon": weapon, "t": _clock})
	if hud:
		hud.on_kill(victim, killer, weapon)
	if killer == player or victim == player:
		_hitstop(0.06)
	if state == PLAYING and killer != null and killer.kills >= kill_target:
		_end_round()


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


func _hitstop(secs: float) -> void:
	if not options.get("hitstop", true):
		return
	Engine.time_scale = 0.05
	get_tree().create_timer(secs, true, false, true).timeout.connect(func(): Engine.time_scale = 1.0)

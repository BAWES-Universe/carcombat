extends SceneTree
# Headless combat test (#3, #4, #8, AI, arena). Scripted, time-based, exit code = failures.
# Usage: godot --headless --path . -s tools/combat_test.gd
#
# Uses the empty sand belt between the container ring (r≈56) and the arena wall (r=98) at z=+75,
# so line of sight is clear and nothing but the two cars is involved.

const BOUNDS := preload("res://scripts/world/arena_bounds.gd")

var _scene
var _game
var _p        # player Combatant
var _b        # bot Combatant (brain disabled for the scripted phases)
var _phase := -1
var _t := 0.0
var _fails := 0
var _frames := 0
var _v0 := Vector3.ZERO
var _h0 := 0.0
var _max_dv := 0.0
var _recoil := 0.0
var _died_at := -1.0
var _death_pos := Vector3.ZERO
var _kills_seen := 0
var _heat_fighter := 0.0
var _heat_driver := 0.0
var _d0 := 0.0
var _d_min := 0.0
var _max_r := 0.0
var _hit_signals := 0
var _arc_ms := -1.0
var _total_t := 0.0
var _pickup_heat: Node3D
var _pickup_repair: Node3D
var _pickup_shield: Node3D

const A := Vector3(-15.0, 1.2, 75.0)
const B := Vector3(15.0, 1.2, 75.0)
const FACE_PX := -PI * 0.5     # yaw so -Z forward points at +X


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"bots": 1, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0, "seed": 20261211}
	root.add_child(_scene)
	print("COMBAT_TEST_START")


func _place(c, pos: Vector3, yaw: float) -> void:
	c.car.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	c.car.linear_velocity = Vector3.ZERO
	c.car.angular_velocity = Vector3.ZERO


func _next(p: int) -> void:
	_phase = p
	_t = 0.0


func _process(delta: float) -> bool:
	_frames += 1
	_total_t += delta
	if _total_t > 150.0:
		print("COMBAT_FAIL watchdog phase=", _phase)
		quit(99)
		return true
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		if _game == null or _game.bots.is_empty():
			return false
		_p = _game.player
		_b = _game.bots[0]
		_p.read_player_input = false
		_b.car.get_node("Brain").enabled = false
		_p.car.use_override = true
		_p.car.override_in = {"throttle": 0.0, "steer": 0.0, "handbrake": false}
		_place(_p, A, FACE_PX)
		_place(_b, B, FACE_PX)
		_b.hit_taken.connect(func(_i): _hit_signals += 1)
		_p.hit_taken.connect(func(_i):
			if _arc_ms < 0.0:
				_arc_ms = _t * 1000.0)
		_next(0)
		return false
	_t += delta
	var bcar: RigidBody3D = _b.car

	if _phase == 0 and _t > 1.0:
		# Settled. Machine gun burst at a stationary target 30 m ahead.
		_v0 = bcar.linear_velocity
		_h0 = _b.health
		_p.car.heat = 0.0
		_p.want_mg = true
		_next(1)
	elif _phase == 1:
		_max_dv = maxf(_max_dv, (bcar.linear_velocity - _v0).dot(Vector3.RIGHT))
		if _t > 0.6:
			_p.want_mg = false
			print("PHASE_MG hits=", _p.hits_landed, " shots=", _p.shots_fired, " target_hp=", "%.1f" % _b.health,
				" push_dv=", "%.2f" % _max_dv, " shooter_heat=", "%.1f" % _p.car.heat)
			_check("MG rounds hit and damage the target", _b.health < _h0 - 5.0 and _p.hits_landed > 2)
			_check("MG hits push the target (impulse, not a stat roll)", _max_dv > 0.05)
			_check("every hit goes through the shared Hit signal", _hit_signals >= _p.hits_landed)
			_check("landing MG hits earns Heat (#8)", _p.car.heat > 2.0)
			_place(_p, A, FACE_PX)
			_place(_b, B, FACE_PX)
			_next(2)
	elif _phase == 2 and _t > 0.8:
		_p.car.heat = 100.0
		_v0 = bcar.linear_velocity
		_max_dv = 0.0
		var heat_before: float = _p.car.heat
		var ok: bool = _p.fire_rocket()
		_check("rocket fires and spends Heat", ok and _p.car.heat < heat_before - 1.0)
		_next(3)
	elif _phase == 3:
		_max_dv = maxf(_max_dv, (bcar.linear_velocity - _v0).length())
		_recoil = maxf(_recoil, -_p.car.linear_velocity.dot(Vector3.RIGHT))
		if _t > 1.6:
			print("PHASE_ROCKET target_dv=", "%.2f" % _max_dv, " recoil=", "%.2f" % _recoil,
				" target_hp=", "%.1f" % _b.health)
			_check("rocket visibly displaces the target (dv > 3 m/s)", _max_dv > 3.0)
			_check("rocket recoils the shooter", _recoil > 0.5)
			_place(_p, A, FACE_PX)
			_place(_b, B, FACE_PX)
			_p.want_mg = true
			_next(4)
	elif _phase == 4:
		# Keep shooting until the target dies: a kill inside 30 s of engagement (#3).
		if _b.alive and _t > 0.4:
			# re-park the target so the stream keeps landing after pushes
			if bcar.global_position.distance_to(B) > 6.0:
				_place(_b, B, FACE_PX)
		if not _b.alive and _died_at < 0.0:
			_died_at = _t
			_death_pos = bcar.global_position
			_p.want_mg = false
			print("PHASE_KILL died_after_s=", "%.1f" % _t, " player_kills=", _p.kills, " bot_deaths=", _b.deaths)
			_check("a kill happens within 30 s of engagement", _t < 30.0)
			_check("kill credited to the shooter", _p.kills == 1 and _b.deaths == 1)
			_check("dead car loses control", bcar.input_enabled == false)
			_next(5)
		elif _t > 30.0:
			_check("a kill happens within 30 s of engagement", false)
			_next(5)
	elif _phase == 5 and _t > _b.respawn_delay + 0.6:
		print("PHASE_RESPAWN alive=", _b.alive, " hp=", _b.health, " pos=", bcar.global_position)
		_check("respawns after the delay with full health", _b.alive and _b.health >= _b.max_health)
		_check("respawn point is inside the arena", BOUNDS.contains(bcar.global_position))
		_check("respawn moved the car off its wreck", bcar.global_position.distance_to(_death_pos) > 5.0)
		# Hoarding test (#8): fighter (MG only) vs a driver going straight, never firing.
		_place(_p, A, FACE_PX)
		_place(_b, B, FACE_PX)
		_b.shield = 0.0
		_p.car.heat = 0.0
		_p.want_mg = true
		_next(6)
	elif _phase == 6:
		if bcar.global_position.distance_to(B) > 6.0:
			_place(_b, B, FACE_PX)
		if _b.health < 30.0:
			_b.health = 100.0   # keep the target alive for a fair 2 s sample
		if _t > 2.0:
			_heat_fighter = _p.car.heat
			_p.want_mg = false
			_place(_p, Vector3(-40.0, 1.2, 80.0), FACE_PX)
			_p.car.heat = 0.0
			_p.car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false}
			_next(7)
	elif _phase == 7 and _t > 2.0:
		_heat_driver = _p.car.heat
		print("PHASE_HOARD fighter_heat=", "%.1f" % _heat_fighter, " straight_driver_heat=", "%.1f" % _heat_driver)
		_check("fighting builds Heat faster than driving straight (#8)", _heat_fighter > _heat_driver + 5.0)
		# AI pursuit: bot brain on, player parked 60 m away.
		# Clear wrecks from earlier phases: a husk left in the pursuit lane made this check depend on
		# which way the bot happened to turn (pure luck of the RNG), not on the AI.
		for n in _scene.get_children():
			if n.name.begins_with("Husk"):
				n.queue_free()
		_p.car.override_in = {"throttle": 0.0, "steer": 0.0, "handbrake": false}
		_place(_p, Vector3(-30.0, 1.2, 70.0), 0.0)
		_place(_b, Vector3(30.0, 1.2, 70.0), FACE_PX)   # facing away: it has to turn round first
		# Pursuit must be measured with a bot that has no errand: full armour and Heat, so the
		# loot behaviour (#9) does not legitimately divert it away from the chase.
		_b.health = _b.max_health
		_b.car.heat = 100.0
		SpecialWeapons.of(_b).give("freeze")   # armed: an unarmed bot now detours for weapon pads (#23)
		_b.car.get_node("Brain").enabled = true
		_p.shield = 999.0
		# Sample the actual 60 m baseline at setup. On a loaded GPU a single
		# frame can exceed 50 ms and skip the entire observation window.
		_d0 = _b.car.global_position.distance_to(_p.car.global_position)
		_d_min = _d0
		_next(8)
	elif _phase == 8:
		_d_min = minf(_d_min, _b.car.global_position.distance_to(_p.car.global_position))
		if _frames % 20 == 0 and "--debug" in OS.get_cmdline_user_args():
			var br = _b.car.get_node("Brain")
			print("  ai t=%.1f pos=%s in=%s state=%s tgt=%s alive=%s ie=%s" % [_t, _b.car.global_position, _b.car.override_in, br.state, br.goal_target, _b.alive, _b.car.input_enabled])
		# Closest approach, not the distance at one instant: a bot that closed in and is now circling
		# for an angle (or backing out of a husk) has still pursued. Seeded match RNG (options.seed)
		# makes the turn-round direction repeatable; it used to be a coin flip per run.
		if _t > 8.0 or (_t > 2.0 and _d_min < _d0 - 15.0 and _b.shots_fired > 0):
			var d: float = _b.car.global_position.distance_to(_p.car.global_position)
			print("PHASE_AI start_dist=", "%.1f" % _d0, " closest=", "%.1f" % _d_min, " dist_now=", "%.1f" % d,
				" t=", "%.1f" % _t, " bot_state=", _b.car.get_node("Brain").state, " bot_shots=", _b.shots_fired)
			_check("AI turns round and closes on its target (>15 m within 8 s)", _d_min < _d0 - 15.0)
			_check("AI opens fire when it has a lock", _b.shots_fired > 0)
			_b.car.get_node("Brain").enabled = false
			_p.shield = 0.0
			# Containment: full throttle at the wall from the centre for 7 s.
			_place(_p, Vector3(60.0, 1.2, 0.0), FACE_PX)
			_p.car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false}
			_max_r = 0.0
			_next(9)
	elif _phase == 9:
		var pp: Vector3 = _p.car.global_position
		_max_r = maxf(_max_r, Vector2(pp.x, pp.z).length())
		if _t > 7.0:
			print("PHASE_WALL max_r=", "%.1f" % _max_r, " wall_r=", BOUNDS.RADIUS)
			_check("arena wall contains a car driven flat-out at it", _max_r < BOUNDS.RADIUS)
			# Pickups (#9): the field exists, is armed, and driving over one pays out.
			_p.car.override_in = {"throttle": 0.0, "steer": 0.0, "handbrake": false}
			if _game.pickups == null:
				_check("pickup field exists in a live round", false)
				print("COMBAT_DONE fails=", _fails)
				quit(_fails)
				return true
			_game.pickups.reset()
			_pickup_heat = _game.pickups.spawn_at("heat", Vector3(0.0, 0.0, 60.0))
			_pickup_repair = _game.pickups.spawn_at("repair", Vector3(12.0, 0.0, 60.0))
			_pickup_shield = _game.pickups.spawn_at("shield", Vector3(24.0, 0.0, 60.0))
			_check("pickup field arms every pad at round start", _game.pickups.ready_count() >= 8)
			_p.car.heat = 0.0
			_p.health = 40.0
			_place(_p, Vector3(0.0, 1.0, 60.0), 0.0)
			_next(10)
	elif _phase == 10 and _t > 0.6:
		var heat_after: float = _p.car.heat
		var hp_after: float = _p.health
		print("PHASE_PICKUP heat=", "%.1f" % heat_after, " hp=", "%.1f" % hp_after, " alive=", _p.alive)
		_check("driving over a Heat pickup pays Heat (ammo)", heat_after > 25.0)
		_check("pickup is consumed and goes on cooldown", _slot_ready("heat") == false)
		# Repair pad: same drive-over, restores armour.
		_place(_p, Vector3(12.0, 1.0, 60.0), 0.0)
		_next(11)
	elif _phase == 11 and _t > 0.4:
		print("PHASE_PICKUP_REPAIR hp=", "%.1f" % _p.health)
		_check("repair pickup restores armour", _p.health > 55.0)
		_place(_p, Vector3(24.0, 1.0, 60.0), 0.0)
		_next(12)
	elif _phase == 12 and _t > 0.4:
		print("PHASE_PICKUP_SHIELD shield=", "%.2f" % _p.shield)
		_check("shield pickup grants spawn protection", _p.shield > 2.0)
		# AI awareness: a hurt bot with a ready pad nearby wants it; a healthy one ignores it.
		# Fresh pad: the three spawn_at pads above are spent and still on cooldown.
		_game.pickups.spawn_at("heat", Vector3(0.0, 0.0, 55.0))
		_place(_b, Vector3(0.0, 1.0, 30.0), FACE_PX)
		_b.health = 40.0
		_b.car.heat = 0.0
		_b.car.get_node("Brain").enabled = false
		var wants: Dictionary = _b.car.get_node("Brain").call("_want_loot", 999.0)
		_b.health = 100.0
		_b.car.heat = 100.0
		# Arena v2 (#23): an unarmed bot legitimately wants a special-weapon pad, so "loaded"
		# now also means holding a special.
		SpecialWeapons.of(_b).give("homing")
		var ignores: Dictionary = _b.car.get_node("Brain").call("_want_loot", 999.0)
		print("PHASE_PICKUP_AI wants=", not wants.is_empty(), " ignores_when_healthy=", ignores.is_empty())
		_check("a hurt bot detours for a pickup", not wants.is_empty())
		_check("a healthy, loaded, armed bot does not detour for a pickup", ignores.is_empty())
		print("COMBAT_DONE fails=", _fails)
		quit(_fails)
		return true
	return false


func _slot_ready(kind: String) -> bool:
	var node := _pickup_node(kind)
	for s in _game.pickups.slots:
		if s.node == node:
			return s.ready
	return true


func _pickup_node(kind: String) -> Node3D:
	if kind == "heat":
		return _pickup_heat
	if kind == "repair":
		return _pickup_repair
	return _pickup_shield


func _check(label: String, ok: bool) -> void:
	if ok:
		print("  PASS ", label)
	else:
		print("  FAIL ", label)
		_fails += 1

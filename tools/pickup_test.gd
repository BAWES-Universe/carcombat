extends SceneTree
# Headless pickup + special-weapon test (#23). Scripted, time-based, exit code = failures.
# Usage: godot --headless --path . -s tools/pickup_test.gd
#
# Covers: fixed pads armed at round start (power missile on the Crown), weapon grant, ammo use,
# each special's effect (homing, power, napalm burn, mine, freeze), cycling, the re-arm timer,
# specials lost on death, need-weighted bot looting, and a bot driving up a ramp to the Crown.
# Scripted duels use the open south floor (z ~ 64-76), clear of cover.

const FACE_PX := -PI * 0.5     # yaw so -Z forward points at +X
const FACE_NX := PI * 0.5      # forward points at -X

var _scene
var _game
var _p
var _b
var _phase := -1
var _t := 0.0
var _total := 0.0
var _fails := 0
var _hits: Array = []          ## [weapon, amount] taken by the bot
var _h0 := 0.0
var _slot: Dictionary = {}
var _mine_pos := Vector3.ZERO


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"bots": 1, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0}
	root.add_child(_scene)
	print("PICKUP_TEST_START")


func _place(c, pos: Vector3, yaw: float) -> void:
	c.car.global_transform = Transform3D(Basis(Vector3.UP, yaw), pos)
	c.car.linear_velocity = Vector3.ZERO
	c.car.angular_velocity = Vector3.ZERO


func _next(p: int) -> void:
	_phase = p
	_t = 0.0


func _check(label: String, ok: bool) -> void:
	print("  PASS " if ok else "  FAIL ", label)
	if not ok:
		_fails += 1


func _hit_amount(weapon: String) -> float:
	var s := 0.0
	for h in _hits:
		if h[0] == weapon:
			s += h[1]
	return s


func _hit_count(weapon: String) -> int:
	var n := 0
	for h in _hits:
		if h[0] == weapon:
			n += 1
	return n


func _duel(dist: float) -> void:
	# Player at x=-dist/2 facing +X, bot dead ahead, both parked, bot fresh and unshielded.
	_place(_p, Vector3(-dist * 0.5, 1.0, 70.0), FACE_PX)
	_place(_b, Vector3(dist * 0.5, 1.0, 70.0), FACE_PX)
	_b.health = _b.max_health
	_b.shield = 0.0
	_p.shield = 999.0
	_hits.clear()


func _sp(c) -> SpecialWeapons:
	return SpecialWeapons.of(c)


func _slot_of(node: Node3D) -> Dictionary:
	for s in _game.pickups.slots:
		if s.node == node:
			return s
	return {}


func _process(delta: float) -> bool:
	_total += delta
	_t += delta
	if _total > 120.0:
		print("PICKUP_FAIL watchdog phase=", _phase)
		quit(99)
		return true
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		if _game == null or _game.bots.is_empty() or _game.pickups == null:
			return false
		_p = _game.player
		_b = _game.bots[0]
		_p.read_player_input = false
		_p.car.use_override = true
		_b.car.get_node("Brain").enabled = false
		_b.hit_taken.connect(func(info): _hits.append([info.get("weapon", ""), float(info.get("amount", 0.0))]))
		_next(0)
		return false

	if _phase == 0 and _t > 0.3:
		var f = _game.pickups
		_check("every fixed pad is placed (%d)" % Junkyard.PICKUP_SPOTS.size(), f.slots.size() >= Junkyard.PICKUP_SPOTS.size())
		_check("all pads armed at round start", f.ready_count() == f.slots.size())
		var crown := {}
		for s in f.slots:
			if s.kind == "power":
				crown = s
		_check("power missile pad sits on top of the Crown", not crown.is_empty() and crown.position.y > 2.0
			and Vector2(crown.position.x, crown.position.z).length() < 1.0)
		var kinds := {}
		for s in f.slots:
			kinds[s.kind] = true
		_check("pads cover every special + power-up kind", kinds.size() == f.KINDS.size())
		# Weapon grant: drive-over a homing pad.
		_slot = _slot_of(f.spawn_at("homing", Vector3(-20.0, 0.0, 64.0)))
		_place(_p, Vector3(-20.0, 1.0, 64.0), FACE_PX)
		_next(1)
	elif _phase == 1 and _t > 0.4:
		var sp = _p.car.get_node_or_null("Specials")
		_check("weapon pad grants a special (homing x4)", sp != null and sp.count("homing") == 4 and sp.current == "homing")
		_check("weapon pad is consumed and shows a countdown", not _slot.ready and _slot.node.get_node("Timer").visible
			and not _slot.node.get_node("Icon").visible)
		var left: float = _slot.ready_at - _game.pickups._clock
		_check("re-arm timer uses the kind's respawn (homing 14 s)", left > 12.5 and left <= 14.0)
		# Drive off, then fast-forward the field clock: the pad must re-arm on its own.
		_place(_p, Vector3(-40.0, 1.0, 64.0), FACE_PX)
		_game.pickups._clock += 14.0
		_next(21)
	elif _phase == 21 and _t > 0.2:
		_check("pad re-arms when its timer runs out", _slot.ready and _slot.node.get_node("Icon").visible
			and not _slot.node.get_node("Timer").visible)
		_place(_p, Vector3(-20.0, 1.0, 64.0), FACE_PX)
		_next(22)
	elif _phase == 22 and _t > 0.4:
		_check("driving over it again with ammo below cap tops up (4 -> 8)", _sp(_p).count("homing") == 8)
		# Homing: fire at a bot offset to the side; it must curve in and hit.
		_duel(40.0)
		_b.car.global_position = Vector3(20.0, 1.0, 76.0)
		var sp := _sp(_p)
		sp.ammo["homing"] = 4
		sp.select("homing")
		_check("homing fires", sp.fire())
		_check("ammo is spent (4 -> 3)", sp.count("homing") == 3)
		_next(3)
	elif _phase == 3 and _t > 2.5:
		print("PHASE_HOMING hits=", _hit_count("HOMING"), " dmg=", "%.1f" % _hit_amount("HOMING"))
		_check("homing missile curves onto an off-axis target and hurts it", _hit_amount("HOMING") > 8.0)
		_duel(36.0)
		var sp := _sp(_p)
		sp.give("power")
		_check("picking up the power missile puts it on the trigger", sp.current == "power")
		_check("power missile fires", sp.fire())
		_check("power missile has one round (gone after firing)", sp.count("power") == 0)
		_next(4)
	elif _phase == 4 and _t > 2.5:
		print("PHASE_POWER dmg=", "%.1f" % _hit_amount("POWER"), " bot_hp=", "%.1f" % _b.health, " alive=", _b.alive)
		_check("power missile hits for big damage (> 40)", _hit_amount("POWER") > 40.0 or not _b.alive)
		if not _b.alive:
			_b.respawn()
		_duel(26.0)
		var sp := _sp(_p)
		sp.give("napalm")
		sp.select("napalm")
		_check("napalm lobs", sp.fire())
		_next(5)
	elif _phase == 5 and _t > 3.0:
		print("PHASE_NAPALM hits=", _hit_count("NAPALM"), " dmg=", "%.1f" % _hit_amount("NAPALM"))
		_check("napalm splashes and the fire pool keeps burning (>= 4 hits)", _hit_count("NAPALM") >= 4)
		# Mines: drop one, drive off, then the bot rolls over it.
		_duel(30.0)
		var sp := _sp(_p)
		sp.give("mines")
		sp.select("mines")
		_check("mine drops", sp.fire())
		_mine_pos = _p.car.global_transform * Vector3(0.0, 0.0, 3.0)
		_place(_p, Vector3(-40.0, 1.0, 64.0), FACE_PX)
		_next(6)
	elif _phase == 6 and _t > 1.2:
		_check("mine does not go off with nobody near", _hit_count("MINE") == 0)
		_place(_b, Vector3(_mine_pos.x, 1.0, _mine_pos.z), FACE_PX)
		_next(61)
	elif _phase == 61 and _t > 0.8:
		print("PHASE_MINE dmg=", "%.1f" % _hit_amount("MINE"))
		_check("an enemy rolling over an armed mine sets it off", _hit_amount("MINE") > 10.0)
		if not _b.alive:
			_b.respawn()
		_duel(30.0)
		var sp := _sp(_p)
		sp.give("freeze")
		sp.select("freeze")
		_check("freeze fires", sp.fire())
		_next(7)
	elif _phase == 7 and _t > 0.8:
		var bsp = _b.car.get_node_or_null("Specials")
		print("PHASE_FREEZE stunned=", "%.2f" % _b.stunned, " input=", _b.car.input_enabled)
		_check("freeze bolt freezes the target (no driving)", _b.stunned > 0.5 and not _b.car.input_enabled)
		_b.want_mg = true
		_check("a frozen car cannot shoot", bsp != null and not bsp.fire())
		_next(71)
	elif _phase == 71 and _t > 2.7:
		_check("freeze wears off and control returns", _b.stunned == 0.0 and _b.car.input_enabled)
		_b.want_mg = false
		# Cycling.
		var sp := _sp(_p)
		sp.clear()
		sp.give("homing")
		sp.give("mines")
		var first: String = sp.current
		sp.cycle(1)
		var second: String = sp.current
		sp.cycle(1)
		_check("cycle steps through held specials and wraps", first != second and sp.current == first
			and sp.held_list().size() == 2)
		_check("ammo caps at 2x a pad (homing 4+4+4 -> 8)", sp.give("homing") == 4 and sp.give("homing") == 0
			and sp.count("homing") == 8)
		# Death costs your specials.
		_p.shield = 0.0
		_p.take_hit({"attacker": _b, "amount": 999.0, "weapon": "TEST"})
		_check("specials are lost on death", not sp.has_any())
		_next(8)
	elif _phase == 8 and _t > 2.6:
		if not _p.alive:
			_p.respawn()
		# Bot looting, need-weighted.
		var brain = _b.car.get_node("Brain")
		_sp(_b).clear()
		_b.health = 30.0
		_b.car.heat = 100.0
		_place(_b, Vector3(-48.0, 1.0, 40.0), FACE_PX)
		var want: Dictionary = brain.call("_want_loot", 999.0)
		_check("a badly hurt bot goes for repair", not want.is_empty() and want.kind == "repair")
		_b.health = 100.0
		_place(_b, Vector3(45.0, 1.0, 0.0), FACE_NX)
		want = brain.call("_want_loot", 999.0)
		_check("a healthy unarmed bot goes for a weapon", not want.is_empty() and SpecialWeapons.is_weapon(want.kind))
		# Live: brain on, it must actually drive over the homing pad 15 m ahead.
		_place(_p, Vector3(0.0, 1.0, -88.0), 0.0)
		_p.shield = 999.0
		_game.pickups.reset()
		brain.enabled = true
		_next(9)
	elif _phase == 9:
		var bsp = _b.car.get_node_or_null("Specials")
		if (bsp != null and bsp.has_any()) or _t > 6.0:
			print("PHASE_BOT_LOOT t=", "%.1f" % _t, " held=", bsp.held_list() if bsp else [])
			_check("a live bot drives over a weapon pad and arms itself", bsp != null and bsp.has_any())
			# Crown run: unarmed, healthy, south of the Crown -> must climb the ramp to the power missile.
			_sp(_b).clear()
			_game.pickups.reset()
			_b.health = 100.0
			_b.car.heat = 100.0
			_place(_b, Vector3(0.0, 1.0, 42.0), 0.0)
			_next(10)
	elif _phase == 10:
		var bsp = _b.car.get_node_or_null("Specials")
		var got: bool = bsp != null and bsp.count("power") > 0
		if got or _t > 12.0:
			print("PHASE_CROWN t=", "%.1f" % _t, " pos=", _b.car.global_position.snapped(Vector3(0.1, 0.1, 0.1)),
				" held=", bsp.held_list() if bsp else [])
			_check("a bot climbs the Crown ramp and takes the power missile", got)
			print("PICKUP_DONE fails=", _fails)
			quit(_fails)
			return true
	return false

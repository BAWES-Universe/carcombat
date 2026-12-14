extends SceneTree
# Network-readiness test (multiplayer plan step 2): CarInput sources, stable net ids, the
# MatchAuthority seam, the MatchState machine and the seeded match RNG. No network involved.
# Usage: godot --headless --path . -s tools/net_test.gd      Exit code = number of failed checks.

## Test authority: records proposals and only applies hits when `accept` is on.
class RecordingAuthority extends MatchAuthority:
	var hits := 0
	var kills := 0
	var pickups := 0
	var accept := false
	func is_networked() -> bool:
		return true
	func submit_hit(victim, info: Dictionary) -> void:
		hits += 1
		if accept:
			victim.apply_hit(info)
	func submit_kill(victim, killer, weapon: String) -> void:
		kills += 1
		super.submit_kill(victim, killer, weapon)
	func submit_pickup(field, slot: Dictionary, car) -> void:
		pickups += 1


## A completed SDK request can be read synchronously without a connection.
class CrossingSession extends NetSession:
	var poses := []
	var reply := "too far from the pad"
	func claim_pickup(_id: String) -> SpacetimeDBReducerCall:
		poses.append(_last_move_tick)
		var receipt := SpacetimeDBReducerCall.new()
		if reply == "pending":
			return receipt
		receipt.outcome = SpacetimeDBReducerCall.Outcome.ERROR
		receipt.error_message = reply
		return receipt


var _fails := 0
var _scene
var _game
var _phase := 0
var _t := 0.0
var _x0 := 0.0
var _remote: RemoteCarInput


func _check(label: String, ok: bool) -> void:
	print(("  PASS " if ok else "  FAIL ") + label)
	if not ok:
		_fails += 1


func _initialize() -> void:
	print("NET_TEST_START")
	var crossing := CrossingSession.new()
	crossing.claim_on_next_pose("power_4")
	for tick in [4, 7, 10]:
		crossing._after_pose(tick)
	_check("a stale drive-through pose retries exactly once after a newer move", crossing.poses == [4, 7])
	crossing.reply = "pad not ready"
	crossing.claim_on_next_pose("power_4")
	crossing._after_pose(13)
	crossing._after_pose(16)
	_check("a rival winning the pickup causes no retries", crossing.poses == [4, 7, 13])
	crossing.reply = "pending"
	crossing.claim_on_next_pose("power_4")
	for tick in [19, 22, 25]:
		crossing._after_pose(tick)
	_check("a loaded socket cannot delay a wing retry past the next pose", crossing.poses == [4, 7, 13, 19, 22])
	crossing.free()
	# MatchState
	var m := MatchState.new()
	_check("match starts in Lobby", m.state == MatchState.LOBBY)
	_check("Lobby -> Countdown -> Live -> Results is legal", m.go(MatchState.COUNTDOWN) and m.go(MatchState.LIVE) and m.go(MatchState.RESULTS))
	_check("Results -> Countdown (rematch) is legal", m.go(MatchState.COUNTDOWN))
	_check("GameMode phase names alias MatchState", GameMode.MENU == MatchState.LOBBY and GameMode.PLAYING == MatchState.LIVE and GameMode.ENDED == MatchState.RESULTS)
	# MatchRng
	MatchRng.reseed(4242)
	var a := [MatchRng.value(), MatchRng.frange(-3, 3), MatchRng.index(97)]
	MatchRng.reseed(4242)
	var b := [MatchRng.value(), MatchRng.frange(-3, 3), MatchRng.index(97)]
	_check("same seed, same sequence", a == b)
	MatchRng.reseed(4243)
	_check("different seed, different sequence", [MatchRng.value(), MatchRng.frange(-3, 3), MatchRng.index(97)] != a)
	var arr := range(20)
	MatchRng.reseed(7)
	MatchRng.shuffle(arr)
	var arr2 := range(20)
	MatchRng.reseed(7)
	MatchRng.shuffle(arr2)
	_check("seeded shuffle repeats and keeps every element", arr == arr2 and arr.duplicate().size() == 20 and arr != range(20))
	# NetIds
	_check("projectile id encodes its shooter", NetIds.shooter_of(NetIds.projectile_id(3, 17)) == 3)
	# Remote-car interpolation (OnlineMode.sample)
	var buf := [{"t": 1.0, "p": Vector3.ZERO, "q": Quaternion.IDENTITY, "v": Vector3(10, 0, 0)},
		{"t": 1.1, "p": Vector3(1, 0, 0), "q": Quaternion.IDENTITY, "v": Vector3(10, 0, 0)}]
	_check("interpolates between snapshots", OnlineMode.sample(buf, 1.05).origin.is_equal_approx(Vector3(0.5, 0, 0)))
	_check("extrapolates briefly with velocity", OnlineMode.sample(buf, 1.2).origin.is_equal_approx(Vector3(2, 0, 0)))
	_check("extrapolation is capped", OnlineMode.sample(buf, 5.0).origin.is_equal_approx(Vector3(1 + 10 * OnlineMode.EXTRAPOLATE_MAX_S, 0, 0)))
	_check("online mode registered", GameMode.MODES.has("online"))
	# GameMode factory
	var dm := GameMode.create("deathmatch")
	_check("GameMode.create('deathmatch') is a DeathmatchMode", dm is DeathmatchMode and dm.mode_id() == "deathmatch")
	dm.free()

	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"bots": 2, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0, "seed": 99}
	root.add_child(_scene)


func _process(delta: float) -> bool:
	_t += delta
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		if _game == null or _game.bots.size() < 2:
			return false
		_check("round is Live after autostart", _game.state == GameMode.PLAYING and _game.flow.state == MatchState.LIVE)
		_check("match seed comes from options", _game.match_seed == 99)
		var ids := []
		for c in _game.combatants:
			ids.append(c.net_id)
		_check("cars get net ids 1..n (player first)", ids == [1, 2, 3] and _game.player.net_id == 1)
		_check("net id registry resolves cars", NetIds.lookup(2) == _game.bots[0] and _game.combatant_by_net_id(3) == _game.bots[1])
		var pads: Array = _game.pickups.slots.map(func(s): return s.get("id", ""))
		_check("every pad has a stable id", pads.size() > 0 and not pads.has(""))
		for bt in _game.bots:
			bt.car.get_node("Brain").enabled = false
		# Remote input drives the same physics as everyone else.
		_remote = RemoteCarInput.new()
		var car = _game.player.car
		car.use_override = false
		car.input_source = _remote
		_game.player.read_player_input = false
		car.global_transform = Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(-20, 1.2, 75))
		car.linear_velocity = Vector3.ZERO
		_x0 = car.global_position.x
		_remote.push({"throttle": 1.0})
		_phase = 1
		_t = 0.0
		return false
	if _phase == 1 and _t > 1.5:
		var car = _game.player.car
		_check("RemoteCarInput drives the car (moved > 5 m)", car.global_position.x - _x0 > 5.0)
		_check("car reads its input through CarInput", car.active_input() == _remote)
		_remote.push({"throttle": 0.0})
		# Shots get stable ids.
		var p = _game.player
		p.car.heat = 100.0
		var before: int = p.shot_seq
		p.fire_rocket()
		var tagged := false
		for n in _scene.get_children():
			if n.get("shooter") == p and int(n.get("net_id")) == NetIds.projectile_id(1, before + 1):
				tagged = true
		_check("projectile carries shooter-derived net id", tagged)
		# Authority seam: a networked authority that refuses hits leaves health alone.
		var auth := RecordingAuthority.new()
		MatchAuthority.install(auth)
		var v = _game.bots[0]
		var hp: float = v.health
		v.take_hit({"attacker": p, "amount": 30.0, "weapon": "MG"})
		_check("hits go through MatchAuthority.submit_hit", auth.hits == 1)
		_check("a refused hit does no damage", v.health == hp)
		auth.accept = true
		v.take_hit({"attacker": p, "amount": 500.0, "weapon": "MG"})
		_check("an accepted hit applies and kills", not v.alive)
		_check("kill scored through MatchAuthority.submit_kill", auth.kills == 1 and p.kills == 1)
		_check("networked authority reports networked", MatchAuthority.current().is_networked())
		MatchAuthority.install(null)
		_check("install(null) restores the local authority", not MatchAuthority.current().is_networked())
		# State machine drives the round.
		_game._end_round()
		_check("round end moves to Results", _game.state == GameMode.ENDED)
		_game.start_round()
		_check("restart from Results goes Live (countdown 0)", _game.state == GameMode.PLAYING)
		print("NET_DONE fails=", _fails)
		quit(_fails)
		return true
	if _t > 30.0:
		print("NET_FAIL watchdog")
		quit(99)
		return true
	return false

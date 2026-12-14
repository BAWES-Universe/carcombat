extends SceneTree
## Disposable localhost carcombat server, no --fixed-fps.
## godot --headless --path . -s tools/fair_fight_online_smoke.gd -- --port=3000
## Three independent sockets. Stage pad routes and contacts through ordinary
## movement / claim / fire / hit reducers, then compare all subscriptions.
const RULES := CarcombatTypes.MatchState
var drivers: Array[NetSession] = []
var port := 3000
var tick := 0
var failures := 0
var impacts := []


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			port = int(arg.substr(7))
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1
	return ok


func _until(test: Callable, label: String) -> bool:
	var end := Time.get_ticks_msec() + 8000
	while not test.call() and Time.get_ticks_msec() < end:
		await process_frame
	return _check(test.call(), label)


func _pose(link: NetSession) -> Vector3:
	var row = link.car_state(link.mp_id)
	return Vector3(row.x, row.y, row.z)


func _stage(link: NetSession, goal: Vector3) -> bool:
	# A far-side Safat spawn can start nearly 300 m from the wing.
	var end := Time.get_ticks_msec() + 7000 + int(30.0 * _pose(link).distance_to(goal))
	while _pose(link).distance_to(goal) > 0.1 and Time.get_ticks_msec() < end:
		var p := _pose(link).move_toward(goal, 2.0)
		tick += 1
		link.client.reducers.update_car_state(link.match_id, p.x, p.y, p.z, 0, 0, 0, 1, 0, 0, 0, tick)
		await create_timer(0.05).timeout
	return _check(_pose(link).distance_to(goal) <= 0.1, "position confirmed for " + link.player_name)


func _fire(link: NetSession, target: NetSession, weapon: String, shot: int, expected := "") -> bool:
	var p := _pose(link)
	var d := p.direction_to(_pose(target))
	var call_result := link.client.reducers.fire_weapon(link.match_id, shot, weapon,
		p.x, p.y, p.z, d.x, d.y, d.z, Option.some(target.mp_id))
	await call_result.wait_for_response(3.0)
	var ok := call_result.is_ok() if expected.is_empty() else call_result.error_message == expected
	return _check(ok, "%s %s #%d %s" % [link.player_name, weapon, shot, call_result.error_message])


func _hit(link: NetSession, victim: NetSession, shot: int) -> bool:
	if not await _fire(link, victim, "freeze", shot):
		return false
	var count := impacts.size()
	await create_timer(_pose(link).distance_to(_pose(victim)) / SpecialOrdnance.FREEZE_SPEED).timeout
	link.report_hit(shot, victim.mp_id, 6.0)
	return await _until(func(): return impacts.size() == count + 1, "victim observed impact")


func _run() -> void:
	await _playtest("corniche", "FAIR_FIGHT_ONLINE")


func _playtest(arena: String, suite: String) -> void:
	for id in 3:
		var link := NetSession.new()
		link.host = "http://127.0.0.1:%d" % port
		link.one_time_token = true
		link.arena_id = arena
		link.create = id == 0
		link.player_name = ["NORTH", "SOUTH", "MARK"][id]
		if not link.create:
			link.requested_id = drivers[0].match_id
		root.add_child(link)
		drivers.append(link)
		if not await _until(func(): return link.match_state == RULES.Lobby and link.mp_id > 0, link.player_name + " connected"):
			quit(1)
			return
	for link in drivers:
		link.set_ready(true)
	if await _until(func(): return drivers.all(func(s): return s.match_state == RULES.Live), "three clients live"):
		await _exercise(drivers[0], drivers[1], drivers[2])
	for link in drivers:
		await link.leave(true)
	print(suite, "_DONE failures=", failures)
	quit(failures)


func _exercise(a: NetSession, b: NetSession, v: NetSession) -> void:
	var unlock := Time.get_ticks_msec() + 12400
	var pad_a := Vector3(0, 1, 22)
	var pad_b := Vector3(12, 1, -74)
	if not await _stage(a, pad_a) or not await _stage(b, pad_b) or not await _stage(v, Vector3(12, 1, -48)):
		return
	while Time.get_ticks_msec() < unlock:
		await process_frame
	a.claim_pickup("freeze_1")
	if not await _until(func(): return a.player(a.mp_id).ammo_freeze == 2, "first pad issued two bolts"):
		return
	var rearmed := Time.get_ticks_msec() + 18250
	if not await _stage(a, Vector3(58, 1, -24)):
		return
	a.claim_pickup("homing_1")
	if not await _until(func(): return a.player(a.mp_id).ammo_homing == 4, "homing collected for switch test"):
		return
	if not await _stage(a, pad_b + Vector3(2, 0, 0)):
		return
	var claim := a.client.reducers.claim_pickup(a.match_id, "freeze_2")
	await claim.wait_for_response(3.0)
	_check(claim.is_ok() and a.player(a.mp_id).ammo_freeze == 2, "full rack cannot hoard four bolts")
	b.claim_pickup("freeze_2")
	if not await _until(func(): return b.player(b.mp_id).ammo_freeze == 2, "second shooter can still claim that pad"):
		return
	v.damage_row.connect(func(row):
		if row.victim_mp == v.mp_id and row.weapon == "freeze":
			impacts.append(row.at))
	var hp: float = v.player(v.mp_id).health
	if not await _hit(a, v, 1):
		return
	var thaw: int = v.player(v.mp_id).frozen_until
	_check(abs(thaw - impacts[0] - 1_300_000) <= 1, "one 1.3 second hard stun")
	var duplicate := a.client.reducers.report_hit(a.match_id, 1, b.mp_id, 1.0)
	await duplicate.wait_for_response(3.0)
	_check(duplicate.error_message == "freeze bolt already spent", "same bolt cannot stun a second victim")
	await _fire(v, a, "mg", 10, "frozen")
	await create_timer(0.2).timeout
	await _fire(a, v, "homing", 2, "weapon cooling down")
	if not await _hit(b, v, 1):
		return
	_check(v.player(v.mp_id).frozen_until == thaw, "second attack cannot refresh the active stun")
	await create_timer(0.9).timeout
	await _fire(v, a, "mg", 11)
	if not await _hit(a, v, 3) or not await _hit(b, v, 2):
		return
	await _until(func(): return drivers.all(func(link):
		var row = link.player(v.mp_id)
		return row.frozen_until == thaw and row.health == hp - 24.0),
		"all three subscriptions agree on one stun and four damage events")
	print("THAW_US=", thaw - impacts[0], " IMPACTS_MS=", impacts.map(func(t): return (t - impacts[0]) / 1000))
	a.report_self_destruct()
	await _until(func(): return not a.player(a.mp_id).alive and a.player(a.mp_id).ammo_homing == 0,
		"a wreck drops the rack")

	# Spend a fresh bolt against a shield. It must disappear without taking
	# control or remaining available for a second report against another car.
	if not await _stage(v, pad_a) or not await _stage(b, Vector3(17, 6, -76)):
		return
	while Time.get_ticks_msec() < rearmed:
		await process_frame
	v.claim_pickup("freeze_1")
	if not await _until(func(): return v.player(v.mp_id).ammo_freeze == 2, "rearmed pad available for counterattack"):
		return
	b.claim_pickup("shield_1")
	if not await _until(func(): return b.player(b.mp_id).shield_until > b.car_state(b.mp_id).updated_at, "shield active"):
		return
	var armor: float = b.player(b.mp_id).health
	if not await _fire(v, b, "freeze", 20):
		return
	await create_timer(_pose(v).distance_to(_pose(b)) / SpecialOrdnance.FREEZE_SPEED).timeout
	var absorbed := v.client.reducers.report_hit(v.match_id, 20, b.mp_id, 6.0)
	await absorbed.wait_for_response(3.0)
	var retry := v.client.reducers.report_hit(v.match_id, 20, a.mp_id, 6.0)
	await retry.wait_for_response(3.0)
	_check(absorbed.is_ok() and v.player(b.mp_id).health == armor and v.player(b.mp_id).frozen_until == 0
		and retry.error_message == "freeze bolt already spent", "shield absorbs and consumes the bolt")

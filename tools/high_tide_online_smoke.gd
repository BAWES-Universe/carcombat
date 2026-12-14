extends "res://tools/gulf_online_smoke.gd"
## Run against disposable local carcombat with -- --port=3000 --pilot=hero.
## Independent identities. P1 routes the P2 rack via the guest socket.
## P1 stays in range. The third car drives out during the warning.
const DAMAGE := {"hero": 34, "police": 8, "toxic": 19, "desert": 14}
var variant := "hero"
var activations := 0
var unlocks := 0


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--pilot="):
			variant = arg.get_slice("=", 1)
	if not variant in CarRoster.ORDER:
		quit(2)
		return
	for id in 3:
		var link := NetSession.new()
		link.host = "http://127.0.0.1:%d" % port
		link.one_time_token = true
		link.arena_id = "safat"
		link.create = id == 0
		link.player_name = ["DANA", "JASSIM", "ALI"][id]
		if id > 0:
			link.requested_id = drivers[0].match_id
		root.add_child(link)
		drivers.append(link)
		if not await _until(func(): return link.match_state == RULES.Lobby and link.mp_id > 0, link.player_name):
			quit(1)
			return
	var guest := drivers[1]
	var wire := CarRoster.wire(variant, "NIGHT")
	guest.choose_car(wire)
	if await _until(func(): return drivers.all(func(l): return l.player(guest.mp_id) and l.player(guest.mp_id).car_variant == wire),
			"all three see the P2 finish"):
		for link in drivers:
			link.set_ready(true)
		if await _until(func(): return drivers.all(func(s): return s.match_state == RULES.Live), "three seats live"):
			await _exercise(drivers[0], guest, drivers[2])
	for link in drivers:
		await link.leave(true)
	print("HIGH_TIDE_DONE pilot=", variant, " failures=", failures)
	quit(failures)


func _state(link: NetSession) -> CarcombatSignatureState:
	return link.client.db.signature_state.first_by_mp_id(drivers[1].mp_id)


func _exercise(host: NetSession, guest: NetSession, rival: NetSession) -> void:
	var unlock := Time.get_ticks_msec() + 12300
	if not await _until(func(): return drivers.all(func(l): return _state(l) and _state(l).variant == variant),
			"cast identity derived from the driver's finish"):
		return
	var center := Vector3(0, 1, 0)
	if not await _stage(guest, center) or not await _stage(host, center + Vector3.BACK * 10) \
			or not await _stage(rival, center + Vector3.RIGHT * 12):
		return
	var stage := Node3D.new()
	root.add_child(stage)
	var first := _park(stage, host)
	var pilot := _park(stage, guest)
	var authority := NetworkAuthority.new(host, first)
	authority.guest = NetworkAuthority.new(guest, pilot)
	MatchAuthority.install(authority)
	var rack := SpecialWeapons.of(pilot)
	rack.signature_ready.connect(func(): unlocks += 1)
	rack.fired.connect(func(weapon):
		if weapon == "special":
			activations += 1)
	rack.sync_signature(_state(host), 0, true)
	host.signature_row.connect(func(row, snapshot):
		if is_instance_valid(rack) and row.mp_id == pilot.net_id:
			rack.sync_signature(row, int(Time.get_unix_time_from_system() * 1_000_000), snapshot))
	await _cast(rack, host, guest, rival, unlock)
	MatchAuthority.install(null)
	stage.queue_free()
	await process_frame


func _cast(rack: SpecialWeapons, host: NetSession, guest: NetSession, rival: NetSession, unlock: int) -> void:
	while Time.get_ticks_msec() < unlock:
		await process_frame
	var calls := guest.client.reducers
	var denied := calls.activate_signature(guest.match_id, 1)
	await denied.wait_for_response(3)
	_check(denied.error_message == "signature not ready", "reject unearned cast " + denied.error_message)
	guest.claim_pickup("power_2")
	if not await _until(func(): return drivers.all(func(l): return _state(l).charge == 25), "Power grants 25 on all three sockets"):
		return
	var full_hp: float = guest.player(guest.mp_id).health
	if not await _fire(guest, host, "power", 1) or not await _fire(host, guest, "rocket", 1):
		return
	await create_timer(.44).timeout
	host.report_hit(1, guest.mp_id, 35)
	guest.report_hit(1, host.mp_id, 42)
	if not await _until(func(): return drivers.all(func(l): return _state(l).charge == 65 and l.player(guest.mp_id).health == full_hp - 35) \
			and rack.count("special") == 1, "accepted damage unlocks exactly one charge"):
		return
	_check(unlocks == 1, "one unlock cue")
	await create_timer(.65).timeout
	var victim_hp: float = host.player(host.mp_id).health
	var pilot_hp: float = host.player(guest.mp_id).health
	var escape_hp: float = host.player(rival.mp_id).health
	rack.select("special")
	if not _check(rack.fire() and rack.awaiting_signature() and rack.count("special") == 1 \
			and not rack.fire(), "send via P2 with no early spend or duplicate"):
		return
	if not await _until(func(): return drivers.all(func(l): return _state(l).cast_seq == 1), "all observers saw commitment"):
		return
	var row := _state(host)
	_check(row.charge == 0 and activations == 1 and rack.count("special") == 0, "only acknowledgement spends it")
	if variant in DAMAGE:
		print("TIDE_WARNING_US ", row.resolves_at - row.cast_at)
		_check(row.pending and absi(row.resolves_at - row.cast_at - 650000) <= 1 and host.player(host.mp_id).health == victim_hp,
			"650 ms escape window before damage")
		if not await _stage(rival, Vector3(24, 1, 0)):
			return
		await _until(func(): return drivers.all(func(l): return not _state(l).pending and \
			l.player(host.mp_id).health == victim_hp - DAMAGE[variant] and l.player(rival.mp_id).health == escape_hp),
			"stationary car hit and moving car escaped on all three clients")
		if variant == "police":
			_check(host.player(host.mp_id).frozen_until >= row.resolves_at + 1100000, "server freeze")
	else:
		_check(not row.pending and host.player(guest.mp_id).shield_until > row.cast_at, "immediate guard")
	var healing := 19 if variant == "toxic" else (30 if variant == "scrap" else 0)
	_check(drivers.all(func(l): return l.player(guest.mp_id).health == pilot_hp + healing and _state(l).charge == 0),
		"no self-charge, correct recovery")
	var duplicate := calls.activate_signature(guest.match_id, 1)
	await duplicate.wait_for_response(3)
	_check(duplicate.error_message == "stale signature", "duplicate sequence rejected")
	rack.sync_signature(_state(host), row.resolves_at + 1000000, true)
	_check(activations == 1 and unlocks == 1, "snapshot does not repeat the cast or unlock")
	print("TIDE_CAST variant=", variant, " sequence=", row.cast_seq, " impact=", victim_hp - host.player(host.mp_id).health,
		" escape=", escape_hp - host.player(rival.mp_id).health, " restored=", host.player(guest.mp_id).health - pilot_hp)

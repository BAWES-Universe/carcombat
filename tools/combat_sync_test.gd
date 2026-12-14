extends SceneTree
## No login or sockets. Feed the real SDK row types through the same presentation
## handlers used by OnlineMode. NetworkAuthority retains ownership of health.
var failures := 0


class TestLink extends NetSession:
	var requests := []
	func activate_signature(seq: int) -> void:
		requests.append(seq)


class Meter extends Node:
	var hits := 0
	var rockets := 0
	func on_hit(_info):
		hits += 1
	func on_rocket(_source, _p):
		rockets += 1


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	print("PASS " if ok else "FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mode := OnlineMode.new()
	var session := TestLink.new()
	session.match_id = 7
	session.mp_id = 10
	session.match_state = CarcombatTypes.MatchState.Live
	mode.session = session
	mode.main = Node3D.new()
	root.add_child(mode.main)
	var meter := Meter.new()
	mode.hud = meter
	for seat in [10, 11]:
		var car := CarController.new()
		car.position = Vector3(seat, 1, 0)
		mode.main.add_child(car)
		var c := Combatant.new()
		c.net_id = seat
		car.add_child(c)
		mode.combatants.append(c)
	mode.player = mode.combatants[0]
	var other = mode.combatants[1]
	var rack := SpecialWeapons.of(mode.player)
	var row := CarcombatMatchPlayer.new()
	row.ammo_freeze = 4
	mode.sync_inventory(rack, row)
	_check(rack.count("freeze") == 2, "live pre-update rack respects the lower carry limit")
	row.ammo_freeze = 2
	_check(rack.current == "freeze", "first authoritative round arms the trigger")
	row.ammo_power = 1
	mode.sync_inventory(rack, row)
	_check(rack.current == "power", "new Power pickup auto-equips")
	rack.select("freeze")
	mode.sync_inventory(rack, row)
	_check(rack.current == "freeze", "unchanged server row preserves selection")
	row.ammo_freeze = 0
	mode.sync_inventory(rack, row)
	_check(rack.current == "power", "empty selection advances")
	row.ammo_power = 0
	mode.sync_inventory(rack, row)
	_check(rack.current == "" and not rack.has_any(), "empty inventory clears trigger")
	session.damage_row.connect(mode._on_damage_row)
	var hit := CarcombatDamageEvent.create(1, 7, Option.some(10), 11, "rocket", 24.0, 9)
	session.resyncing = true
	session._on_row(&"damage_event", hit, true)
	session.resyncing = false
	session._on_row(&"damage_event", hit, false)
	hit.match_id = 8
	session._on_row(&"damage_event", hit, true)
	_check(meter.hits == 0, "no replay, update or foreign-room hit echo")
	hit.match_id = 7
	session._on_row(&"damage_event", hit, true)
	_check(meter.hits == 1 and other.health == 100 and mode.player.car.heat == 0, "one accepted hit cue, no damage or rewards")
	mode.remotes[11] = other
	var shot := CarcombatFireEvent.new()
	shot.shooter_mp = 11
	shot.weapon = "power"
	shot.target_mp = Option.some(10)
	shot.dz = -1
	mode._on_fire_row(shot)
	var p := mode.main.get_child(-1) as Projectile
	_check(p and p.weapon_name == "POWER" and p.fx_scale > 2 and p.damage == 0 and p.splash_damage == 0, "remote power keeps its look only")
	_check(meter.rockets == 1 and p.target == mode.player, "incoming warning sees remote rocket")
	shot.weapon = "mg"
	mode._on_fire_row(shot)
	var round_fx := mode.main.get_child(-1) as Projectile
	_check(round_fx != null and round_fx.kind == Projectile.KIND_MG and round_fx.damage == 0
		and round_fx.has_node("Tracer") and round_fx.get_node("Tracer").scale.is_equal_approx(Vector3(0.60, 0.60, 3.2))
		and other.car.has_node("Muzzle") and meter.rockets == 1, "remote MG shows the short streak and flash without damage or missile warning")
	var authority := NetworkAuthority.new(session, mode.player)
	MatchAuthority.install(authority)
	authority._shot_weapon[21] = "power"
	authority._shot_weapon[22] = "mg"
	authority._mg_burst_id = 22
	session.fire_refused.emit(21, "power")
	_check(not authority._shot_weapon.has(21) and authority._shot_weapon.has(22), "refused shot no longer reports damage")
	session.fire_refused.emit(22, "mg")
	_check(authority._mg_burst_id == 0, "refused burst cannot swallow next trigger")
	var bolt := SpecialOrdnance.spawn(SpecialOrdnance.FREEZE, other, Vector3.ONE, Vector3.FORWARD)
	mode.main.add_child(bolt)
	bolt._freeze_hit(mode.player, mode.player.car.global_position)
	_check(rack.frozen == 0 and mode.player.car.input_enabled, "cosmetic freeze cannot seize online controls")
	row.id = session.mp_id
	row.alive = true
	row.health = 94
	row.frozen_until = mode._now_us() - 10
	mode._on_player_row(row)
	_check(rack.frozen == 0, "expired server freeze ignored")
	row.frozen_until = mode._now_us() + 1200000
	mode._on_player_row(row)
	_check(rack.frozen > 1.0 and rack.frozen <= 1.2 and not mode.player.car.input_enabled, "confirmed freeze uses remaining time")
	hit.weapon = "napalm"
	session._on_row(&"damage_event", hit, true)
	_check(other.car.has_node("BurnWake"), "confirmed napalm lights the victim")
	_signatures(mode, authority, session, other)
	MatchAuthority.install(null)
	mode.main.free()
	meter.free()
	session.free()
	mode.free()
	quit(failures)


func _signatures(mode: OnlineMode, authority: NetworkAuthority, link: TestLink, mate: Combatant) -> void:
	# Player two owns their own socket. Like a live split match, both
	# authoritative rows arrive once, through the primary subscription.
	var guest := TestLink.new()
	guest.match_id = link.match_id
	guest.mp_id = mate.net_id
	authority.guest = NetworkAuthority.new(guest, mate)
	mode.couch_session = guest
	mode.seats.assign([mode.player, mate])
	mode.remotes.erase(mate.net_id)
	mate.is_player = true
	var rack := SpecialWeapons.of(mate)
	var events := []
	rack.fired.connect(func(kind): events.append(kind))
	guest.signature_refused.connect(mode._on_signature_refused.bind(mate))
	link.signature_row.connect(mode._on_signature_row)
	var state := CarcombatSignatureState.create(mate.net_id, 8, 65, "raider", 2, 11, 1, 0, 0, 0, false)
	link._on_row(&"signature_state", state, false)
	_check(rack.count("special") == 0, "foreign-room signature ignored")
	state.match_id = link.match_id
	link._on_row(&"signature_state", state, false)
	var hp := mate.health
	mate.car.heat = 0
	_check(rack.fire() and guest.requests == [3] and link.requests.is_empty(), "P2 requests next cast on own connection")
	_check(not rack.fire() and rack.count("special") == 1 and events.is_empty() and mate.car.heat == 0,
		"duplicate trigger blocked, no speculative spend or reward")
	guest.signature_refused.emit(3)
	_check(rack.fire() and guest.requests == [3, 3], "retry after denial retains charge and sequence")
	state.cast_seq = 3
	state.cast_at = mode._now_us()
	state.resolves_at = state.cast_at
	state.charge = 0
	link._on_row(&"signature_state", state, false)
	_check(events == ["special"] and rack.count("special") == 0 and mate.car.heat == mate.car.heat_max
		and mate.health == hp and mate.shield == 0, "one confirmed Ghost Run, shield and HP remain server-owned")
	mate.car.heat = 0
	link._on_row(&"signature_state", state, false)
	state.cast_seq = 5
	link.signature_row.emit(state, true)
	_check(events == ["special"] and mate.car.heat == 0 and rack.cast_seq == 5, "no replay from extra updates or reconnect")
	state.cast_seq = 4
	state.charge = 65
	link._on_row(&"signature_state", state, false)
	_check(rack.count("special") == 0 and rack.cast_seq == 5, "stale ready row cannot roll back a cast")
	var primary := SpecialWeapons.of(mode.player)
	var pulse := CarcombatSignatureState.create(link.mp_id, link.match_id, 0, "hero", 1, 10, 1, 0,
		state.cast_at, state.cast_at + 650000, true)
	link._on_row(&"signature_state", pulse, false)
	pulse.pending = false
	link._on_row(&"signature_state", pulse, false)
	_check(primary.signature.origin == Vector3(10, 1, 0) and primary.signature.windup == 0.0
		and mate.health == hp, "replicated warning and impact never run local damage simulation")
	guest.free()

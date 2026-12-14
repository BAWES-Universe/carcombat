extends "res://tools/fair_fight_online_smoke.gd"
## Disposable local carcombat instance. Three SDK sessions on Safat, real time.
## godot --headless --path . -s tools/gulf_online_smoke.gd -- --port=3000
## Pose staging goes through update_car_state. A small client physics scene
## exercises the real pickup field, split ownership and shot / hit proposals.
const WING := Vector3(108, 11.57, 67)
const PAD := Vector3(-25, 1, 37)


func _run() -> void:
	await _playtest("safat", "GULF_ONLINE")


func _park(scene: Node3D, link: NetSession) -> Combatant:
	var car := CarController.new()
	car.freeze = true
	car.use_override = true
	car.position = _pose(link)
	scene.add_child(car)
	car.set_physics_process(false)  # Parked fixtures must not auto-recover away from their server poses.
	var driver := Combatant.new()
	driver.net_id = link.mp_id
	driver.is_player = link == drivers[0] or link == drivers[1]
	car.add_child(driver)
	return driver


func _exercise(host: NetSession, guest: NetSession, rival: NetSession) -> void:
	var unlock := Time.get_ticks_msec() + 12400
	if not await _stage(guest, Vector3(WING.x, 0.9, WING.z)) or not await _stage(host, PAD):
		return
	var victim := PAD + Vector3.FORWARD * 30.0
	if not await _stage(rival, victim):
		return
	while Time.get_ticks_msec() < unlock:
		await process_frame
	for y in [0.9, 18.0]:
		if not await _stage(guest, Vector3(WING.x, y, WING.z)):
			return
		var denied := guest.client.reducers.claim_pickup(guest.match_id, "power_4")
		await denied.wait_for_response(3.0)
		_check(denied.error_message == "too far from the pad", "server rejects wing claim at y=%.1f" % y)
	if not await _stage(guest, WING + Vector3(0, 4.5, -5.75)):
		return
	MapRegistry.current = MapRegistry.get_def("safat")
	var scene := Node3D.new()
	root.add_child(scene)
	# Napalm requires an actual surface beneath its point of impact.
	var runway := StaticBody3D.new()
	var ground := CollisionShape3D.new()
	ground.shape = WorldBoundaryShape3D.new()
	runway.add_child(ground)
	scene.add_child(runway)
	var shooter := _park(scene, host)
	var pilot := _park(scene, guest)
	var target := _park(scene, rival)
	var authority := NetworkAuthority.new(host, shooter)
	authority.guest = NetworkAuthority.new(guest, pilot)
	MatchAuthority.install(authority)
	var field := PickupField.new()
	scene.add_child(field)
	# Fly through at 54 m/s with the server one pose behind. The entry
	# frame's stale pose is outside the server's horizontal allowance.
	var start := pilot.car.global_position
	# Replay the last tick on the first crossing to force a silently dropped
	# movement, as when network jitter bunches two poses inside the 30 ms gate.
	var stale_tick := int(guest.car_state(guest.mp_id).client_tick)
	for frame in range(1, 16):
		await physics_frame
		pilot.car.global_position = start + Vector3.BACK * (frame * 0.9)
		pilot.car.linear_velocity = Vector3.BACK * 54.0
		if frame >= 4 and frame % 3 == 1:
			tick += 1
			guest.send_car(pilot.car, stale_tick if frame == 4 else tick)
	pilot.car.linear_velocity = Vector3.ZERO
	var loaded := await _until(func(): return drivers.all(func(link):
		return link.player(host.mp_id).ammo_napalm == 3 and link.player(host.mp_id).ammo_power == 0),
		"P1 gets napalm, no wing ammo")
	if await _until(func(): return drivers.all(func(link): return link.player(guest.mp_id).ammo_power == 1),
		"P2 clears wing at 54 m/s despite a dropped pose, all subscriptions agree"):
		var duplicate := guest.client.reducers.claim_pickup(guest.match_id, "power_4")
		await duplicate.wait_for_response(3.0)
		_check(duplicate.error_message == "pad not ready", "wing pickup goes on cooldown")
	field.queue_free()
	if loaded:
		await _burn(host, guest, rival, shooter, pilot, target)
	MatchAuthority.install(null)
	scene.queue_free()
	await process_frame


func _burn(host: NetSession, guest: NetSession, rival: NetSession,
		shooter: Combatant, pilot: Combatant, target: Combatant) -> void:
	var destination := target.car.global_position + Vector3.BACK * 4.5
	if not await _stage(guest, destination + Vector3.LEFT * 12.0):
		return
	pilot.car.global_position = _pose(guest)
	guest.car_row.connect(func(row):
		if row.mp_id == guest.mp_id and is_instance_valid(pilot):
			pilot.car.global_position = Vector3(row.x, row.y, row.z))
	var hp: float = rival.player(rival.mp_id).health
	var crossing_hp: float = guest.player(guest.mp_id).health
	rival.damage_row.connect(func(row):
		if row.weapon == "napalm" and row.victim_mp == rival.mp_id:
			impacts.append(row))
	var rack := SpecialWeapons.of(shooter)
	OnlineMode.sync_inventory(rack, host.player(host.mp_id))
	await physics_frame
	shooter.target = target
	if not _check(rack.fire(), "fire the pickup from the synchronized rack"):
		return
	var shot := get_first_node_in_group("napalm_flight") as SpecialOrdnance
	if not _check(shot != null, "napalm launched"):
		return
	var speed := shot.velocity.length()
	_check(is_equal_approx(speed, 54.0), "54 m/s napalm launch")
	if not await _until(func(): return not impacts.is_empty(), "rival sees the direct hit"):
		return
	var pool := get_first_node_in_group("round_ordnance") as SpecialOrdnance
	_check(pool and pool.kind == SpecialOrdnance.FIRE_POOL, "fire burns on the runway after impact")
	if not await _stage(guest, destination + Vector3.RIGHT * 12.0):
		return
	await _until(func(): return get_node_count_in_group("round_ordnance") == 0, "pool expires")
	await create_timer(0.2).timeout
	_check(host.hits_ok > impacts.size() and host.hits_rejected + host.hits_raced + host.hits_lost == 0,
		"all shot reports accepted, including the drive-through")
	var burn: float = rival.player(rival.mp_id).health
	var cross: float = guest.player(guest.mp_id).health
	var dealt := hp - burn
	var drive_through := crossing_hp - cross
	_check(dealt > 45.0 and dealt <= 57.0 and impacts.size() > 1,
		"parked rival takes splash plus burn inside one shot budget")
	_check(drive_through >= 14.0 and drive_through <= 23.0,
		"brief crossing ignites once and stops beyond the pool")
	await _until(func(): return drivers.all(func(link):
		return link.player(host.mp_id).ammo_napalm == 2 and link.player(rival.mp_id).health == burn \
			and link.player(guest.mp_id).health == cross),
		"all three subscriptions agree on damage and one spent charge")
	print("GULF_HITS speed=%.2f count=%d parked=%.2f crossing=%.2f" % [speed, impacts.size(), dealt, drive_through])
	await _spill(host, guest, rival)


## A second shot probes server validation directly. A pool at the foot of a
## 12 m drop lies outside the former aim cone. A car well off the flight path
## can be inside that cone and must take no damage.
func _spill(host: NetSession, guest: NetSession, rival: NetSession) -> void:
	var origin := PAD + Vector3.UP * 12.0
	var landing := PAD + Vector3.FORWARD * 68.0
	if not await _stage(host, origin) or not await _stage(rival, landing) \
			or not await _stage(guest, landing + Vector3(22, 24, 0)):
		return
	var hp: float = rival.player(rival.mp_id).health
	var side_hp: float = guest.player(guest.mp_id).health
	var calls := host.client.reducers
	var launch := calls.fire_weapon(host.match_id, 2, "napalm",
		origin.x, origin.y, origin.z, 0, 0.45, -1, Option.none())
	await launch.wait_for_response(3.0)
	if not _check(launch.is_ok(), "second napalm shot accepted"):
		return
	var early := calls.report_hit(host.match_id, 2, rival.mp_id, 2.5)
	await early.wait_for_response(3.0)
	_check(early.error_message.begins_with("hit rejected: OffLine"), "no burn before flight time")
	await create_timer(1.5).timeout
	var wide := calls.report_hit(host.match_id, 2, guest.mp_id, 2.5)
	await wide.wait_for_response(3.0)
	_check(wide.error_message.begins_with("hit rejected: OffLine"), "no burn 22 m to the side")
	var late := calls.report_hit(host.match_id, 2, rival.mp_id, 2.5)
	await late.wait_for_response(3.0)
	if _check(late.is_ok(), "downhill spill accepted"):
		await _until(func(): return drivers.all(func(link):
			return link.player(rival.mp_id).health == hp - 2.5 and link.player(guest.mp_id).health == side_hp),
			"all three seats see exactly one downhill tick")
	var ignition := calls.report_hit(host.match_id, 2, rival.mp_id, 14.0)
	await ignition.wait_for_response(3.0)
	_check(ignition.is_ok(), "first exposure can ignite after splash")
	var repeat := calls.report_hit(host.match_id, 2, rival.mp_id, 14.0)
	await repeat.wait_for_response(3.0)
	_check(repeat.error_message == "invalid oil exposure", "second ignition is rejected")
	await _until(func(): return drivers.all(func(link):
		return link.player(rival.mp_id).health == hp - 16.5),
		"one ignition on all seats, duplicate claim did not count")

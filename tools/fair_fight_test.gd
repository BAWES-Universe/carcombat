extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/fair_fight_test.gd
## Real combatants, held ammo, projectiles and per-seat HUD instruments.
const RACK := preload("res://scripts/ui/weapon_rack.gd")
var scene := Node3D.new()
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _driver(at: Vector3) -> Combatant:
	var car := CarController.new()
	car.freeze = true
	car.use_override = true
	car.position = at
	scene.add_child(car)
	var driver := Combatant.new()
	car.add_child(driver)
	return driver


func _bolt(shooter: Combatant, victim: Combatant) -> void:
	var bolt := SpecialOrdnance.spawn(SpecialOrdnance.FREEZE, shooter, shooter.car.position, Vector3.FORWARD, victim)
	scene.add_child(bolt)
	bolt._freeze_hit(victim, victim.car.position)


func _run() -> void:
	root.add_child(scene)
	var a := _driver(Vector3(0, 0, 30))
	var b := _driver(Vector3(20, 0, 30))
	var v := _driver(Vector3.ZERO)
	var ammo := SpecialWeapons.of(a)
	var victim := SpecialWeapons.of(v)
	var caps := {"freeze": 2, "homing": 8, "power": 1, "napalm": 3, "mines": 3}
	for kind in caps:
		_check(ammo.give(kind, 99) == caps[kind] and ammo.give(kind) == 0, kind + " carry limit leaves a full pad armed")
	ammo.ammo["freeze"] = 1
	_check(ammo.give("freeze") == 1 and ammo.count("freeze") == 2, "partly spent racks get only what fits")
	v.shield = 1.0
	_bolt(a, v)
	v.shield = 0.0
	a.team = 1
	v.team = 1
	_bolt(a, v)
	v.ceasefire = true
	_bolt(b, v)
	v.ceasefire = false
	a.team = 2
	_check(v.health == 100 and victim.freeze_guard == 0 and v.car.input_enabled, "shield, ally and rollout prevent damage and ice")
	var hud := RACK.new()
	var attacker_hud := RACK.new()
	a.target = v
	ammo.select("freeze")
	_bolt(a, v)
	hud.update(v, 0.0)
	attacker_hud.update(a, 0.0)
	_check(is_equal_approx(v.stunned, 1.3) and not v.car.input_enabled and not hud.mg_available and hud.ice_label == "THAW IN",
		"first bolt locks steering and the MG for 1.3 seconds")
	_check(attacker_hud.ice_label == "FOE STUN IMMUNE" and attacker_hud.state == "READY",
		"opponent sees the lockout with a usable trigger")
	victim._physics_process(1.0)
	_bolt(b, v)
	_check(is_equal_approx(v.stunned, 0.3) and not victim.apply_freeze(1.15), "another driver and Whiteout cannot extend the stun")
	victim._physics_process(0.31)
	hud.update(v, 0.0)
	_check(v.car.input_enabled and hud.mg_available and hud.ice_label == "STUN IMMUNE" and hud.ice_time > 4.4,
		"steering and MG recover with visible stun protection")
	victim._physics_process(0.69)
	_bolt(a, v)
	victim._physics_process(1.0)
	_bolt(b, v)
	_check(v.stunned == 0.0 and v.health == 76.0 and is_equal_approx(victim.freeze_guard, 2.8),
		"four bolts in three seconds still only stun once and deal 24 total chip damage")
	victim._physics_process(2.79)
	_check(not victim.apply_freeze(1.15), "Whiteout also respects the final ten milliseconds")
	victim._physics_process(0.02)
	_check(victim.apply_freeze(1.15) and not victim.apply_freeze(1.3), "a fresh Whiteout can start a new window but bolts cannot chain")
	victim.reset_for_round()
	_check(v.stunned == 0 and victim.freeze_guard == 0 and v.car.input_enabled, "fresh rounds clear both timers")
	victim.sync_freeze(10_000_000, 9_000_000)
	victim._physics_process(0.7)
	victim.sync_freeze(10_000_000, 9_000_000)
	_check(is_equal_approx(v.stunned, 0.3), "server duplicate cannot restart freeze")
	victim.sync_freeze(10_000_000, 11_000_000)
	_check(v.stunned == 0.0 and is_equal_approx(victim.freeze_guard, 3.5), "a server correction releases controls during protection")
	var late := SpecialWeapons.of(b)
	late.sync_freeze(10_000_000, 11_000_000)
	_check(late.frozen == 0 and late.freeze_guard == victim.freeze_guard, "late observer sees only the remaining protection")
	late.sync_freeze(0, 11_500_000)
	_check(late.freeze_guard == 0, "server respawn drops old immunity")
	victim.reset_for_round()
	var warning := TargetReticle.new(v)
	var other := TargetReticle.new(b)
	var missed := SpecialOrdnance.spawn(SpecialOrdnance.FREEZE, a, Vector3(8, 0, 0), Vector3.FORWARD * 85, v)
	scene.add_child(missed)
	missed.position = Vector3(0, 0, 35)
	_check(warning.incoming_ice() == missed and not other.incoming_ice(), "only the targeted seat sees the incoming ice cue")
	v.shield = 1.0
	_check(not warning.incoming_ice(), "a shield lasting through contact suppresses the warning")
	v.shield = 0.0
	missed.position = Vector3(8, 0, 0)
	missed._home(0.1)
	_check(missed.target == null and missed.velocity == Vector3.FORWARD * 85 and not warning.incoming_ice(),
		"a cross dodge breaks Freeze tracking without changing speed")
	missed.queue_free()
	await _cover(v, a)
	_pads(a, b)
	scene.queue_free()
	await process_frame
	await process_frame
	print("FAIR_FIGHT_DONE failures=", failures)
	quit(failures)


func _pads(a: Combatant, b: Combatant) -> void:
	var field := PickupField.new()
	scene.add_child(field)
	var p := Vector3(0, 0, 400)
	var q := Vector3(0, 0, 800)
	var one := field.spawn_at("freeze", p)
	var two := field.spawn_at("freeze", q)
	var three := field.spawn_at("freeze", Vector3(0, 0, 1200))
	var cam_a := Camera3D.new()
	var cam_b := Camera3D.new()
	scene.add_child(cam_a)
	scene.add_child(cam_b)
	cam_a.position = p
	cam_b.position = q
	field.set_sight(0, cam_a, a)
	field.set_sight(1, cam_b, b)
	field._update_visible()
	_check(one.visible and two.visible and not three.visible, "large-map pad visibility includes both seats")
	a.car.position = p + Vector3.LEFT * 1.5
	b.car.position = p + Vector3.RIGHT * 1.5
	field._physics_process(0.1)
	_check(SpecialWeapons.of(a).count("freeze") == 2 and SpecialWeapons.of(b).count("freeze") == 2,
		"the full driver cannot block another car overlapping the pad")


func _cover(v: Combatant, attacker: Combatant) -> void:
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 5, 0.25)
	collider.shape = box
	wall.add_child(collider)
	scene.add_child(wall)
	wall.position.z = 1.5
	await physics_frame
	await physics_frame
	var at := Vector3(0, 0.4, 3)
	var before := v.health
	var mine := SpecialOrdnance.spawn(SpecialOrdnance.MINE, attacker, at, Vector3.ZERO)
	scene.add_child(mine)
	mine._physics_process(0.81)
	_check(not mine.is_queued_for_deletion(), "a nearby driver behind cover cannot trigger a mine")
	mine._detonate(null)
	var rocket := Projectile.new()
	rocket.setup(Projectile.KIND_ROCKET, attacker, at, Vector3.FORWARD * 52.0)
	scene.add_child(rocket)
	rocket._explode(at, null, Vector3.UP)
	_check(not v.exposed_to(at) and v.health == before, "solid cover blocks mine and missile splash")
	var pool := SpecialOrdnance.spawn(SpecialOrdnance.FIRE_POOL, attacker, at, Vector3.ZERO)
	scene.add_child(pool)
	pool._physics_process(0.25)
	_check(v.health == before, "cover stops a pool burning through a wall")
	wall.queue_free()
	await physics_frame
	await physics_frame
	pool._physics_process(0.25)
	_check(v.exposed_to(at) and v.health < before, "destroying cover opens the damage lane")

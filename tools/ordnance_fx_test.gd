extends SceneTree
## godot --headless --fixed-fps 60 --path . -s tools/ordnance_fx_test.gd
## Test the actual car, its overlays, and both local and remote special skins.
const WAKE := preload("res://scripts/fx/missile_wake.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	print("  PASS " if ok else "  FAIL ", text)
	if not ok:
		failures += 1


func _run() -> void:
	# Stationary cars 30 m apart, 60 Hz. A skin change must not move the
	# hit tick, change the health cost, or leave a second live projectile.
	await _flight("rocket", 52.0, 32, 44.1)
	await _flight("homing", 46.0, 34, 23.9)
	await _flight("power", 34.0, 45, 67.5)
	await _mg()
	await _napalm()
	await _crossing()
	var scene := Node3D.new()
	root.add_child(scene)
	var car := CarController.new()
	car.freeze = true
	car.use_override = true
	scene.add_child(car)
	var combat := Combatant.new()
	combat.is_player = true
	car.add_child(combat)
	var rack := SpecialWeapons.of(combat)
	rack.apply_freeze(0.2)
	var coat = rack._ice
	_check(coat != null and not coat._parts.is_empty(), "frost wraps the actual model")
	var parts: Array = coat._parts.duplicate()
	var growth: float = coat._coat.get_shader_parameter("growth")
	for i in 6:
		await physics_frame
	_check(coat._coat.get_shader_parameter("growth") > growth, "crystals grow over time")
	var left := rack.frozen
	_check(not rack.apply_freeze(0.35) and rack._ice == coat and rack.frozen == left,
		"re-freeze cannot refresh the coat or extend a stun")
	for i in 27:
		await physics_frame
	await process_frame
	_check(not is_instance_valid(coat) and rack.frozen == 0 and car.input_enabled,
		"thaw releases ice and steering")
	_check(parts.all(func(m): return m.material_overlay == null), "thaw restores paint")
	rack.reset_for_round()
	_check(rack.apply_freeze(SpecialOrdnance.FREEZE_SECONDS), "new round accepts a fresh freeze")
	combat._die(null, "RAM")
	await process_frame
	await process_frame
	_check(rack.frozen == 0 and not car.input_enabled and parts.all(func(m): return m.material_overlay == null),
		"death clears frost without restoring control")
	for kind in ["homing", "power"]:
		var p := Projectile.new()
		p.damage = 0.0
		p.splash_damage = 0.0
		SpecialWeapons.dress_missile(p, kind)
		_check(p.weapon_name == kind.to_upper() and p.glow_color == SpecialWeapons.WEAPONS[kind].color
			and p.damage == 0.0 and p.splash_damage == 0.0, kind + " replica skin preserves zero damage")
		p.free()
	for kind in [SpecialOrdnance.FREEZE, SpecialOrdnance.NAPALM]:
		var o := SpecialOrdnance.spawn(kind, combat, Vector3(0, 5, -10), Vector3.FORWARD * 30.0)
		scene.add_child(o)
		var wake := o._wake
		var style := WAKE.Style.ICE if kind == SpecialOrdnance.FREEZE else WAKE.Style.EMBER
		for i in 4:
			await physics_frame
		_check(wake.global_position.is_equal_approx(o.global_position) and wake.global_position.z < -11.0
			and wake._mat.get_shader_parameter("style") == style, "special %d trail follows its arc" % kind)
		o._finish()
		_check(wake.get_parent() == scene and wake._mat.get_shader_parameter("spent"),
			"special %d leaves only the trail" % kind)
		for i in 25:
			await physics_frame
		_check(not is_instance_valid(wake), "special %d trail expires" % kind)
	for kind in [SpecialOrdnance.FIRE_POOL, SpecialOrdnance.MINE]:
		var o := SpecialOrdnance.spawn(kind, combat, Vector3(0, 0, -35), Vector3.ZERO)
		scene.add_child(o)
		var radius := SpecialOrdnance.POOL_RADIUS if kind == SpecialOrdnance.FIRE_POOL else SpecialOrdnance.MINE_TRIGGER_R
		var disc = o.get_node("HazardRadius")
		_check(disc.mesh.size.is_equal_approx(Vector2.ONE * 2 * radius),
			"projected hazard diameter %s m" % (radius * 2))
		if kind == SpecialOrdnance.MINE:
			o._detonate(null)
	scene.queue_free()
	await process_frame
	print("ORDNANCE_FX_DONE fails=", failures)
	quit(failures)


func _park(scene: Node3D, z: float) -> Combatant:
	var car := CarController.new()
	car.freeze = true
	car.use_override = true
	car.position.z = z
	scene.add_child(car)
	var driver := Combatant.new()
	car.add_child(driver)
	return driver


func _mg() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var driver := _park(scene, 0.0)
	var rival := _park(scene, -30.0)
	await physics_frame
	await process_frame
	driver.target = rival
	driver.mg_spread_deg = 0.0
	driver._fire_mg()
	var shot := get_first_node_in_group("round_ordnance") as Projectile
	_check(shot != null and NetworkAuthority.weapon_of(shot) == "mg"
		and is_equal_approx(shot.velocity.length(), 200.0)
		and is_equal_approx(driver.get_mg_cooldown(), 1.0 / 11.0),
		"MG keeps network ID, speed and cooldown")
	if not shot:
		scene.queue_free()
		await process_frame
		return
	var tracer := shot.get_node_or_null("Tracer") as MeshInstance3D
	var muzzle := driver.car.get_node_or_null("Muzzle") as MeshInstance3D
	_check(muzzle != null and muzzle.material_override.get_shader_parameter("ink") == Color(1.0, 0.75, 0.3),
		"original warm white flash starts at the car")
	var size := Vector3(0.60, 0.60, 3.2)
	_check(tracer != null and tracer.mesh is QuadMesh and tracer.position == Vector3.ZERO
		and tracer.scale.is_equal_approx(size), "a single short centred streak from the first tick")
	_check(tracer != null and tracer.material_override.get_shader_parameter("ink")
		== driver.color.lerp(Color(1.0, 0.85, 0.4), 0.6), "MG inherits the original pale driver tint")
	# Count from immediately before the first physics step.
	await physics_frame
	for i in 8:
		await physics_frame
	_check(is_instance_valid(shot) and rival.health == 100.0, "MG still airborne after eight ticks")
	_check(is_instance_valid(tracer) and tracer.scale.is_equal_approx(size)
		and tracer.global_position.is_equal_approx(shot.global_position),
		"streak stays centred at its original size throughout flight")
	await physics_frame
	_check(not is_instance_valid(shot) and rival.health == 98.5 and driver.hits_landed == 1,
		"MG deals one 1.5 HP hit on tick nine")
	var hit := scene.get_node_or_null("Ricochet") as MeshInstance3D
	_check(not is_instance_valid(tracer) and hit != null and hit.mesh.get_surface_count() == 1
		and hit.material_override.get_shader_parameter("armor"), "impact replaces the streak with one flash and spark surface")
	for i in 24:
		await physics_frame
	_check(not is_instance_valid(tracer) and not scene.has_node("Ricochet") and not driver.car.has_node("Muzzle")
		and driver.hits_landed == 1, "gun effects expire without another hit")
	scene.queue_free()
	await process_frame


func _road(scene: Node3D, point: Vector3, grade: float) -> void:
	var road := StaticBody3D.new()
	var surface := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 1, 50)
	surface.shape = box
	surface.position.y = -0.5
	road.add_child(surface)
	road.position = point
	road.rotation.z = grade
	scene.add_child(road)


func _napalm() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	_road(scene, Vector3(0, -0.7, -30), 0.0)
	var driver := _park(scene, 0.0)
	var rival := _park(scene, -30.0)
	var rack := SpecialWeapons.of(driver)
	await physics_frame
	await process_frame
	driver.target = rival
	rack.give("napalm")
	_check(rack.fire() and not rack.fire() and rack.count("napalm") == 2
		and is_equal_approx(rack.get_cooldown(), 0.9), "napalm consumes one charge and respects cooldown")
	var shot := get_first_node_in_group("round_ordnance") as SpecialOrdnance
	_check(shot != null and NetworkAuthority.weapon_of(shot) == "napalm", "napalm leaves the car")
	if not shot:
		scene.queue_free()
		await process_frame
		return
	var launch_id := shot.shot_id
	_check(is_equal_approx(shot.velocity.length(), 54.0), "reproducible 54 m/s launch from the fire row")
	await physics_frame
	for i in 24:
		await physics_frame
	_check(is_instance_valid(shot) and shot.global_position.distance_to(Vector3(0, 1.16704, -23.07429)) < 0.01,
		"napalm follows the fast arc at tick 24")
	for i in range(24, 29):
		await physics_frame
	_check(is_instance_valid(shot) and rival.health == 100.0, "napalm has no early hit")
	await physics_frame
	var after_splash := rival.health
	_check(not is_instance_valid(shot) and absf(100.0 - after_splash - 7.467) < 0.01,
		"napalm splashes on tick 30 with unchanged falloff")
	var pool := get_first_node_in_group("round_ordnance") as SpecialOrdnance
	_check(get_node_count_in_group("round_ordnance") == 1 and pool != null
		and pool.kind == SpecialOrdnance.FIRE_POOL and pool.shot_id == launch_id and pool.life == 4.5,
		"one 4.5 second pool retains the launch ID")
	await physics_frame
	_check(is_equal_approx(after_splash - rival.health, 14.0) and rival.car.has_node("BurnWake"),
		"pool ignites the car immediately")
	var flame := rival.car.get_node_or_null("BurnWake")
	for i in 16:
		await physics_frame
	_check(is_instance_valid(flame) and flame == rival.car.get_node_or_null("BurnWake")
		and is_equal_approx(after_splash - rival.health, 18.5), "next tick reuses the car flame")
	# The driver stays in the pool for its full 4.5 s.
	for i in 259:
		await physics_frame
	_check(not is_instance_valid(pool) and driver.hits_landed == 19
		and is_equal_approx(after_splash - rival.health, 45.0), "pool expires at the same 18-tick damage cap as the server")
	for i in 45:
		await physics_frame
	_check(not rival.car.has_node("BurnWake") and driver.hits_landed == 19,
		"remaining flame dies without additional damage")
	scene.queue_free()
	await process_frame


func _crossing() -> void:
	var velocity := SpecialWeapons.napalm_velocity(Vector3(0, -2, -32), Vector3(19, 0, 0))
	var t := -32.0 / velocity.z
	var land := velocity * t + Vector3.DOWN * 0.5 * SpecialOrdnance.NAPALM_GRAVITY * t * t
	_check(t < 0.7 and land.distance_to(Vector3(19 * t, -2, -32)) < 0.1,
		"napalm leads a moving target without homing")
	var scene := Node3D.new()
	root.add_child(scene)
	var center := Vector3(0, -15, -34)
	_road(scene, center, 0.2)
	var driver := _park(scene, 0.0)
	var rival := _park(scene, -34)
	rival.car.position = center + Vector3.UP * 4
	var outgoing := TargetReticle.new(driver)
	var incoming := TargetReticle.new(rival)
	rival.hit_taken.connect(outgoing.on_burn)
	rival.hit_taken.connect(incoming.on_burn)
	await physics_frame
	await process_frame
	var burst := SpecialOrdnance.spawn(SpecialOrdnance.NAPALM, driver, center + Vector3.UP * 22, Vector3.ZERO)
	scene.add_child(burst)
	burst._ignite(burst.global_position)
	await process_frame
	_check(get_node_count_in_group("round_ordnance") == 0, "airburst cannot light a valley far below")
	var lob := SpecialOrdnance.spawn(SpecialOrdnance.NAPALM, driver, center + Vector3.UP * 12, Vector3.ZERO)
	scene.add_child(lob)
	lob._ignite(lob.global_position)
	await process_frame
	var pool := get_first_node_in_group("round_ordnance") as SpecialOrdnance
	_check(pool != null and pool.global_position.distance_to(center) < 0.01
			and absf(pool.global_basis.y.x + sin(0.2)) < 0.001,
		"pool lands on the sloped road below sea level, not on the airborne car")
	driver.team = 1
	rival.team = 1
	rival.car.position = center + Vector3.UP
	for i in 3:
		await physics_frame
	rival.team = 2
	rival.shield = 1.0
	for i in 3:
		await physics_frame
	rival.shield = 0
	rival.car.position = center + Vector3.UP * 4
	for i in 3:
		await physics_frame
	_check(rival.health == 100 and outgoing._burns.is_empty() and incoming._burns.is_empty()
			and not rival.car.has_node("BurnWake"), "ally, shield and jump grant no false burn confirms")
	# A short boosted graze between two old 4 Hz samples, then re-entry.
	for x in [-7, -3, 2, 7, 2, 7]:
		rival.car.position = center + Vector3(x, 0.75, 5.0)
		await physics_frame
	_check(rival.health == 86 and driver.hits_landed == 1 and rival.car.has_node("BurnWake"),
		"boost graze pays immediately and re-entry cannot reset the cooldown")
	_check(outgoing._burns.get(false, {}).get("amount") == 14.0
			and incoming._burns.get(true, {}).get("amount") == 14.0,
		"both seats see exactly the applied burn")
	outgoing.on_hit_dealt(rival, 14.0, rival.car.global_position, "NAPALM")
	_check(outgoing._numbers.is_empty(), "one oil receipt, no duplicate number on the target")
	for tick in 18:
		await physics_frame
	rival.car.position = center + Vector3.UP * 0.75
	await physics_frame
	_check(rival.health == 81.5 and driver.hits_landed == 2,
		"returning after the cooldown cannot trigger a second ignition")
	scene.queue_free()
	await process_frame
	await _lane_denial()


## Move two chassis through the same pool at 60 Hz. Stagger entry so
## damage is counted from each driver's first contact, never a global beat.
func _lane_denial() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var shooter := _park(scene, 0.0)
	var slow := _park(scene, -30.0)
	var fast := _park(scene, -30.0)
	var center := Vector3(0, -0.7, -30)
	_road(scene, center, 0.0)
	await physics_frame
	var pool := SpecialOrdnance.spawn(SpecialOrdnance.FIRE_POOL, shooter, center, Vector3.ZERO)
	scene.add_child(pool)
	var incoming := TargetReticle.new(fast)
	fast.car.position.x = -32.0
	fast.car.linear_velocity = Vector3.RIGHT * (140.0 / 3.6)
	_check(incoming.oil_warning() == "HOLD JUMP", "fast approach offers a jump")
	fast.shield = 1.5
	_check(incoming.oil_warning().is_empty(), "no oil warning under cover of a shield")
	fast.shield = 0.0
	fast.car.linear_velocity = Vector3.LEFT * (140.0 / 3.6)
	_check(incoming.oil_warning().is_empty(), "no oil warning when leaving")
	fast.car.linear_velocity = Vector3.ZERO
	for tick in 130:
		slow.car.position.x = -8.0 + tick * (41.0 / 3.6 / 60.0)
		fast.car.position.x = -8.0 + (tick - 85) * (140.0 / 3.6 / 60.0)
		await physics_frame
	_check(slow.health == 68.0, "41 km/h incurs 32 HP across a 12 m oil patch")
	_check(fast.health == 81.5, "140 km/h incurs 18.5 HP and the driver escapes")
	_check(shooter.health == 100.0 and shooter.hits_landed == 7, "one pool tracks drivers independently")
	scene.queue_free()
	await process_frame


func _flight(kind: String, speed: float, ticks: int, damage: float) -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var driver := _park(scene, 0.0)
	var rival := _park(scene, -30.0)
	await physics_frame
	await process_frame
	driver.target = rival
	if kind == "rocket":
		driver.car.heat = 100.0
		_check(driver.fire_rocket(), "rocket leaves car")
	else:
		var rack := SpecialWeapons.of(driver)
		rack.give(kind)
		_check(rack.fire(), kind + " leaves car")
	var p := get_first_node_in_group("round_ordnance") as Projectile
	if not is_instance_valid(p):
		_check(false, kind + " projectile exists")
		scene.queue_free()
		await process_frame
		return
	var wake := p._wake
	_check(wake.mesh.get_surface_count() == 1 and wake.mesh.surface_get_array_len(0) <= 300,
		kind + " jet, smoke and sparks remain a single bounded surface")
	_check(wake._mat.get_shader_parameter("style") == WAKE.Style[kind.to_upper()],
		kind + " has its own flight style")
	_check(NetworkAuthority.weapon_of(p) == kind and is_equal_approx(p.velocity.length(), speed),
		kind + " keeps network ID and launch speed")
	# physics_frame is emitted before processing the shot. Measure from
	# its first tick to the first tick after it has been removed.
	await physics_frame
	var start := Engine.get_physics_frames()
	var health := rival.health
	for i in 60:
		await physics_frame
		if not is_instance_valid(p) or rival.health != health:
			break
		if i == 12:
			_check(is_instance_valid(wake) and wake.get_parent() == p
				and wake.global_position.distance_to(p.global_position) < 2.0
				and wake.global_position.z < -5.0, kind + " wake follows the live shot")
	var elapsed := Engine.get_physics_frames() - start
	print("FLIGHT ", kind, " frames ", elapsed, " damage ", health - rival.health)
	_check(not is_instance_valid(p) and elapsed == ticks, kind + " unchanged impact timing")
	_check(is_equal_approx(health - rival.health, damage), kind + " unchanged impact damage")
	_check(is_instance_valid(wake) and wake.get_parent() == scene and wake.global_position.z < -25.0
		and wake._mat.get_shader_parameter("spent"),
		kind + " wake survives at the impact site")
	for i in 35:
		await physics_frame
	_check(not is_instance_valid(wake) and driver.hits_landed == 1,
		kind + " wake expires without extra hits")
	scene.queue_free()
	await process_frame

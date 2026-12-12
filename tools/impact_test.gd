extends SceneTree
## godot --headless --fixed-fps 60 -s tools/impact_test.gd
## Mirror the Rust impact fixtures and exercise actual body_entered callbacks,
## one incoming remote car, and an uninterrupted stream of MG hits.

var failures := 0


class SessionSpy extends NetSession:
	var reports: Array[float] = []

	func report_ram(_victim_mp: int, closing: float) -> void:
		reports.append(closing)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failures += int(not ok)


func _car(world: Node3D, seat: int, z: float, speed: float) -> Combatant:
	var car := CarController.new()
	car.use_override = true
	car.position = Vector3(0, 2, z)
	car.rotation.y = PI if z < 0 else 0.0
	world.add_child(car)
	# Isolate contact physics and combat from engine braking and suspension.
	car.gravity_scale = 0.0
	car.linear_damp = 0.0
	car.set_physics_process(false)
	car.linear_velocity = -car.global_basis.z * speed
	var c := Combatant.new()
	c.net_id = seat
	c.read_player_input = false
	car.add_child(c)
	return c


func _run() -> void:
	var head_on := Combatant.ram_damage(88, 44, -1, 100, 100)
	var broadside := Combatant.ram_damage(44, 44, 0, 100, 100)
	_check(is_equal_approx(head_on, 24.18), "equal head-on splits the closing speed")
	_check(is_equal_approx(broadside, 26.35) and broadside > head_on, "clean flank beats head-on")
	_check(Combatant.ram_damage(10, 30, 0, 100, 100) == 0, "light taps do no damage")
	_check(Combatant.ram_damage(55, 0, 1, 100, 100) == 0, "parked car cannot counter-ram")
	_check(Combatant.ram_damage(55, 55, 0, 125, 85) == 30, "even a boosted heavy cannot exceed the cap")
	_check(Combatant.ram_damage(40, 40, 1, 125, 85) > Combatant.ram_damage(40, 40, 1, 85, 125),
		"sturdier chassis hits harder at equal speed")

	var world := Node3D.new()
	root.add_child(world)
	var a := _car(world, 1, 10, 44)
	var b := _car(world, 2, -10, 44)
	for i in 20:
		await physics_frame
	print("HEAD_ON actual damage ", 100 - a.health, " / ", 100 - b.health)
	_check(absf(100 - a.health - head_on) < 0.1 and absf(100 - b.health - head_on) < 0.1,
		"two full-speed cars hit once on each side without a KO")
	world.queue_free()
	await process_frame

	world = Node3D.new()
	root.add_child(world)
	a = _car(world, 1, 10, 0)
	b = _car(world, 2, -10, 0)
	b.car.freeze = true
	b.remote_velocity = Vector3.BACK * 14
	a._prev_vel = Vector3.FORWARD * 25
	var session := SessionSpy.new()
	session.match_id = 1
	MatchAuthority.install(NetworkAuthority.new(session, a))
	a.ceasefire = true
	a.car.heat = 100.0
	a._fire_mg()
	a._on_body_entered(b.car)
	_check(session.reports.is_empty() and a.shots_fired == 0 and not a.fire_rocket() and a.car.heat == 100,
		"ceasefire blocks direct calls without spending Heat")
	a.ceasefire = false
	a._on_body_entered(b.car)
	a._on_body_entered(b.car)
	_check(session.reports == [39.0] and b.health == 100,
		"one report with actual closing speed, no client damage or repeat contact")
	MatchAuthority.install(null)
	session.free()

	a.mg_spread_deg = 0.0
	a.want_mg = true
	var frames := 0
	while b.alive and frames < 450:
		await physics_frame
		frames += 1
	a.want_mg = false
	var elapsed := frames / 60.0
	print("STOCK_MG actual ", elapsed, " s, ", a.hits_landed, " hits")
	_check(not b.alive and a.hits_landed == 67 and elapsed >= 6 and elapsed <= 7,
		"stock continuous MG needs 67 hits, between 6 and 7 seconds at 20 m")
	world.queue_free()
	await process_frame
	await process_frame
	_check_tactics()
	await process_frame
	print("IMPACT failures=", failures)
	quit(failures)


func _check_tactics() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var old_radius := ArenaBounds.radius
	ArenaBounds.radius = 1050.0
	var driver := _car(world, 1, 10, 0)
	var rival := _car(world, 2, -600, 0)
	var brain := BotDriver.new()
	brain.aggression = 1.25
	driver.car.add_child(brain)
	brain._pick_target()
	_check(brain.goal_target == null, "no pursuit across the frontier without contact")
	rival.car.global_position = Vector3(0, 2, -15)
	brain._pick_target()
	var lane := brain._intercept(rival.car, 25.0)
	_check(brain.goal_target == rival and absf(lane.x) > 5 and brain.state == "attack",
		"leave a passing lane against a head-on rival")
	rival.car.rotation.y = PI / 2
	brain._intercept(rival.car, 25.0)
	_check(brain.state == "ram", "aggressive driver commits to an exposed flank")
	driver.health = 24
	var escape := brain._intercept(rival.car, 25.0)
	_check(brain.state == "flee" and escape.z > driver.car.position.z,
		"damaged car breaks contact with a stronger rival")
	brain.storm = {
		"center": Vector2.ZERO, "radius": 750.0, "next_center": Vector2(80, 0),
		"next_radius": 350.0, "closing": true, "remaining": 10.0
	}
	var route := brain._storm_route(Vector3(660, 0, 0), Vector3(700, 0, 0))
	var crossing := Vector2(route.x, route.z).distance_to(brain.storm.next_center)
	_check(crossing < brain.storm.next_radius and crossing > 50.0,
		"move toward a nearby sector before the storm reaches the current position")
	var sector := brain._patrol(Vector3(650, 0, 0))
	var shifted := brain._patrol(Vector3(-450, 0, 0))
	_check(sector == shifted and sector.x > 0, "large-field patrol returns to its own sector")
	brain._break_pursuit(1.0 / 60.0)
	brain._pick_target()
	_check(brain.goal_target == null and brain._regroup > 0, "retreat suppresses immediate reacquisition")
	ArenaBounds.radius = old_radius
	world.queue_free()

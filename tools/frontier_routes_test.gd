extends SceneTree
## Run with --headless --fixed-fps 60. First exercise the search itself
## (a rotating spread of FFA starts to all public destinations), then send
## real cars up the eight inner spurs and through the two farm channels.
const ROUTES := preload("res://scripts/ai/frontier_routes.gd")
const RULES := preload("res://scripts/game/storm_rules.gd")
const STOPS := preload("res://scripts/world/frontier_stops.gd")
const CHART := preload("res://scripts/ui/frontier_chart.gd")
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		failed += 1
		push_error("FAIL " + message)


func _run() -> void:
	for id in ["jal", "wafra"]:
		var map := MapRegistry.get_def(id)
		var holder := Node3D.new()
		root.add_child(holder)
		var world := MapRegistry.load_map(id, holder)
		var field: ROUTES = ROUTES.for_world(world, map.bounds_radius)
		_check(field == ROUTES.for_world(world, map.bounds_radius), "shared field")
		_paths(map, field)
		_forecast(map)
		await _drive(map, holder, field)
		holder.queue_free()
		await process_frame
	print("FRONTIER_ROUTES_DONE failures=", failed)
	quit(failed)


func _paths(map: MapDef, field: ROUTES) -> void:
	var grid := map.spawns_in(MapDef.GROUP_FFA)
	var goals := map.spawns + map.pads + map.perches + map.zones_of_type("district") + map.zones_of_type("poi")
	var reached := 0
	for i in goals.size():
		var a := RULES.flat(grid[(i + 7) % grid.size()].pos)
		var b := RULES.flat(goals[i].pos)
		var trail := field.path(a, b)
		if not trail.is_empty() and trail[0].distance_to(a) < 0.1 and trail[-1].distance_to(b) < 0.1:
			reached += 1
		else:
			_check(false, "%s %s to %s" % [map.id, a, b])
	print("PATHS ", map.id, " reached=", reached, "/", goals.size())

	var chart := CHART.new(null)
	chart._roads = field
	chart._here = Vector2(-464, -192) if map.id == "jal" else Vector2(-392, -448)
	var pin := RULES.flat(map.zones_of_type("poi")[1].pos)
	chart._pin = {"pos": pin}
	chart._route_pin()
	_check(chart._trail.size() > 2 and chart._trail[-1] == pin, "route to personal pin")
	chart._pin.clear()
	chart._route_pin()
	_check(chart._trail.is_empty(), "stale trail cleared")
	chart.free()


func _forecast(map: MapDef) -> void:
	var radius := map.bounds_radius
	var wind := {}
	for key in 16:
		var prior := Vector2.ZERO
		var previous := radius
		for second in range(1, 421):
			var r := radius * RULES.fraction(second, true)
			var eye := RULES.eye(key, radius, r, map.id)
			_check(prior.distance_to(eye) + r < previous + 0.01, "eye stays nested")
			prior = eye
			previous = r
		wind[prior] = true
	_check(wind.size() == 8, map.id + " distinct finishes")
	if map.id == "wafra":
		for i in 4:
			var site: Array = STOPS.WAFRA[i]
			_check(wind.has(Vector2(site[0], site[1])), "market road finale")
		var focus := RULES.eye(965, radius, radius * 0.72, map.id)
		_check(focus.distance_to(Vector2(31.2222, -140.4557)) < 0.01, "server bend at 130 s")


func _drive(map: MapDef, holder: Node3D, field: ROUTES) -> void:
	MatchRng.reseed(965)
	var land := load("res://scripts/world/" + map.id + "_land.gd")
	var drivers: Array[BotDriver] = []
	var best: Array[float] = []
	for i in (8 if map.id == "jal" else 4):
		var goal: Vector2
		var start: Vector2
		if map.id == "jal":
			goal = RULES.flat(map.perches[i + 2].pos)
			start = (goal.normalized() * 168).snapped(Vector2.ONE * 8)
		else:
			goal = RULES.eye(4 + i, map.bounds_radius, 0, map.id)
			start = Vector2(signf(goal.x) * 96, goal.y)
		var car: CarController = load("res://scenes/car/car.tscn").instantiate()
		car.name = "TestCar" + str(i)
		car.position = Vector3(start.x, land.height(start.x, start.y) + 1, start.y)
		car.basis = Basis.looking_at(Vector3(goal.x - start.x, 0, goal.y - start.y))
		holder.add_child(car)
		var c := Combatant.new()
		c.ceasefire = true
		c.read_player_input = false
		c.net_id = i + 1
		car.add_child(c)
		var brain := BotDriver.new()
		car.add_child(brain)
		_check(brain._roads == field, "cars and radar share the field")
		brain.seek = Vector3(goal.x, land.height(goal.x, goal.y), goal.y)
		drivers.append(brain)
		best.append(INF)
	for tick in 60 * 35:
		await physics_frame
		for i in drivers.size():
			var bot := drivers[i]
			best[i] = minf(best[i], bot.car.global_position.distance_to(bot.seek))
		if best.max() < 5.0:
			break
	for i in drivers.size():
		var bot := drivers[i]
		_check(best[i] < 12 and bot.unstick_resets == 0, "%s near %s (%.1f m)" % [map.id, bot.seek, best[i]])
	print("DRIVE ", map.id, " cars=", best.size(), " worst miss=%.1f m" % best.max())

extends "res://scripts/game/modes/rush_mode.gd"

## Two simultaneous runs over the same 965 routes. No weapons, solo saves,
## ghosts or Steam submissions. The other driver's live car is your pace car.
const VIEWS := preload("res://scripts/game/local_view.gd")
const FINISH_WINDOW := 20.0
# Reserved visual layers for each racer's next two timing gates.
const GATE_LAYER := 19
var cars: Array[CarController] = []
var cameras: Array[VIEWS.CHASE] = []
var indexes: Array[int] = [0, 0]
var times := [0.0, 0.0]
var missed := [false, false]
var checkpoints := [[], []]
var deadline := INF
var _markers := [[], []]
var _previous := [Vector3.ZERO, Vector3.ZERO]
var _leaving := false


func _ready() -> void:
	NetIds.clear()
	match_seed = MatchRng.reseed(int(options.get("seed", 0)))
	main.hud.hide()
	var route: Dictionary = BOOK.COURSES[map.id]
	start = route.start
	gates = route.gates
	tour = options.get("tour", [])
	options.career = false
	add_child(_audio)
	_audio.bus = "SFX"
	_audio.volume_db = -4.0
	for seat in 2:
		var car: CarController = player_car if seat == 0 else CAR_SCENE.instantiate()
		if seat == 1:
			car.name = "SecondCar"
			car.set_meta("visual_variant", local_driver(options, seat) if local_driver(options, seat) else "raider")
			main.add_child(car)
		cars.append(car)
		dress_seat(car, seat)
		car.get_node("Visual").set_team_accent(FurnaceBay.COLORS[seat])
		car.input_source = SeatInput.new(seat, true, options.get("devices", []))
		var camera := VIEWS.chase(self, seat, car)
		cameras.append(camera)
		camera.set_cull_mask_value(GATE_LAYER + 1 - seat, false)
		for j in 2:
			var light := _make_gate(j == 0)
			for part in light.get_children():
				part.layers = 1 << (GATE_LAYER - 1 + seat)
			main.add_child(light)
			_markers[seat].append(light)
	# Keep both times independent through a gate, even on a narrow ramp.
	cars[0].add_collision_exception_with(cars[1])
	cars[1].add_collision_exception_with(cars[0])
	cam.queue_free()
	cam = cameras[0]
	main.cam = cam
	hud = preload("res://scripts/ui/split_rush_hud.gd").new()
	hud.game = self
	main.add_child(hud)
	start_round()


func start_round() -> void:
	round_index += 1
	elapsed = 0.0
	deadline = INF
	for seat in 2:
		indexes[seat] = 0
		times[seat] = 0.0
		missed[seat] = false
		checkpoints[seat].clear()
		cars[seat].input_enabled = false
		cars[seat].heat = 0.0
		_reset_seat(seat)
		_position_lights(_markers[seat], 0)
	countdown_left = float(options.get("countdown", 2.5))
	flow.go(COUNTDOWN)
	if countdown_left <= 0:
		_begin_fight()


func _reset_seat(seat: int) -> void:
	var n := indexes[seat]
	var base: Vector3 = gates[n-1] if n else start
	var direction: Vector3 = gates[n] - base
	direction.y = 0
	var axes := Basis.looking_at(direction)
	var car := cars[seat]
	var lane := axes.x * (-1.85 if seat == 0 else 1.85) if n == 0 else Vector3.ZERO
	car.global_transform = Transform3D(axes, base + lane + Vector3.UP * 1.1)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.sleeping = false
	cameras[seat].snap_to_target()
	_previous[seat] = car.global_position


func _begin_fight() -> void:
	flow.go(PLAYING)
	for seat in 2:
		cars[seat].input_enabled = true
		cars[seat].heat = 60.0
		_previous[seat] = cars[seat].global_position
	_cue("heatball_kickoff")


func _physics_process(delta: float) -> void:
	if state != PLAYING:
		# Reuse the same countdown clock and audible cues as solo Rush.
		super._physics_process(delta)
		return
	flow.tick(delta)
	elapsed += delta
	for seat in 2:
		if times[seat] > 0:
			continue
		_update_lane(seat)
		if times[seat] == 0 and elapsed >= deadline:
			times[seat] = deadline
			missed[seat] = true
			cars[seat].input_enabled = false
	if times[0] > 0 and times[1] > 0:
		flow.go(ENDED)
		_cue("heatball_goal")


func _update_lane(seat: int) -> void:
	var car := cars[seat]
	var here := car.global_position
	if here.y < map.kill_floor_y or Vector2(here.x, here.z).length() > map.bounds_radius + 6:
		_reset_seat(seat)
		return
	var passed := _crossed(gates[indexes[seat]], _previous[seat], here)
	_previous[seat] = here
	if not passed:
		return
	checkpoints[seat].append(elapsed)
	indexes[seat] += 1
	car.add_heat(24.0)
	_position_lights(_markers[seat], indexes[seat])
	if indexes[seat] < gates.size():
		_cue("pickup", 0.95 + 0.035 * indexes[seat])
	else:
		car.input_enabled = false
		times[seat] = elapsed
		deadline = minf(deadline, elapsed + FINISH_WINDOW)
		_cue("heatball_goal")


func totals() -> Array:
	var result := times.duplicate()
	for leg in tour:
		for seat in 2:
			result[seat] += leg.times[seat]
	return result


func advance() -> void:
	if state != ENDED or _leaving:
		return
	_leaving = true
	var ids := BOOK.COURSES.keys()
	var opts := options.duplicate()
	opts.devices = [cars[0].input_source.device(), cars[1].input_source.device()]
	opts.map = ids[(ids.find(map.id) + 1) % ids.size()]
	opts.tour = tour + [{"id": map.id, "times": times.duplicate()}] if tour.size() < 2 else []
	MatchMenu.launch.call_deferred(get_tree(), opts)

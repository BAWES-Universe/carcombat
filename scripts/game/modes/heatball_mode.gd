extends GameMode
class_name HeatballMode

## Offline 2v2. Cars alternate teams: 0/2 defend cyan, 1/3 defend orange.
## No Combatant children: a demolition, old weapon input or respawn can't affect the sport.
const TEAMS := [MapDef.GROUP_TEAM_A, MapDef.GROUP_TEAM_B]
const CELEBRATION := 2.35

var cars: Array[CarController] = []
var seats: Array[int] = [0]
var cameras: Array[BallCamera] = []
var ball: HeatBall
var goals: Array = []
var score := [0, 0]
var goal_target := 5
var overtime := false
var celebration := 0.0
var scoring_team := -1
var scorer := ""
var speed := 0
var touches := 0
var series := [0, 0]  ## Wins until the group leaves this playlist.
var stats: Array[Dictionary] = []
var _last_driver := -1
var _assist := -1
var _pass_time := 0.0
var _last_time := 0.0
var names := ["P1", "RAZOR", "VIPER", "DUNE"]
var finish_ids := ["", "", "", ""]
var _idle := 0.0
var _origin: Vector3


func mode_id() -> String:
	return "heatball"


func _ready() -> void:
	match_seed = MatchRng.reseed(int(options.get("seed", 0)))
	NetIds.clear()
	round_time = options.get("round_time", 180.0)
	goal_target = options.get("goal_target", 5)
	match options.get("seats", "solo"):
		"duel":
			seats.append(1)
		"coop":
			seats.append(2)
	if seats.size() == 2:
		names[seats[1]] = "P2"
	for team in TEAMS:
		goals.append(map.zone("goal_" + team))
	ball = HeatBall.new()
	ball.name = "Ball"
	ball.struck.connect(_on_touch)
	main.add_child(ball)
	for i in 4:
		var car: CarController = player_car if i == 0 else CAR_SCENE.instantiate()
		# Coop places P2 on the third car. Only the seat order indexes
		# Garage choices and devices, never the alternating team order.
		var seat := seats.find(i)
		var id := local_driver(options, seat) if seat >= 0 else ""
		if i != 0:
			car.name = names[i]
			car.set_meta("visual_variant", id if id else ["hero", "raider", "police", "desert"][i])
			main.add_child(car)
		car.set_meta("team", i % 2)
		car.set_meta("slot", i)
		var visual = car.get_node_or_null("Visual")
		if id:
			finish_ids[i] = id
			dress_seat(car, seat)
			if visual is CarVisual:
				visual.set_team_accent(FurnaceBay.COLORS[i % 2])
		elif visual:
			visual.set_paint(FurnaceBay.COLORS[i % 2].darkened(0.18))
		cars.append(car)
		NetIds.register(i + 1, car)
	for i in cars.size():
		if seats.has(i) and not options.get("player_autopilot", false):
			cars[i].input_source = SeatInput.new(seats.find(i), seats.size() > 1, options.get("devices", []))
		else:
			var brain := StrikerInput.new()
			brain.ball = ball
			brain.mate = cars[(i + 2) % 4]
			brain.home = goals[i % 2].pos
			brain.target = goals[1 - i % 2].pos
			cars[i].input_source = brain
	pickups = preload("res://scripts/heatball/boost_pads.gd").new()
	main.add_child(pickups)
	main.hud.hide()
	_build_views()
	hud = preload("res://scripts/heatball/scoreboard.gd").new()
	hud.game = self
	main.add_child(hud)
	start_round()


func _build_views() -> void:
	var split := seats.size() > 1
	for i in seats.size():
		var camera := BallCamera.new()
		camera.target = cars[seats[i]]
		camera.ball = ball
		camera.target_cam = true
		camera.controls = camera.target.input_source if camera.target.input_source is SeatInput else SeatInput.new(i, split)
		camera.split = split
		if split:
			var panel := SubViewportContainer.new()
			panel.stretch = true
			panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel.anchor_right = 1.0
			panel.anchor_top = i * 0.5
			panel.anchor_bottom = panel.anchor_top + 0.5
			add_child(panel)
			var view := SubViewport.new()
			view.world_3d = main.get_world_3d()
			view.scaling_3d_scale = get_viewport().scaling_3d_scale
			view.audio_listener_enable_3d = i == 0
			panel.add_child(view)
			view.add_child(camera)
		else:
			main.add_child(camera)
		camera.current = true
		cameras.append(camera)
	cam.queue_free()
	cam = cameras[0]
	main.cam = cam


func start_round() -> void:
	round_index += 1
	score = [0, 0]
	touches = 0
	stats.clear()
	for i in cars.size():
		stats.append({"goals": 0, "assists": 0, "touches": 0, "fastest": 0})
	overtime = false
	time_left = round_time
	winner = null
	_kickoff(options.get("countdown", 3.0))


func _kickoff(seconds: float) -> void:
	celebration = 0
	scoring_team = -1
	_last_driver = -1
	_assist = -1
	countdown_left = seconds
	flow.go(COUNTDOWN)
	pickups.reset()
	ball.reset(map.zone("ball").pos)
	_origin = ball.position
	_idle = 0.0
	for i in cars.size():
		var c := cars[i]
		if c.input_source is StrikerInput:
			c.input_source.reset()
		var p: Vector3 = map.spawn_points(TEAMS[i % 2])[i / 2]
		var forward := Vector3(-p.x, 0, -p.z)
		c.transform = Transform3D(Basis.looking_at(forward), p)
		c.linear_velocity = Vector3.ZERO
		c.angular_velocity = Vector3.ZERO
		c.input_enabled = false
		c.heat = 0
		c.sleeping = false
	for camera in cameras:
		camera.snap()
	if seconds <= 0:
		_begin_fight()


func _begin_fight() -> void:
	flow.go(PLAYING)
	for c in cars:
		c.input_enabled = true
		c.add_heat(60.0)
	ball.freeze = false
	hud.cue("kickoff")


func _process(_delta: float) -> void:
	# GameMode's deathmatch clock, clamp and menu are replaced by a physics-tick clock.
	pass


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if state == ENDED and event.is_action_pressed("ui_accept"):
		start_round()
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	flow.tick(delta)
	if state == COUNTDOWN:
		var old := ceili(countdown_left)
		countdown_left -= delta
		if countdown_left <= 0:
			_begin_fight()
		elif old != ceili(countdown_left):
			hud.cue("tick")
		return
	if state != PLAYING:
		return
	if celebration > 0:
		celebration -= delta
		if celebration <= 0:
			if score[scoring_team] >= goal_target or overtime or time_left <= 0:
				if score[0] != score[1]:
					_end_round()
					return
			_kickoff(2.0)
		return
	for team in 2:
		if crossed(ball.position, goals[team]):
			MatchAuthority.current().submit_goal(self, 1 - team)
			return
	if not overtime:
		time_left = maxf(0.0, time_left - delta)
		if time_left <= 0:
			if score[0] != score[1]:
				_end_round()
				return
			overtime = true
			_kickoff(2.0)
	# A stalled scrum or a ball outside the cage earns a neutral restart.
	var p := ball.position
	if p.distance_to(_origin) > 1.5:
		_origin = p
		_idle = 0
	_idle += delta
	if _idle > 12 or absf(p.x) > FurnaceBay.WIDTH + 1 or absf(p.z) > FurnaceBay.END + FurnaceBay.DEPTH + 1 or p.y < -2:
		_kickoff(2.0)


## Whole ball past the line, between the posts and below the bar. The net is deeper
## than one tick of travel at the speed cap, so a legal shot cannot skip the volume.
static func crossed(p: Vector3, goal: Dictionary) -> bool:
	var d: Vector3 = (p - goal.pos).abs()
	var half: Vector3 = goal.size / 2
	return (
		d.z <= half.z - HeatBall.RADIUS
		and d.x <= half.x - HeatBall.RADIUS + 0.05
		and (d.y <= half.y - HeatBall.RADIUS + 0.1)
	)


func apply_goal(team: int) -> void:
	if state != PLAYING or celebration > 0:
		return
	score[team] += 1
	scoring_team = team
	celebration = CELEBRATION
	speed = roundi(ball.linear_velocity.length() * 3.6)
	scorer = ""
	if ball.last_touch:
		var driver := cars.find(ball.last_touch)
		scorer = names[driver]
		if driver % 2 != team:
			scorer += "   /   OWN GOAL"
		else:
			stats[driver].goals += 1
			if _assist >= 0 and flow.time_in_state - _pass_time <= 6.0:
				stats[_assist].assists += 1
				scorer += "   +   " + names[_assist]
	ball.freeze = true
	for c in cars:
		c.input_enabled = false
	for camera in cameras:
		camera.add_shake(0.9)
	hud.celebrate(team)


func _end_round() -> void:
	flow.go(ENDED)
	winner = 0 if score[0] > score[1] else 1
	series[winner] += 1
	ball.freeze = true
	for c in cars:
		c.input_enabled = false


func _on_touch(car: CarController, velocity: float) -> void:
	var driver := cars.find(car)
	touches += 1
	stats[driver].touches += 1
	stats[driver].fastest = maxi(stats[driver].fastest, roundi(velocity * 3.6))
	# Repeated touches by the recipient don't extend the six-second pass window.
	if driver != _last_driver:
		_assist = _last_driver if _last_driver >= 0 and _last_driver % 2 == driver % 2 else -1
		_pass_time = _last_time
		_last_driver = driver
	_last_time = flow.time_in_state
	car.add_heat(18.0)
	AudioDirector.play_impact(ball.position, clampf(velocity / 40.0, 0.18, 1))
	for camera in cameras:
		if camera.target == car:
			camera.add_shake(minf(0.55, velocity / 90))

extends RefCounted

## Presentation adapter for the same scoreboard, split views, cars, audio,
## navigation and pitch as local Heatball. Only the server simulates the ball.
## Keep OnlineMode's local 60 Hz car physics and existing snapshots/ownership.
var game
var main: Node3D
var link: NetSession
var flow: MatchState
var state: int:
	get:
		return flow.state
var ball := HeatBall.new()
var hud := preload("res://scripts/heatball/scoreboard.gd").new()
var cameras: Array[BallCamera] = []
var seats := []
var cars: Array[CarController] = []
var goals := []
var score := [0, 0]
var stats := []
var names := []
var finish_ids := []   ## Same team order as names, independent of car arrival order.
var winner := -1
var scoring_team := -1
var scorer := ""
var speed := 0
var touches := 0
var overtime := false
var celebration := 0.0
var time_left := 180.0
var countdown_left := 0.0
var _snapshot := 0
var _release := 0
var _observed_goal := 0
var _live := false
var _samples := []
var _velocity := Vector3.ZERO


func _init(owner) -> void:
	game = owner
	main = game.main
	link = game.session
	flow = game.flow
	game.round_index = 1
	time_left = float(link.game_match().time_limit_s)
	for side in HeatballMode.TEAMS:
		goals.append(game.map.zone("goal_" + side))
	game.pickups.queue_free()
	game.pickups = preload("res://scripts/heatball/boost_pads.gd").new()
	main.add_child(game.pickups)
	game.hud.hide()
	game.hud.process_mode = Node.PROCESS_MODE_DISABLED
	main.hud.hide()
	main.add_child(ball)
	ball.reset(game.map.zone("ball").pos)
	ball.collision_layer = 0
	ball.collision_mask = 0
	var feedback := main.get_node_or_null("DriveFeedback")
	if feedback:
		ball.struck.connect(feedback._touch)
	for i in game._drivers.size():
		var driver = game._drivers[i]
		var seat: CarController = driver.person.car
		seat.input_enabled = false
		seat.freeze = true
		# A frozen rigid body still runs the wheel script. Stop it too
		# or spring impulses can accumulate during a long lobby.
		seat.set_physics_process(false)
		if not seat.input_source is SeatInput:
			seat.input_source = SeatInput.new(i, false)
		seat.set_meta("team", 0)
		var old: Camera3D = game.cameras[i] if link.couch else game.cam
		var view := BallCamera.new()
		view.ball = ball
		view.target = seat
		view.controls = seat.input_source
		view.seat_controls = view.controls
		view.target_cam = true
		view.split = link.couch
		view.controls_enabled = old.controls_enabled
		old.get_parent().add_child(view)
		view.current = true
		if link.couch:
			# Compile the shared pitch materials once while the lobby
			# covers both subviews, before the first timed kickoff.
			view.get_viewport().render_target_update_mode = SubViewport.UPDATE_ONCE
		old.queue_free()
		driver.camera = view
		if link.couch:
			game.cameras[i] = view
		else:
			game.cameras.append(view)
		cameras.append(view)
		seats.append(i)
	game.cam = cameras[0]
	game.main.cam = game.cam
	hud.game = self
	hud.hide()
	main.add_child(hud)


func participant(c: Combatant, row) -> void:
	# An offline Combatant's respawn creates cosmetic wreckage. A sports
	# substitution is a new driver, with no combat side effects or HP bar.
	c.alive = row.alive
	c.ceasefire = true
	c.read_player_input = false
	c.process_mode = Node.PROCESS_MODE_DISABLED
	c._tag_visible(false)
	c.car.set_meta("team", row.team - 1)
	c.car.visible = row.alive
	if c.is_player:
		# The car and roster tables can arrive in either order. Park the
		# guest until their first spawn instead of dropping below the bay.
		c.car.freeze = not row.alive or not _live
		c.car.set_physics_process(not c.car.freeze)
		if row.alive:
			var pose = link.car_state(row.id)
			if pose and pose.spawn_seq:
				game._on_car_row(pose)
	var weapons = c.car.get_node_or_null("Specials")
	if weapons:
		weapons.process_mode = Node.PROCESS_MODE_DISABLED
	if row.alive and c.car not in cars:
		cars.append(c.car)
	elif not row.alive:
		cars.erase(c.car)


func phase(s: int) -> void:
	var driving := s in [CarcombatTypes.MatchState.Countdown, CarcombatTypes.MatchState.Live]
	hud.visible = s != CarcombatTypes.MatchState.Lobby
	if link.couch:
		game._show_views(driving)
		game._split_hud.hide()
		game._split_hud.process_mode = Node.PROCESS_MODE_DISABLED
	match s:
		CarcombatTypes.MatchState.Lobby:
			if state != GameMode.MENU:
				flow.go(GameMode.MENU)
		CarcombatTypes.MatchState.Countdown:
			_countdown()
		CarcombatTypes.MatchState.Live:
			# The server's initial ball insert may arrive after this edge.
			update(0.0)
		CarcombatTypes.MatchState.Results, CarcombatTypes.MatchState.Finished:
			if state != GameMode.ENDED:
				_results()


func _results() -> void:
	_live = false
	var room = link.game_match()
	winner = int(room.winner_team.unwrap()) - 1 if room.winner_team.is_some() else -1
	game.winner = winner
	for driver in game._drivers:
		driver.person.car.input_enabled = false
	names = ["-", "-", "-", "-"]
	finish_ids = ["", "", "", ""]
	stats.clear()
	for i in 4:
		stats.append({"goals": 0, "assists": 0, "touches": 0, "fastest": 0})
	var indices := [0, 1]
	for row in link.client.db.match_player.find_by_match_id(link.match_id):
		var team: int = row.team - 1
		var slot: int = indices[team]
		indices[team] += 2
		names[slot] = row.name.left(8)
		finish_ids[slot] = NetSession.row_driver(row)
		var line = link.client.db.heatball_stats.first_by_mp_id(row.id)
		if line:
			stats[slot] = {"goals": line.goals, "assists": line.assists, "touches": line.touches, "fastest": line.fastest}
	if state == GameMode.COUNTDOWN or state == GameMode.MENU:
		flow.go(GameMode.PLAYING)
	flow.go(GameMode.ENDED)


func _countdown() -> void:
	_live = false
	if state != GameMode.COUNTDOWN:
		flow.go(GameMode.COUNTDOWN)
	ball.reset(game.map.zone("ball").pos)
	ball.remote_motion = false
	_velocity = Vector3.ZERO
	_samples.clear()
	for cam in cameras:
		cam.target.freeze = true
		cam.target.set_physics_process(false)
		cam.target.input_enabled = false
		cam.target.heat = 0.0
		cam.snap()


func _kickoff() -> void:
	_live = true
	if state != GameMode.PLAYING:
		flow.go(GameMode.PLAYING)
	for driver in game._drivers:
		if not driver.person.alive:
			continue
		# Re-anchor after the countdown. The first local physics step
		# can otherwise be from the lobby, e.g. after a slow first draw.
		var pose = link.car_state(driver.person.net_id)
		if pose:
			driver.forget_pose()
			game._on_car_row(pose)
		driver.person.car.freeze = false
		driver.person.car.set_physics_process(true)
		driver.person.car.input_enabled = true
		driver.person.car.heat = 60.0
	hud.cue("kickoff")


func _event(row: CarcombatHeatballState) -> void:
	var car = game.combatant_by_net_id(row.last_touch)
	if row.touch_no > touches and row.last_touch and car:
		var v := _velocity.length()
		ball.last_touch = car.car
		ball._tint(FurnaceBay.COLORS[car.team - 1])
		if game._now_us() - row.touch_at < 300000 and not link.resyncing:
			AudioDirector.play_impact(ball.position, clampf(v / 40.0, 0.18, 1.0))
			ball.struck.emit(car.car, v)
			for cam in cameras:
				if cam.target == car.car:
					car.car.add_heat(18.0)
					cam.add_shake(minf(0.55, v / 90.0))
	touches = row.touch_no
	if row.goal_team and _observed_goal != row.celebrate_until:
		_observed_goal = row.celebrate_until
		scoring_team = row.goal_team - 1
		speed = roundi(_velocity.length() * 3.6)
		var person = link.player(row.last_touch)
		scorer = ""
		if person:
			scorer = person.name.left(8)
			if person.team != row.goal_team:
				scorer += " / OWN GOAL"
			elif row.assist and link.player(row.assist):
				scorer += " + " + link.player(row.assist).name.left(8)
		ball.global_position = Vector3(row.x, row.y, row.z)
		ball.remote_motion = false
		if row.celebrate_until > game._now_us() and not link.resyncing:
			hud.celebrate(scoring_team)
			for cam in cameras:
				cam.add_shake(0.9)
		for cam in cameras:
			cam.target.input_enabled = false
		_live = false


func update(dt: float) -> void:
	var room = link.game_match()
	if not room or room.state not in [CarcombatTypes.MatchState.Countdown, CarcombatTypes.MatchState.Live]:
		return
	var row: CarcombatHeatballState = link.client.db.heatball_state.first_by_match_id(link.match_id)
	if row and _snapshot != row.updated_at:
		_snapshot = row.updated_at
		game._sync_time(_snapshot)
		if row.kickoff_until != _release:
			_release = row.kickoff_until
			_countdown()
		_velocity = Vector3(row.vx, row.vy, row.vz)
		_samples.append({"t": _snapshot / 1e6, "p": Vector3(row.x, row.y, row.z), "v": _velocity, "q": Quaternion.IDENTITY})
		if _samples.size() > 8:
			_samples.pop_front()
		score = [row.cyan, row.orange]
		overtime = row.overtime
		time_left = row.remaining
		_event(row)
	var now: int = game._now_us()
	var ends: int = int(room.phase_ends_at.unwrap()) if room.state == CarcombatTypes.MatchState.Countdown else _release
	var old := ceili(countdown_left)
	countdown_left = maxf(0.0, (ends - now) / 1e6)
	if countdown_left > 0.0 and ceili(countdown_left) != old:
		hud.cue("tick")
	game.countdown_left = countdown_left
	game.time_left = time_left
	if not row:
		return
	celebration = maxf(0.0, (row.celebrate_until - now) / 1e6)
	if row.goal_team or countdown_left > 0.0:
		return
	if not _live:
		_kickoff()
	# Keep the ball and remote cars on the same buffered clock. Snap across
	# kickoffs and goals, never interpolate from the goal to the centre.
	var xf: Transform3D = game.sample(_samples, now / 1e6 - game.INTERP_DELAY_S)
	var travel := xf.origin - ball.global_position
	var spin := Vector3.UP.cross(travel)
	if spin.length_squared() > 0.000001:
		ball.global_rotate(spin.normalized(), spin.length() / HeatBall.RADIUS)
	ball.global_position = xf.origin
	ball.remote_motion = _velocity.length_squared() > 324.0 and dt > 0.0

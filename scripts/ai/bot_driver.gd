extends Node
class_name BotDriver

## Enemy AI. Drives a normal CarController through `override_in` — the exact same physics and
## weapons as the player, no cheating forces. Chase/attack, wall + obstacle avoidance via
## feeler rays, drift turns (which also earn Heat), nitro when lined up, stuck/flip recovery.

const BOUNDS := preload("res://scripts/world/arena_bounds.gd")
const ROUTES := preload("res://scripts/ai/frontier_routes.gd")

var car: RigidBody3D
var combat
var enabled := true

## Personality (randomised per bot by the game mode).
var aggression := 1.0       ## >1 commits to rams and rockets more
var aim_skill := 1.0        ## lower = more MG spread
var reaction := 0.25        ## s from lock to trigger
var rocket_chance := 0.9    ## per-second chance to fire a rocket when a good shot exists

var storm   ## Only assigned in offline Dust Crown.
var wing: Combatant   ## Offline Dust Duos only.
var goal_target = null
var seek = null              ## Vector3 to drive to instead (online salvage, tests); null = normal
var state := "hunt"
var dbg_goal := Vector3.ZERO

var _retarget_t := 0.0
var _stuck_t := 0.0
var _reverse_t := 0.0
var _reverse_steer := 1.0
var _lock_t := 0.0
var _wander := Vector3.ZERO
var _wander_t := 0.0
var _clock := 0.0
var _pulse_at := Vector3.ZERO
var _react_at := 0.0
var _clear_at := 0.0
var _weave_phase := 0.0
var _side := 1.0
var _drive_by_t := 0.0
var _drive_by := Vector3.ZERO
var _was_scouting := false
var _sector := Vector2.ZERO
var _roads: ROUTES
var _trail := PackedVector2Array()
var _destination := Vector2.INF
var _search_at := 0.0
var _next := 0
var _lining_up := false
var _engaged := 0.0
var _regroup := 0.0
var _last_lock
var _last_obstacle := {}
var _ray := PhysicsRayQueryParameters3D.new()
var _escape_t := 0.0
var _jturn_t := 0.0
var _jturn_steer := 0.0
var _jturn_cd := 0.0
var _loot_look_t := 0.0
var _loot: Dictionary = {}
## High ground (MapDef.perches): climb to a roof that is on the way, camp there and shoot down.
var climber := 0.6           ## 0..1 how keen this bot is on high ground (set from its own rng)
var _perch: Dictionary = {}  ## perch being climbed to / camped on, {} = none
var _perch_t := 0.0          ## s spent on the current perch attempt
var _camp_t := 0.0           ## s left camping once up
var _perch_cd := 4.0         ## s before the next high-ground decision
var _rng := RandomNumberGenerator.new()
const PERCH_REACH := 9.0
const PERCH_GIVE_UP_S := 32.0
var _camp_at := Vector3.ZERO
var perch_climbs := 0        ## climbs started / perches reached (tests read these)
var perch_tops := 0
## Progress watchdog: the speed-based stuck check misses a car that is high-centred and rocking
## (speed flickers above 2 m/s while going nowhere). Track distance from an anchor instead.
const PROGRESS_DIST := 4.0      ## m of travel that counts as progress
const PROGRESS_REVERSE_S := 2.0 ## no progress this long → reverse out with opposite lock
const PROGRESS_RESET_S := 6.0   ## still nothing → respawn-style reset (no death, no score)
## Only slow ticks count: a bot circling a target at speed stays near its anchor but isn't stuck.
const STUCK_SPEED := 4.0
var _anchor := Vector3.ZERO
var _no_progress_t := 0.0
var _next_unstick := PROGRESS_REVERSE_S
var _unstick_side := 1.0
var unstick_resets := 0


func _ready() -> void:
	car = get_parent() as RigidBody3D
	name = "Brain"
	combat = car.get_node_or_null("Combat")
	car.use_override = true
	_weave_phase = MatchRng.value() * TAU
	# Own stream: high-ground choices must not shift the shared MatchRng sequence.
	_rng.seed = hash(String(car.name)) ^ 0x5eed
	_side = 1.0 if cos(_weave_phase) >= 0.0 else -1.0
	climber = _rng.randf_range(0.35, 1.0)
	_perch_cd = _rng.randf_range(1.0, 6.0)
	if combat:
		if BOUNDS.radius > 400.0:
			combat.search_stride = 3
			var world := car.get_parent().get_node_or_null(MapRegistry.active().world_node_name)
			if world:
				_roads = ROUTES.for_world(world, BOUNDS.radius)
				_search_at = _weave_phase * 0.04
		combat.mg_spread_deg *= lerpf(2.2, 1.0, clampf(aim_skill, 0.0, 1.0))


## See the same danger zone as a human. Reaction time consumes part
## of the window. Only existing steering, throttle and Heat can help.
func warn_pulse(center: Vector3, delay: float) -> void:
	_pulse_at = center
	_react_at = _clock + reaction
	_clear_at = _clock + delay


func _physics_process(delta: float) -> void:
	_clock += delta
	if combat == null:
		combat = car.get_node_or_null("Combat")
		if combat == null:
			return
	if not enabled or not combat.alive:
		if _roads:
			# The clock ticks during countdown. Stagger the first searches
			# from release and never carry a route through a respawn.
			_search_at = _clock + _weave_phase * 0.04
			_trail.clear()
		car.override_in = {"throttle": 0.0, "steer": 0.0, "handbrake": false, "nitro": false}
		combat.want_mg = false
		combat.want_rocket = false
		return

	_retarget_t -= delta
	if combat.ceasefire != _was_scouting:
		_was_scouting = combat.ceasefire
		goal_target = null
		_retarget_t = 0.0
		_wander_t = 0.0
		_drive_by_t = 0.0
		_loot_look_t = 0.0
		if combat.ceasefire:
			_sector = Vector2.ZERO
			_engaged = 0.0
			_regroup = 0.0
	if _open_frontier():
		_break_pursuit(delta)
	else:
		_regroup = 0.0
	if not combat.ceasefire and (_retarget_t <= 0.0 or (goal_target != null and (
			not is_instance_valid(goal_target) or not goal_target.alive))):
		_pick_target()
		_retarget_t = 0.45 + 0.3 * _weave_phase / TAU

	var pos := car.global_position
	var helping := wing != null and wing.has_meta(&"duos_stranded")
	if helping and preload("res://scripts/game/local_rescues.gd").in_range(combat, wing):
		# Park for the same uninterrupted three seconds as a local player.
		# A deliberate rescue stop must never trigger stuck recovery.
		state = "rescue"
		_anchor = pos
		_no_progress_t = 0.0
		_stuck_t = 0.0
		_jturn_t = 0.0
		_reverse_t = 0.0
		_escape_t = 0.0
		car.override_in = {"throttle": clampf(-car.forward_speed * 0.35, -1, 1),
			"steer": 0.0, "handbrake": false, "nitro": false}
		_weapons(delta)
		return
	if _progress_watchdog(delta, pos):
		return
	var speed := car.linear_velocity.length()
	var dist := INF
	_drive_by_t -= delta
	var goal: Vector3
	if goal_target != null:
		var tc: RigidBody3D = goal_target.car
		dist = pos.distance_to(tc.global_position)
		goal = _intercept(tc, dist)
	else:
		state = "scout" if combat.ceasefire else "wander"
		_wander_t -= delta
		if _wander_t <= 0.0 or pos.distance_to(_wander) < 8.0:
			_wander = _patrol(pos)
			_wander_t = 6.0
		goal = _wander
		if _regroup > 0.0:
			state = "flee"

	# Commit to a supply run when alone or badly hurt. Avoid dogpiling on
	# uncollectable pads while scouting.
	_loot_look_t -= delta
	if _loot_look_t <= 0.0:
		_loot_look_t = 0.30 + _weave_phase * 0.02
		_loot = {} if combat.ceasefire else _want_loot(dist)
	if _loot.size() > 0:
		goal = _loot.position
		if state != "flee":
			state = "loot"

	if seek != null:
		goal = seek
		state = "loot"
	elif state != "flee" and (_loot.is_empty() or combat.health > 55.0):
		# A climb in progress beats a top-up trip; repairs still win when hurt.
		var high = _high_ground(delta, pos, dist)
		if high != null:
			goal = high

	if helping:
		goal = wing.car.global_position
		state = "rescue"
	elif wing and wing.alive and pos.distance_squared_to(wing.car.global_position) > 120.0 * 120.0 and dist > 40.0:
		# Don't disappear across the entire map on separate supply runs.
		goal = wing.car.global_position
		state = "regroup"

	if _clock < _clear_at and _clock >= _react_at:
		var outward := (pos - _pulse_at).slide(Vector3.UP).normalized()
		# Hold a crossing line through the zone instead of turning back
		# into it when already moving too fast for a sharp turn.
		var ahead := -car.global_basis.z
		if speed > 15.0 and ahead.dot(outward) > -0.9:
			outward = (ahead + outward * 0.55).normalized()
		goal = pos + outward * 32.0
		state = "flee"
	if storm != null:
		var safe: Vector3 = _storm_route(pos, goal)
		if safe != goal:
			goal = safe
			state = "escape"
			_perch = {}

	# Arena v2 (#23): goals on the Crown are reached via a ramp, not by ramming its wall.
	goal = MapRegistry.active().route(pos, goal)
	# Use the objective for speed decisions and the near point for steering.
	var objective := goal
	if _roads:
		goal = _follow_trail(pos, goal, speed)

	# Stay inside the arena: blend the goal toward the centre near the wall.
	var flat_r := Vector2(pos.x, pos.z).length()
	if flat_r > BOUNDS.radius - 18.0:
		var inward := -Vector3(pos.x, 0, pos.z).normalized()
		var outward_speed := -car.linear_velocity.dot(inward)
		if outward_speed > 0.0:
			goal = goal.lerp(pos + inward * 30.0, clampf((flat_r - (BOUNDS.radius - 18.0)) / 12.0, 0.0, 0.9))
	dbg_goal = goal
	if not _roads:
		objective = goal

	var steer := _steer_to(goal)
	var ang_err := absf(_angle_to(goal))
	var throttle := 1.0
	var handbrake := false
	if state == "attack":
		# Keep moving across the opponent's sights without charging head on.
		throttle = clampf(0.48 * aggression + (dist - 20.0) / 110.0, 0.4, 0.95)
	elif state == "scout" or state == "wander":
		throttle = 0.48 + 0.18 * aggression
	elif state == "loot" and pos.distance_squared_to(objective) < 24.0 * 24.0:
		throttle = 0.5
	elif state == "perch":
		# Camping: creep around the roof instead of launching off it.
		throttle = clampf(pos.distance_to(goal) / 9.0, 0.32, 0.6)
	if _roads and car.grounded_wheels > 1:
		# Ease off before a blind turn, keep traction on the long climbs.
		if ang_err > 0.65 and speed > 19.0:
			throttle = minf(throttle, 0.35)
		elif car.linear_velocity.y > 1.0 and speed < 18.0 and ang_err < 0.4:
			throttle = 1.0

	# A side approach to a narrow camp needs a turn before the door.
	if _lining_up and speed > 13.0 and car.forward_speed > 10.0:
		throttle = -0.65

	# Obstacle feelers.
	var avoid := _feelers(speed)
	if avoid.hit:
		steer = clampf(steer * 0.3 + avoid.steer, -1.0, 1.0)
		if avoid.close and speed > 18.0:
			throttle = 0.4

	# Drift-turn when the goal is behind us at speed: same handbrake the player uses.
	if ang_err > 1.9 and speed > 12.0:
		handbrake = true
		throttle = 0.8
	elif ang_err > 1.0 and speed > 9.0 and dist < 25.0 and goal_target != null:
		# Close-range dogfight: snap the tail round instead of orbiting the target forever.
		handbrake = true
		throttle = 0.9
	elif ang_err > 1.2 and speed > 26.0:
		throttle = 0.5
	# J-turn: target close behind and we're slow — reverse with opposite lock to swing the nose.
	_jturn_cd -= delta
	if goal_target != null and dist < 20.0 and ang_err > 1.4 and speed < 8.0 and _escape_t <= 0.0 \
			and _jturn_cd <= 0.0:
		_jturn_t = 0.9
		_jturn_cd = 2.5
		_jturn_steer = -signf(_angle_to(goal))
	if _jturn_t > 0.0:
		_jturn_t -= delta
		throttle = -1.0
		steer = _jturn_steer
		handbrake = false
		if ang_err < 0.6:
			_jturn_t = 0.0

	# Under fire: weave so incoming rockets can miss.
	if _clock - combat.last_hit_time < 1.2 and state != "flee" and not avoid.hit:
		steer = clampf(steer + sin(_clock * 4.0 + _weave_phase) * 0.45, -1.0, 1.0)

	# Stuck recovery: pinned against something → reverse out with opposite lock, then drive
	# forward steering the other way for a moment before chasing again.
	if _reverse_t > 0.0:
		_reverse_t -= delta
		if _reverse_t <= 0.0:
			_escape_t = 0.8
		car.override_in = {"throttle": -1.0, "steer": _reverse_steer, "handbrake": false, "nitro": false}
		_weapons(delta)
		return
	if _escape_t > 0.0:
		_escape_t -= delta
		throttle = 1.0
		steer = -_reverse_steer
		handbrake = false
	if absf(throttle) > 0.3 and speed < 2.0 and car.grounded_wheels > 0:
		_stuck_t += delta
		if _stuck_t > 0.8:
			_stuck_t = 0.0
			_jturn_t = 0.0
			var side := -signf(steer) if absf(steer) > 0.1 else MatchRng.sign_coin()
			if throttle > 0.0:
				_reverse_t = 1.3          # nosed into something: back out
				_reverse_steer = side
			else:
				_escape_t = 1.0           # backed into something: drive out forward
				_reverse_steer = side
	else:
		_stuck_t = maxf(_stuck_t - delta * 2.0, 0.0)

	if state == "rescue" and not avoid.hit:
		# Brake before the beacon, leaving room to drive away together.
		var gap := pos.distance_to(wing.car.global_position)
		if gap < 40 and car.forward_speed > clampf((gap - 8.0) * 0.65, 3.0, 20.0):
			throttle = -0.9
			handbrake = false

	# Nitro: lined up, far away, Heat to spare (keep a rocket's worth in reserve).
	var nitro: bool = (state == "hunt" or state == "ram") and ang_err < 0.18 and \
		car.heat > combat.rocket_heat_cost + 25.0 and not handbrake and not avoid.hit

	if state == "escape" or state == "flee":
		nitro = ang_err < 0.24 and pos.distance_to(objective) > 24.0 and not handbrake and not avoid.hit
	car.override_in = {"throttle": throttle, "steer": steer, "handbrake": handbrake, "nitro": nitro}
	_weapons(delta)


## Commit to a passing lane for the last few metres. Steering at a constantly
## moving tangent right up to contact would make both cars orbit indefinitely.
func _intercept(rival: RigidBody3D, dist: float) -> Vector3:
	var pos := car.global_position
	var to := rival.global_position - pos
	to.y = 0.0
	var dir := to.normalized()
	if combat.health < 0.38 * combat.max_health and goal_target.health > combat.health + 18.0 and dist < 48.0:
		state = "flee"
		return pos - dir.rotated(Vector3.UP, _side * 0.8) * 50.0
	if _drive_by_t > 0.0:
		state = "pass"
		return _drive_by
	var intercept := rival.global_position + rival.linear_velocity * minf(dist / 50.0, 0.7)
	var facing := rival.global_basis.z.dot(dir)
	if aggression > 1.1 and facing < 0.35 and dist < 32.0 and combat.health > 55.0:
		state = "ram"
		return intercept
	if dist < 15.0:
		state = "pass"
		_drive_by_t = 0.8
		_drive_by = pos - car.global_basis.z * 26.0 + dir.cross(Vector3.UP) * _side * 12.0
		return _drive_by
	state = "attack" if dist < 65.0 else "hunt"
	var gap := (6.0 + 5.0 * maxf(facing, 0.0)) / maxf(aggression, 0.7)
	return intercept + dir.cross(Vector3.UP) * _side * gap


func _open_frontier() -> bool:
	return storm != null and BOUNDS.radius > 400.0 and storm.radius > 320.0


## The grid handles kilometre-scale detours. The last metres, including
## driving up a ramp or through a narrow gate, stay with the feelers.
func _follow_trail(pos: Vector3, goal: Vector3, speed: float) -> Vector3:
	var here := Vector2(pos.x, pos.z)
	var requested := Vector2(goal.x, goal.z)
	var dest := _roads.approach(here, requested)
	_lining_up = dest != requested and here.distance_squared_to(dest) < 40 * 40
	goal.x = dest.x
	goal.z = dest.y
	if here.distance_squared_to(dest) < 16.0 * 16.0:
		_trail.clear()
		return goal
	if _clock >= _search_at:
		var changed := dest.distance_squared_to(_destination) > 18.0 * 18.0
		var lost := _next >= _trail.size() or here.distance_squared_to(_trail[_next]) > 38.0 * 38.0
		if changed or lost:
			_trail = _roads.path(here, dest)
			_destination = dest
			_next = 0
			_search_at = _clock + 0.35
	if _next >= _trail.size() or dest.distance_squared_to(_destination) > 110.0 * 110.0:
		return goal
	var lead := clampf(8.0 + speed * 0.39, 10.0, 22.0)
	if here.distance_squared_to(dest) < 38 * 38:
		lead = 9.0
	while _next < _trail.size() and here.distance_squared_to(_trail[_next]) < lead * lead:
		_next += 1
	if _next + 1 >= _trail.size():
		return goal
	var p := _trail[_next]
	return Vector3(p.x, pos.y, p.y)


## Make one pass, then break for supplies or the home sector. Shorten the
## pursuit when hurt. Stop breaking off once the smaller eyes force a duel.
func _break_pursuit(delta: float) -> void:
	_regroup = maxf(0.0, _regroup - delta)
	if not is_instance_valid(goal_target):
		_engaged = 0.0
		return
	_engaged += delta
	if _engaged < 5.0 * aggression and combat.health > 0.55 * combat.max_health:
		return
	goal_target = null
	_engaged = 0.0
	_wander_t = 0.0
	_regroup = 8.0 + 3.0 * cos(_weave_phase)


func _patrol(pos: Vector3) -> Vector3:
	# Follow the perimeter during truce, then sweep different arcs of the
	# eye when out of contact. Never use a distant rival as a waypoint.
	if combat.ceasefire or (storm != null and BOUNDS.radius > 400.0):
		var center: Vector2 = storm.center if storm != null else Vector2.ZERO
		var radius: float = storm.radius if storm != null else BOUNDS.radius
		var offset := Vector2(pos.x, pos.z) - center
		if _open_frontier():
			# Anchor to the actual spread start. Outer seats work the perimeter,
			# inner seats scout the farms, on independent arcs and clocks.
			if _sector.is_zero_approx():
				_sector = offset / radius
			var phase := _weave_phase + _clock * (0.10 + 0.04 * aggression)
			var depth := clampf(_sector.length() + 0.09 * sin(phase), 0.32, 0.91)
			var bearing := _sector.angle() + _side * 0.29 * cos(phase)
			var sweep := center + Vector2.from_angle(bearing) * radius * depth
			return Vector3(sweep.x, 0.0, sweep.y)
		var angle := offset.angle() if offset.length() > 5.0 else _weave_phase
		angle += _side * minf(0.95, 240.0 / maxf(radius, 1.0))
		var ring := _rng.randf_range(0.4, 0.8) * radius
		var at := center + Vector2.from_angle(angle) * ring
		return Vector3(at.x, 0.0, at.y)
	var md := MapRegistry.active()
	if not md.waypoints.is_empty():
		return md.waypoints[MatchRng.index(md.waypoints.size())].pos
	var a := MatchRng.value() * TAU
	var r := MatchRng.frange(md.wander_ring.x, md.wander_ring.y)
	return Vector3(cos(a) * r, 0.0, sin(a) * r)


## A long crossing needs a head start. Estimate travel time to the forecast
## safe edge and take a line to a nearby sector instead of all aiming at centre.
func _storm_route(pos: Vector3, goal: Vector3) -> Vector3:
	if BOUNDS.radius <= 400.0 or storm.radius < 90.0:
		return storm.safe_goal(pos, goal, car.linear_velocity, aggression)
	var here := Vector2(pos.x, pos.z)
	var ahead := here + Vector2(car.linear_velocity.x, car.linear_velocity.z) * 1.3
	var offset: Vector2 = here - storm.next_center
	var gap: float = offset.length() - storm.next_radius
	var travel := gap / 12.0 + 9.0 / maxf(aggression, 0.5)
	var danger: bool = maxf(here.distance_to(storm.center), ahead.distance_to(storm.center)) > storm.radius - 14.0
	if danger or (storm.closing and gap > 0.0 and storm.remaining < travel):
		var route: Vector2 = storm.next_center + offset.rotated(_side * 0.15).limit_length(storm.next_radius * 0.7)
		return Vector3(route.x, 0.0, route.y)
	var dest := Vector2(goal.x, goal.z)
	if dest.distance_to(storm.center) > storm.radius - 10.0:
		var inside: Vector2 = storm.center + (dest - storm.center).limit_length(storm.radius * 0.8)
		return Vector3(inside.x, 0.0, inside.y)
	return goal


## Returns true when it took over the car this tick.
func _progress_watchdog(delta: float, pos: Vector3) -> bool:
	if pos.distance_to(_anchor) > PROGRESS_DIST or state == "perch":
		_anchor = pos
		_no_progress_t = 0.0
		_next_unstick = PROGRESS_REVERSE_S
		return false
	if car.linear_velocity.length() < STUCK_SPEED:
		_no_progress_t += delta
	if _no_progress_t > PROGRESS_RESET_S:
		combat.unstick_reset()
		unstick_resets += 1
		_anchor = car.global_position
		_no_progress_t = 0.0
		_next_unstick = PROGRESS_REVERSE_S
		_reverse_t = 0.0
		_escape_t = 0.0
		_jturn_t = 0.0
		return true
	if _no_progress_t > _next_unstick and _reverse_t <= 0.0 and _escape_t <= 0.0 and _jturn_t <= 0.0 \
			and car.linear_velocity.length() < 1.5:
		# Alternate the side each attempt so a car wedged one way doesn't repeat the same move.
		_unstick_side = -_unstick_side
		_jturn_t = 0.0
		if car.forward_speed > 0.5 or MatchRng.value() < 0.6:
			_reverse_t = 1.5
			_reverse_steer = _unstick_side
		else:
			_escape_t = 1.2
			_reverse_steer = _unstick_side
		_next_unstick = _no_progress_t + 1.8   # give the manoeuvre time before trying again
	return false


func _weapons(delta: float) -> void:
	if not combat.ceasefire:
		_specials(delta)
	var lock = null if combat.ceasefire else combat.target
	if lock != _last_lock:
		_lock_t = 0.0
		_last_lock = lock
	if lock == null:
		_lock_t = 0.0
		combat.want_mg = false
		combat.want_rocket = false
		return
	_lock_t += delta
	var can_fire := _lock_t >= reaction
	# Opening laps are for gearing up. Return fire immediately if ambushed,
	# shoot in short bursts and save heat for escape until the eye tightens.
	if storm != null and (storm.age < 65.0 or storm.radius > 120.0):
		var opening: bool = combat.last_attacker == null and storm.age < 12.0 / aggression
		var burst := 0.45 + 0.4 * aggression
		can_fire = can_fire and not opening and fmod(_clock + _weave_phase, 2.5) < burst
	var to: Vector3 = lock.car.global_position - car.global_position
	var fwd := -car.global_transform.basis.z
	var a := Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z))
	combat.want_mg = can_fire and absf(a) < deg_to_rad(16.0) and to.length() < 95.0
	combat.want_rocket = false
	if can_fire and car.heat >= combat.rocket_heat_cost and to.length() > 8.0 and to.length() < 80.0 \
			and absf(a) < deg_to_rad(14.0):
		# Save rockets for settled long locks while the supply lanes are open.
		var rate := 2.0
		if _open_frontier():
			if _lock_t < 0.7:
				return
			rate = 0.8
		if MatchRng.value() < rocket_chance * aggression * delta * rate:
			combat.want_rocket = true


## A ready pickup worth diverting for, or {} — the field is optional so tools without one work.
## Arena v2 (#23): need-weighted (PickupField.best_for) — hurt -> repair, poor -> turbo, unarmed ->
## special weapons, the power missile on the Crown most of all.
func _want_loot(dist_to_target: float) -> Dictionary:
	var field = get_tree().get_first_node_in_group("pickup_field")
	if field == null or not is_instance_valid(field):
		return {}
	if field.has_method("best_for"):
		var distance := dist_to_target
		if combat.health < 40.0 or (storm != null and storm.age < 12.0 / aggression):
			# Commit to an initial supply run, or a repair even during close combat.
			distance = 100.0
		var reach := 220.0 if BOUNDS.radius > 400.0 else 90.0
		if _open_frontier() and combat.health > 55.0:
			reach = 145.0
		var loot: Dictionary = field.best_for(combat, distance, reach)
		if storm != null:
			return storm.loot_for(combat, loot, dist_to_target, aggression)
		return loot
	var poor: bool = car.heat < combat.rocket_heat_cost + 5.0
	var hurt: bool = combat.health < 55.0
	if not poor and not hurt:
		return {}
	if dist_to_target < 22.0:
		return {}
	var s: Dictionary = field.nearest_ready(car.global_position, 75.0)
	if s.is_empty() or (s.kind == "repair" and not hurt):
		return {}
	return s


## Special weapons (#23): pick the right tool for the shot, then pull the trigger.
var _special_t := 0.0

func _specials(delta: float) -> void:
	var sp = car.get_node_or_null("Specials")
	if sp == null or not sp.has_any() or sp.frozen > 0.0:
		return
	_special_t -= delta
	if _special_t > 0.0:
		return
	var fwd := -car.global_transform.basis.z
	var pick := ""
	if sp.count("special") > 0 and sp.signature_in_range():
		pick = "special"
	# Mines: someone on our tail.
	if pick == "" and sp.count("mines") > 0:
		for c in get_tree().get_nodes_in_group("combatant"):
			if c == combat or not c.alive or Combatant.allied(c, combat):
				continue
			var to: Vector3 = c.car.global_position - car.global_position
			if to.length() < 26.0 and absf(Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z))) > deg_to_rad(140.0):
				pick = "mines"
				break
	var lock = combat.target
	if pick == "" and lock != null and is_instance_valid(lock) and lock.alive:
		if _open_frontier() and (lock != _last_lock or _lock_t < 0.55):
			return
		var to: Vector3 = lock.car.global_position - car.global_position
		var d := to.length()
		var a := absf(Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z)))
		if sp.count("power") > 0 and d < 55.0 and a < deg_to_rad(10.0):
			pick = "power"
		elif sp.count("freeze") > 0 and d < 50.0 and lock.shield <= 0.0 and SpecialWeapons.guard_left(lock) <= 0.0:
			pick = "freeze"
		elif sp.count("homing") > 0 and d < 80.0:
			pick = "homing"
		elif sp.count("napalm") > 0 and d > 10.0 and d < 60.0 and a < deg_to_rad(20.0):
			pick = "napalm"
	if pick == "":
		_special_t = 0.2
		return
	# Reaction + a little hesitation so five bots don't unload in the same frame.
	_special_t = MatchRng.frange(0.5, 1.4) / maxf(aggression, 0.3)
	if _open_frontier():
		_special_t += 1.6
	sp.select(pick)
	sp.fire()


## High ground goal for this tick, or null. A perch is taken when it is roughly on the way to the
## target (or while wandering); once up, the bot circles the roof for a few seconds and shoots
## down before dropping back into the fight.
func _high_ground(delta: float, pos: Vector3, dist: float):
	var md := MapRegistry.active()
	if md.perches.is_empty():
		return null
	_perch_cd -= delta
	if _perch.is_empty():
		if _perch_cd > 0.0:
			return null
		_perch_cd = _rng.randf_range(3.0, 6.0)
		var close: bool = goal_target != null and dist < 24.0
		if close or combat.health < 35.0 or _rng.randf() > 0.5 + 0.5 * climber:
			return null
		var best := {}
		var best_cost := INF
		for p in md.perches:
			var to_perch := Vector2(p.pos.x - pos.x, p.pos.z - pos.z).length()
			var cost := to_perch
			if goal_target != null:
				var tp: Vector3 = goal_target.car.global_position
				var direct := Vector2(tp.x - pos.x, tp.z - pos.z).length()
				var via := to_perch + Vector2(tp.x - p.pos.x, tp.z - p.pos.z).length()
				if via > direct * 1.7 + 35.0:
					continue
				cost = via - direct
			if to_perch > 110.0:
				continue
			if cost < best_cost:
				best_cost = cost
				best = p
		if best.is_empty():
			return null
		_perch = best
		perch_climbs += 1
		_perch_t = 0.0
		_camp_t = 0.0
	var perch: Vector3 = _perch.pos
	_perch_t += delta
	# Anywhere on the perch's level near it counts: camp where we topped out, not on a exact spot.
	var up := pos.y > perch.y - 1.6 and Vector2(pos.x - perch.x, pos.z - perch.z).length() < PERCH_REACH + 22.0
	if up and _camp_t <= 0.0 and _perch_t < 900.0:
		_camp_t = _rng.randf_range(8.0, 14.0) * lerpf(0.75, 1.3, climber)
		_perch_t = 1000.0   # marks "reached"
		perch_tops += 1
		_camp_at = pos.lerp(Vector3(perch.x, perch.y, perch.z), 0.8)
	if _perch_t >= 1000.0:
		_camp_t -= delta
		var near: bool = goal_target != null and dist < 16.0
		if _camp_t <= 0.0 or near or not up or _clock - combat.last_hit_time < 0.3 and combat.health < 40.0:
			_perch = {}
			_perch_cd = _rng.randf_range(4.0, 9.0)
			return null
		state = "perch"
		# Circle the roof slowly; aim the nose at the target when there is one below.
		var a := _clock * 0.7 + _weave_phase
		var orbit := _camp_at + Vector3(cos(a), 0, sin(a)) * 3.0
		if goal_target != null:
			var tp: Vector3 = goal_target.car.global_position
			orbit = _camp_at + (Vector3(tp.x, _camp_at.y, tp.z) - _camp_at).normalized() * 3.0
		return orbit
	if _perch_t > PERCH_GIVE_UP_S:
		_perch = {}
		_perch_cd = _rng.randf_range(8.0, 14.0)
		return null
	state = "climb"
	return perch


func _pick_target() -> void:
	if _open_frontier() and _regroup > 0.0:
		goal_target = null
		return
	var reach := 80.0 if _open_frontier() else 125.0
	var best = null
	var best_d := INF
	var pos := car.global_position
	# Answer a recent attacker. Drop the grudge if they break contact.
	var la = combat.last_attacker
	if _clock - combat.last_hit_time < 4.0 and is_instance_valid(la) and la.alive and pos.distance_to(la.car.global_position) < 70.0:
		goal_target = la
		return
	for c in get_tree().get_nodes_in_group("combatant"):
		if c == combat or not c.alive or Combatant.allied(c, combat):
			continue
		var to: Vector3 = c.car.global_position - pos
		var d := to.length()
		# On the wide map, a farm or a dune breaks pursuit. Sight checks
		# happen on retarget, not per frame. Don't single out human players.
		if BOUNDS.radius > 400.0 and (d > reach or (d > 35.0 and not combat.has_line_of_sight(c))):
			continue
		var heading := -car.global_basis.z.dot(to.normalized())
		d *= 1.0 - 0.35 * heading
		if c == goal_target:
			d *= 0.72
		if c.target != null and c.target != combat:
			d *= 1.20
		if d < best_d:
			best_d = d
			best = c
	goal_target = best


func _angle_to(p: Vector3) -> float:
	var local: Vector3 = car.global_transform.affine_inverse() * p
	# Forward is -Z; positive = target to the left (+steer turns left).
	return atan2(-local.x, -local.z)


var _turn_commit := 0.0

func _steer_to(p: Vector3) -> float:
	var a := _angle_to(p)
	# Goal (nearly) straight behind: atan2 flips between +PI and -PI every frame, which would
	# leave the wheel chattering and the car never turning. Commit to one direction instead.
	if absf(a) > 2.4:
		if _turn_commit == 0.0:
			_turn_commit = signf(a) if absf(a) < PI - 0.05 else MatchRng.sign_coin()
		a = _turn_commit * PI
	elif absf(a) < 1.6:
		_turn_commit = 0.0
	if car.forward_speed < -1.0:
		a = -a
	return clampf(a * 2.2, -1.0, 1.0)


func _feelers(speed: float) -> Dictionary:
	# On the long open stretches of Wafra sample at 30 Hz. A detected
	# obstacle always returns the driver to full-rate avoidance.
	if BOUNDS.radius > 400.0 and not _last_obstacle.is_empty() and not _last_obstacle.hit:
		var clear := _last_obstacle
		_last_obstacle = {}
		return clear
	var space := car.get_world_3d().direct_space_state
	var basis := car.global_transform.basis
	# Low enough (~0.45 m) to see drums, tyre stacks, crates and barriers, not just containers.
	var origin := car.global_position - car.global_transform.basis.y * 0.25
	var length := clampf(7.0 + speed * 0.55, 7.0, 30.0)
	var exclude: Array[RID] = [car.get_rid()]
	if state == "ram" and goal_target != null and is_instance_valid(goal_target):
		exclude.append(goal_target.car.get_rid())   # never "avoid" the car we want to ram
	_ray.from = origin
	_ray.collision_mask = 1
	_ray.exclude = exclude
	var res := {"hit": false, "steer": 0.0, "close": false}
	var dists := {}
	for deg in [-32.0, 0.0, 32.0]:
		var dir: Vector3 = (-basis.z).rotated(Vector3.UP, deg_to_rad(deg))
		dir.y = 0.0
		_ray.to = origin + dir.normalized() * length
		var h := space.intersect_ray(_ray)
		var d := length
		if not h.is_empty():
			var n: Vector3 = h.get("normal", Vector3.UP)
			if n.y < 0.6:   # ignore ramps and the ground — only walls count
				d = origin.distance_to(h.position)
		dists[deg] = d
	var left: float = dists[32.0]
	var right: float = dists[-32.0]
	var center: float = dists[0.0]
	# Note: +deg rotates forward toward the car's left (+steer).
	if center < length or left < length * 0.7 or right < length * 0.7:
		res.hit = true
		var push := (left - right) / length
		if center < length and absf(push) < 0.15:
			push = 1.0 if left >= right else -1.0
		res.steer = clampf(push * 2.0, -1.0, 1.0)
		res.close = center < length * 0.45
	_last_obstacle = res
	return res

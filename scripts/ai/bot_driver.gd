extends Node
class_name BotDriver

## Enemy AI. Drives a normal CarController through `override_in` — the exact same physics and
## weapons as the player, no cheating forces. Chase/attack, wall + obstacle avoidance via
## feeler rays, drift turns (which also earn Heat), nitro when lined up, stuck/flip recovery.

const BOUNDS := preload("res://scripts/world/arena_bounds.gd")

var car: RigidBody3D
var combat
var enabled := true

## Personality (randomised per bot by the game mode).
var aggression := 1.0       ## >1 commits to rams and rockets more
var aim_skill := 1.0        ## lower = more MG spread
var reaction := 0.25        ## s from lock to trigger
var rocket_chance := 0.9    ## per-second chance to fire a rocket when a good shot exists

var storm   ## Only assigned in offline Dust Crown.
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
var _weave_phase := 0.0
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
	climber = _rng.randf_range(0.35, 1.0)
	_perch_cd = _rng.randf_range(1.0, 6.0)
	if combat:
		combat.mg_spread_deg *= lerpf(2.2, 1.0, clampf(aim_skill, 0.0, 1.0))


func _physics_process(delta: float) -> void:
	_clock += delta
	if combat == null:
		combat = car.get_node_or_null("Combat")
		if combat == null:
			return
	if not enabled or not combat.alive:
		car.override_in = {"throttle": 0.0, "steer": 0.0, "handbrake": false, "nitro": false}
		combat.want_mg = false
		combat.want_rocket = false
		return

	_retarget_t -= delta
	if _retarget_t <= 0.0 or goal_target == null or not is_instance_valid(goal_target) or not goal_target.alive:
		_pick_target()
		_retarget_t = 0.6

	var pos := car.global_position
	if _progress_watchdog(delta, pos):
		return
	var fwd := -car.global_transform.basis.z
	var speed := car.linear_velocity.length()
	var dist := 0.0
	var goal: Vector3
	if goal_target != null:
		var tc: RigidBody3D = goal_target.car
		dist = pos.distance_to(tc.global_position)
		var lead := clampf(dist / 40.0, 0.0, 1.2)
		goal = tc.global_position + tc.linear_velocity * lead
		state = "attack" if dist < 60.0 else "hunt"
		# Low health and outgunned: break off and circle away for a moment (kite / flee).
		if combat.health < 30.0 and goal_target.health > combat.health + 25.0 and dist < 30.0:
			state = "flee"
			var away := (pos - tc.global_position)
			away.y = 0
			goal = pos + away.normalized().rotated(Vector3.UP, 0.9) * 30.0
	else:
		state = "wander"
		_wander_t -= delta
		if _wander_t <= 0.0 or pos.distance_to(_wander) < 8.0:
			# Map hints (#33): wander between the map's waypoints, else in its wander ring.
			var md := MapRegistry.active()
			if md.waypoints.size() > 0:
				_wander = md.waypoints[MatchRng.index(md.waypoints.size())].pos
			else:
				var a := MatchRng.value() * TAU
				var r := MatchRng.frange(md.wander_ring.x, md.wander_ring.y)
				_wander = Vector3(cos(a) * r, 0.0, sin(a) * r)
			_wander_t = 6.0
		goal = _wander

	# Loot when it matters: hurt, or too poor to shoot. Never abandon a close fight for it.
	_loot_look_t -= delta
	if _loot_look_t <= 0.0:
		_loot_look_t = 0.35
		_loot = _want_loot(dist)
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

	if storm != null:
		var safe: Vector3 = storm.safe_goal(pos, goal, car.linear_velocity, aggression)
		if safe != goal:
			goal = safe
			state = "escape"
			_perch = {}

	# Arena v2 (#23): goals on the Crown are reached via a ramp, not by ramming its wall.
	goal = MapRegistry.active().route(pos, goal)

	# Stay inside the arena: blend the goal toward the centre near the wall.
	var flat_r := Vector2(pos.x, pos.z).length()
	if flat_r > BOUNDS.radius - 18.0:
		var inward := -Vector3(pos.x, 0, pos.z).normalized()
		var outward_speed := -car.linear_velocity.dot(inward)
		if outward_speed > 0.0:
			goal = goal.lerp(pos + inward * 30.0, clampf((flat_r - (BOUNDS.radius - 18.0)) / 12.0, 0.0, 0.9))
	dbg_goal = goal

	var steer := _steer_to(goal)
	var ang_err := absf(_angle_to(goal))
	var throttle := 1.0
	var handbrake := false
	if state == "perch":
		# Camping: creep around the roof instead of launching off it.
		throttle = clampf(pos.distance_to(goal) / 9.0, 0.32, 0.6)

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
		_weapons(delta, dist)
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

	# Nitro: lined up, far away, Heat to spare (keep a rocket's worth in reserve).
	var nitro: bool = state != "perch" and goal_target != null and ang_err < 0.18 and dist > 30.0 and \
		car.heat > combat.rocket_heat_cost + 25.0 and not handbrake

	if state == "escape":
		nitro = ang_err < 0.24 and pos.distance_to(goal) > 24.0 and not handbrake and not avoid.hit
	car.override_in = {"throttle": throttle, "steer": steer, "handbrake": handbrake, "nitro": nitro}
	_weapons(delta, dist)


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


func _weapons(delta: float, dist: float) -> void:
	_specials(delta)
	var lock = combat.target
	if lock == null:
		_lock_t = 0.0
		combat.want_mg = false
		combat.want_rocket = false
		return
	_lock_t += delta
	var can_fire := _lock_t >= reaction
	# Opening laps are for gearing up. Return fire immediately if ambushed,
	# shoot in short bursts and save heat for escape until the eye tightens.
	if storm != null and storm.age < 65.0:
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
		if MatchRng.value() < rocket_chance * aggression * delta * 2.0:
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
		if storm != null and (storm.age < 12.0 / aggression or combat.health < 40.0):
			# Commit to an initial supply run, or a repair even during close combat.
			distance = 100.0
		var loot: Dictionary = field.best_for(combat, distance)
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
		var to: Vector3 = lock.car.global_position - car.global_position
		var d := to.length()
		var a := absf(Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z)))
		if sp.count("power") > 0 and d < 55.0 and a < deg_to_rad(10.0):
			pick = "power"
		elif sp.count("freeze") > 0 and d < 50.0:
			pick = "freeze"
		elif sp.count("homing") > 0 and d < 80.0:
			pick = "homing"
		elif sp.count("napalm") > 0 and d > 10.0 and d < 40.0 and a < deg_to_rad(20.0):
			pick = "napalm"
	if pick == "":
		_special_t = 0.2
		return
	# Reaction + a little hesitation so five bots don't unload in the same frame.
	_special_t = MatchRng.frange(0.5, 1.4) / maxf(aggression, 0.3)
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
		_camp_t = _rng.randf_range(6.0, 11.0) * lerpf(0.75, 1.3, climber)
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
	var best = null
	var best_d := INF
	var pos := car.global_position
	# Grudge: whoever hit us last, if they're close enough to answer.
	var la = combat.last_attacker
	if la != null and is_instance_valid(la) and la.alive and pos.distance_to(la.car.global_position) < 70.0:
		goal_target = la
		return
	for c in get_tree().get_nodes_in_group("combatant"):
		if c == combat or not c.alive or Combatant.allied(c, combat):
			continue
		var d := pos.distance_to(c.car.global_position)
		if c == goal_target:
			d *= 0.7   # stickiness
		if c.is_player and storm == null:
			d *= 0.85  # slight bias: the player is the show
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
	var space := car.get_world_3d().direct_space_state
	var basis := car.global_transform.basis
	# Low enough (~0.45 m) to see drums, tyre stacks, crates and barriers, not just containers.
	var origin := car.global_position - car.global_transform.basis.y * 0.25
	var length := clampf(7.0 + speed * 0.55, 7.0, 30.0)
	var exclude: Array[RID] = [car.get_rid()]
	if goal_target != null and is_instance_valid(goal_target):
		exclude.append(goal_target.car.get_rid())   # never "avoid" the car we want to ram
	var res := {"hit": false, "steer": 0.0, "close": false}
	var dists := {}
	for deg in [-32.0, 0.0, 32.0]:
		var dir: Vector3 = (-basis.z).rotated(Vector3.UP, deg_to_rad(deg))
		dir.y = 0.0
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir.normalized() * length, 1)
		q.exclude = exclude
		var h := space.intersect_ray(q)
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
	return res

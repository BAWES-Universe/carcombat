extends SceneTree
# Free-for-all soak: 4 bots + an autopiloted player fight for 45 s of game time.
# Asserts the AI actually fights (kills happen), stays inside the arena and doesn't get stuck.
# Usage: godot --headless --path . -s tools/brawl_test.gd   (add --fixed-fps 60 to run faster)

const BOUNDS := preload("res://scripts/world/arena_bounds.gd")
const DURATION := 45.0

var _scene
var _game
var _t := 0.0
var _fails := 0
var _max_r := 0.0
var _still := {}       ## combatant -> seconds alive while nearly stationary
var _dist := {}        ## combatant -> metres driven
var _last := {}
var _rockets := 0


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"bots": 4, "autostart": true, "countdown": 0.0, "hitstop": false,
		"player_autopilot": true, "kill_target": 99, "round_time": 999.0}
	root.add_child(_scene)
	print("BRAWL_START")


func _process(delta: float) -> bool:
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		if _game == null or _game.bots.is_empty():
			return false
		for c in _game.combatants:
			_still[c] = 0.0
			_dist[c] = 0.0
			_last[c] = c.car.global_position
			c.hit_taken.connect(func(i):
				if i.get("weapon", "") == "ROCKET":
					_rockets += 1)
		return false
	_t += delta
	for c in _game.combatants:
		var p: Vector3 = c.car.global_position
		_max_r = maxf(_max_r, Vector2(p.x, p.z).length())
		if c.alive:
			_dist[c] += p.distance_to(_last[c])
			if c.car.linear_velocity.length() < 1.0:
				_still[c] += delta
		_last[c] = p
	if "--debug" in OS.get_cmdline_user_args() and int(_t * 60.0) % 60 == 0:
		for c in _game.combatants:
			var br = c.car.get_node_or_null("Brain")
			var gt = br.goal_target if br else null
			print("    %5.1f %-6s %s v=%4.1f st=%-6s heat=%3d hp=%3d in=%s tgt=%s d=%.0f lock=%s" % [_t, c.display_name,
				c.car.global_position.snapped(Vector3(0.1, 0.1, 0.1)), c.car.linear_velocity.length(), br.state if br else "-",
				int(c.car.heat), int(c.health), c.car.override_in, gt.display_name if gt else "-",
				c.car.global_position.distance_to(gt.car.global_position) if gt else -1.0, c.target != null])
	if int(_t * 60.0) % 600 == 0:
		var line := "  t=%.0f " % _t
		for c in _game.combatants:
			line += "%s k%d d%d hp%d | " % [c.display_name, c.kills, c.deaths, int(c.health)]
		print(line)
	if _t >= DURATION:
		var kills := 0
		for c in _game.combatants:
			kills += c.kills
			print("BRAWL_CAR ", c.display_name, " kills=", c.kills, " deaths=", c.deaths, " shots=", c.shots_fired,
				" hits=", c.hits_landed, " driven_m=", "%.0f" % _dist[c], " still_s=", "%.1f" % _still[c],
				" unstick_resets=", (c.car.get_node("Brain").unstick_resets if c.car.has_node("Brain") else 0))
		print("BRAWL_SUMMARY kills=", kills, " rocket_hits=", _rockets, " max_r=", "%.1f" % _max_r)
		_check("bots score kills in a 45 s free-for-all (>= 3)", kills >= 3)
		_check("rockets get used and land", _rockets >= 2)
		_check("nobody leaves the arena", _max_r < BOUNDS.RADIUS + 1.0)
		var worst := 0.0
		var least := INF
		for c in _game.combatants:
			worst = maxf(worst, _still[c])
			least = minf(least, _dist[c])
		_check("no car sits stuck for more than 12 s", worst < 12.0)
		_check("every car keeps driving (> 250 m each)", least > 250.0)
		print("BRAWL_DONE fails=", _fails)
		quit(_fails)
		return true
	return false


func _check(label: String, ok: bool) -> void:
	if ok:
		print("  PASS ", label)
	else:
		print("  FAIL ", label)
		_fails += 1

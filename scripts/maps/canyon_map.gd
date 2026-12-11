extends MapDef

## Map 2: Rust Canyon (#33). Geometry: scripts/world/canyon.gd. What makes it different from the
## Junkyard: a long, two-way-exposed causeway (the Spine) instead of a 4-ramp platform, solid
## mesas that split the ring into lanes, an east-west canyon axis, red rock under a hot sky.

const C := preload("res://scripts/world/canyon.gd")


func _init() -> void:
	id = "canyon"
	display_name = "Rust Canyon"
	description = "Abandoned oil field in a red-rock canyon. The power missile sits in the middle of the Spine, a causeway exposed from both sides with a ramp at each end only."
	thumbnail = "res://assets/maps/canyon_thumb.jpg"
	seed = 7319
	bounds_radius = 92.0
	kill_floor_y = -5.0
	world_node_name = "Canyon"
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "king_of_the_hill",
		"capture_the_flag", "battle_royale", "car_soccer"])
	player_start = {"pos": Vector3(44.0, 1.2, 10.0), "yaw": PI * 0.5}   # east of the Spine, facing it

	# FFA: inner ring r 28 and outer ring r 62, on angles clear of the Spine and the rocks.
	var k := 0
	for a in [25.0, 65.0, 115.0, 155.0, 205.0, 245.0, 295.0, 335.0]:
		spawns.append({"id": "ffa_%02d" % k, "group": GROUP_FFA, "pos": C.at(a, 28.0) + Vector3(0.0, 1.3, 0.0)})
		k += 1
	for a in [0.0, 70.0, 90.0, 160.0, 180.0, 250.0, 270.0, 340.0]:
		spawns.append({"id": "ffa_%02d" % k, "group": GROUP_FFA, "pos": C.at(a, 62.0) + Vector3(0.0, 1.3, 0.0)})
		k += 1
	for i in 4:   # teams start at the two open ends of the canyon
		spawns.append({"id": "team_a_%d" % i, "group": GROUP_TEAM_A, "pos": Vector3(-80.0, 1.3, -9.0 + 6.0 * i)})
		spawns.append({"id": "team_b_%d" % i, "group": GROUP_TEAM_B, "pos": Vector3(80.0, 1.3, -9.0 + 6.0 * i)})

	var spots := [
		["power", Vector3(0.0, C.SPINE_H, 0.0)],     # middle of the Spine: exposed from both sides
		["homing", Vector3(42.0, 0.0, 0.0)],         # east ramp foot
		["freeze", Vector3(-42.0, 0.0, 0.0)],        # west ramp foot
		["napalm", Vector3(0.0, 0.0, -24.0)],        # north derrick gate
		["heat", Vector3(0.0, 0.0, 24.0)],           # south derrick gate
		["heat", C.at(30.0, 34.0)],
		["heat", C.at(210.0, 34.0)],
		["mines", Vector3(0.0, 0.0, -77.0)],         # north kicker landing
		["shield", Vector3(0.0, 0.0, 77.0)],         # south kicker landing
		["repair", C.at(45.0, 80.0)],                # dead end behind the NE mesa
		["repair", C.at(225.0, 80.0)],               # dead end behind the SW mesa
		["homing", C.at(135.0, 64.0)],               # behind the NW hoodoo
		["mines", C.at(315.0, 64.0)],                # behind the SE hoodoo
	]
	var n := {}
	for s in spots:
		n[s[0]] = int(n.get(s[0], 0)) + 1
		pads.append({"id": "%s_%d" % [s[0], n[s[0]]], "kind": s[0], "pos": s[1]})

	# Bot wander hints: open ground only (lanes, ramp feet, ring road).
	var wp := [Vector3(46.0, 0.0, 0.0), Vector3(-46.0, 0.0, 0.0), Vector3(0.0, 0.0, 28.0), Vector3(0.0, 0.0, -28.0)]
	for a in [45.0, 135.0, 225.0, 315.0]:
		wp.append(C.at(a, 34.0))
	for a in [0.0, 80.0, 100.0, 180.0, 260.0, 280.0, 20.0, 200.0]:
		wp.append(C.at(a, 66.0))
	for i in wp.size():
		waypoints.append({"id": "wp_%02d" % i, "pos": wp[i]})

	zones = {
		"hill": {"type": ZONE_HILL, "pos": Vector3(0.0, C.SPINE_H, 0.0), "radius": 7.0},
		"ring": {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": 90.0},
		"flag_a": {"type": ZONE_FLAG, "team": GROUP_TEAM_A, "pos": Vector3(-84.0, 0.0, 0.0)},
		"flag_b": {"type": ZONE_FLAG, "team": GROUP_TEAM_B, "pos": Vector3(84.0, 0.0, 0.0)},
		"goal_a": {"type": ZONE_GOAL, "team": GROUP_TEAM_A, "pos": Vector3(-86.0, 2.0, 0.0), "size": Vector3(3.0, 4.0, 16.0)},
		"goal_b": {"type": ZONE_GOAL, "team": GROUP_TEAM_B, "pos": Vector3(86.0, 2.0, 0.0), "size": Vector3(3.0, 4.0, 16.0)},
		"ball": {"type": ZONE_BALL, "pos": Vector3(0.0, 1.0, 14.0)},
	}
	env = {
		"hdri": "",   # procedural sky: hot, clear, a different light from the Junkyard dusk HDRI
		"sky_top": Color(0.12, 0.32, 0.68),
		"sky_horizon": Color(0.86, 0.60, 0.42),
		"ground_bottom": Color(0.30, 0.15, 0.09),
		"sky_energy": 1.0,
		"ambient": 0.38,
		"fog_sky_affect": 0.08,
		"fog_color": Color(0.86, 0.52, 0.34),
		"fog_density": 0.0016,
		"sun_rot": Vector3(-24.0, 145.0, 0.0),
		"sun_color": Color(1.0, 0.86, 0.68),
		"sun_energy": 3.0,
		"fill_rot": Vector3(-30.0, -40.0, 0.0),
		"fill_color": Color(0.75, 0.55, 0.50),
		"fill_energy": 0.5,
	}


func build(parent: Node3D) -> void:
	C.build(parent, seed)


## Bot hints: get onto the Spine via an end ramp; go around the Spine's ends rather than into its
## side; skirt mesas, hoodoos, tank farms and derricks instead of ramming them.
func route(pos: Vector3, goal: Vector3) -> Vector3:
	var hl := C.SPINE_HALF_L
	var foot_x := hl + C.SPINE_RAMP_LEN + 6.0
	var goal_on_deck := goal.y > 1.0 and absf(goal.x) < hl + 0.5 and absf(goal.z) < C.SPINE_HALF_W + 0.5
	var pos_on_deck := pos.y > C.SPINE_H - 0.6 and absf(pos.x) < hl + 1.0 and absf(pos.z) < C.SPINE_HALF_W + 0.5
	if goal_on_deck:
		if pos_on_deck:
			return goal
		var e := 1.0 if pos.x >= 0.0 else -1.0
		var along := pos.x * e
		if absf(pos.z) < C.SPINE_HALF_W * 0.6 and along > hl - 1.0 and along < foot_x + 8.0:
			return Vector3(e * (hl * 0.2), C.SPINE_H, 0.0)   # lined up: climb
		return Vector3(e * foot_x, 0.0, 0.0)                  # get to the ramp foot first
	if not pos_on_deck and pos.y < 1.6 and signf(pos.z) != signf(goal.z):
		# Crossing the Spine's line: only around its ends (incl. the ramps' sides).
		var t := pos.z / (pos.z - goal.z)
		var cx := lerpf(pos.x, goal.x, t)
		if absf(cx) < foot_x - 4.0:
			var e2 := 1.0 if cx >= 0.0 else -1.0
			var side := signf(pos.z) if absf(pos.z) > 0.1 else 1.0
			if absf(pos.x) < foot_x + 2.0 or e2 * pos.x < 0.0:
				return Vector3(e2 * (foot_x + 6.0), 0.0, side * 9.0)
	# Rocks and tanks: steer around the first one on the line to the goal.
	var best_t := INF
	var detour := goal
	var d := Vector3(goal.x - pos.x, 0.0, goal.z - pos.z)
	var len := d.length()
	if len < 0.5:
		return goal
	var dir := d / len
	for o in C.obstacles():
		var c: Vector3 = o[0]
		var rad: float = o[1] + 3.0
		var to_c := Vector3(c.x - pos.x, 0.0, c.z - pos.z)
		var t2 := to_c.dot(dir)
		if t2 <= 0.0 or t2 > len + rad:
			continue
		var perp := to_c - dir * t2
		if perp.length() >= rad or to_c.length() < rad * 0.8:
			continue
		if t2 < best_t:
			best_t = t2
			var away := -perp.normalized() if perp.length() > 0.01 else Vector3(-dir.z, 0.0, dir.x)
			detour = c + away * (rad + 5.0)
	return detour

extends MapDef

## West: drive the bonded warehouse at street level or scale the roof.
## East: jump the gap onto stacked sea boxes. A shot-down cargo hoist turns
## the gap between the two elevated roads into a third through route.
const WHARF := preload("res://scripts/world/shuwaikh.gd")
const HEIGHT := 9.0
const WINCH := Vector3(0, 0, 12)


func _init() -> void:
	id = "shuwaikh"
	display_name = "Shuwaikh Port"
	description = "Jump the container stacks, cut through customs or bring down the suspended bridge."
	thumbnail = "res://assets/maps/shuwaikh_thumb.jpg"
	seed = 1960
	bounds_radius = 105
	world_node_name = "ShuwaikhPort"
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "king_of_the_hill", "battle_royale"])
	player_start = {"pos": Vector3(-56, 1.25, 80), "yaw": 0.0}

	var lanes := [
		Vector2(-78, 0),
		Vector2(76, 0),
		Vector2(-22, -52),
		Vector2(20, 55),
		Vector2(22, -32),
		Vector2(-17, 28),
		Vector2(0, -83),
		Vector2(0, 84),
		Vector2(-78, 36),
		Vector2(75, -36),
		Vector2(-78, -33),
		Vector2(75, 37),
		Vector2(-56, 76),
		Vector2(47, 79),
		Vector2(-56, -74),
		Vector2(47, -74)
	]
	for i in lanes.size():
		var p: Vector2 = lanes[i]
		spawns.append({"id": "ffa_%02d" % i, "group": GROUP_FFA, "pos": Vector3(p.x, 1.3, p.y)})
		waypoints.append({"id": "turn_%02d" % i, "pos": Vector3(p.x, 0, p.y)})
	for i in 4:
		for side in [-1, 1]:
			var group := GROUP_TEAM_A if side < 0 else GROUP_TEAM_B
			spawns.append({"id": "%s_%d" % [group, i], "group": group, "pos": Vector3(side * 85, 1.3, 8 * i - 12)})
	# Bonded-store roof (west) and the stacked sea boxes (east), both at HEIGHT.
	perches = [
		{"id": "perch_bond_roof", "pos": Vector3(-47, HEIGHT, 0)},
		{"id": "perch_sea_boxes", "pos": Vector3(47, HEIGHT, 3)}
	]
	var n := {}
	for spot in [
		["power", -47, HEIGHT, 0],
		["homing", 47, HEIGHT, -7],
		["shield", 47, HEIGHT, 13],
		["heat", -56, HEIGHT, -14],
		["repair", -40, 0, -13],
		["freeze", -56, 0, 0],
		["power", 47, 0, 0],
		["heat", -21, 0, 0],
		["heat", 20, 0, 0],
		["mines", 0, 0, -69],
		["shield", -79, 0, 20],
		["repair", 79, 0, -22],
		["napalm", 0, 0, 35],
		["homing", 27, 0, 73],
		["heat", -27, 0, -73],
		["repair", 47, 0, 29]
	]:
		var k: String = spot[0]
		n[k] = int(n.get(k, 0)) + 1
		pads.append({"id": "%s_%d" % [k, n[k]], "kind": k, "pos": Vector3(spot[1], spot[2], spot[3])})
	zones = {
		"hill": {"type": ZONE_HILL, "pos": Vector3(-47, HEIGHT, 0), "radius": 11.0},
		"ring": {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": 103.0},
		"flag_a": {"type": ZONE_FLAG, "team": GROUP_TEAM_A, "pos": Vector3(-82, 0, 0)},
		"flag_b": {"type": ZONE_FLAG, "team": GROUP_TEAM_B, "pos": Vector3(82, 0, 0)}
	}


func build(parent: Node3D) -> void:
	var wharf := WHARF.new()
	wharf.build(parent, seed)
	var hoist := Destructible.new()
	hoist.name = "Hoist"
	hoist.position = WINCH
	hoist.weapon_name = "Cargo Hoist"
	hoist.blast_radius = 13.0
	hoist.max_hp = 3.0
	hoist.catch_radius = 4.5
	hoist.respawn_s = 42.0
	hoist.intact = Node3D.new()
	hoist.intact.name = "Latch"
	hoist.wreck = Node3D.new()
	hoist.wreck.name = "Crossing"
	hoist.add_child(hoist.intact)
	var bridge := wharf.suspended(hoist.intact, hoist.wreck, WINCH, HEIGHT)
	# Moving only this span avoids removing any supports from the lower route.
	# Restoration must also cancel a fall in progress (rematch / net snapshot).
	var drop := func(_by):
		bridge.position.y = 21.0
		var tween := bridge.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		bridge.set_meta("drop", tween)
		tween.tween_property(bridge, "position:y", HEIGHT, 0.92).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tween.tween_callback(
			func():
				for x in [-10, 10]:
					var point := Vector3(x, HEIGHT, 0)
					CombatFX.sparks(bridge, point, Vector3.UP)
					CombatFX.dust_puff(bridge, point)
				AudioDirector.play_explosion(Vector3.UP * HEIGHT, true)
		)
	hoist.on_break = drop
	hoist.on_restore = func():
		var tween: Tween = bridge.get_meta("drop", null)
		if tween and tween.is_valid():
			tween.kill()
	parent.add_child(hoist)


func route(pos: Vector3, goal: Vector3) -> Vector3:
	# A 2D avoidance probe can't distinguish the bond store from its roof.
	if pos.y >= HEIGHT - 0.8:
		return goal
	if goal.y >= HEIGHT - 0.4:
		var x := -56.0 if goal.x < 0.0 else 47.0
		var side := 1 if x < 0.0 and pos.z > 0 else -1
		var along := pos.z * side
		var dx := absf(pos.x - x)
		# On the loading ramp (x +/- 7.5, z 24..62): climb. Past its foot: line up on its centre first,
		# with a wide corridor so a bot swinging round at the foot keeps its approach.
		if dx < 7.0 and along >= 23.5 and along <= 60.0:
			return Vector3(x, HEIGHT, side * 14)
		if dx < 15.0 and along > 60.0:
			return Vector3(x, 0, side * 48)
		if absf(pos.x) > 28.0 and absf(pos.z) < 23.0:
			return _exit(pos, side)
		if absf(pos.z) < 53 and (pos.x - x) * signf(x) > 0.0:
			return Vector3(74 * signf(x), 0, side * 55)
		return Vector3(x, 0, side * 71)

	# Aim along the central east/west tunnel. The western north/south
	# doors also feed the same intersection and are open at both ends.
	if absf(pos.x) > 28 and absf(pos.x) < 66 and absf(pos.z) < 23.5:
		var side := 1 if goal.z > 0 else -1
		if pos.x < 0 and absf(pos.x + 40) < 7 and absf(pos.z) > 8:
			return Vector3(-40, 0, 32 * side if absf(goal.z) > 24 else 0)
		if absf(goal.x - pos.x) < 22 and absf(goal.z) < 8:
			return goal
		return (
			Vector3(22 * signf(pos.x), 0, 0)
			if absf(goal.x) < 65 or goal.x * pos.x < 0
			else Vector3(75 * signf(pos.x), 0, 0)
		)
	if absf(goal.z) < 22 and absf(goal.x) > 28 and absf(goal.x) < 66 and absf(pos.z) > 8:
		if goal.x < 0 and pos.x < -24 and pos.x > -49:
			return Vector3(-40, 0, 0) if absf(pos.x + 40) < 5 else Vector3(-40, 0, signf(pos.z) * 32)
		return Vector3((74 if absf(pos.x) > 65 else 20) * signf(goal.x), 0, 0)
	return ArenaKit.detour(
		pos,
		goal,
		[
			[WINCH, 3.1],
			[Vector3(0, 0, -12), 2.5],
			[Vector3(-47, 0, -16), 14.0],
			[Vector3(-47, 0, 16), 14.0],
			[Vector3(47, 0, 16), 14.0],
			[Vector3(47, 0, -16), 14.0]
		],
		1.25
	)


func _exit(pos: Vector3, side: int) -> Vector3:
	if pos.x < 0 and absf(pos.x + 40) < 6:
		return Vector3(-40, 0, side * 35)
	return Vector3(21 * signf(pos.x), 0, 0)

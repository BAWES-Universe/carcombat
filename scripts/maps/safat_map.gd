extends MapDef
## Safat, a fictional retired cargo field. North is -Z. The centre strip
## runs clear through arrivals. Both baggage shutters flank that tunnel.
const FIELD := preload("res://scripts/world/safat_airfield.gd")
const LEVEL := 10.0
const SPOTS := [
	[0, 151],
	[0, -151],
	[153, 0],
	[-153, 0],
	[93, 127],
	[-93, -127],
	[-93, 127],
	[93, -127],
	[135, 58],
	[-135, -58],
	[-135, 58],
	[135, -58],
	[38, 116],
	[-38, -116],
	[-38, 116],
	[38, -116],
	[-102, 6],
	[102, 6],
	[-36, 25],
	[36, 25],
	[0, 75],
	[0, -98],
	[-46, 72],
	[46, 72]
]
var _open := {}


func _init() -> void:
	id = "safat"
	display_name = "Safat Airfield"
	thumbnail = "res://assets/maps/safat_thumb.jpg"
	description = "Race through arrivals, raid the upper concourse or break open a baggage tunnel."
	world_node_name = "SafatAirfield"
	bounds_radius = 184.0
	seed = 1962
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "king_of_the_hill", "battle_royale"])
	player_start = {"pos": Vector3(0, 1.26, 115), "yaw": 0.0}
	for spot in SPOTS:
		spawns.append({"id": "ffa_%02d" % spawns.size(), "group": GROUP_FFA, "pos": Vector3(spot[0], 1.3, spot[1])})
	for side: int in [-1, 1]:
		var team := GROUP_TEAM_A if side < 0 else GROUP_TEAM_B
		for i in 8:
			spawns.append({"id": "%s_%d" % [team, i], "group": team, "pos": Vector3(side * 150, 1.3, 12 * i - 42)})
		for point in [[18, 108], [119, -33], [131, 80], [67, -144], [66, 22], [41, -14], [43, 82]]:
			waypoints.append({"id": "wp_%02d" % waypoints.size(), "pos": Vector3(side * point[0], 0, point[1])})
		perches.append({"id": "gate_%d" % (side + 2), "pos": Vector3(46 * side, LEVEL, -47)})
	for z in [-110, -59, -12, 60, 145]:
		waypoints.append({"id": "centre_%02d" % waypoints.size(), "pos": Vector3(0, 0, z)})
	var count := {}
	for entry in [
		["power", 0, LEVEL, -53],
		["heat", -66, LEVEL, -65],
		["heat", 66, LEVEL, -65],
		["freeze", -42, LEVEL, -47],
		["homing", 42, LEVEL, -47],
		["repair", 39, 0, -58],
		["repair", -39, 0, -58],
		["shield", 0, 0, -65],
		["heat", 0, 0, -102],
		["power", 0, 0, 0],
		["heat", 0, 0, 49],
		["shield", -83, 0, 62],
		["power", -83, 7, 62],
		["homing", -53, 0, 93],
		["freeze", 84, 0, 60],
		["heat", 55, 0, 97],
		["shield", 115, 0, 42],
		["mines", 24, 0, 39],
		["napalm", -25, 0, 37],
		["repair", 0, 0, 117],
		["heat", 48, 0, 10],
		["heat", -48, 0, 10],
		["homing", 38, 0, -22],
		["freeze", -38, 0, -22],
		["heat", -129, 0, 28],
		["heat", 129, 0, 28],
		["mines", 122, 0, -61],
		["napalm", -122, 0, -61],
		["repair", -115, 0, -6],
		["repair", 115, 0, -6],
		["heat", -42, 0, -137],
		["heat", 42, 0, -137],
		["homing", 0, 0, -145],
		["power", 108, 11.57, 67]
	]:
		var k: String = entry[0]
		count[k] = count.get(k, 0) + 1
		pads.append({"id": "%s_%d" % [k, count[k]], "kind": k, "pos": Vector3(entry[1], entry[2], entry[3])})
	zones = {
		"hill": {"type": ZONE_HILL, "pos": Vector3(0, LEVEL, -56), "radius": 15.0},
		"ring": {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": 182.0},
		"flag_a": {"type": ZONE_FLAG, "team": GROUP_TEAM_A, "pos": Vector3(-150, 0, 0)},
		"flag_b": {"type": ZONE_FLAG, "team": GROUP_TEAM_B, "pos": Vector3(150, 0, 0)}
	}


func build(parent: Node3D) -> void:
	_open.clear()
	var field := FIELD.new()
	field.build(parent, seed)
	for side: int in [-1, 1]:
		var shutter := field.shutter(parent, side)
		shutter.broken.connect(func(_by): _open[side] = true)
		shutter.restored.connect(func(): _open.erase(side))


func route(pos: Vector3, goal: Vector3) -> Vector3:
	var x := absf(pos.x)
	var sx := -1 if pos.x < 0 else 1
	var dz := pos.z + 59.0
	var end := -1 if dz < 0 else 1
	if pos.y > LEVEL - 0.8:
		return goal
	# A southbound ramp launches onto the starboard wing.
	if goal.y > LEVEL + 1.0 and goal.z > 55 and goal.x > 98:
		if absf(pos.x - 108) < 5 and pos.z > 6:
			return goal
		return Vector3(108, 0, -5)
	# Set up at the ramp toe before committing to the outer lane.
	if goal.y >= LEVEL - 0.5:
		var lane := 66.0 * sx
		if absf(pos.x - lane) < 8.0 and absf(dz) <= 70.0:
			return Vector3(lane, LEVEL, -59 + end * 9)
		if absf(pos.x - lane) < 17 and absf(dz) > 66:
			return Vector3(lane, 0, -59 + end * 49)
		if x < 57 and absf(dz) < 20:
			return _passage(pos, sx, end)
		return Vector3(lane, 0, -59 + end * 80)
	# Pick a real opening before crossing the terminal footprint.
	if x <= 76 and absf(dz) < 20 and pos.y < 6:
		if absf(goal.z + 59) < 19 and absf(goal.x - pos.x) < 14:
			return goal
		return _passage(pos, sx, -1 if goal.z < -59 else 1)
	if dz * (goal.z + 59) <= 0 and x < 78 and absf(goal.x) < 78:
		var lane := 39.0 * sx if x > 23 and _open.has(sx) else 0.0
		if absf(pos.x - lane) > 9:
			return Vector3(lane, 0, -59 + end * 35)
		return Vector3(lane, 0, -59 - end * 35)
	return ArenaKit.detour(pos, goal, FIELD.OBSTACLES, 2.0)


func _passage(pos: Vector3, side: int, end: int) -> Vector3:
	var lane := 39.0 * side if absf(pos.x) > 23 else 0.0
	if lane != 0 and not _open.has(side):
		end = -1
	return Vector3(lane, 0, -59 + end * 33)

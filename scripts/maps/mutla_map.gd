extends MapDef

## Route 80, at the edge of the escarpment. Two roads cross at independent heights:
## the fast climb to the west interchange and a north/south cut beneath it.
## The old maintenance tunnel at x=28 opens when the striped shutters are blown.
const DISTRICT := preload("res://scripts/world/mutla_interchange.gd")
const LEVEL := 7.5
const CARVE := 3.0
const CULVERT := 28.0

var shutter_open := false


static func height(x: float, z: float) -> float:
	var a := absf(x)
	var b := absf(z)
	# Bank the four shoulders. Keep flat landings at each end of both jump lines.
	var edge := 1.0 - smoothstep(94.0, 108.0, Vector2(x, z).length())
	var dunes := 3.4 * smoothstep(43.0, 72.0, a) * smoothstep(18.0, 51.0, b)
	var shoulder := maxf(0.0, 1.0 - absf(b - 65.0) * 0.065)
	var gravel := dunes * (0.9 + 0.55 * sin(x * 0.1 + z * 0.07)) * (1.0 - shoulder)
	var crest := LEVEL * (1.0 - smoothstep(58.0, 94.0, a))
	crest *= 1.0 - smoothstep(16.0, 54.0, b)
	var left := smoothstep(12.0, 26.0, -x)
	var right := smoothstep(39.0, 48.0, x)
	var cut := (1.0 - smoothstep(10.0, 16.0, a)) * (1.0 - smoothstep(20.0, 50.0, b))
	return (crest * maxf(left, right) + gravel - CARVE * cut) * edge


static func floor_point(x: float, z: float, lift := 0.0) -> Vector3:
	return Vector3(x, height(x, z) + lift, z)


func _init() -> void:
	id = "mutla"
	display_name = "Mutla Ridge"
	thumbnail = "res://assets/maps/mutla_thumb.jpg"
	description = "Race the Route 80 flyover or dive below it. Blast open the striped service gate for a second tunnel."
	seed = 1980
	bounds_radius = 112.0
	kill_floor_y = -10.0
	world_node_name = "MutlaRidge"
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "king_of_the_hill", "battle_royale"])
	player_start = {"pos": floor_point(0, 78, 1.25), "yaw": 0.0}
	for p in [
		Vector2(-54, 0),
		Vector2(0, 52),
		Vector2(52, 0),
		Vector2(0, -52),
		Vector2(-51, -46),
		Vector2(50, 46),
		Vector2(-56, 48),
		Vector2(50, -45),
		Vector2(-80, -8),
		Vector2(78, 10),
		Vector2(28, 52),
		Vector2(-36, -55),
		Vector2(-41, 79),
		Vector2(41, -80),
		Vector2(-48, -77),
		Vector2(44, 78)
	]:
		spawns.append({"id": "ffa_%02d" % spawns.size(), "group": GROUP_FFA, "pos": floor_point(p.x, p.y, 1.32)})
	for i in 4:
		var x := (float(i) - 1.5) * 10.0
		spawns.append({"id": "team_a_%d" % i, "group": GROUP_TEAM_A, "pos": floor_point(x, -86, 1.3)})
		spawns.append({"id": "team_b_%d" % i, "group": GROUP_TEAM_B, "pos": floor_point(x, 86, 1.3)})
	var n := {}
	for entry in [
		["power", Vector3(0, LEVEL, 0)],
		["shield", floor_point(CULVERT, -3)],
		["freeze", floor_point(CULVERT, 7)],
		["mines", floor_point(0, -9)],
		["heat", floor_point(0, 35)],
		["heat", floor_point(-38, 48)],
		["heat", floor_point(38, -48)],
		["heat", floor_point(0, -35)],
		["homing", floor_point(-63, 0)],
		["napalm", floor_point(63, 0)],
		["repair", floor_point(-48, -64)],
		["repair", floor_point(48, 64)],
		["homing", floor_point(75, -40)],
		["shield", floor_point(-75, 40)],
	]:
		var kind: String = entry[0]
		n[kind] = int(n.get(kind, 0)) + 1
		pads.append({"id": "%s_%d" % [kind, n[kind]], "kind": kind, "pos": entry[1]})
	for p in [
		Vector2(0, -35),
		Vector2(0, 35),
		Vector2(-36, 36),
		Vector2(-36, -36),
		Vector2(60, 0),
		Vector2(-60, 0),
		Vector2(36, 38),
		Vector2(36, -38),
		Vector2(0, -85),
		Vector2(0, 85),
		Vector2(-76, 25),
		Vector2(76, -25)
	]:
		waypoints.append({"id": "wp_%02d" % waypoints.size(), "pos": floor_point(p.x, p.y)})
	zones = {
		"hill": {"type": ZONE_HILL, "pos": Vector3(0, LEVEL, 0), "radius": 10.0},
		"ring": {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": 110.0},
		"flag_a": {"type": ZONE_FLAG, "team": GROUP_TEAM_A, "pos": floor_point(0, -93)},
		"flag_b": {"type": ZONE_FLAG, "team": GROUP_TEAM_B, "pos": floor_point(0, 93)},
	}


func build(parent: Node3D) -> void:
	shutter_open = false
	var district := DISTRICT.new()
	ArenaKit.heightfield(parent, 116, 2, height, district.tarmac)
	district.build(parent, seed, floor_point)
	var shutter := district.gate(parent, CULVERT)
	shutter.broken.connect(func(_by): shutter_open = true)
	shutter.restored.connect(func(): shutter_open = false)


func route(pos: Vector3, goal: Vector3) -> Vector3:
	var above := pos.y > 5.8 and absf(pos.z) <= 28
	if above:
		return goal
	var on_deck := goal.y >= LEVEL - 1 and absf(goal.z) < 14
	var in_cut := absf(pos.z) < 17
	var in_service := pos.x > 18 and pos.x < 40
	var wants_service := absf(goal.x - CULVERT) < 10 and absf(goal.z) < 12 and not on_deck
	# Leave the trench before turning onto the incline. Otherwise a car
	# targeting the pickup overhead would be pointed into a bridge pier.
	if in_cut and pos.x < 14 and pos.x > -17 and (on_deck or absf(goal.x) > 14):
		var exit_side := signf(pos.z) if on_deck else signf(goal.z)
		return Vector3(0, 0, 32 if exit_side > 0 else -32)
	if in_cut and in_service and (pos.z < 13 or shutter_open):
		if wants_service:
			return goal
		return Vector3(CULVERT, 0, 30.0 if shutter_open and goal.z > 0 else -30.0)
	if on_deck:
		var east := pos.x > 14
		var climb := 56.0 if east else -36.0
		if pos.x < 44 and pos.x > -25:
			return floor_point(climb, 24 if pos.z > 0 else -24)
		return Vector3(climb, LEVEL, 0)
	if wants_service and not shutter_open and pos.z > 12:
		if pos.x > 9:
			return Vector3(0, 0, 29)
		return Vector3(0, 0, -31)
	if pos.z * goal.z < 0 and absf(pos.x) < 40 and absf(goal.x) < 40:
		var x := CULVERT if shutter_open and pos.x > 16 else 0.0
		return Vector3(x, 0, -signf(pos.z) * 25)
	return goal

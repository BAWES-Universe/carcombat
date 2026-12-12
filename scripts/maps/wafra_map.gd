extends MapDef
## Wafra Frontier. A fictional compressed slice of Kuwait's southern farm
## belt. Six through roads, two dry riverbeds and a perimeter haul road.
## Ground landmarks and the server export share these metre coordinates.
const LAND := preload("res://scripts/world/wafra_land.gd")
const DISTRICTS := [
	["WAFRA MARKET", 0, 0],
	["DATE GROVES", -480, 0],
	["GLASS FARMS", 480, 0],
	["FEED MILL", 0, -480],
	["ROUTE 306", 0, 480],
	["NORTH WELLS", -480, -480],
	["PUMP STATION", 480, -480],
	["FARMHOUSES", -480, 480],
	["COLD STORE", 480, 480]
]
# Reflect each point into four quadrants, starting in diagonally opposite
# pairs. Even short grids span the frontier. These points sit on terrain vertices.
const GRID := [
	Vector2(96, 928), Vector2(928, 96), Vector2(344, 344), Vector2(640, 680),
	Vector2(144, 696), Vector2(696, 152), Vector2(368, 840), Vector2(872, 384)
]
const STARTER := ["homing", "mines", "heat", "freeze", "heat", "napalm", "heat", "homing"]
const ROAD_LOOT := ["homing", "freeze", "napalm", "mines"]


func _init() -> void:
	id = "wafra"
	display_name = "Wafra Frontier"
	thumbnail = "res://assets/maps/wafra_thumb.jpg"
	description = "Run the farm roads. Raid the market or lose a tail beneath the wadi bridges."
	world_node_name = "Wafra"
	bounds_radius = 1050.0
	kill_floor_y = -16.0
	seed = 306
	modes = PackedStringArray(["deathmatch", "team_deathmatch"])
	player_start = {"pos": Vector3(0, 1.3, 92), "yaw": 0.0}
	for i in GRID.size():
		for sign_pair in [Vector2.ONE, -Vector2.ONE, Vector2(1, -1), Vector2(-1, 1)]:
			var p: Vector2 = GRID[i] * sign_pair
			_start(p, GROUP_FFA)
			var approach := Vector2(72 * sign_pair.x, 0) if absf(p.x) > absf(p.y) else Vector2(0, 72 * sign_pair.y)
			var drop := p - approach
			_pad(STARTER[i], drop.x, drop.y)
	# Team seats occupy separate clearings on opposite halves of the map.
	for i in 32:
		var pos: Vector3 = spawns[i].pos
		var team := GROUP_TEAM_A if pos.x < 0 else GROUP_TEAM_B
		_start(Vector2(pos.x + 24 * signf(pos.x), pos.z), team)
	zones["ring"] = {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": bounds_radius}
	for i in DISTRICTS.size():
		var d: Array = DISTRICTS[i]
		var x: int = d[1]
		var z: int = d[2]
		zones["district_%d" % i] = {
			"type": "district", "name": d[0], "pos": Vector3(x, 0, z), "radius": 114.0
		}
		# Supplies on the main lanes. Premium items require a turn into a
		# hall, a climb onto a loading platform or exposure on a bridge.
		_pad("heat", x, z + 88)
		_pad(ROAD_LOOT[i % 4], x + 80, z)
		_pad("repair", x - 88, z)
		_pad("shield", x, z - 80)
		_pad(ROAD_LOOT[(i + 1) % 4], x - 48, z - 48)
		_pad("power" if i % 2 == 0 else "freeze", x + 48, z - 48)
		_pad("power" if i % 2 == 1 else "homing", x - 48, z + 56, 6.0)
		perches.append({"id": "dock_%d" % i, "pos": Vector3(x - 48, 6, z + 56)})
		for dir in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
			waypoints.append({"id": "lane_%d" % waypoints.size(), "pos": Vector3(x, 0, z) + dir * 104})
	for side: int in [-1, 1]:
		for z: int in [-480, 0, 480]:
			_pad("shield", side * 224, z, -LAND.DEPTH)
			_pad("heat", side * 184, z, 0)
		_pad("repair", 0, side * 216)
		_pad("freeze", 0, side * 312)
		_pad("napalm", side * 792, 0)
		_pad("heat", 0, side * 792)
		_pad("shield", 0, side * 656)
		_pad("mines", side * 656, 0)


func _start(p: Vector2, team: String) -> void:
	var h := LAND.height(p.x, p.y)
	spawns.append({"id": "%s_%02d" % [team, spawns.size()], "group": team, "pos": Vector3(p.x, h + 1.3, p.y)})


func _pad(kind: String, x: float, z: float, level := INF) -> void:
	var y := LAND.height(x, z) if is_inf(level) else level
	pads.append({"id": "%s_%03d" % [kind, pads.size()], "kind": kind, "pos": Vector3(x, y, z)})


func build(parent: Node3D) -> void:
	LAND.build(parent)
	preload("res://scripts/world/wafra_frontier.gd").new().build(parent, DISTRICTS, spawns_in(GROUP_FFA))
	preload("res://scripts/world/wafra_green.gd").new().build(parent, DISTRICTS, spawns_in(GROUP_FFA))
	preload("res://scripts/world/wafra_road.gd").new().build(parent, DISTRICTS)


func route(pos: Vector3, goal: Vector3) -> Vector3:
	# The same loading platform and two open ramps serve every district.
	if goal.y == 6.0 and pos.y < 5.5:
		var toward := 1.0 if pos.x >= goal.x else -1.0
		if absf(pos.z - goal.z) > 6 or absf(pos.x - goal.x) > 49:
			return goal + Vector3(toward * 45.0, -6, 0)
	return goal

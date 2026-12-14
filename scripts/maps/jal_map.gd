extends MapDef
## A fictional compression of the Jal Al-Zor escarpment above Kuwait Bay.
## Four through routes and a highway loop around a pair of elevated crossings.
const LAND := preload("res://scripts/world/jal_land.gd")
const STOPS := preload("res://scripts/world/frontier_stops.gd")
const DISTRICTS := [
	["GATE 80", 0, 0],
	["SKY ARRAY", 0, -832],
	["RIDGE CAMP", 592, -592],
	["THE QUARRY", 832, 0],
	["NET YARD", 592, 592],
	["SABIYA SPAN", 0, 832],
	["SALT WORKS", -592, 592],
	["OUTPOST", -832, 0],
	["WIND FARM", -592, -592],
]
const CACHE := ["homing", "heat", "freeze", "mines", "napalm", "heat", "homing", "heat"]


func _init() -> void:
	id = "jal"
	display_name = "Jal Al-Zor"
	description = "Climb the escarpment, cut through the salt basin or hold the span above Kuwait Bay."
	thumbnail = "res://assets/maps/jal_thumb.jpg"
	world_node_name = "JalAlZor"
	bounds_radius = 1400.0
	kill_floor_y = -24.0
	seed = 1986
	modes = PackedStringArray(["deathmatch", "team_deathmatch"])
	player_start = {"pos": Vector3(0, 1.3, 144), "yaw": 0.0}
	zones["ring"] = {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": bounds_radius}
	# Alternate the rim and inner seats even on a half-full grid. Each
	# successive pair starts on opposite sides. Everything sits on 8 m vertices.
	for i in 32:
		var sector := (i % 2) * 8 + (i / 2 * 3) % 8
		var outer := (i / 2 + i / 16) % 2 == 0
		var radius := 1216 if outer else 584
		_start(_polar(radius, sector), GROUP_FFA)
		_pad(CACHE[(i / 2) % CACHE.size()], _polar(radius - 64, sector))
	for i in 32:
		var p: Vector3 = spawns[i].pos
		var team := GROUP_TEAM_A if p.x < 0 or (p.x == 0 and p.z < 0) else GROUP_TEAM_B
		var offset := Vector2(p.x, p.z).normalized() * 24
		_start(Vector2(p.x, p.z) + offset.snapped(Vector2.ONE * 8), team)
	for i in DISTRICTS.size():
		var d: Array = DISTRICTS[i]
		var p := Vector2(d[1], d[2])
		zones["district_%d" % i] = {"type": "district", "name": d[0], "pos": LAND.at(p), "radius": 112.0}
		# Leave the middle of every interchange for the rotating objective.
		for j in 4:
			var away := Vector2.RIGHT.rotated(j * PI / 2)
			var far := p + (away * 144).round()
			waypoints.append({"id": "lane_%d" % waypoints.size(), "pos": LAND.at(far)})
		_pad("heat", p + Vector2(88, 0))
		_pad("repair", p - Vector2(88, 0))
		_pad(CACHE[(i + 2) % 8], p + Vector2(-48, 0))
		_pad("shield", p + Vector2(48, 0))
		if i == 0 or i == 5:
			_pad("power", p + Vector2(0, -24), 10)
			_pad("napalm", p + Vector2(0, 24), 10)
			perches.append({"id": "span_%d" % i, "pos": LAND.at(p) + Vector3.UP * 10})
		else:
			_pad("power", p + Vector2(0, -80))
			_pad("freeze", p + Vector2(0, 80))
	for i in 8:
		_pad("heat", _polar(320, i * 2))
		_pad("shield" if i % 2 else "repair", _polar(1016, i * 2))
		var high := _polar(392, i * 2 + 1)
		_pad("power" if i % 2 else "homing", high)
		perches.append({"id": "bluff_%d" % i, "pos": LAND.at(high)})
		_pad("mines" if i % 2 else "napalm", _polar(832, i * 2 + 1))
	STOPS.register(self, LAND.height)


func _polar(r: float, sector: int) -> Vector2:
	return (Vector2.RIGHT.rotated(TAU * sector / 16.0) * r).snapped(Vector2.ONE * 8)


func _start(p: Vector2, team: String) -> void:
	spawns.append({"id": "%s_%02d" % [team, spawns.size()], "group": team, "pos": LAND.at(p) + Vector3.UP * 1.3})


func _pad(kind: String, p: Vector2, lift := 0.0) -> void:
	pads.append({"id": "%s_%03d" % [kind, pads.size()], "kind": kind, "pos": LAND.at(p) + Vector3.UP * lift})


func build(parent: Node3D) -> void:
	LAND.build(parent)
	STOPS.build(parent, id, LAND.height)
	preload("res://scripts/world/jal_districts.gd").new().build(parent, DISTRICTS)
	preload("res://scripts/world/frontier_outcrops.gd").new().build(parent, self, LAND.height)
	if DisplayServer.get_name() != "headless":
		preload("res://scripts/world/jal_road.gd").new().build(parent, DISTRICTS)
		preload("res://scripts/world/jal_scrub.gd").new().plant(parent, DISTRICTS)


func route(pos: Vector3, goal: Vector3) -> Vector3:
	# Exit either underpass before turning to line up with a ramp.
	if goal.y == 10 and absf(goal.x) < 1 and pos.y < 9:
		var mid := 0.0 if absf(goal.z) < 100 else 832.0
		if absf(pos.x) > 10 or absf(pos.z - mid) > 125:
			return Vector3(0, 0, mid + (132 if pos.z >= mid else -132))
	return goal

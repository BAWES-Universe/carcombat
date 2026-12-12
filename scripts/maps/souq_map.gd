extends MapDef
## A Mubarakiya-inspired night market in the old quarter. Two streets, three
## cross alleys under each roof, four ramp approaches and a high diving board.
## The spice storeroom has a hidden side route. Breaking its gate gives a
## straight east-west run across the whole map, underneath the rooftop fight.

const QUARTER := preload("res://scripts/world/souq_quarter.gd")
const DECK := 8.0
const RIDGE := 12.0
const SHUTTER := Vector3(-16, 0, 0)
var passage_open := false


func _init() -> void:
	id = "souq"
	display_name = "Souq After Dark"
	description = "Follow the woven carpets to the roofs or smash the brass gate below the bridge for a shortcut."
	thumbnail = "res://assets/maps/souq_thumb.jpg"
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "king_of_the_hill", "battle_royale"])
	seed = 19610225
	world_node_name = "OldQuarter"
	bounds_radius = 98.0
	player_start = {"pos": Vector3(0, 1.25, 55), "yaw": 0.0}
	for sign_x in [-1, 1]:
		var team := GROUP_TEAM_A if sign_x < 0 else GROUP_TEAM_B
		for z in [-32, -11, 11, 32]:
			spawns.append({"id": "%s_%d" % [team, z + 32], "group": team, "pos": Vector3(76 * sign_x, 1.4, z)})
		for v in [
			Vector2(70, 0),
			Vector2(5, 62),
			Vector2(-8, -62),
			Vector2(52, 47),
			Vector2(52, -47),
			Vector2(62, -24),
			Vector2(62, 24),
			Vector2(7, -12)
		]:
			spawns.append(
				{"id": "ffa_%02d" % spawns_in().size(), "group": GROUP_FFA, "pos": Vector3(v.x * sign_x, 1.4, v.y)}
			)
		for v in [
			Vector2(53, -22),
			Vector2(53, 22),
			Vector2(29, 74),
			Vector2(29, -74),
			Vector2(0, 47 * sign_x),
			Vector2(72, 0)
		]:
			waypoints.append({"id": "lane_%02d" % waypoints.size(), "pos": Vector3(v.x * sign_x, 0, v.y)})
		_pad("heat", Vector3(29 * sign_x, 0, 72))
		_pad("heat", Vector3(29 * sign_x, 0, -72))
		_pad("mines", Vector3(29 * sign_x, 0, 22))
		_pad("freeze", Vector3(54 * sign_x, 0, -23))
		_pad("homing", Vector3(29 * sign_x, DECK, 11 * sign_x))
		_pad("repair", Vector3(78 * sign_x, 0, 4 * sign_x))
	# The roof deck over the stalls and both wing roofs.
	perches = [
		{"id": "perch_deck", "pos": Vector3(0, DECK, 0)},
		{"id": "perch_east_roof", "pos": Vector3(29, DECK, 11)},
		{"id": "perch_west_roof", "pos": Vector3(-29, DECK, -11)}
	]
	_pad("power", Vector3(0, RIDGE, -27))
	_pad("shield", Vector3(0, DECK, 0))
	_pad("napalm", Vector3(-30, 0, 0))
	_pad("heat", Vector3(0, 0, -48))
	_pad("homing", Vector3(0, 0, 40))
	zones = {
		"hill": {"type": ZONE_HILL, "pos": Vector3(0, DECK, 0), "radius": 8.0},
		"ring": {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": 96.0},
		"flag_a": {"type": ZONE_FLAG, "team": GROUP_TEAM_A, "pos": Vector3(-77, 0, 0)},
		"flag_b": {"type": ZONE_FLAG, "team": GROUP_TEAM_B, "pos": Vector3(77, 0, 0)}
	}


func _pad(kind: String, p: Vector3) -> void:
	pads.append({"id": kind + "_%02d" % pads.size(), "kind": kind, "pos": p})


func build(parent: Node3D) -> void:
	passage_open = false
	var q := QUARTER.new()
	q.build(parent, seed)
	var gate := Destructible.new()
	gate.name = "SpiceGate"
	gate.weapon_name = "Spice Gate"
	gate.position = SHUTTER
	gate.max_hp = 2
	gate.centre_h = 2.65
	gate.catch_radius = 6.5
	gate.blast_radius = 12
	gate.blast_damage = 32
	gate.respawn_s = 45
	q.gate(gate)
	gate.broken.connect(func(_by): passage_open = true)
	gate.restored.connect(func(): passage_open = false)
	parent.add_child(gate)


## Lower lanes link through three souq crossings. Route to the nearest clear
## crossing before turning toward a target on the other side of the stalls.
func route(pos: Vector3, goal: Vector3) -> Vector3:
	var x := absf(pos.x)
	var z := absf(pos.z)
	var side := 1.0 if pos.x >= 0 else -1.0
	var end := 1.0 if pos.z >= 0 else -1.0
	if pos.y > 7.3:
		if goal.y > 6.0 and absf(goal.x - pos.x) > 14:
			var cross_z: float = -27.0 if goal.y > 10.5 or (pos.z < -18 and goal.z < -18) else 0.0
			if x > 16 and absf(pos.z - cross_z) > 5:
				return Vector3(side * 30, DECK, cross_z)
			if pos.x * goal.x < 0 and absf(goal.x) > 16:
				return Vector3(-side * 24, DECK, cross_z)
		return goal
	if goal.y > 6.0:
		if absf(x - 29) < 5.6 and z > 35:
			return Vector3(side * 29, DECK, end * 25)
		if z > 67:
			return Vector3(side * 29, 0, end * 72)
		return Vector3(side * (9 if x < 29 else 51), 0, end * 70)
	if (
		z < 35
		and absf(goal.x - pos.x) > 10
		and minf(pos.x * side, goal.x * side) < 42
		and maxf(pos.x * side, goal.x * side) > 16
	):
		var crossing := 22.0 * end if z > 12 or (side < 0 and not passage_open) else 0.0
		var to_x := side * (7.0 if goal.x * side < x else 53.0)
		if absf(pos.z - crossing) < 4.4:
			return Vector3(to_x, 0, crossing)
		return Vector3(side * (9 if x < 16 else 29 if x < 42 else 50), 0, crossing)
	return goal

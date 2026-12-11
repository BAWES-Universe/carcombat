extends MapDef

## Map 1: the Kuwait desert junkyard, arena v2 (#23). Geometry stays in scripts/world/junkyard.gd;
## this file is the data the game reads. Spawns, pads and bot starts reproduce the pre-#33 values
## exactly, so gameplay is unchanged.

func _init() -> void:
	id = "junkyard"
	display_name = "Junkyard"
	description = "Kuwait desert scrapyard at dusk. Open lanes around the Crown, a raised platform with the power missile on top."
	thumbnail = "res://assets/maps/junkyard_thumb.jpg"
	seed = 20261210
	bounds_radius = 98.0
	kill_floor_y = -5.0
	world_node_name = "Junkyard"
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "king_of_the_hill", "battle_royale"])
	player_start = {"pos": Vector3(0.0, 1.2, -12.0), "yaw": 0.0}   # north of the Crown, facing the kicker lane

	# Same 24 points and order as the old GameMode._build_spawn_points (ring r24 + ring r42).
	for i in 12:
		var a := TAU * float(i) / 12.0
		spawns.append({"id": "ffa_%02d" % (i * 2), "group": GROUP_FFA,
			"pos": Vector3(cos(a) * 24.0, 1.3, sin(a) * 24.0)})
		spawns.append({"id": "ffa_%02d" % (i * 2 + 1), "group": GROUP_FFA,
			"pos": Vector3(cos(a + 0.26) * 42.0, 1.3, sin(a + 0.26) * 42.0)})
	# Team groups: west half (A) and east half (B), on the open outer loop.
	for k in 4:
		var a := deg_to_rad(165.0 + 10.0 * float(k))
		spawns.append({"id": "team_a_%d" % k, "group": GROUP_TEAM_A, "pos": Vector3(cos(a) * 76.0, 1.3, sin(a) * 76.0)})
		var b := deg_to_rad(-15.0 + 10.0 * float(k))
		spawns.append({"id": "team_b_%d" % k, "group": GROUP_TEAM_B, "pos": Vector3(cos(b) * 76.0, 1.3, sin(b) * 76.0)})

	var n := {}
	for spot in Junkyard.PICKUP_SPOTS:
		var kind: String = spot[0]
		n[kind] = int(n.get(kind, 0)) + 1
		pads.append({"id": "%s_%d" % [kind, n[kind]], "kind": kind, "pos": spot[1]})

	zones = {
		"crown": {"type": ZONE_HILL, "pos": Vector3(0.0, Junkyard.CROWN_H, 0.0), "radius": Junkyard.CROWN_HALF},
		"ring": {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": 96.0},
		"flag_a": {"type": ZONE_FLAG, "team": GROUP_TEAM_A, "pos": Vector3(-80.0, 0.0, 12.0)},
		"flag_b": {"type": ZONE_FLAG, "team": GROUP_TEAM_B, "pos": Vector3(80.0, 0.0, 12.0)},
	}
	env = {}   # defaults in MapRegistry.build_environment are this map's look


func build(parent: Node3D) -> void:
	Junkyard.build(parent, seed)


func route(pos: Vector3, goal: Vector3) -> Vector3:
	return Junkyard.route(pos, goal)


## The pre-#33 bot start ring (r 32, five slots), kept so the menu/attract scene is unchanged.
func bot_start(i: int) -> Transform3D:
	var a := TAU * (float(i) + 0.5) / 5.0
	return Transform3D(Basis(Vector3.UP, atan2(cos(a), sin(a))), Vector3(cos(a) * 32.0, 1.2, sin(a) * 32.0))

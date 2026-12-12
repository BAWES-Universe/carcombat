extends MapDef

## Floodlit industrial harbour. +Z is defended by cyan, -Z by orange.
const BAY := preload("res://scripts/world/furnace_bay.gd")


func _init() -> void:
	id = "furnace"
	display_name = "Furnace Bay"
	description = "Under the floodlights of a refinery port. Bank shots off the cut corners."
	thumbnail = "res://assets/maps/furnace_thumb.jpg"
	seed = 831
	world_node_name = "FurnaceBay"
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "heatball"])
	bounds_radius = 84.0
	player_start = {"pos": Vector3(0, 1.2, 33)}
	for team in [GROUP_TEAM_A, GROUP_TEAM_B]:
		var side := 1 if team == GROUP_TEAM_A else -1
		for p in [Vector3(-6, 1, 31), Vector3(12, 1, 47), Vector3(-23, 1, 38), Vector3(23, 1, 26)]:
			spawns.append(
				{"id": "start_%d" % spawns.size(), "group": team, "pos": Vector3(p.x * side, p.y, p.z * side)}
			)
		for p in [
			Vector3(-30, 1.2, 13),
			Vector3(30, 1.2, 13),
			Vector3(-22, 1.2, 44),
			Vector3(22, 1.2, 44),
			Vector3(0, 1.2, 32)
		]:
			spawns.append({"id": "ffa_%02d" % spawns.size(), "group": GROUP_FFA, "pos": Vector3(p.x, p.y, p.z * side)})
		zones["goal_" + team] = {
			"type": ZONE_GOAL,
			"team": team,
			"pos": Vector3(0, BAY.BAR / 2, (BAY.END + BAY.DEPTH / 2) * side),
			"size": Vector3(2 * BAY.POST, BAY.BAR, BAY.DEPTH)
		}
		for spot in [
			["heat", -29, 31],
			["heat", 29, 31],
			["heat", 0, 18],
			["repair", 0, 53],
			["homing", -16, 23],
			["mines", 16, 42]
		]:
			pads.append(
				{
					"id": "%s_%d" % [spot[0], pads.size()],
					"kind": spot[0],
					"pos": Vector3(spot[1] * side, 0, spot[2] * side)
				}
			)
	zones.ball = {"type": ZONE_BALL, "pos": Vector3(0, 2.15, 0)}
	pads.append({"id": "power_1", "kind": "power", "pos": Vector3.ZERO})
	pads.append({"id": "freeze_1", "kind": "freeze", "pos": Vector3(-29, 0, 0)})
	pads.append({"id": "napalm_1", "kind": "napalm", "pos": Vector3(29, 0, 0)})
	env = {
		"enclosed": true,
		"sky_shader": preload("res://scripts/shaders/bay_sky.gdshader"),
		"fog_density": 0.002,
		"fog_energy": 0.6,
		"fog_color": Color("854374"),
		"fog_sky_affect": 0.06,
		"ambient": 0.48,
		"sun_rot": Vector3(-45, 146, 0),
		"sun_color": Color("ffe7d1"),
		"sun_energy": 1.65,
		"fill_rot": Vector3(-35, -35, 0),
		"fill_color": Color("88caff"),
		"fill_energy": 1.1,
	}


func build(parent: Node3D) -> void:
	BAY.new().build(parent, seed)

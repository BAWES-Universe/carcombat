extends MapDef

## Map 5: Desal Works. A Gulf desalination plant on a stormy afternoon. Inspired by V8's Hoover Dam (an
## electrical switch sends a bolt along a channel, damaging and launching anyone in it) and TM
## 2012's Black Rock Stadium (pressure plates you hold while exposed). See docs/map-research.md.
##  - THE BRINE CHANNEL: a smooth sunken channel (3 m deep, 24-degree banks) across the whole
##    middle, east-west. Drive in and out anywhere. The power missile sits at its bottom, freeze
##    and homing further along it.
##  - SURGE SWITCHES: a glowing plate on each bank (north / south). Drive onto one, or blow
##    something up next to it: lights along the banks flash for 1.5 s, then the channel is
##    electrified for 1 s: 30 damage and a launch for every car in it, credited to the trigger.
##    Lamp green = ready, red = recharging (12 s).
##  - Kickers on both banks jump the channel; four evaporator tanks are the only big cover.

const BRIDGE := preload("res://scripts/world/retro_bridge.gd")
const DECK := Vector3(9, 4.1, 0)
const REFINERY := preload("res://scripts/world/desal_refinery.gd")
const SEG_HALF := 58.0          ## channel centre line x in [-SEG_HALF, SEG_HALF], z = 0
const FLOOR_HALF := 8.0
const BANK := 10.0
const DEPTH := 3.0
const TANK_R := 60.0
const TANK_RAD := 7.0
const SWITCHES := [Vector3(0.0, 0.0, -26.0), Vector3(0.0, 0.0, 26.0)]
const KICKERS := [[Vector3(-20.0, 0.0, -28.0), 180.0], [Vector3(20.0, 0.0, 28.0), 0.0]]


static func chan_dist(x: float, z: float) -> float:
	var cx := clampf(x, -SEG_HALF, SEG_HALF)
	return Vector2(x - cx, z).length()


static func height(x: float, z: float) -> float:
	var d := chan_dist(x, z)
	if d < FLOOR_HALF:
		return -DEPTH
	return -DEPTH * (1.0 - ArenaKit.smooth01((d - FLOOR_HALF) / BANK))


func _init() -> void:
	id = "desal"
	display_name = "Desal Works"
	description = "A storm rolls over the desalination plant. The power missile sits in the brine channel. Trip a surge switch. Escape the current on the intake bridge."
	thumbnail = "res://assets/maps/desal_thumb.jpg"
	seed = 1961
	bounds_radius = 94.0
	kill_floor_y = -8.0
	world_node_name = "Desal"
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "king_of_the_hill", "battle_royale"])
	player_start = {"pos": Vector3(0.0, 1.2, 40.0), "yaw": 0.0}

	var k := 0
	for a in [30.0, 150.0, 210.0, 330.0]:
		spawns.append({"id": "ffa_%02d" % k, "group": GROUP_FFA, "pos": ArenaKit.at(a, 38.0, 1.3)})
		k += 1
	for a in [90.0, 270.0]:
		spawns.append({"id": "ffa_%02d" % k, "group": GROUP_FFA, "pos": ArenaKit.at(a, 44.0, 1.3)})
		k += 1
	for a in [20.0, 70.0, 110.0, 160.0, 200.0, 250.0, 290.0, 340.0]:
		spawns.append({"id": "ffa_%02d" % k, "group": GROUP_FFA, "pos": ArenaKit.at(a, 70.0, 1.3)})
		k += 1
	var xs := [-18.0, -12.0, 12.0, 18.0]
	for i in 4:
		spawns.append({"id": "team_a_%d" % i, "group": GROUP_TEAM_A, "pos": Vector3(xs[i], 1.3, -78.0)})
		spawns.append({"id": "team_b_%d" % i, "group": GROUP_TEAM_B, "pos": Vector3(xs[i], 1.3, 78.0)})

	var spots := [
		["power", Vector3(0.0, -DEPTH, 0.0)],        # bottom of the channel
		["freeze", Vector3(-36.0, -DEPTH, 0.0)],
		["homing", Vector3(36.0, -DEPTH, 0.0)],
		["napalm", Vector3(-56.0, 0.0, -32.0)],
		["mines", Vector3(56.0, 0.0, 32.0)],
		["repair", Vector3(-82.0, 0.0, 0.0)],        # past the channel ends
		["repair", Vector3(82.0, 0.0, 0.0)],
		["shield", Vector3(0.0, 0.0, -70.0)],
		["shield", Vector3(0.0, 0.0, 70.0)],
	]
	for a in [45.0, 135.0, 225.0, 315.0]:
		spots.append(["heat", ArenaKit.at(a, 44.0)])
	spots.append(["shield", DECK])
	var n := {}
	for s in spots:
		n[s[0]] = int(n.get(s[0], 0)) + 1
		pads.append({"id": "%s_%d" % [s[0], n[s[0]]], "kind": s[0], "pos": s[1]})

	var wp: Array = [Vector3(-20.0, -DEPTH, 0.0), Vector3(20.0, -DEPTH, 0.0)]
	for a in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0]:
		wp.append(ArenaKit.at(a + 30.0, 36.0))
	for a in [20.0, 90.0, 160.0, 200.0, 270.0, 340.0]:
		wp.append(ArenaKit.at(a, 72.0))
	wp.append(DECK + Vector3.UP * 1.6)
	for i in wp.size():
		waypoints.append({"id": "wp_%02d" % i, "pos": wp[i]})

	zones = {
		"hill": {"type": ZONE_HILL, "pos": Vector3(0.0, -DEPTH, 0.0), "radius": 8.0},
		"ring": {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": 92.0},
		"flag_a": {"type": ZONE_FLAG, "team": GROUP_TEAM_A, "pos": Vector3(0.0, 0.0, -82.0)},
		"flag_b": {"type": ZONE_FLAG, "team": GROUP_TEAM_B, "pos": Vector3(0.0, 0.0, 82.0)},
	}
	env = {
		"hdri": "",
		"sky_top": Color(0.30, 0.50, 0.75),
		"sky_horizon": Color(0.88, 0.84, 0.74),
		"ground_bottom": Color(0.35, 0.30, 0.24),
		"sky_energy": 1.0,
		"ambient": 0.38,
		"fog_color": Color(0.80, 0.78, 0.72),
		"fog_density": 0.0011,
		"fog_sky_affect": 0.2,
		"sun_rot": Vector3(-55.0, 160.0, 0.0),
		"sun_color": Color(1.0, 0.95, 0.85),
		"sun_energy": 2.2,
		"fill_rot": Vector3(-30.0, -30.0, 0.0),
		"fill_color": Color(0.70, 0.75, 0.85),
		"fill_energy": 0.45,
	}


func build(parent: Node3D) -> void:
	var plant := REFINERY.new()
	var paving := REFINERY.paving(true)
	ArenaKit.heightfield(parent, 112.0, 2.0, func(x: float, z: float) -> float: return height(x, z), paving)
	_channel_dressing(parent)
	for i in 4:
		_tank(parent, ArenaKit.at(45.0 + 90.0 * i, TANK_R), plant, i)
	for kk in KICKERS:
		Junkyard._ramp(parent, kk[0], kk[1], 16.0, 12.0, 2.8)
	_surge(parent)
	plant.build(parent)
	BRIDGE.new().build(parent, DECK.x, DECK.y, true)


## Bots: go around the tanks; the channel itself is open ground.
func route(pos: Vector3, goal: Vector3) -> Vector3:
	if goal.y > DECK.y - 0.5 and absf(goal.x - DECK.x) < 5.0:
		if absf(pos.x - DECK.x) < 3.8 and (absf(pos.z) > BRIDGE.DEPTH or pos.y > DECK.y - 1.0):
			return goal
		goal = Vector3(DECK.x, 0, 52.0 if pos.z >= 0 else -52.0)
	var obs: Array = []
	for i in 4:
		obs.append([ArenaKit.at(45.0 + 90.0 * i, TANK_R), TANK_RAD])
	return ArenaKit.detour(pos, goal, obs, 2.5)


# --- pieces -----------------------------------------------------------------------------------

func _channel_dressing(parent: Node3D) -> void:
	# Brine sheen on the channel floor (visual, flush) and a painted warning line along both banks.
	var g := Node3D.new()
	g.name = "ChannelDressing"
	parent.add_child(g)
	var f := ArenaKit.mesh_box(g, Vector3(0.0, -DEPTH + 0.03, 0.0), Vector3(SEG_HALF * 2.0, 0.02, FLOOR_HALF * 1.95), REFINERY.water(true))
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _tank(parent: Node3D, p: Vector3, plant: REFINERY, index: int) -> void:
	var white := REFINERY.coating()
	var body := ArenaKit.cyl_body(parent, "Evaporator", p, TANK_RAD, 10.0, white, 36)
	ArenaKit.mesh_cyl(body, Vector3(0.0, 10.0, 0.0), 2.0, TANK_RAD, 2.0, white, 36)
	plant.dress_tank(body, index)


func _surge(parent: Node3D) -> void:
	var hz := HazardZone.new()
	hz.name = "SurgeChannel"
	hz.warn_s = 1.5
	hz.active_s = 1.0
	hz.cooldown_s = 12.0
	hz.hit_damage = 30.0
	hz.dps = 0.0
	hz.launch = Vector3(0.0, 15000.0, 0.0)
	hz.weapon_name = "Surge"
	hz.test_point = Vector3(20.0, -DEPTH + 0.8, 0.0)
	hz.inside = func(q: Vector3) -> bool:
		var h := height(q.x, q.z)
		return h < -0.6 and q.y < h + 3.5
	parent.add_child(hz)
	var yellow := ArenaKit.glow(Color(1.0, 0.85, 0.1), 6.0)
	# Telegraph: a row of beacons along both bank tops.
	var warn := Node3D.new()
	warn.name = "Warn"
	hz.add_child(warn)
	for sz in [-1.0, 1.0]:
		for i in 15:
			var x := -SEG_HALF + i * (SEG_HALF * 2.0 / 14.0)
			ArenaKit.mesh_box(warn, Vector3(x, 0.18, sz * (FLOOR_HALF + BANK + 1.8)), Vector3(2.12, 0.27, 0.88), yellow)
	# Active: arcs crackling along the floor and up the banks.
	var arcs := Node3D.new()
	arcs.name = "Arcs"
	hz.add_child(arcs)
	REFINERY.current(arcs, -DEPTH)
	var light := OmniLight3D.new()
	light.light_color = Color(0.5, 0.75, 1.0)
	light.light_energy = 3.2
	light.omni_range = 60.0
	light.position = Vector3(0.0, 2.0, 0.0)
	arcs.add_child(light)
	hz.warn_nodes = [warn]
	hz.active_nodes = [arcs]
	# Switches: a plate on each bank and a pylon with the ready lamp.
	var lamps: Array = []
	for sp in SWITCHES:
		var plate := ArenaKit.mesh_cyl(parent, sp + Vector3(0.0, 0.02, 0.0), 3.0, 3.0, 0.08, ArenaKit.glow(Color(0.3, 0.7, 1.0), 1.5), 28)
		plate.name = "SurgePlate"
		var ring := ArenaKit.mesh_cyl(parent, sp + Vector3(0.0, 0.03, 0.0), 3.3, 3.3, 0.06, Junkyard._hazard_mat(), 28)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var side := 1.0 if sp.z > 0.0 else -1.0
		var pylon := ArenaKit.box_body(parent, "SurgePylon", sp + Vector3(-5.0, 1.75, side * 2.0), Vector3(1.2, 3.5, 1.2), ArenaKit.mat(Color(0.25, 0.27, 0.3), 0.5, 0.7))
		ArenaKit.mesh_box(pylon, Vector3(0.0, 0.4, -side * 0.62), Vector3(0.8, 0.8, 0.06), Junkyard._hazard_mat())
		var lamp := ArenaKit.mesh_cyl(pylon, Vector3(0.0, 1.75, 0.0), 0.45, 0.45, 0.6, ArenaKit.glow(Color(0.2, 1.0, 0.35), 4.0), 16)
		lamps.append(lamp)
		hz.triggers.append({"pos": sp, "radius": 3.0})
	hz.lamp_nodes = lamps

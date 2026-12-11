extends MapDef

## Map 3: Flare Field. A Kuwait desert oil field at last light. Inspired by TM2's Holland (flat,
## open, a few landmarks, hit-and-run laps), TM Black's Suburbs (rolling hills for jumps) and V8's
## Hoover Dam generators (blow up the machinery to hurt whoever stands next to it). See
## docs/map-research.md.
##  - Open sand bowl with a curved berm all round (r 80 -> 96): ride it like a Rocket League wall.
##  - Four smooth hills on the diagonals with turbo on top: jump them.
##  - THE MANIFOLD: the power missile sits in the open centre between four WELLHEADS. Shoot a
##    wellhead (2 rockets, or a lot of MG) and it blows up (blast credited to you) and burns as a
##    fire column for 8 s, then crews rebuild it after 30 s.
##  - Two gas-flare stacks (east / west) light the field; repair sits behind each one.
##  - Kickers north and south throw you onto the freeze and mines pads.

const BERM_R := 80.0
const BERM_H := 6.0
const HILL_R := 52.0
const HILL_RAD := 13.0
const HILL_H := 3.2
const WELL_R := 11.0
const WELL_ANGLES := [45.0, 135.0, 225.0, 315.0]
const FLARES := [0.0, 180.0]
const FLARE_R := 66.0


static func at(angle_deg: float, r: float, y := 0.0) -> Vector3:
	var a := deg_to_rad(angle_deg)
	return Vector3(cos(a) * r, y, sin(a) * r)


static func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var h := 0.0
	if r > BERM_R:
		var t := minf((r - BERM_R) / 16.0, 1.0)
		h += BERM_H * t * t + 3.0 * ArenaKit.smooth01((r - BERM_R - 16.0) / 12.0)
	for a in [45.0, 135.0, 225.0, 315.0]:
		var c := at(a, HILL_R)
		var d := Vector2(x - c.x, z - c.z).length()
		if d < HILL_RAD:
			h += HILL_H * 0.5 * (1.0 + cos(PI * d / HILL_RAD))
	return h


func _init() -> void:
	id = "flare_field"
	display_name = "Flare Field"
	description = "Desert oil field at last light. The power missile sits between four wellheads: shoot one and it blows up and burns. Hills to jump, a berm to wall-ride."
	thumbnail = "res://assets/maps/flare_field_thumb.jpg"
	seed = 4113
	bounds_radius = 96.0
	kill_floor_y = -5.0
	world_node_name = "FlareField"
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "king_of_the_hill", "battle_royale"])
	player_start = {"pos": Vector3(0.0, 1.2, 22.0), "yaw": 0.0}

	var k := 0
	for a in [22.5, 67.5, 112.5, 157.5, 202.5, 247.5, 292.5, 337.5]:
		spawns.append({"id": "ffa_%02d" % k, "group": GROUP_FFA, "pos": at(a, 30.0, 1.3)})
		k += 1
	for a in [22.5, 67.5, 112.5, 157.5, 202.5, 247.5, 292.5, 337.5]:
		spawns.append({"id": "ffa_%02d" % k, "group": GROUP_FFA, "pos": at(a, 68.0, 1.3)})
		k += 1
	var ta := [150.0, 160.0, 200.0, 210.0]
	for i in 4:
		spawns.append({"id": "team_a_%d" % i, "group": GROUP_TEAM_A, "pos": at(ta[i], 72.0, 1.3)})
		spawns.append({"id": "team_b_%d" % i, "group": GROUP_TEAM_B, "pos": at(ta[i] - 180.0, 72.0, 1.3)})

	var spots := [
		["power", Vector3(0.0, 0.0, 0.0)],          # between the four wellheads
		["napalm", Vector3(-32.0, 0.0, 0.0)],
		["homing", Vector3(32.0, 0.0, 0.0)],
		["freeze", Vector3(0.0, 0.0, -66.0)],       # north kicker landing
		["mines", Vector3(0.0, 0.0, 66.0)],         # south kicker landing
		["repair", at(0.0, 77.0)],                  # behind the east flare
		["repair", at(180.0, 77.0)],                # behind the west flare
		["shield", at(60.0, 74.0)],
		["shield", at(240.0, 74.0)],
	]
	for a in [45.0, 135.0, 225.0, 315.0]:          # turbo on every hill top
		spots.append(["heat", at(a, HILL_R, HILL_H)])
	var n := {}
	for s in spots:
		n[s[0]] = int(n.get(s[0], 0)) + 1
		pads.append({"id": "%s_%d" % [s[0], n[s[0]]], "kind": s[0], "pos": s[1]})

	var wp: Array = []
	for a in [0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0]:
		wp.append(at(a + 22.5, 40.0))
	for a in [30.0, 90.0, 150.0, 210.0, 270.0, 330.0]:
		wp.append(at(a, 70.0))
	for i in wp.size():
		waypoints.append({"id": "wp_%02d" % i, "pos": wp[i]})

	zones = {
		"hill": {"type": ZONE_HILL, "pos": Vector3.ZERO, "radius": 8.0},
		"ring": {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": 94.0},
		"flag_a": {"type": ZONE_FLAG, "team": GROUP_TEAM_A, "pos": at(195.0, 74.0)},
		"flag_b": {"type": ZONE_FLAG, "team": GROUP_TEAM_B, "pos": at(15.0, 74.0)},
	}
	env = {
		"hdri": "",
		"sky_top": Color(0.07, 0.08, 0.20),
		"sky_horizon": Color(0.85, 0.42, 0.20),
		"ground_bottom": Color(0.12, 0.08, 0.06),
		"sky_energy": 0.9,
		"ambient": 0.45,
		"fog_color": Color(0.42, 0.26, 0.22),
		"fog_density": 0.0022,
		"fog_sky_affect": 0.15,
		"sun_rot": Vector3(-17.0, 200.0, 0.0),
		"sun_color": Color(1.0, 0.66, 0.42),
		"sun_energy": 1.6,
		"fill_rot": Vector3(-35.0, 20.0, 0.0),
		"fill_color": Color(0.45, 0.50, 0.85),
		"fill_energy": 0.55,
	}


func build(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var sand := Junkyard._pbr("sand", Vector3(0.08, 0.08, 0.08), true, Color(0.82, 0.66, 0.50), 1.0)
	ArenaKit.heightfield(parent, 112.0, 2.0, func(x: float, z: float) -> float: return height(x, z), sand)
	for a in WELL_ANGLES:
		_wellhead(parent, at(a, WELL_R), a)
	for a in FLARES:
		_flare_stack(parent, at(a, FLARE_R))
	Junkyard._ramp(parent, Vector3(0.0, 0.0, -36.0), 0.0, 16.0, 12.0, 2.8)
	Junkyard._ramp(parent, Vector3(0.0, 0.0, 36.0), 180.0, 16.0, 12.0, 2.8)
	_pipes(parent)
	_dressing(parent, rng)


## Bots: go around the wellheads and flare stacks; hills and the berm are drivable.
func route(pos: Vector3, goal: Vector3) -> Vector3:
	var obs: Array = []
	for a in WELL_ANGLES:
		obs.append([at(a, WELL_R), 1.6])
	for a in FLARES:
		obs.append([at(a, FLARE_R), 2.6])
	return ArenaKit.detour(pos, goal, obs, 2.0)


# --- pieces -----------------------------------------------------------------------------------

func _wellhead(parent: Node3D, p: Vector3, angle: float) -> void:
	var d := Destructible.new()
	d.name = "Wellhead_%d" % int(angle)
	d.position = p
	d.max_hp = 2.0
	d.catch_radius = 4.5
	d.centre_h = 1.5
	d.blast_radius = 11.0
	d.blast_damage = 38.0
	d.blast_impulse = 12000.0
	d.respawn_s = 30.0
	d.weapon_name = "Wellhead"
	var steel := ArenaKit.mat(Color(0.30, 0.32, 0.34), 0.5, 0.7)
	var red := ArenaKit.mat(Color(0.75, 0.08, 0.05), 0.5, 0.3)
	var intact := StaticBody3D.new()
	intact.name = "Intact"
	ArenaKit.mesh_cyl(intact, Vector3.ZERO, 2.0, 2.2, 0.3, ArenaKit.mat(Color(0.55, 0.52, 0.48)))
	ArenaKit.mesh_cyl(intact, Vector3(0.0, 0.3, 0.0), 0.45, 0.55, 3.4, steel, 12)
	for y in [1.2, 2.4]:
		var wheel := ArenaKit.mesh_cyl(intact, Vector3(0.0, y, 0.0), 0.9, 0.9, 0.12, red, 16)
		wheel.rotation_degrees = Vector3(0.0, 0.0, 0.0)
	var arm := ArenaKit.mesh_box(intact, Vector3(1.0, 1.8, 0.0), Vector3(2.0, 0.35, 0.35), steel)
	arm.rotation_degrees.y = -angle
	var cap := ArenaKit.mesh_box(intact, Vector3(0.0, 3.8, 0.0), Vector3(0.9, 0.3, 0.9), red)
	cap.name = "Cap"
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 1.3
	sh.height = 4.0
	cs.shape = sh
	cs.position = Vector3(0.0, 2.0, 0.0)
	intact.add_child(cs)
	d.intact = intact
	d.add_child(intact)
	# Wreck: blackened stump, no collision (nothing to snag on).
	var wreck := Node3D.new()
	wreck.name = "Wreck"
	ArenaKit.mesh_cyl(wreck, Vector3.ZERO, 1.8, 2.3, 0.35, ArenaKit.mat(Color(0.08, 0.07, 0.06)))
	ArenaKit.mesh_cyl(wreck, Vector3(0.0, 0.3, 0.0), 0.3, 0.55, 0.9, ArenaKit.mat(Color(0.1, 0.09, 0.08), 0.9, 0.4), 10)
	d.wreck = wreck
	# Fire column: a hazard zone fired by the break.
	var fire := HazardZone.new()
	fire.name = "Fire"
	fire.warn_s = 0.0
	fire.active_s = 8.0
	fire.cooldown_s = 0.5
	fire.hit_damage = 6.0
	fire.dps = 16.0
	fire.launch = Vector3(0.0, 2500.0, 0.0)
	fire.weapon_name = "Burn"
	fire.warn_sfx = ""
	fire.active_sfx = "napalm"
	var centre := p
	fire.inside = func(q: Vector3) -> bool:
		return Vector2(q.x - centre.x, q.z - centre.z).length() < 5.5 and q.y < centre.y + 6.0
	var col := Node3D.new()
	col.name = "Flames"
	var cone := ArenaKit.mesh_cyl(col, Vector3.ZERO, 0.4, 3.2, 9.0, ArenaKit.glow(Color(1.0, 0.45, 0.08), 6.0), 16)
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core := ArenaKit.mesh_cyl(col, Vector3.ZERO, 0.2, 1.6, 12.0, ArenaKit.glow(Color(1.0, 0.85, 0.3), 8.0), 12)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring := ArenaKit.mesh_cyl(col, Vector3.ZERO, 5.5, 5.5, 0.06, ArenaKit.glow(Color(1.0, 0.3, 0.05), 2.0), 32)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 4.0
	light.omni_range = 22.0
	light.position = Vector3(0.0, 4.0, 0.0)
	col.add_child(light)
	fire.add_child(col)
	fire.active_nodes = [col]
	d.add_child(fire)
	d.on_break = func(by) -> void:
		fire.trigger(by, true)
	parent.add_child(d)


func _flare_stack(parent: Node3D, p: Vector3) -> void:
	var g := Node3D.new()
	g.name = "FlareStack"
	parent.add_child(g)
	var steel := ArenaKit.mat(Color(0.55, 0.50, 0.46), 0.6, 0.6)
	var body := ArenaKit.cyl_body(g, "FlareStack", p, 2.2, 3.0, ArenaKit.mat(Color(0.5, 0.48, 0.45)), 16)
	ArenaKit.mesh_cyl(body, Vector3(0.0, 3.0, 0.0), 0.7, 1.1, 26.0, steel, 12)
	for i in 4:   # guy-wire stripes, red/white bands near the top
		ArenaKit.mesh_cyl(body, Vector3(0.0, 18.0 + i * 2.5, 0.0), 0.78, 0.78, 1.2,
			ArenaKit.mat(Color(0.85, 0.1, 0.08) if i % 2 == 0 else Color(0.92, 0.92, 0.9)), 12)
	var flame := ArenaKit.mesh_cyl(body, Vector3(0.0, 29.0, 0.0), 0.3, 2.0, 7.0, ArenaKit.glow(Color(1.0, 0.5, 0.1), 7.0), 14)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.22)
	light.light_energy = 6.0
	light.omni_range = 70.0
	light.omni_attenuation = 0.8
	light.position = Vector3(0.0, 30.0, 0.0)
	body.add_child(light)


func _pipes(parent: Node3D) -> void:
	# Low pipelines from the wellheads to the flare stacks: visual, flush with the sand.
	var m := ArenaKit.mat(Color(0.42, 0.38, 0.34), 0.6, 0.6)
	var g := Node3D.new()
	g.name = "Pipes"
	parent.add_child(g)
	for a in FLARES:
		var dir := at(a, 1.0)
		var mi := ArenaKit.mesh_box(g, dir * (FLARE_R * 0.5 + 6.0) + Vector3(0.0, 0.12, 0.0) + Vector3(-dir.z, 0.0, dir.x) * 4.0,
			Vector3(FLARE_R - 20.0, 0.24, 0.5), m)
		mi.rotation.y = -deg_to_rad(a)


func _dressing(parent: Node3D, rng: RandomNumberGenerator) -> void:
	# Pump jacks outside the berm (silhouettes against the sky) and drums near the flares.
	var g := Node3D.new()
	g.name = "Dressing"
	parent.add_child(g)
	var dark := ArenaKit.mat(Color(0.12, 0.11, 0.10), 0.7, 0.4)
	for i in 10:
		var a := 18.0 + 36.0 * i + rng.randf_range(-6.0, 6.0)
		var p := at(a, 104.0 + rng.randf_range(0.0, 4.0))
		p.y = height(p.x, p.z)
		var base := ArenaKit.mesh_box(g, p + Vector3(0.0, 2.0, 0.0), Vector3(1.0, 4.0, 1.0), dark)
		var beam := ArenaKit.mesh_box(g, p + Vector3(0.0, 4.2, 0.0), Vector3(0.6, 0.6, 9.0), dark)
		beam.rotation_degrees = Vector3(rng.randf_range(-15.0, 15.0), a, 0.0)
		base.rotation_degrees.y = a
	for a in FLARES:
		for j in 3:
			Junkyard._drum(g, at(a + 8.0 + j * 2.0, FLARE_R + 6.0), j == 0)

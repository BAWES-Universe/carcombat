extends MapDef

## Map 4: Corniche. A Gulf seafront plaza at sunset. Inspired by TM2's Paris (blow up the tower
## and it becomes a bridge to the rooftops) and V8's Casino City (the best pickups are on the
## rooftops; reaching them is the skill). See docs/map-research.md.
##  - Open paved plaza; the sea beyond the south wall.
##  - THE SOUQ ROOF: a 68 m long rooftop deck along the north edge, 5 m up, with the power
##    missile, repair and shield on it. Two ramps up its south face, at its ends.
##  - THE SEA TOWER: a needle-and-sphere water tower in front of the roof. Shoot it down (4
##    rockets) and it falls onto the roof, crushing whoever is under it, and lies there as a
##    third ramp straight up to the power missile. Rebuilt after 60 s.
##  - A dhow on stands as cover in the south, kickers flying toward the sea wall.

const DECK_HALF_X := 34.0
const DECK_Z0 := -66.0          ## south face
const DECK_Z1 := -82.0          ## north face
const DECK_H := 5.0
const RAMP_X := 26.0            ## ramp centre lines (|x|)
const RAMP_LEN := 22.0
const RAMP_W := 12.0
const TOWER := Vector3(0.0, 0.0, -38.0)
const FALL_LEN := 30.0
const DHOW := Vector3(0.0, 0.0, 60.0)
const KICKERS := [Vector3(-46.0, 0.0, 26.0), Vector3(46.0, 0.0, 26.0)]

var tower_ramp_up := false      ## true while the fallen tower lies on the roof


func _init() -> void:
	id = "corniche"
	display_name = "Corniche"
	description = "Gulf seafront at sunset. The power missile is on the souq roof. Shoot down the Sea Tower and it falls onto the roof as a ramp, crushing anyone underneath."
	thumbnail = "res://assets/maps/corniche_thumb.jpg"
	seed = 965
	bounds_radius = 94.0
	kill_floor_y = -5.0
	world_node_name = "Corniche"
	modes = PackedStringArray(["deathmatch", "team_deathmatch", "king_of_the_hill", "battle_royale"])
	player_start = {"pos": Vector3(0.0, 1.2, 10.0), "yaw": 0.0}

	var k := 0
	for a in [0.0, 45.0, 90.0, 135.0, 180.0, 210.0, 330.0]:
		spawns.append({"id": "ffa_%02d" % k, "group": GROUP_FFA, "pos": ArenaKit.at(a, 38.0, 1.3)})
		k += 1
	for a in [0.0, 30.0, 60.0, 120.0, 150.0, 180.0]:
		spawns.append({"id": "ffa_%02d" % k, "group": GROUP_FFA, "pos": ArenaKit.at(a, 66.0, 1.3)})
		k += 1
	for i in 4:
		spawns.append({"id": "team_a_%d" % i, "group": GROUP_TEAM_A, "pos": Vector3(-74.0, 1.3, -6.0 + 6.0 * i)})
		spawns.append({"id": "team_b_%d" % i, "group": GROUP_TEAM_B, "pos": Vector3(74.0, 1.3, -6.0 + 6.0 * i)})

	var spots := [
		["power", Vector3(0.0, DECK_H, -73.0)],      # the roof, where the tower lands
		["repair", Vector3(-17.0, DECK_H, -76.0)],
		["shield", Vector3(17.0, DECK_H, -76.0)],
		["heat", Vector3(0.0, 0.0, -28.0)],          # at the foot of the Sea Tower
		["napalm", Vector3(-58.0, 0.0, -24.0)],
		["homing", Vector3(58.0, 0.0, -24.0)],
		["freeze", Vector3(0.0, 0.0, 22.0)],
		["heat", Vector3(-46.0, 0.0, 62.0)],         # kicker landings
		["heat", Vector3(46.0, 0.0, 62.0)],
		["mines", Vector3(0.0, 0.0, 76.0)],          # behind the dhow
		["repair", Vector3(74.0, 0.0, 30.0)],
	]
	var n := {}
	for s in spots:
		n[s[0]] = int(n.get(s[0], 0)) + 1
		pads.append({"id": "%s_%d" % [s[0], n[s[0]]], "kind": s[0], "pos": s[1]})

	var wp: Array = [Vector3(-RAMP_X, 0.0, -36.0), Vector3(RAMP_X, 0.0, -36.0), Vector3(-RAMP_X, DECK_H + 1.6, -74.0),
		Vector3(RAMP_X, DECK_H + 1.6, -74.0), Vector3(-30.0, 0.0, 40.0), Vector3(30.0, 0.0, 40.0)]
	for a in [0.0, 60.0, 120.0, 180.0, 240.0, 300.0]:
		wp.append(ArenaKit.at(a, 30.0))
	for a in [10.0, 60.0, 120.0, 170.0]:
		wp.append(ArenaKit.at(a, 72.0))
	for i in wp.size():
		waypoints.append({"id": "wp_%02d" % i, "pos": wp[i]})

	zones = {
		"hill": {"type": ZONE_HILL, "pos": Vector3(0.0, DECK_H, -74.0), "radius": 8.0},
		"ring": {"type": ZONE_RING, "pos": Vector3.ZERO, "radius": 92.0},
		"flag_a": {"type": ZONE_FLAG, "team": GROUP_TEAM_A, "pos": Vector3(-80.0, 0.0, 12.0)},
		"flag_b": {"type": ZONE_FLAG, "team": GROUP_TEAM_B, "pos": Vector3(80.0, 0.0, 12.0)},
	}
	env = {
		"hdri": "",
		"sky_top": Color(0.18, 0.22, 0.48),
		"sky_horizon": Color(0.98, 0.58, 0.42),
		"ground_bottom": Color(0.20, 0.16, 0.18),
		"sky_energy": 1.0,
		"ambient": 0.5,
		"fog_color": Color(0.95, 0.62, 0.50),
		"fog_density": 0.0009,
		"fog_sky_affect": 0.12,
		"sun_rot": Vector3(-20.0, 230.0, 0.0),
		"sun_color": Color(1.0, 0.70, 0.48),
		"sun_energy": 2.4,
		"fill_rot": Vector3(-30.0, 40.0, 0.0),
		"fill_color": Color(0.55, 0.62, 0.95),
		"fill_energy": 0.5,
	}


func build(parent: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	tower_ramp_up = false
	var paving := Junkyard._pbr("concrete", Vector3(0.12, 0.12, 0.12), true, Color(0.66, 0.64, 0.62), 1.0)
	var g := ArenaKit.box_body(parent, "Ground", Vector3(0.0, -0.3, 0.0), Vector3(1200.0, 0.6, 1200.0), paving)
	g.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sea(parent)
	_souq(parent)
	_tower(parent)
	_dhow(parent)
	for kp in KICKERS:
		Junkyard._ramp(parent, kp, 180.0, 16.0, 12.0, 2.8)
	_dressing(parent, rng)


## Bots: reach roof goals by the end ramps; go around the tower, the dhow and the roof block.
func route(pos: Vector3, goal: Vector3) -> Vector3:
	var on_deck := func(p: Vector3, tol: float) -> bool:
		return p.y > DECK_H - tol and absf(p.x) < DECK_HALF_X + 0.5 and p.z < DECK_Z0 + 0.5 and p.z > DECK_Z1 - 0.5
	if on_deck.call(goal, 1.0) and not on_deck.call(pos, 0.8):
		var sx := 1.0 if pos.x >= 0.0 else -1.0
		var foot := Vector3(sx * RAMP_X, 0.0, DECK_Z0 + RAMP_LEN + 8.0)
		var lined := absf(pos.x - sx * RAMP_X) < RAMP_W * 0.35 and pos.z < foot.z + 6.0 and pos.z > DECK_Z0
		if lined:
			return Vector3(sx * RAMP_X, DECK_H, DECK_Z0 - 6.0)
		return ArenaKit.detour(pos, foot, _obstacles(), 2.0)
	# Under-roof: never aim through the roof block from the ground.
	if not on_deck.call(pos, 0.8) and goal.z < DECK_Z0 + 1.0 and absf(goal.x) < DECK_HALF_X + 2.0 and goal.y < 1.0:
		goal = Vector3(goal.x, 0.0, DECK_Z0 + 4.0)
	return ArenaKit.detour(pos, goal, _obstacles(), 2.0)


func _obstacles() -> Array:
	var obs: Array = [[DHOW + Vector3(-5.0, 0.0, 0.0), 4.5], [DHOW + Vector3(5.0, 0.0, 0.0), 4.5]]
	if not tower_ramp_up:
		obs.append([TOWER, 3.2])
	return obs


# --- pieces -----------------------------------------------------------------------------------

func _sea(parent: Node3D) -> void:
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.10, 0.36, 0.44)
	water.roughness = 0.08
	water.metallic = 0.3
	var mi := ArenaKit.mesh_box(parent, Vector3(0.0, 0.03, 380.0), Vector3(1200.0, 0.02, 560.0), water)
	mi.name = "Sea"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Sea wall promenade edge just outside the arena wall.
	ArenaKit.mesh_box(parent, Vector3(0.0, 0.4, 99.0), Vector3(400.0, 0.8, 2.0), ArenaKit.mat(Color(0.85, 0.80, 0.70)))


func _souq(parent: Node3D) -> void:
	var g := Node3D.new()
	g.name = "Souq"
	parent.add_child(g)
	var plaster := Junkyard._pbr("concrete", Vector3(0.2, 0.2, 0.2), true, Color(0.90, 0.78, 0.60), 1.0)
	var depth := DECK_Z0 - DECK_Z1
	var deck := ArenaKit.box_body(g, "SouqRoof", Vector3(0.0, DECK_H * 0.5, (DECK_Z0 + DECK_Z1) * 0.5),
		Vector3(DECK_HALF_X * 2.0, DECK_H, depth), plaster)
	# Arched shopfronts on the south face (dark recesses) and a striped awning line.
	var dark := ArenaKit.mat(Color(0.10, 0.07, 0.05))
	var lamp := ArenaKit.glow(Color(1.0, 0.72, 0.35), 2.5)
	for i in 9:
		var x := -28.0 + 7.0 * i
		if absf(absf(x) - RAMP_X) < RAMP_W * 0.5 + 1.0:
			continue
		ArenaKit.mesh_box(deck, Vector3(x, -0.6, depth * 0.5 + 0.02), Vector3(4.0, 3.2, 0.1), dark)
		ArenaKit.mesh_box(deck, Vector3(x, 1.15, depth * 0.5 + 0.03), Vector3(4.4, 0.3, 0.1), lamp)
	ArenaKit.mesh_box(deck, Vector3(0.0, DECK_H * 0.5 + 0.06, depth * 0.5 - 0.3), Vector3(DECK_HALF_X * 2.0, 0.14, 0.6), Junkyard._hazard_mat())
	# Wind towers (barjeel) at the back corners: silhouette, on the roof's north edge.
	for sx in [-1.0, 1.0]:
		var bt := ArenaKit.box_body(g, "WindTower", Vector3(sx * (DECK_HALF_X - 3.0), DECK_H + 4.0, DECK_Z1 + 2.5), Vector3(4.0, 8.0, 4.0), plaster)
		ArenaKit.mesh_box(bt, Vector3(0.0, 2.0, 2.02), Vector3(2.4, 3.0, 0.1), dark)
	# End ramps up the south face.
	for sx in [-1.0, 1.0]:
		Junkyard._ramp(g, Vector3(sx * RAMP_X, 0.0, DECK_Z0 + RAMP_LEN * 0.5), 0.0, RAMP_LEN, RAMP_W, DECK_H - 0.15)


func _tower(parent: Node3D) -> void:
	var d := Destructible.new()
	d.name = "SeaTower"
	d.position = TOWER
	d.max_hp = 4.0
	d.catch_radius = 6.0
	d.centre_h = 3.0
	d.blast_radius = 9.0
	d.blast_damage = 30.0
	d.respawn_s = 60.0
	d.weapon_name = "Sea Tower"
	var white := ArenaKit.mat(Color(0.92, 0.92, 0.90), 0.4, 0.2)
	var blue := ArenaKit.mat(Color(0.05, 0.32, 0.52), 0.3, 0.1)
	var green := ArenaKit.mat(Color(0.10, 0.45, 0.32), 0.35, 0.1)
	var intact := StaticBody3D.new()
	intact.name = "Intact"
	ArenaKit.mesh_cyl(intact, Vector3.ZERO, 2.6, 3.0, 3.0, ArenaKit.mat(Color(0.8, 0.74, 0.62)), 20)
	ArenaKit.mesh_cyl(intact, Vector3(0.0, 3.0, 0.0), 0.35, 1.1, 31.0, white, 16)
	var s1 := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 4.6
	sm.height = 9.2
	s1.mesh = sm
	s1.material_override = blue
	s1.position = Vector3(0.0, 19.0, 0.0)
	intact.add_child(s1)
	for i in 5:   # sequin-like discs
		var band := ArenaKit.mesh_cyl(intact, Vector3(0.0, 16.6 + i * 1.2, 0.0), 4.65 - absf(i - 2.0) * 0.6, 4.65 - absf(i - 2.0) * 0.6, 0.3, green, 24)
		band.name = "Band%d" % i
	var s2 := MeshInstance3D.new()
	var sm2 := SphereMesh.new()
	sm2.radius = 2.2
	sm2.height = 4.4
	s2.mesh = sm2
	s2.material_override = blue
	s2.position = Vector3(0.0, 27.0, 0.0)
	intact.add_child(s2)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 2.8
	sh.height = 6.0
	cs.shape = sh
	cs.position = Vector3(0.0, 3.0, 0.0)
	intact.add_child(cs)
	var cs2 := CollisionShape3D.new()
	var sh2 := SphereShape3D.new()
	sh2.radius = 4.6
	cs2.shape = sh2
	cs2.position = Vector3(0.0, 19.0, 0.0)
	intact.add_child(cs2)
	var cs3 := CollisionShape3D.new()
	var sh3 := CylinderShape3D.new()
	sh3.radius = 0.9
	sh3.height = 28.0
	cs3.shape = sh3
	cs3.position = Vector3(0.0, 17.0, 0.0)
	intact.add_child(cs3)
	d.intact = intact
	d.add_child(intact)

	# Wreck: the shaft lying from the base onto the roof edge (a ramp), the sphere crushed on the
	# roof's front edge. Pivot at the base; it starts upright and falls north.
	var alpha := asin((DECK_H + 0.25) / FALL_LEN)
	var wreck := Node3D.new()
	wreck.name = "Fallen"
	var pivot := StaticBody3D.new()
	pivot.name = "TowerRamp"
	wreck.add_child(pivot)
	var slab_size := Vector3(7.0, 0.6, FALL_LEN)
	ArenaKit.mesh_box(pivot, Vector3(0.0, 0.0, -FALL_LEN * 0.5), slab_size, white)
	ArenaKit.mesh_box(pivot, Vector3(0.0, 0.31, -FALL_LEN * 0.5), Vector3(1.4, 0.04, FALL_LEN - 1.0), Junkyard._hazard_mat())
	var cs4 := CollisionShape3D.new()
	var sh4 := BoxShape3D.new()
	sh4.size = slab_size
	cs4.shape = sh4
	cs4.position = Vector3(0.0, 0.0, -FALL_LEN * 0.5)
	pivot.add_child(cs4)
	var debris := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 3.0
	dm.height = 3.0
	dm.is_hemisphere = true
	debris.mesh = dm
	debris.material_override = blue
	debris.position = Vector3(10.0, 0.0, 4.0)
	wreck.add_child(debris)
	d.wreck = wreck
	var me := self
	d.on_break = func(by) -> void:
		pivot.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		var tw := pivot.create_tween()
		tw.tween_property(pivot, "rotation:x", alpha, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void:
			me.tower_ramp_up = true
			var land := TOWER + Vector3(0.0, DECK_H, -FALL_LEN * cos(alpha))
			CombatFX.explosion(d.get_parent(), land, 1.6)
			AudioDirector.play_explosion(land, true)
			# Crushed: anyone under the falling shaft.
			for c in pivot.get_tree().get_nodes_in_group("combatant"):
				if not c.alive or c.car == null:
					continue
				var q: Vector3 = c.car.global_position
				if absf(q.x - TOWER.x) < 4.5 and q.z < TOWER.z - 3.0 and q.z > TOWER.z - FALL_LEN - 1.0:
					c.take_hit({"attacker": by if by != null and is_instance_valid(by) else null, "amount": 45.0,
						"point": q, "normal": Vector3.UP, "dir": Vector3.DOWN, "impulse": Vector3(0.0, -6000.0, 0.0),
						"weapon": "Sea Tower", "central": true}))
	d.on_restore = func() -> void:
		me.tower_ramp_up = false
		pivot.rotation = Vector3(alpha, 0.0, 0.0)
	parent.add_child(d)


func _dhow(parent: Node3D) -> void:
	var g := Node3D.new()
	g.name = "Dhow"
	parent.add_child(g)
	var wood := ArenaKit.mat(Color(0.45, 0.27, 0.14), 0.8)
	var hull := ArenaKit.box_body(g, "DhowHull", DHOW + Vector3(0.0, 2.2, 0.0), Vector3(18.0, 3.2, 5.0), wood)
	ArenaKit.mesh_box(hull, Vector3(9.8, 0.8, 0.0), Vector3(3.0, 2.0, 3.0), wood, Vector3(0.0, 0.0, 30.0))
	ArenaKit.mesh_box(hull, Vector3(-9.4, 1.2, 0.0), Vector3(2.0, 2.4, 3.6), wood, Vector3(0.0, 0.0, -20.0))
	ArenaKit.mesh_box(hull, Vector3(0.0, 1.0, 0.0), Vector3(18.2, 0.25, 5.1), ArenaKit.mat(Color(0.9, 0.85, 0.7)))
	var mast := ArenaKit.mesh_cyl(hull, Vector3(2.0, 1.6, 0.0), 0.2, 0.3, 12.0, wood, 8)
	mast.rotation_degrees.z = -8.0
	for sx in [-6.0, 0.0, 6.0]:   # cradle stands (the hull collider reaches the ground via these)
		ArenaKit.box_body(g, "DhowStand", DHOW + Vector3(sx, 0.3, 0.0), Vector3(1.0, 0.6, 5.6), ArenaKit.mat(Color(0.3, 0.3, 0.32)))


func _dressing(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var g := Node3D.new()
	g.name = "Dressing"
	parent.add_child(g)
	var trunk := ArenaKit.mat(Color(0.42, 0.32, 0.22), 0.9)
	var leaf := ArenaKit.mat(Color(0.20, 0.42, 0.16), 0.8)
	# Palms along the outside of the wall (no collision inside the arena).
	for i in 24:
		var a := 7.5 + 15.0 * i
		var p := ArenaKit.at(a, 101.0 + rng.randf_range(0.0, 3.0))
		if p.z > 60.0:
			continue
		var h := rng.randf_range(7.0, 10.0)
		ArenaKit.mesh_cyl(g, p, 0.25, 0.4, h, trunk, 8)
		for j in 6:
			var fr := ArenaKit.mesh_box(g, p + Vector3(0.0, h, 0.0), Vector3(0.5, 0.1, 4.0), leaf)
			fr.rotation_degrees = Vector3(20.0, j * 60.0 + rng.randf_range(0.0, 20.0), 0.0)
	# Paving pattern: two flush coloured bands across the plaza (reads as lanes).
	var band := ArenaKit.mat(Color(0.55, 0.30, 0.20), 0.9)
	for z in [-12.0, 40.0]:
		var b := ArenaKit.mesh_box(g, Vector3(0.0, 0.015, z), Vector3(180.0, 0.03, 4.0), band)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Street lamps along the inside of the wall: visual only.
	var lamp := ArenaKit.glow(Color(1.0, 0.8, 0.5), 3.0)
	for i in 12:
		var a := 15.0 + 30.0 * i
		var p := ArenaKit.at(a, 96.5)
		ArenaKit.mesh_cyl(g, p, 0.12, 0.15, 6.0, ArenaKit.mat(Color(0.2, 0.2, 0.22), 0.5, 0.8), 6)
		ArenaKit.mesh_box(g, p + Vector3(0.0, 6.1, 0.0), Vector3(0.6, 0.3, 0.6), lamp)

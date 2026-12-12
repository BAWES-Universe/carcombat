extends RefCounted
class_name Canyon

## Map 2 geometry (#33): "Rust Canyon", an abandoned oil field in a red-rock canyon.
## Layout (Twisted Metal style: open lanes, a few landmarks, the best pickup at the riskiest spot):
##  - THE SPINE: a 36 m long, 2.6 m high causeway across the middle (east-west), a ramp at each
##    end only. The power missile sits in its middle: you are exposed from both sides up there,
##    and the only ways off are the ends or a drop.
##  - Two big layered mesas (NE / SW) and two thin hoodoo pillars (NW / SE) break sightlines and
##    split the outer ring into lanes; repair pads hide in the dead ends behind the mesas.
##  - Oil-tank farms (one burning) and pipelines as cover on the outer loop; two derricks flank
##    the north/south kicker approaches; kickers launch onto the mines / shield pads.
##  - Canyon walls of layered rock outside the containment wall, a ring road and a service road.
## Data the game reads (spawns, pads, zones, waypoints) lives in scripts/maps/canyon_map.gd.
## Deterministic: all jitter comes from the seed passed to build().

const WORKS := preload("res://scripts/world/oilworks.gd")
const GEOLOGY := preload("res://scripts/world/canyon_geology.gd")
const SPINE_HALF_L := 18.0       ## half-length of the deck along X
const SPINE_HALF_W := 4.0        ## half-width along Z
const SPINE_H := 2.6
const SPINE_RAMP_LEN := 12.0
const SPINE_RAMP_RISE := 2.3
## Solid rock / tank obstacles: [angle_deg, r, radius, height, kind]
const MESAS := [[45.0, 56.0, 12.0, 17.0, "mesa"], [225.0, 56.0, 12.0, 15.0, "mesa"],
	[135.0, 50.0, 4.5, 21.0, "hoodoo"], [315.0, 50.0, 4.5, 19.0, "hoodoo"]]
const TANK_FARMS := [[112.0, 70.0, true], [292.0, 70.0, false]]   ## [angle, r, burning]
const PIPELINES := [[165.0, 72.0], [345.0, 72.0]]                  ## tangential, 16 m long
const DERRICKS := [Vector3(14.0, 0.0, -20.0), Vector3(-14.0, 0.0, 20.0)]
const KICKERS := [[Vector3(0.0, 0.0, -40.0), 0.0], [Vector3(0.0, 0.0, 40.0), 180.0]]

static func at(angle_deg: float, r: float) -> Vector3:
	var a := deg_to_rad(angle_deg)
	return Vector3(cos(a) * r, 0.0, sin(a) * r)


## Circles bots steer around: [centre (y=0), radius]. Used by CanyonMap.route().
static func obstacles() -> Array:
	var out: Array = []
	for m in MESAS:
		out.append([at(m[0], m[1]), float(m[2]) + 1.0])
	for t in TANK_FARMS:
		out.append([at(t[0], t[1]), 9.0])
	for d in DERRICKS:
		out.append([d, 3.2])
	return out


static func build(parent: Node3D, seed_value: int) -> void:
	_ground(parent)
	_spine(parent)
	GEOLOGY.new().build(parent, seed_value, MESAS)
	for t in TANK_FARMS:
		_tank_farm(parent, at(t[0], t[1]), float(t[0]), t[2])
	for p in PIPELINES:
		_pipeline(parent, at(p[0], p[1]), float(p[0]))
	for d in DERRICKS:
		_derrick(parent, d)
	for k in KICKERS:
		Junkyard._ramp(parent, k[0], k[1], 16.0, 12.0, 2.8)
	_scatter(parent)


# --- materials --------------------------------------------------------------------------------

static func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


# --- pieces -----------------------------------------------------------------------------------

static func _box_body(parent: Node3D, body_name: String, pos: Vector3, size: Vector3, mat: Material, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = pos
	body.rotation.y = yaw
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	parent.add_child(body)
	return body


static func _ground(parent: Node3D) -> void:
	var body := _box_body(parent, "Ground", Vector3(0.0, -0.3, 0.0), Vector3(1200.0, 0.6, 1200.0), WORKS.floor_mat(false))
	body.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _spine(parent: Node3D) -> void:
	var g := Node3D.new()
	g.name = "Spine"
	parent.add_child(g)
	var concrete := Junkyard._pbr("concrete", Vector3(0.35, 0.35, 0.35), true, Color(0.78, 0.66, 0.58), 1.0)
	var size := Vector3(SPINE_HALF_L * 2.0, SPINE_H, SPINE_HALF_W * 2.0)
	var deck := _box_body(g, "SpineDeck", Vector3(0.0, SPINE_H * 0.5, 0.0), size, concrete)
	var steel := Junkyard._pbr("rust_iron", Vector3(0.5, 0.5, 0.5), true, Color(0.62, 0.40, 0.28), 0.95)
	for sgn in [-1.0, 1.0]:
		# Hazard trim along both long edges, rusted steel skirts, and support piers for silhouette.
		var trim := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(SPINE_HALF_L * 2.0, 0.14, 0.5)
		trim.mesh = tb
		trim.material_override = Junkyard._hazard_mat()
		trim.position = Vector3(0.0, SPINE_H * 0.5 + 0.07, sgn * (SPINE_HALF_W - 0.25))
		deck.add_child(trim)
		var skirt := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(SPINE_HALF_L * 2.0 + 0.2, SPINE_H * 0.5, 0.14)
		skirt.mesh = sb
		skirt.material_override = steel
		skirt.position = Vector3(0.0, -SPINE_H * 0.2, sgn * (SPINE_HALF_W + 0.07))
		deck.add_child(skirt)
		for k in 5:
			var pier := MeshInstance3D.new()
			var pb := BoxMesh.new()
			pb.size = Vector3(0.7, SPINE_H, 0.4)
			pier.mesh = pb
			pier.material_override = steel
			pier.position = Vector3(-14.0 + 7.0 * k, 0.0, sgn * (SPINE_HALF_W + 0.25))
			deck.add_child(pier)
		# Red beacon lamps on the four corners.
		for e in [-1.0, 1.0]:
			var lamp := MeshInstance3D.new()
			var lm := SphereMesh.new()
			lm.radius = 0.3
			lm.height = 0.6
			lamp.mesh = lm
			lamp.material_override = _glow(Color(1.0, 0.18, 0.1), 6.0)
			lamp.position = Vector3(e * (SPINE_HALF_L - 0.5), SPINE_H * 0.5 + 0.4, sgn * (SPINE_HALF_W - 0.5))
			deck.add_child(lamp)
	# Ramps only at the two ends: yaw 90 raises its far end toward -X (onto the east end).
	var d := SPINE_HALF_L + SPINE_RAMP_LEN * 0.5
	Junkyard._ramp(g, Vector3(d, 0.0, 0.0), 90.0, SPINE_RAMP_LEN, SPINE_HALF_W * 2.0, SPINE_RAMP_RISE)
	Junkyard._ramp(g, Vector3(-d, 0.0, 0.0), -90.0, SPINE_RAMP_LEN, SPINE_HALF_W * 2.0, SPINE_RAMP_RISE)
	# A gantry sign over the middle so the Spine reads from anywhere.
	for sgn in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.4, 6.0, 0.4)
		post.mesh = pm
		post.material_override = steel
		post.position = Vector3(0.0, SPINE_H + 3.0, sgn * (SPINE_HALF_W + 0.6))
		g.add_child(post)
	var beam := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(0.6, 1.4, SPINE_HALF_W * 2.0 + 1.6)
	beam.mesh = bb
	beam.material_override = steel
	beam.position = Vector3(0.0, SPINE_H + 6.4, 0.0)
	g.add_child(beam)
	var sign := WORKS.new()
	for side in [-1, 1]:
		sign.frame = Transform3D(Basis(Vector3.UP, side * PI * 0.5), Vector3.UP * (SPINE_H + 6.4))
		sign.box(Vector3(0, 0, 0.31), Vector3(10.1, 2.14, 0.22), Color("175150"))
		for edge in [-1, 1]:
			sign.box(Vector3(0, edge, 0.43), Vector3(9.94, 0.11, 0.07), WORKS.GOLD)
			sign.box(Vector3(edge*4.9, 0, 0.43), Vector3(0.11, 2.04, 0.07), WORKS.GOLD)
			for i in 2:
				var x: float = edge*(3.81 + i*0.52)
				for y in [-1, 1]:
					sign.beam(Vector3(x, 0, 0.48), Vector3(x+edge*0.4, y*0.65, 0.48), 0.17, WORKS.GOLD)
			for i in 3:
				var x: float = edge*(0.97 + i*1.41)
				sign.box(Vector3(x, 1.18, 0.37), Vector3(0.94, 0.23, 0.6), WORKS.STEEL)
				sign.box(Vector3(x, 1.1, 0.65), Vector3(0.74, 0.093, 0.15), WORKS.LIGHT, true)
			var leg := Vector3(edge*4.6, -3.66, 0.36)
			sign.box(leg, Vector3(0.16, 5.26, 0.14), WORKS.RUST)
			for i in 7:
				sign.box(leg+Vector3.UP*(i*0.7-2.14), Vector3(0.18, 0.12, 0.84), WORKS.STEEL)
	sign.flush(g, true)
	for sgn in [-1.0, 1.0]:
		var lbl := Label3D.new()
		lbl.text = "THE SPINE"
		lbl.font = HudIcons.display_font()
		lbl.font_size = 150
		lbl.pixel_size = 0.008
		lbl.modulate = Color("ffeecc")
		lbl.outline_size = 0
		lbl.position = Vector3(sgn * 0.47, SPINE_H + 6.4, 0.0)
		lbl.rotation.y = sgn * PI * 0.5
		g.add_child(lbl)


static func _tank(parent: Node3D, pos: Vector3, radius: float, height: float, col: Color) -> void:
	var body := StaticBody3D.new()
	body.name = "OilTank"
	body.position = pos
	var steel := Junkyard._pbr("rust_iron", Vector3(0.35, 0.35, 0.35), true, col, 0.9)
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 20
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = steel
	mi.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(mi)
	var roof := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = radius * 0.15
	rm.bottom_radius = radius * 1.02
	rm.height = radius * 0.35
	rm.radial_segments = 20
	roof.mesh = rm
	roof.material_override = steel
	roof.position = Vector3(0.0, height + radius * 0.17, 0.0)
	body.add_child(roof)
	for k in 2:   # painted bands
		var band := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = radius + 0.03
		bm.bottom_radius = radius + 0.03
		bm.height = 0.45
		bm.radial_segments = 20
		band.mesh = bm
		band.material_override = Junkyard._mat(Color(0.85, 0.75, 0.62) if k == 0 else Color(0.75, 0.12, 0.06), 0.7)
		band.position = Vector3(0.0, height * (0.3 + 0.45 * k), 0.0)
		body.add_child(band)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	cs.shape = sh
	cs.position = Vector3(0.0, height * 0.5, 0.0)
	body.add_child(cs)
	parent.add_child(body)


static func _tank_farm(parent: Node3D, centre: Vector3, angle_deg: float, burning: bool) -> void:
	var g := Node3D.new()
	g.name = "TankFarm"
	parent.add_child(g)
	var a := deg_to_rad(angle_deg)
	var tang := Vector3(-sin(a), 0.0, cos(a))
	var radial := Vector3(cos(a), 0.0, sin(a))
	_tank(g, centre + tang * 5.0, 4.2, 7.5, Color(0.80, 0.78, 0.72))
	_tank(g, centre - tang * 4.5 + radial * 1.0, 3.6, 6.0, Color(0.55, 0.60, 0.62))
	_tank(g, centre + radial * 6.0 - tang * 1.0, 2.2, 4.0, Color(0.70, 0.45, 0.30))
	if burning:
		var fire := Node3D.new()
		fire.position = centre - tang * 4.5 + radial * 1.0 + Vector3(0.0, 6.6, 0.0)
		g.add_child(fire)
		WORKS.flame(fire, Vector3.ZERO, 5.5, 14.0)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.5, 0.18)
		light.light_energy = 6.0
		light.omni_range = 26.0
		light.position = Vector3(0.0, 2.0, 0.0)
		fire.add_child(light)


static func _pipeline(parent: Node3D, centre: Vector3, angle_deg: float) -> void:
	var yaw := -deg_to_rad(angle_deg)   # long axis tangential
	var body := StaticBody3D.new()
	body.name = "Pipeline"
	body.position = centre
	body.rotation.y = yaw
	var steel := Junkyard._pbr("rust_iron", Vector3(0.5, 0.5, 0.5), true, Color(0.78, 0.55, 0.36), 0.9)
	for k in 2:
		var pipe := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.55
		pm.bottom_radius = 0.55
		pm.height = 16.0
		pm.radial_segments = 12
		pipe.mesh = pm
		pipe.material_override = steel
		pipe.rotation.x = PI * 0.5
		pipe.position = Vector3(-0.65 + 1.3 * k, 1.0, 0.0)
		body.add_child(pipe)
	for k in 4:
		var sup := MeshInstance3D.new()
		var sb := BoxMesh.new()
		sb.size = Vector3(2.8, 0.5, 0.4)
		sup.mesh = sb
		sup.material_override = Junkyard._mat(Color(0.25, 0.22, 0.2), 0.8, 0.5)
		sup.position = Vector3(0.0, 0.3, -6.0 + 4.0 * k)
		body.add_child(sup)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.8, 1.7, 16.0)
	cs.shape = sh
	cs.position = Vector3(0.0, 0.85, 0.0)
	body.add_child(cs)
	parent.add_child(body)


static func _derrick(parent: Node3D, pos: Vector3) -> void:
	# Lattice oil derrick: the tallest landmark (22 m), red lamp on top. Collider = its base only.
	var body := StaticBody3D.new()
	body.name = "Derrick"
	body.position = pos
	parent.add_child(body)
	var kit := WORKS.new()
	var h := 22.0
	var base := 2.4
	var top := 0.65
	# Paired truss braces, grated inspection decks, safety rails, winch and drill pipe.
	kit.stack(Vector3.UP*0.35, 0.51, h-0.8, WORKS.STEEL)
	kit.stack(Vector3.UP*0.4, 1.08, 1.52, WORKS.EMERALD)
	for s in [-1, 1]:
		kit.stack(Vector3(s*0.77, 1.7, 0), 0.12, h-1.9, WORKS.STEEL)
	for side in 4:
		kit.frame.basis = Basis(Vector3.UP, PI*0.5*side)
		kit.beam(Vector3(base, 0, base), Vector3(top, h, top), 0.38, WORKS.RUST)
		for k in 8:
			var y0 := h * float(k) / 8.0
			var y1 := h * float(k + 1) / 8.0
			var w0 := lerpf(base, top, y0 / h)
			var w1 := lerpf(base, top, y1 / h)
			kit.beam(Vector3(-w0, y0, w0), Vector3(w1, y1, w1), 0.14, WORKS.STEEL)
			kit.beam(Vector3(w0, y0, w0), Vector3(-w1, y1, w1), 0.14, WORKS.STEEL)
			kit.box(Vector3(0, y1, w1), Vector3(w1*2.0, 0.22, 0.16), WORKS.RUST)
			if k in [0, 4, 7]:
				var outer := w1+0.63
				kit.box(Vector3(0, y1, outer), Vector3(outer*2.0+0.36, 0.35, 0.98), WORKS.STEEL)
				kit.box(Vector3(0, y1+0.97, outer), Vector3(outer*2.0, 0.08, 0.08), WORKS.GOLD)
				kit.box(Vector3(0, y1+0.5, outer), Vector3(0.08, 0.92, 0.08), WORKS.GOLD)
				kit.box(Vector3(outer, y1+0.5, outer), Vector3(0.08, 0.92, 0.08), WORKS.GOLD)
				kit.box(Vector3(0, y1-0.18, outer), Vector3(1.25, 0.18, 1.01), WORKS.LIGHT, true)
		kit.box(Vector3(0, 1.6, 1.95), Vector3(3.1, 1.7, 0.38), WORKS.EMERALD)
		for j in 5:
			kit.box(Vector3(0, 1.15+j*0.22, 2.15), Vector3(2.52, 0.09, 0.11), WORKS.STEEL)
	kit.flush(body, true)
	var lamp := MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.5
	lm.height = 1.0
	lamp.mesh = lm
	lamp.material_override = _glow(Color(1.0, 0.15, 0.08), 8.0)
	lamp.position = Vector3(0.0, h + 0.5, 0.0)
	body.add_child(lamp)
	var pad := MeshInstance3D.new()
	var pbm := BoxMesh.new()
	pbm.size = Vector3(base * 2.0 + 1.2, 0.5, base * 2.0 + 1.2)
	pad.mesh = pbm
	pad.material_override = Junkyard._pbr("concrete", Vector3(0.5, 0.5, 0.5), true, Color(0.6, 0.55, 0.5), 1.0)
	pad.position = Vector3(0.0, 0.25, 0.0)
	body.add_child(pad)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(base * 2.0 + 1.2, 4.0, base * 2.0 + 1.2)
	cs.shape = sh
	cs.position = Vector3(0.0, 2.0, 0.0)
	body.add_child(cs)


static func _scatter(parent: Node3D) -> void:
	# A few props tucked against cover, never in a lane.
	var g := Node3D.new()
	g.name = "Props"
	parent.add_child(g)
	Junkyard._wreck(g, at(60.0, 41.0), 30.0)
	Junkyard._wreck(g, at(250.0, 70.0), -60.0)
	Junkyard._wreck(g, at(200.0, 80.0), 100.0)
	for e in [-1.0, 1.0]:
		# Barrels by the Spine ramps' sides (not in front of them).
		Junkyard._drum(g, Vector3(e * 26.0, 0.0, 6.0), e > 0.0)
		Junkyard._drum(g, Vector3(e * 26.8, 0.0, 6.6))
		Junkyard._drum(g, Vector3(e * 25.4, 0.0, -6.2))
		Junkyard._barrier(g, Vector3(e * 31.0, 0.0, -6.5), 0.0)
		Junkyard._barrier(g, Vector3(e * 31.0, 0.0, 6.5), 0.0)
	for t in TANK_FARMS:
		var c := at(t[0], t[1])
		Junkyard._drum(g, c * 0.86 + Vector3(2.0, 0.0, 0.0))
		Junkyard._drum(g, c * 0.86 + Vector3(2.7, 0.0, 0.6), true)

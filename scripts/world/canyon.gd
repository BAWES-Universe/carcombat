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
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_ground(parent)
	_roads(parent)
	_spine(parent)
	for m in MESAS:
		_rock(parent, at(m[0], m[1]), m[2], m[3], m[4] == "hoodoo", rng, true)
	for t in TANK_FARMS:
		_tank_farm(parent, at(t[0], t[1]), float(t[0]), t[2])
	for p in PIPELINES:
		_pipeline(parent, at(p[0], p[1]), float(p[0]))
	for d in DERRICKS:
		_derrick(parent, d)
	for k in KICKERS:
		Junkyard._ramp(parent, k[0], k[1], 16.0, 12.0, 2.8)
	_scatter(parent)
	_canyon_walls(parent, rng)


# --- materials --------------------------------------------------------------------------------

static var _rock_cache := {}
static func rock_mat(tint: Color) -> StandardMaterial3D:
	var key := tint.to_html()
	if _rock_cache.has(key):
		return _rock_cache[key]
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_CELLULAR
	noise.frequency = 0.035
	noise.seed = 7
	noise.fractal_octaves = 3
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	ramp.colors = PackedColorArray([tint.darkened(0.45), tint, tint.lightened(0.25)])
	var alb := NoiseTexture2D.new()
	alb.width = 256
	alb.height = 256
	alb.seamless = true
	alb.noise = noise
	alb.color_ramp = ramp
	var nrm := NoiseTexture2D.new()
	nrm.width = 256
	nrm.height = 256
	nrm.seamless = true
	nrm.as_normal_map = true
	nrm.bump_strength = 6.0
	nrm.noise = noise
	var m := StandardMaterial3D.new()
	m.albedo_texture = alb
	m.normal_enabled = true
	m.normal_texture = nrm
	m.normal_scale = 0.8
	m.roughness = 0.95
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.12, 0.12, 0.12)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_rock_cache[key] = m
	return m


static func _ground_mat() -> StandardMaterial3D:
	return Junkyard._pbr("sand", Vector3(240.0, 240.0, 1.0), false, Color(0.92, 0.52, 0.36), 1.0)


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
	var body := _box_body(parent, "Ground", Vector3(0.0, -0.3, 0.0), Vector3(1200.0, 0.6, 1200.0), _ground_mat())
	body.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _roads(parent: Node3D) -> void:
	# Visual only: a packed-dirt ring road (r 64-72) and the east-west service road under the
	# Spine. Reads as "lanes" from the driver's seat; no collision, so no lips to catch on.
	var mat := Junkyard._pbr("concrete", Vector3(0.25, 0.25, 0.25), true, Color(0.42, 0.30, 0.24), 1.0)
	var g := Node3D.new()
	g.name = "Roads"
	parent.add_child(g)
	var segs := 40
	var r := 68.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(8.0, 0.04, 2.0 * r * sin(PI / segs) + 0.3)
	mm.mesh = bm
	mm.instance_count = segs
	for i in segs:
		var a := TAU * (float(i) + 0.5) / float(segs)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -a), Vector3(cos(a) * r, 0.02, sin(a) * r)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mmi)
	for k in 2:
		var road := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(180.0, 0.04, 7.0) if k == 0 else Vector3(7.0, 0.04, 180.0)
		road.mesh = rb
		road.material_override = mat
		road.position = Vector3(0.0, 0.015 + 0.002 * k, 0.0)
		road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(road)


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
	for sgn in [-1.0, 1.0]:
		var lbl := Label3D.new()
		lbl.text = "THE SPINE"
		lbl.font_size = 120
		lbl.pixel_size = 0.008
		lbl.modulate = Color(1.0, 0.55, 0.15)
		lbl.outline_size = 0
		lbl.position = Vector3(sgn * 0.32, SPINE_H + 6.4, 0.0)
		lbl.rotation.y = sgn * PI * 0.5
		g.add_child(lbl)


## Layered rock: a cylinder collider and stacked, faceted bands (sedimentary strata look).
static func _rock(parent: Node3D, pos: Vector3, radius: float, height: float, hoodoo: bool,
		rng: RandomNumberGenerator, collide: bool) -> void:
	var body := StaticBody3D.new()
	body.name = "Hoodoo" if hoodoo else "Mesa"
	body.position = pos
	parent.add_child(body)
	var bands := 6 if not hoodoo else 5
	var tints := [Color(0.52, 0.20, 0.12), Color(0.72, 0.38, 0.20), Color(0.40, 0.16, 0.12), Color(0.86, 0.66, 0.46),
		Color(0.60, 0.26, 0.16)]
	var y := 0.0
	for b in bands:
		var h := height / float(bands) * rng.randf_range(0.8, 1.2)
		if b == bands - 1:
			h = maxf(height - y, 1.0)
		var t := float(b) / float(bands)
		var r0 := radius * (1.06 - 0.12 * t) * rng.randf_range(0.95, 1.05)
		if hoodoo:   # thin waist, a wider cap on top
			r0 = radius * ((0.8 - 0.25 * sin(t * PI)) if b < bands - 1 else 1.25)
		var cm := CylinderMesh.new()
		cm.bottom_radius = r0
		cm.top_radius = r0 * rng.randf_range(0.88, 0.97)
		cm.height = h
		cm.radial_segments = 13 if not hoodoo else 9
		cm.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = rock_mat(tints[(b + absi(int(pos.x))) % tints.size()])
		mi.position = Vector3(rng.randf_range(-0.04, 0.04) * radius, y + h * 0.5, rng.randf_range(-0.04, 0.04) * radius)
		mi.rotation.y = rng.randf_range(0.0, TAU)
		# Irregular footprint: stretch each band a little so the stack doesn't read as a pancake pile.
		mi.scale = Vector3(rng.randf_range(0.9, 1.1), 1.0, rng.randf_range(0.9, 1.1))
		body.add_child(mi)
		y += h
	# Boulders at the foot (inside the collider footprint, so they never snag a car).
	for k in (5 if not hoodoo else 2):
		var a := rng.randf_range(0.0, TAU)
		var br := rng.randf_range(1.2, 2.4) * (1.0 if not hoodoo else 0.6)
		var sm := SphereMesh.new()
		sm.radius = br
		sm.height = br * 1.6
		sm.radial_segments = 7
		sm.rings = 4
		var bmi := MeshInstance3D.new()
		bmi.mesh = sm
		bmi.material_override = rock_mat(tints[k % tints.size()])
		bmi.position = Vector3(cos(a), 0.0, sin(a)) * (radius * 0.95) + Vector3(0.0, br * 0.4, 0.0)
		body.add_child(bmi)
	if collide:
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = radius * 1.08 if not hoodoo else radius * 0.85
		sh.height = height
		cs.shape = sh
		cs.position = Vector3(0.0, height * 0.5, 0.0)
		body.add_child(cs)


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
		var flame := MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 2.6
		fm.height = 3.6
		flame.mesh = fm
		flame.material_override = _glow(Color(1.0, 0.42, 0.08), 7.0)
		flame.scale = Vector3(1.0, 1.4, 1.0)
		fire.add_child(flame)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.5, 0.18)
		light.light_energy = 6.0
		light.omni_range = 26.0
		light.position = Vector3(0.0, 2.0, 0.0)
		fire.add_child(light)
		var smoke := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 4.0
		sm.height = 10.0
		smoke.mesh = sm
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.08, 0.07, 0.07, 0.55)
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smoke.material_override = smat
		smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		smoke.position = Vector3(1.5, 8.0, 0.0)
		fire.add_child(smoke)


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
	var steel := Junkyard._mat(Color(0.30, 0.16, 0.10), 0.7, 0.6)
	var h := 22.0
	var base := 2.4
	var top := 0.5
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var a := Vector3(cx * base, 0.0, cz * base)
			var b := Vector3(cx * top, h, cz * top)
			body.add_child(_strut(a, b, 0.22, steel))
	for k in 6:   # cross braces
		var y0 := h * float(k) / 6.0
		var y1 := h * float(k + 1) / 6.0
		var w0 := lerpf(base, top, y0 / h)
		var w1 := lerpf(base, top, y1 / h)
		for side in 4:
			var r := deg_to_rad(90.0 * side)
			var bs := Basis(Vector3.UP, r)
			body.add_child(_strut(bs * Vector3(-w0, y0, w0), bs * Vector3(w1, y1, w1), 0.1, steel))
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


static func _strut(a: Vector3, b: Vector3, thick: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var len := a.distance_to(b)
	bm.size = Vector3(thick, len, thick)
	mi.mesh = bm
	mi.material_override = mat
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := side.cross(up).normalized()
	mi.transform = Transform3D(Basis(side, up, fwd), (a + b) * 0.5)
	return mi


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


static func _canyon_walls(parent: Node3D, rng: RandomNumberGenerator) -> void:
	# Visual only, outside the containment wall: towering layered cliffs that close the canyon,
	# then low far ridges on the horizon.
	var g := Node3D.new()
	g.name = "CanyonWalls"
	parent.add_child(g)
	var n := 30
	for i in n:
		var a := TAU * float(i) / float(n) + rng.randf_range(-0.05, 0.05)
		var r := rng.randf_range(116.0, 134.0)
		var rad := rng.randf_range(15.0, 24.0)
		var h := rng.randf_range(22.0, 44.0)
		# The east-west axis opens up a little (the canyon runs that way).
		if absf(cos(a)) > 0.93:
			h *= 0.55
		_rock(g, Vector3(cos(a) * r, 0.0, sin(a) * r), rad, h, false, rng, false)
	var mat := rock_mat(Color(0.52, 0.26, 0.17))
	for i in 24:
		var a := TAU * float(i) / 24.0 + rng.randf_range(-0.1, 0.1)
		var r := rng.randf_range(230.0, 420.0)
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var rad := rng.randf_range(50.0, 110.0)
		sm.radius = rad
		sm.height = rad * 2.0
		sm.radial_segments = 10
		sm.rings = 6
		mi.mesh = sm
		mi.material_override = mat
		var ys := rng.randf_range(0.18, 0.4)
		mi.scale = Vector3(1.0, ys, rng.randf_range(0.6, 1.1))
		mi.position = Vector3(cos(a) * r, -rad * ys * 0.3, sin(a) * r)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(mi)

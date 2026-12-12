extends "res://scripts/world/corniche_district.gd"
## Old Kuwait City at blue hour. Architecture includes carved courtyard doors,
## wind catchers, gypsum corbels, projecting mangrove poles and woven awnings.
## Inherited helpers provide the date palms and batched materials used by Corniche.
const SIGNS := preload("res://scripts/world/kuwait_signs.gd")
const DAWN := Color("ffdaa0")
const WOOD := Color("512c22")
const WALNUT := Color("291820")
const GILT := Color("d49242")
const JADE := Color("2bafae")
const ROSE := Color("c73531")
const CORAL := Color("df9e6a")
const LIME := Color("ede0b9")
const TEAL := Color("176065")
const OCHRE := Color("a76344")
const LIGHTS := [DAWN, DAWN, JADE, DAWN, DAWN, ROSE]
var tiles: ShaderMaterial
var footpath: StaticBody3D
var lean := PostFX.quality() == "performance"


func build(parent: Node3D, seed_value: int) -> void:
	rng.seed = seed_value
	_mesh.windows = _mesh.box
	var glass := ShaderMaterial.new()
	glass.shader = preload("res://scripts/shaders/corniche_glass.gdshader")
	_mats.windows = glass
	_mesh.leaves = _leaves()
	var frond := ShaderMaterial.new()
	frond.shader = FABRIC
	_mats.leaves = frond
	var rug := PlaneMesh.new()
	rug.orientation = PlaneMesh.FACE_Z
	rug.size = Vector2.ONE
	rug.subdivide_width = 4
	rug.subdivide_depth = 3
	_mesh.rug = rug
	var textile := ShaderMaterial.new()
	textile.shader = preload("res://scripts/shaders/souq_weave.gdshader")
	_mats.rug = textile
	var wall := ShaderMaterial.new()
	wall.shader = preload("res://scripts/shaders/souq_stone.gdshader")
	wall.set_shader_parameter("chips", COARSE)
	wall.set_shader_parameter("grain", GRAIN)
	_mats.box = wall
	_mats.pipe = wall
	tiles = wall.duplicate()
	tiles.set_shader_parameter("floor_tile", true)
	var base := ArenaKit.box_body(parent, "Ground", Vector3(0, -0.35, 0), Vector3(560, 0.7, 560), tiles)
	base.get_child(0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	footpath = StaticBody3D.new()
	footpath.name = "SouqWalls"
	parent.add_child(footpath)
	for s in [-1, 1]:
		_terrace(parent, s)
		finish(parent)
		_galleries(parent, s)
	_bridges(parent)
	_bazaar_lights(parent)
	finish(parent)
	_skyline(parent)


func _solid(p: Vector3, size: Vector3, col: Color) -> void:
	_collision(p, size)
	box(p, size, col)


func _collision(p: Vector3, size: Vector3) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.position = p
	footpath.add_child(c)


## Solid access, wide at speed. The driveable triangle and render surface
## share exactly the same three points in section, so the join has no lip.
func _slope(parent: Node3D, p: Vector3, yaw: float, width: float, run: float, rise: float) -> void:
	var body := StaticBody3D.new()
	body.name = "SaduRamp"
	body.position = p
	body.rotation.y = yaw
	var m := MeshInstance3D.new()
	m.mesh = ArenaMesh.wedge(width, run, rise)
	m.material_override = tiles
	body.add_child(m)
	var cs := CollisionShape3D.new()
	cs.shape = m.mesh.create_convex_shape(true, false)
	cs.shape.margin = 0.01
	body.add_child(cs)
	parent.add_child(body)
	var facing := Basis(Vector3.UP, yaw)
	for side in [-1, 1]:
		var a := p + facing * Vector3(width * 0.485 * side, 0.05, run * 0.5)
		var b := p + facing * Vector3(width * 0.485 * side, rise + 0.05, -run * 0.5)
		strut(a, b, 0.11, DAWN, true)


func _terrace(parent: Node3D, s: int) -> void:
	# The four blocks carry the slab. Crossings are at z = -22, 0, +22.
	ArenaKit.box_body(parent, "MarketRoof", Vector3(29 * s, 7.55, 0), Vector3(26, 0.9, 72), tiles)
	for end in [-1, 1]:
		_slope(parent, Vector3(s * 29, 0, 51.5 * end), 0.0 if end == 1 else PI, 15, 31, 8)
		_solid(Vector3(s * 29, 3.55, 31.5 * end), Vector3(26, 7.1, 9), LIME)
		for dx in [-1, 1]:
			_solid(Vector3(s * 29 + dx * 9.5, 3.55, 12 * end), Vector3(7, 7.1, 10), CORAL if dx == s else SAND)
		for z in [12, 31.5]:
			for outer in [true, false]:
				var side := s if outer else -s
				var x := 42 * s if outer else 16 * s
				var motif: int = (
					(1 if end > 0 else 0) + (2 if outer else 0) + (3 if s > 0 else 0) + (1 if z == 12 else 0)
				)
				_store(Vector3(x, 0, z * end), Basis(Vector3.UP, PI * 0.5 * side), motif)
		# Lanterns and posts announce the roof climb, without narrowing the run.
		for dx in [-1, 1]:
			var corner := Vector3(s * 29 + dx * 11.4, 0, end * 35.5)
			box(corner + Vector3.UP * 4.3, Vector3(1, 8.6, 1.2), CORAL)
			_lantern(corner + Vector3.UP * 9, 0.60)
		# Barjeel towers on the outer parapet stand off the racing line.
		if s == end:
			var p := Vector3(s * 39.2, 8, 32.4 * end)
			_barjeel(p, 8.6)
		for i in 3:
			var t := Vector3(s * 29 + 8 * (i - 1), 6.75, end * 21.8)
			strut(t - Vector3.FORWARD * 5, t + Vector3.FORWARD * 5, 0.29, WOOD)
			_lantern(t - Vector3.UP * 0.65, 0.44)
	for xd in [16, 42]:
		var face := s if xd == 42 else -s
		var rot := Basis(Vector3.UP, face * PI * 0.5)
		for z in [-22, 0, 22]:
			_arch(Vector3(xd * s, 0, z), rot, 6.9 if z == 0 else 4.95, 7.8)
	for j in 10:
		var p := Vector3(s * 29, 6.8, -22.5 + j * 5)
		strut(p - Vector3.RIGHT * 5.8, p + Vector3.RIGHT * 5.8, 0.22, WOOD)
		_lantern(p - Vector3.UP * 0.5, 0.36)
	_pool(parent, Vector3(s * 29, 4.8, 0), GILT, 6.7, 16)
	_pool(parent, Vector3(s * 29, 4.7, -21), JADE, 4.0, 12)
	_pool(parent, Vector3(s * 29, 4.7, 21), ROSE, 4.0, 12)


## Deep inside the arcades the silhouettes of closed shutters alternate
## with suspended Sadu textiles. Keep the circulation space unobstructed.
func _galleries(parent: Node3D, s: int) -> void:
	for end in [-1, 1]:
		var forward := Basis(Vector3.UP, 0.0 if end > 0 else PI)
		var back := Basis(Vector3.UP, PI if end > 0 else 0.0)
		for dx in [-1, 1]:
			var x: float = s * 29 + 9.5 * dx
			_shutter(Vector3(x, 0, end * 7), back, dx == s)
			_shutter(Vector3(x, 0, end * 17), forward, dx == end)
			_shutter(Vector3(x, 0, end * 27), back, dx != s)
			_shutter(Vector3(s * 29 + 6 * dx, 0, end * 12), Basis(Vector3.UP, -dx * PI * 0.5), dx != end)
			_rug(Vector3(s * 29 + 10 * dx, 4.55, end * 36.2), forward, 3.03, 4.92, ROSE if s == dx else TEAL)
			_lantern(Vector3(s * 29 + 10 * dx, 1.52, end * 36.37), 0.52)
		_door(Vector3(s * 29, 0, end * 26.87), back, MARINE)
		for dx in [-1, 1]:
			_lantern(Vector3(s * 29 + 3.8 * dx, 3.74, end * 26.58), 0.48)
	finish(parent, false)


func _shutter(p: Vector3, rot: Basis, carpets: bool) -> void:
	var base := p + 0.1 * rot.z
	box(base + Vector3.UP * 2.63, Vector3(5.7, 5.26, 0.23), WOOD, rot)
	box(base + Vector3.UP * 4.55 + rot.z * 0.13, Vector3(5.3, 1.09, 0.12), GILT if carpets else MARINE, rot, true)
	for i in range(0, 7, 2 if lean else 1):
		var u := base + rot.x * (i - 3) * 0.72 + rot.z * 0.21
		box(u + Vector3.UP * 4.55, Vector3(0.14, 1.31, 0.13), WALNUT, rot * Basis(Vector3.BACK, 0.53))
		if not lean:
			box(u + Vector3.UP * 4.55, Vector3(0.14, 1.31, 0.13), WALNUT, rot * Basis(Vector3.BACK, -0.53))
	if carpets:
		for i in 3:
			_rug(base + rot * Vector3((i - 1) * 1.77, 2.05, 0.31), rot, 1.57, 3.54, ROSE if i == 1 else TEAL)
	else:
		for j in 5:
			box(base + rot * Vector3((j - 2) * 1.06, 1.89, 0.14), Vector3(0.97, 3.78, 0.14), TEAL, rot)
		for y in [0.54, 2.91]:
			box(base + rot * Vector3(0, y, 0.28), Vector3(5.3, 0.22, 0.23), WALNUT, rot)


func _bridges(parent: Node3D) -> void:
	ArenaKit.box_body(parent, "PearlBridge", Vector3(0, 7.5, 0), Vector3(32, 1, 14), tiles)
	ArenaKit.box_body(parent, "HighTable", Vector3(0, 11.5, -27), Vector3(24, 1, 14), tiles)
	for s in [-1, 1]:
		# East and west roofs reach a lookout above the north alley.
		_slope(parent, Vector3(s * 17.5, 8, -27), s * PI * 0.5, 14, 11, 4)
		# Under each end of the high table, a half-depth arch gives cars
		# clearance directly between the ramp and the lower cross alley.
		box(Vector3(s * 14, 9.15, -27), Vector3(4, 2.30, 14), CORAL)
		_solid(Vector3(s * 14, 7.5, -27), Vector3(4, 1, 14), WOOD)
		for z in [-34, -20]:
			var top := Vector3(s * 12, 11, z)
			strut(top, Vector3(16 * s, 5.3, z), 0.54, WOOD)
			strut(top, Vector3(0, 11, z), 0.16, GILT, true)
		var rot := Basis(Vector3.UP, 0 if s > 0 else PI)
		_arch(Vector3(0, 0, 6.96 * s), rot, 16, 7.8)
		# Carved beam, row of merchant flags and an illuminated brass sign.
		var line := Vector3(0, 7.48, 7.19 * s)
		box(line, Vector3(31.8, 1.1, 0.46), TEAL)
		for i in [-14, -12, 12, 14]:
			_rug(line + Vector3(i, -1.0, 0.32 * s), rot, 1.42, 3.7, ROSE if i % 4 == 0 else GILT)
		for x in [-1, 1]:
			_lantern(line + Vector3(9 * x, -1.63, 0.09 * s), 0.74)
			_lantern(line + Vector3(7.4 * x, -1.0, 0.09 * s), 0.59)
		# No overhead collision on the roof. This illuminated panel sits
		# below the edge so players can still jump off the bridge.
		box(line + Vector3(0, -0.28, 0.26 * s), Vector3(12.7, 1.56, 0.27), WALNUT)
		var fascia := line + Vector3(0, -0.31, 0.46 * s)
		SIGNS.paint(self, SIGNS.SOUQ, fascia + rot.x * 4.1, rot.get_euler().y, Vector2(3.58, 1.24), DAWN)
		lettering(parent, "SOUQ  //  965", fascia - rot.x * 2.14, rot.get_euler().y, 1.03, DAWN)
		# A high screen of perforated timber wraps the north-facing balcony.
		for j in 12:
			var p := Vector3(-11 + j * 2, 10.05, -27 + s * 7.04)
			box(p, Vector3(1.87, 2.08, 0.2), WOOD)
			for k in 3:
				box(
					p + Vector3(0, (k - 1) * 0.62, 0.13 * s),
					Vector3(1.52, 0.37, 0.11),
					DAWN if j % 3 else JADE,
					Basis.IDENTITY,
					true
				)
	_pool(parent, Vector3(0, 5.8, -27), TEAL, 9.0, 20)


func _pool(parent: Node3D, p: Vector3, color: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.distance_fade_enabled = true
	light.distance_fade_begin = 18 if lean else 32
	light.distance_fade_length = 14
	light.position = p
	parent.add_child(light)


func _lantern(p: Vector3, r: float) -> void:
	# Brass cap and a glowing octagonal lantern in silhouette.
	var glass := Basis(Vector3.UP, PI * 0.25).scaled_local(Vector3(1.1, 1.9, 1.1) * r)
	instance(&"light", p, glass, DAWN)
	for s in [-1, 1]:
		box(p + Vector3.UP * s * r, Vector3(1.34, 0.25, 1.34) * r, WOOD, Basis(Vector3.UP, PI * 0.25))
	if not lean and r > 0.42:
		for k in 4:
			var post := p + Vector3.RIGHT.rotated(Vector3.UP, PI * k / 2.0) * 0.76 * r
			box(post, Vector3(0.15, 1.8, 0.15) * r, WOOD)
		box(p + Vector3.UP * r * 1.25, Vector3.ONE * 0.51 * r, GILT)


func _arch(p: Vector3, rot: Basis, w: float, h: float) -> void:
	for s in [-1, 1]:
		var last := p + rot * Vector3(s * w, 0, 0)
		for i in 9:
			var a := float(i) / 8.0 * PI * 0.5
			var corner := p + rot * Vector3(cos(a) * w * s, 3.7 + 3.14 * sin(a), 0)
			strut(last, corner, 0.48, LIME)
			strut(last + rot.z * 0.28, corner + rot.z * 0.28, 0.12, DAWN, true)
			if i > 0:
				strut(corner, p + rot * Vector3(cos(a) * w * s, h - 0.1, 0), 0.27, WOOD)
			last = corner
	box(p + Vector3.UP * (h - 0.2), Vector3(w * 2, 0.43, 0.51), WOOD, rot)


func _rug(p: Vector3, rot: Basis, w: float, h: float, tint: Color) -> void:
	instance(&"rug", p, rot.scaled_local(Vector3(w, h, 1)), tint)


func _store(p: Vector3, rot: Basis, index: int) -> void:
	var paint: Color = [TEAL, OCHRE, ROSE, WOOD, MARINE, PLUM, RUST, GILT][index]
	var base := p + rot.z * 0.1
	# Face the camera and the car with a continuous storefront, instead
	# of letting the camera drift through individual shelves and canvas.
	_collision(p + rot.z * 0.44 + Vector3.UP * 3.37, Vector3(0.88, 6.74, 8.74))
	if index % 3 != 1:
		_collision(p + rot.z * 1.42 + Vector3.UP * 3.91, Vector3(1.33, 0.82, 7.68))
	if index % 3 == 0:
		_collision(p + rot.z * 1.17 + Vector3.UP * 0.73, Vector3(0.68, 1.46, 7.48))
	# Plaster piers with inset jambs, palm timber header and projecting poles.
	box(base + Vector3.UP * 3.57, Vector3(8.8, 6.75, 0.19), LIME if index % 2 else CORAL, rot)
	for i in [-1, 1]:
		box(base + rot.x * 4.08 * i + Vector3.UP * 3.3, Vector3(0.64, 6.6, 0.69), LIME, rot)
		box(base + rot.x * 4.08 * i + Vector3.UP * 0.46, Vector3(0.84, 0.92, 0.81), OCHRE, rot)
		_lantern(base + rot * Vector3(i * 3.95, 3.45, 0.78), 0.42)
	for j in 9:
		var pos := base + rot * Vector3((j - 4) * 0.96, 6.47, 0.46)
		pipe(pos - rot.z * 0.65, pos + rot.z * 0.41, 0.12, WOOD)
		box(pos - Vector3.UP * 0.64, Vector3(0.49, 0.64, 0.16), WOOD, rot)
		box(
			pos - Vector3.UP * 0.64 + rot.z * 0.085,
			Vector3(0.26, 0.41, 0.12),
			DAWN if (j + index) % 3 else WALNUT,
			rot,
			true
		)
	box(base + Vector3.UP * 4.65, Vector3(8.14, 1, 0.42), paint, rot)
	for y in [4.24, 5.13]:
		box(base + Vector3.UP * y + rot.z * 0.24, Vector3(8.1, 0.07, 0.07), GILT, rot, true)
	box(base + Vector3.UP * 2.2, Vector3(7.5, 4.2, 0.21), WALNUT, rot)
	if index % 3 == 1:
		# Oversized studded doors, central wicket for everyday use.
		_door(base + rot.z * 0.29, rot, paint)
		return
	for j in 9:
		var top := base + rot * Vector3((j - 4) * 0.85, 4.04, 1.09)
		var stripe := paint if j % 2 else LIME
		box(top, Vector3(0.85, 0.2, 2.0), stripe, rot * Basis(Vector3.RIGHT, 0.21))
		box(top + rot * Vector3(0, -0.48, 0.96), Vector3(0.85, 0.38, 0.13), stripe, rot)
	# Backlit souq wares, hanging rugs or baskets of dates and spices.
	box(base + Vector3.UP * 1.86 + rot.z * 0.14, Vector3(7.14, 2.84, 0.18), DAWN, rot, true)
	if index % 3 == 2:
		for j in 5:
			var pole := base + rot * Vector3((j - 2) * 1.4, 1.77, 0.44)
			_rug(pole, rot, 1.27, 3.01, ROSE if j % 2 else TEAL)
	else:
		for y in [1.4, 2.25, 3.1]:
			var shelf := base + rot * Vector3(0, y, 0.46)
			box(shelf, Vector3(7.32, 0.15, 0.53), WALNUT, rot)
			for k in range(0, 8, 2 if lean else 1):
				var pot := shelf + rot.x * (k - 3.5) * 0.88
				var color: Color = [GILT, WOOD, TEAL, OCHRE][(k + index) % 4]
				box(pot + Vector3.UP * 0.31, Vector3(0.53, 0.61, 0.46), color, rot)
				if not lean:
					box(pot + Vector3.UP * 0.66, Vector3(0.33, 0.11, 0.34), WOOD, rot)
		box(base + rot * Vector3(0, 0.55, 0.75), Vector3(7.47, 1.1, 1.33), paint, rot)
		for k in 7:
			var spice := base + rot * Vector3((k - 3) * 1.01, 1.12, 0.96)
			var color: Color = [CITRUS, OCHRE, ROSE, LIME, WOOD][(k + index) % 5]
			box(spice, Vector3(0.97, 0.31, 0.79), WOOD, rot)
			box(spice + Vector3.UP * 0.2, Vector3(0.78, 0.36, 0.59), color, rot * Basis(Vector3.UP, k * 2.6))


func _door(base: Vector3, rot: Basis, paint: Color) -> void:
	for panel in [-1, 1]:
		var leaf: Vector3 = base + rot.x * 1.63 * panel + Vector3.UP * 1.95
		box(leaf, Vector3(3.16, 3.91, 0.26), paint, rot)
		for i in 3:
			var lintel := leaf + Vector3.UP * (i - 1) * 1.4 + rot.z * 0.2
			box(lintel, Vector3(3.04, 0.22, 0.22), WOOD, rot)
			if not lean:
				for j in 5:
					box(lintel + rot.z * 0.13 + rot.x * (j - 2) * 0.64, Vector3.ONE * 0.12, GILT)
		box(leaf + rot * Vector3(0, -0.68, 0.28), Vector3(1.36, 2.55, 0.18), WALNUT, rot)
		box(leaf + rot * Vector3(0, -0.68, 0.38), Vector3(1.18, 2.41, 0.12), paint, rot)
		box(leaf + rot * Vector3(-0.28, -0.35, 0.49), Vector3.ONE * 0.21, GILT)


func _barjeel(p: Vector3, h: float) -> void:
	_solid(p + Vector3.UP * h * 0.5, Vector3(4.5, h, 4.5), SAND)
	_wind_tower(p + Vector3.UP * (h - 1.8), Basis.IDENTITY)
	for y in [0.3, h - 3.9, h - 3.56, h + 0.42]:
		box(p + Vector3.UP * y, Vector3(4.83, 0.19, 4.83), WOOD)
	for j in 4:
		var r := Basis(Vector3.UP, PI * 0.5 * j)
		var base := p + r.z * 2.29 + Vector3.UP * (h - 1.52)
		box(base, Vector3(3.71, 3.23, 0.18), WALNUT, r)
		for side in [-1, 1]:
			strut(
				base + r * Vector3(-1.66, 1.49 * side, 0.19), base + r * Vector3(1.66, -1.49 * side, 0.19), 0.25, CORAL
			)
			for k in 4:
				var pole := base + r * Vector3(side * 1.95, 1.3 - k * 0.84, 0)
				strut(pole, pole + r.z * 0.74, 0.14, WOOD)
		for y in [-1.53, 1.53]:
			box(base + r.z * 0.13 + Vector3.UP * y, Vector3(3.58, 0.14, 0.19), DAWN, r, true)
		_rug(base + Vector3.DOWN * 4.1, r, 2.32, 3.17, ROSE)
	_lantern(p + Vector3.UP * (h + 1.03), 0.71)


func _bazaar_lights(parent: Node3D) -> void:
	# Deep catenary curves of pearl bulbs over the central market walk.
	for i in 6:
		var z: float = [-36, -17, -10, 11, 18, 34][i]
		var prev := Vector3(-16, 7.9, z)
		for j in range(1, 29):
			var t := j / 28.0
			var next := Vector3(32 * t - 16, 7.9 - 1.98 * sin(PI * t), z)
			strut(prev, next, 0.081, WALNUT)
			if not lean:
				box(next - Vector3.UP * 0.11, Vector3(0.1, 0.26, 0.1), WOOD)
			var shade: Color = LIGHTS[(j + i) % LIGHTS.size()]
			box(next - Vector3.UP * 0.27, Vector3(0.15, 0.24, 0.15), shade, Basis.IDENTITY, true)
			prev = next
		if i % 2 == 1:
			_pool(parent, Vector3(0, 5.35, z), DAWN, 4.5, 14)
	for i in [-1, 1]:
		_pool(parent, Vector3(12 * i, 3.1, 13), DAWN, 5.1, 13)
		_pool(parent, Vector3(12 * i, 3.1, -13), DAWN, 5.1, 13)
		_pool(parent, Vector3(0, 9.2, 3 * i), DAWN, 2.2, 11)


## Two leaves swing into the wall recesses on a hit. Debris is visual only.
func gate(d: Destructible) -> void:
	d.intact = Node3D.new()
	d.intact.name = "Intact"
	d.add_child(d.intact)
	d.wreck = Node3D.new()
	d.wreck.name = "Open"
	var brass := ArenaKit.mat(GILT, 0.33, 0.4)
	ArenaKit.box_body(d.intact, "Doors", Vector3(0, 3.4, 0), Vector3(0.61, 6.8, 13.94), brass)
	# +X points onto the public square, -X faces the hidden store room.
	for s in [-1, 1]:
		for n in [-1, 1]:
			var center := Vector3(0, 3.37, 3.5 * s)
			var offset: Vector3 = Vector3.RIGHT * n * 0.38
			for j in 10:
				var plank := offset + Vector3(0, 3.36, s * (0.35 + 0.69 * j))
				box(plank, Vector3(0.23, 6.71, 0.66), OCHRE if j % 2 else WOOD)
			for h in [-2.7, 0, 2.7]:
				var bar: Vector3 = center + offset * 1.35 + Vector3.UP * h
				box(bar, Vector3(0.17, 0.36, 6.83), WALNUT)
				for k in 7:
					box(bar + Vector3(0.13 * n, 0, (k - 3) * 0.89), Vector3.ONE * 0.21, DAWN, Basis.IDENTITY, true)
			for k in [-1, 1]:
				var v := center + offset * 1.61
				strut(v + Vector3(0, k * 2.18, 0), v + Vector3(0, 0, k * 2.18), 0.23, DAWN, true)
				strut(v + Vector3(0, k * 2.18, 0), v - Vector3(0, 0, k * 2.18), 0.23, DAWN, true)
	finish(d.intact)
	var hinges: Array[Node3D] = []
	for s in [-1, 1]:
		var hinge := Node3D.new()
		hinge.position = Vector3(0, 0, 6.97 * s)
		hinges.append(hinge)
		d.wreck.add_child(hinge)
		for j in 9:
			var pos := Vector3(0, 3.35, -s * (0.37 + 0.74 * j))
			box(pos, Vector3(0.55, 6.68 - abs(sin(j)) * 0.67, 0.69), WOOD if j % 2 else OCHRE)
		for y in [0.59, 3.32, 6.13]:
			box(Vector3(0, y, -3.45 * s), Vector3(0.72, 0.23, 6.85), WALNUT)
		finish(hinge)
	d.on_break = func(_by):
		for hinge in hinges:
			hinge.rotation.y = 0
			var twist := hinge.create_tween()
			(
				twist
				. tween_property(hinge, "rotation:y", signf(hinge.position.z) * PI * 0.49, 0.46)
				. set_trans(Tween.TRANS_QUART)
				. set_ease(Tween.EASE_OUT)
			)


func _skyline(parent: Node3D) -> void:
	# The old city wall sits beyond the containment ring. Gatehouses and
	# timber shops are interrupted by palms, cisterns and roof courtyards.
	for i in 40:
		var angle := i * TAU / 40.0
		var inward := Basis(Vector3.UP, angle)
		var p := -inward.z * 111.0
		var high := rng.randf_range(5.8, 11.1)
		var palm_height := rng.randf_range(8.6, 15.6)
		var tint: Color = [SAND, LIME, OCHRE, CORAL][i % 4]
		box(p + Vector3.UP * high * 0.5, Vector3(17.45, high, 10), tint, inward)
		box(p + Vector3.UP * high, Vector3(17.58, 0.32, 10.48), LIME, inward)
		if i % 4 == 0:
			var q := p + Vector3.UP * (high + 1.65)
			box(q, Vector3(4.3, 5.1, 4.3), SAND, inward)
			_wind_tower(q + Vector3.UP * 0.6, inward)
		if i % 3 == 1:
			pipe(p + Vector3.UP * high, p + Vector3.UP * (high + 2.23), 2.19, DAWN)
		if i % 5 == 0:
			for k in 9:
				var foot := p + inward * Vector3((k - 4) * 1.84, high + 0.41, 4.36)
				box(foot, Vector3(1.1, 1.27, 1.1), tint, inward)
		for j in 4:
			var face := p + inward * Vector3((j - 1.5) * 4.16, 0, 5.14)
			box(face + Vector3.UP * 1.85, Vector3(3.54, 3.78, 0.4), WOOD, inward)
			box(face + Vector3.UP * 1.85 + inward.z * 0.19, Vector3(3.01, 3.47, 0.28), TEAL if j % 2 else OCHRE, inward)
			var lamp := face + Vector3.UP * 4.66
			box(lamp, Vector3(3.62, 0.63, 0.31), DAWN if i % 4 else JADE, inward, true)
			if high > 7.0:
				box(face + Vector3.UP * 6.52, Vector3(1.5, 1.7, 0.53), WOOD, inward)
				box(
					face + Vector3.UP * 6.56 + inward.z * 0.36,
					Vector3(1.13, 1.36, 0.21),
					DAWN if j % 3 else WALNUT,
					inward,
					j % 3 != 0
				)
		if i % 3 != 1 and (not lean or i % 2 == 0):
			_palm(p + inward.z * 9.2, palm_height)
		if i % 10 == 9:
			finish(parent, false)
	rng.seed = 965
	for i in 38:
		var p := ArenaKit.at(i * 360.0 / 38.0, rng.randf_range(157, 251))
		var h := rng.randf_range(18, 62)
		# Clusters of offices break up the line of residential blocks.
		p += Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 38.0) * sin(i * 2.1) * 6.0
		if i % 7 in [3, 4]:
			h *= 0.45
		var w := rng.randf_range(12, 23)
		var yaw := Basis(Vector3.UP, i * 0.53)
		var color: Color = [Color("263558"), Color("264857"), Color("425577"), Color("525164")][i % 4]
		# Varied slabs, stepped terraces and occasional rooftop beacons.
		instance(&"windows", p + Vector3.UP * h * 0.5, yaw.scaled_local(Vector3(w, h, w * 0.86)), color)
		var cap := p + Vector3.UP * h
		if i % 5 == 0:
			for s in [-1, 1]:
				var corner := p + yaw * Vector3(s * w * 0.47, 0, w * 0.439)
				strut(corner, corner + Vector3.UP * (h + 0.1), 0.48, JADE, true)
				var side := p + yaw * Vector3(s * w * 0.48, 0, 0)
				box(side + Vector3.UP * h * 0.48, Vector3(1.72, h * 0.96, w * 0.84), INK, yaw)
		if i % 5 == 1:
			for j in 4:
				box(p + Vector3.UP * (0.24 * h * (j + 1)), Vector3(w + 0.28, 0.82, w * 0.86 + 0.28), STEEL, yaw)
		for step in i % 4:
			w *= 0.72
			instance(&"windows", cap + Vector3.UP * 3.7, yaw.scaled_local(Vector3(w, 7.4, w * 0.83)), color)
			cap.y += 7.4
		box(cap, Vector3(w + 0.12, 0.34, w * 0.86 + 0.17), JADE if i % 3 else DAWN, yaw, true)
		if i % 3 == 2:
			pipe(cap, cap + Vector3.UP * 7, 0.22, INK)
			box(cap + Vector3.UP * 7, Vector3.ONE * 0.6, RED, yaw, true)
	# A distinctive communications tower west of the axis. Glass observation
	# deck under the stacked microwave rings and tapered red-and-white mast.
	_broadcast(Vector3(-46, 0, -175))
	_fins(Vector3(87, 0, -155))
	finish(parent, false)


func _broadcast(p: Vector3) -> void:
	pipe(p, p + Vector3.UP * 88, 3.19, SAND)
	for i in 12:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 12.0)
		var t := p + direction * 3.2
		strut(t, t + Vector3.UP * 60, 0.29, LIME if i % 2 else WOOD, i % 2 == 0)
	for j in 13:
		var t := p + Vector3.UP * (58 + j * 0.95)
		var w: float = [5, 7, 9, 11, 13, 14, 14, 14, 12, 10, 9, 8, 7][j]
		pipe(t, t + Vector3.UP * 0.96, w, TEAL if j > 4 and j < 9 else LIME)
		if j in [4, 6, 8]:
			_ring(t, w + 0.14, DAWN)
	for j in 6:
		var t := p + Vector3.UP * (73 + 2.9 * j)
		pipe(t, t + Vector3.UP * 0.61, 7.7 - 0.45 * j, LIME)
		_ring(t, 7.8 - 0.45 * j, JADE)
	for i in 11:
		var t := p + Vector3.UP * (87 + i * 3.53)
		pipe(t, t + Vector3.UP * 3.56, 1.34 - i * 0.093, RED if i % 2 else LIME)
		if i % 3 == 1:
			box(t, Vector3.ONE * 1.73, RED, Basis.IDENTITY, true)


func _ring(center: Vector3, r: float, tint: Color) -> void:
	for k in 20:
		var a := center + Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 20.0) * r
		var b := center + Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + 1) / 20.0) * r
		strut(a, b, 0.31, tint, true)


func _fins(p: Vector3) -> void:
	# Asymmetric stone blades wrap around the glazed south facade.
	for j in 13:
		var t := j / 12.0
		var dir := Vector3.RIGHT.rotated(Vector3.UP, -1.34 + PI * t)
		var h := 82 + t * 29.0
		var base := p + dir * 10.3
		instance(&"windows", base + Vector3.UP * h * 0.5, Basis.IDENTITY.scaled(Vector3(5.6, h, 7)), Color("28395e"))
		var root := base + dir * 4.2
		strut(root, root + Vector3.UP * h, 0.83, LIME)
		if j % 3 == 0:
			strut(root + dir * 0.6, root + Vector3.UP * h + dir * 0.6, 0.25, DAWN, true)

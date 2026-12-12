extends "res://scripts/world/coastal_kit.gd"

## The north shore evolves from a warm sandstone souq to a glass business district.
## The opposite side stays low to leave a clear horizon between the sailboats.
const SAND := Color("d7ad81")
const PLUM := Color("69243f")
const FABRIC := preload("res://scripts/shaders/coastal_fabric.gdshader")


func build(parent: Node3D, seed_value: int) -> void:
	rng.seed = seed_value
	_mesh.windows = _mesh.box
	_mats.windows = ShaderMaterial.new()
	_mats.windows.shader = preload("res://scripts/shaders/corniche_glass.gdshader")
	_mesh.leaves = _leaves()
	_mats.leaves = ShaderMaterial.new()
	_mats.leaves.shader = FABRIC
	# Keep the first row behind the souq low, so the tower retains its skyline.
	for i in 30:
		var a := deg_to_rad(146.0 + i * 8.4)
		var yaw := Basis(Vector3.UP, -a - PI * 0.5)
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(152, 193)
		var h := rng.randf_range(22, 74)
		if i % 9 == 1:
			h += 43
		if absf(p.x) < 35:
			h *= 0.54
		_highrise(p, yaw, rng.randf_range(11, 19), h, i)
		if i % 6 == 5:
			finish(parent, false)
	for i in 21:
		var a := deg_to_rad(149.0 + i * 12.2)
		var p := Vector3(cos(a), 0, sin(a)) * 116.0
		_quarter(p, Basis(Vector3.UP, -a - PI * 0.5), i)
		if i % 7 == 6:
			finish(parent)
	_prom()
	_souk(parent)
	finish(parent)
	_flock(parent)
	_waterfront(parent)
	finish(parent, false)
	preload("res://scripts/world/corniche_harbor.gd").new().build(parent)
	var run := preload("res://scripts/world/corniche_run.gd").new()
	run.name = "PearlRun"
	parent.add_child(run)
	_pearl_boat(run)


func _highrise(p: Vector3, yaw: Basis, w: float, h: float, index: int) -> void:
	var glass: Color = [Color("42758c"), Color("998679"), Color("5b6882"), Color("576472")][index % 4]
	instance(&"windows", p + Vector3.UP * h * 0.5, yaw.scaled_local(Vector3(w, h, w)), glass)
	var tower := p + Vector3.UP * h
	box(tower, Vector3(w + 1, 1, w + 1), INK, yaw)
	box(tower + Vector3.UP * 0.62, Vector3(w, 0.22, w), LIGHT if index % 2 else MARINE, yaw, true)
	var steps := (index % 4) + 1 if index % 3 != 0 else 0
	if index % 5 == 2:
		for j in 5:
			var q := p + yaw * Vector3((j - 2) * w / 5.1, h / 2, w * 0.51)
			box(q, Vector3(0.33, h + 7 - j * 1.2, 0.35), STEEL, yaw)
			box(q + yaw.z * 0.22, Vector3(0.19, h + 7 - j * 1.2, 0.15), LIGHT, yaw, true)
	for j in steps:
		var r := w * (0.78 - 0.17 * j)
		instance(&"windows", tower + Vector3.UP * (3 + j * 6), yaw.scaled_local(Vector3(r, 6, r)), glass)
	if index % 2:
		pipe(tower, tower + Vector3.UP * (steps * 6 + 10), 0.18, STEEL)
		box(tower + Vector3.UP * (steps * 6 + 10), Vector3.ONE * 0.56, RED, yaw, true)
	var side: Color = SAND if index % 2 else WHITE
	for x in [-1, 1]:
		var r := p + yaw * Vector3(w * 0.49 * x, h * 0.5, w * 0.5)
		box(r, Vector3(0.93, h + 3.0, 0.8), side, yaw)
		if index % 3 == 1:
			box(r + yaw.z * 0.47, Vector3(0.25, h, 0.12), LIGHT, yaw, true)
	if index % 3 == 0:
		for j in int(h / 6):
			box(p + yaw * Vector3(0, 6 * j + 4, w * 0.51), Vector3(w + 1.6, 0.54, 1.45), WHITE, yaw)


func _quarter(p: Vector3, basis: Basis, i: int) -> void:
	var wall: Color = [SAND, Color("b88366"), Color("dbb791"), Color("ece3c4")][i % 4]
	var h := 8.0 + 3.7 * (i % 3)
	box(p + Vector3.UP * h * 0.5, Vector3(20, h, 15), wall, basis)
	box(p + Vector3.UP * h, Vector3(21, 0.52, 16), WHITE, basis)
	var front := p + basis.z * 7.55
	for j in 5:
		var shop := front + basis.x * (j - 2) * 3.8
		_stall(shop, basis, [MARINE, RUST, PLUM][(i + j) % 3], false)
		for f in (i % 3) + 1:
			var q := shop + Vector3.UP * (6.0 + f * 3.65)
			box(q, Vector3(1.92, 2.45, 0.17), INK, basis)
			box(q, Vector3(1.46, 1.97, 0.20), LIGHT if (f + j + i) % 3 else MARINE, basis, true)
			box(q + Vector3.UP * 1.28, Vector3(2.55, 0.22, 0.85), WHITE, basis)
			box(q - Vector3.UP * 0.94, Vector3(2.2, 0.64, 0.95), RUST.darkened(0.4), basis)
			box(q + basis.z * 0.14, Vector3(0.11, 2.0, 0.18), INK, basis)
	if i % 4:
		var t := p + basis * Vector3(-4, h + 2, 1.5)
		box(t, Vector3(3.6, 5.4, 3.6), wall, basis)
		_wind_tower(t + Vector3.UP * 0.8, basis)
	else:
		pipe(p + Vector3.UP * h, p + Vector3.UP * (h + 2), 2.4, WHITE)
		pipe(p + Vector3.UP * (h + 2), p + Vector3.UP * (h + 3.4), 1.6, MARINE)


func _wind_tower(center: Vector3, rot: Basis) -> void:
	for j in 4:
		var r := rot * Basis(Vector3.UP, j * PI * 0.5)
		var face := center + r.z * 2.09
		box(face, Vector3(2.9, 2.95, 0.16), INK, r)
		for x in [-1, 0, 1]:
			box(face + r.x * x * 0.93, Vector3(0.18, 3.1, 0.37), SAND, r)
		for k in 3:
			box(face + Vector3.UP * (k - 0.95) * 1.15, Vector3(4.3, 0.12, 0.79), RUST.darkened(0.3), r)
	for y in [-1.77, 1.68, 2.07]:
		box(center + Vector3.UP * y, Vector3(4.65, 0.24, 4.65), WHITE, rot)


func _stall(p: Vector3, rot: Basis, canvas: Color, near: bool) -> void:
	box(p + Vector3.UP * 1.72, Vector3(3.62, 3.44, 0.19), INK, rot)
	box(p + Vector3.UP * 1.48, Vector3(3.15, 2.95, 0.23), canvas.darkened(0.54), rot)
	box(p + rot * Vector3(-1.83, 1.85, 0.16), Vector3(0.37, 3.7, 0.48), SAND, rot)
	var slope := rot * Basis(Vector3.RIGHT, 0.42)
	var stripes := 9 if near else 1
	for j in stripes:
		var x := (j - (stripes - 1) * 0.5) * 3.55 / stripes
		var col := canvas if j % 2 == 0 else WHITE
		box(p + rot * Vector3(x, 3.4, 0.55), Vector3(3.55 / stripes, 0.09, 1.32), col, slope)
		box(p + rot * Vector3(x, 3.03, 1.14), Vector3(3.55 / stripes, 0.26, 0.07), col, rot)
	box(p + rot * Vector3(-1.6, 2.68, 0.42), Vector3(0.16, 0.42, 0.14), LIGHT, rot, true)
	if near:
		for k in 7:
			box(p + rot * Vector3(0, 0.34 + k * 0.36, 0.16), Vector3(3.1, 0.065, 0.08), STEEL, rot)
		box(p + rot * Vector3(0, 4.24, 0.07), Vector3(3.45, 0.98, 0.22), canvas, rot)
		for x in [-1, 1]:
			box(p + rot * Vector3(x * 1.75, 0.45, 0.18), Vector3(0.42, 0.92, 0.48), RUST, rot)


func _souk(parent: Node3D) -> void:
	for i in 9:
		var x := (i - 4) * 4.22
		_stall(Vector3(x, 0, -65.97), Basis.IDENTITY, [MARINE, PLUM, RUST][i % 3], true)
		lettering(
			parent,
			["COFFEE", "965", "PEARL", "MANGO", "BAZAAR", "SPICE", "SAFFRON", "DIVE", "JUICE"][i],
			Vector3(x, 4.22, -65.74),
			0,
			0.54,
			WHITE
		)
	for side in [-1, 1]:
		_wind_tower(Vector3(side * 31, 11, -79.5), Basis.IDENTITY)
		for j in 5:
			var p := Vector3(side * 34, 0, -67.9 - 3.1 * j)
			_stall(p, Basis(Vector3.UP, side * PI / 2), MARINE, false)
		for x in [-1, 1]:
			var lo := Vector3(side * 26 + 5.76 * x, 0.1, -44)
			var hi := Vector3(lo.x, 4.93, -66)
			strut(lo, hi, 0.16, Color("ffb43a"), true)


func _prom() -> void:
	for i in 48:
		var a := PI * 2 * i / 48.0
		var d := Vector3(cos(a), 0, sin(a))
		var p := d * 98.0
		if p.z < 96 and i % 3 != 1:
			_palm(p, rng.randf_range(7.4, 12.6))
		if i % 3 == 0:
			var end := d * 96.4 + Vector3.UP * 7
			pipe(d * 96.4, end, 0.11, INK)
			pipe(end - Vector3.UP * 1.1, end - d * 1.6, 0.077, INK)
			box(end - d * 1.45, Vector3(0.75, 0.16, 0.56), LIGHT, Basis.IDENTITY, true)
		if p.z < 80 and i % 4 == 0:
			_palm(p + d * 4.0 + Vector3(-d.z, 0, d.x) * 4, 6.8)
	# Festoon cables circling the promenade. Bulbs are batched emissive glass.
	for i in 16:
		var a := TAU * i / 16.0
		var b := TAU * (i + 1) / 16.0
		var start := Vector3(cos(a) * 96.4, 6.9, sin(a) * 96.4)
		var end := Vector3(cos(b) * 96.4, 6.9, sin(b) * 96.4)
		var last := start
		for k in range(1, 19):
			var t := k / 18.0
			var here := start.lerp(end, t) - Vector3.UP * (t * (1.0 - t) * 8)
			strut(last, here, 0.048, INK)
			box(
				here - Vector3.UP * 0.17,
				Vector3(0.19, 0.30, 0.19),
				LIGHT if k % 4 else Color("ff7040"),
				Basis.IDENTITY,
				true
			)
			last = here


func _palm(p: Vector3, h: float) -> void:
	var d := Vector3(0.78, 0, 0.42) * rng.randf_range(-2.1, 2.1)
	var last := p
	for j in range(1, 8):
		var t := j / 7.0
		var point := p + Vector3.UP * h * t + d * t * t
		pipe(last, point, 0.33 - 0.14 * t, Color("815333"))
		pipe(point - Vector3.UP * 0.15, point + Vector3.UP * 0.12, 0.36 - 0.14 * t, Color("56361f"))
		last = point
	instance(
		&"leaves", last, Basis(Vector3.UP, rng.randf_range(0, TAU)).scaled_local(Vector3.ONE * h / 9.6), Color.WHITE
	)


func _leaves() -> ArrayMesh:
	# Each tapered frond has a parabolic spine and pairs of folded, drooping leaflets.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 6 if PostFX.quality() == "performance" else 17
	for j in 17:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, j * 2.39996)
		var side := dir.cross(Vector3.UP)
		var length := rng.randf_range(3.45, 4.85)
		var height := 1.4 + 4.3 * j / 17.0
		var color := Color("457033").lerp(Color("a99943"), rng.randf_range(0.0, 0.70))
		for k in segments:
			var t := float(k) / segments
			var next := (k + 1.15) / segments
			var a := dir * t * length + Vector3.UP * t * (height - 4.95 * t)
			var b := dir * next * length + Vector3.UP * next * (height - 4.95 * next)
			var w := 0.12 + 0.54 * sin(PI * pow(t, 0.77))
			for sign_x in [1, -1]:
				var tip: Vector3 = b + side * w * sign_x + dir * 0.28 - Vector3.UP * (w * 0.6)
				st.set_color(Color(color.lightened(0.08 if sign_x > 0 else 0), t))
				st.set_normal(Vector3.UP)
				st.add_vertex(a)
				st.add_vertex(b)
				st.add_vertex(tip)
				st.add_vertex(tip)
				st.add_vertex(a + side * w * sign_x * 0.38 - Vector3.UP * w * 0.18)
				st.add_vertex(a)
	return st.commit()


# One mesh, with the centres and wing beats animated entirely on the GPU.
func _flock(parent: Node3D) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		st.set_uv(Vector2(i, 0))
		for side in [-1, 1]:
			var body := Vector3(0.14 * side, 0.0, 0)
			var shoulder := Vector3(0.7 * side, 0.26, 0.26)
			var elbow := Vector3(0.6 * side, 0.22, -0.11)
			var tip := Vector3(1.39 * side, 0.09, -0.31)
			for v in [
				Vector3.BACK * 0.52,
				body,
				Vector3.FORWARD * 0.65,
				body,
				shoulder,
				elbow,
				shoulder,
				tip,
				elbow,
				body,
				elbow,
				Vector3.FORWARD * 0.35
			]:
				st.add_vertex(v)
	var flock := MeshInstance3D.new()
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/shaders/corniche_flock.gdshader")
	flock.material_override = material
	flock.mesh = st.commit()
	flock.custom_aabb = AABB(Vector3(-58, -8, -38), Vector3(116, 16, 76))
	flock.position = Vector3(0, 22, 99)
	flock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(flock)


func _waterfront(parent: Node3D) -> void:
	# Sail silhouettes and cargo anchorage beyond the low seawall.
	for j in 4:
		var p := Vector3([-149, -101, 80, 139][j], 0.25, rng.randf_range(137, 169))
		var s := rng.randf_range(0.46, 0.81)
		box(p, Vector3(12, 1.5, 3) * s, INK)
		pipe(p, p + Vector3.UP * 13 * s, 0.1, SAND)
		_sail(parent, p + Vector3.UP * 2 * s, s, 1 if j % 2 else -1)
	for k in 3:
		var p := Vector3(-174 + k * 133, 1.4, 235 + 22 * k)
		box(p, Vector3(74, 5, 12), INK)
		box(p + Vector3.UP * 2.1, Vector3(74, 1.6, 12), RUST)
		box(p + Vector3(29, 6, 0), Vector3(9, 9, 10), WHITE)
		for x in range(-5, 4):
			var h := rng.randf_range(3, 7)
			box(p + Vector3(x * 6.2, 3 + h * 0.5, 0), Vector3(6, h, 10), [STEEL, RUST, MARINE][posmod(x, 3)])


func _pearl_boat(parent: Node3D) -> void:
	# A festival boom on the water, separate from the combat cover on the quay.
	var boat := Node3D.new()
	boat.name = "Boom"
	boat.position = Vector3(29, 2.35, 119)
	boat.scale = Vector3.ONE * 1.53
	boat.rotation.y = -0.22
	parent.add_child(boat)
	pipe(Vector3(2, 0, 0), Vector3(3.5, 14.7, 0), 0.16, SAND)
	strut(Vector3(2.29, 12.6, 0), Vector3(-7, 3.9, 0), 0.16, SAND)
	box(Vector3(0, 0.2, 0), Vector3(18, 2.6, 4.4), INK)
	box(Vector3(-4.5, 2.2, 0), Vector3(4, 2, 3.5), RUST)
	box(Vector3(-4.5, 3.17, 0), Vector3(4.5, 0.32, 4), WHITE)
	for j in 4:
		box(Vector3(-6 + j, 2.54, -1.8), Vector3(0.7, 0.67, 0.13), LIGHT, Basis.IDENTITY, true)
	for j in 25:
		var t := j / 24.0
		var v := Vector3(3.5 - 13.4 * t, 13.1 - 10.1 * t - 1.3 * sin(PI * t), -1.2 * t)
		box(v, Vector3.ONE * 0.18, WHITE if j % 3 else LIGHT, Basis.IDENTITY, true)
	# National colours. Fold a black trapezoid into the hoist itself.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for band in 3:
		var left := 0.0 if band == 0 else 1.08
		var bottom := 0.0 if band == 2 else 1.08
		for hoist in [false, true]:
			var a := 0.0 if hoist else left
			var b := 0.0 if hoist else bottom
			var c := left if hoist else 4.32
			var d := bottom if hoist else 4.32
			var color := INK if hoist else Color(["00843d", "ffffff", "ce1126"][band])
			for uv in [Vector2(a, 0), Vector2(b, 1), Vector2(c, 0), Vector2(c, 0), Vector2(b, 1), Vector2(d, 1)]:
				st.set_color(Color(color, uv.x / 4.32))
				st.set_normal(Vector3.FORWARD)
				st.add_vertex(Vector3(3.5 - uv.x, 14.7 - (band + uv.y) * 0.72, -0.3 * sin(uv.x)))
	st.set_material(_mats.leaves)
	var flag := MeshInstance3D.new()
	flag.mesh = st.commit()
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	boat.add_child(flag)
	dhow(boat)


func _sail(parent: Node3D, p: Vector3, s: float, direction: int) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 10:
		var u := k * 0.10
		var v := u + 0.10
		var color := RUST if k == 1 or k == 8 else WHITE
		for uv in [Vector2(u, 0), Vector2(v, 0), Vector2(u, 1), Vector2(u, 1), Vector2(v, 0), Vector2(v, 1)]:
			var x: float = uv.x
			var y: float = uv.y
			st.set_color(Color(color, x))
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3(direction * x * 9, 10 * (1 - x) * y + x, 1.6 * sin(PI * x) * (1 - y)) * s)
	st.set_material(_mats.leaves)
	var cloth := MeshInstance3D.new()
	cloth.mesh = st.commit()
	cloth.position = p
	parent.add_child(cloth)


func dhow(hull: Node3D) -> void:
	_sail(hull, Vector3(2.25, 3.1, 0), 0.95, -1)
	_sail(hull, Vector3(3.5, 3.0, 0), 0.7, 1)
	for x in [-1, 1]:
		strut(Vector3(3.5, 13.1, 0), Vector3(10 * x, 2.7, 0), 0.073, INK)
		for z in [-1, 1]:
			strut(Vector3(3.5, 13.1, 0), Vector3(2 * x, 1.65, 2.52 * z), 0.046, INK)
	# Carvel planks curve outwards at the gunwale. Collision stays on the original hull.
	for k in 9:
		for side in [-1, 1]:
			var x := -10.8
			var prev := Vector3.ZERO
			for j in 19:
				var u := x / 10.8
				var t := float(k) / 8.0
				var v := Vector3(
					x, (t - 0.5) * 3.5 + pow(absf(u), 4) * 1.6, side * (2.43 + 0.38 * t) * (1 - pow(absf(u), 8))
				)
				if j > 0:
					strut(
						prev,
						v,
						0.48,
						[
							Color("5a3223"),
							RUST,
							Color("7c4725"),
							Color("643d22"),
							Color("915636"),
							MARINE,
							WHITE,
							INK,
							MARINE
						][k]
					)
				prev = v
				x += 1.2
	finish(hull)


func tower(parent: Node3D) -> void:
	# Mosaic scales and a panoramic observation band ride the intact destructible.
	for i in 40:
		var yaw := Basis(Vector3.UP, i * TAU / 40)
		var color: Color = [MARINE, WHITE, STEEL, Color("73969d")][i % 4]
		for j in range(-5, 6):
			var lat := j * 0.22
			var tilt := yaw * Basis(Vector3.RIGHT, -lat)
			var pos := Vector3.UP * 19.0 + tilt.z * 4.56
			if j == 0:
				box(pos, Vector3(0.77, 0.96, 0.18), INK, tilt)
				box(pos + tilt.z * 0.13, Vector3(0.6, 0.63, 0.09), LIGHT, tilt, true)
			else:
				box(pos, Vector3(0.69 * cos(lat), 0.98, 0.18), color if j % 2 else color.darkened(0.29), tilt)
		var foot := yaw.z * 2.88
		if i % 2 == 0:
			box(yaw.z * 2.955 + Vector3.UP * 1.51, Vector3(0.92, 2.87, 0.15), STEEL if i % 4 else MARINE, yaw)
			box(yaw.z * 3.067 + Vector3.UP * 1.63, Vector3(0.078, 2.04, 0.076), LIGHT, yaw, true)
		strut(foot, foot * 0.73 + Vector3.UP * 3, 0.25, STEEL)
		if i % 4 == 0:
			strut(foot * 0.76 + Vector3.UP * 2.5, yaw.z * 0.8 + Vector3.UP * 14, 0.19, WHITE)
	pipe(Vector3.UP * 29, Vector3.UP * 35, 0.12, WHITE)
	box(Vector3.UP * 35, Vector3.ONE * 0.38, RED, Basis.IDENTITY, true)
	finish(parent)


# Cladding is attached to the falling pivot. A few broken tiles scatter around
# the crushed observation dome so the landmark stays recognizable after impact.
func fallen(pivot: Node3D, dome: Node3D, span: float) -> void:
	for side in [-1, 1]:
		for k in 15:
			var pos := Vector3(side * 3.19, 0.308, -span * (k + 0.5) / 15.0)
			box(pos, Vector3(0.6, 0.08, span / 15.0 - 0.04), MARINE if k % 2 else STEEL)
			box(pos + Vector3.UP * 0.05, Vector3(0.09, 0.04, 1.6), LIGHT, Basis.IDENTITY, true)
		for k in 8:
			box(Vector3(side * 1.8, 0.311, -span * (k + 0.5) / 8.0), Vector3(2.15, 0.029, 0.077), INK)
	finish(pivot)
	for k in 28:
		var yaw := Basis(Vector3.UP, k * TAU / 28)
		var radial := yaw.z
		if k % 4:
			box(radial * 3.0 + Vector3.UP * 0.42, Vector3(0.68, 0.85, 0.16), MARINE if k % 3 else STEEL, yaw)
		var pos := radial * rng.randf_range(3.1, 4.7) + Vector3.UP * 0.1
		box(
			pos,
			Vector3(0.62, 0.21, 0.84),
			MARINE if k % 2 else INK,
			yaw * Basis(Vector3.RIGHT, rng.randf_range(-0.38, 0.38))
		)
	finish(dome)

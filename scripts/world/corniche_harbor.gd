extends "res://scripts/world/coastal_kit.gd"
## Al Qaffal, the return of the pearl fleet. All pier scenery lives beyond the
## existing sea wall. No bodies, probes, extra lights or shadow passes.
const TILES := [
	Color("11608c"), Color("177f9c"), Color("c2dad3"), Color("97b8c4"),
	Color("376675"), Color("158689"), Color("255676"), Color("65b4ac")
]
const PORCELAIN := Color("fff3d6")
const QUAY := Vector3(-4, 0, 182)
const GLASS := Color("122639")
var _tiles := SurfaceTool.new()
var _lean := false


func build(parent: Node3D) -> void:
	_lean = PostFX.quality() == "performance"
	var point := Node3D.new()
	point.name = "KuwaitTowers"
	point.position = QUAY
	parent.add_child(point)
	# A compressed promontory. Preserve the 187:147 height ratio, the
	# double deck on the main shaft and the slender third lighting mast.
	_tiles.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Vector3(0, 2.1, -8)
	var b := Vector3(25, 2.1, 4)
	var c := Vector3(-21, 2.1, 6)
	_spire(a, 93.5, 4.1)
	_spire(b, 73.5, 3.6)
	_spire(c, 56.5, 1.86)
	_globe(a + Vector3.UP * 37.5, 9.7, 2)
	_globe(a + Vector3.UP * 61.5, 5.15, 1)
	_globe(b + Vector3.UP * 35.4, 9.12, 0)
	for i in 7:
		var axis := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 7.0)
		var pos := c + axis * 0.9 + Vector3.UP * 47.0
		box(pos, Vector3(0.57, 1.3, 0.63), LIGHT, Basis.IDENTITY, true)
	# Encircle the waterline with a lit promenade, shops and scalloped canopies.
	for i in 48:
		var rot := Basis(Vector3.UP, TAU * i / 48.0)
		var end := rot.z * 39
		box(end + Vector3.UP * 0.9, Vector3(5.55, 2.1, 4), STEEL, rot)
		box(end + Vector3.UP * 2, Vector3(5.65, 0.23, 5), WHITE, rot)
		box(end + Vector3.UP * 1.6 + rot.z * 2.07, Vector3(5.4, 0.125, 0.32), LIGHT, rot, true)
		if i % 2 == 1:
			var lamp := end + Vector3.UP * 5.8
			pipe(end, lamp, 0.07, GLASS)
			box(lamp, Vector3(0.24, 0.62, 0.24), LIGHT, rot, true)
		if rot.z.z < -0.35:
			var p := rot.z * 31
			box(p + Vector3.UP * 4.1, Vector3(4.4, 4, 8), GLASS, rot)
			box(p + Vector3.UP * 3.8 + rot.z * 4, Vector3(3.68, 2.2, 0.16), LIGHT, rot, true)
			box(p + Vector3.UP * 6.25, Vector3(5.1, 0.49, 10.2), WHITE, rot)
			for side in [-1, 1]:
				var peak := p + Vector3.UP * 8.3
				strut(peak, p + rot.x * 2.3 * side + Vector3.UP * 6.38, 0.34, WHITE)
				strut(peak, p + rot.z * 5 + Vector3.UP * 6.46 + rot.x * 2.3 * side, 0.24, WHITE)
	pipe(Vector3.ZERO, Vector3.UP * 2, 39, SAND_COLOR)
	# A pier to the west and the old fleet cut across the sunset.
	for i in 8:
		var p := Vector3(-43 - 8 * i, 1.23, 6)
		box(p, Vector3(8.06, 0.49, 8), WHITE)
		box(p + Vector3.FORWARD * 4, Vector3(8, 0.14, 0.18), LIGHT, Basis.IDENTITY, true)
		for s in [-1, 1]:
			pipe(p + Vector3(0, -1.22, 2 * s), p + Vector3(0, 0, 2 * s), 0.37, STEEL)
		pipe(p, p + Vector3.UP * 6, 0.1, STEEL)
		box(p + Vector3.UP * 6, Vector3(0.45, 0.4, 0.46), LIGHT, Basis.IDENTITY, true)
	finish(point, false)
	var towers := MeshInstance3D.new()
	towers.name = "WaterTowers"
	towers.mesh = _tiles.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.metallic = 0.29
	mat.roughness = 0.36
	towers.material_override = mat
	towers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	point.add_child(towers)


const SAND_COLOR := Color("e0b87c")


func _spire(p: Vector3, h: float, radius: float) -> void:
	var shaft := CylinderMesh.new()
	shaft.radial_segments = 28
	shaft.rings = 0
	shaft.top_radius = 0.18
	shaft.bottom_radius = radius
	shaft.height = h
	var id := str(h)
	_mesh[id] = shaft
	_mats[id] = _mats.box
	instance(id, p + Vector3.UP * h * 0.5, Basis.IDENTITY, PORCELAIN)
	var cap := p + Vector3.UP * h
	box(cap, Vector3(0.34, 0.61, 0.34), RED, Basis.IDENTITY, true)
	for j in 18:
		var n := Vector3.BACK.rotated(Vector3.UP, j * TAU / 18.0)
		strut(p + n * radius, p + n * 0.19 + Vector3.UP * h, 0.10, WHITE)
		strut(p + n * radius, p + n * (radius * 0.9) + Vector3.UP * 5.5, 0.13, LIGHT, true)
	pipe(p, p + Vector3.UP * 1.75, 6.6, GLASS)
	pipe(p + Vector3.UP * 1.75, p + Vector3.UP * 2.22, 7.1, WHITE)
	pipe(p + Vector3.UP * 2.22, p + Vector3.UP * 3.7, 5.35, BRASS)


func _radial(a: float, b: float) -> Vector3:
	return Vector3(cos(a) * cos(b), sin(b), sin(a) * cos(b))


func _globe(center: Vector3, r: float, deck: int) -> void:
	# Offset successive rows of enamel shingles into a continuous spiral.
	# Each facet carries its own normal. No textures or per-tile nodes.
	var rows := 14 if _lean else 24
	var cols := rows * 2
	for j in rows:
		var b := PI * (float(j) / rows - 0.5)
		var top := b + PI / rows
		var y := sin(0.5 * (top + b))
		var glass := deck > 0 and y > -0.05 and y < (0.48 if deck == 2 else 0.64)
		for i in cols:
			var a := (i + j * 0.33) * TAU / cols
			var step := TAU / cols
			var color: Color = TILES[posmod(i * 13 + j * 5 + (i / 3) * j, 8)]
			if glass:
				color = GLASS
			var nor := _radial(a + step * 0.6, b + PI * 0.5 / rows)
			var points := [_radial(a, b), _radial(a + step, b), _radial(a + 1.33 * step, top),
				_radial(a + 0.33 * step, top)]
			for k in 4:
				var u: Vector3 = points[k]
				var v: Vector3 = points[(k + 1) % 4]
				if u.distance_squared_to(v) < 0.00001:
					continue
				_tiles.set_normal(nor)
				_tiles.set_color(color if k != 0 else color.darkened(0.16))
				_tiles.add_vertex(center + u * r)
				_tiles.add_vertex(center + v * r)
				_tiles.add_vertex(center + nor * (r + 0.04))
	if deck == 0:
		return
	# A glazed restaurant band, offset panes and a brass ribbon at the rail.
	for j in 40:
		var rot := Basis(Vector3.UP, j * TAU / 40)
		var p := center + rot.z * r * 1.006
		for y in [0.0, 0.2, 0.4]:
			var q: Vector3 = p + Vector3.UP * r * y
			box(q, Vector3(r * 0.17, 0.22, r * 0.08), WHITE, rot)
		for k in 2:
			var q := p + Vector3.UP * r * (0.1 + k * 0.2)
			box(q, Vector3(r * 0.155, r * 0.19, 0.17), GLASS, rot)
			if (j + k * 2) % 5 != 1:
				box(q + rot.z * 0.14, Vector3(r * 0.121, r * 0.123, 0.14),
					LIGHT if (j / 4) % 2 else WHITE, rot, true)
		box(p - Vector3.UP * 0.27, Vector3(r * 0.163, 0.13, r * 0.06), LIGHT, rot, true)

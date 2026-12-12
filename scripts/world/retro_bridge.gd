extends "res://scripts/world/coastal_kit.gd"
## One continuous road surface, curved approaches and open undercroft.
## Shift to its local centre before describing deck and trusses.

const DEPTH := 19.5  # half length of the level section
const SLAB := 0.55
const COOL := Color("54f0ff")
const HEAT := Color("ff7e13")
const SAFETY := Color("ffad17")
const BASE := Color("374558")

var span: float
var half_width: float
var rise: float
var over_water: bool


func build(parent: Node3D, at_x: float, height: float, plant: bool) -> void:
	half_width = 4.8 if plant else 5.4
	span = 39.5 if plant else 45.0
	rise = height
	over_water = plant
	var road := StaticBody3D.new()
	road.position.x = at_x
	road.name = "IntakeCrossing" if plant else "ServiceViaduct"
	parent.add_child(road)
	var shell := SurfaceTool.new()
	shell.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last := Vector3(0, -0.06, -span)
	for side in [-1, 1]:
		for i in 11:
			var t := i * 0.1 if side == -1 else 1.0 - i * 0.1
			# The shorter intake approaches need a gentler change of grade between facets.
			var slope := lerpf(ArenaKit.smooth01(t), t, 0.65 if plant else 0.0)
			var next := Vector3(0, lerpf(-0.06, rise, slope), side * lerpf(span, DEPTH, t))
			if i == 0 and side == -1:
				continue
			_section(shell, last, next, i == 0)
			last = next
	var mi := MeshInstance3D.new()
	mi.mesh = shell.commit()
	mi.material_override = Junkyard._pbr(
		"concrete", Vector3.ONE * 0.14, true, Color("47565b") if plant else Color("624945"), 0.79
	)
	road.add_child(mi)
	var col := CollisionShape3D.new()
	col.shape = mi.mesh.create_trimesh_shape()
	road.add_child(col)
	if plant:
		_arch(road)
	else:
		_rack(road)
	finish(road)


func _section(st: SurfaceTool, a: Vector3, b: Vector3, deck: bool) -> void:
	var right := Vector3.RIGHT * half_width
	ArenaMesh._quad(st, a - right, a + right, b + right, b - right, Vector3.UP)
	var bottom := rise - SLAB if deck else -0.14
	var c := Vector3(0, bottom, a.z)
	var d := Vector3(0, bottom, b.z)
	if deck:
		ArenaMesh._quad(st, c - right, d - right, d + right, c + right, Vector3.DOWN)
		for side in [-1, 1]:
			var end := Vector3(0, -0.14, DEPTH * side)
			var cap := Vector3(0, bottom, end.z)
			ArenaMesh._quad(st, end - right, end + right, cap + right, cap - right, Vector3.FORWARD * side)
	for side in [-1, 1]:
		var edge: Vector3 = right * side
		ArenaMesh._quad(st, a + edge, b + edge, d + edge, c + edge, edge)
		var mark := Vector3(edge.x * 0.89, 0.018, 0)
		strut(a + mark, b + mark, 0.095, COOL if over_water else SAFETY, true)
		if not deck and int(absf(a.z + b.z) * 0.5) % 3 == 0:
			var mid := a.lerp(b, 0.5) + Vector3.UP * 0.036
			var wing := mid + edge * 0.36 - (b - a).normalized() * signf(b.y - a.y)
			strut(mid, wing, 0.16, WHITE, true)


func _arch(road: StaticBody3D) -> void:
	# Paired, bowstring intake crossings, suspended from opposite shoulders.
	for side in [-1, 1]:
		var x: float = half_width * side
		var last := Vector3(x, rise, -DEPTH)
		for i in range(1, 17):
			var f := i / 8.0 - 1.0
			var p := Vector3(x, rise + 5.8 * (1.0 - f * f), DEPTH * f)
			strut(last, p, 0.39, WHITE)
			var led := Vector3(side * 0.2, 0.15, 0)
			strut(last + led, p + led, 0.065, COOL, true)
			if i < 16:
				strut(p, Vector3(x, rise, p.z), 0.08, MARINE)
			last = p
		var plug := Vector3(x, rise - 0.31, 0)
		box(plug, Vector3(0.48, 0.76, DEPTH * 2), MARINE)
		for tube in 2:
			var center := plug + Vector3(-side * (0.23 + tube * 0.81), -0.74, 0)
			pipe(center - Vector3.BACK * DEPTH, center + Vector3.BACK * DEPTH, 0.37, WHITE)
			for i in range(-4, 5):
				var p := center + Vector3.BACK * (4.65 * i)
				pipe(p, p + Vector3.BACK * 0.19, 0.43, RED)
		lettering(road, "INTAKE   //   04", plug + Vector3.RIGHT * side * 0.28, side * PI / 2, 0.62, WHITE)


func _rack(road: StaticBody3D) -> void:
	for side in [-1, 1]:
		var edge := Vector3(half_width * side, rise, 0)
		for y in [-0.14, -1.77]:
			box(edge + Vector3.UP * y, Vector3(0.45, 0.35, DEPTH * 2), RUST)
		for i in 12:
			var p := edge + Vector3(0, -0.18, (i - 6) * 3.25)
			var q := p + Vector3(0, -1.58, 1.625)
			strut(p, q, 0.22, SAFETY)
			strut(q, p + Vector3.BACK * 3.25, 0.22, SAFETY)
			box(p + Vector3(side * 0.26, 0, 0), Vector3(0.10, 0.18, 0.78), HEAT, Basis.IDENTITY, true)
		var panel := edge + Vector3(side * 0.31, -0.97, 0)
		box(panel, Vector3(0.15, 1.29, 13), INK)
		lettering(road, "GATHERING   //   17", panel + Vector3.RIGHT * side * 0.1, PI / 2 * side, 0.92, WHITE)
		for i in 4:
			var base := edge + Vector3(-side * (1.08 + i * 1.08), -1.17, 0)
			pipe(base - Vector3.BACK * DEPTH, base + Vector3.BACK * DEPTH, 0.45, STEEL if i % 2 else BRASS)
			for j in range(-3, 4):
				var p := base + Vector3.BACK * j * 5.8
				pipe(p, p + Vector3.BACK * 0.18, 0.51, RUST)
		for cross in [-1, 1]:
			var low := Vector3(edge.x, 0, cross * (DEPTH + 1.0))
			var top := low + Vector3.UP * 14
			strut(low, top, 0.52, STEEL)
			strut(top, top - Vector3.RIGHT * edge.x, 0.48, SAFETY)
			strut(top - Vector3.UP * 1.8, top - Vector3.RIGHT * edge.x * 0.45, 0.2, RUST)
			box(top + Vector3.UP * 0.48, Vector3(0.25, 0.6, 0.25), RED, Basis.IDENTITY, true)
			box(
				top - Vector3.UP * 0.44 - Vector3.RIGHT * edge.x * 0.54,
				Vector3(1.8, 0.22, 0.35),
				LIGHT,
				Basis.IDENTITY,
				true
			)

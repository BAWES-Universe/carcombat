extends RefCounted
## Continue the square terrain survey as a single strip outside the wall.
## Cross-sections are (distance from survey, elevation) in metres. A coherent
## offset along each profile lets wind carve recesses and leave headlands
## without ever crossing a neighbouring contour or opening a corner seam.
const ESCARPMENT := [
	Vector2.ZERO, Vector2(42, 6), Vector2(91, 29), Vector2(103, 55), Vector2(132, 58),
	Vector2(156, 76), Vector2(163, 109), Vector2(183, 114), Vector2(225, 116),
	Vector2(313, 46), Vector2(392, 19), Vector2(481, 61), Vector2(505, 135),
	Vector2(561, 139), Vector2(596, 173), Vector2(688, 178), Vector2(891, 84),
	Vector2(1046, 177), Vector2(1294, 221)
]
const DUNES := [
	Vector2.ZERO, Vector2(52, 5), Vector2(110, 23), Vector2(142, 31),
	Vector2(185, 8), Vector2(223, 4), Vector2(307, 38), Vector2(336, 48),
	Vector2(418, 12), Vector2(542, 27), Vector2(647, 62), Vector2(743, 31),
	Vector2(926, 40), Vector2(1116, 93), Vector2(1284, 81)
]


static func build(parent: Node3D, material: Material, half: float, coast: bool) -> void:
	var section := ESCARPMENT if coast else DUNES
	var steps := 156 if coast else 96
	if PostFX.light_terrain():
		steps /= 2
	var columns := steps * 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI * 0.5)
		for j in steps:
			var origin := turn * Vector3(half * (2.0 * j / steps - 1.0), 0, half)
			var radial := origin.normalized()
			var notch := sin(0.009 * origin.x + 0.014 * origin.z)
			var headland := sin(0.004 * origin.x - 0.006 * origin.z + notch * 0.73)
			var reach := 1.0 + 0.18 * headland + 0.09 * notch
			var column := side * steps + j
			for row in section.size():
				var trace: Vector2 = section[row]
				var v := origin + radial * (trace.x * reach)
				var undulation := sin(v.x * 0.013 + v.z * 0.009)
				var ripple := cos(v.x * 0.036 - v.z * 0.025)
				var relief := 1.0 + 0.22 * headland + 0.15 * undulation + 0.067 * ripple
				if coast:
					# Broken caps reveal the second line of cliffs through the gaps.
					var fracture := sin(origin.x * 0.019 + origin.z * 0.027 + notch)
					var breakage := smoothstep(0.55, 0.97, fracture) * (1.0 - smoothstep(210, 405, trace.x))
					relief -= breakage * 0.48 + 0.04 * cos(origin.x * 0.094 + origin.z * 0.107)
					v.y = relief * trace.y * (1.0 - smoothstep(292, 768, v.z))
					v.y -= 30.0 * smoothstep(450, 810, v.z)
				else:
					v.y = trace.y * (relief + 0.2 * sin(v.z * 0.015 + ripple * 0.55))
				st.set_tangent(Plane(Vector3.RIGHT, 1.0))
				st.add_vertex(v)
				if row == 0:
					continue
				var a := column * section.size() + row - 1
				var b := ((column + 1) % columns) * section.size() + row - 1
				for i in [a, b, a + 1, b, b + 1, a + 1]:
					st.add_index(i)
	st.generate_normals()
	var horizon := MeshInstance3D.new()
	horizon.name = "JalEscarpment" if coast else "WafraDunes"
	horizon.mesh = st.commit()
	horizon.material_override = material
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(horizon)

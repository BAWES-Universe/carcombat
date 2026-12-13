extends RefCounted
## Jal Al-Zor. The high shelf runs east-west above Kuwait Bay. Eight rock
## spurs break up sight lines, leaving a choice of crest, gully or highway.
## Keep all driveable surfaces inside the rival survey's -15.8..32 m range.
const HALF := 1440.0
const CELL := 8.0


static func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	if r >= 1392:
		# The coast falls away beyond the guardrail.
		return -30.0 * smoothstep(1404, 1438, r) * smoothstep(450, 810, z)
	var ax := absf(x)
	var az := absf(z)
	var axis := minf(ax, az)
	var cut := absf(ax - az) * 0.7071
	# North mesa, southern salt basin, then flat aprons for the eight towns.
	var shelf := 26.0 * smoothstep(165, 465, -z)
	var basin := -12.0 * smoothstep(168, 328, z) * (1.0 - smoothstep(377, 486, z))
	var edge := 1.0 - smoothstep(1248, 1380, r)
	var base := (shelf + basin) * edge
	var lane := minf(minf(axis, cut), absf(r - 832))
	var cleft := smoothstep(26, 117, lane)
	var apron := smoothstep(107, 176, minf(Vector2(ax - 592, az - 592).length(),
			Vector2(minf(ax, az), maxf(ax, az) - 832).length()))
	var field := smoothstep(126, 238, r) * edge * apron
	# Horizontal benches and wind-scoured noses change profile on each side.
	var grit := 1.6 * sin(0.046 * x + 0.032 * z) + 1.25 * cos(0.057 * z - 0.012 * x)
	var swell := 0.53 + 0.26 * cos(0.014 * x + 0.018 * z) + 0.16 * sin(0.038 * z - 0.007 * x)
	var peak := lerpf(21.0, 30.0, swell)
	var mesa := smoothstep(0.13, 0.69, cleft * (0.91 + swell * 0.31))
	var gravel := smoothstep(14, 46, lane) * (grit + 2.0 * sin(x * 0.025 + z * 0.008))
	return clampf(base + field * ((peak - base) * mesa + gravel), -12, 30)


static func at(p: Vector2) -> Vector3:
	return Vector3(p.x, height(p.x, p.y), p.y)


static func build(parent: Node3D) -> void:
	preload("res://scripts/world/frontier_surface.gd").build(parent, HALF, CELL, 60, height, surface, _horizon)


static func surface() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/shaders/jal_land.gdshader")
	m.set_shader_parameter("grit", preload("res://assets/textures/concrete/diffuse.jpg"))
	m.set_shader_parameter("sand", preload("res://assets/textures/sand/diffuse.jpg"))
	m.set_shader_parameter("bumps", preload("res://assets/textures/sand/normal.jpg"))
	return m


static func _horizon(parent: Node3D, material: Material) -> void:
	# Distant wind-cut rock shelves across the north. A broader skirt in the
	# south keeps the horizon at sea level so the skyline reads over open water.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trace := [0, 54, 90, 104, 113, 137, 166, 178, 238, 317, 442, 500, 640, 890, 1220]
	var lift := [0, 0.02, 0.22, 0.34, 0.37, 0.41, 0.68, 0.72, 0.73, 0.34, 0.43, 0.76, 1.0, 0.87, 1.3]
	for side in 4:
		var rot := Basis(Vector3.UP, side * PI / 2)
		for ring in trace.size():
			var span: float = HALF + trace[ring]
			for j in range(-90, 91):
				var v := rot * Vector3(j * span / 90.0, 0, span)
				var relief := 158 + 54 * sin(v.x * 0.006 + v.z * 0.011) + 23 * sin(v.x * 0.021 - v.z * 0.016)
				relief += 44 * sin(v.x * 0.001 + v.z * 0.005) + 9 * sin(v.x * 0.059 + v.z * 0.046)
				v.y = height(v.x, v.z) + float(lift[ring]) * relief * (1.0 - smoothstep(350, 772, v.z))
				var idx := (side * trace.size() + ring) * 181 + j + 90
				st.add_vertex(v)
				if ring and j > -90:
					for k in [idx - 182, idx - 181, idx - 1, idx - 181, idx, idx - 1]:
						st.add_index(k)
	st.generate_normals()
	var hills := MeshInstance3D.new()
	hills.mesh = st.commit()
	hills.material_override = material
	hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(hills)
	var sea := MeshInstance3D.new()
	var ocean := PlaneMesh.new()
	ocean.size = Vector2(8000, 4200)
	sea.mesh = ocean
	sea.position = Vector3(0, -13.5, 2770)
	sea.material_override = preload("res://scripts/world/coastal_kit.gd").water(false)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sea)

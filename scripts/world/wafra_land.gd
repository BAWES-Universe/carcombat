extends RefCounted
## The CPU samples both the visual terrain and the collider on an 8 m
## lattice. Coordinates, road widths and farm boundaries are in world metres.
const CELL := 8.0
const HALF := 1088.0
const DEPTH := 9.0


static func wadi(z: float) -> float:
	return 224.0 + sin(z * PI / 240.0) * 34.0 * smoothstep(14, 95, absf(fposmod(z + 240, 480) - 240))


static func height(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	if r > 1060:
		return 0.0
	var d := absf(absf(x) - wadi(z))
	# Keep the dry stream navigable below the bridge decks.
	var channel := 1.0 - smoothstep(20.0, 64.0, d)
	var dx := minf(absf(x), absf(absf(x) - 480))
	var dz := minf(absf(z), absf(absf(z) - 480))
	var earth := smoothstep(16, 96, minf(dx, dz))
	earth *= smoothstep(112, 178, maxf(dx, dz))
	earth *= smoothstep(13, 65, absf(r - 792))
	var dunes := 7.2 + 6.0 * sin(0.017 * x - z * 0.023) + 4.8 * cos(0.036 * z + 0.018 * x) + 2.2 * sin(0.060 * x + 0.033 * z)
	return lerpf(earth * dunes, -DEPTH, channel) * (1.0 - smoothstep(982, 1030, r))


static func surface() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://scripts/shaders/wafra_land.gdshader")
	m.set_shader_parameter("grit", preload("res://assets/textures/concrete/diffuse.jpg"))
	m.set_shader_parameter("dunes", preload("res://assets/textures/sand/diffuse.jpg"))
	m.set_shader_parameter("bumps", preload("res://assets/textures/sand/normal.jpg"))
	return m


static func build(parent: Node3D) -> void:
	var n := int(HALF * 2.0 / CELL) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for iz in n:
		for ix in n:
			heights[iz*n + ix] = height(ix * CELL - HALF, iz * CELL - HALF) / CELL
	var body := StaticBody3D.new()
	body.name = "Ground"
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.scale = Vector3.ONE * CELL
	body.add_child(collision)
	parent.add_child(body)
	if DisplayServer.get_name() == "headless":
		return
	var paving := surface()
	_horizon(body, paving)
	var tile := 68
	for tx in 4:
		for tz in 4:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for iz in tile + 1:
				for ix in tile + 1:
					var x := ix + tx * tile
					var z := iz + tz * tile
					var i := z*n + x
					var dx := heights[z*n + maxi(0,x-1)] - heights[z*n + mini(n-1,x+1)]
					var dz := heights[maxi(0,z-1)*n + x] - heights[mini(n-1,z+1)*n + x]
					st.set_normal(Vector3(dx, 2.0, dz).normalized())
					st.set_tangent(Plane(Vector3(1.0, -dx * 0.5, 0.0).normalized(), 1.0))
					st.add_vertex(Vector3(x * CELL - HALF, heights[i] * CELL, z * CELL - HALF))
			for iz in tile:
				for ix in tile:
					var a := iz * (tile + 1) + ix
					for vertex in [a, a + 1, a + tile + 1, a + 1, a + tile + 2, a + tile + 1]:
						st.add_index(vertex)
			var render := MeshInstance3D.new()
			render.mesh = st.commit()
			render.material_override = paving
			render.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(render)


static func _horizon(body: Node3D, paving: Material) -> void:
	# The collision survey stops outside the containment wall. Continue
	# the horizon with a sparse skirt so drivers never see a map edge.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		var rot := Basis(Vector3.UP, side * PI / 2.0)
		for ring in 7:
			var extent := HALF + ring * ring * 29
			for k in 49:
				var px := extent * (k - 24) / 24.0
				var rise := (0.6 + 0.37 * sin(k * 0.78 + ring * 1.2 + side)) * 31.0 * ring
				if k == 0 or k == 48:
					rise = 18.0 * ring
				st.set_normal(Vector3.UP)
				st.set_tangent(Plane(Vector3.RIGHT, 1.0))
				st.add_vertex(rot * Vector3(px, rise, extent))
				if ring > 0 and k > 0:
					var i := side * 343 + ring * 49 + k
					for idx in [i - 50, i - 49, i - 1, i - 49, i, i - 1]:
						st.add_index(idx)
	var rim := MeshInstance3D.new()
	rim.mesh = st.commit()
	rim.material_override = paving
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(rim)

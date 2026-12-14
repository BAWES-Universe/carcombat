extends RefCounted
## The physical and visible terrain use the same samples, including tile borders.
## Split the mesh into view-cullable tiles. The server bake only needs the shape.
static func build(parent: Node3D, half: float, cell: float, tile: int,
		height: Callable, surface: Callable, horizon: Callable) -> void:
	var n := int(half * 2.0 / cell) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for iz in n:
		for ix in n:
			heights[iz*n + ix] = float(height.call(ix * cell - half, iz * cell - half)) / cell
	var body := StaticBody3D.new()
	body.name = "Ground"
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.scale = Vector3.ONE * cell
	body.add_child(collision)
	parent.add_child(body)
	if DisplayServer.get_name() == "headless":
		return
	var paving: Material = surface.call()
	horizon.call(body, paving)
	var count := int((n - 1) / tile)
	for tx in count:
		for tz in count:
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
					st.add_vertex(Vector3(x * cell - half, heights[i] * cell, z * cell - half))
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
			# Cast on cars and outcrops under the ridge. A shallow inset keeps
			# the low sun from drawing cascade texels across the driving line.
			# Reuse vertex buffers. Flat sectors and long shadows use the survey.
			if render.mesh.get_aabb().size.y > 10:
				var shade := MeshInstance3D.new()
				shade.mesh = render.mesh
				shade.material_override = paving
				shade.position.y = -0.65
				shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				body.add_child(shade)

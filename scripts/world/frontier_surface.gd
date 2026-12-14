extends RefCounted
## The physical and visible terrain use the same samples, including tile borders.
## Split the mesh into view-cullable tiles. The server bake only needs the shape.
const CACHE := "res://assets/frontier/%s_ground.res"
const TILES := "res://assets/frontier/%s_%d.res"


static func tile_size(id: String, lean: bool) -> int:
	if id == "jal":
		return 40 if lean else 60
	return 34 if lean else 68


static func survey(half: float, cell: float, height: Callable) -> HeightMapShape3D:
	var n := int(half * 2.0 / cell) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for iz in n:
		for ix in n:
			heights[iz*n + ix] = float(height.call(ix * cell - half, iz * cell - half)) / cell
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	return shape


static func build(id: String, parent: Node3D, half: float, cell: float,
		height: Callable, surface: Callable, sea := Callable()) -> void:
	# The height field is unchanged between matches. Load the exact float32
	# lattice baked by tools/frontier_height_cache_test.gd, including for headless.
	var path := CACHE % id
	var shape: HeightMapShape3D
	if ResourceLoader.exists(path):
		shape = load(path)
	if not shape:
		shape = survey(half, cell, height)
	var body := StaticBody3D.new()
	body.name = "Ground"
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.scale = Vector3.ONE * cell
	body.add_child(collision)
	parent.add_child(body)
	if DisplayServer.get_name() == "headless":
		return
	var paving: Material = surface.call()
	var lean := PostFX.light_terrain()
	var tile := tile_size(id, lean)
	var mesh_path := TILES % [id, tile]
	var pack: Resource
	if ResourceLoader.exists(mesh_path):
		pack = load(mesh_path)
	# A stale or missing visual bake must never put a different surface over
	# the actual collider. Keep only mesh references after construction.
	if not pack or pack.get_meta(&"samples", -1) != hash(shape.map_data):
		pack = bake(id, shape, half, cell, lean)
	var horizon := MeshInstance3D.new()
	horizon.name = "JalEscarpment" if id == "jal" else "WafraDunes"
	horizon.mesh = pack.get_meta(&"horizon")
	horizon.material_override = paving
	horizon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(horizon)
	if sea.is_valid():
		sea.call(body)
	for mesh: ArrayMesh in pack.get_meta(&"tiles"):
		var render := MeshInstance3D.new()
		render.mesh = mesh
		render.material_override = paving
		render.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(render)
		# Cast on cars and outcrops under the ridge. A shallow inset keeps
		# the low sun from drawing cascade texels across the driving line.
		# Reuse vertex buffers. Flat sectors and long shadows use the survey.
		if not lean and mesh.get_aabb().size.y > 10:
			var shade := MeshInstance3D.new()
			shade.mesh = mesh
			shade.material_override = paving
			shade.position.y = -0.65
			shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			body.add_child(shade)


static func bake(id: String, shape: HeightMapShape3D, half: float, cell: float, lean: bool) -> Resource:
	var pack := Resource.new()
	var tile := tile_size(id, lean)
	var heights := shape.map_data
	var n := shape.map_width
	var tiles: Array[ArrayMesh] = []
	pack.set_meta(&"samples", hash(heights))
	pack.set_meta(&"horizon", preload("res://scripts/world/frontier_horizon.gd").bake(half, id == "jal", lean))
	# Reuse a single index buffer for each tile. The anti-diagonal must
	# match HeightMapShape3D at every seam.
	var indices := PackedInt32Array()
	for iz in tile:
		for ix in tile:
			var a := iz * (tile + 1) + ix
			indices.append(a)
			indices.append(a + 1)
			indices.append(a + tile + 1)
			indices.append(a + 1)
			indices.append(a + tile + 2)
			indices.append(a + tile + 1)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	vertices.resize((tile + 1) * (tile + 1))
	normals.resize(vertices.size())
	var count := int((n - 1) / tile)
	for tx in count:
		for tz in count:
			var j := 0
			for iz in tile + 1:
				for ix in tile + 1:
					var x := ix + tx * tile
					var z := iz + tz * tile
					var i := z*n + x
					var dx := heights[z*n + maxi(0,x-1)] - heights[z*n + mini(n-1,x+1)]
					var dz := heights[maxi(0,z-1)*n + x] - heights[mini(n-1,z+1)*n + x]
					normals[j] = Vector3(dx, 2.0, dz).normalized()
					vertices[j] = Vector3(x * cell - half, heights[i] * cell, z * cell - half)
					j += 1
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			tiles.append(mesh)
	pack.set_meta(&"tiles", tiles)
	return pack

extends SceneTree
## Godot --headless --path . -s tools/frontier_height_cache_test.gd -- --bake
## Omit --bake for a complete check against the procedural geometry.
const ROCKS := preload("res://scripts/world/frontier_outcrops.gd")
const SURFACE := preload("res://scripts/world/frontier_surface.gd")


func _initialize() -> void:
	var failures := 0
	for id in ["wafra", "jal"]:
		var land = load("res://scripts/world/" + id + "_land.gd")
		var shape := SURFACE.survey(land.HALF, land.CELL, land.height)
		var layout := ROCKS.new().survey(MapRegistry.get_def(id), land.height)
		shape.set_meta(&"outcrops", layout)
		var path := SURFACE.CACHE % id
		if "--bake" in OS.get_cmdline_user_args():
			# Use a stable resource ID across bakes, even on a fresh checkout.
			if ResourceLoader.exists(path):
				shape.take_over_path(path)
			if ResourceSaver.save(shape, path, ResourceSaver.FLAG_COMPRESS) != OK:
				failures += 1
		var cached := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as HeightMapShape3D
		var actual := shape.map_data
		if not cached or cached.map_width != shape.map_width or cached.map_depth != shape.map_depth:
			failures += 1
			continue
		var stored := cached.map_data
		for i in actual.size():
			if absf(actual[i] - stored[i]) > 0.00001:
				printerr(id, " stale terrain at ", i, ". Run tools/frontier_height_cache_test.gd -- --bake")
				failures += 1
				break
		var rocks: Array = cached.get_meta(&"outcrops", [])
		if rocks.size() != layout.size():
			printerr("Stale outcrop count for ", id)
			failures += 1
		else:
			for i in layout.size():
				if rocks[i][0] != layout[i][0] or not rocks[i][1].is_equal_approx(layout[i][1]):
					printerr("Stale outcrop ", id, " ", i)
					failures += 1
					break
		for lean in [true, false]:
			if not _check_tiles(id, cached, land.HALF, land.CELL, lean):
				printerr("Stale terrain tiles ", id, " lean=", lean, ". Run tools/frontier_height_cache_test.gd -- --bake")
				failures += 1
		print("HEIGHT_SAMPLES ", id, " ", actual.size(), " outcrops=", rocks.size())
	print("HEIGHT_CACHE_DONE fails=", failures)
	quit(failures)


# Bake from the exact checked-in collider. Normals along a border must include
# the next tile's samples. Compare GPU-ready arrays, not just the tile counts.
func _check_tiles(id: String, shape: HeightMapShape3D, half: float, cell: float, lean: bool) -> bool:
	var path := SURFACE.TILES % [id, SURFACE.tile_size(id, lean)]
	var started := Time.get_ticks_usec()
	var pack := SURFACE.bake(id, shape, half, cell, lean)
	var generated := Time.get_ticks_usec() - started
	if "--bake" in OS.get_cmdline_user_args():
		if ResourceLoader.exists(path):
			pack.take_over_path(path)
		if ResourceSaver.save(pack, path, ResourceSaver.FLAG_COMPRESS) != OK:
			return false
	started = Time.get_ticks_usec()
	var cached := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	if not cached or cached.get_meta(&"samples", -1) != hash(shape.map_data):
		return false
	var restored := Time.get_ticks_usec() - started
	var a: Array = cached.get_meta(&"tiles", [])
	var b: Array = pack.get_meta(&"tiles")
	if a.size() != b.size() or not _matches(cached.get_meta(&"horizon"), pack.get_meta(&"horizon")):
		return false
	for i in a.size():
		if not _matches(a[i], b[i]):
			return false
	print("VISUAL_TILES ", path, " ", a.size(), " generate_us=", generated, " load_us=", restored)
	return true


func _matches(stored: ArrayMesh, built: ArrayMesh) -> bool:
	if not stored or stored.get_surface_count() != 1 or stored.surface_get_material(0):
		return false
	var a := stored.surface_get_arrays(0)
	var b := built.surface_get_arrays(0)
	if a[Mesh.ARRAY_INDEX] != b[Mesh.ARRAY_INDEX]:
		return false
	for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		if a[attr].size() != b[attr].size():
			return false
		for i in a[attr].size():
			if a[attr][i].distance_squared_to(b[attr][i]) > .00001:
				return false
	return true

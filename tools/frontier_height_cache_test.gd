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
		print("HEIGHT_SAMPLES ", id, " ", actual.size(), " outcrops=", rocks.size())
	print("HEIGHT_CACHE_DONE fails=", failures)
	quit(failures)

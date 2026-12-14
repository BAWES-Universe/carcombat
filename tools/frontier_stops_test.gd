extends SceneTree
## Verify the actual scene geometry along each through route, not only placement.
const STOPS := preload("res://scripts/world/frontier_stops.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, note: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", note)


func _check_batches() -> void:
	# The dedicated server skips dressing. Build the actual render meshes here
	# to catch broken geometry and bound cost without a graphics context.
	var workshop := preload("res://scripts/world/frontier_workshop.gd")
	for kind in workshop.WORK:
		var craft = workshop.WORK[kind].new()
		craft.build()
		var shell := int(craft.shell.indices.size() / 3)
		var trim := int(craft.fine.indices.size() / 3)
		_check(shell > 0 and shell <= 7200 and trim > 0 and trim <= 15500, "triangles " + kind)
		var path := workshop.CACHE % kind
		var layers := {&"shell": craft.shell.bake(), &"trim": craft.fine.bake()}
		if "--bake" in OS.get_cmdline_user_args():
			var pack := Resource.new()
			for key in layers:
				pack.set_meta(key, layers[key])
			if ResourceLoader.exists(path):
				pack.take_over_path(path)
			_check(ResourceSaver.save(pack, path, ResourceSaver.FLAG_COMPRESS) == OK, "save " + kind)
		var cached := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		for key in layers:
			var mesh: ArrayMesh = layers[key]
			var saved := cached.get_meta(key) as ArrayMesh if cached else null
			_check(_matches(saved, mesh), "roadside cache " + kind + "/" + str(key))
			var bounds := mesh.get_aabb()
			_check(mesh.get_surface_count() == 1 and bounds.is_finite(), "batch " + kind)
			_check(bounds.size.x < 45 and bounds.size.z < 45, "footprint " + kind)
		print("ROADSIDE ", kind, " shell=", shell, " near=", trim)


# Allow tiny platform differences in the procedural trigonometry.
func _matches(stored: ArrayMesh, built: ArrayMesh) -> bool:
	if not stored or stored.get_surface_count() != 1:
		return false
	var a := stored.surface_get_arrays(0)
	var b := built.surface_get_arrays(0)
	for attr in [Mesh.ARRAY_COLOR, Mesh.ARRAY_INDEX, Mesh.ARRAY_TEX_UV]:
		if a[attr] != b[attr]:
			return false
	for attr in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		if a[attr].size() != b[attr].size():
			return false
		for i in a[attr].size():
			if a[attr][i].distance_squared_to(b[attr][i]) > .00001:
				return false
	return true


func _run() -> void:
	_check_batches()
	for map in ["jal", "wafra"]:
		var root3d := Node3D.new()
		root.add_child(root3d)
		var arena := MapRegistry.get_def(map)
		arena.build(root3d)
		await physics_frame
		await physics_frame
		var world := root3d.get_world_3d().direct_space_state
		var stops := STOPS.JAL if map == "jal" else STOPS.WAFRA
		var count := 0
		var marked := 0
		for site in root3d.get_children():
			if not site.has_meta(&"supply_stop"):
				continue
			var stop: Array = stops[count]
			var center: Vector3 = site.position
			var loot: Dictionary = arena.pads[arena.pads.size() - stops.size() + count]
			_check(center == loot.pos and stop[3] == loot.kind, "cache at " + str(center))
			if stop[4]:
				var zone: Dictionary = arena.zones["poi_%d" % marked]
				_check(zone.pos == center and zone.name == stop[4], "atlas " + str(center))
				var expected: Vector3 = site.to_global(Vector3(0, 0, 16))
				var relay := arena.pads.any(func(p):
					return p.id.begins_with("relay_") and p.kind == "heat" and p.pos.is_equal_approx(expected))
				_check(relay, "approach " + str(center))
				marked += 1
			else:
				_check(not arena.zones.values().any(func(z): return z.type == "poi" and z.pos == center), "unmarked stop")
			for x: int in [-4, 0, 4]:
				for y: int in [1, 3]:
					var from: Vector3 = site.to_global(Vector3(x, y, -20))
					var to: Vector3 = site.to_global(Vector3(x, y, 20))
					var ray := PhysicsRayQueryParameters3D.create(from, to, 1)
					var hit := world.intersect_ray(ray)
					_check(hit.is_empty(), "%s lane %s/%s blocked by %s at %s" %
							[site.name, x, y, hit.get("collider"), hit.get("position")])
			var across := PhysicsRayQueryParameters3D.create(site.to_global(Vector3(-18, 1, 0)),
					site.to_global(Vector3(18, 1, 0)), 1)
			_check(world.intersect_ray(across).get("collider") == site, "cover at " + str(center))
			count += 1
		_check(count == stops.size() and marked == arena.zones_of_type("poi").size(), "site count")
		print("TRAIL ", map, " stops=", count, " marked=", marked)
		root3d.queue_free()
		await process_frame
	print("TRAIL_DONE fails=", failures)
	quit(failures)

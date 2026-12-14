extends SceneTree
## Optional offline bake for the terrain shaders. Export the height map and
## static skyline to a temporary folder, never into a player save.
## godot --headless --path . -s tools/frontier_survey.gd -- /tmp/survey
## python3 tools/branding/frontier_light.py /tmp/survey
const SIDE := 1536
const SPACING := 2.0

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(args[0])
	for id in ["jal", "wafra"]:
		var world := Node3D.new()
		root.add_child(world)
		var map := MapRegistry.get_def(id)
		map.build(world)
		await physics_frame
		await physics_frame
		var space := world.get_world_3d().direct_space_state
		var ground: HeightMapShape3D = world.get_node("Ground").get_child(0).shape
		var file := FileAccess.open(args[0].path_join(id + ".bin"), FileAccess.WRITE)
		file.store_buffer(ground.map_data.to_byte_array())
		var skyline := PackedFloat32Array()
		skyline.resize(SIDE * SIDE)
		skyline.fill(-50)
		var q := PhysicsRayQueryParameters3D.create(Vector3.UP, Vector3.DOWN, 1)
		q.exclude = [world.get_node("Ground").get_rid()]
		for j in SIDE:
			var z := (j - SIDE / 2) * SPACING
			for i in SIDE:
				var x := (i - SIDE / 2) * SPACING
				if x*x + z*z > map.bounds_radius * map.bounds_radius:
					continue
				q.from = Vector3(x, 185, z)
				q.to = Vector3(x, -28, z)
				var hit := space.intersect_ray(q)
				if hit:
					skyline[j*SIDE+i] = hit.position.y
		file.store_buffer(skyline.to_byte_array())
		file.close()
		world.queue_free()
		await process_frame
		print("SURVEY ", id)
	quit()

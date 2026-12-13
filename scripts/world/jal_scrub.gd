extends "res://scripts/world/wafra_green.gd"
## Reuse the Wafra meshes. No per-plant nodes and no decorative bodies in
## navigation. Trees flank the covered market walls and the water's edge.
const RIDGE := preload("res://scripts/world/jal_land.gd")


func plant(parent: Node3D, districts: Array) -> void:
	var lean := PostFX.quality() == "performance"
	_rng.seed = 254
	_height_at = RIDGE.height
	_tree = _palm_mesh()
	_grass = _scrub_mesh()
	_material.shader = preload("res://scripts/shaders/wafra_green.gdshader")
	for i in [0, 2, 4, 5, 7]:
		var d: Array = districts[i]
		for side: int in [-1, 1]:
			for end: int in [-1, 1]:
				var x := 56 if i in [0, 5, 7] else 39
				var z := 56 if i in [0, 5, 7] else 83
				var edge := 6 if i == 5 else 14
				for j in [-1, 0, 1]:
					_palm(Vector3(d[1] + (x - edge) * side, 0, d[2] + z * end + j * 9))
	for i in 70:
		var v := Vector3.BACK.rotated(Vector3.UP, _rng.randf_range(-0.95, 0.95))
		_palm(v * _rng.randf_range(1404, 1416))
	for tile in _tree_cells:
		_batch(parent, _tree_cells[tile], _tree, 470 if lean else 730, true)
	# Break up the road shoulders and fill sheltered desert hollows.
	for i in 1150 if lean else 2190:
		var q := Vector2.RIGHT.rotated(_rng.randf() * TAU) * (sqrt(_rng.randf()) * 1390)
		if i % 3 == 0:
			q = Vector2(_rng.randf_range(22, 31), _rng.randf_range(-1360, 1360)).rotated(i * PI / 2)
		var crag := absf(q.length() - 832.0)
		if minf(minf(absf(q.x), absf(q.y)), crag) < 20 or absf(absf(q.x) - absf(q.y)) < 24:
			continue
		for j in _rng.randi_range(3, 7):
			var p := Vector3(q.x + _rng.randf_range(-7, 7), 0, q.y + _rng.randf_range(-7, 7))
			_place(_scrub_cells, p, Vector3.ONE * _rng.randf_range(0.41, 1.72))
	for tile in _scrub_cells:
		_batch(parent, _scrub_cells[tile], _grass, 136 if lean else 205, false)

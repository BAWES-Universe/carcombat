extends SceneTree
## Run from the repo root with Godot 4.6.3 after --import.
## godot --headless --path . -s server/tools/bake_rival_nav.gd
## Add -- --check for a read-only drift check or -- --map=souq to bake one.
## This is a static survey. Gates use their intact collision and movable props
## stay out of the field. See server/carcombat/src/rival_nav.rs for the reader.

const OUT := "res://server/carcombat/src/nav/"
const TILE := 8
var _zero := 80
var _units := 5
var _ray := PhysicsRayQueryParameters3D.new()
var _volume := PhysicsShapeQueryParameters3D.new()
var _space: PhysicsDirectSpaceState3D
var _wafra := false
var _pitch: int
var _width: int
var _layers := PackedByteArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var only := ""
	var check := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--map="):
			only = arg.trim_prefix("--map=")
		elif arg == "--check":
			check = true
		else:
			push_error("Unknown argument " + arg)
			quit(1)
			return
	var count := 0
	var total := 0
	if not check and DirAccess.make_dir_recursive_absolute(OUT) != OK:
		push_error("Cannot create " + OUT)
		quit(1)
		return
	for def: MapDef in MapRegistry.list():
		if only != "" and def.id != only:
			continue
		var holder := Node3D.new()
		root.add_child(holder)
		MapRegistry.load_map(def.id, holder)
		await physics_frame
		await physics_frame
		_space = holder.get_world_3d().direct_space_state
		_survey(def)
		if _pitch == 4:
			_reject_spurs()
		var reached := _connect(def)
		if reached <= 0:
			push_error("No driveable cells in " + def.id)
			quit(1)
			return
		var data := _encode()
		var path := OUT + def.id + ".nav"
		if check:
			if FileAccess.get_file_as_bytes(path) != data:
				push_error("Stale rival paths for " + def.id)
				quit(1)
				return
		else:
			var file := FileAccess.open(path, FileAccess.WRITE)
			if not file or not file.store_buffer(data):
				push_error("Cannot write " + path)
				quit(1)
				return
			file.close()
		print("NAV ", def.id, " width=", _width, " reachable=", reached, " bytes=", data.size())
		holder.free()
		count += 1
		total += data.size()
	print("NAV_DONE maps=", count, " bytes=", total)
	quit(0 if count > 0 else 1)


func _survey(def: MapDef) -> void:
	_wafra = def.id == "wafra"
	_pitch = 4 if def.id in ["wafra", "jal"] else 2
	# V2 stores metres in half-metre steps from -15.5 to +111.5 on
	# frontiers. Existing two-metre surveys retain their v1 bytes.
	_zero = 32 if _pitch == 4 else 80
	_units = 2 if _pitch == 4 else 5
	_width = ceili((def.bounds_radius + _pitch) * 2 / (_pitch * TILE)) * TILE
	_layers.resize(_width * _width * 2)
	_layers.fill(0)
	_ray.collision_mask = 1
	_volume.collision_mask = 1
	var shape := SphereShape3D.new()
	shape.radius = 1.85 if _pitch == 4 else 1.4
	_volume.shape = shape
	for iz in _width:
		for ix in _width:
			var x := (ix - (_width >> 1)) * _pitch
			var z := (iz - (_width >> 1)) * _pitch
			if Vector2(x, z).length() > def.bounds_radius - 2.5:
				continue
			var index := (iz * _width + ix) * 2
			_ray.to = Vector3(x, def.kill_floor_y + 0.4, z)
			# Stay below Safat's glazed canopy to find both its roads.
			_ray.from = Vector3(x, 120 if _pitch == 4 else 15, z)
			var top := _space.intersect_ray(_ray)
			if top.is_empty():
				continue
			_layers[index] = _road(top)
			# Probe again below viaducts, rooftops and the enclosed arena's
			# ceiling. Wafra's causeways run at datum over 9 m dry channels.
			var y: float = top.position.y
			if y > 3.0 or (_pitch == 4 and absf(y) < 0.2 and abs(x) < 300):
				_ray.from = Vector3(x, y - 2.1 if _pitch == 4 else minf(2.0, y - 1.8), z)
				var under := _space.intersect_ray(_ray)
				if not under.is_empty() and under.position.y < y - 3.0:
					_layers[index + 1] = _road(under)


func _road(hit: Dictionary) -> int:
	if hit.normal.y < 0.82:
		return 0
	# A 4 m sample sees the flat tops of Wafra's 2.4 m pallets and pump
	# plinths as reachable from the road (the climb limit is 2.51 m).
	# Interpolation then creates ramps in thin air beside the prop.
	# Preserve the underpass survey and only admit real decks above it.
	if _wafra:
		var body: CollisionObject3D = hit.collider
		if body.name != &"Ground" and not body.has_meta(&"rival_road"):
			var owner := body.shape_owner_get_owner(body.shape_find_owner(hit.shape))
			if not owner.has_meta(&"rival_road"):
				return 0
	var p: Vector3 = hit.position
	var value := roundi(p.y * _units) + _zero
	if value <= 0 or value > 255:
		return 0
	# Inflate narrow piers and railings to reserve a car's width. Start
	# above the tyre patch so rising ramps still pass the clearance test.
	_volume.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (_volume.shape.radius + 0.4))
	return value if _space.intersect_shape(_volume, 1).is_empty() else 0


func _connect(def: MapDef) -> int:
	# Reject roofs without ramps, disconnected scenery and the tops of
	# wall colliders. Only survey components reachable from actual starts.
	var visited := PackedByteArray()
	visited.resize(_layers.size())
	var queue := PackedInt32Array()
	for spawn in def.spawns:
		var p: Vector3 = spawn.pos
		var i := ((_width >> 1) + roundi(p.z / _pitch)) * _width + (_width >> 1) + roundi(p.x / _pitch)
		for k in [i * 2, i * 2 + 1]:
			if _layers[k] and not visited[k] and absf(_layers[k] - _zero - (p.y - 1.2) * _units) <= 1.4 * _units:
				visited[k] = 1
				queue.append(k)
	var first := 0
	var steps := PackedInt32Array([-2, 2, -2 * _width, 2 * _width])
	# Adjacent samples must be connected by a drivable grade. Keep
	# the frontier limit in sync with RISE in nav_field.rs.
	var climb := 6 if _pitch == 2 else 5
	while first < queue.size():
		var cell := queue[first]
		first += 1
		for step in steps:
			var next := (cell & ~1) + step
			for k in range(next, next + 2):
				if not visited[k] and _layers[k] and absi(_layers[k] - _layers[cell]) <= climb:
					visited[k] = 1
					queue.append(k)
	for i in range(0, _layers.size(), 2):
		var a := _layers[i] if visited[i] else 0
		var b := _layers[i + 1] if visited[i + 1] else 0
		_layers[i] = b if b else a
		_layers[i + 1] = a if b else 0
	return queue.size()


func _reject_spurs() -> void:
	# Four-metre samples can form a thin chain across a cliff lip. A car
	# straddling that chain may have no road below either wheel. Above the
	# built decks, require one continuous 2x2 terrain patch to turn on.
	var stride := _width * 2
	var cut := PackedInt32Array()
	var rise := 5
	var above_decks := _zero + 16 * _units
	for i in range(stride + 2, _layers.size() - stride - 2, 2):
		var h := _layers[i]
		if h < above_decks or _layers[i + 1]:
			continue
		var support := false
		for side in [-2, 2]:
			var a := _layers[i + side]
			if absi(a - h) > rise:
				continue
			for step in [-stride, stride]:
				var b := _layers[i + step]
				var c := _layers[i + side + step]
				if absi(b - h) <= rise and absi(c - a) <= rise and absi(c - b) <= rise:
					support = true
					break
			if support:
				break
		if not support:
			cut.append(i)
	for i in cut:
		_layers[i] = 0


func _encode() -> PackedByteArray:
	# A direct tile directory. Flat 8 x 8 blocks cost two bytes each.
	# A second plane is stored only for tiles with stacked roads.
	var n := _width >> 3
	var data := PackedByteArray()
	var header := 6 if _pitch == 4 else 4
	data.resize(header + n * n * 2)
	data.encode_u16(0, _width)
	data[2] = _pitch
	data[3] = 2 if _pitch == 4 else 1
	if _pitch == 4:
		data[4] = _zero
		data[5] = _units
	var blocks := 0
	for tz in n:
		for tx in n:
			var tile := PackedByteArray()
			tile.resize(TILE * TILE * 2)
			for dz in TILE:
				for dx in TILE:
					var i := ((tz * TILE + dz) * _width + tx * TILE + dx) * 2
					tile[dz * TILE + dx] = _layers[i]
					tile[TILE * TILE + dz * TILE + dx] = _layers[i + 1]
			var dual := tile.slice(TILE * TILE).count(0) != TILE * TILE
			var tag := blocks
			if not dual and tile.slice(0, TILE * TILE).count(tile[0]) == TILE * TILE:
				tag = 0x8000 | tile[0]
			else:
				if dual:
					tag |= 0x4000
				else:
					tile.resize(TILE * TILE)
				blocks += 2 if dual else 1
				data.append_array(tile)
			data.encode_u16(header + (tz * n + tx) * 2, tag)
	assert(blocks < 0x4000)
	return data

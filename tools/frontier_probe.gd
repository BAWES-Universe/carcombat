extends RefCounted
## Online frontier smoke test only. Sample *server* poses in a fixed time window,
## then raycast against the independent playable map in each game process.
## No per-tick physics queries or reliance on a second copy of the server grid.
const RULES := preload("res://scripts/game/storm_rules.gd")
const OPEN_USEC := 1_000_000  # Allow both clients to see the Live transition.
const CLOSE_USEC := 60_000_000

var _start: int
var _arena: MapDef
var _samples := {}
var _origin := {}
var _exclude: Array[RID] = []
var _mounts: Array[Vector3] = []
var _check: Callable


func on_grid(game, drivers: Array, check: Callable) -> void:
	_arena = game.map
	_check = check
	for ray in game.player.car._wheels:
		_mounts.append(ray.position)
	for c in game.combatants:
		_exclude.append(c.car.get_rid())
	var grid := {}
	for spot in _arena.spawns_in():
		grid[spot.id] = spot.pos
	var valid := grid.size() >= drivers.size()
	for d in drivers:
		var car = game.session.car_state(d.id)
		var pos := Vector3(car.x, car.y, car.z)
		valid = valid and grid.has(d.spawn_id) and pos.distance_to(grid[d.spawn_id]) < 0.05
		grid.erase(d.spawn_id)
		if NetSession.is_bot(d):
			_samples[d.id] = []
			_origin[d.id] = RULES.flat(pos)
	_check.call(valid, "all 32 distinct server spawn ids and 3D positions agree with the client grid")
	var pads := {}
	for row in game.session.client.db.pickup_pad.find_by_match_id(game.session.match_id):
		pads[row.pad_id] = row
	valid = pads.size() == _arena.pads.size()
	for p in _arena.pads:
		var row = pads.get(p.id)
		valid = valid and row != null and row.kind == p.kind and p.pos.distance_to(Vector3(row.x, row.y, row.z)) < 0.05
	_check.call(valid, "%d pickup ids, kinds and 3D positions agree with server" % pads.size())


func begin(session: NetSession, live_start: int) -> void:
	_start = live_start
	session.car_row.connect(_record)


func _record(row: CarcombatCarState) -> void:
	var usec := row.updated_at - _start
	if usec >= OPEN_USEC and usec < CLOSE_USEC and _samples.has(row.mp_id):
		_samples[row.mp_id].append([usec, Vector3(row.x, row.y, row.z), Quaternion(row.qx, row.qy, row.qz, row.qw)])


func _supply(storm) -> void:
	var seen := {}
	var valid: bool = storm._runs.size() == RULES.WINDOWS.size()
	for i in storm._runs.size():
		var id: String = storm._runs[i]
		var p := _arena.pad(id)
		var radius := _arena.bounds_radius * RULES.fraction(RULES.WINDOWS[i].y, true)
		var eye := RULES.eye(storm._seed(), _arena.bounds_radius, radius, _arena.id)
		valid = valid and not seen.has(id) and not p.is_empty() and RULES.flat(p.pos).distance_to(eye) < radius
		seen[id] = true
	_check.call(valid, "distinct live supply targets inside the moving eye through each window")


# One centre ray can land on the steep face of a triangle while the car
# straddles its crest. Check real wheel mounts against the pose's heading
# before calling that sample unsupported. Keep the raw miss count too.
func _straddling(space: PhysicsDirectSpaceState3D, query: PhysicsRayQueryParameters3D,
		pos: Vector3, heading: Quaternion) -> bool:
	var supported := 0
	for offset in _mounts:
		var mount := pos + heading.normalized() * offset
		query.from = mount + Vector3.UP * 0.7
		query.to = mount + Vector3.DOWN * 2.2
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and hit.normal.y >= 0.7:
			supported += 1
	return supported >= 2


# Run on a physics frame. A short vertical probe catches floating or buried
# cars while allowing suspension, ramp lips and low ceilings under bridges.
func verify(space: PhysicsDirectSpaceState3D, storm) -> String:
	_supply(storm)
	var query := PhysicsRayQueryParameters3D.new()
	query.collision_mask = 1
	query.exclude = _exclude
	var districts := _arena.zones_of_type("district")
	var visited := {}
	var stops := _arena.zones_of_type("poi")
	var reached := {}
	var heights := Vector2(INF, -INF)
	var count := 0
	var unsupported := 0
	var center_misses := 0
	var longest_gap := 0.0
	var travelled := 0.0
	var moving := 0
	var traces := []
	var ids := _samples.keys()
	ids.sort()
	for id in ids:
		var trace: Array = _samples[id]
		traces.append([id, trace])
		var last := Vector3.INF
		var furthest := 0.0
		var gap_start := -1
		for sample in trace:
			var pos: Vector3 = sample[1]
			count += 1
			if last.is_finite():
				travelled += pos.distance_to(last)
			last = pos
			heights.x = minf(heights.x, pos.y)
			heights.y = maxf(heights.y, pos.y)
			var flat := RULES.flat(pos)
			furthest = maxf(furthest, flat.distance_to(_origin[id]))
			for d in districts:
				if flat.distance_squared_to(RULES.flat(d.pos)) <= d.radius * d.radius:
					visited[d.id] = true
			for stop in stops:
				if flat.distance_squared_to(RULES.flat(stop.pos)) <= stop.radius * stop.radius:
					reached[stop.name] = true
			query.from = pos + Vector3.UP * 0.7
			query.to = pos + Vector3.DOWN * 2.2
			var hit := space.intersect_ray(query)
			var missed: bool = hit.is_empty() or hit.normal.y < 0.7
			if missed:
				center_misses += 1
			if missed and not _straddling(space, query, pos, sample[2]):
				unsupported += 1
				if gap_start == -1:
					gap_start = sample[0]
				var gap: float = (sample[0] - gap_start) * 1e-6
				if gap >= 1.0 and longest_gap < 1.0:
					print("FRONTIER_GAP mp=", id, " at=", pos, " time_s=", sample[0] * 1e-6,
							" ground=", hit.get("position"), " normal=", hit.get("normal"))
				longest_gap = maxf(longest_gap, gap)
			else:
				gap_start = -1
		if furthest > 20:
			moving += 1
	_check.call(moving == ids.size() and visited.size() > 0, "every bot drove over 20 m and the field entered districts")
	_check.call(count > 100 * ids.size() and unsupported < count * 0.01 and longest_gap < 1.0,
		"over 99% of server samples on driveable ground, no sustained cliff crossings")
	# Encode exact float positions, ordered by seat then server tick. Include
	# all supply ids so an out-of-sync contest on either client fails too.
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([storm._runs, traces]))
	var signature := digest.finish().hex_encode()
	print("FRONTIER_TRACE map=", _arena.id, " samples=", count, " center_misses=", center_misses, " unsupported=", unsupported,
		" longest_gap_s=", longest_gap, " moved=", moving, " path_m=", roundi(travelled),
		" altitude_m=", heights, " districts=", visited.size(), "/", districts.size(),
		" stops=", reached.keys(), " supply=", storm._runs, " digest=", signature)
	return signature

extends RefCounted
## Same map-relative path and clock as the server. All distances are horizontal:
## driving up to the roof can't take you out of the eye.
const DURATION := 150.0
const TIMES := [0.0, 20.0, 50.0, 65.0, 95.0, 105.0, 138.0, DURATION]
const RADII := [1.0, 1.0, 0.67, 0.67, 0.36, 0.36, 0.08, 0.0]
const FRONTIER_DURATION := 420.0
const FRONTIER_TIMES := [0.0, 60.0, 130.0, 165.0, 245.0, 275.0, 340.0, 355.0, 400.0, FRONTIER_DURATION]
const FRONTIER_RADII := [1.0, 1.0, 0.72, 0.72, 0.42, 0.42, 0.19, 0.19, 0.045, 0.0]
const WIND := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]


static func duration(frontier: bool) -> float:
	return FRONTIER_DURATION if frontier else DURATION


static func stage(age: float, frontier := false) -> int:
	var times := FRONTIER_TIMES if frontier else TIMES
	for i in range(1, times.size() - 1):
		if age < times[i]:
			return i - 1
	return times.size() - 2


static func fraction(age: float, frontier := false) -> float:
	var i := stage(age, frontier)
	var times := FRONTIER_TIMES if frontier else TIMES
	var radii := FRONTIER_RADII if frontier else RADII
	var t := clampf(inverse_lerp(times[i], times[i + 1], age), 0.0, 1.0)
	return lerpf(radii[i], radii[i + 1], t)


static func is_frontier(id: String) -> bool:
	return id in ["wafra", "jal"]


static func eye(seed_value: int, outer: float, current: float, id := "") -> Vector2:
	if id == "wafra" and seed_value & 4:
		# Keep the four causeway finishes. Other winds hook into one of
		# the four stops around the market. Tangent speed stays under 1.
		var stop: Array = preload("res://scripts/world/frontier_stops.gd").WAFRA[seed_value & 3]
		var finish := Vector2(stop[0], stop[1])
		var turn := 0.32 if (seed_value & 8) == 0 else -0.32
		return finish * ((outer - current) / outer) + finish.orthogonal().normalized() * minf(current, outer - current) * turn
	if id == "jal":
		var direction := Vector2.RIGHT.rotated((seed_value & 7) * PI / 4.0)
		var turn := 0.44 if (seed_value & 8) == 0 else -0.44
		var bend := minf(current, outer - current) * turn
		return direction * ((outer - current) * (832.0 / 1400.0)) + Vector2(-direction.y, direction.x) * bend
	return WIND[seed_value & 3] * (outer - current) * 0.25


# Four one-claim supply runs. Rank pads by integer index in export order so
# standings, network latency and the current pad cooldown cannot reroll loot.
const WINDOWS := [Vector2(28, 78), Vector2(100, 160), Vector2(180, 240), Vector2(270, 320)]


static func run_index(age: float) -> int:
	for i in WINDOWS.size():
		if age >= WINDOWS[i].x and age < WINDOWS[i].y:
			return i
	return -1


static func supplies(arena: MapDef, seed_value: int) -> Array[String]:
	var picks: Array[String] = []
	var later := Vector2.INF
	if not is_frontier(arena.id):
		return picks
	# Reserve late pads first, since the last pocket has the fewest choices.
	for phase in range(WINDOWS.size() - 1, -1, -1):
		var safe := arena.bounds_radius * fraction(WINDOWS[phase].y, true)
		var focus := eye(seed_value, arena.bounds_radius, safe, arena.id)
		var score := -1
		var selected := ""
		var location := Vector2.INF
		for i in arena.pads.size():
			var pad: Dictionary = arena.pads[i]
			if pad.kind != "heat" or pad.id in picks:
				continue
			if roundi(flat(pad.pos).distance_to(focus)) + 40 > roundi(safe):
				continue
			# Alternate roadside relays with the main supply lanes. Avoid
			# starter caches and repeating the same fight at the next stop.
			# Bonuses are soft: a safe fallback always beats no objective.
			var rank := (((i + 1) * 1543 + phase * 2345) ^ ((seed_value & 65535) * 13007)) % 8191
			if i >= 32:
				rank += 32768
			if (phase % 2 == 0) == pad.id.begins_with("relay_"):
				rank += 16384
			if flat(pad.pos).distance_squared_to(later) >= 240 * 240:
				rank += 8192
			if rank > score:
				selected = pad.id
				location = flat(pad.pos)
				score = rank
		later = location
		picks.push_front(selected)
	return picks


static func damage(age: float, frontier := false) -> float:
	if frontier:
		if age < 165.0:
			return 2.0
		return 5.0 if age < 275.0 else (10.0 if age < 355.0 else 20.0)
	return 5.0 if age < 65.0 else (10.0 if age < 105.0 else 20.0)


static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


static func strongest_first(a, b) -> bool:
	if a.health != b.health:
		return a.health > b.health
	if a.kills != b.kills:
		return a.kills > b.kills
	return a.net_id < b.net_id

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


static func eye(seed_value: int, outer: float, current: float) -> Vector2:
	return WIND[seed_value & 3] * (outer - current) * 0.25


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

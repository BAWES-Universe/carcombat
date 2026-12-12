extends RefCounted
## Same map-relative path and clock as the server. All distances are horizontal:
## driving up to the roof can't take you out of the eye.
const DURATION := 150.0
const TIMES := [0.0, 20.0, 50.0, 65.0, 95.0, 105.0, 138.0, DURATION]
const RADII := [1.0, 1.0, 0.67, 0.67, 0.36, 0.36, 0.08, 0.0]
const WIND := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]


static func stage(age: float) -> int:
	for i in range(1, TIMES.size() - 1):
		if age < TIMES[i]:
			return i - 1
	return TIMES.size() - 2


static func fraction(age: float) -> float:
	var i := stage(age)
	var t := clampf(inverse_lerp(TIMES[i], TIMES[i + 1], age), 0.0, 1.0)
	return lerpf(RADII[i], RADII[i + 1], t)


static func eye(seed_value: int, outer: float, current: float) -> Vector2:
	return WIND[seed_value & 3] * (outer - current) * 0.25


static func damage(age: float) -> float:
	return 5.0 if age < 65.0 else (10.0 if age < 105.0 else 20.0)


static func flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)


static func strongest_first(a, b) -> bool:
	if a.health != b.health:
		return a.health > b.health
	if a.kills != b.kills:
		return a.kills > b.kills
	return a.net_id < b.net_id

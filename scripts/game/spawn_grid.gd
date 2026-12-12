extends RefCounted
## The first driver gets a seeded start. Everyone else gets the most space
## still available. Choose facing only after all positions have been assigned.
const CONE := 0.898794  # cos(26 degrees)
const SIGHT := 150.0
const SAFE_GAP := 12.0


static func spread(points: Array[Vector3], count: int) -> Array[Vector3]:
	var pool := points.duplicate()
	MatchRng.shuffle(pool)
	var chosen: Array[Vector3] = []
	while not pool.is_empty() and chosen.size() < count:
		var index := 0
		var score := -1.0
		for i in pool.size():
			var gap := INF
			for other in chosen:
				gap = minf(gap, pool[i].distance_squared_to(other))
			if gap > score:
				score = gap
				index = i
		chosen.append(pool.pop_at(index))
	return chosen


static func facing(p: Vector3, threats: Array[Vector3], side: float,
		space: PhysicsDirectSpaceState3D = null, ignore: RigidBody3D = null) -> Transform3D:
	var radial := Vector3(p.x, 0, p.z).normalized()
	if radial.is_zero_approx():
		radial = Vector3.FORWARD
	var preferred := -radial.rotated(Vector3.UP, side * deg_to_rad(65))
	var best := -INF
	var result := Basis.IDENTITY
	var bearings: Array[Vector3] = []
	for target in threats:
		var offset := target - p
		offset.y = 0
		if offset.length_squared() <= SIGHT * SIGHT and not offset.is_zero_approx():
			bearings.append(offset.normalized())
	for i in 32:
		var dir := preferred.rotated(Vector3.UP, TAU * i / 32.0)
		var danger := -1.0
		for bearing in bearings:
			danger = maxf(danger, bearing.dot(dir))
		var score := preferred.dot(dir) - maxf(0, dir.dot(radial)) * 3.0 - maxf(danger, 0) * 0.4
		if danger > CONE:
			score -= 100.0 + (danger - CONE) * 400.0
		if score <= best:
			continue
		if space:
			var nose := p + Vector3.UP * 0.3
			var q := PhysicsRayQueryParameters3D.create(nose, nose + dir * 13.0, 1)
			if ignore:
				q.exclude = [ignore.get_rid()]
			if not space.intersect_ray(q).is_empty():
				score -= 4.0
		if score > best:
			best = score
			result = Basis.looking_at(dir, Vector3.UP)
	# A narrow safe sector may lie between samples on a dense grid.
	if best < -50.0 and not bearings.is_empty():
		var angles: Array[float] = []
		for b in bearings:
			angles.append(atan2(b.z, b.x))
		angles.sort()
		var gap := 0.0
		for j in angles.size():
			var end := angles[j + 1] if j + 1 < angles.size() else angles[0] + TAU
			if end - angles[j] > gap:
				gap = end - angles[j]
				var mid := angles[j] + gap * 0.5
				result = Basis.looking_at(Vector3(cos(mid), 0, sin(mid)), Vector3.UP)
	return Transform3D(result, p)


static func in_sights(p: Vector3, enemy, space: PhysicsDirectSpaceState3D) -> bool:
	var delta: Vector3 = p - enemy.global_position
	if delta.length_squared() > SIGHT * SIGHT or delta.normalized().dot(-enemy.global_basis.z) < CONE:
		return false
	var start: Vector3 = enemy.global_position + Vector3.UP * 0.55
	var q := PhysicsRayQueryParameters3D.create(start, p + Vector3.UP * 0.55, 1)
	q.exclude = [enemy.get_rid()]
	return space.intersect_ray(q).is_empty()

extends CarInput
class_name StrikerInput

## Same drive frames as a human. The better placed teammate challenges while the other
## hangs back on the line from ball to home. Approach from behind to avoid own goals.
var ball: HeatBall
var mate: CarController
var home: Vector3
var target: Vector3
var _stalled := 0.0
var _reverse := 0.0
var _jump := 0.0
var _anchor := Vector3.INF
var _stuck := 0.0


func reset() -> void:
	_anchor = Vector3.INF
	_stalled = 0
	_stuck = 0
	_reverse = 0
	_jump = 0


func _cost(car: CarController, p: Vector3) -> float:
	var d := p - car.global_position
	return (
		d.length()
		+ 9.0 * car.global_basis.z.dot(d.normalized())
		+ (14.0 if d.dot((target - home).normalized()) < -2 else 0.0)
	)


func drive(car) -> Dictionary:
	var dt: float = car.get_physics_process_delta_time()
	var p := ball.global_position
	var pos: Vector3 = car.global_position
	var d := p.distance_to(pos)
	var next := p + ball.linear_velocity * clampf((d - 4.0) / 41.0, 0, 0.74)
	next.x = clampf(next.x, -34, 34)
	next.z = clampf(next.z, -57, 57)
	var attack := _cost(car, p) <= _cost(mate, p) + 1.0 or p.distance_to(home) < 23
	var aim: Vector3
	if attack:
		var line := (target - next).normalized()
		var offset := clampf((d - 5.0) * 0.52, 0, 9)
		aim = next - line * offset
		if (next - pos).dot(line) < -3 and d > 7:
			aim.x += 8.0 if pos.x >= next.x else -8.0
	else:
		aim = home.lerp(next, 0.38)
		aim.x *= 0.6
	aim.x = clampf(aim.x, -36, 36)
	aim.z = clampf(aim.z, -57, 57)
	if absf(pos.z) > 58:
		aim.x = 0
		aim.z = signf(pos.z) * 39
	var delta := aim - pos
	delta.y = 0
	var fwd: Vector3 = -car.global_basis.z
	fwd.y = 0
	var err := fwd.signed_angle_to(delta, Vector3.UP)
	var dist := delta.length()
	var speed: float = car.forward_speed
	if pos.distance_to(_anchor) > 3.5 or dist < 6:
		_anchor = pos
		_stuck = 0.0
	_stuck += dt
	if _stuck > 4.0:
		# A wedged bot can jump clear without teleporting through another player.
		_stuck = 0.0
		_jump = 0.22
		_reverse = 1.4
	var throttle := 1.0
	if not attack and dist < 6:
		throttle = 0.0
	elif (absf(err) > 0.86 or (not attack and dist < 16)) and speed > 15:
		throttle = -0.7
	_stalled = _stalled + dt if throttle > 0 and absf(speed) < 3.0 else 0.0
	if _stalled > 0.55 and _reverse <= 0:
		_reverse = 1.15
		_stalled = 0.0
	_reverse -= dt
	_jump -= dt
	if attack and d < 10 and p.y > 3.4 and p.y < 7.5 and absf(err) < 0.45 and _jump < -1.0:
		_jump = 0.17
	if _reverse > 0:
		return {"throttle": -1.0, "steer": -signf(err), "jump": _jump > 0}
	return {
		"throttle": throttle,
		"steer": clampf(err * 2.0, -1, 1),
		"nitro": attack and absf(err) < 0.24 and d > 12 and not car.airborne,
		"handbrake": absf(err) > 1.3 and speed > 9,
		"jump": _jump > 0.0
	}

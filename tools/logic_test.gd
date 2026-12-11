extends SceneTree
# Headless feel test: drives the car with deterministic input and asserts numbers.
# Usage: godot --headless --path . -s tools/logic_test.gd
# Exit code = number of failed assertions.

var _car = null
var _scene = null
var _phase := 0
var _t := 0.0
var _frames := 0
var _fails := 0
var _top_speed := 0.0
var _speed_at_3s := 0.0
var _heat_after_drift := 0.0
var _heat_after_coast := 0.0
var _drift_frames := 0
var _yaw_start := 0.0
var _start_pos := Vector3.ZERO
var _max_y := 0.0
var _air_frames := 0
## Open sand far from the junkyard, so speed and steering tests never crash into props.
const OPEN_FIELD := Vector3(-160.0, 1.2, 160.0)


func _initialize() -> void:
	# Compare tick rates: godot --headless --path . -s tools/logic_test.gd -- --tick120
	if "--tick120" in OS.get_cmdline_user_args():
		Engine.physics_ticks_per_second = 120
		print("TEST_TICK 120")
	var packed: PackedScene = load("res://main.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	print("TEST_START")


func _process(delta: float) -> bool:
	_frames += 1
	if _frames > 4400:
		print("TEST_FAIL watchdog: phases never finished")
		quit(99)
		return true

	if _car == null:
		_car = _scene.get_node_or_null("Car") if _scene else null
		if _car == null:
			return false
		_car.use_override = true
		# Phases 1-3 measure the car itself, so run them on empty sand; only the ramp phase
		# uses the spawn lane. Otherwise the test drives into the arena it is meant to ignore.
		_start_pos = OPEN_FIELD
		_car.global_transform = Transform3D(Basis.IDENTITY, OPEN_FIELD)
		_car.linear_velocity = Vector3.ZERO
		_car.angular_velocity = Vector3.ZERO
		_car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false}
		print("TEST_CAR_FOUND frame=", _frames)
		return false

	_t += delta
	if _phase < 7:
		_top_speed = maxf(_top_speed, _car.speed_kmh)

	if _phase == 0 and _t >= 3.0:
		_speed_at_3s = _car.speed_kmh
		print("PHASE_ACCEL 0-3s speed_kmh=", "%.1f" % _speed_at_3s, " top=", "%.1f" % _top_speed)
		_check("reaches 90 km/h in 3.0 s", _speed_at_3s >= 90.0)
		_phase = 1
		_t = 0.0
		_drift_frames = 0
		_yaw_start = _car.global_rotation.y
		_car.override_in = {"throttle": 1.0, "steer": 1.0, "handbrake": true}

	elif _phase == 1:
		if _car.drifting:
			_drift_frames += 1
		if _t >= 1.5:
			_heat_after_drift = _car.heat
			var yaw_delta: float = absf(angle_difference(_yaw_start, _car.global_rotation.y))
			print("PHASE_DRIFT heat=", "%.1f" % _heat_after_drift, " slip=", "%.1f" % _car.slip,
				" drift_frames=", _drift_frames, " yaw_deg=", "%.1f" % rad_to_deg(yaw_delta),
				" speed_kmh=", "%.1f" % _car.speed_kmh)
			_check("handbrake drift gains heat (>5)", _heat_after_drift > 5.0)
			_check("car yaws when steering (>15 deg)", rad_to_deg(yaw_delta) > 15.0)
			_check("drift state registered", _drift_frames > 5)
			_phase = 2
			_t = 0.0
			_car.override_in = {"throttle": 0.0, "steer": 0.0, "handbrake": false}

	elif _phase == 2 and _t >= 2.5:
		_heat_after_coast = _car.heat
		print("PHASE_COAST heat=", "%.1f" % _heat_after_coast, " (drift peak ", "%.1f" % _heat_after_drift, ") speed_kmh=", "%.1f" % _car.speed_kmh)
		_check("heat decays when not drifting", _heat_after_coast < _heat_after_drift)
		_phase = 3
		_t = 0.0
		# Reset to a clean launch so the top-speed run is not polluted by the slide.
		_car.global_transform = Transform3D(Basis.IDENTITY, _start_pos)
		_car.linear_velocity = Vector3.ZERO
		_car.angular_velocity = Vector3.ZERO
		_car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false}

	elif _phase == 3:
		if _frames % 60 == 0:
			print("  dbg t=", "%.1f" % _t, " kmh=", "%.1f" % _car.speed_kmh, " grounded=", _car.grounded_wheels,
				" slip=", "%.1f" % _car.slip, " air=", _car.airborne, " heat=", "%.1f" % _car.heat,
				" vfwd=", "%.1f" % _car.forward_speed, " pitch=", "%.1f" % rad_to_deg(_car.global_rotation.x),
				" eng=", int(_car.last_engine_force))
	if _phase == 3 and _t >= 8.0:
		var top: float = _car.speed_kmh
		var upright: float = _car.global_transform.basis.y.dot(Vector3.UP)
		print("PHASE_TOP speed_kmh=", "%.1f" % top, " upright=", "%.2f" % upright)
		_check("top speed 140-200 km/h", top > 140.0 and top < 200.0)
		_check("car stays upright", upright > 0.7)
		_phase = 4
		_t = 0.0
		_car.global_transform = Transform3D(Basis.IDENTITY, OPEN_FIELD)
		_car.linear_velocity = Vector3.ZERO
		_car.angular_velocity = Vector3.ZERO
		_car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false}
		return false

	elif _phase == 4 and _t >= 1.2:
		# Steering response: how fast the car actually rotates at ~60 km/h (open sand).
		_car.global_transform = Transform3D(Basis.IDENTITY, OPEN_FIELD)
		_car.linear_velocity = Vector3.ZERO
		_car.angular_velocity = Vector3.ZERO
		_yaw_start = _car.global_rotation.y
		_t = 0.0
		_phase = 5
		_car.override_in = {"throttle": 0.55, "steer": 1.0, "handbrake": false}
		return false

	elif _phase == 5 and _t >= 2.0:
		var yaw_deg: float = rad_to_deg(absf(angle_difference(_yaw_start, _car.global_rotation.y)))
		print("PHASE_TURN speed_kmh=", "%.1f" % _car.speed_kmh, " yaw_in_2s_deg=", "%.0f" % yaw_deg,
			" slip=", "%.1f" % _car.slip)
		_check("steering response: >80 deg yaw in 2 s at ~60 km/h", yaw_deg > 80.0)
		# Ramp launch: straight run into the kicker at z=-52.
		_phase = 6
		_t = 0.0
		_max_y = 0.0
		_air_frames = 0
		_car.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, -12.0))   # arena v2: Crown at the origin
		_car.linear_velocity = Vector3.ZERO
		_car.angular_velocity = Vector3.ZERO
		_car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false}
		return false

	elif _phase == 6:
		_max_y = maxf(_max_y, _car.global_position.y)
		if _car.airborne:
			_air_frames += 1
		if _t >= 6.0:
			print("PHASE_RAMP max_y=", "%.2f" % _max_y, " air_seconds=", "%.2f" % (_air_frames / 60.0),
				" speed_kmh=", "%.1f" % _car.speed_kmh)
			_check("ramp launches the car (peak height > 1.2 m)", _max_y > 1.2)
			_check("real airtime off the ramp (> 0.25 s)", _air_frames > 15)
			# Nitro (#8): same 3 s launch on open sand, full Heat, boost held.
			_phase = 7
			_t = 0.0
			_car.global_transform = Transform3D(Basis.IDENTITY, OPEN_FIELD)
			_car.linear_velocity = Vector3.ZERO
			_car.angular_velocity = Vector3.ZERO
			_car.heat = _car.heat_max
			_car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false, "nitro": true}
			return false

	elif _phase == 7 and _t >= 3.0:
		var boosted: float = _car.speed_kmh
		print("PHASE_NITRO 0-3s speed_kmh=", "%.1f" % boosted, " (no nitro ", "%.1f" % _speed_at_3s,
			") heat_left=", "%.1f" % _car.heat)
		_check("nitro at full Heat measurably accelerates the car (+8 km/h at 3 s)", boosted > _speed_at_3s + 8.0)
		_check("nitro burns Heat", _car.heat < _car.heat_max - 30.0)
		print("TEST_DONE fails=", _fails, " top_speed_kmh=", "%.1f" % _top_speed)
		quit(_fails)
		return true

	return false


func _check(label: String, ok: bool) -> void:
	if ok:
		print("  PASS ", label)
	else:
		print("  FAIL ", label)
		_fails += 1
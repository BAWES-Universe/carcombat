extends SceneTree
# Rocket League-style handling assertions (#34). Drives the car with deterministic input on open sand.
# Usage: godot --headless --path . -s tools/handling_test.gd     Exit code = number of failures.

const OPEN := Vector3(-160.0, 1.2, 160.0)
var _scene
var _car
var _fails := 0
var _phase := -1
var _t := 0.0
var _ticks := 0
var _m := {}          # per-phase measurements
var _r := {}          # results, printed at the end
var _base_y := 0.0


func _initialize() -> void:
	_scene = load("res://main.tscn").instantiate()
	root.add_child(_scene)
	print("HANDLING_START")


func _place(pos: Vector3, basis := Basis.IDENTITY, vel := Vector3.ZERO) -> void:
	_car.global_transform = Transform3D(basis, pos)
	_car.linear_velocity = vel
	_car.angular_velocity = Vector3.ZERO
	_car.heat = 0.0
	_car.jumped = false
	_car.has_flip = false
	_car.dodging = false
	_car.jumps_done = 0


func _in(d: Dictionary) -> void:
	var base := {"throttle": 0.0, "steer": 0.0, "handbrake": false, "nitro": false, "jump": false, "pitch": 0.0, "roll": 0.0}
	base.merge(d, true)
	_car.override_in = base


func _next(p: int) -> void:
	_phase = p
	_t = 0.0
	_ticks = 0
	_m = {}


func _physics_process(delta: float) -> bool:
	if _car == null:
		_car = _scene.get_node_or_null("Car")
		if _car == null:
			return false
		_car.use_override = true
		_car.handling.auto_recover_s = 99.0   # measure the mechanics, not the teleport fallback
		_next(0)
		_place(OPEN)
		_in({"throttle": 1.0})
		return false
	_t += delta
	_ticks += 1
	if _ticks > 60 * 30:
		_check("phase %d finished (watchdog)" % _phase, false)
		return _finish()
	var c = _car
	var up_dot: float = c.global_transform.basis.y.dot(Vector3.UP)
	match _phase:
		0:  # top speed + 0-100
			if c.speed_kmh >= 100.0 and not _m.has("t100"):
				_m["t100"] = _t
			if _t >= 8.0:
				_r["zero_to_100_s"] = _m.get("t100", 99.0)
				_r["top_kmh"] = c.speed_kmh
				_check("0-100 km/h under 2.5 s (RL-punchy)", _r["zero_to_100_s"] < 2.5)
				_check("drive top speed 145-165 km/h", c.speed_kmh > 145.0 and c.speed_kmh < 165.0)
				_next(1)
				_place(OPEN)
				c.heat = 90.0
				_in({"throttle": 1.0, "nitro": true})
		1:  # boost consumption over 1 s
			if _t >= 1.0:
				_r["boost_heat_per_s"] = 90.0 - c.heat
				_check("boost burns ~33 Heat/s (RL 33.3)", absf(_r["boost_heat_per_s"] - 33.3) < 3.0)
				_next(2)
		2:  # supersonic: keep the tank topped up
			c.heat = 90.0
			_m["max"] = maxf(_m.get("max", 0.0), c.speed_kmh)
			if _t >= 7.0:
				_r["boost_top_kmh"] = _m["max"]
				var cap: float = c.max_speed * c.nitro_speed_mult * 3.6
				_check("boost top speed > 200 km/h (supersonic)", _m["max"] > 200.0)
				_check("boost top speed capped (<= cap + 3)", _m["max"] <= cap + 3.0)
				_check("supersonic flag set at full boost", c.supersonic)
				_next(3)
				_place(OPEN, Basis.IDENTITY, Vector3(0, 0, -30.0))
				_in({"throttle": 1.0, "steer": 1.0})
		3:  # turning radius at speed
			if _t > 0.6 and _t <= 1.4:
				var hv := Vector3(c.linear_velocity.x, 0, c.linear_velocity.z).length()
				var yaw: float = absf(c.angular_velocity.y)
				_m["r"] = _m.get("r", 0.0) + hv / maxf(yaw, 0.01)
				_m["v"] = _m.get("v", 0.0) + hv
				_m["n"] = _m.get("n", 0) + 1
			if _t >= 1.4:
				var r: float = _m["r"] / _m["n"]
				var v: float = _m["v"] / _m["n"]
				var model: float = 1.0 / c.curvature(v)
				_r["turn_radius_m"] = r
				_r["turn_speed_kmh"] = v * 3.6
				_r["turn_radius_rl_model_m"] = model
				_check("turn radius at speed follows the RL curve (0.75-1.5x model)", r > model * 0.75 and r < model * 1.5)
				_next(4)
				_place(OPEN, Basis.IDENTITY, Vector3(0, 0, -7.0))
				_in({"throttle": 0.3, "steer": 1.0})
		4:  # low-speed radius must be tighter than high-speed
			if _t > 0.5 and _t <= 1.0:
				var hv := Vector3(c.linear_velocity.x, 0, c.linear_velocity.z).length()
				_m["r"] = _m.get("r", 0.0) + hv / maxf(absf(c.angular_velocity.y), 0.01)
				_m["n"] = _m.get("n", 0) + 1
			if _t >= 1.0:
				_r["turn_radius_low_m"] = _m["r"] / _m["n"]
				_r["turn_low_speed_kmh"] = Vector3(c.linear_velocity.x, 0, c.linear_velocity.z).length() * 3.6
				_check("tighter turns at low speed", _r["turn_radius_low_m"] < _r["turn_radius_m"] * 0.75)
				_next(5)
				_place(OPEN)
				_in({})
		5:  # full jump (hold)
			if _t < 0.5:
				_base_y = c.global_position.y
				return false
			_in({"jump": _t < 0.8})
			_m["max"] = maxf(_m.get("max", 0.0), c.global_position.y - _base_y)
			if _t >= 2.5:
				_r["jump_full_m"] = _m["max"]
				_check("full jump 2.0-3.6 m", _m["max"] > 2.0 and _m["max"] < 3.6)
				_next(6)
				_place(OPEN)
				_in({})
		6:  # tap jump
			if _t < 0.5:
				_base_y = c.global_position.y
				return false
			_in({"jump": _ticks == 31})
			_m["max"] = maxf(_m.get("max", 0.0), c.global_position.y - _base_y)
			if _t >= 2.0:
				_r["jump_tap_m"] = _m["max"]
				_check("tap jump lower than held jump (hold-for-height)", _m["max"] < _r["jump_full_m"] * 0.7 and _m["max"] > 0.3)
				_next(7)
				_place(OPEN)
				_in({})
		7:  # double jump: hold 0.2 s, release, jump again at 0.3 s
			if _t < 0.5:
				_base_y = c.global_position.y
				return false
			var tj := _t - 0.5
			_in({"jump": tj < 0.22 or (tj > 0.3 and tj < 0.4)})
			_m["max"] = maxf(_m.get("max", 0.0), c.global_position.y - _base_y)
			if _t >= 3.5:
				_r["jump_double_m"] = _m["max"]
				_check("double jump > 1.5x single", _m["max"] > _r["jump_full_m"] * 1.5)
				_check("double jump used both jumps", c.jumps_done == 2 or c.jumped == false)
				_next(8)
				_place(OPEN, Basis.IDENTITY, Vector3(0, 0, -15.0))
				_in({"throttle": 1.0})
		8:  # forward dodge
			if _t < 0.4:
				return false
			var tj := _t - 0.4
			var fwd: Vector3 = -c.global_transform.basis.z
			if tj < 0.05:
				_m["v0"] = Vector3(c.linear_velocity.x, 0, c.linear_velocity.z).length()
			_in({"jump": tj < 0.05 or (tj > 0.15 and tj < 0.2), "pitch": 1.0 if tj > 0.1 else 0.0})
			if tj > 0.25 and not _m.has("v1"):
				_m["v1"] = Vector3(c.linear_velocity.x, 0, c.linear_velocity.z).length()
				_m["spin"] = c.angular_velocity.length()
				_m["dodging"] = c.dodging
			if _t >= 3.4:
				_r["dodge_speed_gain_ms"] = _m["v1"] - _m["v0"]
				_r["dodge_spin_rad_s"] = _m["spin"]
				_check("forward dodge adds >= 10 m/s forward", _r["dodge_speed_gain_ms"] >= 10.0)
				_check("dodge flips the car (spin > 4 rad/s)", _m["dodging"] and _m["spin"] > 4.0)
				_r["dodge_landed_upright"] = up_dot
				_check("lands back on its wheels after a front flip", up_dot > 0.85)
				_next(9)
				_place(OPEN + Vector3(0, 2.4, 0), Basis(Vector3.FORWARD, deg_to_rad(60.0)))
				_in({})
		9:  # auto-land from a 60 degree tilt
			if _t >= 2.0:
				_r["autoland_upright"] = up_dot
				_check("auto-lands on its wheels from 60 deg tilt", up_dot > 0.95 and c.grounded_wheels >= 3)
				_next(10)
				_place(OPEN + Vector3(0, 0.3, 0), Basis(Vector3.FORWARD, PI))
				_in({})
		10:  # turtle: one tap of jump rights the car
			_in({"jump": _t > 1.0 and _t < 1.05})
			if _t >= 1.0 and not _m.has("before"):
				_m["before"] = up_dot
			if _t >= 2.6:
				_r["turtle_before"] = _m["before"]
				_r["turtle_after"] = up_dot
				_check("car was on its roof", _m["before"] < -0.5)
				_check("one-tap recovery lands it upright within 1.6 s", up_dot > 0.9 and c.recoveries >= 1)
				_next(11)
				_place(OPEN + Vector3(0, 40.0, 0))
				_in({"handbrake": true, "steer": 1.0})
		11:  # free air roll rate
			if _t > 0.6 and _t < 1.0:
				var w: Vector3 = c.global_transform.basis.transposed() * c.angular_velocity
				_m["roll"] = maxf(_m.get("roll", 0.0), w.z)
				_m["leak"] = maxf(_m.get("leak", 0.0), Vector2(w.x, w.y).length())
			if _t >= 1.0:
				_r["air_roll_rad_s"] = _m["roll"]
				_check("air roll spins at ~5.5 rad/s (RL cap)", _m["roll"] > 4.5 and _m["roll"] < 5.6)
				_check("air roll stays on the roll axis", _m["leak"] < 0.5)
				_next(12)
				_place(OPEN + Vector3(0, 40.0, 0))
				_in({"pitch": 1.0})
		12:  # pitch accel
			if _t >= 0.2 and not _m.has("p"):
				var w: Vector3 = c.global_transform.basis.transposed() * c.angular_velocity
				_m["p"] = -w.x / _t
			if _t >= 0.3:
				_r["air_pitch_accel"] = _m["p"]
				_check("air pitch accel ~12.5 rad/s^2 (nose down on forward)", _m["p"] > 10.0 and _m["p"] < 14.0)
				return _finish()
	return false


func _finish() -> bool:
	var keys := _r.keys()
	keys.sort()
	for k in keys:
		var val = _r[k]
		print("HANDLING_RESULT ", k, "=", ("%.2f" % val) if (val is float) else str(val))
	print("HANDLING_DONE fails=", _fails)
	quit(_fails)
	return true


func _check(label: String, ok: bool) -> void:
	print(("  PASS " if ok else "  FAIL ") + label)
	if not ok:
		_fails += 1

extends SceneTree
# Isolates what caps top speed: runs the car with several parameter sets and reports
# the speed reached after a fixed drive. Usage: godot --headless --path . -s tools/accel_probe.gd

var _car = null
var _scene = null
var _frames := 0
var _cfg := 0
var _t := 0.0
var _results: Array[String] = []
var _spawn := Vector3.ZERO

const CONFIGS := [
	{"name": "baseline", "drag": 0.85, "accel": 23500.0, "mass": 1250.0, "max_speed": 46.0},
	{"name": "drag0", "drag": 0.0, "accel": 23500.0, "mass": 1250.0, "max_speed": 46.0},
	{"name": "accel2x", "drag": 0.85, "accel": 47000.0, "mass": 1250.0, "max_speed": 46.0},
	{"name": "mass_half", "drag": 0.85, "accel": 23500.0, "mass": 625.0, "max_speed": 46.0},
	{"name": "max_speed_90", "drag": 0.85, "accel": 23500.0, "mass": 1250.0, "max_speed": 90.0},
]

func _initialize() -> void:
	var packed: PackedScene = load("res://main.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)

func _apply_cfg(i: int) -> void:
	var c: Dictionary = CONFIGS[i]
	_car.drag_coeff = c["drag"]
	_car.accel_force = c["accel"]
	_car.mass = c["mass"]
	_car.max_speed = c["max_speed"]
	_car.linear_velocity = Vector3.ZERO
	_car.angular_velocity = Vector3.ZERO
	_car.global_transform = Transform3D(Basis.IDENTITY, _spawn)
	_car.heat = 0.0
	_car.use_override = true
	_car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false}
	_t = 0.0

func _process(delta: float) -> bool:
	_frames += 1
	if _frames > 5000:
		quit(9)
		return true
	if _car == null:
		_car = _scene.get_node_or_null("Car") if _scene else null
		if _car == null:
			return false
		_spawn = _car.global_position
		_car.contact_monitor = true
		_car.max_contacts_reported = 4
		_apply_cfg(0)
		return false

	_t += delta
	if int(_t * 2) != int((_t - delta) * 2):
		print("  dbg t=", "%.1f" % _t, " kmh=", "%.1f" % _car.speed_kmh,
			" phys=", _car.dbg_phys_count, " f_applied=", int(_car.dbg_force.length()),
			" f_fwd=", int(_car.dbg_force.dot(-_car.global_transform.basis.z)),
			" y=", "%.2f" % _car.global_position.y, " contact=", _car.get_contact_count() if _car.contact_monitor else -1)
	if _t >= 6.0:
		var c: Dictionary = CONFIGS[_cfg]
		var line := "%s -> %.1f km/h (v_fwd=%.1f, eng=%d)" % [c["name"], _car.speed_kmh, _car.forward_speed, int(_car.last_engine_force)]
		print("CFG ", line)
		_results.append(line)
		_cfg += 1
		if _cfg >= CONFIGS.size():
			print("PROBE_DONE")
			for r in _results:
				print("  ", r)
			quit(0)
			return true
		_apply_cfg(_cfg)
	return false
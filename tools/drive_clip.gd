extends SceneTree
# Scripted Rocket League-style handling showcase (#34): drift, jump + front flip, boosted aerial with
# air roll, landing, side dodge, powerslide. Deterministic input, physics-time driven.
#   xvfb-run -a -s "-screen 0 1280x720x24" godot --path . --rendering-method gl_compatibility \
#     --rendering-driver opengl3 --write-movie /tmp/drive.avi --fixed-fps 30 -s tools/drive_clip.gd
# Add `-- start=x,z,yaw_deg` to move the start point.

const DURATION := 24.0
var _scene
var _car
var _t := 0.0
var _start := Transform3D(Basis(Vector3.UP, deg_to_rad(-90.0)), Vector3(-160.0, 1.2, 160.0))


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("start="):
			var p := a.substr(6).split(",")
			_start = Transform3D(Basis(Vector3.UP, deg_to_rad(float(p[2]))), Vector3(float(p[0]), 1.2, float(p[1])))
	_scene = load("res://main.tscn").instantiate()
	root.add_child(_scene)
	print("DRIVE_CLIP_START")


func _in(d: Dictionary) -> void:
	var base := {"throttle": 0.0, "steer": 0.0, "handbrake": false, "nitro": false, "jump": false, "pitch": 0.0, "roll": 0.0}
	base.merge(d, true)
	_car.override_in = base


## What a player does after an aerial: roll and pitch the wheels back under the car.
func _orient() -> Dictionary:
	var b: Basis = _car.global_transform.basis
	var roll := 1.0 if b.y.y < 0.0 else -clampf(b.x.y * 3.0, -1.0, 1.0)
	return {"throttle": 1.0, "roll": roll, "pitch": clampf(-b.z.y * 3.0, -1.0, 1.0)}


func _physics_process(delta: float) -> bool:
	if _car == null:
		_car = _scene.get_node_or_null("Car")
		if _car == null:
			return false
		_car.use_override = true
		_car.global_transform = _start
		return false
	_t += delta
	_car.heat = maxf(_car.heat, 60.0)    # showcase: never run dry of boost
	var t := _t
	if t < 2.2:
		_in({"throttle": 1.0})
	elif t < 4.0:
		_in({"throttle": 1.0, "steer": 1.0, "handbrake": true})          # powerslide drift
	elif t < 5.2:
		_in({"throttle": 1.0, "steer": -0.2})
	elif t < 5.3:
		_in({"throttle": 1.0, "jump": true})                            # jump ...
	elif t < 5.45:
		_in({"throttle": 1.0})
	elif t < 5.52:
		_in({"throttle": 1.0, "jump": true, "pitch": 1.0})             # ... front flip
	elif t < 7.4:
		_in({"throttle": 1.0, "pitch": 1.0 if t < 6.0 else 0.0})
	elif t < 8.6:
		_in({"throttle": 1.0, "nitro": true})
	elif t < 8.82:
		_in({"throttle": 1.0, "nitro": true, "jump": true})             # aerial: full jump ...
	elif t < 8.9:
		_in({"nitro": true})
	elif t < 8.96:
		_in({"nitro": true, "jump": true})                              # ... double jump ...
	elif t < 9.25:
		_in({"nitro": true, "pitch": -1.0})                             # ... nose up ...
	elif t < 10.9:
		_in({"nitro": true, "roll": 1.0})                               # ... boosted air roll
	elif t < 13.0:
		_in(_orient() if _car.airborne else {"throttle": 1.0})         # air-roll back level, land
	elif t < 13.1:
		_in({"throttle": 1.0, "jump": true})
	elif t < 13.25:
		_in({"throttle": 1.0})
	elif t < 13.32:
		_in({"throttle": 1.0, "jump": true, "steer": -1.0})            # side dodge
	elif t < 15.5:
		_in({"throttle": 1.0})
	elif t < 17.3:
		_in({"throttle": 1.0, "steer": -1.0, "handbrake": true})       # drift the other way
	elif t < 18.3:
		_in({"throttle": 1.0, "nitro": true})
	elif t < 18.5:
		_in({"throttle": 1.0, "jump": true})                            # double jump + air roll spin
	elif t < 18.7:
		_in({"throttle": 1.0})
	elif t < 18.78:
		_in({"jump": true})
	elif t < 19.9:
		_in({"handbrake": true, "steer": 1.0})
	else:
		_in({"throttle": 1.0, "steer": 0.4})
	if int(_t * 60.0) % 30 == 0:
		print("DRIVE t=%.1f kmh=%.0f y=%.1f up=%.2f air=%s dodge=%s jumps=%d" % [_t, _car.speed_kmh,
			_car.global_position.y, _car.global_transform.basis.y.dot(Vector3.UP), _car.airborne, _car.dodging, _car.jumps_done])
	if _t >= DURATION:
		print("DRIVE_CLIP_DONE")
		quit(0)
		return true
	return false

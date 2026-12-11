extends Node3D

## Engine + tyre audio for one CarController (player or AI). Read-only on the car.
## Engine: three crossfaded loops (idle / off-throttle / on-throttle) pitched by a fake 5-speed
## gearbox so you hear upshifts as you accelerate. Tyres: squeal on hard ground, gravel scrub on
## sand, both scaled by lateral slip.

var car

const GEARS := [0.0, 34.0, 62.0, 92.0, 122.0, 999.0]   # km/h shift points
const RPM_IDLE := 900.0
const RPM_LOW := 1900.0
const RPM_HIGH := 6400.0

var rpm := RPM_IDLE
var gear := 1
var _load := 0.0
var _idle: AudioStreamPlayer3D
var _low: AudioStreamPlayer3D
var _high: AudioStreamPlayer3D
var _squeal: AudioStreamPlayer3D
var _gravel: AudioStreamPlayer3D


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		set_process(false)   # tests: no audio device, no players to leak at quit()
		return
	AudioDirector.ensure_buses()
	_idle = _player("engine_idle", "Engine")
	_low = _player("engine_low", "Engine")
	_high = _player("engine_high", "Engine")
	_squeal = _player("tire_squeal", "SFX")
	_gravel = _player("tire_gravel", "SFX")
	position = Vector3(0.0, 0.2, -0.8)


func _player(id: String, bus: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = AudioDirector.load_stream(id, true)
	p.bus = bus
	p.unit_size = 10.0
	p.max_distance = 160.0
	p.volume_db = -80.0
	p.autoplay = p.stream != null
	add_child(p)
	return p


static func rpm_for(speed_kmh: float, throttle: float, airborne: bool) -> Array:
	## Returns [rpm, gear] for a speed. Pure function so tests can check the gearbox.
	var g := 1
	while g < GEARS.size() - 1 and speed_kmh > GEARS[g]:
		g += 1
	var lo: float = GEARS[g - 1]
	var hi: float = GEARS[g] if g < GEARS.size() - 1 else 160.0
	var t := clampf((speed_kmh - lo) / maxf(hi - lo, 1.0), 0.0, 1.0)
	var r := lerpf(RPM_LOW if g > 1 else RPM_IDLE, RPM_HIGH, t)
	if airborne or speed_kmh < 4.0:
		r = lerpf(RPM_IDLE, RPM_HIGH * 0.85, clampf(throttle, 0.0, 1.0))
	return [r, g]


func _process(delta: float) -> void:
	if car == null:
		return
	var thr: float = maxf(car.throttle, 0.0)
	var res := rpm_for(absf(car.forward_speed) * 3.6, thr, car.airborne)
	var target: float = res[0]
	gear = res[1]
	# revs fall fast on upshift, climb at engine speed
	rpm = lerpf(rpm, target, 1.0 - exp(-(10.0 if target < rpm else 6.0) * delta))
	_load = lerpf(_load, thr, 1.0 - exp(-8.0 * delta))

	var idle_w := clampf(1.0 - (rpm - RPM_IDLE) / 900.0, 0.0, 1.0)
	var run_w := 1.0 - idle_w
	_mix(_idle, idle_w * 0.9, rpm / 1000.0)
	_mix(_low, run_w * (1.0 - _load * 0.75), rpm / 2000.0)
	_mix(_high, run_w * (0.25 + _load * 0.85), rpm / 2000.0)

	var slip: float = car.slip
	var grounded: bool = car.grounded_wheels > 0
	var amt := clampf((slip - 2.5) / 8.0, 0.0, 1.0) if grounded and absf(car.forward_speed) > 3.0 else 0.0
	var sand := _on_sand()
	_mix(_squeal, amt * (0.35 if sand else 1.0), 0.9 + amt * 0.2)
	_mix(_gravel, amt * (1.0 if sand else 0.25), 0.8 + clampf(car.speed_kmh / 120.0, 0.0, 0.5))


func _on_sand() -> bool:
	var rays: Array = car._wheels
	if rays.size() > 2 and rays[2].is_colliding():
		var c = rays[2].get_collider()
		return c != null and String(c.name) == "Ground"
	return true


func _mix(p: AudioStreamPlayer3D, linear: float, pitch: float) -> void:
	if p.stream == null:
		return
	p.volume_db = linear_to_db(maxf(linear, 0.0001))
	p.pitch_scale = clampf(pitch, 0.3, 4.0)
	if linear > 0.001 and not p.playing:
		p.play()

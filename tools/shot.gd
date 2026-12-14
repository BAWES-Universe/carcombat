extends SceneTree
# Capture one frame to res://shot.png and report fps.
# Usage: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
#          --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/shot.gd
# WARNING: do not add --headless; the dummy renderer cannot read the viewport texture.
#
# Control is TIME-based, not frame-based: under software rendering the capture loop runs at
# ~20 fps while physics runs at 60 Hz, so counting frames drove the car 4x too far and the
# screenshots kept missing the arena.

var _elapsed := 0.0
var _t0 := 0
var _shot := false
var _car = null
var _scene = null

const T_DRIVE := 1.8
const T_SHOT := 3.0

func _initialize() -> void:
	print("PROBE_START adapter=", RenderingServer.get_video_adapter_name())
	var packed: PackedScene = load("res://main.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)
	_t0 = Time.get_ticks_msec()

func _process(delta: float) -> bool:
	if _shot:
		return false  # Let the audio mixer release the final scene.
	_elapsed += delta
	if _car == null and _scene:
		_car = _scene.get_node_or_null("Car")
		if _car:
			_car.use_override = true

	var dev = _scene.get_node_or_null("DevOverlay") if _scene else null
	if dev and "--dev" in OS.get_cmdline_user_args():
		dev.set_visible_panel(true)
	if _car:
		if _elapsed < T_DRIVE:
			_car.override_in = {"throttle": 1.0, "steer": 0.0, "handbrake": false}
		else:
			_car.override_in = {"throttle": 0.8, "steer": 0.85, "handbrake": true}

	if not _shot and _elapsed >= T_SHOT:
		_shot = true
		var img: Image = root.get_texture().get_image()
		if img == null:
			print("PROBE_FAIL no image - renderer is dummy, drop --headless")
		else:
			img.save_png("res://shot.png")
			print("PROBE_SHOT res://shot.png ", img.get_width(), "x", img.get_height())
		if _car:
			print("PROBE_CAR speed_kmh=", "%.1f" % _car.speed_kmh, " heat=", "%.1f" % _car.heat,
				" pos=", _car.global_position, " drifting=", _car.drifting,
				" slip=", "%.1f" % _car.slip, " grounded=", _car.grounded_wheels,
				" steer=", _car.steer, " hb=", _car.handbrake, " thr=", _car.throttle,
				" air=", _car.airborne)
		var dt: float = (Time.get_ticks_msec() - _t0) / 1000.0
		print("PROBE_SECONDS ", "%.2f" % dt)
		preload("res://scripts/audio/audio_shutdown.gd").request(self, _scene)
	return false

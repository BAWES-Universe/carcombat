extends SceneTree

## Run with --headless --fixed-fps 60 -s tools/afterburn_test.gd
## Real physics and both split viewports; no persistence or input injection.
const EXHAUST := preload("res://scripts/fx/afterburn.gd")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("AFTERBURN: " + what)


func _run() -> void:
	MatchMenu.launch(self, {"mode": "clash", "map": "junkyard", "seed": 44, "countdown": 0.0})
	await scene_changed
	await _frames(3)
	var g = current_scene.game
	# This fixed-step FX test can finish before the real-time kickoff sound.
	# Stop it here so the audio thread can retire playback during the test.
	g.hud._voice.stop()
	var car: CarController = g.seats[0].car
	var cam = g.cameras[0]
	var other = g.cameras[1]
	var fx := car.get_node_or_null("TireFX/Afterburn") as EXHAUST
	if not fx:
		# Dedicated headless runs normally skip the renderer's mesh.
		fx = EXHAUST.new()
		fx.setup(car)
		car.add_child(fx)
	UserSettings.reduced_motion = false
	car.use_override = true
	car.override_in = {"throttle": 1.0}
	await _frames(20)
	car.add_heat(45.0)
	await _frames(2)
	_check(fx.visible and fx._charge > 0.0 and fx._boost == 0.0, "Heat collection flashes without firing the jets")
	car.override_in.nitro = true
	await _frames(9)
	_check(car.nitro_active and fx._boost > 0.99, "active boost reaches full plume")
	_check(cam.fov > cam.fov_base + 3.0 and cam.fov <= cam.fov_max, "bounded ignition kick")
	_check(cam._wake.visible and not other._wake.visible, "only the boosting seat shows streaks")
	_check(cam._wake.get_viewport() != other._wake.get_viewport(), "independent effect layers")
	_check(fx.mesh.get_surface_count() == 1 and fx._centres.size() == EXHAUST.COUNT, "bounded mesh and trail")
	UserSettings.reduced_motion = true
	cam.add_shake(1.0)
	await _frames(6)
	_check(not cam._wake.visible and cam.shake == 0.0, "reduced motion stops lines and shake")
	_check(cam.fov < cam.fov_base + 1.0 and fx._boost > 0.99, "reduced motion keeps world jets")
	# A respawn must not stretch the last trail across the map.
	car.position += Vector3.UP * 12.0
	await _frames(3)
	for p in fx._centres:
		_check(p.distance_to(car.global_position) < 5.0, "trail resets after a teleport")
	car.override_in.nitro = false
	await _frames(30)
	_check(not fx.visible, "coasting below boost speed has no FX draw")
	unload_current_scene()
	await process_frame
	print("AFTERBURN_DONE failures=", failures)
	quit(failures)

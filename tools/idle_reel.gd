extends SceneTree
## Matched stereo engine check. No music. Fixed wheel telemetry,
## two other cars parked under the same listener, then a pass.
## --fixed-fps 60 --resolution 128x72 --write-movie /tmp/idle.avi -s tools/idle_reel.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var drivers: Array[CarController] = []
	for i in 3:
		var car := CarController.new()
		car.freeze = true
		car.use_override = true
		car.name = "Car" if i == 0 else "Traffic%d" % i
		car.position = [Vector3.ZERO, Vector3(5, 0, 4), Vector3(-9, 0, -1)][i]
		stage.add_child(car)
		car.set_physics_process(false)
		car.input_enabled = true
		car.grounded_wheels = 4
		drivers.append(car)
	var camera := Camera3D.new()
	camera.position = Vector3(0, 2, 7)
	stage.add_child(camera)
	var mixer := AudioDirector.new()
	stage.add_child(mixer)
	mixer._dice.seed = 965
	mixer._allocate()
	for frame in 60 * 12:
		await physics_frame
		var t := frame / 60.0
		var p := drivers[0]
		p.throttle = 1.0 if t >= 4 and t < 7.5 else 0.0
		p.speed_kmh = 158.5 * clampf(minf((t - 4.0) / 3.5, (10.0 - t) / 2.5), 0.0, 1.0)
		p.forward_speed = p.speed_kmh / 3.6
		if t >= 6:
			drivers[1].throttle = 1.0
			drivers[1].forward_speed = minf(42, 20 * (t - 6))
			drivers[1].position.z -= drivers[1].forward_speed / 60.0
		if frame in [187, 412, 697]:
			var local = p.get_node("CarAudio")
			print("MIX ", frame, " idle=", local._layers[0].volume_linear,
				" moving=", local._layers[2].volume_linear, " traffic=", drivers[2].get_node("CarAudio")._pass_by.playing)
	stage.queue_free()
	await process_frame
	quit()

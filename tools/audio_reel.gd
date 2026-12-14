extends SceneTree
## Reproducible stereo comparison. Feed identical telemetry and combat events to
## the real game mixer, with the listener 7 m behind the local car. No DSP in post.
## godot --fixed-fps 60 --resolution 128x72 --write-movie /tmp/mix.avi -s tools/audio_reel.gd

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var stage := Node3D.new()
	root.add_child(stage)
	var car := CarController.new()
	car.freeze = true
	car.use_override = true
	car.name = "Car"
	stage.add_child(car)
	car.set_physics_process(false)
	car.input_enabled = true
	car.grounded_wheels = 4
	var cam := Camera3D.new()
	cam.position = Vector3(0, 2.0, 7)
	stage.add_child(cam)
	var ad := AudioDirector.new()
	stage.add_child(ad)
	ad._dice.seed = 965
	ad._allocate()
	if not ad._enabled:
		quit(1)
		return
	var muzzle := Vector3(0, .5, -1.7)
	var rival := Vector3(5, 0, -9)
	AudioDirector.start_music()
	ad._music.stop()
	for frame in 60 * 22:
		await physics_frame
		var t := frame / 60.0
		car.throttle = 1.0 if t >= 1.0 and t < 8.0 else 0.0
		car.speed_kmh = 158.5 * minf(clampf((t - 1.0) / 3.5, 0, 1), clampf((11.0 - t) / 3.0, 0, 1))
		car.forward_speed = car.speed_kmh / 3.6
		car.slip = 9.0 if t >= 5 and t < 6 else 0.0
		car.nitro_active = t >= 6.2 and t < 7.6
		if frame >= 510 and frame < 648:
			if frame % 6 == 0:
				AudioDirector.play_mg(muzzle, car)
			if frame % 6 == 4:
				AudioDirector.play_bullet_hit(rival)
				AudioDirector.play_confirm(car, 2)
		match frame:
			690: AudioDirector.play_impact(muzzle, .86)
			750: AudioDirector.play_rocket(muzzle)
			785: AudioDirector.play_explosion(rival, false)
			855: AudioDirector.play_sfx("homing_launch", muzzle)
			893: AudioDirector.play_explosion(rival, true)
			984: AudioDirector.play_sfx("napalm_launch", muzzle)
			1018: AudioDirector.play_sfx("napalm", rival)
			1040, 1070, 1100:
				if ad.has_method("play_burn_tick"):
					ad.call("play_burn_tick", car, false)
			1140: AudioDirector.play_selector(car, "rack_power")
			1170: AudioDirector.play_selector(car, "rack_freeze")
			1200:
				if ad.has_method("play_signature_ready"):
					ad.call("play_signature_ready", car)
				else:
					AudioDirector.play_selector(car, "armed")
	stage.queue_free()
	await process_frame
	quit()

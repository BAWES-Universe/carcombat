extends RefCounted
## AudioServer retires stopped playbacks on the mixer thread. Two physics
## frames can elapse before a single mix, especially in --fixed-fps probes.
## Only run on exit. Normal map switches keep the audio driver running.
const DEADLINE_US := 400000


static func request(tree: SceneTree, scene: Node = null) -> void:
	if tree.has_meta(&"exiting"):
		return
	tree.set_meta(&"exiting", true)
	tree.paused = true
	await release(tree, scene if scene else tree.current_scene)
	tree.quit()


static func release(tree: SceneTree, scene: Node) -> void:
	if scene:
		scene.queue_free()
	# Allow deferred deletion of players, then observe a fresh mix. We need
	# another frame for AudioServer's main-thread cleanup after that mix.
	await tree.process_frame
	await tree.process_frame
	var stopped := Time.get_ticks_usec()
	while Time.get_ticks_usec() - stopped < DEADLINE_US:
		var last_mix := Time.get_ticks_usec() - int(AudioServer.get_time_since_last_mix() * 1000000)
		if last_mix > stopped:
			break
		await tree.process_frame
	# A disconnected / sleeping device must never block quit indefinitely.
	await tree.process_frame
	await tree.process_frame

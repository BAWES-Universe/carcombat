extends RefCounted
## Identical camera and viewport geometry across the local combat,
## survival and time trial playlists. Both seats see a single world.
const CHASE := preload("res://scripts/camera/chase_camera.gd")


static func chase(game: GameMode, seat: int, car: CarController) -> CHASE:
	var panel := SubViewportContainer.new()
	panel.stretch = true
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_right = 1.0
	panel.anchor_top = seat * 0.5
	panel.anchor_bottom = panel.anchor_top + 0.5
	game.add_child(panel)
	var view := SubViewport.new()
	view.world_3d = game.main.get_world_3d()
	view.scaling_3d_scale = game.get_viewport().scaling_3d_scale
	view.audio_listener_enable_3d = seat == 0
	panel.add_child(view)
	var camera := CHASE.new()
	camera.target = car
	camera.seat_controls = car.input_source
	camera.fov_base = 52.0
	camera.fov_max = 63.0
	camera.distance = 9.0
	view.add_child(camera)
	var mode := PostFX.quality()
	PostFX.seat(camera, view.world_3d.environment, mode)
	if game.map.id in ["wafra", "jal"]:
		# The root and HUD stay native. Each half only pays for the mesh
		# detail it can resolve, with headroom for the second sight line.
		view.mesh_lod_threshold = 2.0 if mode == "performance" else 1.25
		if mode == "performance":
			view.scaling_3d_scale = 0.80
	camera.snap_to_target()
	camera.current = true
	# WHEN_VISIBLE is gated on last frame's container draw. On the very
	# first frame that would leave the HUD over two flat clear colours.
	if DisplayServer.get_name() != "headless":
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		RenderingServer.frame_post_draw.connect(
			view.set.bind(&"render_target_update_mode", SubViewport.UPDATE_WHEN_VISIBLE), Object.CONNECT_ONE_SHOT)
	return camera


static func hit_feedback(game, info: Dictionary, victim) -> void:
	if game.state != GameMode.PLAYING or info.get("amount", 0) <= 0:
		return
	if info.get("weapon") == "NAPALM":
		game.hud.on_burn(info)
	var i: int = game.seats.find(victim)
	if i >= 0:
		game.cameras[i].add_shake(0.08 if info.get("weapon") == "MG" else 0.24)
		game.hud.damage[i] = 0.3
	var source: int = game.seats.find(info.get("attacker"))
	if source >= 0:
		game.hud.confirm[source] = 0.15
		game.hud.on_hit_dealt(source, victim, info)


static func shake_nearby(game, pos: Vector3, scale: float) -> void:
	# Shake by seat distance. Never slow down the other player's physics.
	for camera in game.cameras:
		var dist: float = pos.distance_to(camera.global_position)
		camera.add_shake(clampf(1.0 - dist / 36, 0, 1) * scale * 0.5)

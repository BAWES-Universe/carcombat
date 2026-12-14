extends SceneTree
## Matched camera fixture for Majlis (593a365) and this branch. Import each
## project first, then use the SAME absolute script path with either --path.
## godot --path . --fixed-fps 24 --resolution 1280x720 --disable-render-loop
##   -s /absolute/path/to/tools/spectate_capture.gd -- --out=/tmp/look --quality=performance
## ffmpeg -framerate 24 -i /tmp/look/frame-%03d.jpg -pix_fmt yuv420p /tmp/look.mp4
## Append --stills for samples. Or replace --disable-render-loop with
## --write-movie /tmp/look.avi and append --movie after -- to get game sound.
## --headless runs the same fixture without images. All runs write lens.csv.
##
## Two simulated seats. The lower car is knocked out in Clash and given
## six seconds before respawn, long enough to test a contested container,
## cycle to a second bot and try High Cam. Majlis has no split offline
## Crown or Clash cycling, so drive its real Crown switch_view directly
## on those frames. No camera positioning or extra scenery in this rig.
const STORM := preload("res://scripts/game/crown_storm.gd")
const SAMPLES := [19, 40, 52, 67, 96, 112, 143, 163]


func _initialize() -> void:
	_run.call_deferred()


func _button(which: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 1
	event.button_index = which
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _stage(game) -> void:
	var positions := [Vector3(29, 0.66, 8), Vector3(36, 0.66, 23), Vector3(41, 0.66, 5), Vector3(47.27, 0.66, 33.10)]
	var yaw := [-149.0, -133.0, -170.0, 61.0]
	for i in 4:
		var c: Combatant = game.combatants[i]
		var brain := c.car.get_node_or_null("Brain")
		if brain:
			brain.enabled = false
		c.car.use_override = true
		c.shield = 0.0
		c.car.angular_velocity = Vector3.ZERO
		c.car.linear_velocity = Vector3.ZERO
		c.car.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(yaw[i])), positions[i])
	for camera in game.cameras:
		var controls: SeatInput = camera.seat_controls
		controls._pair = SeatInput.allocate([0, 1], [0, 1])
		controls._using_keyboard = false
		camera.snap_to_target()
	game.seats[1].respawn_delay = 6.0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var path := ""
	for arg in args:
		if arg.begins_with("--out="):
			path = arg.trim_prefix("--out=")
	if path.is_empty() or DirAccess.make_dir_recursive_absolute(path) != OK:
		push_error("Pass -- --out=/absolute/output/directory")
		quit(2)
		return
	var samples := FileAccess.open(path.path_join("lens.csv"), FileAccess.WRITE)
	if not samples:
		quit(2)
		return
	samples.store_line("frame,subject,distance_m,fov")
	var frames := DisplayServer.get_name() != "headless" and "--movie" not in args
	var world = load("res://main.tscn").instantiate()
	world.game_options = {"mode": "clash", "map": "junkyard", "seats": "duel", "garage_ids": ["hero", "police"],
		"bots": 2, "countdown": 0.0, "seed": 965, "autostart": true, "career": false, "hitstop": false, "devices": [0, 1]}
	root.add_child(world)
	current_scene = world
	var game = world.game
	var storm := STORM.new(game)
	game.flow.tick(22.0)
	_stage(game)
	var view: Camera3D = game.cameras[1]
	var modern := view.has_method("watch_car")
	if modern:
		# No platform APIs in CI. Resolve the test devices through the same
		# family classifier as a DualSense and Xbox 360 on an actual PC.
		var pads = load("res://scripts/ui/pad_prompts.gd")
		pads._families[0] = pads.native_family("DualSense", "", {"vendor_id": 0x054c})
		pads._families[1] = pads.native_family("Xbox 360", "", {"vendor_id": 0x045e})
	var ok := true
	for frame in 168:
		await process_frame
		if frames and frame == 0:
			# A disabled render loop needs to draw the containing panels
			# first, otherwise the split targets still show the clear color.
			for camera in game.cameras:
				camera.get_viewport().render_target_update_mode = SubViewport.UPDATE_ALWAYS
			RenderingServer.force_draw(false)
		if frame == 6:
			game.seats[1].take_hit({"amount": 300.0, "attacker": game.bots[1], "weapon": "MG"})
		if frame in [36, 104]:
			if modern:
				_button(JOY_BUTTON_DPAD_LEFT, true)
			else:
				storm.switch_view(-1, 1)
		if frame in [37, 105]:
			_button(JOY_BUTTON_DPAD_LEFT, false)
		if frame == 54:
			game.seats[0].car.override_in.throttle = 0.36
		if modern and frame in [121, 123]:
			_button(JOY_BUTTON_RIGHT_STICK, frame == 121)
		var subject: Node3D = view.get("target")
		if frame == 40 or frame == 112:
			ok = ok and subject == game.bots[1 if frame == 40 else 0].car
		var distance := view.global_position.distance_to(subject.global_position)
		samples.store_line("%d,%s,%.3f,%.2f" % [frame, subject.name, distance, view.fov])
		if frames and ("--stills" not in args or frame in SAMPLES):
			RenderingServer.force_draw(false)
			var jpg := path.path_join("frame-%03d.jpg" % frame)
			if root.get_texture().get_image().save_jpg(jpg, 0.95) != OK:
				ok = false
				break
	storm.free()
	world.queue_free()
	await process_frame
	print("SPECTATE_CAPTURE modern=", modern, " matched=", ok, " directory=", path)
	quit(int(not ok))

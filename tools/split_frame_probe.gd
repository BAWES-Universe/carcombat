extends SceneTree
## Real two-seat game, both seats on autopilot, 30 rivals and one physics world.
## godot --disable-render-loop --fixed-fps 60 --resolution 1280x720 -s tools/split_frame_probe.gd -- --map=wafra --quality=performance --frames=30 --out=/tmp/probe
## Use --headless for simulation only. --advance=1260 runs 21 s of simulation
## before the two warmup draws. All timings are wall time, never game time.
## Readback deliberately serializes the GPU and CPU. These are comparable
## stress-test times, not an estimate of normal pipelined gameplay FPS.
var _draw := false


func _initialize() -> void:
	_run.call_deferred()


func _frame() -> Image:
	if not _draw:
		return null
	RenderingServer.force_draw(false)
	return root.get_texture().get_image()


# A clear-colour target plus a live HUD used to pass a non-empty image
# check. Sample the road and car in each centre, outside the instrument strips.
func _visible_road(image: Image, seat: int) -> bool:
	var size := image.get_size()
	var sample := image.get_pixel(size.x / 2, size.y * (1 + seat * 2) / 4)
	for y in range(4, 7):
		for x in range(4, 7):
			if image.get_pixel(size.x * x / 10, size.y * (y + seat * 10) / 20) != sample:
				return true
	return false


func _run() -> void:
	var area := "wafra"
	var mode := "royale"
	var frames := 30
	var advance := 0
	var out := ""
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		match arg.get_slice("=", 0):
			"--map": area = value
			"--mode": mode = value
			"--frames": frames = value.to_int()
			"--advance": advance = value.to_int()
			"--out": out = value
	if area not in ["jal", "wafra"] or mode not in ["royale", "duos"] \
			or frames < 1 or advance < 0 or advance + frames > 24000:
		push_error("Expected --map=wafra|jal, --mode=royale|duos, 1 to 24000 frames")
		quit(2)
		return
	_draw = DisplayServer.get_name() != "headless"
	if _draw:
		RenderingServer.render_loop_enabled = false
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		if out and DirAccess.make_dir_recursive_absolute(out) != OK:
			push_error("Cannot create output directory")
			quit(2)
			return
	var started := Time.get_ticks_usec()
	var world = load("res://main.tscn").instantiate()
	world.game_options = {
		"map": area, "mode": mode, "seats": "coop" if mode == "duos" else "duel",
		"garage_ids": ["hero", "police"], "seed": 965, "bots": 30, "career": false,
		"autostart": true, "countdown": 0.0, "player_autopilot": true,
	}
	root.add_child(world)
	var game = world.game
	if not game or game.get("seats") == null or game.seats.size() != 2 or game.bots.size() != 30 \
			or game.cameras.size() != 2 or game.mode_id() != mode or MatchAuthority.current().is_networked():
		push_error("Expected two local players, two cameras, 30 bots and offline simulation")
		quit(1)
		return
	Engine.max_fps = 0
	var build := Time.get_ticks_usec() - started
	await process_frame
	var first := _frame()
	var first_us := Time.get_ticks_usec() - started
	for i in advance:
		await process_frame
	for i in 2:
		await process_frame
		_frame()
	var times: Array[int] = []
	var last: Image
	var ticks := Engine.get_physics_frames()
	for i in frames:
		# process_frame fires just before Node._process. The interval from
		# here through the next signal includes one full gameplay step.
		var t := Time.get_ticks_usec()
		await process_frame
		last = _frame()
		times.append(Time.get_ticks_usec() - t)
	ticks = Engine.get_physics_frames() - ticks
	var quality := PostFX.quality()
	if game.state != GameMode.PLAYING or ticks != frames:
		push_error("Probe must run in a live round at --fixed-fps 60, one physics tick per draw")
		quit(1)
		return
	var size := Vector2i.ZERO
	var screen: Viewport = game.cameras[0].get_viewport()
	if _draw:
		if not first or first.is_empty() or not last or last.is_empty():
			push_error("No render readback")
			quit(1)
			return
		size = last.get_size()
		for i in 2:
			if not _visible_road(first, i):
				push_error("Seat %d has a clear-only first frame" % (i + 1))
				quit(1)
				return
		if out:
			var stem := out.path_join("%s_%s_%s" % [area, mode, quality])
			if first.save_jpg(stem + "_first.jpg", 0.96) != OK or last.save_jpg(stem + "_last.jpg", 0.96) != OK:
				push_error("Could not save captures")
				quit(1)
				return
	print("SPLIT_SAMPLES_US ", times)
	times.sort()
	var median := (times[(frames - 1) / 2] + times[frames / 2]) * 0.5
	print("SPLIT,scope,map,mode,preset,width,height,seat_scale,drivers,advance,frames,build_ms,first_ms,median_ms,p95_ms,max_ms")
	print("SPLIT,%s,%s,%s,%s,%d,%d,%.3f,32,%d,%d,%.3f,%.3f,%.3f,%.3f,%.3f" % [
		"sim+draw+readback" if _draw else "headless", area, mode, quality, size.x, size.y,
		screen.scaling_3d_scale, advance, frames, build / 1000.0, first_us / 1000.0, median / 1000.0,
		times[ceili(0.95 * frames) - 1] / 1000.0, times.back() / 1000.0])
	quit()

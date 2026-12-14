extends SceneTree
## End-to-end solo handoff, including the old world's teardown, the real bot
## field, HUD and the first synchronous GPU readback. Use the same script
## against either checkout. Keep process startup and Garage time separate.
## godot --path . --resolution 1280x720 --rendering-method gl_compatibility \
##   --disable-render-loop --fixed-fps 60 --audio-driver Dummy \
##   -s tools/garage_entry.gd -- wafra --quality=performance --garage-frames=24
## The optional --departure=/tmp/entry.png captures the first response.
## Omit it for timings because PNG encoding blocks scene setup.
## Use --garage-frames=0 to confirm immediately, without prefetch time.
const PASS := preload("res://scripts/game/driver_pass.gd")


func _initialize() -> void:
	PASS.save_path = "user://garage-entry-%d.cfg" % OS.get_process_id()
	_run.call_deferred()


func _finish(code: int) -> void:
	if FileAccess.file_exists(PASS.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PASS.save_path))
	quit(code)


func _draw() -> void:
	RenderingServer.force_draw(false)
	root.get_texture().get_image()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var id := args[0] if args.size() else "wafra"
	if DisplayServer.get_name() == "headless" or not MapRegistry.has(id):
		printerr("Use a graphical display and a valid arena ID.")
		_finish(1)
		return
	var frames := 24
	for arg in args:
		if arg.begins_with("--garage-frames="):
			frames = clampi(int(arg.get_slice("=", 1)), 0, 600)
	var menu = load("res://main.tscn").instantiate()
	menu.game_options = {"map": "junkyard", "title_screen": true, "career": false, "seed": 965}
	root.add_child(menu)
	current_scene = menu
	await process_frame
	_draw()
	var title = menu.get_node("TitleScreen")
	title._on_play()
	title._playlist.focus_arena(id)
	await process_frame
	_draw()

	var opened := Time.get_ticks_msec()
	title._playlist.confirm()
	if title._select == null:
		printerr("No Garage for ", id)
		_finish(1)
		return
	title._match_options.career = false
	title._match_options.seed = 965
	var first := 0
	var longest := 0
	var last := opened
	for i in frames:
		await process_frame
		_draw()
		var now := Time.get_ticks_msec()
		if not i:
			first = now - opened
		else:
			longest = maxi(longest, now - last)
		last = now
	var confirmed := Time.get_ticks_msec()
	title._select.confirm()
	var feedback := Time.get_ticks_msec() - confirmed
	for arg in args:
		if arg.begins_with("--departure="):
			root.get_texture().get_image().save_png(arg.trim_prefix("--departure="))
	# A standard Junkyard match reuses the existing title-screen arena.
	var reused: bool = current_scene == menu
	if not reused:
		await scene_changed
	var entered := Time.get_ticks_msec()
	await process_frame
	_draw()
	var ready := Time.get_ticks_msec()
	if current_scene == null or current_scene.map_def.id != id:
		printerr("Failed to enter ", id)
		_finish(1)
		return
	print("GARAGE_FRAMES count=", frames, " total_ms=", confirmed - opened,
		" first_ms=", first, " max_following_ms=", longest)
	print("GARAGE_ENTRY arena=", id, " quality=", PostFX.quality(), " reused=", reused,
		" feedback_ms=", feedback, " drivers=", current_scene.game.combatants.size(), " setup_ms=", entered - confirmed,
		" draw_ms=", ready - entered, " confirm_to_readback_ms=", ready - confirmed)
	await process_frame
	await process_frame
	_finish(0)

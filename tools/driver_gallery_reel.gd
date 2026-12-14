extends SceneTree
## The title's Drivers page, including its live car paint, radio and score.
## godot --fixed-fps 24 --write-movie /tmp/field.avi -s tools/driver_gallery_reel.gd
## Or --fixed-fps 60 --disable-render-loop -s tools/driver_gallery_reel.gd -- --capture=/tmp/field
## Optional user argument for either: --drivers=hero,amal,saad,latifa
const GALLERY := preload("res://scripts/ui/driver_gallery.gd")
const AUDIO := preload("res://scripts/audio/audio_shutdown.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var capture := ""
	var drivers := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture="):
			capture = arg.trim_prefix("--capture=")
			DirAccess.make_dir_recursive_absolute(capture)
		elif arg.begins_with("--drivers="):
			drivers = arg.trim_prefix("--drivers=").split(",", false)
	UITheme.apply(root)
	var stage := Node.new()
	root.add_child(stage)
	current_scene = stage
	var mode := GameMode.create("deathmatch")
	stage.add_child(AudioDirector.new())
	stage.add_child(GALLERY.RADIO.new(mode))
	var page := GALLERY.new()
	stage.add_child(page)
	AudioDirector.start_music()
	if drivers.is_empty():
		drivers = PackedStringArray(page._field)
	var failed := false
	for id in drivers:
		var index := page._field.find(id)
		if index < 0:
			push_error("Unknown driver: " + id)
			failed = true
			continue
		if page.index != index:
			page._focus(index)
		await create_timer(.1).timeout
		page._listen()
		await create_timer(.32).timeout
		if page._airtime <= 0:
			push_error("No audible preview for " + id)
			failed = true
		print("GALLERY_TAKE ", id, " frame=", Engine.get_frames_drawn())
		if capture:
			RenderingServer.force_draw(false)
			RenderingServer.force_draw(false)
			var path := capture.path_join(id + ".png")
			if root.get_texture().get_image().save_png(path) != OK:
				failed = true
		else:
			await create_timer(page._airtime + .18).timeout
	await AUDIO.release(self, stage)
	mode.free()
	quit(int(failed))

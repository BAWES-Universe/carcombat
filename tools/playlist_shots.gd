extends SceneTree
## Use a disposable profile. The script never launches a network session.
## xvfb-run -a godot --rendering-method gl_compatibility -s tools/playlist_shots.gd
var title: FrontEnd
var hub: Playlist


func _initialize() -> void:
	_run.call_deferred()


func _photo(page: String) -> void:
	for i in 3:
		await RenderingServer.frame_post_draw
	var path := "user://play-" + page + ".jpg"
	var err := root.get_texture().get_image().save_jpg(path, 0.95)
	print("CAPTURE ", ProjectSettings.globalize_path(path), " ", error_string(err))


func _run() -> void:
	change_scene_to_file("res://main.tscn")
	for i in 4:
		await process_frame
	title = current_scene.get_node("TitleScreen")
	await _photo("title")
	title._open_maps()
	await _photo("maps")
	title._playlist._picker.cancelled.emit()
	title._on_play()
	hub = title._playlist
	await _photo("solo")
	hub._rows[hub._keys.find("royale")].grab_focus()
	hub.customize()
	await _photo("wafra")
	hub._picker.cancelled.emit()
	hub._rows[hub._keys.find("soccer_vs")].grab_focus()
	await _photo("visible")
	hub._rows[0].grab_focus()
	hub.toggle_split()
	await _photo("split")
	hub._rows[hub._keys.find("soccer_coop")].grab_focus()
	await _photo("soccer")
	hub.toggle_split()
	hub.set_online(true)
	await _photo("online")
	hub._rows[hub._keys.find("duos")].grab_focus()
	await _photo("duos")
	hub.open_arenas()
	await _photo("duos-grid")
	hub._picker.cancelled.emit()
	hub._rows[hub._keys.find("ball_coop")].grab_focus()
	await _photo("heatball-online")
	hub._rows[hub._keys.find("coop")].grab_focus()
	hub._actions[1].grab_focus()
	await _photo("find")
	hub.resume()
	hub.customize()
	await _photo("custom")
	title._close_panel()
	hub._network("join")
	await _photo("join")
	title._close_panel()
	hub.set_online(false)
	hub._rows[hub._keys.find("rush")].grab_focus()
	hub.customize()
	await _photo("rush")
	quit()

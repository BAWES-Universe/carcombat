extends SceneTree
## Xvfb, gl_compatibility. Capture the actual front end and its playlist.
var scene
var step := 0


func _initialize() -> void:
	scene = load("res://main.tscn").instantiate()
	scene.game_options = {"title_screen": true}
	root.add_child(scene)


func _process(_delta: float) -> bool:
	step += 1
	if step == 5:
		root.get_texture().get_image().save_png("/tmp/front.png")
		scene.get_node("TitleScreen")._on_play()
	if step == 9:
		root.get_texture().get_image().save_png("/tmp/playlist.png")
		scene.get_node("TitleScreen")._close_playlist()
		scene.get_node("TitleScreen")._on_online()
	if step == 14:
		root.get_texture().get_image().save_png("/tmp/lobby.png")
		quit()
	return false

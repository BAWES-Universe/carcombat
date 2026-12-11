extends SceneTree
# Capture the title screen to res://title_screen.png.
# Usage: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
#          --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/title_shot.gd
# WARNING: do not add --headless; the dummy renderer cannot read the viewport texture.
# Runs main.tscn as the game (game_options {"title_screen": true}) and shoots the
# front door; it does not start a round.

var _elapsed := 0.0
var _shot := false
var _scene = null

const T_SHOT := 2.0


func _initialize() -> void:
	print("PROBE_START adapter=", RenderingServer.get_video_adapter_name())
	var packed: PackedScene = load("res://main.tscn")
	_scene = packed.instantiate()
	_scene.game_options = {"title_screen": true}
	root.add_child(_scene)


func _process(delta: float) -> bool:
	_elapsed += delta
	if not _shot and _elapsed >= T_SHOT:
		_shot = true
		var title = _scene.get_node_or_null("TitleScreen") if _scene else null
		print("PROBE_TITLE present=", title != null)
		var img: Image = root.get_texture().get_image()
		if img == null:
			print("PROBE_FAIL no image - renderer is dummy, drop --headless")
		else:
			img.save_png("res://title_screen.png")
			print("PROBE_SHOT res://title_screen.png ", img.get_width(), "x", img.get_height())
		return true
	return false

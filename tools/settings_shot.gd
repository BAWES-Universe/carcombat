extends SceneTree
# Capture the settings menu (#25) over the front end.
# Usage: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
#          --rendering-method gl_compatibility --rendering-driver opengl3 \
#          -s tools/settings_shot.gd -- --out=/abs/path/settings.png
# For 1920x1080 add: --resolution 1920x1080 (and a matching Xvfb screen).
# WARNING: do not add --headless; the dummy renderer cannot read the viewport texture.

var _elapsed := 0.0
var _opened := false
var _shot := false
var _scene = null
var _out := "res://settings_screen.png"

const T_OPEN := 1.0
const T_SHOT := 2.5


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	print("PROBE_START adapter=", RenderingServer.get_video_adapter_name())
	var packed: PackedScene = load("res://main.tscn")
	_scene = packed.instantiate()
	_scene.game_options = {"title_screen": true}
	root.add_child(_scene)


func _process(delta: float) -> bool:
	_elapsed += delta
	if not _opened and _elapsed >= T_OPEN:
		_opened = true
		var title = _scene.get_node_or_null("TitleScreen") if _scene else null
		print("PROBE_TITLE present=", title != null)
		if title != null:
			title._on_settings()
			print("PROBE_SETTINGS open=", title.get_node_or_null("SettingsMenu") != null)
	if not _shot and _elapsed >= T_SHOT:
		_shot = true
		var img: Image = root.get_texture().get_image()
		if img == null:
			print("PROBE_FAIL no image - renderer is dummy, drop --headless")
		else:
			img.save_png(_out)
			print("PROBE_SHOT ", _out, " ", img.get_width(), "x", img.get_height())
		return true
	return false

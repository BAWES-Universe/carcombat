extends SceneTree
# Arena overview: one down angle of the whole junkyard so the layout (ramps, lanes, ring) is
# reviewable without flying a camera around by hand.
# Usage: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
#          --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/overview.gd

var _elapsed := 0.0
var _shot := false
var _scene = null
var _cam: Camera3D
var _armed := false

func _initialize() -> void:
	var packed: PackedScene = load("res://main.tscn")
	_scene = packed.instantiate()
	root.add_child(_scene)

func _process(delta: float) -> bool:
	if _shot:
		return false  # Let the audio mixer release the final scene.
	_elapsed += delta
	# The scene builds its own camera in _ready, so the overview camera is created on the first
	# processed frame (after that) and re-asserts current each frame.
	if not _armed:
		_cam = Camera3D.new()
		_cam.fov = 62.0
		_cam.far = 900.0
		root.add_child(_cam)
		_cam.current = true
		_armed = true
	if _cam:
		_cam.current = true
		_cam.global_position = Vector3(0.0, 150.0, 165.0)
		_cam.look_at_from_position(Vector3(0.0, 150.0, 165.0), Vector3(0.0, 0.0, -20.0), Vector3.UP)
	if not _shot and _elapsed > 1.0:
		_shot = true
		var img: Image = root.get_texture().get_image()
		if img:
			img.save_png("res://overview.png")
			print("OVERVIEW_SHOT res://overview.png ", img.get_width(), "x", img.get_height())
		preload("res://scripts/audio/audio_shutdown.gd").request(self, _scene)
	return false

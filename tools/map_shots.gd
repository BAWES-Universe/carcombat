extends SceneTree
# Map screenshots (#33): an overview and a low "hero" angle of one map, plus its menu thumbnail.
# Usage: xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 \
#          --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/map_shots.gd \
#          -- --map=canyon --out=/tmp/shots [--thumb]
# Writes <out>/<id>_overview.png, <out>/<id>_hero.png; --thumb also writes assets/maps/<id>_thumb.jpg.

const VIEWS := {
	"safat": {"overview": [Vector3(109, 193, 187), Vector3(0, 0, -4)],
		"hero": [Vector3(128, 20, 108), Vector3(36, 12, -31)]},
	"furnace": {"overview": [Vector3(84, 87, 82), Vector3.ZERO],
		"hero": [Vector3(22, 9, -6), Vector3(-6, 5, -52)]},
	"junkyard": {"overview": [Vector3(0.0, 105.0, 118.0), Vector3(0.0, 0.0, -10.0)],
		"hero": [Vector3(34.0, 6.5, 30.0), Vector3(0.0, 2.5, 0.0)]},
	"canyon": {"overview": [Vector3(0.0, 110.0, 122.0), Vector3(0.0, 0.0, -8.0)],
		"hero": [Vector3(52.0, 6.0, 14.0), Vector3(0.0, 3.5, -4.0)]},
	"flare_field": {"overview": [Vector3(0.0, 105.0, 118.0), Vector3(0.0, 0.0, -6.0)],
		"hero": [Vector3(26.0, 5.0, 30.0), Vector3(-6.0, 3.0, -4.0)]},
	"corniche": {"overview": [Vector3(0.0, 100.0, 110.0), Vector3(0.0, 0.0, -18.0)],
		"hero": [Vector3(30.0, 6.0, 4.0), Vector3(-2.0, 8.0, -50.0)]},
	"desal": {"overview": [Vector3(0.0, 105.0, 118.0), Vector3(0.0, 0.0, -6.0)],
		"hero": [Vector3(48.0, 7.0, 30.0), Vector3(0.0, -1.0, 0.0)]},
}

var _scene
var _cam: Camera3D
var _t := 0.0
var _id := MapRegistry.DEFAULT_ID
var _out := "/tmp"
var _thumb := false
var _step := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--map="):
			_id = a.substr(6)
		elif a.begins_with("--out="):
			_out = a.substr(6)
		elif a == "--thumb":
			_thumb = true
	DirAccess.make_dir_recursive_absolute(_out)
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"map": _id, "bots": 4, "autostart": true, "countdown": 999.0, "hitstop": false}
	root.add_child(_scene)


func _view(name: String) -> void:
	var v: Array = VIEWS.get(_id, VIEWS["junkyard"])[name]
	_cam.look_at_from_position(v[0], v[1], Vector3.UP)


func _process(delta: float) -> bool:
	_t += delta
	if _cam == null:
		_cam = Camera3D.new()
		_cam.fov = 60.0
		_cam.far = 1200.0
		root.add_child(_cam)
	_cam.current = true
	for n in _scene.find_children("*", "CanvasLayer", true, false):
		n.visible = false
	for n in _scene.find_children("*", "Control", true, false):
		n.visible = false
	if _step == 0:
		_view("overview")
		if _t > 2.0:
			_save("overview")
			_step = 1
			_t = 0.0
	elif _step == 1:
		_view("hero")
		if _t > 1.0:
			var img := _save("hero")
			if _thumb and img:
				img.resize(480, 270, Image.INTERPOLATE_LANCZOS)
				DirAccess.make_dir_recursive_absolute("res://assets/maps")
				img.save_jpg("res://assets/maps/%s_thumb.jpg" % _id, 0.85)
				print("MAP_THUMB res://assets/maps/%s_thumb.jpg" % _id)
			quit(0)
			return true
	return false


func _save(view: String) -> Image:
	var img: Image = root.get_texture().get_image()
	if img == null:
		return null
	var path := "%s/%s_%s.png" % [_out, _id, view]
	img.save_png(path)
	print("MAP_SHOT ", path, " ", img.get_width(), "x", img.get_height())
	return img

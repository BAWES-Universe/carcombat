extends "res://tools/steam_capture.gd"
## In-engine stills for Play. Run once per shot in a clean profile.
## godot --resolution 1280x720 --fixed-fps 60 --disable-render-loop \
##   --rendering-method gl_compatibility -s tools/play_art.gd -- duel
const SHOTS := {
	"crew": ["shuwaikh", "hero", 0.70],
	"duel": ["safat", "hero", 2.43],
	"rush": ["souq", "police", 1.85],
	"hunt": ["souq", "raider", 0.75]
}


var _shot: String


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not SHOTS.has(args[0]) or DisplayServer.get_name() == "headless":
		_fail("Select crew, duel, rush or hunt and use a real renderer.")
		return
	_shot = args[0]
	_beat = {"duel": "runway", "rush": "market"}.get(_shot, _shot)
	var cue: Array = SHOTS[_shot]
	_still = cue[2]
	_clean = true
	_track = true
	UserSettings.driver_voices = false
	UserSettings.driver_captions = false
	_scene = load("res://main.tscn").instantiate()
	_scene.game_options = {
		"mode": "deathmatch", "map": cue[0], "autostart": true, "bots": 0 if _shot == "rush" else 1,
		"career": false, "countdown": 0.0, "seed": 965, "hitstop": false, "weather": "clear",
		"variant": cue[1]
	}
	root.add_child(_scene)
	current_scene = _scene


func _stage() -> void:
	# Start with the same runway pass and rooftop jump as the store photography.
	super._stage()
	_game.pickups.hide()
	if _shot in ["rush", "hunt"]:
		var light := OmniLight3D.new()
		light.omni_range = 12.0
		light.light_color = Color("ffd5bc")
		light.light_energy = 7.5
		_game.player.car.add_child(light)
		light.position = Vector3(3.2, 3.1, 1.5) if _shot == "hunt" else Vector3(-2.7, 2.4, 0.5)
	match _shot:
		"crew":
			_place(_game.player, Vector3(73, 0.69, 56), 15.0)
			_place(_game.combatants[1], Vector3(77, 0.69, 56), 15.0)
			CarRoster.apply(_game.combatants[1].car, _game.combatants[1], "police")
		"hunt":
			_place(_game.player, Vector3(-4, 0.69, 81), 17.0)
			_place(_game.combatants[1], Vector3(-1, 0.69, 87), 17.0)
			CarRoster.apply(_game.combatants[1].car, _game.combatants[1], "hero")


func _physics_process(delta: float) -> bool:
	super._physics_process(delta)
	if _staged and is_instance_valid(_scene) and _shot in ["hunt", "crew"]:
		for driver in _game.combatants:
			driver.car.override_in = {"throttle": 1.0, "nitro": _age > 0.36}
	return false


func _process(_delta: float) -> bool:
	if not is_instance_valid(_scene):
		return _staged
	if not _staged:
		_stage()
	var p: Vector3 = _game.player.car.global_position
	_lens.fov = 40
	match _shot:
		"crew":
			_lens.look_at_from_position(p + Vector3(-1.5, 1.06, -7.1), p + Vector3(1.8, 0.64, -0.4))
			_lens.rotate_object_local(Vector3.BACK, -0.045)
		"hunt":
			_lens.look_at_from_position(p + Vector3(7.9, 1.08, -4.9), p + Vector3(0.97, 0.64, 1.9))
			_lens.rotate_object_local(Vector3.BACK, 0.09)
		"rush":
			_lens.look_at_from_position(p + Vector3(-4, 1.16, 6.2), p + Vector3(0, 0.34, 0.05))
		"duel":
			_lens.look_at_from_position(p + Vector3(-7, 2.0, 5), p + Vector3(0, 0.78, -4.3))
	if _age >= _still:
		_save()
	elif not _warm:
		RenderingServer.force_draw(false)
		_warm = true
	return false


func _save() -> void:
	for layer in _scene.find_children("*", "CanvasLayer", true, false):
		layer.hide()
	RenderingServer.force_draw(false)
	var folder := ProjectSettings.globalize_path("res://assets/play")
	var frame := root.get_texture().get_image()
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not frame or frame.is_empty():
		_fail("Missing frame or output directory")
		return
	var path := folder.path_join(_shot + ".jpg")
	if frame.save_jpg(path, 0.90) != OK:
		_fail("Could not write " + path)
		return
	print("PLAY_ART ", path, " ", frame.get_size())
	_scene.queue_free()

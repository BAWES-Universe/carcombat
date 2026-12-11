extends SceneTree
# Evidence capture for the pickup field (#9): a live round, the player parked beside an armed pad,
# so the crate, its light column and the HUD are all in one frame.
# Usage: xvfb-run -a -s "-screen 0 1280x720x24" godot --path . \
#          --rendering-method gl_compatibility --rendering-driver opengl3 -s tools/pickup_shot.gd
# Never add --headless: the dummy renderer cannot read the viewport texture.

var _scene = null
var _game = null
var _field = null
var _elapsed := 0.0
var _placed := false
var _shot := false

const T_SETTLE := 1.0    ## let the round and the field build
const T_FRAME := 2.6     ## camera has caught up by here
const BACK_OFF := 13.0


func _initialize() -> void:
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"bots": 1, "autostart": true, "countdown": 0.0, "hitstop": false,
		"kill_target": 99, "round_time": 999.0}
	root.add_child(_scene)
	print("PICKUP_SHOT_START adapter=", RenderingServer.get_video_adapter_name())


func _process(delta: float) -> bool:
	_elapsed += delta
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		if _game == null or _game.pickups == null:
			return false
		_field = _game.pickups
	if not _placed and _elapsed > T_SETTLE:
		_placed = true
		_park_beside_pad()
	if not _shot and _elapsed >= T_FRAME:
		_shot = true
		var img: Image = root.get_texture().get_image()
		if img == null:
			print("PICKUP_SHOT_FAIL no image - renderer is dummy, drop --headless")
			quit(1)
			return true
		img.save_png("res://pickup_shot.png")
		print("PICKUP_SHOT res://pickup_shot.png ", img.get_width(), "x", img.get_height(),
			" ready_pads=", _field.ready_count(), " slots=", _field.slots.size())
		quit(0)
		return true
	return false


func _park_beside_pad() -> void:
	# Pick the armed pad closest to the middle of the arena: props are dense out at r=66.
	var best = null
	var best_d := INF
	for s in _field.slots:
		if not s.ready:
			continue
		var d: float = s.position.length()
		if d < best_d:
			best_d = d
			best = s
	if best == null:
		return
	var car: RigidBody3D = _game.player_car
	var pad: Vector3 = best.position
	var inward := -Vector3(pad.x, 0.0, pad.z).normalized()
	# Sit behind the pad, facing it, so the beam and the crate are dead ahead of the camera.
	var at := pad + inward * BACK_OFF
	car.global_transform = Transform3D(Basis(Vector3.UP, atan2(-(pad.x - at.x), -(pad.z - at.z))),
		Vector3(at.x, 1.1, at.z))
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.input_enabled = false
	print("PICKUP_SHOT_PARK pad=", pad, " kind=", best.kind, " car=", car.global_position)

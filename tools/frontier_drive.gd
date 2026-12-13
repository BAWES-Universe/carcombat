extends SceneTree
## Reproducible field-map film. A live offline Dust Crown match with the
## start moved to the west bridge and the storm clock advanced to phase 3.
## Run with --fixed-fps 24 --write-movie /tmp/frontier.avi -s tools/frontier_drive.gd
var scene
var chart
var frame := 0
var start := Vector2.ZERO


func _initialize() -> void:
	scene = load("res://main.tscn").instantiate()
	scene.game_options = {"map": "wafra", "mode": "royale", "variant": "desert",
		"bots": 15, "countdown": 0, "weather": "clear", "seed": 965, "autostart": true, "career": false}
	root.add_child(scene)
	current_scene = scene


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 4:
		var g = scene.game
		if g.state == GameMode.COUNTDOWN:
			g._begin_fight()
		chart = scene.find_child("FrontierChart", true, false)
		var car = scene.car
		car.global_transform = Transform3D(Basis.looking_at(Vector3.RIGHT), Vector3(-376, 1.0, 3.6))
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car.heat = 88
		g.cam.snap_to_target()
		g.flow.tick(152.0)
		g.time_left = g.round_time - 152.0
		g._update_deployment()
		for i in 2:
			g.bots[i].car.global_position = Vector3(-306 + i * 185, 1, -7 + i * 15)
		SpecialWeapons.of(g.player).give("homing")
		_key(KEY_W, true)
	if frame == 60 or frame == 61:
		_key(KEY_M, frame == 60)
	if frame == 67:
		start = chart._cursor
	if frame in range(68, 116):
		# The market is the survey origin. Move the reticle, then confirm via M.
		var point := start.lerp(Vector2.ZERO, smoothstep(68, 115, frame))
		chart._pan((point - chart._cursor) * chart._radius / chart._span)
	if frame == 126 or frame == 141:
		_key(KEY_M, frame == 126)
	if frame == 159 or frame == 187:
		_key(KEY_SHIFT, frame == 159)
	if frame % 24 == 0:
		print("FRAME ", frame, " car=", scene.car.global_position, " map=", chart.expanded, " pin=", chart._pin.get("name"))
	if frame == 240:
		_key(KEY_W, false)
		scene.queue_free()
	return frame > 240

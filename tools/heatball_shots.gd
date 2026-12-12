extends SceneTree
## Run under Xvfb with --fixed-fps 10 and -- --split or -- --poster.

var scene
var tick := 0
var poster: Camera3D
var kind := "solo"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	kind = "poster" if "--poster" in args else ("duel" if "--split" in args else "solo")
	scene = load("res://main.tscn").instantiate()
	scene.game_options = {"mode": "heatball", "seats": kind, "countdown": 1.0, "seed": 831, "player_autopilot": true}
	root.add_child(scene)


func _process(_dt: float) -> bool:
	tick += 1
	var game = scene.game
	if kind == "poster":
		if tick == 2:
			game.set_physics_process(false)
			game.hud.hide()
			poster = Camera3D.new()
			poster.fov = 44
			root.add_child(poster)
			poster.current = true
			poster.look_at_from_position(Vector3(8, 1.5, 14), Vector3(1, 2.45, -5))
			var car = game.cars[0]
			car.freeze = true
			car.transform = Transform3D(Basis.from_euler(Vector3(0.34, -2.1, -0.25)), Vector3(-3.2, 2.65, 0.6))
			game.ball.position = Vector3(2.6, 3.2, 0.4)
			game.cars[1].freeze = true
			game.cars[1].transform = Transform3D(Basis(Vector3.UP, 2.38), Vector3(7.3, 0.67, -1))
			for p in [Vector3(-1, 4, 5), Vector3(8, 3, 4)]:
				var key := OmniLight3D.new()
				key.position = p
				key.light_color = Color("a0e6ff") if p.x < 0 else Color("ffb070")
				key.omni_range = 10.0
				key.light_energy = 66.0
				scene.add_child(key)
		if tick == 7:
			var img := root.get_texture().get_image()
			img.save_png("/tmp/heatball_poster.png")
			img.save_jpg("res://assets/maps/heatball.jpg", 0.93)
			quit()
		return false
	if tick == 7 or tick == 22:
		root.get_texture().get_image().save_png("/tmp/heatball_%s_%d.png" % [kind, tick])
	if tick == 23:
		quit()
	return false

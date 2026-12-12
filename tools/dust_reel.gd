extends SceneTree
## Godot Movie Maker: --write-movie /tmp/air.avi --fixed-fps 24 -s tools/dust_reel.gd -- air
## Short, seeded bot race against an accelerated storm. For the staged rainy
## Bounty ambush and the port run, use tools/kuwait_clip.gd -- bounty / launch.
var scene
var elapsed := 0.0


func _initialize() -> void:
	scene = load("res://main.tscn").instantiate()
	scene.game_options = {
		"map": "safat",
		"mode": "royale",
		"seed": 965,
		"autostart": true,
		"hitstop": false,
		"player_autopilot": true,
		"countdown": 0.0,
		"round_time": 18.0,
		"variant": "raider"
	}
	root.add_child(scene)
	current_scene = scene


func _process(dt: float) -> bool:
	elapsed += dt
	if elapsed > 18.9:
		quit()
	return false

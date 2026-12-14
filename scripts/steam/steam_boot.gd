extends Node
## Godot parses autoloads before the first texture import. Defer the platform's
## scene dependencies until runtime, but activate the profile before main.tscn.
var connected := false
var social
var progress
var _hub


func _ready() -> void:
	if DisplayServer.get_name() != "headless" and not Engine.is_editor_hint():
		# Close-window and menu quit use the same audio drain on Steam and portable.
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(preload("res://scripts/audio/audio_shutdown.gd").request.bind(get_tree()))
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint() or OS.has_feature("editor"):
		return
	_hub = load("res://scripts/steam/steam_hub.gd").new()
	add_child(_hub)
	connected = _hub.connected and not OS.has_feature("steam_demo")
	social = _hub.social
	progress = _hub.progress


func open_friends() -> void:
	if connected:
		_hub.open_friends()



func view_full_game() -> bool:
	return is_instance_valid(_hub) and _hub.view_full_game()

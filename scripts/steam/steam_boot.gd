extends Node
## Godot parses autoloads before the first texture import. Defer the platform's
## scene dependencies until runtime, but activate the profile before main.tscn.
var connected := false
var social
var progress
var _hub


func _ready() -> void:
	if DisplayServer.get_name() == "headless" or Engine.is_editor_hint() or OS.has_feature("editor"):
		return
	_hub = load("res://scripts/steam/steam_hub.gd").new()
	add_child(_hub)
	connected = _hub.connected
	social = _hub.social
	progress = _hub.progress


func open_friends() -> void:
	if connected:
		_hub.open_friends()

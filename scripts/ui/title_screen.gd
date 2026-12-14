extends CanvasLayer
class_name TitleScreen

## Shared title lifecycle. FrontEnd builds the only menu, including settings
## and the live controls guide, so there is no second set of control prompts.

var game: GameMode
var arena_name := "Junkyard"
var _play_button: Button
var _hidden := false


func _process(_delta: float) -> void:
	if game != null and game.state != game.MENU:
		_hide_title()


func _on_play() -> void:
	if game != null:
		game.start_round()
	_hide_title()


func _on_quit() -> void:
	preload("res://scripts/audio/audio_shutdown.gd").request(get_tree())


func _hide_title() -> void:
	if _hidden:
		return
	_hidden = true
	if game != null and game.hud != null:
		game.hud.visible = true
	queue_free()

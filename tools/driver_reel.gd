extends SceneTree
## The real selection page, radio, captions and score in isolation. No world
## simulation or progress writes. --fixed-fps 20 --write-movie /tmp/six.avi
const ALBUM := preload("res://scripts/ui/night_album.gd")
const RADIO := preload("res://scripts/audio/driver_radio.gd")
var stage := Node.new()
var desk := ALBUM.new()
var mode := GameMode.create("deathmatch")
var frame := 0


func _initialize() -> void:
	_load.call_deferred()


func _load() -> void:
	ALBUM.PASS.save_path = "user://reel-%d.cfg" % OS.get_process_id()
	UITheme.apply(root)
	root.add_child(stage)
	current_scene = stage
	stage.add_child(AudioDirector.new())
	var radio := RADIO.new(mode)
	radio.spoke.connect(func(id, cue, _seat, seconds): print("VOICE ", frame, " ", id, " ", cue, " ", seconds))
	stage.add_child(radio)
	desk.lineup = true
	stage.add_child(desk)
	RADIO.preview(desk, "")
	AudioDirector.start_music()


func _process(_dt: float) -> bool:
	if frame == 36:
		desk.lineup = false
	if frame >= 36 and (frame - 36) % 93 == 0:
		var who := (frame - 36) / 93
		if who < 6:
			desk.select(who)
		else:
			desk.lineup = true
	if frame == 625:
		AudioDirector.stop_music()
		for player in stage.find_children("*", "AudioStreamPlayer", true, false):
			player.stop()
	if frame == 630:
		stage.queue_free()
	if frame == 632:
		mode.free()
	frame += 1
	return frame > 634

extends RefCounted
## Editor-only field capture. Pin the same six textures as the public depot.
## Cut the music bus so the two synchronized score stems can span edits.
const FACES := preload("res://scripts/ui/driver_faces.gd")


static func install() -> bool:
	FACES.field_cast = true
	for driver in FACES.CROPS:
		var path := "res://assets/field_cast/%s.png" % driver
		var art := load(path) as Texture2D
		if art == null or art.get_size() != Vector2(400, 400):
			return false
		FACES._prints[driver] = art
	return true


static func mute_score() -> void:
	var music := AudioServer.get_bus_index("Music")
	if music > 0:
		AudioServer.set_bus_mute(music, true)

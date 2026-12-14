extends RefCounted
## Captures share the shipped roster. Never replace the live portrait cache.
## The old --field take switch still isolates music for trailer editing.
const FACES := preload("res://scripts/ui/driver_faces.gd")
const LEADS := preload("res://scripts/audio/driver_lines.gd").LINES


static func install() -> bool:
	if not ResourceLoader.exists(FACES.GRID):
		return false
	for id in FACES.CROPS:
		if not ResourceLoader.exists(FACES.path_for(id)):
			return false
		for cue in LEADS[id].keys() if LEADS.has(id) else ["skill"]:
			if not ResourceLoader.exists("res://assets/audio/drivers/%s_%s.ogg" % [id, cue]):
				return false
	return true


static func mute_score() -> void:
	var music := AudioServer.get_bus_index("Music")
	if music > 0:
		AudioServer.set_bus_mute(music, true)

extends SceneTree
## Rebuild the grid from the exact masters used in the gallery. The 4px
## transparent gutter protects neighbouring silhouettes during filtering.
## godot --headless --path . -s tools/branding/grid_faces.gd
const FACE := preload("res://scripts/ui/driver_faces.gd")


func _initialize() -> void:
	var sheet := Image.create_empty(2048, 1024, false, Image.FORMAT_RGBA8)
	for id: String in FACE.CROPS:
		var tile := Image.load_from_file(ProjectSettings.globalize_path(FACE.path_for(id)))
		if not tile or tile.get_width() != tile.get_height() or tile.get_width() < 512:
			push_error("Missing or invalid print for " + id)
			quit(1)
			return
		tile.convert(Image.FORMAT_RGBA8)
		var frame := FACE.cell_for(id)
		if not Rect2i(Vector2i.ZERO, sheet.get_size()).encloses(frame):
			push_error("Increase atlas capacity for " + id)
			quit(1)
			return
		tile.resize(frame.size.x, frame.size.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, frame.size), frame.position)
	quit(sheet.save_png(FACE.GRID))

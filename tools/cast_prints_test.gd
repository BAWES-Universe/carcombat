extends SceneTree
## Guard the small-HUD path against loading the entire full-size gallery.
const FACE := preload("res://scripts/ui/driver_faces.gd")
const INVITED := preload("res://scripts/game/challengers.gd")
var failed := 0


func _check(ok: bool, hint: String) -> void:
	if not ok:
		push_error(hint)
		failed += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var drivers := CarRoster.ORDER.duplicate()
	for i in INVITED.SHEET.size():
		drivers.append(INVITED.id(INVITED.FIRST + i))
	var cells := {}
	var atlas := load(FACE.GRID) as Texture2D
	_check(atlas != null and atlas.get_size() == Vector2(2048, 1024), "missing small portraits")
	_check(drivers.size() == 32 and FACE.CROPS.size() == drivers.size(), "32 printed drivers")
	for id: String in drivers:
		var art := FACE._card(id) as AtlasTexture
		_check(art and art.atlas == atlas, "shared atlas for " + id)
		var tile := FACE.cell_for(id)
		_check(not cells.has(tile) and Rect2i(0, 0, 2048, 1024).encloses(tile), "separate cell for " + id)
		cells[tile] = id
		var crop: Rect2 = FACE.CROPS.get(id, Rect2())
		_check(crop.size.x >= .39 and crop.size.x == crop.size.y and Rect2(0, 0, 1, 1).encloses(crop), "face crop for " + id)
	_check(FACE._prints.is_empty(), "no high resolution loads for 32 HUD cards")
	for id: String in drivers:
		var print_texture := FACE.print_for(id)
		_check(print_texture and print_texture.get_size() == Vector2(768, 768), "mipmapped portrait size for " + id)
		_check(FACE._prints.size() <= CarRoster.ORDER.size() + FACE.GUEST_CACHE, "bounded portrait cache")
	_check(FACE.print_for("amal") != null and not FACE._prints.has("reem"), "revisit after eviction")
	print("CAST_PRINTS_DONE cards=", cells.size(), " resident=", FACE._prints.size(), " fails=", failed)
	quit(failed)

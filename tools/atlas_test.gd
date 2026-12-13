extends SceneTree
## Real level geometry, no GPU readback. Run with
## godot --headless --path . -s tools/atlas_test.gd
const ATLAS := preload("res://scripts/ui/arena_atlas.gd")

class Session:
	var main: Node3D
	var map: MapDef

var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error("FAIL " + label)
		_failed += 1


func _run() -> void:
	for def: MapDef in MapRegistry.list():
		var game := Session.new()
		game.main = Node3D.new()
		game.map = def
		root.add_child(game.main)
		var world := MapRegistry.load_map(def.id, game.main)
		var sheet := ATLAS.for_game(game)
		_check(sheet.bounds == def.bounds_radius, def.id + " metre scale")
		_check(sheet.texture.get_width() >= 512, def.id + " real texture")
		_check(ATLAS.for_game(game).texture == sheet.texture, def.id + " shared across seats")
		var titles := {}
		for site in sheet.landmarks:
			_check(site.pos.length() <= sheet.bounds, def.id + " site within bounds")
			_check(not site.name.is_empty() and not titles.has(site.name), def.id + " unique name")
			titles[site.name] = site.pos
		_check(titles.size() >= 2, def.id + " labels")
		var expected := {"mutla": 1, "souq": 1, "shuwaikh": 1, "safat": 2}
		_check(sheet.routes.size() == expected.get(def.id, 0), def.id + " live gates")
		for route in sheet.routes:
			_check(world.is_ancestor_of(route), def.id + " current gate")
		if def.id == "wafra":
			_check(titles.size() == 9, "all Wafra towns")
			for zone in def.zones_of_type("district"):
				_check(titles.get(zone.name) == Vector2(zone.pos.x, zone.pos.z), zone.name)
		_verify_projection(ATLAS.new().render(def, world), def)
		game.main.queue_free()
		await process_frame
	print("ATLAS_TEST maps=", MapRegistry.ids().size(), " failures=", _failed)
	quit(_failed)


func _at(image: Image, radius: float, x: float, z: float) -> Color:
	var uv := Vector2(x, z) / (2 * radius) + Vector2(0.5, 0.5)
	return image.get_pixelv(Vector2i(uv * Vector2(image.get_size())))


func _verify_projection(image: Image, def: MapDef) -> void:
	var r := def.bounds_radius
	var corner := _at(image, r, r * 0.93, -r * 0.93)
	_check(image.get_width() == image.get_height() and corner.a > 0.99, def.id + " square sheet")
	_check(_at(image, r, 0, 0) != corner, def.id + " contrasting playable area")
	match def.id:
		"furnace":
			var cyan := _at(image, r, 0, 64)
			var orange := _at(image, r, 0, -64)
			_check(cyan.b > cyan.r and orange.r > orange.b, "Furnace goal orientation")
		"safat":
			var jet := _at(image, r, 84, 60)
			_check(jet.get_luminance() > 0.4, "Freighter projected into SE quadrant")
		"junkyard":
			var ramp := _at(image, r, 0, -40)
			_check(ramp.r > ramp.b, "north kicker")
		"wafra":
			var bridge := _at(image, r, 224, -480)
			var riverbed := _at(image, r, 224, -460)
			_check(bridge.g > riverbed.g, "causeway above the dry channel")

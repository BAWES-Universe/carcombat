extends SceneTree
## Real level geometry, no GPU readback. Run with
## godot --headless --path . -s tools/atlas_test.gd
const ATLAS := preload("res://scripts/ui/arena_atlas.gd")
const CHART := preload("res://scripts/ui/frontier_chart.gd")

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
		if def.id in ["wafra", "jal"]:
			_verify_labels(game, sheet, titles)
		_verify_projection(ATLAS.new().render(def, world), def)
		game.main.queue_free()
		await process_frame
	print("ATLAS_TEST maps=", MapRegistry.ids().size(), " failures=", _failed)
	quit(_failed)


func _verify_labels(game: Session, sheet: Dictionary, titles: Dictionary) -> void:
	var id := game.map.id
	_check(sheet.texture.get_width() >= 1024, id + " large-map detail")
	_check(titles.size() == 15, id + " all towns and relays")
	# Check P2's moving caption independent of a storm or any P1 position.
	var chart := CHART.new(null, game, 1, true)
	chart._sheet = sheet
	for zone in game.map.zones_of_type("district") + game.map.zones_of_type("poi"):
		chart._here = Vector2(zone.pos.x, zone.pos.z)
		_check(titles.get(zone.name) == chart._here and chart._location() == zone.name, zone.name)
	if id == "jal":
		chart._here = Vector2(16, 352)
		_check(chart._location() == "SALT BASIN", "salt flats")
		chart._here = Vector2(180, -640)
		_check(chart._location() == "NORTH SHELF", "northern high ground")
		chart._here = Vector2.from_angle(0.4) * 832
		_check(chart._location() == "RIDGE ROAD", "ridge loop outside town")
		chart._here = Vector2(900, 930)
		_check(chart._location() == "BAY RIM", "Kuwait Bay")
	else:
		chart._here = Vector2(640, 356)
		_check(chart._location() == "PIVOT FIELDS", "farm belt")
		chart._here = Vector2(224, -480)
		chart._car = Node3D.new()
		game.main.add_child(chart._car)
		chart._car.position = Vector3(224, -8, -480)
		_check(chart._location() == "WADI", "under the bridge")
		chart._car.position.y = 1
		_check(chart._location() == "CAUSEWAY", "on the bridge")
	chart.free()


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
		"jal":
			var crest := _at(image, r, 180, -640)
			var basin := _at(image, r, 16, 352)
			_check(crest.r > crest.b and basin.b > basin.r, "warm shelf and cool salt flats")
			_check(_at(image, r, 56, -888).get_luminance() > 0.45, "Sky Array above the shelf")
			var trail := _at(image, r, 380, 380)
			var road := _at(image, r, 350, 0)
			_check(trail.r > trail.g and road.g > road.r, "gravel and tarmac distinguished")
			for z: int in [0, 832]:
				var span := _at(image, r, 0, z + 50)
				var ramp := _at(image, r, 0, z + 90)
				var cut := _at(image, r, 0, z)
				_check(span.g > cut.g and ramp.r > ramp.b, "flyover, ramp and underpass at %d" % z)

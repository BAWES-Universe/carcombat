extends RefCounted
## Acknowledge the launch on the very next swap. The Garage has just exited
## and the new scene isn't in the tree yet. Submit only one 2D frame here.
## No extra world, timer, artificial countdown or "press to continue".
const D := preload("res://scripts/ui/race_instruments.gd")
const ART := preload("res://scripts/ui/driver_faces.gd")
const STENCIL := preload("res://assets/fonts/black_ops_one.ttf")
const PANEL := preload("res://scripts/ui/garage_panel.gd")
const BRIEF := preload("res://scripts/ui/arena_brief.gd")


static func show_between(tree: SceneTree, options: Dictionary) -> void:
	if DisplayServer.get_name() == "headless" or tree.current_scene != null:
		return
	var id := "furnace" if options.get("mode") == "heatball" else str(options.get("map", ""))
	var arena := MapRegistry.get_def(id)
	if not arena or not ResourceLoader.exists(arena.thumbnail):
		return
	# The destination can change while joining by code. Don't name an arena
	# until the server returns it. The first screen after a join is the lobby.
	var online := options.has("online")
	var shot: Texture2D = load(arena.thumbnail)
	var ids: Array = options.get("garage_ids", [])
	var art: Array[Texture2D] = []
	var names := PackedStringArray()
	for driver in ids.slice(0, 2):
		if driver in CarRoster.ORDER:
			var portrait := ART.print_for(driver)
			if portrait:
				art.append(portrait)
				names.append(CarRoster.info(driver).driver)
	var ci := RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(ci, tree.root.find_world_2d().canvas)
	RenderingServer.canvas_item_set_z_index(ci, 4000)
	RenderingServer.canvas_item_add_texture_rect(ci, Rect2(0, 0, 1280, 720), shot.get_rid(), false, Color("e4e5ed"))
	_shade(ci, 0, 720, Color(D.INK, 0.0), Color(D.INK, .65))
	if not art.is_empty():
		if art.size() == 2:
			RenderingServer.canvas_item_add_texture_rect(ci, Rect2(792, 60, 570, 570), art[1].get_rid())
		var left := 446 if art.size() == 2 else 620
		RenderingServer.canvas_item_add_texture_rect(ci, Rect2(left, 12, 668, 668), art[0].get_rid())
	_shade(ci, 354, 645, Color(D.INK, 0), D.INK)
	RenderingServer.canvas_item_add_rect(ci, Rect2(0, 645, 1280, 75), D.INK)
	var title := "ONLINE GARAGE" if online else arena.display_name.to_upper()
	var size := 82
	while size > 40 and STENCIL.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 1120:
		size -= 2
	STENCIL.draw_string(ci, Vector2(50, 597), title, HORIZONTAL_ALIGNMENT_LEFT, -1, size, D.IVORY)
	for i in 3:
		var p := Vector2(57 + i * 15, 469)
		RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([p + Vector2(12, 0), p + Vector2(22, 0),
			p + Vector2(10, 30), p + Vector2(0, 30)]), PackedColorArray([D.HOT]))
	var event: String = PANEL.MODES.get(options.get("mode", ""), "JUNKYARD HEAT")
	var label := "KUWAIT    /    " + ("ONLINE" if online else event + "    /    " + BRIEF.diameter(arena))
	D.SMALL.draw_string(ci, Vector2(123, 497), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, D.GOLD)
	RenderingServer.canvas_item_add_rect(ci, Rect2(55, 640, 1170, 2), Color("465366"))
	D.SMALL.draw_string(ci, Vector2(55, 693), "CONNECTING" if online else "LOADING", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, D.STEEL)
	D.SMALL.draw_string(ci, Vector2(400, 693), "   /   ".join(names), HORIZONTAL_ALIGNMENT_RIGHT, 825, 26, D.IVORY)
	RenderingServer.force_draw()
	RenderingServer.free_rid(ci)


static func _shade(ci: RID, top: int, bottom: int, a: Color, b: Color) -> void:
	RenderingServer.canvas_item_add_polygon(ci, PackedVector2Array([
		Vector2(0, top), Vector2(1280, top), Vector2(1280, bottom), Vector2(0, bottom)
	]), PackedColorArray([a, a, b, b]))

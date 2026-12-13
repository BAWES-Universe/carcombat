extends RefCounted
## The Six. Crop six stage portraits into a single continuous gatefold.
const D := preload("res://scripts/ui/ui_theme.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
const TEXT := preload("res://scripts/audio/driver_lines.gd")
const ROLES := ["MECHANIC", "NIGHT COURIER", "PORT WELDER", "PATHFINDER", "ANGLER", "CHEMIST"]
const STRIP := Rect2(40, 106, 1200, 454)


static func at(point: Vector2) -> int:
	return int((point.x - STRIP.position.x) / 200) if STRIP.has_point(point) else -1


static func draw(ci: Control, index: int, age: float) -> void:
	var pad := D.using_pad()
	D.backdrop(ci)
	D.heading(ci, "THE SIX", "KUWAIT    /    NIGHT SHIFT     +965")
	for i in CarRoster.ORDER.size():
		var id: String = CarRoster.ORDER[i]
		var bio := CarRoster.info(id)
		var x := 40 + 200 * i
		var selected := i == index
		var tint: Color = bio.accent
		var panel := Rect2(x, 106, 197, 454)
		D.fade(ci, panel, tint.darkened(0.56), D.INK, false)
		D.type(ci, Vector2(x + 10, 229), "%02d" % bio.number, 146, Color(tint, 0.40), true)
		var art := FACES.print_for(id)
		var crop: Rect2 = FACES.CROPS[id]
		var lift := 0.0
		if selected and not UserSettings.reduced_motion:
			lift = 12.0 * (1.0 - exp(-age * 10.0)) + sin(age * 3) * 1.8
		var slot := Rect2(x, 159 - lift, 197, 305 + lift)
		var width := slot.size.x / slot.size.y
		var u := clampf(crop.get_center().x - width / 2, 0, 1 - width)
		ci.draw_texture_rect_region(art, slot, Rect2(u * art.get_width(), 0, width * art.get_width(), art.get_height()))
		D.fade(ci, Rect2(x, 359, 197, 105), Color(D.INK, 0), D.INK, false)
		ci.draw_rect(Rect2(x, 464, 197, 96), D.INK)
		D.type(ci, Vector2(x + 13, 447), bio.driver, 40, D.IVORY, true)
		D.type(ci, Vector2(x + 14, 478), bio.district, 19, tint)
		D.type(ci, Vector2(x + 14, 504), ROLES[i], 17, D.SOFT)
		D.plate(ci, Rect2(x, 519, 197, 41), tint if selected else tint.darkened(0.7), 7)
		D.type(ci, Vector2(x + 15, 547), bio.name, 23, D.INK if selected else D.IVORY, true)
		if selected or at(ci.get_local_mouse_position()) == i:
			ci.draw_rect(panel.grow(-1.5), tint if selected else D.SOFT, false, 3)
	var current: String = CarRoster.ORDER[index]
	var ink: Color = CarRoster.info(current).accent
	HudIcons.draw_emblem(ci, CarRoster.info(current).emblem, Vector2(72, 603), 24, ink)
	D.type(ci, Vector2(118, 612), "“%s”" % TEXT.LINES[current].pick, 26, D.IVORY)
	ci.draw_rect(Rect2(40, 647, 1197, 1), Color(D.IVORY, 0.28))
	D.prompt(ci, Vector2(55, 681), "B" if pad else "ESC", "BACK")
	D.prompt(ci, Vector2(268, 681), "D-PAD" if pad else "LEFT / RIGHT", "DRIVER")
	D.prompt(ci, Vector2(954, 681), "A" if pad else "ENTER", "DRIVER STORY", ink)

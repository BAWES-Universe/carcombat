extends RefCounted
## Shared vector key for the field guide and in-motion instruments. All signs
## have a dark keyline and a shape as well as a colour (720p design pixels).
const D := preload("res://scripts/ui/race_instruments.gd")
const SIGNS := preload("res://scripts/ui/supply_labels.gd")
const SAFE := Color("88ffd6")
const PIN := Color("ffa5f0")
const RIVAL := Color("ff584d")
const LINE := Color("375566")
const PANEL := Color("0b1926fa")


static func panel(ci: Control, at: Vector2, r: float, small: bool) -> void:
	var width := 2 * r + (308 if small else 345)
	var frame := Rect2(at - Vector2(r + 25, r + 25), Vector2(width, 2 * r + 50))
	UITheme.plate(ci, frame.grow(2), LINE, 18)
	UITheme.plate(ci, frame, PANEL, 18)
	var top := at + Vector2(r + 25, -r - 10)
	ci.draw_line(top, top + Vector2(0, 2 * r + 20), LINE)
	ci.draw_line(frame.position + Vector2(19, 0), frame.position + Vector2(116, 0), D.CYAN, 3)


static func bezel(ci: Control, at: Vector2, r: float, yaw: float, large: bool) -> void:
	ci.draw_arc(at, r, 0, TAU, 100, Color("90c0ce"), 1.4, true)
	var ticks := 48 if large else 32
	var majors := PackedVector2Array()
	var minors := PackedVector2Array()
	for i in ticks:
		var dir := Vector2.UP.rotated(i * TAU / ticks - yaw)
		var major := i % 4 == 0
		var points := majors if major else minors
		points.append(at + dir * (r + 2))
		points.append(at + dir * (r + (7 if major else 4.5)))
	ci.draw_multiline(majors, D.STEEL, 2, true)
	ci.draw_multiline(minors, LINE, 1, true)
	if not large:
		ci.draw_arc(at, r + 5, -PI * 0.575, -PI * 0.425, 14, D.CYAN, 3, true)
	for i in (4 if large else 1):
		var point := at + Vector2.UP.rotated(i * PI * 0.5 - yaw) * (r + 9)
		ci.draw_circle(point, 10, D.INK, true, -1, true)
		D.label(ci, point, ["N", "E", "S", "W"][i], 15, D.GOLD if i == 0 else D.IVORY, D.SMALL)


static func driver(ci: Control, p: Vector2, yaw: float) -> void:
	var f := Vector2.UP.rotated(yaw)
	var s := f.orthogonal()
	var shape := PackedVector2Array([p + f * 13, p - f * 9 + s * 9, p - f * 5, p - f * 9 - s * 9])
	ci.draw_circle(p, 12, Color(D.INK, 0.76), true, -1, true)
	ci.draw_arc(p, 13, f.angle() + 0.87, f.angle() + TAU - 0.87, 24, D.CYAN, 2, true)
	ci.draw_colored_polygon(shape, D.IVORY)
	shape.append(shape[0])
	ci.draw_polyline(shape, D.INK, 1.5, true)


static func chevron(ci: Control, at: Vector2, dir: Vector2, r: float, tint: Color, extent := 6.0) -> void:
	var tip := at + dir.normalized() * r
	var v := dir.normalized() * extent
	var pts := PackedVector2Array([tip - v + v.orthogonal(), tip, tip - v - v.orthogonal()])
	ci.draw_polyline(pts, D.INK, 6, true)
	ci.draw_polyline(pts, tint, 3, true)


static func contact(ci: Control, p: Vector2, nose: Vector2, friendly: bool, locked: bool, crown: bool, height: float) -> void:
	var col := D.CYAN if friendly else RIVAL
	if locked or crown:
		ci.draw_circle(p, 10, Color(D.INK, 0.85), true, -1, true)
		ci.draw_arc(p, 10, 0, TAU, 24, D.GOLD, 1.9, true)
	if crown:
		HudIcons.draw(ci, "crown", p, 8, D.GOLD)
	elif friendly:
		ci.draw_circle(p, 7, D.INK, true, -1, true)
		ci.draw_circle(p, 5, col, true, -1, true)
		ci.draw_line(p, p + nose * 7, D.INK, 2.3, true)
	else:
		var f := Vector2.UP if nose.is_zero_approx() else nose
		var side := f.orthogonal() * 6
		var pts := PackedVector2Array([p + f * 9, p - f * 5 + side, p - f * 5 - side])
		ci.draw_colored_polygon(pts, col)
		pts.append(pts[0])
		ci.draw_polyline(pts, D.INK, 1.8, true)
	level(ci, p, height)


static func level(ci: Control, p: Vector2, height: float) -> void:
	if absf(height) >= 4.0:
		chevron(ci, p, Vector2.UP * signf(height), 13, D.IVORY, 3.5)


static func route(ci: Control, p: Vector2, opened: bool) -> void:
	ci.draw_circle(p, 9, D.INK, true, -1, true)
	for side in [-1, 1]:
		var dir: Vector2 = Vector2.RIGHT * side
		if opened:
			chevron(ci, p, dir, 6, D.CYAN, 4)
		else:
			chevron(ci, p, -dir, -1, D.GOLD, 4)


static func eye(ci: Control, p: Vector2) -> void:
	ci.draw_circle(p, 5, D.INK)
	ci.draw_circle(p, 3, SAFE)


static func ball(ci: Control, p: Vector2, height: float) -> void:
	ci.draw_circle(p, 9, D.INK, true, -1, true)
	ci.draw_circle(p, 7, D.GOLD, true, -1, true)
	ci.draw_circle(p, 3, D.IVORY, true, -1, true)
	level(ci, p, height)


static func pin(ci: Control, p: Vector2, tint: Color) -> void:
	var v := Vector2.UP
	var t := p + v * 6
	ci.draw_line(t, p, D.INK, 6)
	ci.draw_line(t, p, tint, 3)
	ci.draw_circle(t, 8, D.INK, true, -1, true)
	ci.draw_circle(t, 6, tint, true, -1, true)
	ci.draw_circle(t, 2.5, D.INK, true, -1, true)


static func cursor(ci: Control, p: Vector2, fraction: float) -> void:
	D.brackets(ci, p, Vector2.ONE * 16, 5, PIN)
	if fraction > 0:
		ci.draw_arc(p, 14, -PI * 0.5, TAU * fraction - PI * 0.5, 32, PIN, 3.5, true)


## Clip each course segment to the circular aperture in screen space. Simply
## clamping the endpoints bends the path and points at the wrong gate.
static func segment(ci: Control, a: Vector2, b: Vector2, center: Vector2, r: float, tint: Color) -> void:
	var d := a.direction_to(b)
	var offset := a - center
	var h := offset.dot(d)
	var disc := h * h + r * r - offset.length_squared()
	if disc <= 0:
		return
	var start := maxf(0, -h - sqrt(disc))
	var end := minf(a.distance_to(b), -h + sqrt(disc))
	if end > start:
		ci.draw_line(a + d * start, a + d * end, Color(D.INK, 0.75), 4, true)
		ci.draw_line(a + d * start, a + d * end, tint, 1.8, true)


static func labels(ci: Control, sites: Array, at: Vector2, r: float, span: float, car: Vector2, small: bool, pads: Array) -> void:
	var px := 12 if small else 15
	var occupied := [Rect2(car - Vector2.ONE * 15, Vector2.ONE * 30)]
	for site in sites:
		var loc: Vector2 = at + site.pos * r / span
		var width := D.SMALL.get_string_size(site.name, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x + 12
		var box := Rect2(0, 0, width, px + 6)
		var rise := 15 if small else 25
		for n in [-1, 1, -2, 2, -3, 3]:
			var center := loc + Vector2(0, rise * n)
			box.position = center - box.size * 0.5
			var edge := (center - at).abs() + box.size * 0.5
			if edge.length() > r + 5:
				continue
			var ok := true
			# Prefer a clear label, even if a longer leader line is needed.
			if abs(n) < 2:
				for reserved in pads:
					if box.intersects(reserved):
						ok = false
						break
			for used in occupied:
				if box.intersects(used):
					ok = false
					break
			if not ok:
				continue
			occupied.append(box)
			ci.draw_line(loc, center, Color(D.IVORY, 0.65), 1.0)
			ci.draw_circle(loc, 2, D.IVORY)
			D.field(ci, box, Color("07121edc"), 3)
			D.label(ci, center, site.name, px, D.IVORY, D.SMALL)
			break


static func caption(ci: Control, at: Vector2, r: float, key: String, place: String, goal: Dictionary, origin: Vector2) -> void:
	var p := at + Vector2(0, r + 32)
	var title := "MAP   /   " + place
	var width := ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	width = maxf(164, width + UITheme.PADS.width(key, 20) + 34)
	p.x = minf(p.x, at.x + r + 20 - width * 0.5)
	D.field(ci, Rect2(p - Vector2(width * 0.5, 14), Vector2(width, 30)), PANEL)
	UITheme.hint_row(ci, p, [key], [title], D.IVORY, 13)
	if not goal.is_empty():
		var what := "%s    %d M" % [goal.name, ceili(origin.distance_to(goal.pos))]
		var foot := p + Vector2(-6, 27)
		D.field(ci, Rect2(foot - Vector2(width * 0.5 - 4, 12), Vector2(width - 8, 24)), PANEL)
		D.label(ci, foot, what, 15, goal.color, D.SMALL)


static func legend(ci: Control, p: Vector2, info: Dictionary) -> void:
	var compact: bool = info.split
	var top := -115 if compact else -217
	var size := 24 if compact else 30
	while size > 16 and HudIcons.display_font().get_string_size(info.arena, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 222:
		size -= 1
	D.label(ci, p + Vector2(0, top), info.arena, size, D.IVORY)
	var width := roundi(info.span * 2 / 1.04)
	var scale := "%.1f KM" % (width / 1000.0) if width >= 1000 else "%d M" % width
	D.label(ci, p + Vector2(0, top + 26), "%s    /    %s" % [info.place, scale], 15, D.GOLD, D.SMALL)
	var row := p + Vector2(0, top + 58)
	driver(ci, row - Vector2(93, 0), 0)
	D.label(ci, row - Vector2(57, 0), "YOU", 15, D.IVORY)
	if info.mode == "rush":
		D.label(ci, row + Vector2(37, 0), "GATE  %02d / %02d" % [mini(info.total, info.cleared + 1), info.total], 19, D.GOLD)
	else:
		contact(ci, row - Vector2(18, 0), Vector2.UP, false, false, false, 0.0)
		D.label(ci, row + Vector2(17, 0), "RIVAL", 15, RIVAL)
		if info.team:
			contact(ci, row + Vector2(58, 0), Vector2.UP, true, false, false, 0.0)
			D.label(ci, row + Vector2(91, 0), "ALLY", 15, D.CYAN)
		else:
			contact(ci, row + Vector2(58, 0), Vector2.UP, false, true, info.mode == "bounty", 0.0)
			D.label(ci, row + Vector2(91, 0), "MARK" if info.mode == "bounty" else "LOCK", 15, D.GOLD)
	if not compact:
		_details(ci, p, info)
	elif info.mode == "heatball":
		ball(ci, p - Vector2(80, 22), 0)
		D.label(ci, p - Vector2(45, 22), "BALL", 16, D.GOLD)
		SIGNS.draw(ci, "heat", p + Vector2(27, -22), 12)
		D.label(ci, p + Vector2(65, -22), "HEAT", 16, D.HOT)
	else:
		for i in 4:
			SIGNS.draw(ci, ["repair", "shield", "power", "heat"][i], p + Vector2(i * 40 - 60, -22), 12)
	var base := p + Vector2(0, 29 if compact else 128)
	D.field(ci, Rect2(base - Vector2(113, 24), Vector2(226, 49)), Color("243143"), 5)
	var selection: Dictionary = info.selected
	var what: String = "CLEAR PIN" if info.clearing else selection.name
	var distance := roundi(Vector2(info.here).distance_to(selection.pos))
	pin(ci, base - Vector2(90, -3), PIN)
	UITheme.type(ci, base + Vector2(-72, 6), what, 17, PIN, true)
	ci.draw_string(D.SMALL, base + Vector2(21, 6), "%d M" % distance, HORIZONTAL_ALIGNMENT_RIGHT, 77, 16, D.IVORY)
	D.label(ci, base + Vector2(0, 42), "%s   /   MOVE CURSOR" % info.input, 14, D.STEEL, D.SMALL)
	var action := "TAP CLOSE    HOLD PIN"
	if info.clearing:
		action = "TAP CLOSE    HOLD CLEAR"
	if UITheme.PADS.width(info.key, 20) > 48:
		action = "HOLD CLEAR" if info.clearing else "HOLD PIN"
	if info.wheel:
		action = "CLEAR PIN" if info.clearing else "PIN + CLOSE"
	UITheme.hint_row(ci, base + Vector2(0, 71), [info.key], [action], D.IVORY, 13)


static func _details(ci: Control, p: Vector2, info: Dictionary) -> void:
	ci.draw_line(p + Vector2(-109, -132), p + Vector2(109, -132), LINE)
	if info.storm:
		var line := p + Vector2(-98, -106)
		ci.draw_arc(line, 8, 0, TAU, 24, D.GOLD, 2, true)
		D.label(ci, line + Vector2(41, 0), "STORM", 16, D.GOLD)
		for i in 6:
			ci.draw_arc(line + Vector2(105, 0), 8, TAU * i / 6, TAU * (i + 0.6) / 6, 3, SAFE, 2, true)
		D.label(ci, line + Vector2(151, 0), "NEXT EYE", 16, SAFE)
		D.label(ci, p - Vector2(0, 77), "RIVAL RANGE    /    200 M", 15, D.STEEL, D.SMALL)
	elif info.mode == "rush":
		D.label(ci, p - Vector2(0, 87), "965 RUSH", 25, D.IVORY)
		D.label(ci, p - Vector2(0, 41), "%02d    CLEARED" % info.cleared, 17, D.CYAN)
		D.label(ci, p - Vector2(0, 10), "NEXT GATE", 17, D.GOLD)
		D.label(ci, p + Vector2(0, 21), "%02d    TO GO" % (info.total - info.cleared), 17, D.STEEL)
		return
	elif info.mode == "heatball":
		ball(ci, p - Vector2(69, 89), 0)
		D.label(ci, p - Vector2(0, 89), "HEATBALL", 21, D.GOLD)
	else:
		level(ci, p - Vector2(76, 92), 6)
		D.label(ci, p - Vector2(35, 102), "ABOVE", 16, D.IVORY)
		level(ci, p + Vector2(30, -111), -5)
		D.label(ci, p + Vector2(71, -102), "BELOW", 16, D.IVORY)
	if info.routes and not info.storm:
		route(ci, p - Vector2(76, 76), false)
		D.label(ci, p - Vector2(35, 76), "BLOCKED", 15, D.GOLD)
		route(ci, p + Vector2(30, -76), true)
		D.label(ci, p + Vector2(71, -76), "OPEN", 15, D.CYAN)
	D.label(ci, p - Vector2(0, 48), "NEAREST SUPPLIES", 16, D.STEEL, D.SMALL)
	var kinds := ["heat"] if info.mode == "heatball" else ["repair", "shield", "power", "heat"]
	for i in kinds.size():
		var loc := p + Vector2(-93, -15 + i * 31)
		var kind: String = kinds[i]
		SIGNS.draw(ci, kind, loc, 13)
		UITheme.type(ci, loc + Vector2(23, 5), kind.to_upper(), 16, D.IVORY, true)
		var text := "—"
		if kind in info.nearest:
			text = "%d M" % roundi(Vector2(info.here).distance_to(info.nearest[kind]))
		ci.draw_string(D.SMALL, loc + Vector2(124, 5), text, HORIZONTAL_ALIGNMENT_RIGHT, 73, 16, D.CYAN)

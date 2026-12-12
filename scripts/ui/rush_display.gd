extends CanvasLayer

## Reference canvas shared with the combat cluster.
const D := preload("res://scripts/ui/ui_theme.gd")
const BOOK := preload("res://scripts/game/rush_records.gd")
const PANEL := Color("08121dec")
var game
var ui := Control.new()
var _font := HudIcons.display_font()


func _ready() -> void:
	layer = 6
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	ui.draw.connect(_draw)


func _process(_delta: float) -> void:
	ui.queue_redraw()


func _center(p: Vector2, s: String, px: int, color: Color) -> void:
	var size := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	D.type(ui, p - Vector2(size.x * 0.5, 0), s, px, color, true)


func _draw() -> void:
	var r := ui.size / Vector2(1280, 720)
	ui.draw_set_transform(Vector2.ZERO, 0, r)
	if game.state == GameMode.ENDED:
		_finish()
		return
	var id: String = game.map.id
	var count: int = game.gates.size()
	var car: Node3D = game.player_car
	var current: Vector3 = game.gates[game.index]
	var offset := current - car.global_position
	var meters := roundi(offset.length())
	var remaining: int = BOOK.medal(id, game.elapsed) if game.elapsed > 0 else 3
	D.plate(ui, Rect2(32, 25, 296, 80), PANEL)
	D.slashes(ui, Vector2(56, 43), 19, 3, D.HOT)
	D.type(ui, Vector2(87, 63), "965 RUSH", 26, D.IVORY, true)
	D.type(ui, Vector2(245, 60), "%d / 3" % (game.tour.size() + 1), 15, D.ICE)
	D.type(ui, Vector2(48, 89), game.map.display_name.to_upper(), 17, D.GOLD)
	D.plate(ui, Rect2(464, 21, 352, 83), PANEL)
	_center(Vector2(640, 68), BOOK.stamp(game.elapsed), 44, D.IVORY)
	var w := 305.0 / count
	for n in count:
		var col := D.ICE if n < game.index else (D.GOLD if n == game.index else Color("49505d"))
		D.plate(ui, Rect2(486 + n * w, 82, w - 4, 9), col, 3)
	if remaining:
		var target: float = BOOK.COURSES[id].limits[3 - remaining]
		D.plate(ui, Rect2(541, 107, 198, 32), PANEL)
		_center(Vector2(640, 129), "%s   %02d s" % [BOOK.NAMES[remaining], int(target)], 17, BOOK.MEDALS[remaining])
	if game.record:
		D.plate(ui, Rect2(32, 111, 239, 33), PANEL)
		D.type(ui, Vector2(46, 134), "BEST   " + BOOK.stamp(game.record.time), 16, D.ICE)
	_map(car, current)
	# Speed and boost show in one instrument. Every timing gate refuels.
	D.plate(ui, Rect2(33, 590, 224, 99), PANEL)
	D.type(ui, Vector2(57, 652), "%03d" % roundi(game.player_car.speed_kmh), 55, D.IVORY, true)
	D.type(ui, Vector2(184, 650), "KM/H", 15, D.SOFT)
	for i in 12:
		D.plate(
			ui,
			Rect2(53 + i * 15.5, 663, 13, 11),
			D.HOT if game.player_car.heat > i * 100.0 / 12.0 else Color("474e5a"),
			3
		)
	var pad := not Input.get_connected_joypads().is_empty()
	D.plate(ui, Rect2(1030, 638, 215, 48), PANEL)
	D.prompt(ui, Vector2(1052, 662), "Y" if pad else "R", "RESTART", D.IVORY)
	if game.state == GameMode.COUNTDOWN:
		D.plate(ui, Rect2(551, 227, 178, 123), PANEL)
		_center(Vector2(640, 326), str(ceili(game.countdown_left)), 101, D.GOLD)
		return
	_pointer(offset, meters, current, r)
	var age: float = game.elapsed - game.last_gate_time
	if age < 1.1:
		D.plate(ui, Rect2(512, 525, 256, 48), PANEL)
		var delta_text := "%+.2f s" % game.split_delta if game.record else "+24 BOOST"
		_center(Vector2(640, 558), delta_text, 26, D.HOT if game.split_delta > 0 and game.record else D.ICE)


func _pointer(offset: Vector3, meters: int, target: Vector3, scale: Vector2) -> void:
	var cam: Camera3D = game.cam
	var local := cam.global_basis.inverse() * offset
	var p := Vector2(640, 180)
	if local.z < 0.0 and not cam.is_position_behind(target):
		p = cam.unproject_position(target + Vector3.UP * 4.6) / scale
		p.x = clampf(p.x, 98, 1182)
		p.y = clampf(p.y, 177, 415)
	else:
		p = Vector2(1130 if local.x >= 0.0 else 150, 348)
	var a := atan2(local.x, -local.z)
	var up := "  UP" if offset.y > 4 else ("  DOWN" if offset.y < -5 else "")
	D.plate(ui, Rect2(p - Vector2(83, 21), Vector2(166, 42)), PANEL)
	var arrow := p - Vector2(58, 0)
	var v := Vector2.UP.rotated(a)
	var w := v.orthogonal()
	ui.draw_colored_polygon(
		PackedVector2Array([arrow + v * 15, arrow + w * 11 - v * 10, arrow - v * 4, arrow - w * 11 - v * 10]), D.GOLD
	)
	_center(p + Vector2(15, 6), "%dm%s" % [meters, up], 16, D.IVORY)
	ui.draw_colored_polygon(PackedVector2Array([p + Vector2(-10, 21), p + Vector2(10, 21), p + Vector2(0, 34)]), D.GOLD)


func _map(car: Node3D, target: Vector3) -> void:
	var c := Vector2(1151, 116)
	var scale := 0.81
	ui.draw_circle(c, 95, PANEL)
	ui.draw_arc(c, 95, 0, TAU, 70, D.SOFT, 1.5, true)
	var prev := c + Vector2(game.start.x, game.start.z) * scale
	for i in game.gates.size():
		var g: Vector3 = game.gates[i]
		var p := c + Vector2(g.x, g.z) * scale
		var col := D.GOLD if g == target else (D.ICE if i < game.index else Color("75889d"))
		ui.draw_line(prev, p, col, 2.5, true)
		ui.draw_circle(p, 6 if g == target else 3, col)
		prev = p
	var loc := c + Vector2(car.global_position.x, car.global_position.z) * scale
	var v := Vector2(-car.global_basis.z.x, -car.global_basis.z.z).normalized()
	ui.draw_circle(loc, 9, D.INK)
	var w := v.orthogonal()
	ui.draw_colored_polygon(PackedVector2Array([loc + v * 11, loc + w * 7 - v * 6, loc - w * 7 - v * 6]), D.IVORY)
	D.plate(ui, Rect2(1062, 210, 177, 33), PANEL)
	_center(Vector2(1151, 233), "GATE  %02d / %02d" % [game.index + 1, game.gates.size()], 18, D.GOLD)


func _finish() -> void:
	var rows: Array = game.tour + [{"id": game.map.id, "time": game.elapsed}]
	var done := rows.size() == 3
	var grade := BOOK.medal(game.map.id, game.elapsed)
	var col: Color = BOOK.MEDALS[grade]
	ui.draw_rect(Rect2(0, 0, 1280, 720), Color("050c16a5"))
	D.plate(ui, Rect2(284, 69, 712, 581), PANEL, 30)
	D.slashes(ui, Vector2(338, 111), 35, 3, D.HOT)
	D.type(ui, Vector2(401, 145), "965   /   " + ("TOUR COMPLETE" if done else "STAGE CLEAR"), 39, D.IVORY, true)
	_center(Vector2(640, 239), BOOK.stamp(game.elapsed), 76, col)
	_center(Vector2(640, 282), BOOK.NAMES[grade] + ("    /    NEW BEST" if game.improved else ""), 24, col)
	var sum := 0.0
	for i in rows.size():
		var row = rows[i]
		sum += row.time
		var y := 346 + 48 * i
		var tint: Color = BOOK.MEDALS[BOOK.medal(row.id, row.time)]
		D.plate(ui, Rect2(338, y - 29, 603, 42), Color("1c2b3c"))
		ui.draw_circle(Vector2(366, y - 8), 9, tint)
		D.type(ui, Vector2(399, y), MapRegistry.get_def(row.id).display_name.to_upper(), 20, D.IVORY, true)
		D.type(ui, Vector2(756, y), BOOK.stamp(row.time), 21, D.ICE, true)
	_center(Vector2(640, 518), "TOTAL    " + BOOK.stamp(sum), 24, D.IVORY)
	var pad := not Input.get_connected_joypads().is_empty()
	D.prompt(ui, Vector2(346, 590), "Y" if pad else "R", "RETRY")
	D.prompt(ui, Vector2(554, 590), "A" if pad else "ENTER", "NEW TOUR" if done else "NEXT STAGE", D.GOLD)
	D.prompt(ui, Vector2(804, 590), "START" if pad else "ESC", "MENU")

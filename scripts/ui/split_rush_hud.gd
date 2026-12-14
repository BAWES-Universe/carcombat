extends "res://scripts/ui/rush_display.gd"
## Timing strip per seat. Keep the road centre and minimap clear.
const DASH := preload("res://scripts/ui/race_instruments.gd")


func _process(_delta: float) -> void:
	# Private races never query the solo friends leaderboard.
	ui.queue_redraw()


func _draw() -> void:
	var scale := ui.size / Vector2(1280, 720)
	ui.draw_set_transform(Vector2.ZERO, 0, scale)
	if game.state == GameMode.ENDED:
		_podium()
		return
	for seat in 2:
		ui.draw_set_transform(Vector2(0, seat * 360 * scale.y), 0, scale)
		_lane(seat)
	ui.draw_set_transform(Vector2.ZERO, 0, scale)
	ui.draw_rect(Rect2(0, 358, 1280, 4), D.INK)
	D.plate(ui, Rect2(494, 340, 292, 40), PANEL)
	var label := "965 RUSH    /    STAGE %d OF 3" % (game.tour.size() + 1)
	if is_finite(game.deadline):
		label = "FINISH IN    %02d s" % ceili(game.deadline - game.elapsed)
	DASH.label(ui, Vector2(640, 360), label, 21, D.GOLD)


func _lane(seat: int) -> void:
	var car: CarController = game.cars[seat]
	var tint: Color = FurnaceBay.COLORS[seat]
	var n: int = game.indexes[seat]
	var finished: bool = game.times[seat] > 0
	var time: float = game.times[seat] if finished else game.elapsed
	D.plate(ui, Rect2(23, 20, 290, 72), PANEL)
	D.plate(ui, Rect2(23, 20, 68, 72), tint)
	DASH.label(ui, Vector2(56, 56), "P%d" % (seat+1), 31, D.INK)
	DASH.label(ui, Vector2(195, 46), BOOK.stamp(time), 35, D.IVORY)
	var w: float = 184.0 / game.gates.size()
	for j in game.gates.size():
		var col := tint if j < n else (D.GOLD if j == n else Color("46576a"))
		D.plate(ui, Rect2(106 + w*j, 69, w - 3, 9), col, 2)
	D.plate(ui, Rect2(24, 276, 228, 60), PANEL)
	DASH.label(ui, Vector2(139, 297), "%03d   KM/H" % roundi(absf(car.speed_kmh)), 26, D.IVORY)
	for j in 12:
		D.plate(ui, Rect2(46+j*15.5, 316, 13, 9), D.HOT if car.heat > j*car.heat_max/12.0 else Color("474e5a"), 2)
	if game.state == GameMode.COUNTDOWN:
		DASH.label(ui, Vector2(640, 156), str(ceili(game.countdown_left)), 82, D.GOLD, null, 6)
		return
	if finished:
		D.plate(ui, Rect2(498, 99, 284, 77), PANEL)
		DASH.label(ui, Vector2(640, 137), "FINISHED", 44, tint)
		return
	var current: Vector3 = game.gates[n]
	var offset := current - car.global_position
	var local: Vector3 = game.cameras[seat].global_basis.inverse() * offset
	var arrow := Vector2(538, 61)
	var v := Vector2.UP.rotated(atan2(local.x, -local.z))
	var wdir := v.orthogonal()
	D.plate(ui, Rect2(502, 40, 276, 42), PANEL)
	ui.draw_colored_polygon(PackedVector2Array([arrow + v * 16, arrow + wdir * 12 - v * 11,
		arrow - v * 4, arrow - wdir * 12 - v * 11]), D.GOLD)
	var elevation := " UP" if offset.y > 4 else (" DOWN" if offset.y < -5 else "")
	DASH.label(ui, Vector2(657, 61), "GATE %02d   /   %d M%s" % [n+1, roundi(offset.length()), elevation], 20, D.IVORY)
	var both := mini(n, game.indexes[1-seat])
	if both:
		var gap: float = game.checkpoints[seat][both-1] - game.checkpoints[1-seat][both-1]
		D.plate(ui, Rect2(39, 100, 258, 35), PANEL)
		DASH.label(ui, Vector2(168, 118), "GATE %02d     %+.2f s" % [both, gap], 19, D.ICE if gap <= 0 else D.HOT)


func _podium() -> void:
	var totals: Array = game.totals()
	var done: bool = game.tour.size() == 2
	var result: Array = totals if done else game.times
	var leader := 0 if result[0] < result[1] else 1
	var headline := "PHOTO FINISH    /    TIE" if is_equal_approx(result[0], result[1]) else "P%d TAKES THE %s" % [leader+1, "TOUR" if done else "STAGE"]
	ui.draw_rect(Rect2(0, 0, 1280, 720), Color("050c16a5"))
	D.plate(ui, Rect2(188, 63, 904, 588), PANEL, 30)
	_center(Vector2(640, 136), "965 RUSH    /    %s    /    %d OF 3" % [game.map.display_name.to_upper(), game.tour.size()+1], 24, D.GOLD)
	_center(Vector2(640, 221), headline, 57, D.IVORY)
	for i in 2:
		var x := 426 + i*428
		var color: Color = FurnaceBay.COLORS[i]
		D.plate(ui, Rect2(x-190, 262, 380, 246), Color("192b40"))
		_center(Vector2(x, 316), "P%d" % (i+1), 32, color)
		_center(Vector2(x, 382), BOOK.stamp(game.times[i]), 51, D.IVORY)
		var caption: String = "TIME LIMIT" if game.missed[i] else BOOK.NAMES[BOOK.medal(game.map.id, game.times[i])]
		_center(Vector2(x, 413), caption, 20, D.GOLD)
		_center(Vector2(x, 474), "TOTAL    " + BOOK.stamp(totals[i]), 25, color)
	D.pair_prompt(ui, Vector2(359, 581), game.cameras, "R", "Y", "RETRY", D.IVORY)
	D.pair_prompt(ui, Vector2(640, 581), game.cameras, "ENTER", "A", "NEW TOUR" if done else "NEXT STAGE")
	D.pair_prompt(ui, Vector2(921, 581), game.cameras, "ESC", "START", "MENU", D.IVORY)

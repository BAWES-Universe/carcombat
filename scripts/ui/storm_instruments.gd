extends Control
## Shared storm clock and warning strip. The chart owns all spatial cues.
const D := preload("res://scripts/ui/race_instruments.gd")
const RULES := preload("res://scripts/game/storm_rules.gd")
const DUOS := preload("res://scripts/game/duos.gd")
const SAFE := Color("88ffd6")
const CHART := preload("res://scripts/ui/frontier_chart.gd")
var storm
var game


func _init(front) -> void:
	storm = front
	game = front.game
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(CHART.new(storm))


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	if not size.y:
		return
	var ratio := size.y / 720.0
	var vp := size / ratio
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * ratio)
	var player = game.player
	var spectating: bool = not player.alive and is_instance_valid(storm.watching)
	var subject = storm.watching if spectating else player
	if not is_instance_valid(subject.car):
		return
	var forward: Vector3 = -subject.car.global_basis.z
	var yaw := atan2(forward.x, -forward.z)
	var living: Array = storm.survivors()
	var live: bool = game.state == GameMode.PLAYING
	if live and storm.exposed:
		_warning(vp, yaw)
	var duos: bool = game.mode_id() == "duos"
	_header(vp.x * 0.5, DUOS.teams_alive(living) if duos else living.size(), live)
	if duos and live:
		DUOS.draw(self, game, player, Vector2(vp.x * 0.5, 151 if storm.exposed else 99))
	if live and spectating and not player.has_meta(DUOS.DOWN):
		_observe(vp * Vector2(0.5, 1), subject)


func _header(mid: float, count: int, live: bool) -> void:
	var tint := D.ALERT if storm.exposed else (D.HOT if storm.closing else SAFE)
	var offset := Vector2(mid, 43)
	D.field(self, Rect2(mid - 201, 18, 402, 52), Color("101926ed"), 15)
	D.plate(self, Rect2(mid - 114, 18, 228, 52), Color("253347"), D.INK, -13)
	HudIcons.draw(self, "car", offset - Vector2(161, 5), 11.0, SAFE)
	D.label(self, offset - Vector2(134, 5), "%02d" % count, 24, D.IVORY)
	D.label(self, offset + Vector2(-149, 15), "DUOS" if game.mode_id() == "duos" else "ALIVE", 13, SAFE, D.SMALL)
	HudIcons.draw(self, "skull", offset + Vector2(136, -5), 11.0, D.GOLD)
	D.label(self, offset + Vector2(162, -5), "%02d" % game.player.kills, 24, D.IVORY)
	D.label(self, offset + Vector2(149, 15), "KNOCKOUTS", 13, D.GOLD, D.SMALL)
	if not live:
		D.label(self, offset, "DUST DUOS" if game.mode_id() == "duos" else "DUST CROWN", 23, D.GOLD)
		return
	var phase := "CLOSING" if storm.closing else "CLOSES IN"
	if storm.stage == storm.times.size() - 2:
		phase = "FINAL EYE"
	D.label(self, offset + Vector2(-38, -4), phase, 18, tint, D.SMALL)
	D.label(self, offset + Vector2(47, -5), "%02d" % ceili(storm.remaining), 29, D.IVORY)
	D.label(self, offset + Vector2(74, -1), "S", 14, D.STEEL, D.SMALL)
	var i: int = storm.stage
	var f := clampf(inverse_lerp(storm.times[i], storm.times[i + 1], storm.age), 0.0, 1.0)
	var p := offset + Vector2(-80, 15)
	draw_line(p, p + Vector2(160, 0), Color(D.IVORY, 0.18), 4)
	draw_line(p, p + Vector2(160 * (1.0 - f), 0), tint, 4)


func _warning(vp: Vector2, yaw: float) -> void:
	var pulse := 0.08 * sin(game.flow.time_in_state * 7.0)
	var edge := Color(D.HOT, 0.5 + pulse)
	var clear := Color(D.HOT, 0)
	for side in [0, 1]:
		var x: float = vp.x * side
		var j := 109.0 if side == 0 else -109.0
		draw_polygon(
			PackedVector2Array(
				[Vector2(x, 0), Vector2(x + j, 0), Vector2(x + j, vp.y), Vector2(x, vp.y)]
			),
			PackedColorArray([edge, clear, clear, edge])
		)
	var center := Vector2(vp.x * 0.5, 103)
	var delta: Vector2 = storm.center - RULES.flat(game.player_car.global_position)
	D.field(self, Rect2(center - Vector2(146, 20), Vector2(292, 40)), Color("821d15"))
	_arrow(center + Vector2(-116, 0), delta.rotated(-yaw).normalized(), SAFE, 10)
	D.label(
		self,
		center + Vector2(-59, 0),
		"SAFE  %d M" % ceili(delta.length() - storm.radius),
		18,
		SAFE,
		D.SMALL
	)
	D.label(
		self,
		center + Vector2(61, 0),
		"STORM  -%d / S" % RULES.damage(storm.age, storm.frontier),
		17,
		D.IVORY,
		D.SMALL
	)


func _arrow(at: Vector2, dir: Vector2, color: Color, s: float) -> void:
	var tangent := dir.orthogonal() * s * 0.8
	var pts := PackedVector2Array(
		[at + dir * s * 1.4, at - dir * s + tangent, at - dir * s * 0.4, at - dir * s - tangent]
	)
	draw_colored_polygon(pts, color)
	pts.append(pts[0])
	draw_polyline(pts, D.INK, 1.2, true)


func _observe(foot: Vector2, subject) -> void:
	var center := foot - Vector2(0, 79)
	D.field(self, Rect2(center - Vector2(199, 42), Vector2(398, 84)), Color("101a29"))
	var place: int = game.score_for(game.player)
	D.label(self, center + Vector2(-120, -13), "#%d" % place if place > 0 else "OUT", 33, D.GOLD)
	D.label(self, center + Vector2(-120, 16), "YOUR FINISH", 14, D.IVORY, D.SMALL)
	var p := center + Vector2(49, -1)
	D.label(self, p - Vector2(0, 21), "ON BOARD", 14, D.CYAN, D.SMALL)
	D.label(self, p, str(subject.display_name).left(14), 22, D.IVORY, D.SMALL)
	draw_line(p + Vector2(-62, 20), p + Vector2(62, 20), Color("394450"), 5)
	draw_line(
		p + Vector2(-62, 20),
		p + Vector2(-62 + 124 * subject.health / subject.max_health, 20),
		SAFE,
		5
	)
	if game.mode_id() == "duos" and subject.team == game.player.team:
		return
	for sign_x in [-1, 1]:
		draw_line(p + Vector2(sign_x * 101, 0), p + Vector2(sign_x * 93, 8), D.IVORY, 3, true)
		draw_line(p + Vector2(sign_x * 101, 0), p + Vector2(sign_x * 93, -8), D.IVORY, 3, true)
	var hints := ["D-LEFT", "D-RIGHT"] if UITheme.using_pad() else ["LEFT", "RIGHT"]
	UITheme.hint_row(self, foot - Vector2(0, 17), hints, ["PREV", "NEXT"], D.IVORY, 15)

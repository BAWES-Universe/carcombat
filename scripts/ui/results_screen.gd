extends CanvasLayer
class_name ResultsScreen

## A photo finish in a separate stage. Capture standings once so a remote player
## leaving the server can't erase their result while the podium is on screen.
const D := preload("res://scripts/ui/race_instruments.gd")
const SLOTS := [Vector2(0, 2), Vector2(-4.45, 1.3), Vector2(4.45, 0.85)]
const MEDALS := [D.GOLD, Color("c9eaff"), Color("f78855")]

var game
var _stage: CarStage
var _rect: TextureRect
var _overlay: Control
var _clock := 0.0
var _podium: Array = []
var _rows: Array = []
var _headline := "ROUND OVER"
var _accent := D.IVORY
var _map_name := ""
var _bounty := false


func _ready() -> void:
	layer = 6
	var wall := Control.new()
	wall.set_anchors_preset(Control.PRESET_FULL_RECT)
	wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wall.draw.connect(_draw_wall.bind(wall))
	wall.resized.connect(wall.queue_redraw)
	add_child(wall)
	_stage = CarStage.new()
	_stage.name = "PodiumStage"
	add_child(_stage)
	_resize()
	_stage.cam.fov = 40.0
	_stage.look(Vector3(0, 4.5, 14.5), Vector3(0, 1.38, 0))
	_stage.key.rotation_degrees = Vector3(-45, 20, 0)
	_stage.key.shadow_enabled = true
	_stage.key.directional_shadow_max_distance = 25
	_rect = TextureRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_rect.texture = _stage.get_texture()
	add_child(_rect)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	_build_podium()


func _resize() -> void:
	var size := Vector2(get_tree().root.size)
	if size.x > 0 and size.y > 0:
		var capped := Vector2i(size * minf(1, 1080.0 / size.y))
		if _stage.size != capped:
			_stage.size = capped


func _build_podium() -> void:
	if not game:
		return
	if game.map:
		_map_name = game.map.display_name.to_upper()
	_bounty = game.mode_id() == "bounty"
	if _bounty:
		_map_name = "BOUNTY   /   " + _map_name
	if game.winner:
		var won: bool = game.winner == game.player
		_headline = "VICTORY" if won else str(game.winner.display_name).left(16) + " WINS"
		_accent = D.GOLD if won else game.winner.color.lightened(0.3)
	if game is OnlineMode and game.session:
		var gm = game.session.game_match()
		if gm and gm.winner_team.is_some():
			var team := int(gm.winner_team.unwrap())
			_headline = "TEAM VICTORY" if team == game.player.team else "TEAM DEFEAT"
			_accent = OnlineMode.TEAM_COLORS.get(team, D.IVORY)
	for c in game.standings():
		var i := _rows.size()
		_rows.append({"driver": str(c.display_name), "color": c.color,
			"score": game.score_for(c) if _bounty else c.kills,
			"deaths": game.bounty.deaths_for(c) if _bounty else c.deaths, "local": c == game.player})
		if i >= SLOTS.size():
			continue
		var x: float = SLOTS[i].x
		var h: float = SLOTS[i].y
		var accent: Color = MEDALS[i]
		var steel := Color("212b37")
		_stage.add_block(Vector3(x, h * 0.5 - 1, 0), Vector3(4.15, h + 1.8, 4.15), D.INK)
		_stage.add_block(Vector3(x, h - 0.04, 0), Vector3(4.23, 0.12, 4.23), steel)
		_stage.add_block(Vector3(x, h - 0.16, 0), Vector3(4.18, 0.065, 4.18), steel, accent)
		for side in [-1, 1]:
			_stage.add_block(Vector3(x + side * 1.9, h - 0.80, 2.09),
				Vector3(0.06, 1.1, 0.03), steel, accent.darkened(0.58))
		var variant := "hero"
		var paint = null
		var vis = c.car.get_node_or_null("Visual") if is_instance_valid(c.car) else null
		if vis != null:
			variant = vis.variant
			var pm = vis.get("_paint_mat")
			if pm != null:
				paint = pm.get_shader_parameter("paint_color")
		var yaw := PI + (0.5 if x < 0 else (-0.5 if x > 0 else 0.4))
		var car := _stage.add_car(variant, Vector3(x, h + 0.44, 0), yaw, paint)
		_podium.append({"pos": Vector3(x, h, 2.1), "top": Vector3(x, h + 2.1, 0), "car": car})


func _process(delta: float) -> void:
	_clock += delta
	if not _podium.is_empty():
		_podium[0].car.rotation.y += delta * 0.33
	_resize()
	_overlay.queue_redraw()


func _proj(p: Vector3, vp: Vector2) -> Vector2:
	return _stage.cam.unproject_position(p) * (vp / Vector2(_stage.size))


func _draw_wall(ci: Control) -> void:
	var size := ci.size
	if not size.x or not size.y:
		return
	var mid := size.x * 0.5
	var hue := Color("364e63")
	D.plate(ci, Rect2(0, 0, size.x, size.y * 0.55), D.INK, hue, 0)
	D.plate(ci, Rect2(0, size.y * 0.55, size.x, size.y * 0.45), hue, D.INK, 0)
	# Banks of lamps shine down through the haze in the team's colors.
	for side in [-1, 1]:
		for i in 5:
			var x: float = mid + side * size.x * (0.17 + 0.063 * i)
			var y := size.y * (0.125 + i * 0.023)
			var color := D.GOLD if not i else D.CYAN
			var lamp := Vector2(x, y)
			var floor_at: Vector2 = lamp + Vector2(-side * 0.08 * size.x, size.y * 0.56)
			var spread := size.x * 0.057
			var cone := PackedVector2Array([lamp - Vector2(12, 0), lamp + Vector2(12, 0),
				floor_at + Vector2(spread, 0), floor_at - Vector2(spread, 0)])
			var bright := Color(color, 0.4)
			var clear := Color(color, 0)
			ci.draw_polygon(cone, PackedColorArray([bright, bright, clear, clear]))
			for ring in range(7, 0, -1):
				ci.draw_circle(Vector2(x, y), 9 * ring, Color(color, 0.055))
			for light in 4:
				ci.draw_rect(Rect2(x - 15 + light * 8, y - 1, 6, 3), D.IVORY)
	D.plate(ci, Rect2(mid - size.x * 0.18, 0, size.x * 0.36, size.y * 0.7),
		Color(D.HOT, 0.55), Color(D.HOT, 0), size.x * 0.10)
	for i in 24:
		var y := size.y * (0.215 + i * 0.012)
		ci.draw_line(Vector2(0, y), Vector2(size.x, y), Color(D.INK, 0.24), 2)
	D.plate(ci, Rect2(0, 0, size.x, size.y * 0.24), Color(D.INK, 0.87), Color(D.INK, 0), 0)


func _draw_overlay() -> void:
	var ci := _overlay
	var scale_ui := clampf(ci.size.y / 720.0, 0.5, 3.0)
	var vp := ci.size / scale_ui
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * scale_ui)
	var mid := vp.x * 0.5
	var entrance := pow(1 - minf(1, _clock * 2.7), 3)
	for i in 56:
		var seed_x := fmod(i * 253.71, vp.x)
		var y := fposmod(571 - 21.1 * i - _clock * (27 + i % 6 * 6), 571)
		var x := seed_x + 25 * sin(0.8 * _clock + i)
		var hot := Color(D.GOLD, 0.48 + 0.45 * sin(i + _clock * 3))
		ci.draw_line(Vector2(x, y), Vector2(x + 1, y - 3), hot, 1 + i % 2, true)
	D.plate(ci, Rect2(0, vp.y - 290, vp.x, 130), Color(D.INK, 0), D.INK, 0)
	ci.draw_rect(Rect2(0, vp.y - 160, vp.x, 160), D.INK)
	var title := Vector2(mid, 80 - entrance * 60)
	var px := mini(68, int(970 / maxf(1, _headline.length())))
	D.label(ci, title - Vector2(0, 48), _map_name, 16, _accent, D.SMALL, 4)
	D.label(ci, title + Vector2(2, 4), _headline, px, D.INK)
	D.label(ci, title, _headline, px, D.IVORY, null, 4)
	for i in _podium.size():
		var item: Dictionary = _podium[i]
		var p := _proj(item.pos, vp)
		p.y += 60 + entrance * 75
		if not i:
			var crown := _proj(item.top, vp) + Vector2(0, -13 + sin(_clock * 3) * 4)
			HudIcons.draw(ci, "crown", crown, 27, D.GOLD)
		_draw_plate(i, p, 242)
	var extras := _rows.size() - _podium.size()
	var cols := mini(5, extras)
	for i in extras:
		var width := minf(208, (vp.x - 80) / cols - 10)
		var x := mid + (i % cols - (cols - 1) * 0.5) * (width + 10)
		_draw_plate(i + 3, Vector2(x, vp.y - 127 + (i / cols) * 60), width)
	var y := vp.y - 35
	ci.draw_line(Vector2(48, y - 25), Vector2(vp.x - 48, y - 25), Color(D.STEEL, 0.28))
	D.field(ci, Rect2(46, y - 14, 66, 28), D.STEEL)
	D.label(ci, Vector2(79, y), "ESC", 14, D.INK, D.SMALL)
	D.label(ci, Vector2(151, y), "MENU", 16, D.IVORY, D.SMALL)
	if not game is OnlineMode:
		D.field(ci, Rect2(vp.x - 234, y - 14, 79, 28), D.GOLD.lerp(D.IVORY, 0.3 + 0.3 * sin(_clock * 4)))
		D.label(ci, Vector2(vp.x - 195, y), "ENTER / A", 12, D.INK, D.SMALL)
		D.label(ci, Vector2(vp.x - 99, y), "REMATCH", 16, D.IVORY, D.SMALL)


## Pad A rematches (#27, from PR #59 by Muse) so a pad-only player is never stuck on the podium.
## Keyboard Enter already goes through GameMode's own poll, so only joypad events are taken here.
func _unhandled_input(event: InputEvent) -> void:
	if game == null or game is OnlineMode or game.state != GameMode.ENDED:
		return
	if event is InputEventJoypadButton and event.is_action_pressed("ui_accept"):
		game.start_round()
		get_viewport().set_input_as_handled()


func _draw_plate(i: int, p: Vector2, width: float) -> void:
	var ci := _overlay
	var row: Dictionary = _rows[i]
	var medal: Color = MEDALS[i] if i < 3 else D.STEEL
	var height := 70 if i < 3 else 52
	var box := Rect2(p - Vector2(width, height) * 0.5, Vector2(width, height))
	D.field(ci, box, Color("172535") if not row.local else Color("193642"), 11)
	var tab := Rect2(box.position, Vector2(54, height))
	D.plate(ci, tab, medal, medal.darkened(0.3), 11)
	D.label(ci, tab.get_center(), str(i + 1), 34 if i < 3 else 26, D.INK)
	var label := str(row.driver).left(12)
	var px := mini(22 if i < 3 else 16, int((width - 65) / maxf(1, label.length() * 0.82)))
	D.label(ci, p + Vector2(21, -height * 0.2), label, px, row.color.lightened(0.48))
	var stats := p + Vector2(21, height * 0.22)
	HudIcons.draw(ci, "crown" if _bounty else "skull", stats - Vector2(44, 0), 10, D.GOLD)
	D.label(ci, stats - Vector2(20, 0), str(row.score), 17, D.IVORY)
	HudIcons.draw(ci, "wreck", stats + Vector2(15, 0), 10, D.STEEL)
	D.label(ci, stats + Vector2(40, 0), str(row.deaths), 17, D.STEEL)
	if row.local:
		ci.draw_line(Vector2(box.position.x, box.end.y), box.end - Vector2(11, 0), D.CYAN, 2)

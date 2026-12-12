extends Control
## Driver-up radar and north-up field chart share the same map projection.
## Neither view reveals distant opponents. The chart never pauses simulation.
const D := preload("res://scripts/ui/race_instruments.gd")
const SIGNS := preload("res://scripts/ui/supply_labels.gd")
const LAND := preload("res://scripts/world/wafra_land.gd")
const RULES := preload("res://scripts/game/storm_rules.gd")
const PAPER := preload("res://scripts/shaders/frontier_chart.gdshader")
const SAFE := Color("88ffd6")
const CONTACT := 200.0
const PRIORITIES := ["repair", "shield", "power"]

var storm
var game
var expanded := false
var _subject
var _paper := ColorRect.new()
var _ink := ShaderMaterial.new()
var _marks := Control.new()
var _ratio := 1.0
var _at := Vector2.ZERO
var _here := Vector2.ZERO
var _centre := Vector2.ZERO
var _heading := 0.0
var _yaw := 0.0
var _radius := 75.0
var _span := 220.0
var _districts := []


func _init(front) -> void:
	name = "FrontierChart"
	storm = front
	game = storm.game
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_districts = game.map.zones_of_type("district")
	_ink.shader = PAPER
	_ink.set_shader_parameter("bounds", game.map.bounds_radius)
	_paper.material = _ink
	for child in [_paper, _marks]:
		child.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(child)
	_marks.draw.connect(_symbols)


func _physics_process(_delta: float) -> void:
	var seat := game.player_car.input_source as LocalCarInput
	if seat and seat.tapped("field_map") and game.state == GameMode.PLAYING:
		expanded = not expanded
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -8.0)


func _process(_delta: float) -> void:
	if game.state != GameMode.PLAYING:
		expanded = false
	if not is_visible_in_tree() or size.y <= 0:
		return
	_subject = storm.watching if not game.player.alive and is_instance_valid(storm.watching) else game.player
	if not is_instance_valid(_subject.car):
		return
	var forward: Vector3 = -_subject.car.global_basis.z
	_here = RULES.flat(_subject.car.global_position)
	_heading = atan2(forward.x, -forward.z)
	_ratio = size.y / 720.0
	var vp := size / _ratio
	_at = Vector2(vp.x - 389, 341) if expanded else Vector2(vp.x - 105, 102)
	_radius = 186.0 if expanded else 75.0
	_span = game.map.bounds_radius if expanded else clampf(storm.radius + 24, 60.0, 220.0)
	_centre = Vector2.ZERO if expanded else _here
	_yaw = 0.0 if expanded else _heading
	_paper.position = (_at - Vector2.ONE * _radius) * _ratio
	_paper.size = Vector2.ONE * 2.0 * _radius * _ratio
	_ink.set_shader_parameter("centre", _centre)
	_ink.set_shader_parameter("heading", Vector2.from_angle(_yaw))
	_ink.set_shader_parameter("span", _span)
	_ink.set_shader_parameter("metres_per_pixel", _span / _radius)
	_ink.set_shader_parameter("eye", Vector3(storm.center.x, storm.center.y, storm.radius))
	_ink.set_shader_parameter("forecast", Vector3(storm.next_center.x, storm.next_center.y, storm.next_radius))
	queue_redraw()
	_marks.queue_redraw()


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * _ratio)
	if expanded:
		var box := Rect2(_at - Vector2(202, 204), Vector2(566, 408))
		UITheme.plate(self, box.grow(2), Color("778899"), 15)
		UITheme.plate(self, box, Color("0a1522fa"), 15)
	draw_circle(_at, _radius + 8, Color(D.INK, 0.94), true, -1, true)


func _project(point: Vector2) -> Vector2:
	return _at + (point - _centre).rotated(-_yaw) * (_radius / _span)


func _symbols() -> void:
	if not is_instance_valid(_subject) or not is_instance_valid(_subject.car):
		return
	var ci := _marks
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * _ratio)
	for i in 24:
		var dir := Vector2.UP.rotated(i * TAU / 24 - _yaw)
		ci.draw_line(_at + dir * (_radius + 1), _at + dir * (_radius + 5), D.STEEL, 1, true)
	D.label(ci, _at + Vector2.UP.rotated(-_yaw) * (_radius + 9), "N", 14, D.IVORY, D.SMALL, 3)
	var marker := _project(storm.next_center)
	if marker.distance_to(_at) < _radius:
		ci.draw_circle(marker, 3.5, D.INK, true, -1, true)
		ci.draw_circle(marker, 2.0, SAFE, true, -1, true)
	var seat := game.player_car.input_source as LocalCarInput
	var key := seat.label("field_map") if seat else UITheme.action_label("field_map")
	var nearest := _supplies(ci)
	if expanded:
		for zone in _districts:
			var site := _project(RULES.flat(zone.pos))
			var tint := D.IVORY if storm.distance_outside(zone.pos) <= 0 else D.STEEL
			D.label(ci, site - Vector2(0, 27), zone.name, 13, tint, D.SMALL, 2)
		_legend(ci, nearest, key)
	else:
		var caption := _at + Vector2(0, 105)
		var label := "MAP  /  " + _location()
		var width := ThemeDB.fallback_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		width = maxf(172, width + UITheme.PADS.width(key, 20) + 32)
		caption.x = minf(caption.x, size.x / _ratio - 15 - width * 0.5)
		D.field(ci, Rect2(caption - Vector2(width * 0.5, 14), Vector2(width, 30)))
		UITheme.hint_row(ci, caption, [key], [label], D.IVORY, 13)
		var towards: Vector2 = storm.next_center - _here
		if towards.length() > storm.next_radius:
			var dir := towards.rotated(-_yaw).normalized()
			_arrow(ci, _at + dir * 63, dir, 8, SAFE)
	for enemy in storm.survivors():
		if enemy == _subject or not is_instance_valid(enemy.car):
			continue
		var world := RULES.flat(enemy.car.global_position)
		if not _within_radar(world):
			continue
		var p := _project(world)
		ci.draw_circle(p, 5.5, D.INK, true, -1, true)
		ci.draw_circle(p, 4, D.ALERT, true, -1, true)
		if _subject.target == enemy:
			ci.draw_arc(p, 7.5, 0, TAU, 20, D.GOLD, 1.8, true)
	var player := _project(_here)
	if expanded:
		ci.draw_circle(player, 13, Color(D.INK, 0.68), true, -1, true)
		ci.draw_arc(player, 14.5, 0, TAU, 32, D.CYAN, 1.8, true)
	_arrow(ci, player, Vector2.UP.rotated(_heading - _yaw), 9, D.IVORY)


func _within_radar(point: Vector2) -> bool:
	return point.distance_to(_here) <= CONTACT and _project(point).distance_to(_at) <= _radius - 3


func _supplies(ci: Control) -> Dictionary:
	var nearest := {}
	if not game.pickups:
		return nearest
	for slot in game.pickups.slots:
		if not slot.ready or (expanded and slot.kind not in PRIORITIES):
			continue
		var pos := RULES.flat(slot.position)
		if pos.distance_squared_to(_centre) > _span * _span or storm.distance_outside(slot.position) > 0:
			continue
		if expanded:
			nearest[slot.kind] = minf(nearest.get(slot.kind, INF), pos.distance_to(_here))
		SIGNS.draw(ci, slot.kind, _project(pos), 7 if expanded else 8)
	return nearest


func _location() -> String:
	for zone in _districts:
		if _here.distance_to(RULES.flat(zone.pos)) < 160:
			return zone.name
	if absf(absf(_here.x) - LAND.wadi(_here.y)) < 60:
		return "WADI"
	if absf(_here.length() - 792) < 32:
		return "RING ROAD"
	return "OPEN DESERT"


func _legend(ci: Control, nearest: Dictionary, key: String) -> void:
	var c := _at + Vector2(277, 0)
	D.label(ci, c - Vector2(0, 168), "WAFRA", 36, D.IVORY)
	D.label(ci, c - Vector2(0, 137), "FRONTIER    /    2.1 KM", 16, D.GOLD)
	ci.draw_line(c + Vector2(-71, -114), c + Vector2(71, -114), D.STEEL)
	for i in 3:
		var p := c + Vector2(-57, -90 + i * 27)
		var col: Color = [D.GOLD, SAFE, D.ALERT][i]
		if i == 2:
			ci.draw_circle(p, 6, col, true, -1, true)
		else:
			ci.draw_circle(p, 6, col, false, 2, true)
		UITheme.type(ci, p + Vector2(17, 5), ["STORM", "NEXT EYE", "RIVAL  /  200 M"][i], 16, col, true)
	D.label(ci, c + Vector2(0, 4), "NEAREST SUPPLIES", 17, D.STEEL)
	for i in PRIORITIES.size():
		var kind: String = PRIORITIES[i]
		var p := c + Vector2(-59, 38 + i * 36)
		SIGNS.draw(ci, kind, p, 15)
		UITheme.type(ci, p + Vector2(19, 6), kind.to_upper(), 16, D.IVORY, true)
		var text := "%d M" % roundi(nearest[kind]) if kind in nearest else "--"
		ci.draw_string(D.SMALL, p + Vector2(76, 6), text, HORIZONTAL_ALIGNMENT_RIGHT, 54, 16, D.CYAN)
	D.field(ci, Rect2(c + Vector2(-72, 143), Vector2(144, 36)))
	var close := "CLOSE" if UITheme.PADS.width(key, 21) > 52 else "CLOSE MAP"
	UITheme.hint_row(ci, c + Vector2(0, 161), [key], [close], D.GOLD, 14)


func _arrow(ci: Control, at: Vector2, dir: Vector2, s: float, tint: Color) -> void:
	var side := dir.orthogonal() * s * 0.8
	var shape := PackedVector2Array([
		at + dir * s * 1.4, at - dir * s + side, at - dir * s * 0.4, at - dir * s - side
	])
	ci.draw_colored_polygon(shape, tint)
	shape.append(shape[0])
	ci.draw_polyline(shape, D.INK, 2, true)

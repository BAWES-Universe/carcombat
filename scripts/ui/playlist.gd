extends Control
class_name Playlist

## One row of local team arrangements, one of free-for-all arenas.
signal selected(options: Dictionary)
signal cancelled

const SEATS := ["solo", "duel", "coop"]
const LABELS := ["SOLO", "VERSUS", "CO-OP"]
const D := preload("res://scripts/ui/ui_theme.gd")
var index := 0
var _maps := MapRegistry.maps_for_mode("deathmatch")
var _textures: Array[Texture2D] = []
var _poster := preload("res://assets/maps/heatball.jpg")
var _big := HudIcons.display_font()
var _small := ThemeDB.fallback_font
var _time := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for m in _maps:
		_textures.append(load(m.thumbnail) if ResourceLoader.exists(m.thumbnail) else null)


func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()


func _tile(i: int) -> Rect2:
	if i < 3:
		return Rect2(78 + i * 184, 296, 174, 61)
	var w := 1190.0 / _maps.size()
	return Rect2(50 + w * (i - 3), 450, w - 12, 165)


func _over(pos: Vector2) -> int:
	for i in 3 + _maps.size():
		if _tile(i).has_point(pos):
			return i
	if Rect2(50, 644, 163, 62).has_point(pos):
		return -1
	if Rect2(1010, 644, 221, 62).has_point(pos):
		return index
	return -2


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var hover := _over(event.position)
		if hover >= 0:
			index = hover
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var clicked := _over(event.position)
		accept_event()
		if clicked == -1:
			cancelled.emit()
		elif clicked >= 0:
			index = clicked
			confirm()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or event.is_echo():
		return
	var key: int = event.physical_keycode if event is InputEventKey and event.pressed else 0
	var base := 0 if index < 3 else 3
	var count := 3 if index < 3 else _maps.size()
	if event.is_action_pressed("ui_cancel"):
		cancelled.emit()
	elif event.is_action_pressed("ui_accept"):
		confirm()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up") or key in [KEY_W, KEY_S]:
		index = 3 + mini(index, _maps.size() - 1) if index < 3 else mini(2, index - 3)
	elif event.is_action_pressed("ui_left") or key == KEY_A:
		index = base + posmod(index - base - 1, count)
	elif event.is_action_pressed("ui_right") or key == KEY_D:
		index = base + posmod(index - base + 1, count)
	else:
		return
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func confirm() -> void:
	if index < 3:
		selected.emit({"mode": "heatball", "seats": SEATS[index]})
	else:
		selected.emit({"mode": "deathmatch", "map": _maps[index - 3].id})


func _draw() -> void:
	D.backdrop(self)
	D.heading(self, "PLAYLISTS", "LOCAL PLAY")
	# A cinematic crop of the real pitch. A gentle push-in still leaves the ball in frame.
	var c := Rect2(482, 109, 746, 272)
	var ratio := c.size.y / c.size.x
	var w := 1230.0 + 50.0 * cos(_time * 0.27)
	draw_rect(Rect2(50, 109, 434, 272), Color("09192a"))
	draw_texture_rect_region(_poster, c, Rect2((1280 - w) * 0.5, 350 - w * ratio * 0.5, w, w * ratio))
	D.fade(self, Rect2(482, 109, 255, 272), Color("09192a"), Color(D.INK, 0))
	D.fade(self, Rect2(50, 109, 376, 272), Color("155773a3"), Color(D.INK, 0))
	draw_rect(Rect2(50, 109, 6, 272), D.ICE)
	D.type(self, Vector2(80, 151), "FURNACE BAY    /    2 V 2", 18, D.ICE)
	D.type(self, Vector2(73, 238), "HEATBALL", 91, D.IVORY, true)
	D.type(self, Vector2(80, 269), "CAR SOCCER     /     5 GOALS     /     3 MIN", 16, D.IVORY)
	for i in 3:
		var r := _tile(i)
		var sel := index == i
		var col := D.INK if sel else D.IVORY
		D.plate(self, r, D.GOLD if sel else Color("233c53"))
		HudIcons.draw(self, "car", r.position + Vector2(24, 31), 13, D.ICE)
		if i > 0:
			HudIcons.draw(self, "car", r.position + Vector2(55, 31), 13, D.HOT if i == 1 else D.ICE)
		D.type(self, r.position + Vector2(53 if i == 0 else 77, 38), LABELS[i], 21, col, true)
	D.type(self, Vector2(50, 427), "DEATHMATCH", 35, D.IVORY, true)
	D.type(self, Vector2(365, 423), "5 CARS     /     10 KILLS     /     3 MIN", 16, D.HOT)
	for i in _maps.size():
		var r := _tile(3 + i)
		var sel := index == i + 3
		if sel:
			r = r.grow(2)
			draw_rect(r.grow(3), D.GOLD)
		var tex := _textures[i]
		if tex:
			var crop := tex.get_height() * r.size.x / r.size.y
			var src := Rect2((tex.get_width() - crop) / 2, 0, crop, tex.get_height())
			draw_texture_rect_region(tex, r, src)
		D.fade(self, r, Color(D.INK, 0.02), D.INK, false)
		var serial := r.position + Vector2(12, 12)
		D.plate(self, Rect2(serial, Vector2(44, 25)), D.GOLD if sel else D.INK, 6)
		D.type(self, serial + Vector2(8, 18), "%02d" % (i + 1), 15, D.INK if sel else D.IVORY)
		var label: String = _maps[i].display_name.to_upper()
		if sel:
			draw_rect(Rect2(r.position.x, r.end.y - 41, r.size.x, 41), D.GOLD)
		draw_string(_big, Vector2(r.position.x, r.end.y - 14), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 19, D.INK if sel else D.IVORY)
	draw_rect(Rect2(50, 642, 1178, 1), Color(D.IVORY, 0.22))
	var pad := not Input.get_connected_joypads().is_empty()
	D.prompt(self, Vector2(50, 678), "B" if pad else "ESC", "BACK")
	var hint := "PICK YOUR CAR"
	if index == 0:
		hint = "1 DRIVER   +   3 BOTS"
	elif index < 3:
		hint = "SPLIT SCREEN    /    P1  WASD     P2  ARROWS OR PAD"
	draw_string(_small, Vector2(210, 684), hint, HORIZONTAL_ALIGNMENT_CENTER, 815, 15, D.ICE if index < 3 else D.SOFT)
	D.prompt(self, Vector2(1033, 678), "A" if pad else "ENTER", "SELECT", D.GOLD)

extends Control
class_name Playlist

## Keyboard, controller and pointer share the same focus. Keep the original
## seat and arena indices stable so the title picker can jump to a location.
signal selected(options: Dictionary)
signal cancelled

const SEATS := ["solo", "duel", "coop"]
const LABELS := ["SOLO", "VERSUS", "CO-OP"]
const TYPES := ["DEATHMATCH", "BOUNTY", "COUCH DUEL", "COUCH + BOTS"]
const CAPTIONS := [
	"1 DRIVER   /   4 BOTS", "GOLD TARGET   /   3 PTS", "2 DRIVERS   /   1 V 1", "2 DRIVERS   /   2 BOTS"
]
const RUSH := preload("res://scripts/game/rush_records.gd")
const D := preload("res://scripts/ui/ui_theme.gd")
var index := 0
var rule := 0
var _maps := MapRegistry.maps_for_mode("deathmatch")
var _order: Array[int] = []
var _textures: Array[Texture2D] = []
var _poster := preload("res://assets/maps/heatball.jpg")
var _big := HudIcons.display_font()
var _time := 0.0
var _arena := 3
var _rush_art: Texture2D
var _marks := []
var _hover := -2


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for m in _maps:
		_textures.append(load(m.thumbnail) if ResourceLoader.exists(m.thumbnail) else null)
	# Give the three new venues the first row without reordering the registry.
	for id in RUSH.COURSES:
		var i := MapRegistry.ids().find(id)
		if i >= 0:
			_order.append(3 + i)
			_marks.append(RUSH.medal(id, RUSH.best_time(id)))
	for i in _maps.size():
		if not _order.has(3 + i):
			_order.append(3 + i)
	_arena = _order[0]
	_rush_art = _textures[_arena - 3]


func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()


func _tile(i: int) -> Rect2:
	if i < 3:
		return Rect2(70 + i * 156, 209, 150, 45)
	if i >= 100:
		return Rect2(50 + (i - 100) * 297, 277, 287, 55)
	var slot := _order.find(i)
	return Rect2(50 + slot % 3 * 396, 348 + (slot / 3) * 96, 386, 87)


func _rush_tile(i: int) -> Rect2:
	return Rect2(686 + i * 176, 209, 169, 45)


func _over(pos: Vector2) -> int:
	for i in 3:
		if _tile(i).has_point(pos):
			return i
		if _rush_tile(i).has_point(pos):
			return 20 + i
	for i in 4:
		if _tile(100 + i).has_point(pos):
			return 100 + i
	for i in _order:
		if _tile(i).has_point(pos):
			return i
	if Rect2(50, 644, 163, 62).has_point(pos):
		return -1
	if Rect2(1010, 644, 221, 62).has_point(pos):
		return index
	return -2


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _over(event.position)
		if _hover >= 0 and _hover < 100:
			index = _hover
			if index in _order:
				_arena = index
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
	var dx := 0
	var dy := 0
	if event.is_action_pressed("ui_cancel"):
		cancelled.emit()
	elif event.is_action_pressed("ui_accept"):
		confirm()
	elif event.is_action_pressed("ui_down") or key == KEY_S:
		dy = 1
	elif event.is_action_pressed("ui_up") or key == KEY_W:
		dy = -1
	elif event.is_action_pressed("ui_left") or key == KEY_A:
		dx = -1
	elif event.is_action_pressed("ui_right") or key == KEY_D:
		dx = 1
	else:
		return
	_hover = -2
	if dx or dy:
		_move(dx, dy)
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _move(dx: int, dy: int) -> void:
	var top := [0, 1, 2, 20, 21, 22]
	if index in top:
		if dy > 0:
			index = 100 + rule
		elif dy < 0:
			index = _order[_order.size() - 3 + top.find(index) / 2]
		else:
			index = top[posmod(top.find(index) + dx, 6)]
	elif index >= 100:
		if dy < 0:
			index = top[(index - 100) * 5 / 3]
		elif dy > 0:
			index = _arena
		else:
			index = 100 + posmod(index - 100 + dx, 4)
		if index >= 100:
			rule = index - 100
	else:
		var slot := _order.find(index)
		if dy < 0 and slot < 3:
			index = 100 + rule
		elif dy > 0 and slot + 3 >= _order.size():
			index = top[(slot % 3) * 2]
		else:
			index = _order[posmod(slot + dx + 3 * dy, _order.size())]
	if index in _order:
		_arena = index


func confirm() -> void:
	if index < 3:
		selected.emit({"mode": "heatball", "seats": SEATS[index]})
	elif index >= 100:
		rule = index - 100
		index = _arena
	elif index >= 20:
		selected.emit({"mode": "rush", "map": RUSH.COURSES.keys()[index - 20], "autostart": true})
	else:
		var arena = _maps[index - 3].id
		if rule >= 2:
			selected.emit({"mode": "clash", "map": arena, "bots": 0 if rule == 2 else 2, "autostart": true})
		else:
			selected.emit({"mode": "bounty" if rule == 1 else "deathmatch", "map": arena})


func _image(tex: Texture2D, r: Rect2, zoom := 1.0) -> void:
	if not tex:
		return
	var dim := tex.get_size()
	var src := r.size * minf(dim.x / r.size.x, dim.y / r.size.y) / zoom
	draw_texture_rect_region(tex, r, Rect2((dim - src) * 0.5, src))


func _draw() -> void:
	D.backdrop(self)
	D.heading(self, "PLAYLISTS", "KUWAIT    /    LOCAL PLAY")
	for i in 2:
		var hot := i == 1
		var x := 50 + i * 616
		var c := Rect2(x, 104, 602 if not hot else 562, 162)
		_image(_rush_art if hot else _poster, c, 1.04 + 0.035 * sin(_time * 0.36))
		D.fade(self, c, Color("071321fa"), Color("0d111b22"))
		draw_rect(Rect2(x, 104, 5, 162), D.HOT if hot else D.ICE)
		D.type(
			self,
			Vector2(x + 21, 132),
			"TIME TRIAL    /    3 STAGES" if hot else "CAR SOCCER    /    2 V 2",
			16,
			D.GOLD if hot else D.ICE
		)
		D.type(self, Vector2(x + 17, 189), "965 RUSH" if hot else "HEATBALL", 57, D.IVORY, true)
	for i in 3:
		_choice(_tile(i), LABELS[i], index == i)
		_choice(_rush_tile(i), ["PORT", "SOUQ", "MUTLA"][i], index == 20 + i, _marks[i])
	for i in 4:
		var r := _tile(i + 100)
		var focused := index == i + 100 or _hover == i + 100
		if focused:
			draw_rect(r.grow(3), D.GOLD)
		draw_rect(r, D.HOT if i == rule else Color("243548"))
		var col := D.INK if i == rule else D.IVORY
		HudIcons.draw(self, ["skull", "crown", "car", "car"][i], r.position + Vector2(29, 28), 16, col)
		D.type(self, r.position + Vector2(55, 25), TYPES[i], 21, col, true)
		D.type(self, r.position + Vector2(55, 45), CAPTIONS[i], 13, col if i == rule else D.SOFT)
	for slot in _order.size():
		var idx := _order[slot]
		var r := _tile(idx)
		var sel := index == idx
		if sel:
			draw_rect(r.grow(3), D.GOLD)
		_image(_textures[idx - 3], r, 1.06 + sin(_time * 1.3) * 0.04 if sel else 1.0)
		D.fade(self, r, Color("06101aef"), Color("04091311"))
		var badge := Rect2(r.position + Vector2(12, 11), Vector2(61 if slot < 3 else 41, 22))
		D.plate(self, badge, D.HOT if slot < 3 else D.INK, 5)
		D.type(self, badge.position + Vector2(9, 16), "NEW" if slot < 3 else "%02d" % (idx - 2), 14, D.IVORY)
		var pos := r.position + Vector2(13, 69)
		var name_text := str(_maps[idx - 3].display_name).to_upper()
		D.type(self, pos + Vector2(1, 2), name_text, 25, D.INK, true)
		D.type(self, pos, name_text, 25, D.GOLD if sel else D.IVORY, true)
	draw_rect(Rect2(50, 642, 1178, 1), Color(D.IVORY, 0.22))
	var pad := D.using_pad()
	D.prompt(self, Vector2(50, 678), "B" if pad else "ESC", "BACK")
	var hint: String = [
		"CHOOSE AN ARENA   /   FIRST TO 10",
		"TAKE DOWN THE LEADER FOR TRIPLE POINTS",
		"SPLIT SCREEN   /   FIRST TO 5",
		"SPLIT SCREEN   /   2 BOTS JOIN THE FIGHT"
	][rule]
	if index == 0:
		hint = "1 DRIVER   +   3 BOTS"
	elif index < 3:
		if Input.get_connected_joypads().size() >= 2:
			hint = "SPLIT SCREEN   /   P1  +  P2    GAMEPADS"
		elif Input.get_connected_joypads().size() == 1:
			hint = "SPLIT SCREEN   /   P1  WASD    +    P2  GAMEPAD"
		else:
			hint = "SPLIT SCREEN   /   WASD   +   ARROWS OR PAD"
	elif index in [20, 21, 22]:
		hint = "CHASE YOUR GHOST   /   BEAT THE CLOCK"
	draw_string(ThemeDB.fallback_font, Vector2(195, 684), hint, HORIZONTAL_ALIGNMENT_CENTER, 830, 15, D.IVORY)
	D.prompt(self, Vector2(1033, 678), "A" if pad else "ENTER", "SELECT", D.GOLD)


func _choice(r: Rect2, label: String, sel: bool, medal := -1) -> void:
	D.plate(self, r, D.GOLD if sel else Color("101f32ed"), 8)
	draw_string(
		_big, r.position + Vector2(0, 30), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, D.INK if sel else D.IVORY
	)
	if medal > 0:
		draw_circle(r.end - Vector2(18, 23), 9, D.INK)
		draw_circle(r.end - Vector2(18, 23), 7, RUSH.MEDALS[medal])

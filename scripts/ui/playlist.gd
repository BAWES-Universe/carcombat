extends Control
class_name Playlist

## Keyboard, controller and pointer share the same focus. Keep the original
## seat and arena indices stable so the title picker can jump to a location.
signal selected(options: Dictionary)
signal cancelled

const SEATS := ["solo", "duel", "coop"]
const LABELS := ["SOLO", "VERSUS", "CO-OP"]
const TYPES := ["DEATHMATCH", "BOUNTY", "COUCH DUEL", "COUCH + BOTS", "DUST CROWN"]
const CAPTIONS := [
	"1 DRIVER   /   4 BOTS",
	"GOLD TARGET   /   3 PTS",
	"2 DRIVERS   /   1 V 1",
	"2 DRIVERS   /   2 BOTS",
	"BATTLE ROYALE"
]
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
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
var _frontier := -1
var _rush_art: Texture2D
var _marks := []
var _hover := -2
var _pad_alert := 0.0
const PASS := preload("res://scripts/game/driver_pass.gd")
const AIR := preload("res://scripts/world/airborne.gd")
const SKY := Rect2(881, 25, 346, 50)
const TOP := [0, 1, 2, 20, 21, 22, 30]
const MODES := [4, 0, 1, 2, 3]
var weather := 0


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
		if _maps[i].id == BRIEF.FRONTIER:
			_frontier = 3 + i
		elif not _order.has(3 + i):
			_order.append(3 + i)
	_rush_art = _textures[_order[0] - 3]
	var hub := 3 + MapRegistry.ids().find("safat")
	if hub in _order:
		_order.erase(hub)
		_order.push_front(hub)
	_arena = _order[0]


func focus_arena(id: String) -> void:
	var target := 3 + _maps.find(MapRegistry.get_def(id))
	if target == _frontier:
		_pick_rule(4)
	elif target not in _order:
		return
	elif rule == 4:
		_pick_rule(0)
	index = target
	_arena = target


func _pick_rule(next: int) -> void:
	# Small maps are a deliberate Sprint choice. Never carry them into royale
	# from the title preview, a couch match, or a previous Sprint.
	if next == 4:
		_arena = _frontier if _frontier >= 0 else _order[0]
	elif _arena == _frontier:
		_arena = _order[0]
	rule = next


func _process(delta: float) -> void:
	if visible:
		_time += delta
		_pad_alert = maxf(0, _pad_alert - delta)
		queue_redraw()


func _tile(i: int) -> Rect2:
	if i < 3:
		return Rect2(62 + i * 125, 219, 119, 39)
	if i == 30:
		return Rect2(855, 105, 373, 165)
	if i >= 100:
		return Rect2(50 + MODES.find(i - 100) * 237, 284, 229, 63)
	var slot := _order.find(i)
	if rule == 4 and _frontier >= 0:
		if i == _frontier:
			return Rect2(50, 367, 388, 252)
		return Rect2(450 + slot % 5 * 158, 367 + (slot / 5) * 132, 146, 120)
	return Rect2(50 + slot % 5 * 237, 367 + (slot / 5) * 132, 229, 120)


func _rush_tile(i: int) -> Rect2:
	return Rect2(465 + i * 121, 219, 115, 39)


func _over(pos: Vector2) -> int:
	for i in 3:
		if _tile(i).has_point(pos):
			return i
		if _rush_tile(i).has_point(pos):
			return 20 + i
	if SKY.has_point(pos):
		return -3
	if _tile(30).has_point(pos):
		return 30
	for i in TYPES.size():
		if _tile(100 + i).has_point(pos):
			return 100 + i
	if rule == 4 and _frontier >= 0 and _tile(_frontier).has_point(pos):
		return _frontier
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
			if index in _order or index == _frontier:
				_arena = index
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var clicked := _over(event.position)
		accept_event()
		if clicked == -3:
			_weather(1)
		elif clicked == -1:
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
	var button: int = event.button_index if event is InputEventJoypadButton and event.pressed else -1
	if key in [KEY_Q, KEY_E] or button in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_weather(-1 if key == KEY_Q or button == JOY_BUTTON_LEFT_SHOULDER else 1)
	elif event.is_action_pressed("ui_cancel"):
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


func _weather(dir: int) -> void:
	weather = posmod(weather + dir, AIR.CHOICES.size())
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -7.0)


func _move(dx: int, dy: int) -> void:
	var crown := rule == 4 and _frontier >= 0
	if index in TOP:
		if dy > 0:
			index = 100 + rule
		elif dy < 0 and crown and index < 3:
			index = _frontier
		elif dy < 0:
			index = _order[_order.size() - 5 + roundi(TOP.find(index) * 4.0 / 6.0)]
		else:
			index = TOP[posmod(TOP.find(index) + dx, TOP.size())]
	elif index >= 100:
		var i := MODES.find(index - 100)
		if dy < 0:
			index = TOP[roundi(i * 1.5)]
		elif dy > 0:
			index = _arena
		else:
			_pick_rule(MODES[posmod(i + dx, MODES.size())])
			index = 100 + rule
	elif crown and index == _frontier:
		if dy:
			index = 100 + rule if dy < 0 else TOP[0]
		else:
			index = _order[0 if dx > 0 else 4]
	else:
		var slot := _order.find(index)
		if crown and ((dx < 0 and slot % 5 == 0) or (dx > 0 and slot % 5 == 4)):
			index = _frontier
		elif dy < 0 and slot < 5:
			index = 100 + rule
		elif dy > 0 and slot + 5 >= _order.size():
			index = TOP[roundi((slot % 5) * 1.5)]
		else:
			index = _order[posmod(slot + dx + 5 * dy, _order.size())]
	if index in _order or index == _frontier:
		_arena = index
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -10.0)


## Heatball duel / co-op and the two Couch Clash rules need a second device.
## Keep browsing open when unplugged. A newly connected controller can join
## without backing out to the title screen.
func _split() -> bool:
	return index in [1, 2] or (index in _order and rule in [2, 3])


func confirm(pads: Array = Input.get_connected_joypads()) -> void:
	if _split() and pads.is_empty():
		_pad_alert = 0.55
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -6.0)
		return
	if index < 3:
		selected.emit({"mode": "heatball", "seats": SEATS[index]})
	elif index >= 100:
		_pick_rule(index - 100)
		index = _arena
	elif index == 30:
		selected.emit(PASS.stage(0))
	elif index >= 20:
		selected.emit({"mode": "rush", "map": RUSH.COURSES.keys()[index - 20], "autostart": true})
	else:
		var opts: Dictionary = {
			"mode": ["deathmatch", "bounty", "clash", "clash", "royale"][rule],
			"map": _maps[index - 3].id,
			"weather": AIR.CHOICES[weather]
		}
		if rule in [2, 3]:
			opts.merge({"bots": 0 if rule == 2 else 2, "autostart": true})
		selected.emit(opts)


func _image(tex: Texture2D, r: Rect2, zoom := 1.0) -> void:
	if not tex:
		return
	var dim := tex.get_size()
	var src := r.size * minf(dim.x / r.size.x, dim.y / r.size.y) / zoom
	draw_texture_rect_region(tex, r, Rect2((dim - src) * 0.5, src))


func _draw() -> void:
	D.backdrop(self)
	D.heading(self, "PLAYLISTS", "")
	var pad := D.using_pad()
	D.type(self, Vector2(368, 59), "KUWAIT    /    LOCAL SERIES", 18, D.SOFT)
	D.plate(self, SKY, Color("223447") if _hover != -3 else Color("324f62"), 8)
	D.PADS.draw_key(self, Vector2(912, 50), D.pad_label("LB") if pad else "Q", D.GOLD, 26)
	D.PADS.draw_key(self, Vector2(1196, 50), D.pad_label("RB") if pad else "E", D.GOLD, 26)
	draw_string(_big, Vector2(940, 57), AIR.LABELS[weather], HORIZONTAL_ALIGNMENT_CENTER, 230, 22, D.IVORY)
	for i in 3:
		var r := Rect2(50 + 403 * i, 105, 393 if i < 2 else 373, 165)
		if i == 2:
			r = _tile(30)
		var focused := index == 30 if i == 2 else (index in [20, 21, 22] if i == 1 else index < 3)
		if focused:
			draw_rect(r.grow(3), D.GOLD)
		_image([_poster, _rush_art, _textures[_order[0] - 3]][i], r, 1.04 + 0.03 * sin(_time * .4))
		D.fade(self, r, Color("071321ed"), Color("0d111b33"))
		D.fade(self, r, Color("080f1a00"), Color("060b13e8"), false)
		var col: Color = [D.ICE, D.HOT, D.GOLD][i]
		draw_rect(Rect2(r.position.x, 105, 4, 165), col)
		var sub: String = ["CAR SOCCER    /    2 V 2", "TIME TRIAL    /    3 STAGES", "TOURNAMENT    /    3 ROUNDS"][i]
		D.type(self, r.position + Vector2(19, 30), sub, 17, col)
		D.type(self, r.position + Vector2(16, 92), ["HEATBALL", "965 RUSH", "FINAL CALL"][i], 60, D.IVORY, true)
	if PASS.value("personal_best") > 0:
		D.type(self, Vector2(1103, 135), "BEST   %d / 30" % PASS.value("personal_best"), 16, D.GOLD)
	_choice(Rect2(871, 219, 340, 39), "RACE FOR THE LAST FLIGHT", index == 30)
	for i in 3:
		_choice(_tile(i), LABELS[i], index == i)
		_choice(_rush_tile(i), ["PORT", "SOUQ", "MUTLA"][i], index == 20 + i, _marks[i])
	for i in TYPES.size():
		var r := _tile(i + 100)
		if index == i + 100 or _hover == i + 100:
			draw_rect(r.grow(3), D.GOLD)
		draw_rect(r, D.HOT if i == rule else Color("293f55") if i == 4 else Color("1c2b3d"))
		var col := D.INK if i == rule else D.IVORY
		HudIcons.draw(
			self,
			["skull", "crown", "car", "car", "crown"][i],
			r.position + Vector2(27, 31),
			15,
			D.GOLD if i == 4 and i != rule else col
		)
		D.type(self, r.position + Vector2(53, 29), TYPES[i], 25, col, true)
		D.type(self, r.position + Vector2(53, 50), CAPTIONS[i], 15, col if i == rule else D.SOFT)
	if rule == 4 and _frontier >= 0:
		_draw_arena(_frontier)
	for idx in _order:
		_draw_arena(idx)
	draw_rect(Rect2(50, 639, 1178, 1), Color(D.IVORY, 0.22))
	D.prompt(self, Vector2(50, 678), "B" if pad else "ESC", "BACK")
	var hint: String = [
		"DEATHMATCH   /   FIRST TO 10   /   12 S TO SCOUT",
		"TAKE DOWN THE LEADER FOR TRIPLE POINTS",
		"COUCH DUEL   /   SPLIT SCREEN   /   FIRST TO 5",
		"SPLIT SCREEN   /   2 BOTS JOIN THE FIGHT",
		"ONE LIFE   /   OUTRUN THE SAND WALL   /   LAST CAR WINS"
	][rule]
	var count := mini(2, Input.get_connected_joypads().size())
	var missing := _split() and count == 0
	if _split() or index in [102, 103]:
		hint = [
			"CONNECT A CONTROLLER FOR P2",
			"SPLIT SCREEN   /   P1 KEYBOARD + MOUSE   /   P2 CONTROLLER",
			"SPLIT SCREEN   /   TWO CONTROLLERS"
		][count]
	elif index == 30:
		hint = "PORT  /  SOUQ  /  SAFAT      /      EARN 20 POINTS TO TAKE THE CUP"
	elif index == 0:
		hint = "1 DRIVER   +   3 BOTS"
	elif index in [20, 21, 22]:
		hint = "CHASE YOUR GHOST   /   BEAT THE CLOCK"
	elif index == _frontier:
		hint = "20 S TO SCOUT   /   LOOT THE FARMS   /   BEAT THE STORM"
	elif rule == 4 and index in _order:
		hint = "%s   /   12 S TO SCOUT   /   LAST CAR WINS" % BRIEF.format_storm(_maps[index - 3].id)

	if missing:
		D.plate(self, Rect2(396, 657, 448, 42), D.HOT if _pad_alert > 0.0 else D.GOLD, 8)
	draw_string(ThemeDB.fallback_font, Vector2(195, 684), hint, HORIZONTAL_ALIGNMENT_CENTER, 850, 18,
		D.INK if missing else D.IVORY)
	if not missing:
		D.prompt(self, Vector2(1067, 678), "A" if pad else "ENTER", "SELECT", D.GOLD)


func _draw_arena(idx: int) -> void:
	var r := _tile(idx)
	var sel := index == idx
	var arena: MapDef = _maps[idx - 3]
	var forecast: String = AIR.CLIMATE.get(arena.id, "clear") if weather == 0 else AIR.CHOICES[weather]
	if sel:
		draw_rect(r.grow(3), D.GOLD)
	_image(_textures[idx - 3], r, 1.07 if sel else 1.0)
	D.fade(self, r, Color("06101a08"), Color("040913fd"), false)
	D.fade(self, Rect2(r.position + Vector2(0, r.size.y * 0.4), r.size * Vector2(1, 0.6)), Color(D.INK, 0), Color(D.INK, 0.58), false)
	var title := arena.display_name.to_upper()
	var col := D.GOLD if sel else D.IVORY
	var p := r.position
	if idx == _frontier:
		D.plate(self, Rect2(p + Vector2(16, 16), Vector2(166, 35)), D.GOLD, 7)
		HudIcons.draw(self, "crown", p + Vector2(36, 33), 11, D.INK)
		D.type(self, p + Vector2(55, 40), BRIEF.format_storm(arena.id), 19, D.INK)
		D.type(self, p + Vector2(20, 152), "16 DRIVERS    /    " + forecast.to_upper(), 17, D.ICE)
		D.type(self, p + Vector2(17, 199), title, 46, col, true)
		D.type(self, p + Vector2(20, 232), BRIEF.diameter(arena) + " ACROSS    /    SOUTH KUWAIT", 17, D.IVORY)
		return
	var sprint := rule == 4
	var tag := BRIEF.diameter(arena) + "   /   " + ("SPRINT" if sprint else forecast.to_upper())
	var w := _big.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 18
	D.plate(self, Rect2(p + Vector2(8, 8), Vector2(w, 24)), Color("08121ef2"), 4)
	D.type(self, p + Vector2(17, 26), tag, 16, D.GOLD if sprint else D.IVORY, true)
	if sprint:
		D.type(self, p + Vector2(10, 89), title, 19, col, true)
		D.type(self, p + Vector2(10, 109), forecast.to_upper(), 13, D.SOFT)
	else:
		D.type(self, p + Vector2(12, 86), title, 27, col, true)
		D.type(self, p + Vector2(13, 108), BRIEF.best(arena), 14, D.ICE, true)


func _choice(r: Rect2, label: String, sel: bool, medal := -1) -> void:
	D.plate(self, r, D.GOLD if sel else Color("101f32ed"), 8)
	draw_string(
		_big, r.position + Vector2(0, 27), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, D.INK if sel else D.IVORY
	)
	if medal > 0:
		draw_circle(r.end - Vector2(14, 20), 9, D.INK)
		draw_circle(r.end - Vector2(14, 20), 7, RUSH.MEDALS[medal])

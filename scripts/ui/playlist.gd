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
	"BATTLE ROYALE   /   12"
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
		if not _order.has(3 + i):
			_order.append(3 + i)
	_rush_art = _textures[_order[0] - 3]
	var hub := 3 + MapRegistry.ids().find("safat")
	if hub in _order:
		_order.erase(hub)
		_order.push_front(hub)
	_arena = _order[0]


func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()


func _tile(i: int) -> Rect2:
	if i < 3:
		return Rect2(62 + i * 125, 219, 119, 39)
	if i == 30:
		return Rect2(855, 105, 373, 165)
	if i >= 100:
		return Rect2(50 + MODES.find(i - 100) * 237, 284, 229, 63)
	var slot := _order.find(i)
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
	if index in TOP:
		if dy > 0:
			index = 100 + rule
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
			rule = MODES[posmod(i + dx, MODES.size())]
			index = 100 + rule
	else:
		var slot := _order.find(index)
		if dy < 0 and slot < 5:
			index = 100 + rule
		elif dy > 0 and slot + 5 >= _order.size():
			index = TOP[roundi((slot % 5) * 1.5)]
		else:
			index = _order[posmod(slot + dx + 5 * dy, _order.size())]
	if index in _order:
		_arena = index
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -10.0)


func confirm() -> void:
	if index < 3:
		selected.emit({"mode": "heatball", "seats": SEATS[index]})
	elif index >= 100:
		rule = index - 100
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
	for idx in _order:
		var r := _tile(idx)
		var sel := index == idx
		if sel:
			draw_rect(r.grow(3), D.GOLD)
		_image(_textures[idx - 3], r, 1.10 if sel else 1.0)
		D.fade(self, r, Color("06101a16"), Color("040913f4"), false)
		var arena = _maps[idx - 3]
		var forecast: String = AIR.CLIMATE.get(arena.id, "clear") if weather == 0 else AIR.CHOICES[weather]
		var badge := "NEW    /    " if arena.id == "safat" else ""
		var tag := badge + forecast.to_upper()
		var w := _big.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 24
		D.plate(self, Rect2(r.position + Vector2(10, 10), Vector2(w, 24)), Color("08121ee8"), 5)
		D.type(self, r.position + Vector2(22, 28), tag, 16, D.GOLD if badge else D.IVORY, true)
		D.type(
			self,
			r.position + Vector2(14, 105),
			str(arena.display_name).to_upper(),
			28,
			D.GOLD if sel else D.IVORY,
			true
		)
	draw_rect(Rect2(50, 639, 1178, 1), Color(D.IVORY, 0.22))
	D.prompt(self, Vector2(50, 678), "B" if pad else "ESC", "BACK")
	var hint: String = [
		"FIRST TO 10   /   CHOOSE AN ARENA",
		"TAKE DOWN THE LEADER FOR TRIPLE POINTS",
		"SPLIT SCREEN   /   FIRST TO 5",
		"SPLIT SCREEN   /   2 BOTS JOIN THE FIGHT",
		"ONE LIFE   /   OUTRUN THE SAND WALL   /   LAST CAR WINS"
	][rule]
	if index == 30:
		hint = "PORT  /  SOUQ  /  SAFAT      /      EARN 20 POINTS TO TAKE THE CUP"
	elif index == 0:
		hint = "1 DRIVER   +   3 BOTS"
	elif index < 3:
		hint = [
			"SPLIT SCREEN   /   WASD + ARROWS",
			"SPLIT SCREEN   /   P1 KEYS + P2 PAD",
			"SPLIT SCREEN   /   2 CONTROLLERS"
		][mini(2, Input.get_connected_joypads().size())]
	elif index in [20, 21, 22]:
		hint = "CHASE YOUR GHOST   /   BEAT THE CLOCK"
	draw_string(ThemeDB.fallback_font, Vector2(195, 684), hint, HORIZONTAL_ALIGNMENT_CENTER, 850, 18, D.IVORY)
	D.prompt(self, Vector2(1067, 678), "A" if pad else "ENTER", "SELECT", D.GOLD)


func _choice(r: Rect2, label: String, sel: bool, medal := -1) -> void:
	D.plate(self, r, D.GOLD if sel else Color("101f32ed"), 8)
	draw_string(
		_big, r.position + Vector2(0, 27), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 20, D.INK if sel else D.IVORY
	)
	if medal > 0:
		draw_circle(r.end - Vector2(14, 20), 9, D.INK)
		draw_circle(r.end - Vector2(14, 20), 7, RUSH.MEDALS[medal])

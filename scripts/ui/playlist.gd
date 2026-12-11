extends Control
class_name Playlist

## One row of local team arrangements, one of free-for-all arenas.
signal selected(options: Dictionary)
signal cancelled

const SEATS := ["solo", "duel", "coop"]
const LABELS := ["SOLO", "VERSUS", "CO-OP"]
const INK := Color("070c19")
const BONE := HudIcons.BONE
const GOLD := Color("ffcd55")
const CYAN := Color("42dfff")
const HOT := Color("ff7031")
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
		_textures.append(load(m.thumbnail))


func _process(delta: float) -> void:
	if visible:
		_time += delta
		queue_redraw()


func _tile(i: int) -> Rect2:
	if i < 3:
		return Rect2(72 + i * 204, 295, 191, 65)
	var w := 1152.0 / _maps.size()
	return Rect2(72 + w * (i - 3), 453, w - 16, 159)


func _over(pos: Vector2) -> int:
	for i in 3 + _maps.size():
		if _tile(i).has_point(pos):
			return i
	if Rect2(72, 643, 152, 47).has_point(pos):
		return -1
	if Rect2(993, 641, 180, 55).has_point(pos):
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


func _label(at: Vector2, msg: String, px: int, col: Color, font: Font = _big) -> void:
	HudIcons.text(self, font, at, msg, px, col, HORIZONTAL_ALIGNMENT_LEFT, -1, 0)


func _fade(r: Rect2, horizontal: bool) -> void:
	var clear := Color(INK, 0)
	var colors := [INK, clear, clear, INK] if horizontal else [clear, clear, INK, INK]
	draw_polygon(
		PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray(colors)
	)


func _focus(i: int) -> void:
	if index == i:
		var r := _tile(i)
		draw_rect(r.grow(4), Color(GOLD, 0.85 + 0.15 * sin(6 * _time)), false, 4)
		draw_rect(Rect2(r.position.x - 5, r.position.y - 5, 7, r.size.y + 10), GOLD)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("060c1bf7"))
	_label(Vector2(70, 78), "PLAYLISTS", 50, BONE)
	_label(Vector2(1020, 70), "LOCAL PLAY", 18, GOLD, _small)
	draw_rect(Rect2(72, 99, 1136, 2), Color("354357"))
	# Rendered in-game on the actual pitch, cropped to a panoramic card.
	var hero := Rect2(604, 120, 604, 264)
	draw_texture_rect_region(_poster, hero, Rect2(0, 78, 1280, 560))
	_fade(Rect2(604, 120, 160, 264), true)
	_label(Vector2(72, 150), "FURNACE BAY    /    2 V 2", 19, CYAN, _small)
	_label(Vector2(70, 228), "HEATBALL", 82, BONE)
	_label(Vector2(75, 262), "CAR SOCCER     /     5 GOALS     /     3 MIN", 17, GOLD, _small)
	for i in 3:
		var r := _tile(i)
		draw_rect(r, Color("192c42") if index != i else Color("26506b"))
		HudIcons.draw(self, "car", r.position + Vector2(26, 32), 14, CYAN)
		if i > 0:
			HudIcons.draw(self, "car", r.position + Vector2(62, 32), 14, HOT if i == 1 else CYAN)
		_label(r.position + Vector2(55 if i == 0 else 82, 40), LABELS[i], 23, BONE)
		_focus(i)
	_label(Vector2(72, 429), "DEATHMATCH", 29, BONE)
	_label(Vector2(350, 426), "5 CARS     /     10 KILLS     /     3 MIN", 15, HOT, _small)
	for i in _maps.size():
		var r := _tile(3 + i)
		var crop := 270 * r.size.x / r.size.y
		draw_texture_rect_region(_textures[i], r, Rect2((480 - crop) / 2, 0, crop, 270))
		_fade(Rect2(r.position + Vector2(0, 42), r.size - Vector2(0, 42)), false)
		var label: String = _maps[i].display_name.to_upper()
		HudIcons.text(
			self, _big, r.position + Vector2(0, 140), label, 18, BONE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 3
		)
		_focus(3 + i)
	_label(Vector2(72, 675), "ESC   BACK", 16, BONE, _small)
	var hint := "CAR SELECT"
	if index == 0:
		hint = "1 DRIVER  +  3 BOTS"
	elif index < 3:
		hint = "SPLIT SCREEN   /   P1  WASD      P2  ARROWS OR PAD"
	_label(Vector2(294, 675), hint, 16, CYAN if index < 3 else HOT, _small)
	HudIcons.draw(self, "play", Vector2(1027, 668), 13, GOLD)
	_label(Vector2(1056, 675), "ENTER", 19, GOLD, _small)

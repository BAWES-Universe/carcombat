extends Control
class_name Playlist

## Play selects the activity. The number of people on this machine is independent
## of the network, so player two can come along to a public lobby or a code invite.
signal selected(options: Dictionary)
signal online_action(action: String, rule: int, arena: String, split: bool)
signal stories(duel: bool)
signal cancelled

const M := preload("res://scripts/ui/play_modes.gd")
const D := preload("res://scripts/ui/ui_theme.gd")
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
const AIR := preload("res://scripts/world/airborne.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
const RUSH := preload("res://scripts/game/rush_records.gd")
const POSTER := Rect2(469, 129, 757, 336)
const MAIN := Rect2(469, 563, 285, 59)
const SECONDARY := Rect2(766, 563, 209, 59)
const CUSTOM := Rect2(987, 563, 239, 59)
const SEAT := Rect2(881, 24, 345, 58)
const INVITE := Rect2(960, 650, 266, 49)

var online := false
var split := false
var mode := "ffa"
var weather := 0
var _road := "safat"
var _frontier := BRIEF.FRONTIER
var _course: String = RUSH.COURSES.keys()[0]
var _last := ["ffa", "duel", "coop"]
var _picker: Control
var _list := Control.new()
var _rows: Array[Button] = []
var _actions: Array[Button] = []
var _keys: Array
var _art: Texture2D
var _art_size := Vector2.ZERO
var _focus_time := 0.0
var _pad_alert := 0.0
var _seat: Button
var _tabs: Array[Button] = []
var _join: Button
var _back: Button
var _big := HudIcons.display_font()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_list)
	_list.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_list.mouse_filter = MOUSE_FILTER_IGNORE
	_list.draw.connect(_paint)
	for i in M.SOLO.size():
		var row := _button("", Rect2(), confirm, true)
		# Mouse clicks browse. Only the explicit action strip can open a room.
		# Keyboard and pad already have a highlighted row and can confirm it.
		row.button_mask = 0
		row.focus_entered.connect(_preview.bind(i))
		_rows.append(row)
	_tabs.append(_button("Offline", Rect2(296, 25, 156, 57), set_online.bind(false)))
	_tabs.append(_button("Online", Rect2(454, 25, 156, 57), set_online.bind(true)))
	_seat = _button("Split screen", SEAT, toggle_split)
	_back = _button("Back", Rect2(46, 646, 148, 61), _cancel)
	_join = _button("Join by code", INVITE, _network.bind("join"))
	_actions.append(_button("", MAIN, confirm, true))
	_actions.append(_button("Find game", SECONDARY, _network.bind("find"), true))
	_actions.append(_button("", CUSTOM, customize, true))
	_refresh()


## Pointer shortcuts and gamepad prompts share the action methods. Only
## playlist rows and the primary action strip participate in spatial focus.
func _button(label: String, rect: Rect2, action: Callable, focus := false) -> Button:
	var b := Button.new()
	b.accessibility_name = label
	b.flat = true
	b.focus_mode = FOCUS_ALL if focus else FOCUS_NONE
	for state in ["focus", "normal", "hover", "pressed", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	b.position = rect.position
	b.size = rect.size
	b.pressed.connect(action)
	_list.add_child(b)
	return b


func _context() -> int:
	return 2 if online else int(split)


func _refresh() -> void:
	_keys = M.list(online, split)
	mode = _last[_context()]
	var pitch := minf(85, 490.0 / _keys.size())
	for i in _rows.size():
		var row := _rows[i]
		row.visible = i < _keys.size()
		if not row.visible:
			continue
		var id: String = _keys[i]
		row.position = Vector2(52, 134 + pitch * i)
		row.size = Vector2(385, pitch - 6)
		row.accessibility_name = M.TITLES[id]
		row.accessibility_description = M.brief(id, split, online)
		row.focus_neighbor_top = row.get_path_to(_rows[posmod(i - 1, _keys.size())])
		row.focus_neighbor_bottom = row.get_path_to(_rows[(i + 1) % _keys.size()])
		row.focus_neighbor_right = row.get_path_to(_actions[0])
		row.focus_neighbor_left = "."
	_seat.accessibility_name = "Remove player 2" if split else "Add player 2 for split screen"
	_preview(_keys.find(mode))
	resume()


func resume() -> void:
	show()
	_list.show()
	_rows[_keys.find(mode)].grab_focus()


func _preview(i: int) -> void:
	if i < 0 or i >= _keys.size():
		return
	if _keys[i] != mode:
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -9)
	mode = _keys[i]
	_last[_context()] = mode
	var path := "res://assets/%s.jpg" % M.ART[mode]
	if mode in ["duos", "royale"]:
		path = MapRegistry.get_def(arena_id()).thumbnail
	_art = load(path) if ResourceLoader.exists(path) else load(MapRegistry.get_def(arena_id()).thumbnail)
	_art_size = _art.get_size()
	_focus_time = 0.0
	_actions[0].accessibility_name = M.action(mode, online, split)
	_actions[1].visible = online
	_actions[2].visible = online or mode in ["ffa", "duel", "local_coop", "bounty", "royale", "rush"]
	_actions[2].accessibility_name = "Match settings" if online else ("Change course" if mode == "rush" else "Change arena")
	var choices := _actions.filter(func(b): return b.visible)
	for n in choices.size():
		var button: Button = choices[n]
		var row := button.get_path_to(_rows[i])
		button.focus_neighbor_left = button.get_path_to(choices[n-1]) if n else row
		button.focus_neighbor_right = button.get_path_to(choices[n+1]) if n + 1 < choices.size() else "."
		button.focus_neighbor_top = row
		button.focus_neighbor_bottom = row
	_list.queue_redraw()


func set_online(value: bool) -> void:
	if online != value:
		online = value
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -6)
	_refresh()


func toggle_split() -> void:
	split = not split
	_pad_alert = 0.0
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -6)
	_refresh()


func restore_online(id: String, arena: String, pair: bool) -> void:
	online = true
	split = pair
	if id in M.ONLINE:
		_last[2] = id
	if id not in ["duos", "royale", "heatball"] and not BRIEF.RULES.is_frontier(arena) and MapRegistry.has(arena):
		_road = arena
	_refresh()


func focus_arena(id: String) -> void:
	if BRIEF.RULES.is_frontier(id):
		_frontier = id
		_last[0] = "royale"
	elif MapRegistry.has(id):
		_road = id
	_refresh()


func arena_id() -> String:
	match mode:
		"royale": return BRIEF.FRONTIER if online else _frontier
		"duos": return "jal"
		"rush": return _course
		"heatball", "soccer_vs", "soccer_coop": return "furnace"
		"tour": return PASS.CUP[0].map
	return _road


func _blocked() -> bool:
	return split and Input.get_connected_joypads().is_empty()


func _network(action: String) -> void:
	if _blocked() and action in ["host", "find"]:
		_missing_pad()
		return
	online_action.emit(action, M.RULE.get(mode, 4), arena_id(), split)


func _missing_pad() -> void:
	_pad_alert = 1.2
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -6)


func confirm(pads: Array = Input.get_connected_joypads()) -> void:
	if mode == "together":
		_last[2] = "coop"
		set_online(true)
	elif split and pads.is_empty():
		_missing_pad()
	elif online:
		_network("host")
	elif mode in ["story", "rivals"]:
		stories.emit(mode == "rivals")
	elif mode == "tour":
		selected.emit(PASS.stage(0))
	elif mode == "rush":
		selected.emit({"mode":"rush", "map":_course, "autostart":true})
	elif mode in ["heatball", "soccer_vs", "soccer_coop"]:
		var seats := {"heatball":"solo", "soccer_vs":"duel", "soccer_coop":"coop"}
		selected.emit({"mode":"heatball", "seats":seats[mode]})
	else:
		var opts := {"mode": "deathmatch" if mode == "ffa" else mode, "map": arena_id(), "weather": AIR.CHOICES[weather]}
		if split:
			opts.mode = "clash"
			if mode == "local_coop":
				opts.coop = true
			opts.bots = 0 if mode == "duel" else 2
		selected.emit(opts)


func customize() -> void:
	if not _actions[2].visible:
		return
	if online:
		_network("custom")
		return
	_list.hide()
	_picker = load("res://scripts/ui/play_arenas.gd").new()
	add_child(_picker)
	_picker.configure("clash" if split else ("deathmatch" if mode == "ffa" else mode), arena_id(), weather)
	_picker.picked.connect(_apply_arena)
	_picker.cancelled.connect(_dismiss_picker)


func _apply_arena(id: String, sky: int) -> void:
	match mode:
		"rush": _course = id
		"royale": _frontier = id
		_: _road = id
	if mode != "rush":
		weather = sky
	_dismiss_picker()


func _dismiss_picker() -> void:
	_picker.hide()
	_picker.queue_free()
	_picker = null
	resume()


func _cancel() -> void:
	cancelled.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not _list.is_visible_in_tree() or not event.is_pressed() or event.is_echo():
		return
	var key: int = event.keycode if event is InputEventKey else KEY_NONE
	var pad: int = event.button_index if event is InputEventJoypadButton else -1
	if event.is_action_pressed("ui_cancel"):
		_cancel()
	elif key in [KEY_Q, KEY_E, KEY_TAB] or pad in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		set_online(not online)
	elif key == KEY_P or pad == JOY_BUTTON_START:
		toggle_split()
	elif key == KEY_J or pad == JOY_BUTTON_BACK:
		_network("join")
	elif key == KEY_X or pad == JOY_BUTTON_X:
		customize()
	elif online and (key == KEY_Y or pad == JOY_BUTTON_Y):
		_network("find")
	elif key in [KEY_W, KEY_S]:
		_rows[posmod(_keys.find(mode) + (1 if key == KEY_S else -1), _keys.size())].grab_focus()
	else:
		return
	if is_inside_tree():
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _list.is_visible_in_tree():
		_focus_time += delta
		_pad_alert = maxf(0, _pad_alert - delta)
		_list.queue_redraw()


func _paint() -> void:
	var ci := _list
	var pad := D.using_pad()
	D.backdrop(ci)
	D.heading(ci, "PLAY", "")
	for i in 2:
		var r := _tabs[i].get_rect()
		var active := int(online) == i
		if _tabs[i].is_hovered() or active:
			D.fade(ci, r, Color(D.GOLD, 0), Color(D.GOLD, 0.14 if active else 0.06), false)
		if active:
			ci.draw_rect(Rect2(r.position.x, 78, r.size.x, 4), D.GOLD)
		ci.draw_string(_big, r.position + Vector2(0, 39), "ONLINE" if i else "OFFLINE",
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 29, D.GOLD if active else D.SOFT)
	for i in 2:
		var lab := ("LB" if i == 0 else "RB") if pad else ("Q" if i == 0 else "E")
		D.PADS.draw_key(ci, Vector2(262 if i == 0 else 646, 54), D.pad_label(lab), D.IVORY)
	var blocked := _blocked()
	var tint := D.HOT if blocked else (D.ICE if split else D.IVORY)
	D.plate(ci, SEAT, Color("263a50") if _seat.is_hovered() else Color("142332"), 9)
	var key := D.pad_label("START") if pad else "P"
	D.PADS.draw_key(ci, Vector2(938, 53), key, tint)
	D.type(ci, Vector2(999, 51), "REMOVE PLAYER 2" if split else "ADD PLAYER 2", 24, tint, true)
	D.type(ci, Vector2(999, 71), "SPLIT SCREEN" if not split else _devices(), 15, D.IVORY)
	D.type(ci, Vector2(52, 118), ("SPLIT SCREEN" if split else "ONE PLAYER") + ("   /   ONLINE" if online else "   /   OFFLINE"), 16, D.SOFT)
	D.type(ci, Vector2(469, 118), _caption(), 16, D.ICE)
	for i in _keys.size():
		_draw_row(i)
	_draw_poster()
	var intro := M.brief(mode, split, online)
	D.type(ci, Vector2(470, 500), intro, 19, D.IVORY)
	D.type(ci, Vector2(470, 536), _details(), 18, D.ICE, true)
	var accept := "A" if pad else "ENTER"
	_action(0, "" if _actions[1].has_focus() or _actions[2].has_focus() else accept, M.action(mode, online, split))
	if online:
		_action(1, accept if _actions[1].has_focus() else "Y", "FIND GAME")
	if _actions[2].visible:
		_action(2, accept if _actions[2].has_focus() else "X", "SETTINGS" if online else ("COURSE" if mode == "rush" else "ARENA"))
	ci.draw_rect(Rect2(50, 641, 1178, 1), Color(D.IVORY, 0.20))
	D.prompt(ci, Vector2(52, 674), "B" if pad else "ESC", "BACK", D.GOLD if _back.is_hovered() else D.IVORY)
	if blocked:
		if _pad_alert > 0:
			D.plate(ci, Rect2(237, 651, 700, 47), D.GOLD)
		D.type(ci, Vector2(257, 681), "Connect a controller for player 2 or remove them to play solo.", 18, D.INK if _pad_alert > 0 else D.GOLD)
	elif online:
		D.type(ci, Vector2(214, 681), "Rooms are public. Find Game searches this mode across arenas.", 17, D.SOFT)
	else:
		D.type(ci, Vector2(214, 681), "Take both players online to fight bots together." if split else "Play together on one screen by adding player 2.", 17, D.SOFT)
	D.plate(ci, INVITE, Color("2b465d") if _join.is_hovered() else Color("192b3e"), 8)
	D.prompt(ci, Vector2(988, 675), "BACK" if pad else "J", "JOIN BY CODE", D.ICE)


func _devices() -> String:
	var n := Input.get_connected_joypads().size()
	return ["CONNECT A CONTROLLER", "KEYBOARD + PAD", "TWO CONTROLLERS"][mini(n, 2)]


func _browsing(i: int) -> bool:
	var button := _actions[i]
	return button.visible and (button.has_focus() or (button.is_hovered() and not D.using_pad()))


func _caption() -> String:
	if _browsing(1):
		return "FIND GAME    /    ANY ARENA"
	if _browsing(2):
		return "HOST SETTINGS" if online else "CHOOSE A LOCATION"
	if online:
		return "HOST A PUBLIC ROOM"
	return "LOCAL MATCH" if split else "SOLO PLAY"


func _details() -> String:
	var arena := MapRegistry.get_def(arena_id())
	if online:
		if _browsing(1):
			return "OPEN LOBBIES     /     HOST CHOOSES THE RULES"
		var count := BRIEF.capacity(arena.id, mode)
		var party := "2 PLAYERS" if split else "YOU"
		var local := 2 if split else 1
		var field := "%s + %d BOTS" % [party, count - local]
		if mode == "coop":
			field = "%s + %d ALLIED BOTS    VS    %d BOTS" % [party, count / 2 - local, count / 2]
		return "%s    /    %s    /    STREET AI" % [arena.display_name.to_upper(), field]
	match mode:
		"together": return "ONLINE    /    CO-OP VS BOTS"
		"story": return "KUWAIT    /    HOME DUELS AND ENDINGS"
		"rivals": return "PLAYER 1 CHOOSES THE ARENA"
		"tour": return "SHUWAIKH PORT    /    SOUQ    /    SAFAT"
		"rush":
			var best := RUSH.best_time(arena.id)
			return arena.display_name.to_upper() + ("    /    BEST  " + RUSH.stamp(best) if best > 0 else "    /    SET YOUR FIRST TIME")
		"heatball", "soccer_coop", "soccer_vs": return "FURNACE    /    CAR SOCCER"
	var climate: String = AIR.CHOICES[weather] if weather else AIR.CLIMATE.get(arena.id, "clear")
	var meta := BRIEF.format_storm(arena.id) if mode == "royale" else ("NO BOTS" if mode == "duel" else ("2 BOTS" if split else "4 BOTS"))
	return "%s    /    %s    /    %s    /    %s" % [arena.display_name.to_upper(), BRIEF.diameter(arena), climate.to_upper(), meta]


func _draw_row(i: int) -> void:
	var ci := _list
	var r := _rows[i].get_rect()
	var id: String = _keys[i]
	var current := mode == id
	var accent := D.INK if current else D.IVORY
	if current:
		D.plate(ci, r, D.GOLD if _rows[i].has_focus() else Color("e0aa50"), 10)
		D.plate(ci, Rect2(r.position - Vector2(8, 0), Vector2(7, r.size.y)), D.HOT, 3)
		D.slashes(ci, Vector2(r.end.x - 32, r.get_center().y - 12), 24, 2, D.INK)
	else:
		D.fade(ci, r, Color("203347"), Color("13212e"))
		if _rows[i].is_hovered() and not D.using_pad():
			ci.draw_rect(r, D.ICE, false, 2)
	var mid := Vector2(r.position.x, r.get_center().y)
	HudIcons.draw(ci, M.ICONS[id], mid + Vector2(37, 0), 17, D.IVORY if current else D.ICE)
	D.type(ci, mid + Vector2(73, 9), M.TITLES[id], 29, accent, true)


func _draw_poster() -> void:
	var ci := _list
	var size := _art_size
	var src := POSTER.size * minf(size.x / POSTER.size.x, size.y / POSTER.size.y)
	var zoom := 1.0 + 0.018 * smoothstep(0, 0.42, _focus_time)
	src /= zoom
	ci.draw_texture_rect_region(_art, POSTER, Rect2((size - src) * 0.5, src))
	D.fade(ci, Rect2(469, 310, 757, 155), Color(D.INK, 0), Color("060912fa"), false)
	D.plate(ci, Rect2(490, 147, 174, 38), Color("08121ef5"), 7)
	var badge := M.format(mode, online, split, BRIEF.RULES.is_frontier(arena_id()))
	if online and (_browsing(1)):
		badge = "2 SEATS" if split else "1 SEAT"
	ci.draw_string(_big, Vector2(490, 174), badge,
		HORIZONTAL_ALIGNMENT_CENTER, 174, 24, D.GOLD)
	D.type(ci, Vector2(493, 379), M.TAGS[mode], 22, D.GOLD, true)
	D.type(ci, Vector2(490, 447), M.TITLES[mode], 73, D.IVORY, true)


func _action(i: int, key: String, text: String) -> void:
	var r := _actions[i].get_rect()
	var focus := _actions[i].has_focus()
	var active := focus or (i == 0 and not key.is_empty())
	var ink := D.INK if active else D.IVORY
	if focus or (_actions[i].is_hovered() and not D.using_pad()):
		D.plate(_list, r.grow(4), D.IVORY, 10)
	D.plate(_list, r, D.GOLD if active else Color("263a50"), 9)
	if key.is_empty():
		_list.draw_string(_big, Vector2(r.position.x, r.get_center().y + 8), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 25, ink)
		return
	var label := D.pad_label(key) if D.using_pad() else key
	var w := D.PADS.width(label, 28)
	var full := w + 12 + _big.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
	var start := r.get_center() - Vector2(full * 0.5, 0)
	D.PADS.draw_key(_list, start + Vector2(w * 0.5, 0), label, ink)
	D.type(_list, start + Vector2(w + 12, 8), text, 25, ink, true)

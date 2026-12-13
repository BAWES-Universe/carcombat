extends Control

## An invite addresses a public match, never an arbitrary network endpoint.
## Hostnames only come from the shipped build or the local Advanced panel.
signal cancelled
signal launch(options: Dictionary)

const D := preload("res://scripts/ui/ui_theme.gd")
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
const RELEASE := preload("res://scripts/release_info.gd")
const RULES := NetSession.ONLINE_MODES
# Co-op uses the existing team rules and a different seat policy.
const COOP := 4
const LABELS := ["FREE FOR ALL", "TEAMS", "BOUNTY", "DUST CROWN   /   ROYALE", "CO-OP   /   VS AI"]
const BRIEFS := [
	"EVERY DRIVER FOR THEMSELVES", "TWO TEAMS   /   ONE SCORE",
	"HUNT THE LEADER   /   TRIPLE POINTS", "ONE LIFE   /   OUTRUN THE STORM",
	"ALL HUMAN DRIVERS ON ONE TEAM"
]
const NAMES := ["VIPER", "RACER", "COMET", "ROVER", "STORM", "FALCON"]
var arenas := OptionButton.new()
var _rule := OptionButton.new()
var _listing_mode := ""
var _coop := false
var _target := -1  # -1 follows arena capacity, zero means humans only.
var _less: Button
var _more: Button
var _fill: Button
var _skill := OptionButton.new()
var _couch: Button
var _seat_count := 1
var _join_open: Button
var _last_arena := ""
var _name := LineEdit.new()
var _server := LineEdit.new()
var _database := LineEdit.new()
var _main := Control.new()
var _advanced := Control.new()
var _join: Button
var _first: Button
var _thumb: Texture2D
var _host := ""
var _db := ""
var _code := ""
var _error := ""


static func valid_database(value: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^[a-z0-9]+(-[a-z0-9]+)*$")
	return value.length() <= 128 and pattern.search(value) != null


static func parse_invite(raw: String) -> Dictionary:
	var fields := raw.strip_edges().split("/")
	if fields.size() > 2:
		return {}
	var db := ""
	if fields.size() == 2:
		db = fields[0]
		if not valid_database(db):
			return {}
	var digits := fields[-1]
	if NetSession.parse_code(digits) == 0:
		return {}
	return {"database": db, "code": digits.strip_edges()}


static func valid_host(value: String) -> bool:
	var pattern := RegEx.new()
	pattern.compile("^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?$")
	if pattern.search(value) == null:
		return false
	var address := value.get_slice("://", 1)
	var port := address.get_slice(":", 1) if address.contains(":") else "443"
	return port.to_int() > 0 and port.to_int() <= 65535


func split_enabled() -> bool:
	return _seat_count == 2


func _ready() -> void:
	add_to_group("online_desk")
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_host = NetSession.saved_host()
	_db = NetSession.saved_database()
	var cfg := ConfigFile.new()
	cfg.load(NetSession.SETTINGS)
	for pane in [_main, _advanced]:
		pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pane)
		pane.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_advanced.hide()
	# Large buttons and a real ten-key pad keep the entire flow usable on the couch.
	_couch = _button(_main, "", Rect2(346, 18, 298, 46), _toggle_couch)
	Input.joy_connection_changed.connect(_update_devices)
	_update_devices()
	_field(_main, _name, Rect2(797, 24, 275, 49), 16)
	_name.text = str(cfg.get_value("online", "driver", ""))
	_name.placeholder_text = "Driver name"
	_name.accessibility_name = "Driver name"
	if _name.text.is_empty():
		_roll()
	_button(_main, "ROLL", Rect2(1082, 24, 146, 49), _roll)
	_name.text_submitted.connect(func(_s): _first.grab_focus())
	for label in LABELS:
		_rule.add_item(label)
	var last := RULES.find(str(cfg.get_value("online", "playlist", "royale")))
	if last == RULES.find("team_deathmatch") and cfg.get_value("online", "bot_coop", false):
		last = COOP
	_rule.select(last if last >= 0 else RULES.find("royale"))
	_rule.item_selected.connect(_show_arenas)
	_option(_rule, Rect2(76, 304, 317, 46))
	_option(arenas, Rect2(403, 304, 313, 46))
	arenas.item_selected.connect(_preview)
	_less = _button(_main, "-", Rect2(76, 387, 57, 46), _step.bind(-1))
	_fill = _button(_main, "", Rect2(139, 387, 191, 46), _toggle_fill)
	_more = _button(_main, "+", Rect2(336, 387, 57, 46), _step.bind(1))
	_less.tooltip_text = "Reduce total grid size"
	_more.tooltip_text = "Increase total grid size"
	_less.accessibility_name = _less.tooltip_text
	_more.accessibility_name = _more.tooltip_text
	_rule.accessibility_name = "Game mode"
	arenas.accessibility_name = "Arena"
	_skill.accessibility_name = "Adaptive AI skill"
	_fill.gui_input.connect(_scroll_grid)
	for label in OnlineLobby.SKILLS:
		_skill.add_item(label)
	_skill.select(1)
	_option(_skill, Rect2(403, 387, 313, 46))
	_skill.item_selected.connect(func(_index): queue_redraw())
	_first = _button(_main, "HOST ROOM", Rect2(76, 528, 317, 54), _go.bind(true))
	_join_open = _button(_main, "FIND OPEN GAME", Rect2(403, 528, 313, 54), _go.bind(false, true))
	_last_arena = MapRegistry.active().id
	_show_arenas(_rule.selected)
	for i in 12:
		var key: String = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "DEL", "0", "PASTE"][i]
		_button(_main, key, Rect2(790 + 139 * (i % 3), 255 + 51 * (i / 3), 132, 45), _press.bind(key))
	_join = _button(_main, "JOIN ROOM", Rect2(790, 528, 410, 54), _go.bind(false))
	_button(_main, "BACK", Rect2(50, 633, 162, 51), func(): cancelled.emit())
	var hub = get_node_or_null("/root/SteamHub")
	if hub and hub.connected:
		_button(_main, "STEAM FRIENDS", Rect2(782, 633, 248, 51), hub.open_friends).name = "SteamLink"
	_button(_main, "SERVER", Rect2(1048, 633, 180, 51), _edit_server)
	_first.focus_neighbor_top = _first.get_path_to(_fill)
	_fill.focus_neighbor_top = _fill.get_path_to(_rule)
	_fill.focus_neighbor_bottom = _fill.get_path_to(_first)
	_rule.focus_neighbor_bottom = _rule.get_path_to(_fill)
	_skill.focus_neighbor_bottom = _skill.get_path_to(_join_open)
	_rule.focus_neighbor_top = _rule.get_path_to(_couch)
	_couch.focus_neighbor_bottom = _couch.get_path_to(_rule)
	_join_open.focus_neighbor_right = _join_open.get_path_to(_join)
	_join.focus_neighbor_left = _join.get_path_to(_join_open)
	_field(_advanced, _server, Rect2(301, 238, 678, 50), 240)
	_field(_advanced, _database, Rect2(301, 343, 678, 50), 128)
	_button(_advanced, "BACK", Rect2(301, 448, 137, 56), go_back)
	_button(_advanced, "MAINCLOUD", Rect2(448, 448, 196, 56), _restore)
	_button(_advanced, "LOCAL", Rect2(654, 448, 137, 56), _local)
	_button(_advanced, "SAVE", Rect2(801, 448, 178, 56), _save)
	_first.grab_focus()


func _button(parent: Control, text: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	D.style_button(button)
	button.add_theme_font_size_override("font_size", 18)
	button.pressed.connect(action)
	parent.add_child(button)
	button.position = rect.position
	button.size = rect.size
	return button


func _field(parent: Control, field: LineEdit, rect: Rect2, limit: int) -> void:
	field.max_length = limit
	field.add_theme_font_override("font", ThemeDB.fallback_font)
	field.add_theme_font_size_override("font_size", 21)
	field.select_all_on_focus = true
	parent.add_child(field)
	field.position = rect.position
	field.size = rect.size


func _option(button: OptionButton, rect: Rect2) -> void:
	D.style_button(button)
	button.fit_to_longest_item = false
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 17)
	_main.add_child(button)
	button.position = rect.position
	button.size = rect.size


func _pad_count() -> int:
	return Input.get_connected_joypads().size()


func _toggle_couch() -> void:
	_seat_count = 2 if _seat_count == 1 else 1
	_update_devices()
	_sync_grid()


func _update_devices(_id := -1, _connected := false) -> void:
	_couch.text = "SPLIT SCREEN     /     " + ("ON" if _seat_count == 2 else "OFF")
	_error = ""
	queue_redraw()


func _capacity() -> int:
	return BRIEF.capacity(arenas.get_selected_metadata(), _listing_mode)


func _total() -> int:
	var cap := _capacity()
	if _target < 0:
		return cap
	if _coop:
		return clampi(_target - _target % 2, 4, cap)
	return 0 if not _target else clampi(_target, 2, cap)


func _scroll_grid(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_step(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			_fill.accept_event()


func _step(amount: int) -> void:
	# OFF is one step below a duel. Tapping the center also jumps to it.
	var n := _total()
	if n == 0:
		_target = 2 if amount > 0 else -1
	elif n == 2 and amount < 0:
		_target = 0
	elif n == _capacity() and amount > 0:
		_target = 4 if _coop else 0
	elif n == 4 and amount < 0 and _coop:
		_target = -1
	else:
		_target = n + amount * (2 if _coop else 1)
	_sync_grid()


func _toggle_fill() -> void:
	_target = -1 if _total() == 0 or (_coop and _total() < _capacity()) else (4 if _coop else 0)
	_sync_grid()


func _sync_grid() -> void:
	var count := _total()
	_fill.text = "AI FILL   %02d / %02d" % [count, _capacity()] if count else "AI OFF"
	_fill.tooltip_text = "Switch between four and eight cars" if _coop else "Toggle AI fill"
	_fill.accessibility_name = "Fill to %d cars including players" % count if count else "AI fill off"
	_fill.accessibility_description = _fill.tooltip_text
	_skill.disabled = count == 0
	_skill.focus_mode = FOCUS_NONE if _skill.disabled else FOCUS_ALL
	_join_open.focus_neighbor_top = _join_open.get_path_to(_fill if _skill.disabled else _skill)
	arenas.focus_neighbor_bottom = arenas.get_path_to(_join_open if _skill.disabled else _skill)
	queue_redraw()


func _mode(index: int) -> String:
	return "team_deathmatch" if index == COOP else RULES[index]


func _show_arenas(rule_index: int) -> void:
	_listing_mode = _mode(rule_index)
	_coop = rule_index == COOP
	if _coop or _target != 0:
		_target = -1
	var crown := _listing_mode == "royale"
	var target := BRIEF.crown_default() if crown else _last_arena
	arenas.clear()
	var maps := MapRegistry.maps_for_mode(_listing_mode)
	if crown:
		var first := MapRegistry.get_def(target)
		maps.erase(first)
		maps.push_front(first)
	for arena in maps:
		if not crown and arena.id == BRIEF.FRONTIER:
			continue
		var title: String = arena.display_name.to_upper()
		if crown and arena.id != BRIEF.FRONTIER:
			title += "   /   SPRINT"
		arenas.add_item(title + "     /     " + BRIEF.diameter(arena))
		var i := arenas.item_count - 1
		arenas.set_item_metadata(i, arena.id)
		if arena.id == target:
			arenas.select(i)
	_preview(arenas.selected)


func _preview(i: int) -> void:
	var id: String = arenas.get_item_metadata(i)
	if _listing_mode != "royale":
		_last_arena = id
	var path: String = MapRegistry.get_def(id).thumbnail
	_thumb = load(path) if ResourceLoader.exists(path) else null
	_sync_grid()


func _roll() -> void:
	var rng := RandomNumberGenerator.new()
	_name.text = NAMES[rng.randi_range(0, NAMES.size() - 1)] + " " + str(rng.randi_range(100, 999))


func _press(key: String) -> void:
	_error = ""
	match key:
		"DEL":
			_code = _code.left(maxi(0, _code.length() - 1))
		"PASTE":
			var invite := parse_invite(DisplayServer.clipboard_get())
			if invite.is_empty():
				_error = "Copy a room code from your friend first."
			else:
				_code = invite.code
				if invite.database != "":
					_host = RELEASE.HOST
					_db = invite.database
				_join.grab_focus()
		_:
			if _code.length() < 18:
				_code += key
			if _code.length() == 6:
				_join.grab_focus()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not _main.visible or not is_visible_in_tree() or _name.has_focus():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_BACKSPACE:
			_press("DEL")
		elif event.keycode == KEY_V and event.is_command_or_control_pressed():
			_press("PASTE")
		elif event.unicode >= 48 and event.unicode <= 57:
			_press(String.chr(event.unicode))
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not _code.is_empty() and _join.has_focus():
			_go(false)
		else:
			return
		get_viewport().set_input_as_handled()


func _go(create: bool, quick := false) -> void:
	if not create and not quick and NetSession.parse_code(_code) == 0:
		_error = "Enter the room code shown in the host's lobby."
		queue_redraw()
		return
	if _seat_count == 2 and _pad_count() == 0:
		_error = "Connect a controller for P2 or turn off split screen."
		_couch.grab_focus()
		queue_redraw()
		return
	if not valid_host(_host) or not valid_database(_db):
		_edit_server()
		return
	var driver := _name.text.strip_edges()
	if driver.is_empty():
		_roll()
		driver = _name.text
	var cfg := ConfigFile.new()
	cfg.load(NetSession.SETTINGS)
	cfg.set_value("online", "driver", driver)
	if create or quick:
		# OptionButton.select() doesn't emit item_selected on programmatic changes.
		if _listing_mode != _mode(_rule.selected) or _coop != (_rule.selected == COOP):
			_show_arenas(_rule.selected)
		cfg.set_value("online", "playlist", _listing_mode)
		cfg.set_value("online", "bot_coop", _coop)
	cfg.save(NetSession.SETTINGS)
	var opts: Dictionary = {
		"host": _host,
		"database": _db,
		"name": driver,
		"create": create,
		"mode": _listing_mode,
		"couch": _seat_count == 2,
		"one_time_token": false
	}
	if create:
		opts.bot_count = _total()
		opts.bot_skill = _skill.selected
		opts.bot_coop = _coop
	elif quick:
		opts.filter_mode = true
		if _listing_mode == "team_deathmatch":
			opts.bot_coop = _coop
	else:
		opts.code = _code
		opts.join_live = true
	get_viewport().set_input_as_handled()
	# For a code join this is just a hint. NetSession follows the host's map.
	launch.emit({"map": arenas.get_selected_metadata(), "online": opts})


func _edit_server() -> void:
	_main.hide()
	_advanced.show()
	_error = ""
	_server.text = _host
	_database.text = _db
	_server.grab_focus()
	queue_redraw()


func _restore() -> void:
	_server.text = RELEASE.HOST
	_database.text = RELEASE.DATABASE


func _local() -> void:
	_server.text = NetSession.DEFAULT_HOST
	_database.text = NetSession.DEFAULT_DB


func _save() -> void:
	var host := _server.text.strip_edges().trim_suffix("/")
	var db := _database.text.strip_edges().to_lower()
	if not valid_host(host) or not valid_database(db):
		_error = "Check the server URL and lowercase database name."
		queue_redraw()
		return
	_host = host
	_db = db
	NetSession.save_host(host)
	NetSession.save_database(db)
	go_back()


func go_back() -> void:
	if _advanced.visible:
		_advanced.hide()
		_main.show()
		_error = ""
		_first.grab_focus()
		queue_redraw()
	else:
		cancelled.emit()


func _note(at: Vector2, text: String, color: Color = D.SOFT, width := 930) -> void:
	draw_string(ThemeDB.fallback_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, width, 17, color)


func _draw() -> void:
	D.backdrop(self)
	if _advanced.visible:
		D.heading(self, "SERVER", "CONNECTION")
		D.plate(self, Rect2(263, 132, 754, 445), Color("112132"))
		_note(Vector2(301, 183), "Use the same service as the host. Only connect to a server you trust.")
		D.type(self, Vector2(302, 225), "SERVER URL", 16, D.ICE)
		D.type(self, Vector2(302, 330), "DATABASE", 16, D.ICE)
		_note(Vector2(301, 546), _error if _error else "Local is for a server running on this computer.", D.GOLD)
		return
	D.heading(self, "ONLINE", "")
	D.type(self, Vector2(705, 56), "DRIVER", 17, D.ICE)
	var pads := _pad_count()
	var seats := "ADD A SECOND DRIVER HERE"
	if _seat_count == 2:
		seats = "CONNECT A CONTROLLER FOR P2" if not pads else ("KEYBOARD + PAD" if pads == 1 else "TWO CONTROLLERS")
	D.type(self, Vector2(348, 81), seats, 13, D.GOLD if _seat_count == 2 else D.SOFT)
	D.plate(self, Rect2(50, 108, 692, 499), Color("132334"), 19)
	D.plate(self, Rect2(764, 108, 464, 499), Color("132334"), 19)
	for x in [50, 764]:
		draw_rect(Rect2(x, 129, 5, 456), D.GOLD if x == 50 else D.ICE)
	D.type(self, Vector2(76, 151), "CREATE", 35, D.GOLD, true)
	D.type(self, Vector2(790, 151), "JOIN A FRIEND", 35, D.ICE, true)
	if _thumb:
		draw_texture_rect_region(_thumb, Rect2(76, 164, 640, 105),
			Rect2(0, _thumb.get_height() * 0.31, _thumb.get_width(), _thumb.get_width() * 105.0 / 640))
	var arena := MapRegistry.get_def(arenas.get_selected_metadata())
	var crown := _listing_mode == "royale"
	D.fade(self, Rect2(76, 164, 640, 105), Color(D.INK, 0.02), Color(D.INK, 0.99), false)
	var detail := BRIEF.best(arena, true)
	if _coop:
		detail = "%d V %d   /   SHARED SCORE" % [_total() / 2, _total() / 2]
	if crown:
		detail = "%s   /   %d S TO SCOUT" % [BRIEF.format_storm(arena.id), 20 if arena.id == BRIEF.FRONTIER else 12]
	D.type(self, Vector2(90, 235), detail, 20, D.ICE, true)
	D.type(self, Vector2(90, 258), BRIEFS[_rule.selected], 16, D.IVORY)
	D.type(self, Vector2(76, 297), "MODE", 15, D.SOFT)
	D.type(self, Vector2(403, 297), "ARENA", 15, D.SOFT)
	D.type(self, Vector2(76, 379), "GRID SIZE    /    INCLUDING YOU", 15, D.SOFT)
	D.type(self, Vector2(403, 379), "AI SKILL    /    ADAPTIVE", 15, D.SOFT if _total() else Color(D.SOFT, 0.45))
	var n := _total()
	var roster := "%d LOCAL    +    %d AI" % [_seat_count, n - _seat_count] if n else "HUMANS ONLY"
	draw_string(HudIcons.display_font(), Vector2(416, 148), roster, HORIZONTAL_ALIGNMENT_RIGHT, 299, 23, D.IVORY)
	var count := _capacity()
	var pitch := 640.0 / count
	for i in count:
		var color := D.GOLD if i < _seat_count else D.ICE if i < n else Color(D.SOFT, 0.23)
		draw_rect(Rect2(76 + i * pitch, 450, pitch - 3, 5), color)
	var note := "AI drivers fill empty seats. Friends can take their place."
	if _coop:
		note = "Bring up to %d human drivers. AI fills both teams." % (n / 2)
	elif not n:
		note = "Bring a friend. You need at least two drivers to start."
		if _seat_count == 2:
			note = "Both local drivers can ready up. No AI will join."
	_note(Vector2(76, 482), note, D.IVORY, 640)
	var tip := "Select AI Fill to switch it off. Rivals adapt as you play."
	if _coop:
		tip = "Choose AI skill to set the pace. Rivals adjust as you play."
	if crown:
		tip = "The roster locks when the countdown starts."
	elif not n:
		tip = "Turn on AI fill to start a room alone."
	_note(Vector2(76, 506), tip, D.SOFT, 640)
	draw_rect(Rect2(790, 164, 410, 75), Color("08121e"))
	draw_string(HudIcons.display_font(), Vector2(792, 215), _code if _code else "ROOM CODE",
		HORIZONTAL_ALIGNMENT_CENTER, 406, 26 if _code.length() > 14 else 34, D.IVORY if _code else D.SOFT)
	_note(Vector2(790, 482), "Type or paste the host's room code.", D.IVORY, 410)
	_note(Vector2(790, 506), "Rooms are public. The host picks the rules.", D.SOFT, 410)
	var server := "MAINCLOUD" if _host == RELEASE.HOST else "CUSTOM SERVER"
	_note(Vector2(242, 666), _error if _error else server + "   /   " + _db, D.GOLD if _error else D.IVORY, 520 if _main.has_node("SteamLink") else 766)

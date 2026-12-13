extends Control

## An invite addresses a public match, never an arbitrary network endpoint.
## Hostnames only come from the shipped build or the local Server panel.
signal cancelled
signal launch(options: Dictionary)

const D := preload("res://scripts/ui/ui_theme.gd")
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
const RELEASE := preload("res://scripts/release_info.gd")
# UI order includes the two co-op presets. Mode IDs are the wire values.
const RULES := ["deathmatch", "team_deathmatch", "bounty", "royale", "team_deathmatch", "duos", "heatball", "heatball"]
const BALL_COOP := 7
# Co-op uses the existing team rules and a different seat policy.
const COOP := 4
const LABELS := ["FREE FOR ALL", "TEAM BATTLE", "BOUNTY", "DUST CROWN", "CO-OP VS BOTS",
	"DUST DUOS", "HEATBALL", "HEATBALL CO-OP"]
const BRIEFS := [
	"EVERY DRIVER FOR THEMSELVES", "TWO TEAMS   /   ONE SCORE",
	"HUNT THE LEADER   /   TRIPLE POINTS", "ONE LIFE   /   OUTRUN THE STORM",
	"ALL HUMAN DRIVERS ON ONE TEAM", "REVIVE YOUR PARTNER   /   LAST PAIR WINS",
	"FIRST TO FIVE   /   MIXED TEAMS", "TEAM UP   /   SCORE FIVE AGAINST BOTS"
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
var _host_page := Control.new()
var _code_page := Control.new()
var _keys: Array[Button] = []
const FACES := preload("res://scripts/ui/driver_faces.gd")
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
	for pane in [_host_page, _code_page]:
		_main.add_child(pane)
		pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pane.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_code_page.hide()
	_couch = _button(_main, "", Rect2(526, 22, 258, 49), _toggle_couch)
	Input.joy_connection_changed.connect(_update_devices)
	_update_devices()
	_field(_main, _name, Rect2(878, 22, 223, 49), 16)
	_name.text = str(cfg.get_value("online", "driver", ""))
	_name.placeholder_text = "Driver name"
	_name.accessibility_name = "Driver name"
	if _name.text.is_empty():
		_roll()
	_button(_main, "RANDOM", Rect2(1109, 22, 119, 49), _roll)
	_name.text_submitted.connect(func(_s): _focus_action())
	_setup_host(cfg)
	_setup_code()
	_button(_main, "BACK", Rect2(50, 641, 142, 48), go_back)
	var hub = get_node_or_null("/root/SteamHub")
	if hub and hub.connected:
		_button(_main, "STEAM FRIENDS", Rect2(804, 641, 230, 48), hub.open_friends)
	_button(_main, "SERVER", Rect2(1052, 641, 176, 48), _edit_server)
	_field(_advanced, _server, Rect2(301, 238, 678, 50), 240)
	_field(_advanced, _database, Rect2(301, 343, 678, 50), 128)
	_button(_advanced, "BACK", Rect2(301, 448, 137, 56), go_back)
	_button(_advanced, "MAINCLOUD", Rect2(448, 448, 196, 56), _restore)
	_button(_advanced, "LOCAL", Rect2(654, 448, 137, 56), _local)
	_button(_advanced, "SAVE", Rect2(801, 448, 178, 56), _save)
	_first.grab_focus()


func _setup_host(cfg: ConfigFile) -> void:
	for label in LABELS:
		_rule.add_item(label)
	var last := RULES.find(str(cfg.get_value("online", "playlist", "royale")))
	if last == RULES.find("team_deathmatch") and cfg.get_value("online", "bot_coop", false):
		last = COOP
	if last == RULES.find("heatball") and cfg.get_value("online", "bot_coop", false):
		last = BALL_COOP
	_rule.select(last if last >= 0 else RULES.find("royale"))
	_rule.item_selected.connect(_show_arenas)
	_option(_rule, Rect2(50, 159, 250, 54))
	_option(arenas, Rect2(313, 159, 298, 54))
	arenas.item_selected.connect(_preview)
	_less = _button(_host_page, "-", Rect2(50, 275, 52, 54), _step.bind(-1))
	_fill = _button(_host_page, "", Rect2(108, 275, 198, 54), _toggle_fill)
	_more = _button(_host_page, "+", Rect2(312, 275, 52, 54), _step.bind(1))
	_less.tooltip_text = "Fewer drivers"
	_more.tooltip_text = "More drivers"
	_less.accessibility_name = _less.tooltip_text
	_more.accessibility_name = _more.tooltip_text
	_rule.accessibility_name = "Game mode"
	arenas.accessibility_name = "Arena"
	_skill.accessibility_name = "Adaptive bot difficulty"
	_fill.gui_input.connect(_scroll_grid)
	for label in OnlineLobby.SKILLS:
		_skill.add_item(label)
	_skill.select(1)
	_option(_skill, Rect2(377, 275, 234, 54))
	_first = _button(_host_page, "HOST ROOM", Rect2(50, 535, 561, 65), _go.bind(true))
	_last_arena = MapRegistry.active().id
	_show_arenas(_rule.selected)
	for b in [_less, _fill, _more]:
		b.focus_neighbor_top = b.get_path_to(_rule)
		b.focus_neighbor_bottom = b.get_path_to(_first)
	_rule.focus_neighbor_top = _rule.get_path_to(_couch)
	_skill.focus_neighbor_top = _skill.get_path_to(arenas)
	_skill.focus_neighbor_bottom = _skill.get_path_to(_first)
	_couch.focus_neighbor_bottom = _couch.get_path_to(_rule)


func _setup_code() -> void:
	for i in 12:
		var key: String = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "DEL", "0", "PASTE"][i]
		var btn := _button(_code_page, key, Rect2(50 + 189 * (i % 3), 239 + 69 * (i / 3), 181, 61), _press.bind(key))
		_keys.append(btn)
		if i < 3:
			btn.focus_neighbor_top = btn.get_path_to(_couch)
	_join = _button(_code_page, "JOIN ROOM", Rect2(50, 535, 559, 65), _go.bind(false))
	_join.focus_neighbor_top = _join.get_path_to(_keys[10])


## The hub passes the chosen mode, local seats and optional explicit arena.
## A fresh Dust Crown selection with no arena always defaults to Wafra.
func configure(rule_index: int, arena: String, split: bool, join_page: bool) -> void:
	_seat_count = 2 if split else 1
	_update_devices()
	_host_page.visible = not join_page
	_code_page.visible = join_page
	_couch.focus_neighbor_bottom = _couch.get_path_to(_keys[2] if join_page else _rule)
	if not join_page:
		_rule.select(clampi(rule_index, 0, LABELS.size() - 1))
		_show_arenas(_rule.selected)
		for i in arenas.item_count:
			if arenas.get_item_metadata(i) == arena:
				arenas.select(i)
				_preview(i)
				break
	_focus_action()
	queue_redraw()


func _focus_action() -> void:
	if _code_page.visible:
		(_join if NetSession.parse_code(_code) else _keys[0]).grab_focus()
	else:
		_first.grab_focus()


func quick_launch(find: bool) -> void:
	_go(not find, find)


func _button(parent: Control, text: String, rect: Rect2, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	D.style_button(button)
	var primary := text in ["JOIN ROOM", "HOST ROOM"]
	if primary or parent == _code_page:
		button.add_theme_font_override("font", HudIcons.display_font())
		button.add_theme_font_size_override("font_size", 31 if primary else 26)
	else:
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
	_host_page.add_child(button)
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
	if _coop or (_listing_mode in ["duos", "heatball"] and _target > 0):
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
	var minimum := 4 if _listing_mode in ["duos", "heatball"] else 2
	if n == 0:
		_target = minimum if amount > 0 else -1
	elif n == minimum and amount < 0 and not _coop:
		_target = 0
	elif n == _capacity() and amount > 0:
		_target = 4 if _coop else 0
	elif n == 4 and amount < 0 and _coop:
		_target = -1
	else:
		_target = n + amount * (2 if _coop or _listing_mode == "duos" else 1)
	_sync_grid()


func _toggle_fill() -> void:
	_target = -1 if _total() == 0 or (_coop and _total() < _capacity()) else (4 if _coop else 0)
	_sync_grid()


func _sync_grid() -> void:
	var count := _total()
	_fill.text = "%d V %d" % [count / 2, count / 2] if _coop else ("%d DRIVERS" % count if count else "PLAYERS ONLY")
	_fill.tooltip_text = "Change team size" if _coop else "Turn bots on or off"
	var fixed := _coop and _listing_mode == "heatball"
	for button in [_less, _more, _fill]:
		button.disabled = fixed
	if fixed:
		_fill.tooltip_text = "Two players or one player and a bot against two bots"
	_rule.focus_neighbor_bottom = _rule.get_path_to(_skill if fixed else _fill)
	_first.focus_neighbor_top = _first.get_path_to(_skill if fixed else _fill)
	_fill.accessibility_name = "Fill to %d cars including players" % count if count else "Players only"
	_fill.accessibility_description = _fill.tooltip_text
	_skill.disabled = count == 0
	_skill.focus_mode = FOCUS_NONE if _skill.disabled else FOCUS_ALL
	arenas.focus_neighbor_bottom = arenas.get_path_to(_first if _skill.disabled else _skill)
	queue_redraw()


func _mode(index: int) -> String:
	return RULES[index]


func _show_arenas(rule_index: int) -> void:
	_listing_mode = _mode(rule_index)
	_coop = rule_index in [COOP, BALL_COOP]
	if _coop or _target != 0:
		_target = -1
	var crown := _listing_mode in ["royale", "duos"]
	var target := BRIEF.crown_default() if crown else _last_arena
	if _listing_mode == "duos":
		target = "jal"
	arenas.clear()
	var maps := MapRegistry.maps_for_mode(_listing_mode)
	if crown:
		var first := MapRegistry.get_def(target)
		maps.erase(first)
		maps.push_front(first)
	for arena in maps:
		if not crown and BRIEF.RULES.is_frontier(arena.id):
			continue
		var title: String = arena.display_name.to_upper()
		if crown and not BRIEF.RULES.is_frontier(arena.id):
			title += "   /   SPRINT"
		arenas.add_item(title)
		var i := arenas.item_count - 1
		arenas.set_item_metadata(i, arena.id)
		if arena.id == target:
			arenas.select(i)
	_preview(arenas.selected)


func _preview(i: int) -> void:
	var id: String = arenas.get_item_metadata(i)
	if _listing_mode not in ["royale", "duos", "heatball"]:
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
			if _code_page.visible and _join.has_focus():
				_keys[9].grab_focus()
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
	if not _main.visible or not is_visible_in_tree():
		return
	if (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START) \
			or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P and not _name.has_focus()):
		_toggle_couch()
		get_viewport().set_input_as_handled()
		return
	if not _code_page.visible or _name.has_focus():
		return
	if event is InputEventJoypadButton and event.pressed:
		queue_redraw()
		if event.button_index in [JOY_BUTTON_X, JOY_BUTTON_Y]:
			_press("DEL" if event.button_index == JOY_BUTTON_X else "PASTE")
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		queue_redraw()
	if event is InputEventKey and event.pressed and not event.echo:
		queue_redraw()
		if event.keycode == KEY_BACKSPACE:
			_press("DEL")
		elif event.keycode == KEY_V and event.is_command_or_control_pressed():
			_press("PASTE")
		elif event.unicode >= 48 and event.unicode <= 57:
			_press(String.chr(event.unicode))
		else:
			# Enter activates the focused button through ui_accept. Launching
			# replaces the scene, so never touch the old viewport afterwards.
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
		if _listing_mode != _mode(_rule.selected) or _coop != (_rule.selected in [COOP, BALL_COOP]):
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
		if _listing_mode in ["team_deathmatch", "heatball"]:
			opts.bot_coop = _coop
	else:
		opts.code = _code
		opts.join_live = true
	get_viewport().set_input_as_handled()
	# Code guests have no selected venue. Reuse the title venue while the
	# host's map resolves, avoiding a trip through the last host preset.
	var venue: String = MapRegistry.active().id if opts.has("code") else arenas.get_selected_metadata()
	launch.emit({"map": venue, "online": opts})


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
		_focus_action()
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
	D.heading(self, "JOIN BY CODE" if _code_page.visible else "MATCH SETTINGS", "")
	D.type(self, Vector2(808, 54), "DRIVER", 16, D.SOFT)
	if _code_page.visible:
		_draw_join()
	else:
		_draw_host()
	draw_rect(Rect2(50, 622, 1178, 1), Color(D.IVORY, 0.2))
	var server := "MAINCLOUD" if _host == RELEASE.HOST else "CUSTOM SERVER"
	var message := server + "    /    " + _db
	if split_enabled():
		message = ["Connect a controller for Player 2.", "P1 keyboard + mouse     /     P2 controller", "Two controllers"][mini(2, _pad_count())]
	_note(Vector2(215, 671), _error if _error else message, D.GOLD if _error else D.SOFT, 578)


func _draw_join() -> void:
	var code_box := Rect2(50, 124, 559, 90)
	draw_rect(code_box, Color("070c14"))
	var font := HudIcons.display_font()
	if _code.length() <= 6:
		for i in 6:
			var p := code_box.position + Vector2(i * 94, 0)
			var active := i == _code.length()
			var ink := D.GOLD if active else (D.IVORY if i < _code.length() else Color("516881"))
			draw_string(font, p + Vector2(0, 67), _code[i] if i < _code.length() else "-", HORIZONTAL_ALIGNMENT_CENTER, 89, 62, ink)
			draw_rect(Rect2(p + Vector2(0, 87), Vector2(89, 3)), ink)
	else:
		draw_string(font, code_box.position + Vector2(0, 64), _code, HORIZONTAL_ALIGNMENT_CENTER, 559, 47, D.IVORY)
	var box := Rect2(649, 124, 579, 476)
	draw_rect(box, Color("132235"))
	var art := Rect2(649, 124, 579, 306)
	D.fade(self, art, Color("284761"), Color("9d412c"))
	for i in 14:
		var x := 810 + i * 31
		draw_line(Vector2(x, 124), Vector2(x - 124, 430), Color(D.IVORY, 0.065), 9)
	FACES.figure(self, "raider", Rect2(861, 142, 356, 356), 1)
	FACES.figure(self, "hero", Rect2(656, 129, 410, 410), 1)
	D.fade(self, Rect2(649, 300, 579, 128), Color(D.INK, 0), Color("101c2b"), false)
	draw_rect(Rect2(649, 428, 579, 172), Color("101c2b"))
	D.type(self, Vector2(677, 430), "JOIN A FRIEND", 51, D.IVORY, true)
	D.type(self, Vector2(679, 471), "Ask for the code from your friend's lobby.", 20, D.IVORY)
	D.type(self, Vector2(679, 500), "Include the zeros at the start.", 20, D.IVORY)
	var pad := D.using_pad()
	D.prompt(self, Vector2(679, 555), "Y" if pad else "CTRL + V", "PASTE INVITE", D.GOLD)
	if pad:
		D.prompt(self, Vector2(865, 555), "X", "DELETE")
	D.type(self, Vector2(1030, 561), "Rooms are public.", 17, D.SOFT)


func _draw_host() -> void:
	D.type(self, Vector2(50, 144), "MODE", 18, D.SOFT)
	D.type(self, Vector2(313, 144), "ARENA", 18, D.SOFT)
	D.type(self, Vector2(50, 261), "TEAM SIZE" if _coop else "FILL WITH BOTS", 18, D.SOFT)
	D.type(self, Vector2(377, 261), "BOT DIFFICULTY", 18, D.SOFT if _total() else Color(D.SOFT, 0.55))
	var arena := MapRegistry.get_def(arenas.get_selected_metadata())
	var scene := Rect2(649, 124, 579, 323)
	if _thumb:
		draw_texture_rect(_thumb, scene, false)
	D.fade(self, scene, Color(D.INK, 0), D.INK, false)
	var crown := _listing_mode in ["royale", "duos"]
	var detail := BRIEF.format_storm(arena.id) if crown else BRIEF.best(arena, true)
	if _listing_mode == "heatball":
		detail = "CAR SOCCER    /    UP TO 4 DRIVERS"
	D.type(self, Vector2(672, 350), arena.display_name.to_upper(), 51, D.IVORY, true)
	D.type(self, Vector2(674, 386), BRIEF.diameter(arena) + "    /    " + detail, 18, D.ICE)
	draw_rect(Rect2(649, 418, 579, 182), Color("101c2b"))
	D.type(self, Vector2(673, 464), BRIEFS[_rule.selected], 24, D.IVORY, true)
	var n := _total()
	var tip := "Select the driver count to turn bots off."
	var hint := "Friends replace bots when they join."
	if _coop:
		tip = "Up to %d players can fight on your team." % (n / 2)
		hint = "Bots fill every remaining spot."
	elif not n:
		tip = "Select Players Only to bring bots back."
		hint = "Both players can start together." if split_enabled() else "Invite another player before starting."
	if crown:
		hint = "Join before countdown. One life per driver."
	if _listing_mode == "duos":
		hint = "Stop within 10 m for 3 s to revive your partner."
		if not n:
			tip = "Invite an even number of drivers, at least four."
	elif _listing_mode == "heatball" and _coop:
		tip = "Two seats per team. Boost only, no weapons."
	D.type(self, Vector2(50, 386), "PUBLIC ROOM", 25, D.GOLD, true)
	_note(Vector2(50, 420), "Share the room code from the lobby.", D.IVORY)
	_note(Vector2(50, 451), hint, D.IVORY)
	_note(Vector2(50, 500), tip)
	var total := maxi(_seat_count, n)
	var roster := "%d LOCAL" % _seat_count
	var allies := (n / 2 if _coop else n) - _seat_count
	if allies > 0:
		roster += "   +   %d " % allies + ("ALLIED " if _coop else "") + ("BOT" if allies == 1 else "BOTS")
	if _coop:
		roster += "     VS     %d BOTS" % (n / 2)
	elif not n:
		roster = "PLAYERS ONLY"
	D.type(self, Vector2(674, 508), roster, 23, D.GOLD, true)
	var gap := 29 if _coop else 0
	var pitch := minf(62.0, (528.0 - gap) / total)
	for i in total:
		var rival := _coop and i >= n / 2
		var color := D.GOLD if i < _seat_count else D.HOT if rival else D.ICE
		var p := Vector2(674 + i * pitch + (gap if rival else 0), 557)
		if _coop and i == n / 2:
			D.type(self, p - Vector2(28, -6), "VS", 17, D.IVORY, true)
		if total <= 12:
			HudIcons.draw(self, "car", p + Vector2(pitch / 2, 0), minf(18, pitch * 0.35), color)
		draw_rect(Rect2(p + Vector2(0, 22 if total <= 12 else -14), Vector2(pitch - 4, 3 if total <= 12 else 27)), color)

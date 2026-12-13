extends Control

## An invite addresses a public match, never an arbitrary network endpoint.
## Hostnames only come from the shipped build or the local Advanced panel.
signal cancelled
signal launch(options: Dictionary)

const D := preload("res://scripts/ui/ui_theme.gd")
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
const RELEASE := preload("res://scripts/release_info.gd")
const RULES := NetSession.ONLINE_MODES
const LABELS := ["FREE FOR ALL", "TEAMS", "BOUNTY", "DUST CROWN    /    BATTLE ROYALE"]
const BRIEFS := [
	"EVERY DRIVER FOR THEMSELVES", "TWO TEAMS   /   ONE SCORE",
	"HUNT THE LEADER   /   TRIPLE POINTS", "ONE LIFE   /   OUTRUN THE STORM"
]
const NAMES := ["VIPER", "RACER", "COMET", "ROVER", "STORM", "FALCON"]
var arenas := OptionButton.new()
var _rule := OptionButton.new()
var _listing_mode := ""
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


func _ready() -> void:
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
	_field(_main, _name, Rect2(807, 38, 250, 49), 16)
	_name.text = str(cfg.get_value("online", "driver", ""))
	_name.placeholder_text = "Driver name"
	if _name.text.is_empty():
		_roll()
	_button(_main, "ROLL", Rect2(1068, 38, 132, 49), _roll)
	_name.text_submitted.connect(func(_s): _first.grab_focus())
	for label in LABELS:
		_rule.add_item(label)
	var last := RULES.find(str(cfg.get_value("online", "playlist", "royale")))
	_rule.select(last if last >= 0 else RULES.find("royale"))
	_rule.item_selected.connect(_show_arenas)
	_option(_rule, Rect2(106, 316, 464, 49))
	_option(arenas, Rect2(106, 375, 464, 49))
	arenas.item_selected.connect(_preview)
	_last_arena = MapRegistry.active().id
	_show_arenas(_rule.selected)
	_first = _button(_main, "HOST ROOM", Rect2(106, 448, 464, 61), _go.bind(true))
	_button(_main, "FIND OPEN GAME", Rect2(106, 521, 464, 46), _go.bind(false, true))
	for i in 12:
		var key: String = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "DEL", "0", "PASTE"][i]
		_button(_main, key, Rect2(714 + 153 * (i % 3), 269 + 49 * (i / 3), 144, 43), _press.bind(key))
	_join = _button(_main, "JOIN ROOM", Rect2(714, 482, 450, 61), _go.bind(false))
	_button(_main, "BACK", Rect2(79, 621, 162, 51), func(): cancelled.emit())
	var hub = get_node_or_null("/root/SteamHub")
	if hub and hub.connected:
		_button(_main, "STEAM FRIENDS", Rect2(754, 621, 248, 51), hub.open_friends).name = "SteamLink"
	_button(_main, "SERVER", Rect2(1020, 621, 180, 51), _edit_server)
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
	button.add_theme_font_size_override("font_size", 17)
	_main.add_child(button)
	button.position = rect.position
	button.size = rect.size


func _show_arenas(rule_index: int) -> void:
	_listing_mode = RULES[rule_index]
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
	queue_redraw()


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
		elif event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not _code.is_empty():
			_go(false)
		else:
			return
		get_viewport().set_input_as_handled()


func _go(create: bool, quick := false) -> void:
	if not create and not quick and NetSession.parse_code(_code) == 0:
		_error = "Enter the room code shown in the host's lobby."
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
		if _listing_mode != RULES[_rule.selected]:
			_show_arenas(_rule.selected)
		cfg.set_value("online", "playlist", RULES[_rule.selected])
	cfg.save(NetSession.SETTINGS)
	var opts: Dictionary = {
		"host": _host,
		"database": _db,
		"name": driver,
		"create": create,
		"mode": RULES[_rule.selected],
		"one_time_token": false
	}
	if quick:
		opts.filter_mode = true
	elif not create:
		opts.code = _code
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
	D.type(self, Vector2(702, 69), "DRIVER", 17, D.ICE)
	for side in 2:
		var x := 77 + 606 * side
		D.plate(self, Rect2(x, 122, 520, 470), Color("132334"), 19)
		draw_rect(Rect2(x, 133, 5, 445), D.GOLD if side == 0 else D.ICE)
	D.type(self, Vector2(106, 174), "CREATE", 39, D.GOLD, true)
	D.type(self, Vector2(714, 174), "JOIN A FRIEND", 39, D.ICE, true)
	if _thumb:
		draw_texture_rect_region(
			_thumb,
			Rect2(106, 191, 464, 116),
			Rect2(0.0, _thumb.get_height() * 0.28, _thumb.get_width(), _thumb.get_height() * 0.44)
		)
	var arena := MapRegistry.get_def(arenas.get_selected_metadata())
	var crown := _listing_mode == "royale"
	var capacity := BRIEF.capacity(arena.id, _listing_mode)
	D.fade(self, Rect2(106, 191, 464, 116), Color(D.INK, 0.02), Color(D.INK, 0.99), false)
	var detail := BRIEF.best(arena, true)
	if crown:
		var opening := 20 if arena.id == BRIEF.FRONTIER else 12
		detail = "%s   /   %d S TO SCOUT" % [BRIEF.format_storm(arena.id), opening]
	D.type(self, Vector2(119, 269), detail, 20, D.ICE, true)
	D.type(self, Vector2(119, 294), BRIEFS[_rule.selected], 16, D.IVORY)
	D.plate(self, Rect2(385, 137, 185, 38), D.GOLD if crown else D.SOFT, 7)
	HudIcons.draw(self, "crown" if crown else "car", Vector2(409, 155), 11, D.INK)
	D.type(self, Vector2(430, 162), "2 - %d DRIVERS" % capacity, 16, D.INK)
	draw_rect(Rect2(714, 190, 450, 64), Color("08121e"))
	var code_text := _code if _code else "ROOM CODE"
	draw_string(
		HudIcons.display_font(),
		Vector2(716, 234),
		code_text,
		HORIZONTAL_ALIGNMENT_CENTER,
		446,
		28 if _code.length() > 14 else 36,
		D.IVORY if _code else D.SOFT
	)
	_note(Vector2(714, 571), "The host picks the arena and mode.")
	var server := "MAINCLOUD" if _host == RELEASE.HOST else "CUSTOM SERVER"
	_note(Vector2(270, 653), _error if _error else server + "   /   " + _db, D.GOLD if _error else D.IVORY, 470 if _main.has_node("SteamLink") else 730)

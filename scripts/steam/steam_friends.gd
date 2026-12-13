extends CanvasLayer

## One controller-friendly social panel for the title, garage, lobby and pause.
## Use native buttons, but consume navigation here so a Ready, code digit,
## controller bumper or Enter cannot pass through to the underlying screen.
const D := preload("res://scripts/ui/ui_theme.gd")
const PAGE := 5
const TABS := ["FRIENDS", "PARTY", "RECENT"]
var hub
var social
var tab := 0
var page := 0
var _view := Control.new()
var _entries := []
var _last_focus: Control
var _status := ""
var _switch := ""
var _message_left := 0.0
var _refresh := 0.0
var _stick := Vector2.ZERO
var _party_state := ""
var _title: Node
var _avatars := {}
var _room_invites := false


func _init(owner_hub) -> void:
	hub = owner_hub
	social = hub.social
	layer = 75
	name = "SteamFriends"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_last_focus = get_viewport().gui_get_focus_owner()
	_title = get_parent().get_node_or_null("TitleScreen")
	var game = get_parent().get_node_or_null("Game")
	if game is OnlineMode and game.state == MatchState.LOBBY:
		game.flow.changed.connect(_grid_locked)
	if social.api.has_signal("avatar_loaded"):
		social.api.avatar_loaded.connect(_avatar)
	add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.draw.connect(_paint)
	_rebuild()


func _grid_locked(_from: int, to: int) -> void:
	if to != MatchState.LOBBY:
		# A previously Ready player must see the grid when the countdown starts.
		hide()
		queue_free()


func close() -> void:
	if _switch:
		_switch = ""
		_rebuild()
		return
	if is_instance_valid(_last_focus) and _last_focus.is_visible_in_tree():
		_last_focus.grab_focus()
	hide()
	queue_free()


func message(text: String) -> void:
	_status = text
	_message_left = 4.0
	_refresh = 1.8
	_view.queue_redraw()


func _process(delta: float) -> void:
	if _message_left > 0:
		_message_left -= delta
		if _message_left <= 0:
			_status = ""
			_view.queue_redraw()
	_refresh += delta
	if _refresh >= 2.0 and not _switch:
		_refresh = 0.0
		_rebuild(true)


func confirm_switch(code: String) -> void:
	_switch = code
	_rebuild()


func _choose(index: int) -> void:
	tab = index
	page = 0
	_rebuild()


func _flip(amount: int) -> void:
	page += amount
	_rebuild()


func _leave() -> void:
	social.leave_party()
	message("Party left. Your current match is unchanged.")
	_choose(0)


func _play() -> void:
	close()
	if _title and not _title._panel:
		_title._on_online()


func _avatar(id: int, width: int, data: PackedByteArray) -> void:
	if not _avatars.has(id) or width != 64 or data.size() != 64 * 64 * 4:
		return
	var img := Image.create_from_data(64, 64, false, Image.FORMAT_RGBA8, data)
	_avatars[id] = ImageTexture.create_from_image(img)
	_view.queue_redraw()


func _toggle_invites() -> void:
	_room_invites = not _room_invites
	_rebuild()


func _button(key: String, text: String, x: int, y: int, w: int, cb: Callable) -> Button:
	var b := Button.new()
	b.name = key
	b.text = text
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 18)
	D.style_button(b)
	b.position = Vector2(x, y)
	b.size = Vector2(w, 48)
	b.pressed.connect(cb)
	_view.add_child(b)
	return b


func _list() -> Array:
	if tab == 0:
		return social.friends()
	if tab == 2:
		return social.recent.duplicate(true)
	var out := []
	for id in social.members():
		var note := "Party leader" if id == social.leader else "Following the leader"
		if social.api.getLobbyMemberData(social.lobby, id, "jh_here"):
			note += "    /    In a room"
		out.append({"name": social.api.getFriendPersonaName(id), "id": id, "status": note})
	return out


func _rebuild(poll := false) -> void:
	var now := _list() if not _switch else []
	var state := str([social.lobby, social.leader, social.following, social.room, social.playing, social.api.loggedOn()])
	if poll and _entries == now and state == _party_state:
		return
	_entries = now
	_party_state = state
	var focus := get_viewport().gui_get_focus_owner()
	var keep := focus.name if poll and focus and focus.get_parent() == _view else &""
	for c in _view.get_children():
		_view.remove_child(c)
		c.queue_free()
	_view.queue_redraw()
	if _switch:
		_button("Stay", "STAY HERE", 370, 399, 254, close).grab_focus()
		_button("Switch", "LEAVE AND JOIN", 649, 399, 259, hub.enter.bind(_switch))
		return
	page = clampi(page, 0, maxi(0, _entries.size() - 1) / PAGE)
	var first: Button
	for i in TABS.size():
		var b := _button("Tab%d" % i, TABS[i], 58 + i * 177, 107, 166, _choose.bind(i))
		if i == tab:
			first = b
	if not social.lobby:
		_button("Create", "START PARTY", 740, 107, 236, social.create_party)
	elif social.following and social.following != social.playing:
		_button("Follow", "FOLLOW LEADER", 740, 107, 236, hub._request.bind(social.following, false))
	elif _title and social.leader == social.user:
		_button("Queue", "CHOOSE MATCH", 740, 107, 236, _play)
	if social.lobby:
		_button("Leave", "LEAVE PARTY", 991, 107, 231, _leave)
	else:
		_button("Overlay", "STEAM OVERLAY", 991, 107, 231, social.overlay)
	var members: Array = social.members()
	if not social.room or not social.lobby:
		_room_invites = false
	elif tab != 1:
		_button("InviteType", "INVITING TO ROOM" if _room_invites else "INVITING TO PARTY", 575, 564, 253, _toggle_invites)
	var visible_ids := {}
	for i in mini(PAGE, _entries.size() - page * PAGE):
		var avatar_id: int = _entries[page * PAGE + i].id
		if avatar_id and social.api.has_method("getPlayerAvatar"):
			visible_ids[avatar_id] = true
			if not _avatars.has(avatar_id):
				_avatars[avatar_id] = null
				social.api.getPlayerAvatar(2, avatar_id)
	for id in _avatars.keys():
		if not visible_ids.has(id):
			_avatars.erase(id)
	for i in mini(PAGE, _entries.size() - page * PAGE):
		var row: Dictionary = _entries[page * PAGE + i]
		var id: int = row.id
		if not id or id == social.user:
			continue
		var y := 189 + i * 76
		_button("Profile%d" % id, "PROFILE", 765, y, 122, social.overlay.bind(id))
		if row.get("code", "") and row.code != social.playing:
			_button("Join%d" % id, "JOIN", 897, y, 119, hub._request.bind(row.code, false))
		elif row.get("party", 0) and row.party != social.lobby:
			_button("Party%d" % id, "PARTY", 897, y, 119, social.join_party.bind(row.party))
		if (id not in members or _room_invites) and not (social.playing and row.get("code", "") == social.playing):
			var label := "INVITE TO ROOM" if social.room and (not social.lobby or _room_invites) else "INVITE TO PARTY"
			_button("Invite%d" % id, label, 1026, y, 184, social.invite.bind(id, _room_invites))
	if page > 0:
		_button("Prev", "PREVIOUS", 862, 564, 169, _flip.bind(-1))
	if _entries.size() > (page + 1) * PAGE:
		_button("Next", "NEXT", 1043, 564, 179, _flip.bind(1))
	_button("Back", "BACK", 58, 636, 162, close)
	if social.lobby:
		_button("Overlay", "STEAM INVITES", 986, 636, 236, social.overlay)
	if keep and _view.has_node(NodePath(keep)):
		first = _view.get_node(NodePath(keep))
	first.grab_focus()


func _line(text: String, x: int, y: int, width: int, color: Color, px := 19) -> void:
	# Native UTF-8 persona names. Strip control characters and clip each column.
	var line := text.strip_escapes().strip_edges().left(110)
	_view.draw_string(ThemeDB.fallback_font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, width, px, color)


func _paint() -> void:
	var v := _view
	D.backdrop(v)
	if _switch:
		D.plate(v, Rect2(245, 219, 790, 283), Color("233443"), 19)
		D.type(v, Vector2(369, 303), "CHANGE ROOMS?", 45, D.GOLD, true)
		_line("Leave this session and join room " + _switch + "?", 371, 354, 662, D.IVORY, 22)
		return
	var header := "STEAM   /   PARTY  %d OF %d" % [social.members().size(), social.MAX_PARTY] if social.lobby else "STEAM   /   SOLO"
	if not social.api.loggedOn():
		header = "STEAM OFFLINE   /   USE ROOM CODES"
	D.heading(v, "FRIENDS & PARTY", header)
	v.draw_rect(Rect2(58 + tab * 177, 155, 166, 4), D.HOT)
	if _entries.is_empty():
		D.type(v, Vector2(87, 310), ["NO FRIENDS TO SHOW", "BRING YOUR CREW", "NO RECENT DRIVERS"][tab], 40, D.IVORY, true)
		_line(["Add friends in Steam, then invite them here.", "Invite a friend to start a party. The leader picks a match.",
			"Play online to meet other drivers."][tab], 89, 354, 1050, D.SOFT, 23)
	for i in mini(PAGE, _entries.size() - page * PAGE):
		var row: Dictionary = _entries[page * PAGE + i]
		var y := 177 + i * 76
		var tint := D.ICE if row.get("rank", 0) == 0 else D.SOFT
		D.plate(v, Rect2(58, y, 1164, 70), Color("192d40") if tint == D.ICE else Color("17212e"))
		v.draw_rect(Rect2(58, y + 10, 4, 50), tint)
		if _avatars.get(row.id):
			v.draw_texture_rect(_avatars[row.id], Rect2(75, y + 10, 50, 50), false)
		else:
			D.plate(v, Rect2(76, y + 12, 46, 46), Color(tint, 0.12), 7)
			var initial: String = row.name.strip_edges().left(1).to_upper()
			v.draw_string(ThemeDB.fallback_font, Vector2(76, y + 44), initial, HORIZONTAL_ALIGNMENT_CENTER, 46, 24, tint)
		_line(row.name, 136, y + 30, 608, D.IVORY, 23)
		_line(row.get("status", "Steam player" if row.id else "Maincloud driver"), 137, y + 56, 608, tint)
	var foot := "%d  /  %d" % [page + 1, maxi(0, _entries.size() - 1) / PAGE + 1]
	D.type(v, Vector2(60, 595), foot, 22, D.IVORY, true)
	var hint := "Inviting a friend starts a party." if not social.room else "Friends can join your room."
	if social.lobby:
		hint = "Choose a match. Party members follow from the menu." if social.leader == social.user else "Following the leader from the menu. Ready up in the lobby."
	_line(_status if _status else hint, 246, 667, 727, D.GOLD if _status else D.SOFT, 20)
	v.draw_rect(Rect2(58, 624, 1164, 1), Color(D.IVORY, 0.24))


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouse:
		return  # full-size Control swallows mouse input
	var focus := get_viewport().gui_get_focus_owner()
	if not focus or focus.get_parent() != _view:
		focus = _view.get_child(0)
		focus.grab_focus()
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START):
		close()
		return
	if event.is_action_pressed("ui_accept"):
		focus.pressed.emit()
		return
	var direction := -1
	if event is InputEventJoypadMotion:
		if event.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			return
		var value := signf(event.axis_value) if absf(event.axis_value) > 0.6 else 0.0
		if _stick[event.axis] == value:
			return
		_stick[event.axis] = value
		if value:
			direction = (SIDE_LEFT if value < 0 else SIDE_RIGHT) if event.axis == JOY_AXIS_LEFT_X else (SIDE_TOP if value < 0 else SIDE_BOTTOM)
	else:
		for side in 4:
			if event.is_action_pressed(["ui_left", "ui_up", "ui_right", "ui_down"][side], true):
				direction = side
	if direction >= 0:
		var next := focus.find_valid_focus_neighbor(direction)
		if next and next.get_parent() == _view:
			next.grab_focus()

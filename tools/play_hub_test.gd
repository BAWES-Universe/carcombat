extends SceneTree
## Drive the real title, hub and subpages. Capture launches before they can
## change scenes, write a player profile or attempt to contact a server.
var _failed := 0
var _local: Array[Dictionary] = []
var _online: Array[Array] = []
var _stories: Array[bool] = []


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_failed += 1


func _tap(code: int, pad := false) -> void:
	var event
	if pad:
		event = InputEventJoypadButton.new()
		event.button_index = code
	else:
		event = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
	for down in [true, false]:
		event.pressed = down
		root.push_input(event)
	await process_frame


func _click(button: Button) -> void:
	var event := InputEventMouseButton.new()
	event.position = button.get_global_rect().get_center()
	event.button_index = MOUSE_BUTTON_LEFT
	for down in [true, false]:
		event.pressed = down
		root.push_input(event, true)
	await process_frame


func _run() -> void:
	UserSettings.ensure_ui_pad_actions()
	var title := FrontEnd.new()
	root.add_child(title)
	await process_frame
	await _tap(KEY_ENTER)
	var hub := title._playlist
	_check(hub != null and hub.visible and hub.mode == "ffa" and hub._rows[0].has_focus(),
		"Play starts on a focused solo match")
	if hub == null:
		quit(1)
		return
	hub.selected.disconnect(title._choose_match)
	hub.selected.connect(_local.append)
	await _quick_routes(title, hub)
	await _title_maps(title, hub)
	hub.stories.disconnect(title._play_story)
	hub.stories.connect(_stories.append)
	await _click(hub._rows[hub._keys.find("bounty")])
	_check(hub.mode == "bounty" and _local.is_empty(), "clicking a mode only previews it")
	await _click(hub._actions[0])
	_check(_local.size() == 1 and _local[0].mode == "bounty", "primary button confirms the preview once")
	_local.clear()
	await _click(hub._rows[0])
	await _tap(JOY_BUTTON_DPAD_DOWN, true)
	await _tap(JOY_BUTTON_X, true)
	_check(hub._picker != null and not hub._list.visible, "arena picker takes focus")
	await _tap(KEY_RIGHT)
	await _tap(KEY_E)
	await _tap(JOY_BUTTON_B, true)
	_check(hub._picker == null and hub._list.visible and hub.arena_id() == "wafra" and hub.weather == 0,
		"back discards arena and weather draft")
	await _tap(KEY_X)
	await _tap(JOY_BUTTON_DPAD_DOWN, true)
	await _tap(JOY_BUTTON_RIGHT_SHOULDER, true)
	await _tap(KEY_ENTER)
	_check(hub.arena_id() == "safat" and hub.weather == 1 and hub._rows[1].has_focus(),
		"applied Sprint returns to the same row")
	await _tap(KEY_P)
	_check(hub.split and hub.mode == "duel" and not hub.online, "add player 2 opens local split activities")
	hub.confirm([])
	_check(_local.is_empty() and hub._pad_alert > 0, "no local split launch without a controller")
	await _tap(JOY_BUTTON_DPAD_UP, true)
	await _tap(JOY_BUTTON_A, true)
	_check(hub.online and hub.split and hub.mode == "coop", "play together takes both seats online")
	await _tap(KEY_J)
	_check(not hub.visible and title._panel != null and title._panel._code_page.visible and title._panel.split_enabled(),
		"invites only show code entry and keep both seats")
	await _tap(KEY_ESCAPE)
	_check(title._panel == null and hub.visible and hub.split and hub._rows[hub._keys.find("coop")].has_focus(),
		"back from an invite returns to the party")
	await _tap(JOY_BUTTON_X, true)
	_check(not hub.visible and title._panel != null and title._panel._host_page.visible and title._panel._coop,
		"customize opens the selected host playlist")
	if title._panel:
		title._panel._toggle_couch()
	await _tap(JOY_BUTTON_B, true)
	_check(hub.visible and hub.online and not hub.split, "player count stays in sync across pages")
	await _tap(JOY_BUTTON_LEFT_SHOULDER, true)
	_check(not hub.online and hub.mode == "royale" and hub.arena_id() == "safat",
		"offline remembers its Sprint independently")
	await _tap(KEY_ESCAPE)
	_check(not hub.visible and title._play_button.has_focus(), "back reaches the title")
	title._on_online()
	_check(hub.visible and hub.online and not title._panel, "Steam Choose Match opens the online playlists")
	hub.set_online(false)
	await _tap(KEY_ESCAPE)
	await _tap(JOY_BUTTON_START, true)
	_check(hub.visible and hub.split, "controller can bring player 2 directly from title")
	hub.online_action.disconnect(title._online_action)
	hub.online_action.connect(func(action, rule, arena, split): _online.append([action, rule, arena, split]))
	await _tap(KEY_E)
	await _tap(JOY_BUTTON_BACK, true)
	_check(_online == [["join", 4, "safat", true]], "controller invite carries local party size")
	await _tap(JOY_BUTTON_START, true)
	await _tap(JOY_BUTTON_DPAD_RIGHT, true)
	await _tap(JOY_BUTTON_DPAD_RIGHT, true)
	_check(hub._actions[1].has_focus(), "find game is reachable without a shortcut")
	await _tap(JOY_BUTTON_A, true)
	_check(_online.size() == 2 and _online.back() == ["find", 4, "safat", false], "find co-op is separate from hosting")
	_routes(hub)
	title.queue_free()
	await process_frame
	print("PLAY_HUB_DONE fails=", _failed)
	quit(_failed)


func _choose(hub: Playlist, id: String) -> void:
	hub._rows[hub._keys.find(id)].grab_focus()
	var rects: Array[Rect2] = []
	for button in hub._list.get_children():
		if not button is Button or not button.visible:
			continue
		var rect: Rect2 = button.get_rect()
		if not rect.has_area() or not Rect2(0, 0, 1280, 720).encloses(rect) or rects.any(rect.intersects):
			_check(false, "buttons must fit without overlap for " + id)
		rects.append(rect)
	hub.confirm([9])


func _routes(hub: Playlist) -> void:
	var rules := {"ffa": 0, "teams": 1, "bounty": 2, "royale": 3, "coop": 4, "duos": 5, "heatball": 6, "ball_coop": 7}
	for id in rules:
		_choose(hub, id)
		var arena: String = {"royale":"wafra", "duos":"jal", "heatball":"furnace", "ball_coop":"furnace"}.get(id, "safat")
		_check(not _online.is_empty() and _online.back() == ["host", rules[id], arena, false], "host maps correctly for " + id)
	hub.set_online(false)
	for id in ["ffa", "bounty", "royale", "heatball", "rush", "tour", "story"]:
		_choose(hub, id)
	_check(_local.size() == 6 and _local[0].mode == "deathmatch" and _local[1].mode == "bounty"
		and _local[2].mode == "royale" and _local[2].weather == "clear" and _local[3].seats == "solo"
		and _local[4].mode == "rush" and _local[5].tour == 0 and _stories == [false],
		"all solo routes retain gameplay options")
	_local.clear()
	hub.toggle_split()
	for id in ["duel", "ffa", "soccer_coop", "soccer_vs", "rivals", "local_coop"]:
		_choose(hub, id)
	_check(_local.size() == 5 and _local[4].coop and _local[4].mode == "clash" and _local[0].mode == "clash" and _local[0].bots == 0
		and _local[1].mode == "clash" and _local[1].bots == 2 and _local[2].seats == "coop"
		and _local[3].seats == "duel" and _stories == [false, true], "split rivals, bots and Heatball teams")
	_local.clear()
	hub.focus_arena("jal")
	for id in ["royale", "duos"]:
		_choose(hub, id)
	hub.open_arenas()
	_check(hub._picker._ids == ["wafra", "jal"], "local full field stays on a frontier")
	hub._picker.select_arena("wafra")
	hub._picker.confirm()
	for id in ["royale", "duos", "bounty", "rush", "tour"]:
		_choose(hub, id)
	_check(_local.size() == 7, "all local competition modes reach Garage")
	for i in 4:
		var pair := i % 2 == 1
		var opts := _local[i]
		_check(opts.mode == ("duos" if pair else "royale") and opts.seats == ("coop" if pair else "duel")
			and opts.map == ("jal" if i < 2 else "wafra") and opts.bots == 30 and not opts.has("online"),
			"full local grid %s %s" % [opts.mode, opts.map])
	_check(_local[4].bounty and _local[5].mode == "rush" and _local[5].seats == "duel"
		and _local[6].split_cup == 0, "split Bounty, 965 Rush and Final Call")
	hub.toggle_split()
	hub.focus_arena("jal")
	hub.toggle_split()
	_check(hub.mode == "royale" and hub.arena_id() == "jal", "adding P2 keeps the selected frontier")
	_choose(hub, "night_crew")
	_check(_local.back().get("night_crew", false) and _local.back().coop, "Night Shift co-op beside Driver Duel")
	hub.toggle_split()
	_check(hub.mode == "story", "leaving the crew returns to solo Night Shift")
	hub.toggle_split()
	_check(hub.mode == "night_crew", "adding P2 brings the story to split screen")


## Preserve the actual title -> hub -> host route. Observe the network
## boundary so a regression cannot accidentally create public games in CI.
func _quick_routes(title: FrontEnd, hub: Playlist) -> void:
	var observe := func(action, rule, arena, split): _online.append([action, rule, arena, split])
	hub.online_action.disconnect(title._online_action)
	hub.online_action.connect(observe)
	_check(hub._keys.has("soccer_coop") and hub._keys.has("soccer_vs") and not hub.split,
		"both Heatball arrangements visible before P2")
	# Title's Enter has already opened Play.
	await _tap(KEY_E)
	_check(hub.online and hub.mode == "royale" and _online.is_empty(), "Online starts on Dust Crown without creating a room")
	await _tap(KEY_ENTER)
	_check(_online == [["host", 3, "wafra", false]], "keyboard Crown from title in three presses")
	await _tap(KEY_Q)
	await _tap(KEY_ESCAPE)
	await _tap(JOY_BUTTON_A, true)
	await _tap(JOY_BUTTON_Y, true)
	_check(hub.online and hub.mode == "duos" and _online.size() == 1, "Duos previews before hosting")
	await _tap(JOY_BUTTON_A, true)
	_check(_online.back() == ["host", 5, "jal", false], "controller Duos from title in three presses")
	await _tap(JOY_BUTTON_LEFT_STICK, true)
	var picker = hub._picker
	_check(picker and picker._online and picker.current_id() == "jal", "direct online arena grid")
	if picker:
		await _tap(JOY_BUTTON_DPAD_LEFT, true)
		await _tap(KEY_E)
		await _tap(KEY_ENTER)
		_check(hub.mode == "duos" and hub.arena_id() == "wafra" and hub.weather == 0,
			"duos on Wafra, online does not expose local forecast")
		hub.restore_online("duos", "jal", false)
		_check(hub.arena_id() == "jal", "return from Duos restores host arena")
	await _tap(KEY_Q)
	await _tap(KEY_ESCAPE)
	await _click(title._play_button)
	await _click(hub._fast[0])
	await _click(hub._actions[0])
	_check(_online.size() == 3 and _online.back() == ["host", 3, "wafra", false],
		"pointer Crown from title in three clicks")
	await _click(hub._venue)
	if hub._picker:
		await _tap(KEY_RIGHT)
		await _tap(KEY_ENTER)
	_check(hub.arena_id() == "jal" and hub._art.resource_path == MapRegistry.get_def("jal").thumbnail,
		"Jal adjacent to Wafra, chosen arena changes poster")
	await _tap(KEY_ENTER)
	_check(_online.back() == ["host", 3, "jal", false], "host Crown on Jal")
	await _tap(KEY_E)
	await _tap(KEY_C)
	_check(hub.arena_id() == "wafra", "full-field Crown shortcut resets online venue")
	await _tap(KEY_Q)
	await _tap(KEY_Y)
	_check(hub.arena_id() == "jal" and hub.mode == "duos", "keyboard Duos shortcut")
	await _tap(KEY_Q)
	await _tap(JOY_BUTTON_RIGHT_STICK, true)
	_check(hub.online and hub.mode == "royale" and hub.arena_id() == "wafra", "right stick click previews Crown")
	await _tap(KEY_Q)
	await _click(hub._rows[hub._keys.find("soccer_coop")])
	hub.confirm([])
	_check(hub.split and hub.mode == "soccer_coop" and hub._pad_alert > 0 and _local.is_empty(),
		"co-op activation requests the second controller, never starts solo")
	hub.confirm([8])
	_check(_local.size() == 1 and _local.back().seats == "coop", "co-op passes both seats to Garage")
	_local.clear()
	await _click(hub._rows[hub._keys.find("duel")])
	hub.toggle_split()
	hub._rows[0].grab_focus()
	hub.online_action.disconnect(observe)
	hub.online_action.connect(title._online_action)
	_online.clear()


func _title_maps(title: FrontEnd, hub: Playlist) -> void:
	await _tap(KEY_ESCAPE)
	await _tap(KEY_M)
	_check(hub._picker and hub._picker._ids.size() == MapRegistry.ids().size(), "one press opens all arenas from title")
	await _tap(KEY_ESCAPE)
	_check(not hub.visible and title._play_button.has_focus(), "discard title map goes back to title")
	await _tap(JOY_BUTTON_LEFT_STICK, true)
	if not hub._picker:
		_check(false, "controller map shortcut")
		return
	var grid = hub._picker
	grid.select_arena("wafra")
	await _tap(JOY_BUTTON_DPAD_RIGHT, true)
	await _tap(JOY_BUTTON_A, true)
	_check(hub.visible and hub.mode == "royale" and hub.arena_id() == "jal", "large title map routes to offline Dust Crown")
	await _tap(KEY_E)
	_check(hub.mode == "royale" and hub.arena_id() == "jal", "explicit title destination follows the switch to Online")
	await _tap(KEY_Q)
	await _tap(KEY_ESCAPE)
	var pointer := InputEventMouseButton.new()
	pointer.position = Vector2(960, 557)
	pointer.button_index = MOUSE_BUTTON_LEFT
	for down in [true, false]:
		pointer.pressed = down
		root.push_input(pointer, true)
	await process_frame
	if not hub._picker:
		_check(false, "click title card opens all arenas")
		return
	hub._picker.select_arena("safat")
	await _tap(KEY_ENTER)
	_check(hub.mode == "ffa" and hub.arena_id() == "safat", "small title map previews Free For All")
	hub.focus_arena("wafra")
	hub._rows[0].grab_focus()

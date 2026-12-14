extends SceneTree
## Exercises the real desk with captured launches. No sockets, no hardware and
## no persistent user settings. Pass -- --proof to render the offline fixtures.

const INVITED := preload("res://scripts/game/challengers.gd")
const DESK := preload("res://scripts/ui/online_desk.gd")
var _failures := 0
var _sent: Array[Dictionary] = []
var _proof := false



class Desk extends DESK:
	var connected := 0

	func _pad_count() -> int:
		return connected


# Real schema rows, with an offline session replacing just the reducer calls.
class Room extends NetSession:
	var seats: Array = []
	var data := CarcombatGameMatch.new()

	func game_match():
		return data

	func player(id: int):
		for row in seats:
			if row.id == id:
				return row
		return null

	func choose_car(variant: String) -> void:
		player(mp_id).car_variant = variant
		player(mp_id).ready = false

	func set_ready(on: bool) -> void:
		player(mp_id).ready = on


class Lobby extends OnlineLobby:
	var guest: Room
	var pad := 7

	func _guest() -> NetSession:
		return guest

	func _pad(seat: int) -> int:
		return pad if seat == 1 else -1

	func _rows() -> Array:
		return session.seats


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_failures += 1


func _tap(key: JoyButton, device := 0) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = device
	ev.button_index = key
	ev.pressed = true
	root.push_input(ev)
	ev.pressed = false
	root.push_input(ev)
	await process_frame


func _capture(id: String) -> void:
	if not _proof:
		return
	for i in 3:
		await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	var file := "user://rivals-" + id + "-fixture.jpg"
	_check(frame and frame.save_jpg(file, 0.93) == OK, "captured " + ProjectSettings.globalize_path(file))


func _set_mode(d: Control, index: int) -> void:
	d._rule.select(index)
	d._rule.item_selected.emit(index)


func _desk() -> void:
	var d := Desk.new()
	root.add_child(d)
	d.launch.connect(_sent.append)
	d._host = DESK.RELEASE.HOST
	d._db = DESK.RELEASE.DATABASE
	d._name.text = "SARA"
	_set_mode(d, 3)
	d._first.grab_focus()
	await _tap(JOY_BUTTON_A)
	_check(_sent.size() == 1 and _sent.back().online.bot_count == 32 and _sent.back().online.bot_skill == 1,
		"default Wafra host is one press with a full Street field")
	await _tap(JOY_BUTTON_DPAD_UP)
	_check(d._fill.has_focus(), "grid size is one step above host")
	await _tap(JOY_BUTTON_A)
	d._go(true)
	_check(_sent.back().online.bot_count == 0 and d._skill.disabled, "human-only switch disables skill")
	await _tap(JOY_BUTTON_A)
	_check(d._total() == 32, "fill returns to map capacity")
	d.arenas.select(1)
	d.arenas.item_selected.emit(1)
	_check(d._total() == 16, "Sprint clamps the grid")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	d._scroll_grid(wheel)
	_check(d._total() == 15, "the wheel can fine tune the field")
	await _tap(JOY_BUTTON_DPAD_UP)
	await _tap(JOY_BUTTON_DPAD_UP)
	_check(d._couch.has_focus(), "controller can reach the local seats from host")
	for mode in 5:
		_set_mode(d, mode)
		var expected := 32 if mode == 3 else 8
		var choices := {}
		for i in 34:
			choices[d._total()] = true
			d._step(-1)
		var complete := choices.size() == (3 if mode == DESK.COOP else expected)
		for count in choices:
			complete = complete and (count in [4, 6, 8] if mode == DESK.COOP else
				count == 0 or (count >= 2 and count <= expected))
		_check(complete, "all valid seat totals for " + DESK.LABELS[mode])
	_set_mode(d, 5)
	_check(d.arenas.get_selected_metadata() == "jal" and d._total() == 32, "Duos opens on the ridge")
	var pairs := {}
	for i in 16:
		pairs[d._total()] = true
		d._step(-1)
	_check(pairs.size() == 16 and pairs.has(0) and pairs.keys().all(func(n): return n != 2 and n % 2 == 0),
		"pair grids from four to thirty-two, or players only")
	_set_mode(d, 6)
	_check(d.arenas.item_count == 1 and d.arenas.get_selected_metadata() == "furnace", "Heatball venue")
	d._step(-1)
	_check(d._total() == 0 and not d._coop, "players-only Heatball")
	_set_mode(d, DESK.BALL_COOP)
	_check(d._total() == 4 and d._coop and d._fill.disabled, "Heatball co-op locks the two teams of two")
	_set_mode(d, 0)
	d._toggle_fill()
	_set_mode(d, 3)
	_check(d._total() == 0, "changing playlists remembers an explicit human-only choice")
	_set_mode(d, DESK.COOP)
	for index in d.arenas.item_count:
		if d.arenas.get_item_metadata(index) == "shuwaikh":
			d.arenas.select(index)
			d.arenas.item_selected.emit(index)
			break
	d._skill.select(2)
	d._first.grab_focus()
	d._go(true)
	var coop: Dictionary = _sent.back().online
	_check(coop.mode == "team_deathmatch" and coop.bot_coop and coop.bot_count == 8 and coop.bot_skill == 2,
		"co-op is team deathmatch vs Ace AI")
	d._go(false, true)
	var find: Dictionary = _sent.back().online
	_check(find.filter_mode and find.bot_coop and not find.has("bot_count") and not find.has("bot_skill"),
		"quick search only filters rooms")
	for key in "000965":
		d._press(key)
	d._go(false)
	var join: Dictionary = _sent.back().online
	_check(join.code == "000965" and join.join_live and not join.has("bot_count") and not join.has("bot_coop") and not join.has("bot_skill"),
		"code joins inherit room settings")
	d._toggle_couch()
	var before := _sent.size()
	d._go(true)
	_check(_sent.size() == before and d._couch.has_focus() and not d._error.is_empty(),
		"one missing controller blocks split but offers a way out")
	d.connected = 1
	d._update_devices()
	d._go(true)
	_check(_sent.back().online.create and _sent.back().online.couch, "split host requests two seats")
	d._go(false)
	_check(_sent.back().online.couch and _sent.back().online.code == "000965", "split code join requests two seats")
	d._go(false, true)
	_check(_sent.back().online.couch and _sent.back().online.filter_mode, "split quick search requests two seats")
	d._code = ""
	d._first.grab_focus()
	await _capture("host")
	d._toggle_couch()
	d._skill.select(1)
	_set_mode(d, 3)
	await _capture("crown")
	d.configure(3, "safat", true, false)
	d.quick_launch(false)
	_check(_sent.back().map == "safat" and _sent.back().online.bot_count == 16 and _sent.back().online.couch,
		"explicit Sprint and split carry from the Play menu")
	d.configure(3, "", false, false)
	d.quick_launch(false)
	_check(_sent.back().map == "wafra" and _sent.back().online.bot_count == 32 and not _sent.back().online.couch,
		"new Dust Crown choice returns to flagship")
	d.configure(0, "", false, true)
	_check(d._keys[0].has_focus() and not d._host_page.visible, "dedicated keypad")
	await _capture("join")
	for i in 6:
		await _tap(JOY_BUTTON_A)
	_check(d._join.has_focus() and d._code == "111111", "six digits focus join")
	await _tap(JOY_BUTTON_X)
	_check(d._keys[9].has_focus() and d._code == "11111", "controller can correct a code without submitting")
	await _tap(JOY_BUTTON_DPAD_RIGHT)
	await _tap(JOY_BUTTON_A)
	await _tap(JOY_BUTTON_A)
	_check(_sent.back().online.code == "111110" and not _sent.back().online.create, "controller code only joins")
	d.queue_free()
	await process_frame


func _room(size: int) -> Room:
	var s := Room.new()
	s.match_id = 965
	s.mode_id = "royale" if size > 8 else "team_deathmatch"
	s.match_state = CarcombatTypes.MatchState.Lobby
	s.arena_id = "wafra" if size > 8 else "shuwaikh"
	s.bot_count = size
	s.bot_skill = 2 if size == 8 else 1
	s.bot_coop = size == 8
	s.couch = size == 8
	s.mp_id = 1
	s.data.mode_id = s.mode_id
	s.data.min_players = 2
	s.data.max_players = size
	for i in size:
		var row := CarcombatMatchPlayer.new()
		row.id = i + 1
		row.match_id = s.match_id
		row.team = (1 if i < size / 2 else 2) if s.bot_coop else 0
		row.car_variant = OnlineLobby.ORDER[i % 3]
		row.connected = true
		if i < 2:
			row.name = "SARA" if i == 0 else ("SARA P2" if s.couch else "FAHAD")
			row.identity = PackedByteArray([i + 1])
		else:
			# Co-op arrival replaces the last AI seat on the human side.
			var slot: int = [4, 5, 0, 1, 2, 3][i - 2] if size == 8 else i - 2
			row.identity = NetSession.rival_identity(slot)
			row.car_variant = ["balanced", "speed", "armor", "balanced", "armor", "speed"][slot % 6]
			row.name = CarRoster.info(NetSession.bot_driver(row)).driver.capitalize()
			if slot >= 6:
				row.name += " %02d" % (slot + 1)
			row.ready = true
		s.seats.append(row)
	s.identity = s.seats[0].identity
	s.data.host = s.identity
	return s


func _lobby() -> void:
	var host := _room(8)
	var guest := Room.new()
	guest.seats = host.seats
	var room := Lobby.new(host)
	room.guest = guest
	root.add_child(room)
	await process_frame
	room.set_ready(true)
	_check(not room.me().ready, "P1 cannot skip P2 while the guest joins")
	guest.match_id = host.match_id
	guest.mp_id = 2
	_check(room._tag(host.seats[0]) == "P1" and room._tag(host.seats[1]) == "P2", "local seat labels")
	_check(room._tag(host.seats[2]) == "AI ALLY" and room._tag(host.seats[5]) == "AI RIVAL",
		"allied and opposing AI use separate tags")
	var cast := host.seats.slice(2).map(OnlineLobby._look)
	_check(cast == ["police", "toxic", "hero", "raider", "scrap", "desert"],
		"two allies and four rivals display six distinct cars")
	var ordered := host.seats.duplicate()
	ordered.reverse()
	ordered[6].id = 88
	ordered.sort_custom(OnlineLobby._team_order)
	_check(ordered[1].id == 88 and ordered[4].team == 2, "later human arrival stays beside the host")
	ordered[1].id = 2
	var guest_name: String = room.me(1).name
	room.me(1).name = "AI GHALIA"
	_check(room._tag(room.me(1)) == "P2", "names cannot claim a bot marker")
	room.me(1).name = guest_name
	await _tap(JOY_BUTTON_DPAD_RIGHT, 7)
	_check(room.me(1).car_variant == "armor" and room.me().car_variant == "balanced", "P2 controls only P2 car")
	await _tap(JOY_BUTTON_A, 9)
	_check(not room.me().ready and not room.me(1).ready, "unassigned controller cannot ready either seat")
	await _tap(JOY_BUTTON_A, 7)
	_check(room.me(1).ready and not room.me().ready, "P2 controls only P2 readiness")
	await _capture("couch")
	await _tap(JOY_BUTTON_B, 7)
	_check(not room.exiting and not room.me(1).ready, "P2 back cancels ready without ejecting both drivers")
	room.pad = -1
	room._toggle(0)
	_check(not room.me().ready and not room._seat_notice().is_empty(), "missing guest pad blocks start")
	room.pad = 7
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = room._seat_card(0).get_center()
	room._on_gui(mouse)
	mouse.position = room._seat_ready(0).get_center()
	room._on_gui(mouse)
	_check(room.me().car_variant == "speed" and room.me().ready and not room.me(1).ready,
		"mouse chooses car and readies P1 independently")
	room.queue_free()
	await process_frame
	guest.free()
	host.free()

	host = _room(32)
	room = Lobby.new(host)
	root.add_child(room)
	await process_frame
	await process_frame
	_check(room._stages.size() == 1 and room._tag(host.seats[31]) == "AI",
		"full Dust Crown grid uses only the local 3D portrait")
	var names := {}
	var numbers := {}
	var lines := {}
	var complete := true
	for n in range(1, 33):
		var who := INVITED.id(n)
		if who:
			var row := CarcombatMatchPlayer.new()
			row.identity = NetSession.rival_identity(n - 1)
			row.name = "Rashed 99"
			complete = complete and INVITED.name_for(row) == INVITED.info(who).driver.capitalize()
			complete = complete and ResourceLoader.exists(preload("res://scripts/ui/driver_faces.gd").path_for(who))
			lines[INVITED.info(who).line] = true
		else:
			who = CarRoster.ORDER[n - 1]
		var bio := INVITED.info(who)
		names[bio.driver] = true
		numbers[bio.number] = true
	_check(complete and names.size() == 32 and numbers.size() == 32 and lines.size() == 26,
		"32 distinct faces, names and racing numbers, independent of wire display names")
	host.seats[16].name = "Rashed15"
	for n in [3, 9, 15, 21, 27]:
		var bot = host.seats[n + 1]
		_check(OnlineLobby._grid_name(bot) == "Rashed" and NetSession.bot_number(bot) == n,
			"AI %02d has a dedicated number independent of spacing or grid order" % n)
	host.seats[1].name = "Rashed15"
	_check(OnlineLobby._grid_name(host.seats[1]) == "Rashed15" and NetSession.bot_number(host.seats[1]) == 0
		and INVITED.name_for(host.seats[1]) == "Rashed15",
		"human names retain digits")
	host.seats[1].name = "FAHAD"
	await _capture("roster")
	room.queue_free()
	await process_frame
	host.free()


func _run() -> void:
	_proof = "--proof" in OS.get_cmdline_user_args()
	if _proof and DisplayServer.get_name() == "headless":
		quit(1)
		return
	UITheme.apply(root)
	UserSettings.ensure_actions()
	var path := NetSession.SETTINGS
	var had := FileAccess.file_exists(path)
	var original := FileAccess.get_file_as_bytes(path) if had else PackedByteArray()
	await _desk()
	await _lobby()
	if had:
		var restore := FileAccess.open(path, FileAccess.WRITE)
		restore.store_buffer(original)
		restore.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("RIVALS_UI_DONE fails=", _failures)
	quit(_failures)

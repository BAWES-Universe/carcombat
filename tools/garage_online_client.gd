extends "res://tools/online_rivals_client.gd"
## Run through garage_online_smoke.sh. Only the invite and phase barriers use
## local files. Every pick, Ready change, appearance and spawn comes from the
## production game and its ordinary SpacetimeDB subscriptions.

# arena, mode, capacity, split host, humans on one team
const CASES := {
	"teams": ["desal", "team_deathmatch", 8, false, false],
	"coop": ["junkyard", "team_deathmatch", 8, true, true],
	"ffa": ["junkyard", "deathmatch", 8, false, false],
	"bounty": ["flare_field", "bounty", 8, false, false],
	"heatball": ["furnace", "heatball", 4, true, false],
	"pitch": ["furnace", "heatball", 4, false, true],
	"wafra": ["wafra", "royale", 32, false, false],
	"jal": ["jal", "royale", 32, true, false],
	"duos": ["jal", "duos", 32, true, false],
}
const GARAGE := preload("res://scripts/ui/garage_prefs.gd")
const SAVED := {"SARA": "scrap_pearl", "SARA P2": "armor", "HAMAD": "speed"}
const INITIAL := {"SARA": "speed", "SARA P2": "armor", "HAMAD": "balanced"}
const FINAL := {"SARA": "desert_pearl", "SARA P2": "police_night", "HAMAD": "toxic_night"}
var _split := false
var _coop := false
var _lobby: OnlineLobby
var _base_speed := 0.0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--port="):
			_port = int(arg.trim_prefix("--port="))
		elif arg.begins_with("--case="):
			_case = arg.trim_prefix("--case=")
		elif arg.begins_with("--code="):
			_code = arg.trim_prefix("--code=")
		elif arg.begins_with("--sync="):
			_sync = arg.trim_prefix("--sync=")
		elif arg.begins_with("--shot="):
			_shot = arg.trim_prefix("--shot=")
	if not CASES.has(_case) or _port < 1 or _port > 65535 or _sync.is_empty():
		quit(2)
		return
	var spec: Array = CASES[_case]
	_arena = spec[0]
	_mode = spec[1]
	_size = spec[2]
	_split = spec[3]
	_coop = spec[4]
	_humans = 3 if _split else 2
	_run.call_deferred()


func _play() -> void:
	var host := _code.is_empty()
	var couch := host and _split
	# Each process has an isolated save directory. The local profile only
	# unlocks its own finishes so remote paint cannot rely on local unlocks.
	CarRoster.PASS.save_path = _sync.path_join("host.cfg" if host else "guest.cfg")
	if host:
		CarRoster.PASS.book().set_value("career", "xp", CarRoster.PASS.TIER)
		CarRoster.PASS.book().set_value("driver_police", "wins", 1)
		GARAGE.remember(0, "scrap", "PEARL")
		if couch:
			GARAGE.remember(1, "scrap", "FACTORY")
	else:
		CarRoster.PASS.book().set_value("driver_toxic", "wins", 1)
		GARAGE.remember(0, "raider", "FACTORY")
	var opts := {"host": "http://127.0.0.1:%d" % _port, "database": "carcombat",
		"create": host, "mode": _mode, "name": "SARA" if host else "HAMAD", "one_time_token": true}
	if host:
		opts.merge({"bot_count": _size, "bot_skill": 1, "bot_coop": _coop, "couch": couch})
	else:
		opts.code = _code
	MatchMenu.launch(self, {"map": _arena, "online": opts, "hitstop": false})
	if not await _until(func(): return current_scene and current_scene.game, "world loaded", 60):
		return
	_game = current_scene.game
	_s = _game.session
	_lobby = _game.lobby
	_base_speed = _game.player_car.max_speed
	if couch:
		# The headless backend cannot enumerate a physical controller.
		for driver in _game.seats:
			driver.car.input_source._pair = SeatInput.allocate([8], [])
	if _shot:
		RenderingServer.force_draw(false) # NetSession waits for a drawn frame.
	if not await _until(func(): return _s.mp_id and _s.game_match(), "entered lobby", 45):
		return
	if host:
		print("GARAGE_ROOM ", NetSession.room_code(_s.match_id))
	if couch:
		_p2 = _game.couch_session
		if _shot:
			RenderingServer.force_draw(false)
		if not await _until(_lobby._guest_present, "second socket joined and paired"):
			return
	if not await _until(func(): return _full(_humans), "humans and server bots fill the room", 70):
		return
	if not await _until(func(): return _matches(SAVED, false), "saved picks restored independently"):
		return
	await _barrier("restored")
	_lobby.pick("speed" if host else "balanced")
	if couch:
		_lobby.pick("armor", 1)
	if not await _until(func(): return _matches(INITIAL, false), "legacy factory looks agree"):
		return
	await _reject("armor_pearl", "unknown car")
	await _barrier("factory")
	# The visitor deliberately waits, allowing P1 to switch after Ready.
	if host:
		_lobby.set_ready(true)
		if couch:
			_lobby.set_ready(true, 1)
	if not await _until(func(): return _matches(INITIAL, true), "independent Ready states"):
		return
	await _barrier("locked")
	if host:
		_lobby.select(CarRoster.ORDER.find("desert"))
	else:
		_lobby.select(CarRoster.ORDER.find("toxic"))
		_paint()
	var changed := INITIAL.duplicate()
	changed.SARA = "desert"
	changed.HAMAD = FINAL.HAMAD
	if not await _until(func(): return _matches(changed, false, _split), "driver change clears only P1 Ready"):
		return
	await _barrier("changed")
	if host:
		_lobby.set_ready(true)
	if not await _until(func(): return _matches(changed, true), "new driver ready"):
		return
	await _barrier("relocked")
	if host:
		_paint()
		if couch:
			# Rapid controller changes from factory through Pearl to Night.
			_lobby.select(CarRoster.ORDER.find("police"), 1)
			_paint(true)
			_paint(true)
	if not await _until(func(): return _matches(FINAL, false), "finish change clears Ready, remote looks agree"):
		return
	_check(_s.match_state == CarcombatTypes.MatchState.Lobby and _lobby.visible, "no premature countdown")
	await _barrier("finished")
	if host:
		# Return to the original model and confirm before either reply arrives.
		_lobby.select(CarRoster.ORDER.find("hero"))
		_lobby.select(CarRoster.ORDER.find("desert"))
		_lobby.confirm()
		if couch:
			_lobby.confirm(1)
	if not await _until(func(): return _matches(FINAL, true), "rapid cycle and Ready settle on the last look"):
		return
	if _shot:
		await _capture()
	await _barrier("reviewed")
	if not host:
		_lobby.confirm()
	if not await _until(func(): return _game.state == GameMode.PLAYING, "countdown reached gameplay", 60):
		return
	# Catch paint and stat resets when leaving the lobby and entering the pitch.
	await create_timer(0.5, true, false, true).timeout
	_check(not _lobby.visible and _game.mode_id() == _mode and _game.map.id == _arena, "correct scene and mode")
	for i in _lobby.seat_count():
		_check(GARAGE.saved_wire(i) == _lobby.me(i).car_variant, "seat %d saved confirmed finish" % (i + 1))
	_verify_grid()
	await _reject("armor", "cars are chosen in the lobby")
	await _barrier("spawned")


func _paint(p2 := false) -> void:
	var event: InputEvent
	if p2:
		var button := InputEventJoypadButton.new()
		button.device = 8
		button.button_index = JOY_BUTTON_Y
		button.pressed = true
		event = button
	else:
		var key := InputEventKey.new()
		key.keycode = KEY_V
		key.pressed = true
		event = key
	_check(_lobby.handle(event), "finish input handled by the Garage")


func _reject(wire: String, expected: String) -> void:
	var before: String = _s.player(_s.mp_id).car_variant
	var request := _s.client.reducers.choose_car(_s.match_id, wire)
	await request.wait_for_response(6.0)
	_check(not request.is_ok() and request.error_message.contains(expected)
		and _s.player(_s.mp_id).car_variant == before, "server rejected " + wire + " without changing the pick")


func _matches(picks: Dictionary, host_ready: bool, p2_ready := false) -> bool:
	var seen := 0
	for row in _rows():
		if NetSession.is_bot(row):
			continue
		seen += 1
		var ready := host_ready if row.name == "SARA" else ((host_ready or p2_ready) if row.name == "SARA P2" else false)
		if row.car_variant != picks.get(row.name, "") or row.ready != ready:
			return false
		if OnlineLobby._look(row) != CarRoster.from_wire(row.car_variant):
			return false
	for i in _lobby.seat_count():
		var local = _lobby.me(i)
		if not local or _lobby.wire(i) != picks.get(local.name, "") or _lobby.locked[i] != local.ready:
			return false
	return seen == _humans


func _verify_grid() -> void:
	var humans := {}
	var valid := true
	var bots := 0
	for row in _rows():
		var driver = NetIds.lookup(row.id)
		if not driver or not driver.car:
			valid = false
			continue
		var model = driver.car.get_node_or_null("Visual")
		if NetSession.is_bot(row):
			bots += 1
			valid = valid and model != null and model.variant == NetSession.bot_driver(row)
			continue
		var wire: String = FINAL[row.name]
		var paint := CarRoster.wire_finish(wire)
		_check(row.car_variant == wire and driver.get_meta("net_car", "") == wire and model != null
			and model.variant == CarRoster.from_wire(wire) and model.pearl == (paint == "PEARL")
			and model.night == (paint == "NIGHT"), "%s spawned with %s" % [row.name, wire])
		var sport := _mode == "heatball"
		var stats := OnlineLobby.stats(CarRoster.chassis(wire))
		var speed := _base_speed * (1.0 if sport else float(stats.speed))
		var hp := 100.0 if sport else float(stats.health)
		_check(is_equal_approx(row.health, hp) and (not driver.is_player or is_equal_approx(driver.car.max_speed, speed)),
			"%s uses existing chassis rules" % row.name)
		humans[row.name] = [wire, row.team]
	_check(valid and bots == _size - _humans and humans.size() == _humans, "all AI identities and human seats preserved")
	if _mode == "duos":
		_check(humans.SARA[1] == humans["SARA P2"][1] and humans.SARA[1] != humans.HAMAD[1], "split duo stays together")
	if _coop:
		_check(humans.values().all(func(h): return h[1] == 1), "same team after changing picks")
	print("GARAGE_GRID ", _case, " ", JSON.stringify(humans), " bots=", bots)


func _capture() -> void:
	# Let the current driver finish speaking before photographing the whole lobby.
	await create_timer(4.5, true, false, true).timeout
	var tab := InputEventKey.new()
	tab.keycode = KEY_TAB
	tab.pressed = true
	for path in [_shot, _shot.get_basename() + "-field.png"]:
		await process_frame
		RenderingServer.force_draw(false)
		await process_frame
		RenderingServer.force_draw(false)
		var image := root.get_texture().get_image()
		_check(image != null and image.save_png(path) == OK, "lobby capture " + path)
		_check(_lobby.handle(tab), "switch between Garage and full roster")

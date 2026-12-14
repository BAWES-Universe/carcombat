extends SceneTree
## godot --headless --fixed-fps 60 -s tools/driver_radio_test.gd -- --audio-test
## Real mode, seat and rack signals with an explicit match clock. No DB, physics,
## settings-file writes, or recording hardware required.
const RADIO := preload("res://scripts/audio/driver_radio.gd")
const INVITED := preload("res://scripts/game/challengers.gd")
var failed := 0
var heard := []


class Room extends NetSession:
	var result := CarcombatGameMatch.new()

	func game_match():
		return result


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed += 1
	print("PASS " if ok else "FAIL ", label)


func _cast(game, id: String) -> Combatant:
	var car := RigidBody3D.new()
	car.set_meta("visual_variant", id)
	var c := Combatant.new()
	c.car = car
	c.is_player = true
	game.add_child(car)
	car.add_child(c)
	game.combatants.append(c)
	return c


func _listen(game) -> RADIO:
	var radio := RADIO.new(game)
	radio.spoke.connect(func(id, cue, seat, _duration): heard.append([id, cue, seat]))
	root.add_child(radio)
	heard.clear()
	return radio


func _advance(radio: RADIO, seconds := 5.0) -> void:
	radio._game.flow.tick(seconds)
	if radio.is_processing():
		radio._process(seconds)


func _gallery(radio: RADIO, page: Control) -> void:
	var tested := 0
	var voices := {}
	for n in CarRoster.ORDER.size() + INVITED.SHEET.size():
		var id: String = CarRoster.ORDER[n] if n < CarRoster.ORDER.size() else INVITED.id(n + 1)
		var line := radio._line(id, "skill")
		var file := "drivers/%s_skill" % id
		var stream := AudioDirector.load_stream(file)
		if not stream or line.is_empty() or stream.get_length() < 0.35 or stream.get_length() > 2.4:
			_check(false, "missing or unsuitable radio cut for " + id)
			continue
		voices[stream.resource_path] = true
		if AudioDirector.playback_enabled():
			_check(RADIO.preview_signature(page, id), "preview accepts " + id)
			_advance(radio, 0.08)
			if radio._voice.playing and radio._voice.stream == stream and not radio._ribbon.visible \
					and radio._current.get("text") == line and heard.back() == [id, "skill", -1]:
				tested += 1
	_check(voices.size() == 32, "each of 32 invitation cards has its own signature recording")
	if AudioDirector.playback_enabled():
		_check(tested == 32, "all 32 auditions reach the mixer with one caption owner")
		RADIO.preview(page, "")
		_check(not radio._voice.playing and radio._pending.is_empty(), "cursor change cuts the old audition")
		RADIO.preview_signature(page, "amal")
		page.hide()
		_advance(radio, 0.1)
		_check(not radio.is_processing() and heard.size() == 32, "hidden gallery cancels the pending line")
		page.show()
	_check(not RADIO.preview_signature(page, "../drivers/hero"), "unknown radio identity rejected")
	UserSettings.driver_voices = false
	_check(not RADIO.preview_signature(page, "amal"), "voice option silences gallery")
	UserSettings.driver_voices = true
	heard.clear()


func _run() -> void:
	UITheme.apply(root)
	var mixer := AudioDirector.new()
	root.add_child(mixer)
	var game = GameMode.create("clash")
	var p1 := _cast(game, "hero")
	var p2 := _cast(game, "raider")
	var bot := _cast(game, "toxic")
	bot.is_player = false
	game.seats.append_array([p1, p2])
	game.player = p1
	var rack := SpecialWeapons.new()
	rack.name = "Specials"
	rack.combat = p2
	p2.car.add_child(rack)
	rack.equip_signature("raider")
	var radio := _listen(game)
	var page := Control.new()
	root.add_child(page)
	var n := 0
	var available := 0
	for id in CarRoster.ORDER:
		for cue in ["pick", "start", "skill", "ko", "win"]:
			var line := radio._line(id, cue)
			if not line.is_empty():
				n += 1
			var take := AudioDirector.load_stream("drivers/%s_%s" % [id, cue])
			if take and take.get_length() > 0:
				available += 1
	_check(n == 30, "all six performances have all five translations")
	_check(available == 30, "complete six-driver voice set (%d recordings)" % available)
	_gallery(radio, page)
	var music := AudioServer.get_bus_index("Music")
	var music_db := AudioServer.get_bus_volume_db(music)
	RADIO.preview(page, "desert")
	_advance(radio, 0.18)
	RADIO.preview(page, "police")
	_advance(radio, 0.18)
	_check(heard.is_empty(), "skipping over a card cancels its performance")
	_advance(radio, 0.18)
	_check(heard == [["police", "pick", -1]] and radio._ribbon.visible, "only the settled driver speaks")
	var asset := AudioDirector.load_stream("drivers/police_pick")
	if asset and mixer._enabled:
		_check(radio._voice.playing and radio._voice.bus == &"SFX" and mixer._radio_active, "real stream on SFX with score ducking")
		mixer._process(0.12)
		_check(mixer._radio_duck == 5.0, "score dips under speech")
	else:
		_check(not mixer._radio_active, "silent captions leave score untouched")
	page.hide()
	_advance(radio, 0.1)
	_check(not radio.is_processing() and not mixer._radio_active and not radio._voice.playing,
		"closing preview releases voice and mix")
	if mixer._enabled:
		mixer._process(0.5)
		_check(mixer._radio_duck == 0.0, "score recovers smoothly")
	page.show()
	UserSettings.driver_voices = false
	RADIO.preview(page, "toxic", 1)
	_advance(radio, 0.4)
	_check(not radio._voice.playing and heard.back() == ["toxic", "pick", 1], "muted P2 preview has a readable caption")
	UserSettings.driver_captions = false
	RADIO.preview(page, "hero")
	_advance(radio, 0.4)
	_check(not radio.is_processing() and heard.size() == 2, "both settings off")
	UserSettings.driver_captions = true
	game.flow.go(MatchState.LIVE)
	_advance(radio, 0.6)
	_check(heard.back() == ["hero", "start", 0], "P1 spawn introduction")
	_advance(radio)
	p1.respawned.emit(p1)
	p1.died.emit(p1, bot, "MG")
	p1.died.emit(p1, p1, "MG")
	rack.fired.emit("homing")
	_check(not radio.is_processing(), "respawns, generic bots, self KOs and ordinary weapons stay quiet")
	p1.died.emit(p1, p2, "MG")
	_advance(radio, 0.3)
	_check(heard.back() == ["raider", "ko", 1], "confirmed P2 KO")
	_advance(radio)
	p1.died.emit(p1, p2, "MG")
	_check(not radio.is_processing(), "repeated KO suppressed")
	_advance(radio, 20.0)
	p1.died.emit(p1, p2, "special")
	rack.fired.emit("special")
	_advance(radio, 0.1)
	_check(heard.back() == ["raider", "skill", 1], "successful signature wins its own KO race")
	_advance(radio, 20.0)
	var stage := Node.new()
	root.add_child(stage)
	stage.add_to_group(&"signature_stages")
	var spoken := heard.size()
	radio.signature_call(bot, "toxic", 12.0, 3)
	rack.fired.emit("special")
	_advance(radio, 0.1)
	_check(not radio._ribbon.visible and heard.size() == spoken,
		"captions-only cast card replaces the radio ribbon and suppresses a duplicate")
	stage.free()
	game.flow.go(MatchState.RESULTS)
	game.winner = p2
	await process_frame
	_advance(radio, 0.6)
	_check(heard.back() == ["raider", "win", 1], "P2 winner assigned after state transition")
	game.flow.go(MatchState.COUNTDOWN)
	_check(not radio._ribbon.visible, "rematch never carries stale results")
	game.options.tour = 0
	bot.display_name = "NOOR"
	game.flow.go(MatchState.LIVE)
	_advance(radio, 4.9)
	_check(radio._current.is_empty(), "story opener leaves rival quip clear")
	_advance(radio, 0.3)
	_check(heard.back() == ["hero", "start", 0], "local answer follows the scripted message")
	_advance(radio)
	p1.died.emit(p1, bot, "MG")
	_advance(radio, 0.4)
	_check(heard.back() == ["toxic", "ko", -1], "identified rival can taunt a human opponent")
	game.flow.go(MatchState.RESULTS)
	game.winner = null
	await process_frame
	_check(not radio.is_processing(), "no victory line on a draw")
	game.main = Node3D.new()
	game.add_child(game.main)
	var logbook := preload("res://scripts/game/intermission.gd").new(game)
	game.main.add_child(logbook)
	logbook.receipt = {"cup": true}
	game.options.tour = 2
	game.flow.go(MatchState.LIVE)
	game.flow.go(MatchState.RESULTS)
	game.winner = bot
	await process_frame
	_advance(radio, 0.6)
	_check(heard.back() == ["hero", "win", 0], "cup victory takes precedence over the final stage winner")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(music), music_db), "player's music level preserved")
	page.free()
	radio.free()
	game.free()
	await _network()
	await preload("res://scripts/audio/audio_shutdown.gd").release(self, mixer)
	print("DRIVER_RADIO_DONE fails=", failed)
	quit(failed)


func _network() -> void:
	var game := OnlineMode.new()
	var session := Room.new()
	game.add_child(session)
	game.session = session
	session.mp_id = 7
	game.player = _cast(game, "hero")
	game.player.team = 1
	var radio := _listen(game)
	game.flow.go(MatchState.LIVE)
	_advance(radio)
	_check(heard.is_empty(), "online seat without a server car cannot borrow the local paint")
	game.player.set_meta("net_car", "armor")
	session.resyncing = true
	var row := {"victim_mp": 2, "killer_mp": Option.some(7)}
	session.kill_row.emit(row)
	session.resyncing = false
	session.kill_row.emit({"victim_mp": 7, "killer_mp": Option.some(2)})
	_check(not radio.is_processing(), "no resync or remote chatter")
	session.kill_row.emit(row)
	_advance(radio, 0.3)
	_check(heard == [["scrap", "ko", 0]], "authoritative local KO uses mapped chassis")
	_advance(radio)
	var guest := _cast(game, "hero")
	guest.is_player = false
	guest.set_meta("bot_driver", "hero")
	INVITED.enroll(guest, "amal")
	guest.display_name = "BADER"
	UserSettings.driver_voices = true
	if AudioDirector.playback_enabled():
		_check(radio.signature_call(guest, "hero", 16.0, 3)
			and heard.back() == ["amal", "skill", -1] and not radio._ribbon.visible,
			"network invitation selects Amal's voice despite another callsign and kit")
		_check(not radio.signature_call(game.player, "scrap", 0.0, 2) and radio._current.id == "amal",
			"local non-threat cannot interrupt a rival warning")
		_advance(radio)
		_check(not radio.signature_call(guest, "unknown", 0.0, 3), "unknown kit cannot speak")
		guest.set_meta("challenger", "../drivers/hero")
		_check(not radio.signature_call(guest, "hero", 0.0, 3), "malformed seat cannot request arbitrary audio")
	game.player.set_meta("net_car", "police_night")
	_check(radio._driver(game.player) == "police", "Bader keeps his voice with Night paint on the armor chassis")
	game.player.set_meta("net_car", "unknown_night")
	_check(radio._driver(game.player).is_empty(), "unknown online driver never borrows another voice")
	game.player.set_meta("net_car", "armor")
	game.flow.go(MatchState.RESULTS)
	session.result.winner_team = Option.some(1)
	session.result.winner_mp = Option.none()
	await process_frame
	_advance(radio, 0.6)
	_check(heard.back() == ["scrap", "win", 0], "authoritative team win")
	radio.free()
	game.free()

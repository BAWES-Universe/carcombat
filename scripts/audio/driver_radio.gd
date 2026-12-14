extends CanvasLayer

## One receiver shared by the couch. Trigger from confirmed gameplay events, never
## from the fire button, speculative damage or the paint on a generic bot.
signal spoke(id: String, cue: String, seat: int, duration: float)

const PICK_DELAY := 0.32
const COOLDOWN := {"skill": 12.0, "ko": 18.0}
const PRIORITY := {"start": 0, "ko": 1, "skill": 2, "win": 3}
const D := preload("res://scripts/ui/ui_theme.gd")
const FACE := preload("res://scripts/ui/driver_faces.gd")
const TEXT := preload("res://scripts/audio/driver_lines.gd")
const INVITED := preload("res://scripts/game/challengers.gd")

var _game
var _voice := AudioStreamPlayer.new()
var _ribbon := Control.new()
var _menu: Node
var _pending := {}
var _current := {}
var _last := {}
var _delay := 0.0
var _remaining := 0.0
var _ducking := false


func _init(game) -> void:
	_game = game
	name = "DriverRadio"


func _ready() -> void:
	set_process(false)
	add_to_group(&"driver_radio")
	layer = 7
	_voice.bus = &"SFX"
	add_child(_voice)
	_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ribbon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ribbon.draw.connect(_draw_caption)
	_ribbon.hide()
	add_child(_ribbon)
	_game.flow.changed.connect(_phase)
	if _game is OnlineMode and _game.session:
		_game.session.kill_row.connect(_online_kill)
	_phase(-1, _game.state)


func _exit_tree() -> void:
	_silence()


## The page is the lifetime of a preview. Scrubbing over cards never builds a queue.
static func preview(page: Node, id: String, seat := -1) -> void:
	if not is_instance_valid(page) or not page.is_inside_tree():
		return
	var radio = page.get_tree().get_first_node_in_group(&"driver_radio")
	if radio and radio._game.state == MatchState.LOBBY:
		radio._select(page, id, seat)


## Replay the selected voice on demand. The gallery paints its own subtitles.
static func preview_signature(page: Node, id: String) -> bool:
	if not is_instance_valid(page) or not page.is_inside_tree() or not _audible():
		return false
	if id not in CarRoster.ORDER and not INVITED.guest(id):
		return false
	var radio = page.get_tree().get_first_node_in_group(&"driver_radio")
	if not radio or radio._game.state != MatchState.LOBBY:
		return false
	radio._silence()
	radio._menu = page
	radio._pending = {"id": id, "cue": "skill", "seat": -1, "preview": true}
	radio._delay = 0.05
	radio.set_process(true)
	return true


static func _audible() -> bool:
	return UserSettings.driver_voices and UserSettings.volumes.sfx > 0 \
		and UserSettings.volumes.master > 0 and AudioDirector.playback_enabled()


func _select(page: Node, id: String, seat: int) -> void:
	var held := _pending if not _pending.is_empty() else _current
	if _menu == page and held.get("id") == id and held.get("seat") == seat:
		return
	_silence()
	if id in CarRoster.ORDER:
		_menu = page
		_pending = {"id": id, "cue": "pick", "seat": seat}
		_delay = PICK_DELAY
		set_process(true)


func _phase(_from: int, to: int) -> void:
	_silence()
	_last.clear()
	# Offline Rush and Heatball do not use combatants.
	if not _game.player is Combatant or _game.options.get("drills", false):
		return
	if to == MatchState.LIVE:
		# At this point the garage has applied the chosen variant. A rematch
		# reuses the same combatants. Never attach twice, or speak on respawn.
		if not _game is OnlineMode:
			for c in _game.combatants:
				if not c.died.is_connected(_died):
					c.died.connect(_died)
				var rack := c.car.get_node_or_null("Specials") as SpecialWeapons
				if rack and rack.signature and not rack.fired.is_connected(_fired.bind(rack)):
					rack.fired.connect(_fired.bind(rack))
		# Night Shift's rival already has the first five seconds of the grid.
		_offer(_game.player, "start", 5.1 if _story() else 0.45)
	elif to == MatchState.RESULTS:
		# Some modes set the winner (or resolve a draw) after flow.go().
		_results.call_deferred()


func _results() -> void:
	if not is_inside_tree() or not is_instance_valid(_game) or _game.state != MatchState.RESULTS:
		return
	if _game is OnlineMode:
		# Local standings are provisional. Only the final server row counts.
		var row = _game.session.game_match()
		if row:
			for seat in _game.seats if _game.couch_session else [_game.player]:
				var link: NetSession = _game._link_for(seat)
				if (row.winner_mp.is_some() and int(row.winner_mp.unwrap()) == link.mp_id) \
						or (row.winner_team.is_some() and int(row.winner_team.unwrap()) == seat.team):
					_offer(seat, "win", 0.5)
					break
	else:
		# Final Call is scored across three legs. Read the same idempotent
		# receipt as the podium, even if another driver took the last leg.
		var winner = _game.winner
		if _game.options.get("tour") == 2 and _game.main:
			var logbook = _game.main.get_node_or_null("Intermission")
			if logbook and logbook.finish().get("cup", false):
				winner = _game.player
		_offer(winner, "win", 0.5)


func _online_kill(row) -> void:
	if _game.state != MatchState.LIVE or _game.session.resyncing:
		return
	if not row.killer_mp.is_some():
		return
	var killer := int(row.killer_mp.unwrap())
	if killer <= 0 or killer == row.victim_mp:
		return
	var who = _game._local_driver(killer)
	if who:
		_offer(who, "ko", 0.25)
		return
	var victim = _game._local_driver(row.victim_mp)
	var rival = _game.remotes.get(killer)
	# Only a server-identified rival can answer a local KO. Other online
	# players never get a scripted voice, even if they share a driver's name.
	if victim and rival and rival.has_meta("bot_driver"):
		_offer(rival, "ko", 0.25, _seat(victim))


func _died(victim, killer, _weapon: String) -> void:
	if _game.state != MatchState.LIVE or victim == killer or not is_instance_valid(killer):
		return
	if (killer.is_player or victim.is_player) and not Combatant.allied(victim, killer):
		_offer(killer, "ko", 0.25)


func _fired(kind: String, rack: SpecialWeapons) -> void:
	# A staged cast has its own card, even in captions-only mode.
	if kind == "special" and _game.state == MatchState.LIVE and rack.signature:
		if get_tree().has_group(&"signature_stages"):
			return
		if rack.signature.variant == _driver(rack.combat):
			_offer(rack.combat, "skill", 0.04)


## Cast identity comes from the confirmed roster variant, never a user
## name or client-supplied line. The viewport owns all cast captions.
## Drop simultaneous background voices instead of queuing stale warnings.
func signature_call(driver: Combatant, variant: String, distance: float, priority: int) -> bool:
	if _game.state != MatchState.LIVE or variant not in CarRoster.ORDER:
		return false
	# Gameplay remains bound to the kit. Only a known invitation can change
	# the voice heard over the radio. Do not build paths from display names.
	var id := str(driver.get_meta("challenger", variant))
	if id != variant and not INVITED.guest(id):
		return false
	if _current.get("cast", false) and _voice.playing and priority <= _current.rank:
		return false
	_silence()
	_last.gap = _game.flow.time_in_state + 2.1
	if not _audible():
		return false
	_pending = {"id": id, "cue": "skill", "seat": _seat(driver), "rank": priority,
		"driver": driver, "cast": true, "level": 1.0 - 12.0 * smoothstep(12.0, 90.0, distance)}
	set_process(true)
	_play()
	return _voice.playing


func _seat(c: Combatant) -> int:
	if c == _game.player:
		return 0
	return _game.seats.find(c) if _split() else -1


func _split() -> bool:
	# The roster owns the voice. It exists before camera setup and stays
	# assigned when a seat starts watching another driver.
	var seats = _game.get("seats")
	return seats is Array and seats.size() == 2 and seats[1] is Combatant


func _story() -> bool:
	return _game.options.get("night_duel", false) or _game.options.get("tour") is int


func _driver(c: Combatant) -> String:
	if not is_instance_valid(c) or not is_instance_valid(c.car) or c.has_meta("challenger"):
		return ""
	if _game is OnlineMode:
		if _seat(c) < 0:
			return c.get_meta("bot_driver", "")
		var token := str(c.get_meta("net_car", ""))
		return CarRoster.from_wire(token) if CarRoster.valid_wire(token) else ""
	var id := str(c.car.get_meta("visual_variant", ""))
	if id not in CarRoster.ORDER:
		return ""
	if _seat(c) >= 0:
		return id
	if _story() and c.display_name == CarRoster.info(id).driver:
		return id
	return ""


func _offer(c: Combatant, cue: String, wait: float, listener := -1) -> void:
	if not UserSettings.driver_voices and not UserSettings.driver_captions:
		return
	var id := _driver(c)
	if id.is_empty() or not _current.is_empty():
		return
	var seat := _seat(c)
	# Local actions win ties. A signature can score a KO synchronously
	# before its fired signal arrives, so arbitrate before playing either.
	var rank: int = PRIORITY[cue] + (4 if seat >= 0 else 0)
	if not _pending.is_empty() and rank <= _pending.rank:
		return
	var clock: float = _game.flow.time_in_state
	if clock < _last.get("gap", 0.0) or clock < _last.get(id + cue, 0.0):
		return
	_pending = {"id": id, "cue": cue, "seat": seat, "listener": listener, "rank": rank, "driver": c}
	_delay = wait
	set_process(true)


func _valid(event: Dictionary) -> bool:
	if event.get("cast", false):
		return _game.state == MatchState.LIVE
	if event.cue == "pick" or event.get("preview", false):
		if not is_instance_valid(_menu) or not _menu.is_inside_tree() or _menu.is_queued_for_deletion():
			return false
		if _menu is CanvasItem:
			return _menu.is_visible_in_tree()
		return _menu.visible if _menu is CanvasLayer else true
	var c = event.driver
	return is_instance_valid(c) and (event.cue == "win" or c.alive) and _driver(c) == event.id


func _process(delta: float) -> void:
	if not _pending.is_empty():
		_delay -= delta
		if _delay <= 0:
			_play()
		return
	if not _valid(_current):
		_silence()
		return
	_remaining -= delta
	if _remaining <= 0:
		_silence()
		return
	if not UserSettings.driver_voices:
		_voice.stop()
	if _ducking and not _voice.playing:
		AudioDirector.radio_active(false)
		_ducking = false
	_ribbon.visible = _show_caption()
	_ribbon.modulate.a = minf(1, _remaining / 0.16)


func _play() -> void:
	_current = _pending
	_pending = {}
	if not _valid(_current):
		_silence()
		return
	var id: String = _current.id
	var cue: String = _current.cue
	var text := _line(id, cue)
	_current.text = text
	_remaining = maxf(2.1, text.length() / 17.0)
	var previewing: bool = _current.get("preview", false)
	if _audible():
		_voice.stream = AudioDirector.load_stream("drivers/%s_%s" % [id, cue])
		if _voice.stream:
			_voice.volume_db = _current.get("level", 0.0)
			var duration := _voice.stream.get_length()
			_remaining = duration if previewing else maxf(_remaining, duration + 0.24)
			_voice.play()
			_ducking = true
			AudioDirector.radio_active(true)
	if not _voice.playing and (previewing or text.is_empty() or not UserSettings.driver_captions):
		_silence()
		return
	if cue != "pick" and not previewing:
		_last[id + cue] = _game.flow.time_in_state + COOLDOWN.get(cue, 0.0)
		_last.gap = _game.flow.time_in_state + _remaining + 1.0
	layer = 24 if cue == "pick" else 7
	_ribbon.modulate.a = 1
	_ribbon.visible = _show_caption()
	_ribbon.queue_redraw()
	spoke.emit(id, cue, _current.seat, _remaining)


func _silence() -> void:
	_voice.stop()
	if _ducking:
		AudioDirector.radio_active(false)
		_ducking = false
	_ribbon.hide()
	_pending = {}
	_current = {}
	_menu = null
	set_process(false)


func _line(id: String, cue: String) -> String:
	if cue == "skill" and INVITED.guest(id):
		return INVITED.info(id).line
	return TEXT.LINES.get(id, {}).get(cue, "")


func _show_caption() -> bool:
	if _current.get("cast", false) or _current.get("preview", false):
		return false
	# The full cast sheet typesets the same line next to the selected face.
	if _current.cue == "pick" and ((_menu is CarSelect and _menu._roll_call) or _menu.get("lineup") == true):
		return false
	return UserSettings.driver_captions and not _current.text.is_empty()


func _draw_caption() -> void:
	if _current.is_empty():
		return
	var k := minf(_ribbon.size.x / 1280, _ribbon.size.y / 720)
	if k <= 0:
		return
	var vp := _ribbon.size / k
	var id: String = _current.id
	var bio := CarRoster.info(id)
	var accent: Color = bio.accent
	var title: String = bio.driver
	var p := Vector2(28, 170)
	var split := _split()
	var couch_pick: bool = _current.cue == "pick" and _current.seat >= 0
	if (split or couch_pick) and _current.seat >= 0:
		title = "P%d    /    %s" % [_current.seat + 1, title]
	if _current.cue == "pick" and _menu is CarSelect:
		# Replace only the current driver's biography while they speak.
		# Leave the other player, readiness, carousel and roll call visible.
		var bay: CarSelect = _menu
		var origin := Vector2(26 + 640 * maxi(0, _current.seat), 337) if bay.split else Vector2(782, 243 if bay.online else 294)
		var width := 586 if bay.split else 457
		_ribbon.draw_set_transform(origin * k, 0, Vector2.ONE * k)
		D.plate(_ribbon, Rect2(0, 0, width, 51), D.INK, 4)
		_ribbon.draw_rect(Rect2(0, 3, 4, 44), accent)
		var quote := "“%s”" % _current.text
		var single := ThemeDB.fallback_font.get_string_size(quote, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x <= width - 28
		_ribbon.draw_multiline_string(ThemeDB.fallback_font, Vector2(14, 33 if single else 20), quote, HORIZONTAL_ALIGNMENT_LEFT, width - 28, 18, 2, D.IVORY)
		return
	if _current.cue == "pick":
		p = vp * 0.5 + Vector2(-127, 105)
	elif _current.cue == "win":
		# Leave the central champion cutout and the podium plates unobstructed.
		p = Vector2(vp.x - 403, 11)
	elif split:
		p.y = 98 + vp.y * 0.5 * maxi(0, maxi(_current.seat, _current.get("listener", -1)))
	elif _story():
		p.y = 273 # Leave the scripted rival transmission visible above.
	_ribbon.draw_set_transform(p * k, 0, Vector2.ONE * k)
	# The podium and solo pick screens already show a full-size portrait.
	# A shorter strip keeps the wheels, map name and roster unobstructed.
	if _current.cue in ["pick", "win"]:
		var quote := "“%s”" % _current.text
		var width := ThemeDB.fallback_font.get_string_size(quote, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		D.plate(_ribbon, Rect2(0, 0, 375, 63), Color(D.INK, 0.94), 12)
		_ribbon.draw_rect(Rect2(0, 0, 4, 63), accent)
		if _current.cue == "win":
			D.type(_ribbon, Vector2(18, 23), title, 20, accent, true)
			D.type(_ribbon, Vector2(18, 48), quote, 19, D.IVORY)
		else:
			D.slashes(_ribbon, Vector2(25, 22), 19, 3, accent)
			_ribbon.draw_multiline_string(ThemeDB.fallback_font, Vector2(63, 38 if width <= 300 else 26),
				quote, HORIZONTAL_ALIGNMENT_LEFT, 300, 19, 2, D.IVORY)
		return
	D.plate(_ribbon, Rect2(0, 0, 375, 87), Color(D.INK, 0.94), 12)
	FACE.badge(_ribbon, id, Rect2(7, 5, 77, 77))
	_ribbon.draw_rect(Rect2(0, 0, 4, 87), accent)
	D.type(_ribbon, Vector2(95, 26), title, 21, accent, true)
	D.slashes(_ribbon, Vector2(328, 14), 12, 5, accent)
	var baseline := 51 if ThemeDB.fallback_font.get_string_size(_current.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x > 266 else 59
	_ribbon.draw_multiline_string(ThemeDB.fallback_font, Vector2(95, baseline), _current.text,
		HORIZONTAL_ALIGNMENT_LEFT, 266, 19, 2, D.IVORY)

extends CanvasLayer

## A personal scorecard between online rounds. Draws only at the podium.
## A host can pick another compatible venue before starting a rematch.
const D := preload("res://scripts/ui/ui_theme.gd")
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
const R := preload("res://scripts/ui/race_instruments.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
const CHIP := Rect2(38, 26, 264, 68)
const BACK := Rect2(58, 624, 232, 52)
const PLAY := Rect2(916, 624, 304, 52)
const PREV := Rect2(792, 446, 54, 58)
const NEXT := Rect2(1153, 446, 54, 58)
const PG_UP := Rect2(589, 107, 55, 41)
const PG_DOWN := Rect2(694, 107, 55, 41)
const PER_PAGE := 8

var next_arena := ""
var opened := false
var _game
var _session: NetSession
var _canvas := Control.new()
var _rows := []
var _venues := []
var _host := false
var _thumbnails := {}
var _pad := false
var _page := 0
var _mine := 0
var _clock := 0.0


func _init(game) -> void:
	_game = game
	_session = game.session
	layer = 22
	set_process_input(false)
	set_process(false)
	hide()


func _ready() -> void:
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw)
	_canvas.resized.connect(_canvas.queue_redraw)
	_game.flow.changed.connect(_phase_changed)


func _phase_changed(_from: int, to: int) -> void:
	if to == GameMode.ENDED:
		# Wait for all rows of the final transaction, including the last KO.
		_present.call_deferred()
	else:
		set_process_input(false)
		set_process(false)
		hide()


func _present() -> void:
	if not is_inside_tree() or _game.state != GameMode.ENDED or _session.error_message != "":
		return
	_session.record_series()
	var room: CarcombatGameMatch = _session.game_match()
	if not room or not _session.series.includes(room.id):
		return
	_host = room.host == _session.identity
	_venues = _session.series.venues(room.mode_id)
	_rows = _session.series.standings(_session.identity)
	_mine = _session.series.wins_for(_session.identity)
	next_arena = _session.arena_id
	_page = 0
	opened = false
	_clock = 0
	set_process(true)
	set_process_input(true)
	show()
	_canvas.queue_redraw()


func _process(delta: float) -> void:
	if _clock < 0.2:
		_clock += delta
		_canvas.modulate.a = 1.0 if UserSettings.reduced_motion else clampf(_clock * 5, 0, 1)
	if D.using_pad() != _pad:
		_pad = not _pad
		_canvas.queue_redraw()


func _scale() -> float:
	return minf(_canvas.size.x / 1280, _canvas.size.y / 720)


func _origin() -> Vector2:
	return (_canvas.size - Vector2(1280, 720) * _scale()) * 0.5


func _pages() -> int:
	return maxi(1, ceili(_rows.size() / float(PER_PAGE)))


func _rotate(delta: int) -> void:
	if not _host or _venues.size() < 2:
		return
	var index := _venues.find(MapRegistry.get_def(next_arena))
	next_arena = _venues[posmod(index + delta, _venues.size())].id


func _input(event: InputEvent) -> void:
	if not visible or event.is_echo() or not event.is_pressed() or _game.state != GameMode.ENDED:
		return
	var menu := get_node_or_null("../../MatchMenu")
	if menu and menu.visible:
		return
	D.PADS.observe(event)
	var key: int = event.physical_keycode if event is InputEventKey else 0
	var button: int = event.button_index if event is InputEventJoypadButton else -1
	var point := Vector2.INF
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and _scale() > 0:
		point = (event.position - _origin()) / _scale()
	if key == KEY_TAB or button == JOY_BUTTON_Y or (not opened and CHIP.has_point(point)):
		opened = not opened
	elif not opened:
		return
	elif event.is_action_pressed("ui_cancel") or BACK.has_point(point):
		opened = false
	elif event.is_action_pressed("ui_accept") or PLAY.has_point(point):
		_game.start_round()
	elif key in [KEY_LEFT, KEY_A] or button == JOY_BUTTON_DPAD_LEFT or PREV.has_point(point):
		_rotate(-1)
	elif key in [KEY_RIGHT, KEY_D] or button == JOY_BUTTON_DPAD_RIGHT or NEXT.has_point(point):
		_rotate(1)
	elif key in [KEY_UP, KEY_W] or button == JOY_BUTTON_DPAD_UP or PG_UP.has_point(point):
		_page = posmod(_page - 1, _pages())
	elif key in [KEY_DOWN, KEY_S] or button == JOY_BUTTON_DPAD_DOWN or PG_DOWN.has_point(point):
		_page = (_page + 1) % _pages()
	elif event is InputEventJoypadMotion:
		# Keep the standings behind this card from paging on stick motion.
		if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
			get_viewport().set_input_as_handled()
		return
	elif not event is InputEventMouseButton:
		return
	_canvas.queue_redraw()
	get_viewport().set_input_as_handled()


func _pearls(p: Vector2, wins: int, radius: float) -> void:
	for i in _session.series.TARGET:
		var at := p + Vector2(i * 30, 0)
		_canvas.draw_circle(at, radius, D.GOLD if i < wins else Color("384b5e"), true, -1, true)
		if i < wins:
			_canvas.draw_circle(at - Vector2.ONE * radius * 0.31, radius * 0.31, D.IVORY, true, -1, true)


func _draw() -> void:
	if not visible or _rows.is_empty():
		return
	var ci := _canvas
	var pad := D.using_pad()
	_pad = pad
	ci.draw_set_transform(_origin(), 0, Vector2.ONE * _scale())
	var complete := _session.series.complete
	if not opened:
		D.plate(ci, CHIP, D.GOLD if complete else D.ICE)
		D.plate(ci, CHIP.grow(-2), D.INK)
		D.prompt(ci, Vector2(54, 47), "Y" if pad else "TAB", "DIWANIYA", D.GOLD)
		_pearls(Vector2(210, 47), _mine, 8)
		var caption := "SERIES OVER" if complete else "ROUND %02d" % _session.series.rounds
		D.type(ci, Vector2(55, 81), caption + ("    /    PICK MAP" if _host and _venues.size() > 1 else "    /    SCORES"), 15, D.IVORY)
		return
	ci.draw_rect(Rect2(-_origin() / _scale(), ci.size / _scale()), Color("070f1cf9"))
	D.slashes(ci, Vector2(69, 34), 32, 3, D.HOT)
	D.type(ci, Vector2(116, 69), "DIWANIYA", 51, D.IVORY, true)
	D.type(ci, Vector2(365, 65), "ROUND  %02d" % _session.series.rounds, 25, D.ICE, true)
	R.label(ci, Vector2(1000, 52), "FIRST TO THREE WINS", 28, D.GOLD)
	# A geometric woven strip separates the title and the scorecard.
	for i in 49:
		var c := Vector2(64 + 24 * i, 92)
		ci.draw_colored_polygon([c + Vector2(-12, 0), c + Vector2(0, -5),
			c + Vector2(12, 0), c + Vector2(0, 5)], D.HOT if i % 4 else D.GOLD)
		ci.draw_line(c - Vector2(3, 0), c + Vector2(3, 0), D.INK, 2)
	D.type(ci, Vector2(62, 136), "YOUR REMATCHES", 23, D.IVORY, true)
	if _pages() > 1:
		D.plate(ci, PG_UP, Color("28394c"))
		D.plate(ci, PG_DOWN, Color("28394c"))
		for sign_y in [-1, 1]:
			var p := PG_UP.get_center() if sign_y < 0 else PG_DOWN.get_center()
			ci.draw_polyline([p + Vector2(-8, -sign_y * 3), p + Vector2(0, sign_y * 4),
				p + Vector2(8, -sign_y * 3)], D.IVORY, 3, true)
		R.label(ci, Vector2(669, 127), "%d/%d" % [_page + 1, _pages()], 18, D.IVORY)
	for pair in [[82, "POS"], [225, "DRIVER"], [441, "RUNS"], [556, "KOs"], [666, "WINS"]]:
		D.type(ci, Vector2(pair[0], 175), pair[1], 15, D.SOFT)
	for i in mini(PER_PAGE, _rows.size() - _page * PER_PAGE):
		var index := _page * PER_PAGE + i
		_row(index, _rows[index], 211 + i * 51)
	if _rows.size() <= 3:
		_postcards()
	if _rows.size() <= 6:
		_leaders(complete)
	_destination(pad)
	ci.draw_rect(Rect2(58, 609, 1162, 2), Color(D.IVORY, 0.25))
	D.plate(ci, BACK, Color("28394c"))
	D.prompt(ci, Vector2(80, 650), "B" if pad else "TAB", "PODIUM")
	D.type(ci, Vector2(328, 655), "Scores start when you join. Leaving resets your card.", 16, D.SOFT)
	D.plate(ci, PLAY, Color("694019") if _host else Color("183c52"))
	D.prompt(ci, Vector2(945, 650), "A" if pad else "ENTER",
		("NEW SERIES" if complete else "REMATCH") if _host else "FOLLOW HOST", D.GOLD)


func _row(index: int, row: Dictionary, y: int) -> void:
	var ci := _canvas
	var champ: bool = row.wins == _session.series.TARGET
	var col := D.GOLD if champ else D.ICE if row.mine else D.IVORY
	D.plate(ci, Rect2(58, y - 23, 690, 46), Color("4b341d") if champ else Color("194354") if row.mine else Color("172635"), 6)
	R.label(ci, Vector2(97, y), "%02d" % [index + 1], 22, col)
	if OnlineLobby.CARS.has(row.car):
		FACES.badge(ci, OnlineLobby.stats(row.car).look, Rect2(133, y - 20, 40, 40))
	ci.draw_string(HudIcons.display_font(), Vector2(186, y + 8), str(row.name).to_upper().left(14),
		HORIZONTAL_ALIGNMENT_LEFT, 160, 22, col)
	if row.mine:
		D.type(ci, Vector2(354, y + 5), "YOU", 13, col)
	if champ or row.won:
		HudIcons.draw(ci, "crown", Vector2(414, y), 11, D.GOLD)
	R.label(ci, Vector2(464, y), str(row.played), 21, D.SOFT)
	R.label(ci, Vector2(570, y), str(row.kos), 22, col)
	_pearls(Vector2(661, y), row.wins, 9)


func _thumbnail(arena: MapDef) -> Texture2D:
	if not _thumbnails.has(arena.id) and ResourceLoader.exists(arena.thumbnail):
		_thumbnails[arena.id] = load(arena.thumbnail)
	return _thumbnails.get(arena.id)


## A small group has room for the last three finishes and their venues.
func _postcards() -> void:
	var ci := _canvas
	var recent := _session.series.history
	if _rows.size() == 2:
		D.type(ci, Vector2(62, 332), "RECENT FINISHES", 21, D.SOFT, true)
	for i in recent.size():
		var race: Dictionary = recent[i]
		var venue := MapRegistry.get_def(race.map)
		if not venue:
			continue
		var art := _thumbnail(venue)
		var x := 58 + i * 234
		var photo := Rect2(x, 352, 222, 124)
		if art:
			ci.draw_texture_rect(art, photo, false)
		D.fade(ci, photo, Color(D.INK, 0.18), Color(D.INK, 0.94), false)
		D.plate(ci, Rect2(x, 352, 52, 31), D.GOLD)
		R.label(ci, Vector2(x + 26, 367), "%02d" % race.round, 19, D.INK)
		ci.draw_string(HudIcons.display_font(), Vector2(x + 12, 464), venue.display_name.to_upper(),
			HORIZONTAL_ALIGNMENT_LEFT, 200, 20, D.IVORY)
		ci.draw_rect(Rect2(x, 476, 222, 36), Color("203246"))
		if not race.draw:
			HudIcons.draw(ci, "crown", Vector2(x + 20, 493), 11, D.GOLD)
		ci.draw_string(HudIcons.display_font(), Vector2(x + 42, 501), str(race.result).to_upper(),
			HORIZONTAL_ALIGNMENT_LEFT, 169, 20, D.GOLD if not race.draw else D.SOFT)


func _leaders(complete: bool) -> void:
	var ci := _canvas
	var top: int = _rows[0].wins
	if top == 0:
		return
	var names := PackedStringArray()
	for row in _rows:
		if row.wins == top:
			names.append("YOU" if row.mine else str(row.name).to_upper().left(12))
	var title := "SERIES WON" if complete else "MATCH POINT" if top == _session.series.TARGET - 1 else "IN FRONT"
	var accent := D.GOLD if complete else D.ICE
	D.plate(ci, Rect2(58, 531, 690, 64), Color("52371e") if complete else Color("163044"))
	HudIcons.draw(ci, "crown", Vector2(99, 563), 21, accent)
	D.type(ci, Vector2(142, 572), title, 25, accent, true)
	ci.draw_string(HudIcons.display_font(), Vector2(324, 573), "   /   ".join(names),
		HORIZONTAL_ALIGNMENT_LEFT, 408, 29, D.IVORY)


func _destination(pad: bool) -> void:
	var ci := _canvas
	var arena := MapRegistry.get_def(next_arena)
	var art := _thumbnail(arena)
	D.type(ci, Vector2(792, 136), "NEXT ARENA" if _host else "LAST ARENA", 23, D.IVORY, true)
	D.plate(ci, Rect2(780, 151, 440, 444), Color("182a3b"))
	var picture := Rect2(792, 164, 416, 234)
	if art:
		ci.draw_texture_rect(art, picture, false)
	D.fade(ci, picture, Color(D.INK, 0), Color(D.INK, 0.85), false)
	HudIcons.draw(ci, "crown", Vector2(825, 372), 14, D.GOLD)
	var rule := BRIEF.format_storm(next_arena) if _session.mode_id in ["royale", "duos"] else BRIEF.diameter(arena)
	D.type(ci, Vector2(854, 379), rule, 20, D.IVORY, true)
	ci.draw_rect(Rect2(792, 397, 416, 3), D.GOLD)
	var choose := _host and _venues.size() > 1
	if choose:
		for r in [PREV, NEXT]:
			D.plate(ci, r, Color("395165"))
			R.label(ci, r.get_center(), "<" if r == PREV else ">", 34, D.IVORY)
	ci.draw_string(HudIcons.display_font(), Vector2(848, 484), arena.display_name.to_upper(),
		HORIZONTAL_ALIGNMENT_CENTER, 303, 26, D.GOLD)
	if choose:
		D.prompt(ci, Vector2(864, 555), "D-PAD" if pad else "A / D", "CHANGE ARENA", D.ICE)
	else:
		var note := "ONLY ARENA FOR THIS FIELD" if _host else "FOLLOW HOST TO THE NEXT ARENA"
		R.label(ci, Vector2(1000, 554), note, 19, D.ICE)

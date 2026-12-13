extends CanvasLayer
class_name OnlineLobby

## Online pre-match lobby, visual-first (docs/ui-design-brief.md): a solid dark backdrop, one card
## per seated driver with a live 3D portrait of the car they picked, armor / speed bars, and a big
## check (ready) or pulsing ring (not yet). Bottom row: the three car choices as driver tiles with
## bars (click or A / D), and a big check button (click or ENTER) for READY.
## The server owns the stats (rules::car_stats) and starts the countdown when everyone is ready.

signal exit_requested(retry: bool)

## Mirror of server rules::car_stats + the look/emblem used for each choice.
const CARS := {
	"balanced": {"label": "BALANCED", "look": "hero",   "emblem": "flame",  "health": 100.0, "speed": 1.00,
		"accent": Color(1.0, 0.36, 0.1)},
	"speed":    {"label": "SPEED",    "look": "raider", "emblem": "blades", "health": 85.0,  "speed": 1.10,
		"accent": Color(0.95, 0.75, 0.1)},
	"armor":    {"label": "ARMOR",    "look": "scrap",  "emblem": "gear",   "health": 125.0, "speed": 0.92,
		"accent": Color(0.62, 0.8, 0.38)},
}
const ORDER := ["balanced", "speed", "armor"]
const PORTRAIT := Vector2i(320, 200)
# Correspond to the six driving styles in server/carcombat/src/rival_brain.rs.
const TRAITS := {
	"hero": "CLOSE PURSUIT", "raider": "WIDE PASSES", "scrap": "INSIDE LINE",
	"desert": "HIT AND RUN", "police": "LEADER HUNTER", "toxic": "LOOT RUNNER"
}
const SKILLS := ["ROOKIE", "STREET", "ACE"]

const D := preload("res://scripts/ui/ui_theme.gd")
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")

var session: NetSession
var _hub
const SOCIAL_RECT := Rect2(796, 656, 174, 52)
var _big: Font
var _venue: Texture2D
var _cue: AudioStreamPlayer
var _previous_ready := -1
var _previous_total := 0
var _overlay: Control
var _stages := {}        ## mp_id -> CarStage
var _shown := {}         ## mp_id -> variant on its stage
var _tiles: Array = []   ## Rect2 per car tile (for clicks)
var _ready_rect := Rect2()
var _clock := 0.0
var _next_portrait := 0.0
var exiting := false
var _copied_until := 0.0
var _arena_view: Viewport
var _back_rect := Rect2(353, 656, 186, 52)
const COPY_RECT := Rect2(337, 17, 418, 56)
const RETRY_RECT := Rect2(646, 412, 218, 58)
const BACK_RECT := Rect2(417, 412, 218, 58)


static func stats(variant: String) -> Dictionary:
	return CARS.get(variant, CARS["balanced"])


## 1-5 bars from the server stats (3 = balanced).
static func bars(variant: String) -> Dictionary:
	var s := stats(variant)
	return {"armor": clampi(3 + int(round((float(s.health) - 100.0) / 12.5)), 1, 5),
		"speed": clampi(3 + int(round((float(s.speed) - 1.0) / 0.05)), 1, 5)}


func _init(s: NetSession) -> void:
	session = s
	layer = 20


func _ready() -> void:
	_hub = get_node_or_null("/root/SteamHub")
	# The opaque lobby covers the whole arena. Only the separate car
	# portrait viewports need to render 3D until the countdown starts.
	if not get_viewport().disable_3d:
		_arena_view = get_viewport()
		_arena_view.disable_3d = visible
		visibility_changed.connect(func(): _arena_view.disable_3d = visible)
	_big = HudIcons.display_font()
	var bg := ColorRect.new()
	bg.color = Color(0.035, 0.028, 0.022)   # solid: nothing of the title screen shows through
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.draw.connect(_draw)
	_overlay.gui_input.connect(_on_gui)
	add_child(_overlay)


func _exit_tree() -> void:
	if is_instance_valid(_arena_view):
		_arena_view.disable_3d = false


## Choose a car (the server clears ready on a change, like a real lobby).
func pick(variant: String, seat := 0) -> void:
	var target := session if seat == 0 else _guest()
	if target and target.match_id and target.mp_id:
		target.choose_car(variant)
		_sound("cycle", 1.12)


func set_ready(on: bool, seat := 0) -> void:
	# The host may otherwise start a full AI field while P2 is still joining.
	if on and session.couch and not _guest_present():
		return
	var target := session if seat == 0 else _guest()
	if target and target.match_id and target.mp_id:
		target.set_ready(on)


func _guest() -> NetSession:
	return get_parent().couch_session if session.couch and get_parent() is OnlineMode else null


func _pad(seat: int) -> int:
	var mode = get_parent()
	if not mode is OnlineMode or mode.seats.size() < 2:
		return -1
	return mode.seats[seat].car.input_source.device()


func _guest_present() -> bool:
	var guest := _guest()
	if not guest or guest.match_id != session.match_id or not guest.mp_id or guest.resyncing:
		return false
	if session.mode_id == "duos" and not session.duos_paired:
		return false
	var row = me(1)
	return row != null and row.connected


func _seat_notice() -> String:
	if _pad(1) < 0:
		return "CONNECT A CONTROLLER FOR P2"
	if not _guest_present():
		return "JOINING P2"
	return ""


func me(seat := 0):
	var target := session if seat == 0 else _guest()
	return target.player(target.mp_id) if target and target.mp_id else null


func _cycle(seat: int, amount: int) -> void:
	var row = me(seat)
	if row:
		pick(ORDER[posmod(ORDER.find(row.car_variant) + amount, ORDER.size())], seat)


func _toggle(seat: int) -> void:
	var row = me(seat)
	if row and (row.ready or not session.couch or _seat_notice().is_empty()):
		set_ready(not row.ready, seat)


func _local_tag(row) -> String:
	if row.id == session.mp_id:
		return "P1" if session.couch else "YOU"
	var guest := _guest()
	return "P2" if guest and guest.mp_id == row.id else ""


func _tag(row) -> String:
	if not NetSession.is_bot(row):
		return _local_tag(row)
	var local = me()
	if row.team and local and local.team:
		return "AI ALLY" if row.team == local.team else "AI RIVAL"
	return "AI"


static func _look(row) -> String:
	var driver := NetSession.bot_driver(row)
	return driver if driver else stats(row.car_variant).look


func _rows() -> Array:
	if not session.match_id:
		return []
	var rows: Array = session.client.db.match_player.find_by_match_id(session.match_id)
	if session.bot_coop or session.mode_id in ["duos", "heatball"]:
		# Real teammates may replace an earlier AI seat and have a later ID.
		rows.sort_custom(_team_order)
	else:
		rows.sort_custom(func(a, b): return a.id < b.id)
	return rows


static func _team_order(a, b) -> bool:
	if a.team != b.team:
		return a.team < b.team
	if NetSession.is_bot(a) != NetSession.is_bot(b):
		return not NetSession.is_bot(a)
	return a.id < b.id


## A custom Maincloud publication can still be joined by pasting a
## single invite. Do not copy private hosts or any credentials.
static func invite(endpoint: String, database: String, match_id: int) -> String:
	var code := NetSession.room_code(match_id)
	if endpoint.rstrip("/") == "https://maincloud.spacetimedb.com" and database != "junkyard-heat":
		return database + "/" + code
	return code


func _copy_code() -> void:
	if not session.match_id or not DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		return
	DisplayServer.clipboard_set(invite(session.host, session.database, session.match_id))
	_copied_until = _clock + 2.0
	_sound("cycle", 1.5)


## The room is a custom canvas, so these controls have no native focus
## sound. A single 2D channel keeps simultaneous ready-up cues from stacking.
func _sound(id: String, pitch: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _cue:
		_cue = AudioStreamPlayer.new()
		_cue.bus = "SFX"
		_cue.volume_db = -14.0
		add_child(_cue)
	_cue.stream = AudioDirector.load_stream(id)
	_cue.pitch_scale = pitch
	if _cue.stream:
		_cue.play()


func _exit(retry := false) -> void:
	if exiting:
		return
	exiting = true
	exit_requested.emit(retry)


func _on_gui(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if _back_rect.has_point(ev.position):
			_exit()
			return
		if session.error_message != "":
			if RETRY_RECT.has_point(ev.position):
				_exit(true)
			return
		if not session.match_id or exiting:
			return
		if _hub and _hub.connected and SOCIAL_RECT.has_point(ev.position):
			_hub.open_friends()
			return
		if COPY_RECT.has_point(ev.position) or Rect2(580, 656, 212, 52).has_point(ev.position):
			_copy_code()
			return
		if session.couch:
			for seat in 2:
				if _seat_card(seat).has_point(ev.position):
					_cycle(seat, 1)
				elif _seat_ready(seat).has_point(ev.position):
					_toggle(seat)
			return
		for i in _tiles.size():
			if _tiles[i].has_point(ev.position):
				pick(ORDER[i])
		var m = me()
		if m and _ready_rect.has_point(ev.position):
			set_ready(not m.ready)


func _unhandled_input(ev: InputEvent) -> void:
	if not visible or not ev.is_pressed() or ev.is_echo():
		return
	var seat := 0
	if session.couch and (ev is InputEventJoypadButton or ev is InputEventJoypadMotion):
		if ev.device == _pad(1):
			seat = 1
		elif ev.device != _pad(0):
			return
	if ev.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if seat == 0 or session.error_message != "":
			_exit()
		elif me(1) and me(1).ready:
			set_ready(false, 1)
		return
	if exiting:
		return
	if session.error_message != "":
		if ev.is_action_pressed("ui_accept"):
			get_viewport().set_input_as_handled()
			_exit(true)
		return
	if not me(seat):
		return
	if _hub and _hub.connected and ((ev is InputEventKey and ev.keycode == KEY_F) or (ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_Y)):
		get_viewport().set_input_as_handled()
		_hub.open_friends()
		return
	if (ev is InputEventKey and ev.keycode == KEY_C) or (ev is InputEventJoypadButton and ev.button_index == JOY_BUTTON_X):
		get_viewport().set_input_as_handled()
		_copy_code()
		return
	if ev.is_action_pressed("ui_left") or (ev is InputEventKey and ev.keycode == KEY_A):
		_cycle(seat, -1)
	elif ev.is_action_pressed("ui_right") or (ev is InputEventKey and ev.keycode == KEY_D):
		_cycle(seat, 1)
	elif ev.is_action_pressed("ui_accept"):
		_toggle(seat)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible:
		if not _stages.is_empty():   # stop rendering the portraits once the match is on
			for id in _stages:
				_stages[id].queue_free()
			_stages.clear()
			_shown.clear()
		return
	_clock += delta
	if session.error_message != "" or exiting:
		_overlay.queue_redraw()
		return
	var rows := _rows()
	var ids := {}
	if session.resyncing:
		_previous_ready = -1
	elif session.match_state == CarcombatTypes.MatchState.Lobby and not rows.is_empty():
		var count := 0
		for r in rows:
			if r.ready and r.connected:
				count += 1
		if _previous_ready >= 0:
			if count > _previous_ready:
				_sound("pickup", 0.9 + 0.4 * count / rows.size())
			elif rows.size() > _previous_total:
				_sound("cycle", 0.83)
		_previous_ready = count
		_previous_total = rows.size()
	var royale := session.mode_id in ["royale", "duos"]
	if royale and not _venue:
		var arena := MapRegistry.get_def(session.arena_id)
		if arena and ResourceLoader.exists(arena.thumbnail):
			_venue = load(arena.thumbnail)
	for r in rows:
		# One studio for the local driver's garage. The roster is a flat
		# manifest, so even a full field only needs one 3D render target.
		if royale and r.id != session.mp_id:
			continue
		ids[r.id] = true
		if not _stages.has(r.id):
			var st := CarStage.new()
			st.size = Vector2i(576, 360) if royale else PORTRAIT
			st.cam.fov = 25.0
			st.key.light_energy = 4.2 if royale else 3.25
			st.key.light_color = Color("d8e8ff")
			if royale:
				st.key.rotation_degrees = Vector3(-35, 20, 0)
			st.look(Vector3(5.2, 2.2, 6.4), Vector3(0, 0.4, 0))
			add_child(st)
			_stages[r.id] = st
		var look := _look(r)
		if _shown.get(r.id, "") != look:
			var st2: CarStage = _stages[r.id]
			st2.clear_cars()
			_next_portrait = 0
			st2.add_car(look, Vector3.ZERO, 0.0)
			_shown[r.id] = look
	for id in _stages.keys():
		if not ids.has(id):
			_stages[id].queue_free()
			_stages.erase(id)
			_shown.erase(id)
	# Limit eight independent 3D viewports to a gentle 24 fps orbit.
	if _clock >= _next_portrait:
		_next_portrait = _clock + 1.0 / 24.0
		for id in _stages:
			var stage: CarStage = _stages[id]
			if stage.cars.size() > 0 and is_instance_valid(stage.cars[0]):
				stage.cars[0].rotation.y = 2.8 + sin(_clock * 0.6 + float(id)) * 0.44
				stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	_overlay.queue_redraw()


func _bar_row(ci: CanvasItem, icon: String, pos: Vector2, val: int, col: Color, s: float) -> void:
	HudIcons.draw(ci, icon, pos, 13.0 * s, HudIcons.BONE)
	for i in 5:
		var bx := pos.x + 24.0 * s + i * 30.0 * s
		var sk := 6.0 * s
		var pts := PackedVector2Array([Vector2(bx + sk, pos.y - 9.0 * s), Vector2(bx + 26.0 * s, pos.y - 9.0 * s),
			Vector2(bx + 26.0 * s - sk, pos.y + 9.0 * s), Vector2(bx, pos.y + 9.0 * s)])
		ci.draw_colored_polygon(pts, Color(HudIcons.INK, 0.95))
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(p.lerp(Vector2(bx + 13.0 * s, pos.y), 0.2))
		ci.draw_colored_polygon(inner, col if i < val else Color(1, 1, 1, 0.1))


func _check(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c, r, Color(HudIcons.INK, 0.95))
	ci.draw_arc(c, r, 0, TAU, 40, col, maxf(3.0, r * 0.12), true)
	var pts := PackedVector2Array([c + Vector2(-0.45, 0.0) * r, c + Vector2(-0.12, 0.35) * r, c + Vector2(0.5, -0.38) * r])
	ci.draw_polyline(pts, col, maxf(4.0, r * 0.22), true)


func _waiting(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c, r, Color(HudIcons.INK, 0.95))
	ci.draw_arc(c, r, 0, TAU, 40, Color(1, 1, 1, 0.15), maxf(3.0, r * 0.12), true)
	var a := _clock * 4.0
	ci.draw_arc(c, r, a, a + 1.6, 16, Color(HudIcons.BONE, 0.8), maxf(3.0, r * 0.12), true)


func _driver(ci: Control, r, rc: Rect2, compact: bool) -> void:
	var info := stats(r.car_variant)
	var tag := _tag(r)
	var ai := NetSession.is_bot(r)
	var you := not ai and not tag.is_empty()
	var look := _look(r)
	var bio := CarRoster.info(look)
	var accent: Color = OnlineMode.TEAM_COLORS.get(int(r.team), bio.accent)
	if session.mode_id == "heatball":
		accent = D.ICE if r.team == 1 else Color("ff9138")
	var p := rc.position
	var w := rc.size.x
	var h := rc.size.y
	D.plate(ci, rc, D.GOLD if you else Color(D.SOFT, 0.26))
	D.plate(ci, rc.grow(-3 if you else -1), Color("0b121d"))
	D.fade(ci, rc.grow(-5), Color(accent, 0.32), Color(accent, 0), false)
	ci.draw_rect(Rect2(p.x + 12, p.y, w - 12, 6), accent)
	if CARS.has(r.car_variant):
		var side := 44 if compact else 64
		FACES.badge(ci, look, Rect2(p + Vector2(15, 15), Vector2.ONE * side))
		D.type(ci, p + Vector2(side + 25, 34), bio.name if ai else bio.driver, 19, D.IVORY, true)
		D.type(ci, p + Vector2(side + 25, 52), TRAITS[look] if ai else info.label, 13, bio.accent)
	if not tag.is_empty():
		var tint := D.GOLD if you else D.ICE
		var chip := Rect2(p.x + w - 86, p.y + 19, 72, 23)
		D.plate(ci, chip, tint, 6)
		ci.draw_string(_big, chip.position + Vector2(0, 17), tag, HORIZONTAL_ALIGNMENT_CENTER, 72, 16, D.INK)
	var st: CarStage = _stages.get(r.id)
	if st:
		var width := minf(w - 6, 163 if compact else 330)
		var pos := p + Vector2((w - width) * 0.5, 33 if compact else 37)
		var image_rect := Rect2(pos, Vector2(width, width * 0.625))
		var shadow := image_rect.get_center() + Vector2(0, width * 0.135)
		ci.draw_set_transform(shadow, 0, Vector2(1, 0.185))
		ci.draw_circle(Vector2.ZERO, width * 0.39, Color(D.INK, 0.66), true, -1, true)
		ci.draw_set_transform(Vector2.ZERO)
		ci.draw_texture_rect(st.get_texture(), image_rect, false)
	var baseline := h - (15 if compact else 86)
	ci.draw_string(_big, p + Vector2(19, baseline), str(r.name).to_upper(),
		HORIZONTAL_ALIGNMENT_LEFT, w - 86, 21 if compact else 26, D.IVORY)
	if not compact:
		var rating := bars(r.car_variant)
		_bar_row(ci, "armor", p + Vector2(30, h - 55), rating.armor, info.accent, 0.9)
		_bar_row(ci, "speed", p + Vector2(30, h - 28), rating.speed, info.accent, 0.9)
	var center := rc.end - (Vector2(36, 29) if compact else Vector2(50, 52))
	if r.ready:
		_check(ci, center, 16 if compact else 26, D.ICE)
	else:
		_waiting(ci, center, 16 if compact else 26)


func _connection_panel(ci: Control) -> void:
	var has_error := session.error_message != "" and not exiting
	var title := "OPENING ROOM" if session.create else "FINDING ROOM"
	if session.rematch_after > 0:
		title = "WAITING FOR HOST"
	elif session.requested_id > 0:
		title = "JOINING " + NetSession.room_code(session.requested_id)
	if has_error:
		title = "ROOM UNAVAILABLE"
	elif exiting:
		title = "LEAVING"
	var detail := "Connecting to the game server"
	if session.rematch_after > 0:
		detail = "The host can open a fresh room by choosing Rematch."
	elif session.filter_mode:
		detail = "Looking across arenas for two open seats" if session.couch else "Looking across arenas for an open seat"
	if exiting:
		detail = "Closing the connection"
	elif has_error:
		detail = session.error_message
	var pad := D.using_pad()
	D.plate(ci, Rect2(190, 183, 900, 345), Color("0b121d"))
	D.slashes(ci, Vector2(244, 215), 22, 3, D.HOT)
	D.type(ci, Vector2(281, 234), "ONLINE   /   JUNKYARD HEAT", 16, D.ICE)
	ci.draw_string(_big, Vector2(206, 311), title, HORIZONTAL_ALIGNMENT_CENTER, 868, 39, D.GOLD)
	ci.draw_string(ThemeDB.fallback_font, Vector2(224, 364), detail, HORIZONTAL_ALIGNMENT_CENTER, 832, 16, D.IVORY)
	if exiting:
		return
	_back_rect = BACK_RECT
	D.plate(ci, _back_rect, Color("273d50"))
	D.prompt(ci, Vector2(465, 441), "B" if pad else "ESC", "BACK")
	if has_error:
		D.plate(ci, RETRY_RECT, Color("603721"))
		D.prompt(ci, Vector2(686, 441), "A" if pad else "ENTER", "RETRY", D.GOLD)
	else:
		_waiting(ci, RETRY_RECT.get_center(), 19)


func _header(ci: Control, mode: String, ready_count: int, total: int, bots: int) -> void:
	D.heading(ci, "LOBBY", "")
	var code := NetSession.room_code(session.match_id)
	var copied := _copied_until > _clock
	var col := D.ICE if copied else D.GOLD
	D.plate(ci, COPY_RECT, col)
	D.plate(ci, COPY_RECT.grow(-2), Color("122333"))
	D.type(ci, Vector2(356, 50), "CODE", 14, D.IVORY)
	var size := 31
	while _big.get_string_size(code, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > 232 and size > 13:
		size -= 1
	ci.draw_string(_big, Vector2(407, 45 + size * 0.35), code, HORIZONTAL_ALIGNMENT_CENTER, 232, size, col)
	D.type(ci, Vector2(652, 50), "COPIED" if copied else "COPY", 14, col)
	var tally := "%s    /    %d OF %d READY" % [mode, ready_count, total]
	ci.draw_string(_big, Vector2(762, 42), tally, HORIZONTAL_ALIGNMENT_RIGHT, 466, 19, D.IVORY)
	var arena := MapRegistry.get_def(session.arena_id)
	var extra := session.database
	if bots:
		extra = "%d AI   /   %s" % [bots, SKILLS[clampi(session.bot_skill, 0, 2)]]
	var info := "%s   /   %s   /   %s" % [arena.display_name.to_upper(), BRIEF.diameter(arena), extra]
	ci.draw_string(ThemeDB.fallback_font, Vector2(762, 68), info, HORIZONTAL_ALIGNMENT_RIGHT, 466, 13, D.SOFT)


func _draw() -> void:
	var ci := _overlay
	D.backdrop(ci)
	if session.error_message != "" or not session.match_id or session.match_state < 0 or exiting:
		_connection_panel(ci)
		return
	_back_rect = Rect2(353, 656, 186, 52)
	var rows := _rows()
	var gm = session.game_match()
	var need: int = gm.min_players if gm else 2
	var mine = me()
	var ready_count := 0
	var bots := 0
	for r in rows:
		if NetSession.is_bot(r):
			bots += 1
		if r.ready and r.connected:
			ready_count += 1
	var mode := "TEAM BATTLE" if gm and gm.mode_id == "team_deathmatch" else "FREE FOR ALL"
	if gm and gm.mode_id == "bounty":
		mode = "BOUNTY   /   KO +3"
	var royale: bool = gm != null and gm.mode_id in ["royale", "duos"]
	if royale:
		mode = "DUST CROWN" if BRIEF.RULES.is_frontier(session.arena_id) else "CROWN SPRINT"
	if session.bot_coop:
		mode = "CO-OP VS BOTS"
	if session.mode_id == "heatball":
		mode = "HEATBALL CO-OP" if session.bot_coop else "HEATBALL"
	elif session.mode_id == "duos":
		mode = "DUST DUOS"
	_header(ci, mode, ready_count, maxi(need, rows.size()), bots)
	if royale:
		_royale(ci, gm, rows, mine)
	else:
		_portraits(ci, rows, need)
	_controls(ci, rows, mine, need)


func _portraits(ci: Control, rows: Array, need: int) -> void:
	# Keep the portrait aspect fixed and switch to two rows for a full server.
	var n := maxi(rows.size(), need)
	var compact := n > 4
	var cols := clampi(n, 1, 4)
	var w := minf(376, (1190.0 / cols) - 12.0)
	var h := 174 if compact else 360
	var left := 640 - (w + 12) * cols * 0.5 + 6
	for i in n:
		var rc := Rect2(left + i % cols * (w + 12), 110 + floorf(float(i) / cols) * (h + 12), w, h)
		if i < rows.size():
			_driver(ci, rows[i], rc, compact)
		else:
			D.plate(ci, rc, Color(D.IVORY, 0.05))
			_waiting(ci, rc.get_center() - Vector2(0, 13), 20)
			ci.draw_string(ThemeDB.fallback_font, Vector2(rc.position.x, rc.get_center().y + 42),
				"WAITING FOR DRIVER", HORIZONTAL_ALIGNMENT_CENTER, w, 14, D.SOFT)


func _royale(ci: Control, gm, rows: Array, mine) -> void:
	# A live garage, track backdrop and short rule card on the left.
	var frame := Rect2(50, 112, 521, 356)
	var center := frame.get_center()
	var info := stats(mine.car_variant if mine else "balanced")
	D.plate(ci, frame.grow(2), Color(D.GOLD, 0.6))
	ci.draw_rect(frame, D.INK)
	if _venue:
		ci.draw_texture_rect(_venue, Rect2(50, 112, 521, 293), false, Color(1, 1, 1, 0.68))
	D.fade(ci, Rect2(50, 112, 521, 251), Color(D.INK, 0.95), Color(D.INK, 0), false)
	D.fade(ci, Rect2(50, 192, 521, 215), Color(D.INK, 0), D.INK, false)
	HudIcons.draw(ci, "crown", Vector2(89, 157), 21, D.GOLD)
	var paired := session.mode_id == "duos"
	D.type(ci, Vector2(128, 172), "DUST DUOS" if paired else "DUST CROWN", 43, D.IVORY, true)
	var time := BRIEF.format_storm(session.arena_id)
	D.type(ci, Vector2(78, 204), ("REVIVE   /   3 S WITHIN 10 M   /   " if paired else "ONE LIFE   /   LAST CAR WINS   /   ") + time, 16, D.GOLD)
	ci.draw_set_transform(Vector2(center.x, 365), 0, Vector2(1, 0.20))
	for i in 3:
		ci.draw_arc(Vector2.ZERO, 155 + i * 22, 0, TAU, 64, Color(info.accent, 0.75 - 0.2 * i), 7, true)
	ci.draw_circle(Vector2.ZERO, 149, Color(D.INK, 0.75))
	ci.draw_set_transform(Vector2.ZERO)
	var stage: CarStage = _stages.get(session.mp_id)
	if stage:
		ci.draw_texture_rect(stage.get_texture(), Rect2(center.x - 176, 183, 352, 220), false)
	if mine and CARS.has(mine.car_variant):
		FACES.badge(ci, info.look, Rect2(69, 396, 59, 59))
		var bio := CarRoster.info(info.look)
		D.type(ci, Vector2(141, 424), bio.driver, 25, D.IVORY, true)
		D.type(ci, Vector2(142, 448), bio.name + "   /   " + info.label, 14, info.accent)
	_bar_row(ci, "armor", Vector2(349, 420), bars(mine.car_variant).armor if mine else 3, info.accent, 1.0)
	_bar_row(ci, "speed", Vector2(349, 445), bars(mine.car_variant).speed if mine else 3, info.accent, 1.0)
	# Keep positions stable when toggling Ready in both the 16- and 32-car grids.
	D.type(ci, Vector2(608, 135), "SQUADS   /   LAST PAIR WINS" if paired else "STARTING GRID", 23, D.IVORY, true)
	var count := "%02d   /   %02d" % [rows.size(), gm.max_players]
	ci.draw_string(_big, Vector2(1014, 135), count, HORIZONTAL_ALIGNMENT_RIGHT, 210, 23, D.GOLD)
	for i in gm.max_players:
		var rc := grid_slot_rect(i, gm.max_players)
		var r = rows[i] if i < rows.size() else null
		_grid_slot(ci, rc, i, r, gm.host)
		if paired and r:
			var stripe := D.GOLD if mine and r.team == mine.team else D.ICE if r.team % 2 == 1 else D.SOFT
			ci.draw_rect(Rect2(rc.position - Vector2(5, 0), Vector2(4, rc.size.y)), stripe)


static func grid_slot_rect(i: int, capacity: int) -> Rect2:
	var seats := 16 if capacity > 16 else 8
	var pitch := 20 if seats == 16 else 41
	return Rect2(607 + (i / seats) * 315, 149 + (i % seats) * pitch, 306, 18 if seats == 16 else 35)


static func _grid_name(row) -> String:
	if not row.connected:
		return "OFFLINE"
	var id := NetSession.bot_driver(row)
	return CarRoster.info(id).driver.capitalize() if not id.is_empty() else row.name


func _grid_slot(ci: Control, rc: Rect2, i: int, r, host: PackedByteArray) -> void:
	var compact := rc.size.y < 30
	var p := rc.position + Vector2(0, -9 if compact else 0)
	var mine: bool = r != null and not _local_tag(r).is_empty()
	D.plate(ci, rc, D.GOLD if mine else Color("1c3044") if r else Color(D.IVORY, 0.035), 7)
	var number_on_grid := i + 1
	if session.mode_id == "duos":
		number_on_grid = r.team if r else i / 2 + 1
	var muted := D.INK if mine else D.SOFT
	D.type(ci, p + Vector2(9, 23), "%02d" % [number_on_grid], 13 if compact else 15, muted, true)
	if r == null:
		ci.draw_line(p + Vector2(61, 18), p + Vector2(281, 18), Color(D.IVORY, 0.06), 2)
		return
	# At 32 seats a row is only 18 pixels tall. Keep the high-contrast class
	# glyph on that grid and show the full portrait on the selection tile.
	if not compact and CARS.has(r.car_variant):
		FACES.badge(ci, _look(r), Rect2(p + Vector2(34, 2), Vector2(31, 31)))
	else:
		if mine:
			ci.draw_circle(p + Vector2(50, 18), 9, D.INK)
		var bio := CarRoster.info(_look(r))
		HudIcons.draw_emblem(ci, bio.emblem, p + Vector2(50, 18), 6, bio.accent)
	var color := D.INK if mine else D.IVORY if r.connected else D.SOFT
	ci.draw_string(ThemeDB.fallback_font, p + Vector2(75, 23), _grid_name(r), HORIZONTAL_ALIGNMENT_LEFT, 155, 14 if compact else 16, color)
	var number := NetSession.bot_number(r)
	if number:
		# Give every AI a dedicated number column, even the first six.
		D.type(ci, p + Vector2(227, 23), "AI", 14, D.ICE, true)
		D.type(ci, p + Vector2(248, 23), "%02d" % number, 14, D.IVORY, true)
	elif mine and session.couch:
		D.type(ci, p + Vector2(240, 23), _local_tag(r), 14, D.INK, true)
	elif r.identity == host:
		HudIcons.draw(ci, "crown", p + Vector2(248, 17), 7 if compact else 9, D.INK if mine else D.GOLD)
	if compact and r.ready and r.connected:
		var c := p + Vector2(285, 18)
		ci.draw_circle(c, 7, D.ICE, true, -1, true)
		var tick := PackedVector2Array([c - Vector2(4, 0), c + Vector2(-1, 3), c + Vector2(4, -3)])
		ci.draw_polyline(tick, D.INK, 2.0, true)
	elif r.ready and r.connected:
		_check(ci, p + Vector2(285, 18), 11, D.ICE)
	else:
		ci.draw_arc(p + Vector2(285, 18), 6 if compact else 9, 0, TAU, 24, muted, 1.8, true)


func _controls(ci: Control, rows: Array, mine, need: int) -> void:
	_tiles.clear()
	if session.couch:
		_couch_controls(ci)
		return
	D.type(ci, Vector2(50, 512), "CHOOSE YOUR CAR", 16, D.SOFT)
	var night := session.series
	var series_hint := "DIWANIYA    /    FIRST TO 3 WINS"
	if night.rounds:
		series_hint = "DIWANIYA    /    ROUND %02d    /    %d WINS" % [night.rounds + 1, night.wins_for(session.identity)]
	D.type(ci, Vector2(316, 512), series_hint, 16, D.GOLD, true)
	var hint := "READY UP TO START"
	if session.resyncing:
		hint = "RECONNECTING"
	elif session.mode_id == "duos" and (rows.size() < need or rows.size() % 2):
		hint = "INVITE A PARTNER   /   AT LEAST TWO FULL PAIRS"
	elif rows.size() < need:
		hint = "SHARE THE CODE WITH A FRIEND"
	elif mine and mine.ready:
		hint = "WAITING FOR THE OTHER DRIVERS"
	elif session.mode_id in ["royale", "duos"] and session.create:
		hint = "READY LAST   /   ROSTER LOCKS AT COUNTDOWN"
	elif session.bot_count > 0:
		hint = "READY TO START   /   AI DRIVERS ARE READY"
	ci.draw_string(ThemeDB.fallback_font, Vector2(543, 512), hint, HORIZONTAL_ALIGNMENT_RIGHT, 685, 15, D.ICE)
	for i in ORDER.size():
		var v: String = ORDER[i]
		var info := stats(v)
		var t := Rect2(50 + i * 298, 532, 286, 108)
		_tiles.append(t)
		var chosen: bool = mine != null and mine.car_variant == v
		D.plate(ci, t, info.accent if chosen else Color("344251"))
		D.plate(ci, t.grow(-3 if chosen else -1), Color("101923"))
		if chosen or t.has_point(ci.get_local_mouse_position()):
			D.fade(ci, t.grow(-7), Color(info.accent, 0.36), Color(info.accent, 0))
		FACES.badge(ci, info.look, Rect2(t.position + Vector2(12, 17), Vector2(74, 74)))
		D.type(ci, t.position + Vector2(95, 34), CarRoster.info(info.look).driver, 22, D.IVORY, true)
		ci.draw_string(ThemeDB.fallback_font, t.position + Vector2(187, 33), info.label,
			HORIZONTAL_ALIGNMENT_RIGHT, 79, 14, info.accent)
		var rating := bars(v)
		_bar_row(ci, "armor", t.position + Vector2(101, 58), rating.armor, info.accent, 0.89)
		_bar_row(ci, "speed", t.position + Vector2(101, 83), rating.speed, info.accent, 0.89)
	_ready_rect = Rect2(944, 532, 284, 108)
	var on: bool = mine != null and mine.ready
	D.plate(ci, _ready_rect, D.ICE if on else D.GOLD)
	_check(ci, Vector2(1002, 586), 25, D.IVORY)
	D.type(ci, Vector2(1046, 599), "UNREADY" if on else "READY", 33, D.INK, true)
	ci.draw_rect(Rect2(50, 648, 1178, 1), Color(D.IVORY, 0.24))
	var pad := D.using_pad()
	D.prompt(ci, Vector2(50, 682), "D-PAD" if pad else "A / D", "CHANGE CAR")
	D.prompt(ci, Vector2(365, 682), "B" if pad else "ESC", "LEAVE")
	D.prompt(ci, Vector2(595, 682), "X" if pad else "C", "COPY CODE", D.ICE)
	if _hub and _hub.connected:
		D.prompt(ci, Vector2(803, 682), "Y" if pad else "F", "FRIENDS", D.ICE)
	D.prompt(ci, Vector2(980, 682), "A" if pad else "ENTER", "TOGGLE READY", D.GOLD)

static func _seat_card(seat: int) -> Rect2:
	return Rect2(50 + seat * 599, 529, 380, 110)


static func _seat_ready(seat: int) -> Rect2:
	return Rect2(439 + seat * 599, 529, 190, 110)


func _couch_controls(ci: Control) -> void:
	var notice := _seat_notice()
	var tip := notice
	if tip == "":
		tip = "ROSTER LOCKS AT COUNTDOWN" if session.mode_id in ["royale", "duos"] else "BOTH DRIVERS MUST READY UP"
	D.type(ci, Vector2(50, 510), "SPLIT SCREEN   /   CHOOSE YOUR CARS", 18, D.IVORY, true)
	ci.draw_string(ThemeDB.fallback_font, Vector2(610, 510), tip, HORIZONTAL_ALIGNMENT_RIGHT, 618, 16, D.GOLD)
	for seat in 2:
		var row = me(seat)
		var panel := _seat_card(seat)
		var p := panel.position
		var pad := _pad(seat)
		var accent := D.GOLD if seat == 0 else D.ICE
		D.plate(ci, panel, accent)
		D.plate(ci, panel.grow(-2), Color("152335"))
		if row:
			var bio := stats(row.car_variant)
			FACES.badge(ci, bio.look, Rect2(p + Vector2(14, 15), Vector2(80, 80)))
			D.type(ci, p + Vector2(110, 32), "P%d    /    %s" % [seat + 1, CarRoster.info(bio.look).driver], 24, accent, true)
			D.type(ci, p + Vector2(110, 56), bio.label, 16, D.IVORY)
			if seat == 1 and pad < 0:
				D.type(ci, p + Vector2(110, 87), "CONNECT CONTROLLER", 16, D.GOLD)
			else:
				D.prompt(ci, p + Vector2(110, 82), "D-PAD" if pad >= 0 else "A / D", "CHANGE CAR", D.IVORY, pad)
		else:
			_waiting(ci, panel.get_center(), 18)
		var ready := _seat_ready(seat)
		var active: bool = row != null and row.ready
		var locked := not active and not notice.is_empty()
		D.plate(ci, ready, D.SOFT if locked else (D.ICE if active else accent))
		var label := "WAIT" if locked else ("UNREADY" if active else "READY")
		ci.draw_string(_big, ready.position + Vector2(0, 51), label, HORIZONTAL_ALIGNMENT_CENTER, 190, 30, D.INK)
		if not locked and (seat == 0 or pad >= 0):
			D.PADS.draw_key(ci, ready.get_center() + Vector2(0, 24), D.pad_label("A", pad) if pad >= 0 else "ENTER", D.INK)
	ci.draw_rect(Rect2(50, 648, 1178, 1), Color(D.IVORY, 0.24))
	var primary := _pad(0)
	D.prompt(ci, Vector2(365, 682), "B" if primary >= 0 else "ESC", "LEAVE", D.IVORY, primary)
	D.prompt(ci, Vector2(595, 682), "X" if primary >= 0 else "C", "COPY CODE", D.ICE, primary)
	if _hub and _hub.connected:
		D.prompt(ci, Vector2(803, 682), "Y" if primary >= 0 else "F", "FRIENDS", D.ICE, primary)

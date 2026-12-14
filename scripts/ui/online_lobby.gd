extends CarSelect
class_name OnlineLobby

## The Garage stays mounted throughout the lobby. A seat previews immediately,
## but may only ready after its own authenticated row reflects the last choice.
signal exit_requested(retry: bool)

const LINEUP := preload("res://scripts/ui/garage_lineup.gd")
const SKILLS := ["ROOKIE", "STREET", "ACE"]
const RETRY_RECT := Rect2(646, 412, 218, 58)
const BACK_RECT := Rect2(417, 412, 218, 58)
const COPY_RECT := Rect2(907, 10, 345, 58)
const FRIENDS_RECT := Rect2(330, 651, 222, 62)
const LIST_RECT := Rect2(1040, 449, 215, 58)
const CHASSIS := {
	"balanced": {"health": 100.0, "speed": 1.00},
	"speed": {"health": 85.0, "speed": 1.10},
	"armor": {"health": 125.0, "speed": 0.92}
}
static var ORDER := CarRoster.ORDER.map(func(id): return CarRoster.wire(id))
var session: NetSession
var exiting := false
var _hub
var _big: Font
var _arena_view: Viewport
var _cue: AudioStreamPlayer
var _back_rect := BACK_RECT
var _copied_until := 0.0
var _previous_ready := -1
var _previous_total := 0
var _sending := ["", ""]
var _want := ["", ""]
var _deadline := [0.0, 0.0]
var _confirm_after := [false, false]
var _notice_until := 0.0
var _last_pad := -1
var _field: Array = []


static func stats(token: String) -> Dictionary:
	var look := CarRoster.from_wire(token)
	var base := CarRoster.chassis(token)
	var info: Dictionary = CHASSIS[base].duplicate()
	info.look = look
	info.label = base.to_upper()
	return info


static func bars(token: String) -> Dictionary:
	var s := stats(token)
	return {"armor": clampi(3 + roundi((float(s.health) - 100.0) / 12.5), 1, 5),
		"speed": clampi(3 + roundi((float(s.speed) - 1.0) / 0.05), 1, 5)}


func signatures() -> bool:
	return session.mode_id != "heatball"


func ratings(seat: int) -> Dictionary:
	return bars("balanced" if session.mode_id == "heatball" else wire(seat))


func _init(s: NetSession) -> void:
	session = s
	online = true
	split = s.couch


func _ready() -> void:
	super._ready()
	layer = 20
	_hub = get_node_or_null("/root/SteamHub")
	_big = HudIcons.display_font()
	if not get_viewport().disable_3d:
		_arena_view = get_viewport()
		_arena_view.disable_3d = visible
		visibility_changed.connect(func(): _arena_view.disable_3d = visible)


func _exit_tree() -> void:
	if is_instance_valid(_arena_view):
		_arena_view.disable_3d = false


func _connected() -> bool:
	return not exiting and session.error_message.is_empty() and session.match_id > 0 and session.match_state == CarcombatTypes.MatchState.Lobby


func _available(seat: int) -> bool:
	return super._available(seat) and _connected() and not session.resyncing and me(seat) != null


func pick(token: String, seat := 0) -> void:
	if not CarRoster.valid_wire(token) or not _connected():
		return
	var row = me(seat)
	if not row:
		return
	if token != wire(seat):
		_present(seat, CarRoster.ORDER.find(CarRoster.from_wire(token)), CarRoster.wire_finish(token))
	_want[seat] = token
	_confirm_after[seat] = false
	_reconcile(seat)
	_sound("cycle", 1.12)


func _changed(seat: int) -> void:
	pick(wire(seat), seat)


func _clear_request(i: int) -> void:
	_sending[i] = ""
	_want[i] = ""
	_confirm_after[i] = false


## Coalesce rapid scrubbing. Waiting for the in-flight row even if the driver
## cycles back to the original car avoids locking a stale intermediate pick.
func _reconcile(i: int) -> void:
	var link := session if i == 0 else _guest()
	var row = me(i)
	if not row or link.resyncing or session.resyncing:
		_clear_request(i)
		return
	var actual: String = row.car_variant
	locked[i] = row.ready
	if _sending[i]:
		if actual == _sending[i]:
			_sending[i] = ""
		elif _clock > _deadline[i]:
			_clear_request(i)
			_notice_until = _clock + 3
		else:
			return
	if _want[i] and _want[i] != actual:
		_sending[i] = _want[i]
		_deadline[i] = _clock + 4.0
		link.choose_car(_sending[i])
		return
	_want[i] = ""
	if wire(i) != actual and CarRoster.valid_wire(actual):
		_present(i, CarRoster.ORDER.find(CarRoster.from_wire(actual)), CarRoster.wire_finish(actual))
	if _confirm_after[i]:
		_confirm_after[i] = false
		if _seat_notice().is_empty():
			set_ready(true, i)


func set_ready(on: bool, seat := 0) -> void:
	if not _connected() or session.resyncing or (on and split and not _guest_present()):
		return
	var target := session if seat == 0 else _guest()
	if not target or not me(seat) or target.resyncing:
		return
	_confirm_after[seat] = false
	if on and _sending[seat]:
		_confirm_after[seat] = true
		return
	if on:
		var current: String = me(seat).car_variant
		PREFS.remember(seat, CarRoster.from_wire(current), CarRoster.wire_finish(current))
	target.set_ready(on)


func _toggle(seat: int) -> void:
	if not _available(seat):
		return
	_reconcile(seat)
	if _confirm_after[seat] or (me(seat).ready and not _sending[seat]):
		set_ready(false, seat)
	elif _seat_notice().is_empty():
		set_ready(true, seat)


func confirm(seat := 0) -> void:
	_toggle(seat)


func _back(seat: int) -> void:
	if _roll_call:
		_roll_call = false
	elif me(seat) and (me(seat).ready or _confirm_after[seat]):
		set_ready(false, seat)
	elif not seat:
		_exit()


func action_label(seat: int) -> String:
	if _sending[seat]:
		return "SYNCING"
	if not me(seat) or (split and not _guest_present()) or session.resyncing:
		return "WAIT"
	return super.action_label(seat)


func _guest() -> NetSession:
	return get_parent().couch_session if session.couch and get_parent() is OnlineMode else null


func _pad(seat: int) -> int:
	var mode = get_parent()
	if not split:
		return D.PADS.active_device()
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
	if _clock < _notice_until:
		return "PICK NOT CONFIRMED   /   TRY AGAIN"
	if session.resyncing:
		return "RECONNECTING"
	if not split:
		return ""
	if _pad(1) < 0:
		return "CONNECT A CONTROLLER FOR P2"
	if not _guest_present():
		return "JOINING P2"
	return ""


func me(seat := 0):
	var target := session if seat == 0 else _guest()
	return target.player(target.mp_id) if target and target.mp_id else null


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
	return NetSession.row_driver(row)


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


func _waiting(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c, r, Color(HudIcons.INK, 0.95))
	ci.draw_arc(c, r, 0, TAU, 40, Color(1, 1, 1, 0.15), maxf(3.0, r * 0.12), true)
	var a := _clock * 4.0
	ci.draw_arc(c, r, a, a + 1.6, 16, Color(HudIcons.BONE, 0.8), maxf(3.0, r * 0.12), true)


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
	if session.checking_steam:
		detail = "Verifying your Steam account"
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


static func _grid_name(row) -> String:
	if not row.connected:
		return "OFFLINE"
	var id := NetSession.bot_driver(row)
	return CarRoster.info(id).driver.capitalize() if not id.is_empty() else row.name


func handle(ev: InputEvent) -> bool:
	if not visible or exiting or ev.is_echo():
		return false
	var pad := ev is InputEventJoypadButton or ev is InputEventJoypadMotion
	if pad and split and ev.device not in [_pad(0), _pad(1)]:
		return false
	if not _connected():
		if ev.is_pressed():
			var click: bool = ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT
			if ev.is_action_pressed("ui_cancel") or (click and BACK_RECT.has_point(ev.position)):
				_exit()
			elif session.error_message and (ev.is_action_pressed("ui_accept") or (click and RETRY_RECT.has_point(ev.position))):
				_exit(true)
		return true
	if ev.is_pressed():
		var key: int = ev.keycode if ev is InputEventKey else 0
		var button: int = ev.button_index if ev is InputEventJoypadButton else -1
		var click: bool = ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT
		if key == KEY_TAB or button == JOY_BUTTON_RIGHT_SHOULDER or (click and LIST_RECT.has_point(ev.position) and not _roll_call):
			_roll_call = not _roll_call
			return true
		if key == KEY_C or button == JOY_BUTTON_X or (click and COPY_RECT.has_point(ev.position)):
			_copy_code()
			return true
		var friends_click: bool = _roll_call and click and FRIENDS_RECT.has_point(ev.position)
		if _hub and _hub.connected and (key == KEY_F or button == JOY_BUTTON_START or friends_click):
			_hub.open_friends()
			return true
		if _roll_call and (click or ev.is_action_pressed("ui_accept") or ev.is_action_pressed("ui_cancel") or ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT):
			_roll_call = false
			return true
	if _roll_call:
		return true
	return super.handle(ev)


func _click(zone) -> void:
	if str(zone) == "friends":
		_hub.open_friends()
	else:
		super._click(zone)


func _process(delta: float) -> void:
	if not visible:
		return
	if not _connected():
		_clock += delta
		_overlay.queue_redraw()
		return
	if split:
		var pad := _pad(1)
		if _last_pad >= 0 and pad < 0 and me(1):
			set_ready(false, 1)
		_last_pad = pad
	for i in seat_count():
		_reconcile(i)
	_field = _rows()
	var total := 0
	for row in _field:
		if row.ready and row.connected:
			total += 1
	if _previous_ready >= 0 and not session.resyncing:
		if total > _previous_ready:
			_sound("pickup", 1.03)
		elif _field.size() > _previous_total:
			_sound("cycle", 0.83)
	_previous_ready = -1 if session.resyncing else total
	_previous_total = _field.size()
	super._process(delta)
	if _roll_call:
		_overlay.queue_redraw()


func _draw_overlay() -> void:
	_hits.clear()
	if not _connected():
		D.backdrop(_overlay)
		_connection_panel(_overlay)
		return
	if _roll_call:
		D.backdrop(_overlay)
	else:
		super._draw_overlay()
	LINEUP.draw(_overlay, self)


static func grid_slot_rect(i: int, capacity: int) -> Rect2:
	var cols := 4 if capacity > 16 else 2
	return Rect2(36 + (i % cols) * (1208 / cols), 120 + (i / cols) * 66, 1208 / cols - 7, 61)

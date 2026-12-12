extends CanvasLayer
class_name OnlineLobby

## Online pre-match lobby, visual-first (docs/ui-design-brief.md): a solid dark backdrop, one card
## per seated driver with a live 3D portrait of the car they picked, armor / speed bars, and a big
## check (ready) or pulsing ring (not yet). Bottom row: the three car choices as emblem tiles with
## bars (click or A / D), and a big check button (click or ENTER) for READY.
## The server owns the stats (rules::car_stats) and starts the countdown when everyone is ready.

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

const D := preload("res://scripts/ui/ui_theme.gd")

var session: NetSession
var _big: Font
var _overlay: Control
var _stages := {}        ## mp_id -> CarStage
var _shown := {}         ## mp_id -> variant on its stage
var _tiles: Array = []   ## Rect2 per car tile (for clicks)
var _ready_rect := Rect2()
var _clock := 0.0
var _next_portrait := 0.0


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


## Choose a car (the server clears ready on a change, like a real lobby).
func pick(variant: String) -> void:
	if session.match_id:
		session.choose_car(variant)


func set_ready(on: bool) -> void:
	if session.match_id:
		session.set_ready(on)


func me():
	return session.player(session.mp_id) if session.mp_id else null


func _rows() -> Array:
	if not session.match_id:
		return []
	var rows: Array = session.client.db.match_player.find_by_match_id(session.match_id)
	rows.sort_custom(func(a, b): return a.id < b.id)
	return rows


func _on_gui(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		for i in _tiles.size():
			if _tiles[i].has_point(ev.position):
				pick(ORDER[i])
		var m = me()
		if m and _ready_rect.has_point(ev.position):
			set_ready(not m.ready)


func _unhandled_input(ev: InputEvent) -> void:
	if not visible or not ev.is_pressed() or ev.is_echo():
		return
	var m = me()
	if m == null:
		return
	var i := ORDER.find(m.car_variant)
	if ev.is_action_pressed("ui_left") or (ev is InputEventKey and ev.keycode == KEY_A):
		pick(ORDER[(i + ORDER.size() - 1) % ORDER.size()])
	elif ev.is_action_pressed("ui_right") or (ev is InputEventKey and ev.keycode == KEY_D):
		pick(ORDER[(i + 1) % ORDER.size()])
	elif ev.is_action_pressed("ui_accept"):
		set_ready(not m.ready)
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
	var rows := _rows()
	var ids := {}
	for r in rows:
		ids[r.id] = true
		if not _stages.has(r.id):
			var st := CarStage.new()
			st.size = PORTRAIT
			st.cam.fov = 25.0
			st.key.light_energy = 3.25
			st.key.light_color = Color("d8e8ff")
			st.look(Vector3(5.2, 2.2, 6.4), Vector3(0, 0.4, 0))
			add_child(st)
			_stages[r.id] = st
		if _shown.get(r.id, "") != r.car_variant:
			var st2: CarStage = _stages[r.id]
			st2.clear_cars()
			_next_portrait = 0
			st2.add_car(stats(r.car_variant).look, Vector3.ZERO, 0.0)
			_shown[r.id] = r.car_variant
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
	var you: bool = r.id == session.mp_id
	var accent: Color = OnlineMode.TEAM_COLORS.get(int(r.team), info.accent)
	var p := rc.position
	var w := rc.size.x
	var h := rc.size.y
	D.plate(ci, rc, D.GOLD if you else Color(D.SOFT, 0.26))
	D.plate(ci, rc.grow(-3 if you else -1), Color("0b121d"))
	D.fade(ci, rc.grow(-5), Color(accent, 0.32), Color(accent, 0), false)
	ci.draw_rect(Rect2(p.x + 12, p.y, w - 12, 6), accent)
	HudIcons.draw_emblem(ci, info.emblem, p + Vector2(29, 30), 13, info.accent)
	D.type(ci, p + Vector2(52, 35), info.label, 14, D.IVORY)
	if you:
		D.plate(ci, Rect2(p.x + w - 80, p.y + 19, 65, 23), D.GOLD, 6)
		D.type(ci, p + Vector2(w - 69, 35), "YOU", 14, D.INK)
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


func _draw() -> void:
	var ci := _overlay
	var rows := _rows()
	var gm = session.game_match()
	var need: int = gm.min_players if gm else 2
	var mine = me()
	var ready_count := 0
	for r in rows:
		if r.ready:
			ready_count += 1
	D.backdrop(ci)
	var mode := "TEAM DEATHMATCH" if gm and gm.mode_id == "team_deathmatch" else "DEATHMATCH"
	if gm and gm.mode_id == "bounty":
		mode = "BOUNTY    /    %d PTS" % gm.kill_target
		HudIcons.draw(ci, "crown", Vector2(468, 56), 15, D.GOLD)
		D.type(ci, Vector2(494, 62), "KO   +3", 18, D.GOLD)
	D.heading(ci, "LOBBY", "%s    /    %02d  OF  %02d   READY" % [mode, ready_count, maxi(need, rows.size())])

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

	_tiles.clear()
	D.type(ci, Vector2(50, 512), "CHOOSE YOUR CAR", 16, D.SOFT)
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
		HudIcons.draw_emblem(ci, info.emblem, t.position + Vector2(49, 54), 26, info.accent)
		D.type(ci, t.position + Vector2(91, 34), info.label, 22, D.IVORY, true)
		var rating := bars(v)
		_bar_row(ci, "armor", t.position + Vector2(101, 58), rating.armor, info.accent, 0.89)
		_bar_row(ci, "speed", t.position + Vector2(101, 83), rating.speed, info.accent, 0.89)
	_ready_rect = Rect2(944, 532, 284, 108)
	var on: bool = mine != null and mine.ready
	D.plate(ci, _ready_rect, D.ICE if on else D.GOLD)
	_check(ci, Vector2(1002, 586), 25, D.IVORY)
	D.type(ci, Vector2(1046, 599), "UNREADY" if on else "READY", 33, D.INK, true)
	ci.draw_rect(Rect2(50, 648, 1178, 1), Color(D.IVORY, 0.24))
	var pad := not Input.get_connected_joypads().is_empty()
	D.prompt(ci, Vector2(50, 682), "D-PAD" if pad else "A / D", "CHANGE CAR")
	D.prompt(ci, Vector2(980, 682), "A" if pad else "ENTER", "TOGGLE READY", D.GOLD)

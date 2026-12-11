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

var session: NetSession
var _big: Font
var _overlay: Control
var _stages := {}        ## mp_id -> CarStage
var _shown := {}         ## mp_id -> variant on its stage
var _tiles: Array = []   ## Rect2 per car tile (for clicks)
var _ready_rect := Rect2()
var _clock := 0.0
var u := 1.0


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
	if not visible or not (ev is InputEventKey) or not ev.pressed or ev.echo:
		return
	var m = me()
	if m == null:
		return
	var i := ORDER.find(m.car_variant)
	if ev.keycode in [KEY_A, KEY_LEFT]:
		pick(ORDER[(i + ORDER.size() - 1) % ORDER.size()])
	elif ev.keycode in [KEY_D, KEY_RIGHT]:
		pick(ORDER[(i + 1) % ORDER.size()])
	elif ev.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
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
			st.cam.fov = 30.0
			st.look(Vector3(5.2, 2.2, 6.4), Vector3(0, 0.4, 0))
			add_child(st)
			_stages[r.id] = st
		if _shown.get(r.id, "") != r.car_variant:
			var st2: CarStage = _stages[r.id]
			st2.clear_cars()
			st2.add_car(stats(r.car_variant).look, Vector3.ZERO, 0.0)
			_shown[r.id] = r.car_variant
	for id in _stages.keys():
		if not ids.has(id):
			_stages[id].queue_free()
			_stages.erase(id)
			_shown.erase(id)
	for id in _stages:
		var st3: CarStage = _stages[id]
		if st3.cars.size() > 0 and is_instance_valid(st3.cars[0]):
			st3.cars[0].rotation.y = _clock * 0.6 + float(id)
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


func _draw() -> void:
	var ci := _overlay
	var vp := ci.size
	u = clampf(vp.y / 720.0, 0.5, 3.0)
	var rows := _rows()
	var gm = session.game_match()
	var need: int = gm.min_players if gm else 2
	var mine = me()
	# Header: banner + driver pips (filled = seated, check = ready), no sentences.
	HudIcons.banner(ci, Rect2(-20.0 * u, 26.0 * u, 470.0 * u, 58.0 * u), Color(HudIcons.BLOOD, 0.92), 13, 0.3)
	HudIcons.draw(ci, "garage", Vector2(44.0 * u, 55.0 * u), 17.0 * u, HudIcons.BONE)
	HudIcons.text(ci, _big, Vector2(74.0 * u, 70.0 * u), "LOBBY", int(36.0 * u), HudIcons.BONE)
	var slots := maxi(need, rows.size())
	for i in slots:
		var c := Vector2(vp.x - 40.0 * u - (slots - 1 - i) * 36.0 * u, 55.0 * u)
		if i < rows.size():
			if rows[i].ready:
				_check(ci, c, 13.0 * u, HudIcons.HOT)
			else:
				HudIcons.draw(ci, "car", c, 13.0 * u, HudIcons.BONE)
		else:
			ci.draw_arc(c, 13.0 * u, 0, TAU, 24, Color(1, 1, 1, 0.25), 2.0 * u, true)
	# Driver cards.
	var n := maxi(rows.size(), 1)
	var cw := minf(300.0 * u, (vp.x - 60.0 * u) / float(n) - 16.0 * u)
	var ch := 300.0 * u
	var x0 := vp.x * 0.5 - (cw + 16.0 * u) * n * 0.5 + 8.0 * u
	var y0 := 110.0 * u
	for i in rows.size():
		var r = rows[i]
		var info := stats(r.car_variant)
		var rc := Rect2(x0 + i * (cw + 16.0 * u), y0, cw, ch)
		var you: bool = r.id == session.mp_id
		ci.draw_rect(rc, Color(0.09, 0.075, 0.06))
		ci.draw_rect(rc, HudIcons.HOT if you else Color(1, 1, 1, 0.12), false, (3.0 if you else 1.5) * u)
		ci.draw_rect(Rect2(rc.position, Vector2(rc.size.x, 6.0 * u)), info.accent)
		if r.team != 0:   # team deathmatch: team colour down the card's left edge
			ci.draw_rect(Rect2(rc.position, Vector2(10.0 * u, rc.size.y)), OnlineMode.TEAM_COLORS.get(int(r.team), Color.WHITE))
		var st: CarStage = _stages.get(r.id)
		if st:
			var pr := Rect2(rc.position + Vector2(6.0, 12.0) * u, Vector2(cw - 12.0 * u, (cw - 12.0 * u) * 0.625))
			ci.draw_texture_rect(st.get_texture(), pr, false)
		HudIcons.draw_emblem(ci, info.emblem, rc.position + Vector2(26.0, 34.0) * u, 16.0 * u, info.accent)
		HudIcons.text(ci, _big, rc.position + Vector2(12.0 * u, 214.0 * u), r.name, int(28.0 * u), HudIcons.HOT if you else HudIcons.BONE,
			HORIZONTAL_ALIGNMENT_LEFT, cw - 80.0 * u)
		var b := bars(r.car_variant)
		_bar_row(ci, "armor", rc.position + Vector2(24.0 * u, 244.0 * u), b.armor, info.accent, u)
		_bar_row(ci, "speed", rc.position + Vector2(24.0 * u, 272.0 * u), b.speed, info.accent, u)
		var cc := rc.position + Vector2(cw - 40.0 * u, 250.0 * u)
		if r.ready:
			_check(ci, cc, 28.0 * u, Color(0.45, 1.0, 0.35))
		else:
			_waiting(ci, cc, 28.0 * u)
	# Car choice tiles + READY.
	_tiles.clear()
	var tw := 170.0 * u
	var th := 120.0 * u
	var ty := vp.y - th - 40.0 * u
	var tx := vp.x * 0.5 - (tw * 3.0 + 24.0 * u * 2.0 + 24.0 * u + 150.0 * u) * 0.5
	for i in ORDER.size():
		var v: String = ORDER[i]
		var inf := stats(v)
		var t := Rect2(tx + i * (tw + 24.0 * u), ty, tw, th)
		_tiles.append(t)
		var sel: bool = mine != null and mine.car_variant == v
		ci.draw_rect(t, Color(0.11, 0.09, 0.07) if not sel else Color(inf.accent, 0.28))
		ci.draw_rect(t, inf.accent if sel else Color(1, 1, 1, 0.15), false, (4.0 if sel else 1.5) * u)
		HudIcons.draw_emblem(ci, inf.emblem, t.position + Vector2(tw * 0.5, 34.0 * u), (24.0 if sel else 20.0) * u,
			inf.accent if sel else Color(inf.accent, 0.6))
		var b2 := bars(v)
		_bar_row(ci, "armor", t.position + Vector2(10.0 * u, 76.0 * u), b2.armor, inf.accent, u * 0.9)
		_bar_row(ci, "speed", t.position + Vector2(10.0 * u, 102.0 * u), b2.speed, inf.accent, u * 0.9)
	var rr := Rect2(tx + 3.0 * (tw + 24.0 * u), ty, 150.0 * u, th)
	_ready_rect = rr
	var on: bool = mine != null and mine.ready
	var pulse := 0.6 + 0.4 * sin(_clock * 5.0)
	ci.draw_rect(rr, Color(0.25, 0.6, 0.18) if on else Color(0.11, 0.09, 0.07))
	ci.draw_rect(rr, Color(0.45, 1.0, 0.35) if on else Color(HudIcons.HOT, pulse), false, 4.0 * u)
	_check(ci, rr.get_center(), 40.0 * u, Color(0.45, 1.0, 0.35) if on else Color(HudIcons.BONE, 0.85))
	# Key hints under the tiles: just keycap glyph text.
	HudIcons.text(ci, ThemeDB.fallback_font, Vector2(tx, vp.y - 14.0 * u), "A / D", int(14.0 * u), Color(1, 1, 1, 0.5))
	HudIcons.text(ci, ThemeDB.fallback_font, Vector2(rr.position.x, vp.y - 14.0 * u), "ENTER", int(14.0 * u), Color(1, 1, 1, 0.5))

extends CanvasLayer
class_name OnlineUpgrades

## Shared upgrade bay. Online the server validates spending, offline SalvageField handles it.
## Gear icon + salvage count, then three tiles (armor / speed / firepower) with level pips and the
## next cost as gear pips. Keys 1 / 2 / 3 (or a click) call buy_upgrade; the server checks the
## salvage and applies the effect (armor / firepower in its damage maths, speed in the move cap and,
## here, the car's top speed). Tiles light up when affordable.

const STATS := ["armor", "speed", "firepower"]
const ICONS := {"armor": "armor", "speed": "speed", "firepower": "mg"}
const COLORS := {"armor": Color(0.45, 0.75, 1.0), "speed": Color(1.0, 0.8, 0.2), "firepower": Color(1.0, 0.4, 0.15)}
const MAX_LEVEL := 3          ## rules::UPGRADE_MAX_LEVEL

var field    ## Offline SalvageField, mutually exclusive with a network session.
var session: NetSession
var _overlay: Control
var _tiles: Array = []
var _flash := {}
var _clock := 0.0
var bought := 0               ## buy requests sent (tests read it)


static func cost(level: int) -> int:   ## rules::upgrade_cost
	return 2 + 2 * level


func _init(s: NetSession) -> void:
	session = s
	layer = 12


func _ready() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_PASS
	_overlay.draw.connect(_draw)
	_overlay.gui_input.connect(_on_gui)
	add_child(_overlay)


func salvage() -> int:
	if field:
		return field.game.player.salvage
	var me = session.player(session.mp_id) if session.mp_id else null
	return int(me.salvage) if me else 0


func level(stat: String) -> int:
	if field:
		return field.game.player.upgrades[stat]
	var up = session.upgrades()
	return int(up.get(stat)) if up else 0


func can_buy(stat: String) -> bool:
	if field:
		return field.can_buy(field.game.player, stat)
	var l := level(stat)
	return l < MAX_LEVEL and salvage() >= cost(l)


func buy(stat: String) -> void:
	if (field or session.match_id) and can_buy(stat):
		if field:
			MatchAuthority.current().buy_upgrade(field, field.game.player, stat)
		else:
			session.buy_upgrade(stat)
		bought += 1
		_flash[stat] = _clock


func _unhandled_input(ev: InputEvent) -> void:
	if not visible or not ev.is_pressed() or ev.is_echo():
		return
	var i := -1
	if ev is InputEventKey:
		i = [KEY_1, KEY_2, KEY_3].find(ev.physical_keycode)
	elif ev is InputEventJoypadButton:
		i = [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_Y].find(ev.button_index)
	if i >= 0:
		buy(STATS[i])
		get_viewport().set_input_as_handled()


func _on_gui(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		for i in _tiles.size():
			if _tiles[i].has_point(ev.position):
				buy(STATS[i])


func _process(delta: float) -> void:
	_clock += delta
	if visible:
		_overlay.queue_redraw()


func _draw() -> void:
	var ci := _overlay
	var vp := ci.size
	var u := clampf(vp.y / 720.0, 0.5, 3.0)
	if session:
		_draw_teams(ci, vp, u)
	var sv := salvage()
	var tw := 74.0 * u
	var th := 64.0 * u
	var w := 96.0 * u + 3.0 * (tw + 8.0 * u)
	var x := vp.x * 0.5 - w * 0.5
	var y := vp.y - th - 14.0 * u
	ci.draw_rect(Rect2(x - 8.0 * u, y - 8.0 * u, w + 16.0 * u, th + 16.0 * u), Color(HudIcons.INK, 0.7))
	# Salvage: gear + count.
	var gc := Vector2(x + 26.0 * u, y + th * 0.5)
	HudIcons.draw_emblem(ci, "gear", gc, 18.0 * u, Color(0.75, 0.7, 0.6) if sv == 0 else Color(1.0, 0.85, 0.4))
	HudIcons.text(ci, HudIcons.display_font(), Vector2(x + 50.0 * u, y + th * 0.5 + 12.0 * u), str(sv), int(32.0 * u),
		HudIcons.BONE)
	_tiles.clear()
	for i in STATS.size():
		var st: String = STATS[i]
		var t := Rect2(x + 96.0 * u + i * (tw + 8.0 * u), y, tw, th)
		_tiles.append(t)
		var l := level(st)
		var ok := can_buy(st)
		var col: Color = COLORS[st]
		var f := clampf(1.0 - (_clock - float(_flash.get(st, -9.0))) / 0.5, 0.0, 1.0)
		ci.draw_rect(t, Color(col, 0.25 + 0.5 * f) if ok or f > 0.0 else Color(0.08, 0.07, 0.06, 0.9))
		var pulse := 0.6 + 0.4 * sin(_clock * 6.0)
		ci.draw_rect(t, Color(col, pulse) if ok else Color(1, 1, 1, 0.15), false, (3.0 if ok else 1.5) * u)
		HudIcons.draw(ci, ICONS[st], t.position + Vector2(tw * 0.5, 22.0 * u), 15.0 * u, col if ok or l > 0 else Color(col, 0.45))
		for k in MAX_LEVEL:   # level pips
			var pc := t.position + Vector2(tw * 0.5 + (k - 1) * 16.0 * u, 46.0 * u)
			ci.draw_rect(Rect2(pc - Vector2(6, 4) * u, Vector2(12, 8) * u), col if k < l else Color(1, 1, 1, 0.15))
		if l < MAX_LEVEL:     # next cost as tiny gear pips
			var c := cost(l)
			for k in c:
				var gp := t.position + Vector2(tw * 0.5 + (k - (c - 1) * 0.5) * 7.0 * u, 58.0 * u)
				ci.draw_circle(gp, 2.5 * u, Color(1.0, 0.85, 0.4) if k < sv else Color(1, 1, 1, 0.2))
		var key: String = str(i + 1) if Input.get_connected_joypads().is_empty() else ["UP", "DN", "Y"][i]
		HudIcons.text(ci, ThemeDB.fallback_font, t.position + Vector2(4.0 * u, 12.0 * u), key, int(11.0 * u),
			Color(1, 1, 1, 0.5), HORIZONTAL_ALIGNMENT_LEFT, -1, 0)


## Team deathmatch: two team slabs under the top HUD, team kills vs the kill target, ours first.
func _draw_teams(ci: CanvasItem, vp: Vector2, u: float) -> void:
	var gm = session.game_match()
	if gm == null or gm.mode_id != "team_deathmatch" or not session.match_id:
		return
	var kills := {1: 0, 2: 0}
	for r in session.client.db.match_player.find_by_match_id(session.match_id):
		if kills.has(r.team):
			kills[r.team] += int(r.kills)
	var me = session.player(session.mp_id)
	var mine: int = int(me.team) if me else 1
	var target: int = maxi(int(gm.kill_target), 1)
	var font := HudIcons.display_font()
	for i in 2:
		var t: int = mine if i == 0 else 3 - mine
		var col: Color = OnlineMode.TEAM_COLORS[t]
		var w := 150.0 * u
		var x := vp.x * 0.5 + (-w - 6.0 * u if i == 0 else 6.0 * u)
		var y := 92.0 * u
		ci.draw_rect(Rect2(x, y, w, 34.0 * u), Color(HudIcons.INK, 0.8))
		var f := clampf(float(kills[t]) / float(target), 0.0, 1.0)
		var fill := Rect2(x + (w * (1.0 - f) if i == 0 else 0.0), y, w * f, 34.0 * u)
		ci.draw_rect(fill, Color(col, 0.75))
		ci.draw_rect(Rect2(x, y, w, 34.0 * u), col, false, (3.0 if i == 0 else 1.5) * u)
		HudIcons.draw(ci, "skull", Vector2(x + (w - 18.0 * u if i == 0 else 18.0 * u), y + 17.0 * u), 10.0 * u, HudIcons.BONE)
		HudIcons.text(ci, font, Vector2(x, y + 27.0 * u), str(kills[t]), int(26.0 * u), HudIcons.BONE,
			HORIZONTAL_ALIGNMENT_CENTER, w)

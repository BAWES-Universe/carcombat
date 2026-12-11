extends CanvasLayer

## Combat HUD: health, weapons/Heat costs, round clock, scoreboard, kill feed, and the
## "what hit me?" layer (#4): directional damage arcs, last-attacker marker, lock brackets,
## hit markers, incoming-rocket warning. Plus start / countdown / results screens.
## Functional styling only; meant to be restyled.

var game

var _root: Control
var _overlay: Control
var _font: Font
var _arcs: Array = []        ## [{ang_src: Vector3, t, strength}]
var _feed: Array = []        ## [{text, color, t}]
var _hitmark_t := -10.0
var _hitmark_kill := false
var _msg := ""
var _msg_color := Color.WHITE
var _msg_t := -10.0
var _msg_dur := 1.0
var _sub := ""
var _rockets: Array = []
var _clock := 0.0
var _toasts: Array = []      ## [{text, color, t}] pickup notices (#23)
var _pickups_wired = null

const ORANGE := Color(1.0, 0.55, 0.15)


func _ready() -> void:
	layer = 5
	_font = ThemeDB.fallback_font
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_root.add_child(_overlay)


func _process(delta: float) -> void:
	_clock += delta
	_overlay.queue_redraw()
	_wire_pickups()
	# The driving HUD (speed / Heat / controls hint) only belongs on screen while driving; on the
	# start and results screens it just clutters the corners behind the overlay.
	if game != null and game.main != null:
		var drive_hud = game.main.get_node_or_null("HUD")
		if drive_hud != null:
			drive_hud.visible = game.state == game.COUNTDOWN or game.state == game.PLAYING


# ---------------------------------------------------------------- events

func on_hit(info: Dictionary) -> void:
	var victim = info.get("victim")
	var attacker = info.get("attacker")
	var p = game.player if game else null
	if victim == p and p != null:
		var src: Vector3 = info.get("point", p.car.global_position) - info.get("dir", Vector3.FORWARD) * 10.0
		if attacker != null and is_instance_valid(attacker):
			src = attacker.car.global_position
		var strength := 1.0 if info.get("weapon", "") != "MG" else 0.55
		# Merge with an existing arc from the same attacker so MG streams don't stack 30 arcs.
		for a in _arcs:
			if a.attacker == attacker and attacker != null:
				a.src = src
				a.t = _clock
				a.strength = maxf(a.strength, strength)
				return
		_arcs.append({"attacker": attacker, "src": src, "t": _clock, "strength": strength})
	elif attacker == p and p != null and info.get("amount", 0.0) > 0.0:
		_hitmark_t = _clock
		_hitmark_kill = false


func on_kill(victim, killer, weapon: String) -> void:
	var kname: String = killer.display_name if killer != null else "THE JUNKYARD"
	var kcol: Color = killer.color if killer != null else Color(0.8, 0.8, 0.8)
	_feed.push_front({"killer": kname, "kcol": kcol, "victim": victim.display_name, "vcol": victim.color,
		"weapon": weapon, "t": _clock})
	if _feed.size() > 5:
		_feed.pop_back()
	var p = game.player if game else null
	if killer == p and p != null:
		_hitmark_t = _clock
		_hitmark_kill = true
		flash_message("%s DESTROYED" % victim.display_name, ORANGE, 1.6)
	elif victim == p and p != null:
		flash_message("WRECKED BY %s" % kname, Color(1, 0.3, 0.25), 2.0, "respawning...")


## Pickup notices (#23): your own grabs as toasts over the weapon panel; anyone grabbing the
## power missile goes to the feed, because that is the moment everyone should turn around.
func _wire_pickups() -> void:
	if game == null or game.get("pickups") == null or game.pickups == _pickups_wired:
		return
	_pickups_wired = game.pickups
	if not game.pickups.picked.is_connected(on_pickup):
		game.pickups.picked.connect(on_pickup)


func on_pickup(kind: String, by, _pos: Vector3) -> void:
	var def: Dictionary = game.pickups.KINDS.get(kind, {})
	var col: Color = def.get("color", Color.WHITE)
	var label: String = def.get("label", kind.to_upper())
	var p = game.player if game else null
	if by == p and p != null:
		var sp = p.car.get_node_or_null("Specials")
		var extra := ""
		if sp != null and SpecialWeapons.is_weapon(kind):
			extra = "  x%d" % sp.count(kind)
		_toasts.push_front({"text": "+ " + label + extra, "color": col, "t": _clock})
		if _toasts.size() > 4:
			_toasts.pop_back()
	if kind == "power" and by != null:
		_feed.push_front({"killer": by.display_name, "kcol": by.color, "victim": "",
			"vcol": col, "weapon": "GOT THE POWER MISSILE", "t": _clock})
		if _feed.size() > 5:
			_feed.pop_back()


func _draw_specials(vp: Vector2, p) -> void:
	var sp = p.car.get_node_or_null("Specials")
	var w := 330.0
	var x := vp.x - w - 32.0
	var y := vp.y - 150.0
	_overlay.draw_rect(Rect2(x - 12, y - 34, w + 24, 132), Color(0, 0, 0, 0.35))
	_txt(Vector2(x, y - 12), "SPECIAL  [E / RB]   NEXT [Q / D-PAD]", 13, Color(1, 1, 1, 0.65))
	if sp == null or not sp.has_any():
		_txt(Vector2(x, y + 26), "NONE  -  grab a weapon pad", 20, Color(1, 1, 1, 0.45))
	else:
		var def: Dictionary = SpecialWeapons.WEAPONS[sp.current]
		var col: Color = def.color
		var pulse := 0.85 + 0.15 * sin(_clock * 6.0)
		_txt(Vector2(x, y + 28), def.name, 30, Color(col.r, col.g, col.b, pulse))
		var n: int = sp.count(sp.current)
		for i in n:
			_overlay.draw_rect(Rect2(x + i * 22.0, y + 40, 16, 16), col)
			_overlay.draw_rect(Rect2(x + i * 22.0, y + 40, 16, 16), Color(0, 0, 0, 0.6), false, 1.0)
		var others := ""
		for k in sp.held_list():
			if k != sp.current:
				others += "%s x%d   " % [SpecialWeapons.WEAPONS[k].name, sp.count(k)]
		if others != "":
			_txt(Vector2(x, y + 82), others, 14, Color(1, 1, 1, 0.75))
	if p.stunned > 0.0:
		_txt(Vector2(0, vp.y * 0.5 + 160), "FROZEN!", 40, Color(0.6, 0.95, 1.0), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	# Toasts stack upward from the panel.
	var ty := y - 50.0
	for t in _toasts:
		var age: float = _clock - t.t
		if age > 2.6:
			continue
		var c: Color = t.color
		c.a = clampf((2.6 - age) / 0.5, 0.0, 1.0)
		_txt(Vector2(x, ty), t.text, 24, c)
		ty -= 30.0


func on_rocket(shooter, rocket) -> void:
	_rockets.append(rocket)


func flash_message(text: String, color: Color, dur: float, sub: String = "") -> void:
	_msg = text
	_msg_color = color
	_msg_t = _clock
	_msg_dur = dur
	_sub = sub


# ---------------------------------------------------------------- drawing

func _txt(pos: Vector2, text: String, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, outline := true) -> void:
	if outline:
		_overlay.draw_string_outline(_font, pos, text, align, width, size, 6, Color(0, 0, 0, 0.75 * color.a))
	_overlay.draw_string(_font, pos, text, align, width, size, color)


func _bar(rect: Rect2, frac: float, fill: Color, back := Color(0, 0, 0, 0.5)) -> void:
	_overlay.draw_rect(rect, back)
	_overlay.draw_rect(Rect2(rect.position, Vector2(rect.size.x * clampf(frac, 0.0, 1.0), rect.size.y)), fill)
	_overlay.draw_rect(rect, Color(1, 1, 1, 0.35), false, 1.0)


func _draw_overlay() -> void:
	if game == null or game.player == null:
		return
	var vp := _overlay.size
	var center := vp * 0.5
	var p = game.player
	var cam := _overlay.get_viewport().get_camera_3d()

	if game.state == game.MENU:
		_draw_menu(vp)
		return
	if game.state == game.ENDED:
		# Results own the screen: no armour panel, scoreboard, feed or crosshair behind them.
		_draw_results(vp)
		return

	_draw_world_markers(cam, p)
	_draw_damage_arcs(cam, center, p)
	_draw_player_panel(vp, p)
	_draw_specials(vp, p)
	_draw_round_info(vp)
	_draw_feed(vp)
	_draw_incoming(vp, p)

	# Crosshair + hit marker.
	var cross_col := Color(1, 1, 1, 0.7)
	var cpos := center + Vector2(0, 40)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		_overlay.draw_line(cpos + d * 6.0, cpos + d * 14.0, cross_col, 2.0)
	var hm := _clock - _hitmark_t
	if hm < 0.18 or (_hitmark_kill and hm < 0.5):
		var hc := Color(1, 0.25, 0.2) if _hitmark_kill else Color(1, 1, 1)
		var s := 10.0 if not _hitmark_kill else 16.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_overlay.draw_line(cpos + d * 5.0, cpos + d * s, hc, 3.0)

	# Centre messages.
	if game.state == game.COUNTDOWN:
		var n := int(ceil(game.countdown_left))
		_txt(Vector2(0, center.y - 40), str(n), 120, ORANGE, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		_txt(Vector2(0, center.y + 20), "FIRST TO %d KILLS" % game.kill_target, 28, Color(1, 1, 1, 0.9),
			HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	var mt := _clock - _msg_t
	if mt < _msg_dur:
		var a := clampf((_msg_dur - mt) / 0.3, 0.0, 1.0)
		var c := _msg_color
		c.a = a
		_txt(Vector2(0, center.y - 110), _msg, 44, c, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		if _sub != "":
			_txt(Vector2(0, center.y - 75), _sub, 20, Color(1, 1, 1, 0.8 * a), HORIZONTAL_ALIGNMENT_CENTER, vp.x)


func _draw_world_markers(cam: Camera3D, p) -> void:
	if cam == null:
		return
	# Lock brackets on the current target.
	var t = p.target
	if t != null and is_instance_valid(t) and t.alive:
		var wp: Vector3 = t.car.global_position + Vector3.UP * 0.4
		if not cam.is_position_behind(wp):
			var sp := cam.unproject_position(wp)
			var d := cam.global_position.distance_to(wp)
			var r := clampf(900.0 / maxf(d, 1.0), 18.0, 70.0)
			var col := Color(1.0, 0.85, 0.2, 0.95)
			_brackets(sp, r, col, 3.0)
			_txt(sp + Vector2(r + 6, -r + 14), "LOCK  %dm" % int(d), 15, col)
	# Last attacker marker: red diamond + name while they are on screen (#4).
	var la = p.last_attacker
	if la != null and is_instance_valid(la) and la.alive and _clock - p.last_hit_time < 4.0:
		var wp2: Vector3 = la.car.global_position + Vector3.UP * 3.0
		if not cam.is_position_behind(wp2):
			var sp2 := cam.unproject_position(wp2)
			var pulse := 0.6 + 0.4 * sin(_clock * 12.0)
			var rc := Color(1.0, 0.2, 0.15, pulse)
			var pts := PackedVector2Array([sp2 + Vector2(0, -12), sp2 + Vector2(10, 0), sp2 + Vector2(0, 12), sp2 + Vector2(-10, 0)])
			_overlay.draw_colored_polygon(pts, rc)
			_txt(sp2 + Vector2(-100, -18), "HIT YOU: " + la.display_name, 16, Color(1, 0.35, 0.3), HORIZONTAL_ALIGNMENT_CENTER, 200)


func _brackets(c: Vector2, r: float, col: Color, w: float) -> void:
	var l := r * 0.45
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := c + Vector2(sx * r, sy * r)
			_overlay.draw_line(corner, corner - Vector2(sx * l, 0), col, w)
			_overlay.draw_line(corner, corner - Vector2(0, sy * l), col, w)


func _draw_damage_arcs(cam: Camera3D, center: Vector2, p) -> void:
	if cam == null:
		return
	var keep: Array = []
	for a in _arcs:
		var age: float = _clock - a.t
		if age > 1.3:
			continue
		keep.append(a)
		var local: Vector3 = cam.global_transform.affine_inverse() * (a.src as Vector3)
		var ang := atan2(local.x, -local.z)   # 0 = ahead (top), +right
		var alpha: float = clampf(1.0 - age / 1.3, 0.0, 1.0) * (0.55 + 0.45 * a.strength)
		var rad := 170.0
		var base := ang - PI * 0.5     # draw_arc: 0 rad = +x (right); screen up is -PI/2
		var spread := deg_to_rad(22.0 + 14.0 * a.strength)
		_overlay.draw_arc(center, rad, base - spread, base + spread, 24, Color(1, 0.15, 0.1, alpha), 10.0, true)
		var tip := center + Vector2(cos(base), sin(base)) * (rad + 18.0)
		var side := Vector2(cos(base + PI * 0.5), sin(base + PI * 0.5)) * 11.0
		var inner := center + Vector2(cos(base), sin(base)) * (rad + 4.0)
		_overlay.draw_colored_polygon(PackedVector2Array([tip, inner + side, inner - side]), Color(1, 0.2, 0.1, alpha))
		if a.attacker != null and is_instance_valid(a.attacker):
			var lp := center + Vector2(cos(base), sin(base)) * (rad + 40.0)
			_txt(lp + Vector2(-60, 6), a.attacker.display_name, 15, Color(1, 0.5, 0.45, alpha), HORIZONTAL_ALIGNMENT_CENTER, 120)
	_arcs = keep


func _draw_player_panel(vp: Vector2, p) -> void:
	var x := 32.0
	var y := vp.y - 205.0
	var frac: float = p.health / p.max_health
	var hcol := Color(0.3, 0.95, 0.4).lerp(Color(1, 0.2, 0.15), 1.0 - frac)
	_txt(Vector2(x, y), "ARMOR", 16, Color(1, 1, 1, 0.8))
	_bar(Rect2(x, y + 8, 300, 20), frac, hcol)
	_txt(Vector2(x + 308, y + 25), "%d" % int(ceil(maxf(p.health, 0.0))), 20, hcol)
	if p.shield > 0.0:
		_txt(Vector2(x + 360, y + 25), "SHIELD", 16, Color(0.5, 0.85, 1.0))
	var heat: float = p.car.heat
	var cost: float = p.rocket_heat_cost
	var rockets := int(heat / cost)
	var rc := ORANGE if rockets > 0 else Color(0.6, 0.6, 0.6)
	_txt(Vector2(x, y + 56), "MG  [LMB / J]  free", 17, Color(1, 1, 1, 0.9))
	_txt(Vector2(x, y + 80), "ROCKETS  [RMB / K]  x%d   (%d HEAT each)" % [rockets, int(cost)], 17, rc)
	var nitro_col := Color(0.4, 0.8, 1.0) if p.car.nitro_active else Color(1, 1, 1, 0.6)
	_txt(Vector2(x, y + 104), "NITRO  [SHIFT]  burns HEAT" + ("   >>> BOOST" if p.car.nitro_active else ""), 17, nitro_col)
	_txt(Vector2(x, y + 128), "Drift + land MG hits = HEAT", 14, Color(1, 0.8, 0.5, 0.7))


func _draw_round_info(vp: Vector2) -> void:
	var tl: float = maxf(game.time_left, 0.0)
	var clock := "%d:%02d" % [int(tl) / 60, int(tl) % 60]
	_txt(Vector2(0, 44), clock, 34, Color(1, 1, 1, 0.95), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	_txt(Vector2(0, 66), "DEATHMATCH  ·  FIRST TO %d" % game.kill_target, 14, Color(1, 0.85, 0.6, 0.8), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	# Scoreboard (top right).
	var x := vp.x - 250.0
	var y := 34.0
	_overlay.draw_rect(Rect2(x - 12, y - 22, 236, 26 + 22 * game.combatants.size()), Color(0, 0, 0, 0.35))
	_txt(Vector2(x, y), "DRIVER", 14, Color(1, 1, 1, 0.6))
	_txt(Vector2(x + 140, y), "K", 14, Color(1, 1, 1, 0.6))
	_txt(Vector2(x + 180, y), "D", 14, Color(1, 1, 1, 0.6))
	for c in game.standings():
		y += 22.0
		var col: Color = c.color.lightened(0.25)
		if not c.alive:
			col.a = 0.45
		var nm: String = c.display_name
		_txt(Vector2(x, y), nm, 17, col)
		_txt(Vector2(x + 140, y), str(c.kills), 17, Color(1, 1, 1))
		_txt(Vector2(x + 180, y), str(c.deaths), 17, Color(1, 1, 1, 0.7))


func _draw_feed(vp: Vector2) -> void:
	var y: float = 60.0 + 22.0 * game.combatants.size() + 20.0
	var x := vp.x - 330.0
	for e in _feed:
		var age: float = _clock - e.t
		if age > 6.0:
			continue
		var a := clampf((6.0 - age) / 0.6, 0.0, 1.0)
		var kc: Color = e.kcol.lightened(0.25)
		kc.a = a
		var vc: Color = e.vcol.lightened(0.25)
		vc.a = a
		var tag := "  [%s]  " % e.weapon
		var w1 := _font.get_string_size(e.killer, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var w2 := _font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var total := w1 + w2 + _font.get_string_size(e.victim, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var sx := vp.x - 24.0 - total
		_overlay.draw_rect(Rect2(sx - 8, y - 17, total + 16, 23), Color(0, 0, 0, 0.35 * a))
		_txt(Vector2(sx, y), e.killer, 16, kc)
		_txt(Vector2(sx + w1, y), tag, 14, Color(1, 0.8, 0.5, a))
		_txt(Vector2(sx + w1 + w2, y), e.victim, 16, vc)
		y += 27.0


func _draw_incoming(vp: Vector2, p) -> void:
	var keep: Array = []
	var warn := false
	for r in _rockets:
		if not is_instance_valid(r) or r.is_queued_for_deletion():
			continue
		keep.append(r)
		if r.target == p and r.global_position.distance_to(p.car.global_position) < 55.0:
			warn = true
	_rockets = keep
	if warn and fmod(_clock, 0.3) < 0.2:
		_txt(Vector2(0, vp.y * 0.5 + 120), "!  INCOMING ROCKET  !", 26, Color(1, 0.3, 0.2), HORIZONTAL_ALIGNMENT_CENTER, vp.x)


func _draw_menu(vp: Vector2) -> void:
	_overlay.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.05, 0.03, 0.02, 0.45))
	var cy := vp.y * 0.30
	# Card behind the text so it reads over a busy arena.
	_overlay.draw_rect(Rect2(vp.x * 0.5 - 470.0, cy - 92.0, 940.0, 400.0), Color(0.03, 0.02, 0.015, 0.62))
	_overlay.draw_rect(Rect2(vp.x * 0.5 - 470.0, cy - 92.0, 940.0, 4.0), ORANGE)
	_txt(Vector2(0, cy), "JUNKYARD HEAT", 86, ORANGE, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	_txt(Vector2(0, cy + 44), "car combat in a Kuwait desert junkyard", 22, Color(1, 0.9, 0.75, 0.85), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	var lines := [
		"W / S  throttle      A / D  steer      SPACE  jump · flip      CTRL  powerslide · air roll",
		"LMB / J  machine gun      RMB / K  rocket (costs Heat)      SHIFT  boost (burns Heat)",
		"Drifting and landing machine-gun hits charge Heat. Spend it or lose it.",
		"Deathmatch vs %d bots  ·  first to %d kills  ·  %d minutes" % [game.bots.size(), game.kill_target, int(game.round_time / 60.0)],
	]
	var y := cy + 120.0
	for l in lines:
		_txt(Vector2(0, y), l, 19, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		y += 30.0
	var pulse := 0.65 + 0.35 * sin(_clock * 4.0)
	_txt(Vector2(0, y + 40), "PRESS  ENTER  TO  FIGHT", 34, Color(1, 1, 1, pulse), HORIZONTAL_ALIGNMENT_CENTER, vp.x)


func _draw_results(vp: Vector2) -> void:
	_overlay.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.05, 0.03, 0.02, 0.5))
	_overlay.draw_rect(Rect2(vp.x * 0.5 - 330.0, vp.y * 0.28 - 88.0, 660.0, 430.0), Color(0.03, 0.02, 0.015, 0.62))
	_overlay.draw_rect(Rect2(vp.x * 0.5 - 330.0, vp.y * 0.28 - 88.0, 660.0, 4.0), ORANGE)
	var w = game.winner
	var title := "ROUND OVER"
	var tc := ORANGE
	if w != null:
		title = "YOU WIN" if w == game.player else "%s WINS" % w.display_name
		tc = w.color.lightened(0.3)
	var cy := vp.y * 0.28
	_txt(Vector2(0, cy), title, 80, tc, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	var y := cy + 70.0
	var x := vp.x * 0.5 - 170.0
	_txt(Vector2(x, y), "DRIVER", 16, Color(1, 1, 1, 0.6))
	_txt(Vector2(x + 200, y), "KILLS", 16, Color(1, 1, 1, 0.6))
	_txt(Vector2(x + 280, y), "DEATHS", 16, Color(1, 1, 1, 0.6))
	var rank := 1
	for c in game.standings():
		y += 32.0
		_txt(Vector2(x - 40, y), "%d." % rank, 22, Color(1, 1, 1, 0.7))
		_txt(Vector2(x, y), c.display_name, 22, c.color.lightened(0.3))
		_txt(Vector2(x + 200, y), str(c.kills), 22, Color(1, 1, 1))
		_txt(Vector2(x + 280, y), str(c.deaths), 22, Color(1, 1, 1, 0.75))
		rank += 1
	_txt(Vector2(0, y + 70), "PRESS  ENTER  TO  PLAY AGAIN", 30, Color(1, 1, 1), HORIZONTAL_ALIGNMENT_CENTER, vp.x)

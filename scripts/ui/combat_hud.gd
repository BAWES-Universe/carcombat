extends CanvasLayer

## Combat HUD, visual-first (#32, docs/ui-design-brief.md). Twisted Metal-style layout:
##  - bottom-left: live portrait of your car inside a segmented health ring, Heat arc (turbo +
##    rocket fuel, one tick per rocket), shield arc, speed
##  - bottom-right: special-weapon carousel (big current icon, ammo pips, prev/next smaller) and
##    the always-on sidearms (MG, Heat rockets as pips)
##  - top-right: heading-up radar (enemies as coloured arrows, pads by icon, the Crown)
##  - top-centre: clock slab, your kill pips vs the target, leader chip
##  - top-left: icon kill feed (attacker, weapon glyph, victim)
##  - world: lock-on reticle with target name + health, health bars over on-screen enemies,
##    directional damage arcs, last-attacker marker, incoming-missile warning
##  - pickups pop as icons with a flash; results hand over to ResultsScreen (3D podium)
## Event API is unchanged: on_hit / on_kill / on_pickup / on_rocket / flash_message.

const RESULTS := preload("res://scripts/ui/results_screen.gd")
const ORANGE := Color(1.0, 0.55, 0.15)
const INK := HudIcons.INK
const RADAR_RANGE := 95.0

var game

var _root: Control
var _overlay: Control
var _font: Font
var _big: Font
var _arcs: Array = []        ## [{attacker, src, t, strength}]
var _feed: Array = []        ## [{killer, kcol, victim, vcol, weapon, t}]
var _hitmark_t := -10.0
var _hitmark_kill := false
var _msg := ""
var _msg_color := Color.WHITE
var _msg_t := -10.0
var _msg_dur := 1.0
var _sub := ""
var _msg_icon := ""
var _rockets: Array = []
var _clock := 0.0
var _pops: Array = []        ## [{kind, t, at_cluster}] pickup icon pops
var _pickups_wired = null
var _hurt_t := -10.0
var _health_prev := -1.0
var _stage: CarStage
var _portrait_variant := ""
var _results = null
var u := 1.0                 ## UI scale: 1.0 at 1080p, 0.667 at 720p


func _ready() -> void:
	layer = 5
	_font = ThemeDB.fallback_font
	_big = HudIcons.display_font()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_overlay)
	_root.add_child(_overlay)
	_stage = CarStage.new()
	_stage.name = "PortraitStage"
	_stage.size = Vector2i(256, 256)
	_stage.look(Vector3(3.6, 1.55, -4.4), Vector3(0, 0.25, 0))
	add_child(_stage)


func _process(delta: float) -> void:
	_clock += delta
	_overlay.queue_redraw()
	_wire_pickups()
	if game == null:
		return
	# The text driving HUD (hud.gd) is superseded by the cluster; keep it off while this HUD runs.
	if game.main != null:
		var drive_hud = game.main.get_node_or_null("HUD")
		if drive_hud != null:
			drive_hud.visible = false
	_update_portrait()
	_update_tags()
	_update_results()
	if game.player != null:
		var h: float = game.player.health
		if _health_prev >= 0.0 and h < _health_prev - 0.5:
			_hurt_t = _clock
		_health_prev = h


func _update_portrait() -> void:
	var v := "hero"
	var vis = game.player_car.get_node_or_null("Visual") if game.player_car else null
	if vis != null and vis.get("variant") != null:
		v = vis.variant
	if v == _portrait_variant:
		return
	_portrait_variant = v
	_stage.clear_cars()
	_stage.add_car(v, Vector3.ZERO, 0.0)
	_stage.render_target_update_mode = SubViewport.UPDATE_ONCE


## Enemy Label3D name tags ("NAME / ||||||....") are replaced by drawn health bars.
func _update_tags() -> void:
	for c in game.combatants:
		var t = c.get("_tag")
		if t != null and is_instance_valid(t):
			t.visible = false


func _update_results() -> void:
	var ended: bool = game.state == game.ENDED
	if ended and _results == null:
		_results = RESULTS.new()
		_results.name = "ResultsScreen"
		_results.game = game
		add_child(_results)
	elif not ended and _results != null:
		_results.queue_free()
		_results = null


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
	var kname: String = killer.display_name if killer != null else ""
	var kcol: Color = killer.color if killer != null else Color(0.8, 0.8, 0.8)
	_feed.push_front({"killer": kname, "kcol": kcol, "victim": victim.display_name, "vcol": victim.color,
		"weapon": HudIcons.kind_for_weapon(weapon), "t": _clock})
	if _feed.size() > 5:
		_feed.pop_back()
	var p = game.player if game else null
	if killer == p and p != null:
		_hitmark_t = _clock
		_hitmark_kill = true
		flash_message(victim.display_name, victim.color.lightened(0.3), 1.6, "", "skull")
	elif victim == p and p != null:
		flash_message(kname if kname != "" else "WRECKED", kcol.lightened(0.3), 2.0, "", "wreck")


func _wire_pickups() -> void:
	if game == null or game.get("pickups") == null or game.pickups == _pickups_wired:
		return
	_pickups_wired = game.pickups
	if not game.pickups.picked.is_connected(on_pickup):
		game.pickups.picked.connect(on_pickup)


func on_pickup(kind: String, by, _pos: Vector3) -> void:
	var p = game.player if game else null
	if by == p and p != null:
		_pops.push_front({"kind": kind, "t": _clock, "at_cluster": not SpecialWeapons.is_weapon(kind)})
		if _pops.size() > 3:
			_pops.pop_back()
	if kind == "power" and by != null:
		_feed.push_front({"killer": by.display_name, "kcol": by.color, "victim": "", "vcol": Color.WHITE,
			"weapon": "power", "t": _clock})
		if _feed.size() > 5:
			_feed.pop_back()


func on_rocket(_shooter, rocket) -> void:
	_rockets.append(rocket)


func flash_message(text: String, color: Color, dur: float, sub: String = "", icon: String = "") -> void:
	_msg = text
	_msg_color = color
	_msg_t = _clock
	_msg_dur = dur
	_sub = sub
	_msg_icon = icon


# ---------------------------------------------------------------- drawing

func _txt(pos: Vector2, text: String, size: float, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, font: Font = null) -> void:
	HudIcons.text(_overlay, font if font else _font, pos, text, int(size), color, align, width, maxi(3, int(size * 0.22)))


func _draw_overlay() -> void:
	if game == null or game.player == null:
		return
	var vp := _overlay.size
	u = clampf(vp.y / 1080.0, 0.5, 2.0)
	var center := vp * 0.5
	var p = game.player
	var cam := _overlay.get_viewport().get_camera_3d()

	if game.state == game.MENU:
		if game is OnlineMode:
			_overlay.draw_rect(Rect2(Vector2.ZERO,vp),Color("060812ac"))
			_txt(Vector2(0,center.y),game.lobby_status,58*u,HudIcons.BONE,HORIZONTAL_ALIGNMENT_CENTER,vp.x,_big)
			_txt(Vector2(0,center.y+60*u),game.map.display_name.to_upper()+"     /     ESC   MENU",28*u,ORANGE,HORIZONTAL_ALIGNMENT_CENTER,vp.x,_big)
			return
		if game.main == null or game.main.get_node_or_null("TitleScreen") == null:
			_draw_menu_fallback(vp)
		return
	if game.state == game.ENDED:
		return   # ResultsScreen owns the screen

	_draw_low_health(vp, p)
	_draw_world_markers(cam, p)
	_draw_damage_arcs(cam, center, p)
	_draw_cluster(vp, p)
	_draw_carousel(vp, p)
	_draw_radar(vp, p)
	_draw_round_info(vp, p)
	_draw_feed(vp)
	_draw_incoming(vp, p)
	_draw_pops(vp)

	# Crosshair + hit marker.
	var cpos := center + Vector2(0, 40) * u
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		_overlay.draw_line(cpos + d * 7.0 * u, cpos + d * 16.0 * u, Color(INK, 0.6), 4.0 * u)
		_overlay.draw_line(cpos + d * 7.0 * u, cpos + d * 16.0 * u, Color(1, 1, 1, 0.8), 2.0 * u)
	var hm := _clock - _hitmark_t
	if hm < 0.18 or (_hitmark_kill and hm < 0.5):
		var hc := Color(1, 0.25, 0.2) if _hitmark_kill else Color(1, 1, 1)
		var s := (10.0 if not _hitmark_kill else 18.0) * u
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_overlay.draw_line(cpos + d * 5.0 * u, cpos + d * s, hc, 3.0 * u)

	if game.state == game.COUNTDOWN:
		var n := int(ceil(game.countdown_left))
		var frac: float = game.countdown_left - floor(game.countdown_left)
		var sc: float = 1.0 + 0.35 * frac
		_overlay.draw_circle(center + Vector2(0, -60) * u, 120.0 * u, Color(INK, 0.55))
		HudIcons.ring(_overlay, center + Vector2(0, -60) * u, 120.0 * u, 10.0 * u, 3, float(n) / 3.0,
			ORANGE, Color(1, 1, 1, 0.12))
		_txt(Vector2(0, center.y - 60.0 * u + 62.0 * u * sc), str(n), 170.0 * u * sc, ORANGE,
			HORIZONTAL_ALIGNMENT_CENTER, vp.x, _big)
		var kx := center.x - 70.0 * u
		HudIcons.draw(_overlay, "skull", Vector2(kx, center.y + 110.0 * u), 18.0 * u, HudIcons.BONE)
		_txt(Vector2(kx + 30.0 * u, center.y + 124.0 * u), "x %d" % game.kill_target, 38.0 * u, HudIcons.BONE,
			HORIZONTAL_ALIGNMENT_LEFT, -1, _big)
	var mt := _clock - _msg_t
	if mt < _msg_dur:
		var a := clampf((_msg_dur - mt) / 0.3, 0.0, 1.0)
		var pop := 1.0 + 0.5 * clampf(1.0 - mt / 0.15, 0.0, 1.0)
		var c := _msg_color
		c.a = a
		var y := center.y - 150.0 * u
		if _msg_icon != "":
			HudIcons.draw(_overlay, _msg_icon, Vector2(center.x, y - 40.0 * u), 34.0 * u * pop,
				Color(HudIcons.BONE if _msg_icon == "skull" else Color(1, 0.35, 0.25), a))
			y += 18.0 * u
		_txt(Vector2(0, y + 20.0 * u), _msg, 52.0 * u * pop, c, HORIZONTAL_ALIGNMENT_CENTER, vp.x, _big)
		if _sub != "":
			_txt(Vector2(0, y + 52.0 * u), _sub, 20.0 * u, Color(1, 1, 1, 0.8 * a), HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	if p.stunned > 0.0:
		HudIcons.draw(_overlay, "freeze", center + Vector2(0, 150) * u, (40.0 + 6.0 * sin(_clock * 10.0)) * u,
			Color(0.6, 0.95, 1.0, 0.9))


func _draw_low_health(vp: Vector2, p) -> void:
	var frac: float = clampf(p.health / p.max_health, 0.0, 1.0)
	var hurt := clampf(1.0 - (_clock - _hurt_t) / 0.35, 0.0, 1.0)
	var low := clampf((0.35 - frac) / 0.35, 0.0, 1.0) * (0.55 + 0.45 * sin(_clock * 6.0))
	var a := maxf(hurt * 0.35, low * 0.38)
	if a <= 0.01 or not p.alive:
		return
	var e := 90.0 * u
	var red := Color(0.7, 0.02, 0.0, a)
	var clear := Color(0.7, 0.02, 0.0, 0.0)
	var cols := PackedColorArray([red, red, clear, clear])
	_overlay.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(vp.x, 0), Vector2(vp.x - e, e), Vector2(e, e)]), cols)
	_overlay.draw_polygon(PackedVector2Array([Vector2(0, vp.y), Vector2(vp.x, vp.y), Vector2(vp.x - e, vp.y - e), Vector2(e, vp.y - e)]), cols)
	_overlay.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(0, vp.y), Vector2(e, vp.y - e), Vector2(e, e)]), cols)
	_overlay.draw_polygon(PackedVector2Array([Vector2(vp.x, 0), Vector2(vp.x, vp.y), Vector2(vp.x - e, vp.y - e), Vector2(vp.x - e, e)]), cols)


# --------------------------------------------------------- bottom-left cluster

func _draw_cluster(vp: Vector2, p) -> void:
	var c := Vector2(200.0 * u, vp.y - 196.0 * u)
	var frac: float = clampf(p.health / p.max_health, 0.0, 1.0)
	var a0 := PI * 0.75
	var sweep := PI * 1.5
	# Backplate: dark torn disc + ring tracks.
	_overlay.draw_circle(c, 168.0 * u, Color(INK, 0.55))
	_overlay.draw_arc(c, 168.0 * u, 0, TAU, 48, Color(ORANGE, 0.35), 2.0 * u, true)
	# Portrait clipped to a circle.
	var pr := 96.0 * u
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for i in 40:
		var d := Vector2.from_angle(TAU * i / 40.0)
		pts.append(c + d * pr)
		uvs.append(Vector2(0.5, 0.5) + d * 0.5)
	_overlay.draw_colored_polygon(pts, Color(0.16, 0.09, 0.06, 0.95))
	var tint := Color(1, 1, 1)
	if not p.alive:
		tint = Color(0.35, 0.3, 0.3)
	elif _clock - _hurt_t < 0.12:
		tint = Color(1.6, 0.6, 0.5)
	elif p.stunned > 0.0:
		tint = Color(0.6, 0.9, 1.4)
	_overlay.draw_colored_polygon(pts, tint, uvs, _stage.get_texture())
	_overlay.draw_arc(c, pr, 0, TAU, 48, Color(INK, 0.9), 5.0 * u, true)
	# Health ring: 24 segments green -> amber -> red; flashes white on a hit.
	var hcol := Color(0.35, 0.95, 0.35)
	if frac < 0.6:
		hcol = Color(1.0, 0.8, 0.15).lerp(Color(0.35, 0.95, 0.35), (frac - 0.3) / 0.3) if frac >= 0.3 else Color(1, 0.2, 0.1).lerp(Color(1.0, 0.8, 0.15), frac / 0.3)
	if _clock - _hurt_t < 0.1:
		hcol = Color(1, 1, 1)
	if frac < 0.3:
		hcol.a = 0.65 + 0.35 * sin(_clock * 9.0)
	HudIcons.ring(_overlay, c, 116.0 * u, 22.0 * u, 24, 1.0, Color(INK, 0.9), Color(INK, 0.9), a0, sweep, 1.0)
	HudIcons.ring(_overlay, c, 116.0 * u, 16.0 * u, 24, frac, hcol, Color(1, 1, 1, 0.08), a0, sweep, 2.6)
	# Shield: cyan ring hugging the portrait.
	if p.shield > 0.0:
		var sf := clampf(p.shield / 3.0, 0.0, 1.0)
		var sc := Color(0.35, 0.85, 1.0, 0.75 + 0.25 * sin(_clock * 8.0))
		_overlay.draw_arc(c, 101.0 * u, -PI * 0.5, -PI * 0.5 + TAU * sf, 48, sc, 6.0 * u, true)
		HudIcons.draw(_overlay, "shield", c + Vector2(-78, -78) * u, 16.0 * u, sc)
	# Heat arc (turbo + rocket fuel), one tick per rocket's worth.
	var car = p.car
	var heat: float = car.heat
	var hmax: float = car.heat_max
	var hf := clampf(heat / hmax, 0.0, 1.0)
	var heat_col := Color(1.0, 0.5, 0.08)
	if car.nitro_active:
		heat_col = Color(0.55, 0.85, 1.0).lerp(Color.WHITE, 0.5 + 0.5 * sin(_clock * 20.0))
	_overlay.draw_arc(c, 143.0 * u, a0, a0 + sweep, 48, Color(INK, 0.9), 14.0 * u, true)
	_overlay.draw_arc(c, 143.0 * u, a0, a0 + sweep, 48, Color(1, 1, 1, 0.07), 9.0 * u, true)
	if hf > 0.005:
		_overlay.draw_arc(c, 143.0 * u, a0, a0 + sweep * hf, 48, heat_col, 9.0 * u, true)
	var cost: float = p.rocket_heat_cost
	var t := cost
	while t < hmax - 0.1:
		var ang := a0 + sweep * (t / hmax)
		var d := Vector2.from_angle(ang)
		_overlay.draw_line(c + d * 135.0 * u, c + d * 151.0 * u, Color(INK, 0.95), 3.0 * u)
		t += cost
	var bolt_at := c + Vector2.from_angle(a0 + sweep * hf) * 143.0 * u
	var bolt_s := 13.0 * u * (1.25 if car.drifting else 1.0) * (1.0 + 0.12 * sin(_clock * 14.0) if car.drifting else 1.0)
	HudIcons.draw(_overlay, "heat", bolt_at, bolt_s, Color(1, 0.85, 0.3) if hf > 0.0 else Color(1, 1, 1, 0.4))
	# Speed in the ring's open bottom.
	var kmh := int(round(absf(car.speed_kmh)))
	_txt(Vector2(c.x - 100.0 * u, c.y + 150.0 * u), str(kmh), 46.0 * u, HudIcons.BONE, HORIZONTAL_ALIGNMENT_CENTER,
		200.0 * u, _big)
	_txt(Vector2(c.x - 100.0 * u, c.y + 170.0 * u), "KM/H", 14.0 * u, Color(1, 1, 1, 0.55), HORIZONTAL_ALIGNMENT_CENTER, 200.0 * u)
	# Emblem badge.
	var info := CarRoster.info(_portrait_variant)
	HudIcons.draw_emblem(_overlay, info.emblem, c + Vector2(84, -84) * u, 24.0 * u, info.accent)
	if not p.alive:
		HudIcons.draw(_overlay, "wreck", c, 46.0 * u, Color(1, 1, 1, 0.85))


# --------------------------------------------------------- bottom-right carousel

func _draw_carousel(vp: Vector2, p) -> void:
	var sp = p.car.get_node_or_null("Specials")
	var c := Vector2(vp.x - 270.0 * u, vp.y - 150.0 * u)
	var held: Array = sp.held_list() if sp != null else []
	var cur: String = sp.current if sp != null else ""
	# Backplate.
	HudIcons.torn_rect(_overlay, Rect2(c - Vector2(240, 92) * u, Vector2(480, 200) * u), Color(INK, 0.5), 31, 7.0 * u)
	var idx := held.find(cur)
	if held.size() > 1:
		var prev: String = held[(idx - 1 + held.size()) % held.size()]
		var nxt: String = held[(idx + 1) % held.size()]
		_slot(c + Vector2(-150, 6) * u, 46.0 * u, prev, sp.count(prev), 0.5)
		_slot(c + Vector2(150, 6) * u, 46.0 * u, nxt, sp.count(nxt), 0.5)
		_txt(c + Vector2(-206, 66) * u, "Q", 16.0 * u, Color(1, 1, 1, 0.5))
	if cur != "":
		_slot(c, 74.0 * u, cur, sp.count(cur), 1.0)
	else:
		# Empty slot: dashed ring + faint pad glyph -> "go get one".
		for i in 12:
			var a := TAU * i / 12.0 + _clock * 0.4
			_overlay.draw_arc(c, 66.0 * u, a, a + TAU / 24.0, 4, Color(1, 1, 1, 0.3), 4.0 * u, true)
		HudIcons.draw(_overlay, "target", c, 30.0 * u, Color(1, 1, 1, 0.25))
	# Sidearms above: MG (infinite) + Heat rockets as pips.
	var y := c.y - 118.0 * u
	var x := c.x - 150.0 * u
	HudIcons.draw(_overlay, "mg", Vector2(x, y), 15.0 * u, HudIcons.color_for("mg"))
	_overlay.draw_arc(Vector2(x + 30.0 * u, y), 6.0 * u, 0, TAU, 12, HudIcons.BONE, 2.5 * u, true)
	_overlay.draw_arc(Vector2(x + 42.0 * u, y), 6.0 * u, 0, TAU, 12, HudIcons.BONE, 2.5 * u, true)
	var cost: float = p.rocket_heat_cost
	var maxr := int(floor(p.car.heat_max / cost))
	var have := int(p.car.heat / cost)
	var rx := x + 110.0 * u
	HudIcons.draw(_overlay, "rocket", Vector2(rx, y), 15.0 * u,
		HudIcons.color_for("rocket") if have > 0 else Color(0.5, 0.5, 0.5, 0.7))
	HudIcons.pips(_overlay, Vector2(rx + 26.0 * u, y - 7.0 * u), have, maxr, Vector2(12, 14) * u, 4.0 * u,
		HudIcons.color_for("rocket"), Color(1, 1, 1, 0.12))


func _slot(c: Vector2, r: float, kind: String, n: int, alpha: float) -> void:
	var col := HudIcons.color_for(kind)
	var pulse := 1.0 if alpha < 1.0 else 0.9 + 0.1 * sin(_clock * 5.0)
	var hexp := PackedVector2Array()
	for i in 6:
		hexp.append(c + Vector2.from_angle(i * TAU / 6.0) * r)
	_overlay.draw_colored_polygon(hexp, Color(INK, 0.85 * alpha))
	var glow := Color(col, 0.22 * alpha * pulse)
	_overlay.draw_circle(c, r * 0.8, glow)
	hexp.append(hexp[0])
	_overlay.draw_polyline(hexp, Color(col, 0.9 * alpha), maxf(2.0, r * 0.06), true)
	HudIcons.draw(_overlay, kind, c, r * 0.58, Color(col, alpha))
	# Ammo pips under the slot.
	var cap: int = SpecialWeapons.WEAPONS[kind].ammo * SpecialWeapons.AMMO_CAP_MULT if SpecialWeapons.WEAPONS.has(kind) else n
	var pw := r * 0.2
	var total_w := cap * pw + (cap - 1) * pw * 0.35
	HudIcons.pips(_overlay, Vector2(c.x - total_w * 0.5, c.y + r + 8.0 * u), n, cap, Vector2(pw, pw * 0.7),
		pw * 0.35, Color(col, alpha), Color(1, 1, 1, 0.1 * alpha))


# --------------------------------------------------------- radar

func _draw_radar(vp: Vector2, p) -> void:
	var r := 118.0 * u
	var c := Vector2(vp.x - r - 34.0 * u, r + 34.0 * u)
	var car: Node3D = p.car
	var fwd := -car.global_transform.basis.z
	var yaw := atan2(fwd.x, -fwd.z)     # 0 = world -Z (north)
	_overlay.draw_circle(c, r + 8.0 * u, Color(INK, 0.7))
	_overlay.draw_circle(c, r, Color(0.12, 0.07, 0.04, 0.55))
	for k in [0.33, 0.66]:
		_overlay.draw_arc(c, r * k, 0, TAU, 40, Color(ORANGE, 0.16), 1.5 * u, true)
	_overlay.draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(ORANGE, 0.12), 1.0)
	_overlay.draw_line(c - Vector2(0, r), c + Vector2(0, r), Color(ORANGE, 0.12), 1.0)
	# Sweep.
	var sw := fmod(_clock * 2.2, TAU)
	for i in 10:
		var a := sw - i * 0.06
		_overlay.draw_line(c, c + Vector2.from_angle(a) * r, Color(ORANGE, 0.16 * (1.0 - i / 10.0)), 3.0 * u)
	_overlay.draw_arc(c, r, 0, TAU, 56, Color(ORANGE, 0.75), 3.0 * u, true)
	var origin := car.global_position
	var to_screen := func(w: Vector3) -> Vector2:
		var d := Vector2(w.x - origin.x, w.z - origin.z)
		var rot := d.rotated(-yaw)
		return rot / RADAR_RANGE * r
	# Crown (arena centre platform).
	var cp: Vector2 = to_screen.call(Vector3.ZERO)
	if cp.length() < r - 10.0 * u:
		HudIcons.draw(_overlay, "crown", c + cp, 11.0 * u, Color(1, 0.8, 0.2, 0.95))
	# Pads.
	if game.pickups != null:
		for s in game.pickups.slots:
			if s.kind == "power":
				continue   # the Crown icon marks it
			var pp: Vector2 = to_screen.call(s.position)
			if pp.length() > r - 8.0 * u:
				continue
			var col := HudIcons.color_for(s.kind)
			col.a = 0.95 if s.ready else 0.25
			HudIcons.draw(_overlay, s.kind, c + pp, 7.0 * u, col)
	# Enemies: arrows in their colour, clamped to the rim when out of range.
	for e in game.combatants:
		if e == p or not e.alive:
			continue
		var ep: Vector2 = to_screen.call(e.car.global_position)
		var edge := false
		if ep.length() > r - 9.0 * u:
			ep = ep.normalized() * (r - 9.0 * u)
			edge = true
		var ef: Vector3 = -e.car.global_transform.basis.z
		var eyaw := atan2(ef.x, -ef.z) - yaw
		var s := (7.0 if edge else 10.0) * u
		var arrow := [Vector2(0, -1.3), Vector2(0.85, 0.9), Vector2(0, 0.45), Vector2(-0.85, 0.9)]
		HudIcons._shape(_overlay, arrow, c + ep, s, e.color.lightened(0.15), eyaw)
		if e == p.target:
			_overlay.draw_arc(c + ep, s * 1.8, 0, TAU, 16, Color(1, 0.85, 0.2), 2.0 * u, true)
	# You.
	HudIcons._shape(_overlay, [Vector2(0, -1.3), Vector2(0.85, 0.9), Vector2(0, 0.45), Vector2(-0.85, 0.9)],
		c, 11.0 * u, Color(1, 1, 1))


# --------------------------------------------------------- top centre

func _draw_round_info(vp: Vector2, p) -> void:
	var tl: float = maxf(game.time_left, 0.0)
	var clock := "%d:%02d" % [int(tl) / 60, int(tl) % 60]
	var cx := vp.x * 0.5
	var w := 420.0 * u
	HudIcons.banner(_overlay, Rect2(cx - w * 0.5, 14.0 * u, w, 74.0 * u), Color(INK, 0.72), 3, 0.35)
	var urgent := tl < 30.0
	var ccol := Color(1, 0.3, 0.2) if urgent and fmod(_clock, 1.0) < 0.5 else HudIcons.BONE
	_txt(Vector2(cx - 80.0 * u, 70.0 * u), clock, 48.0 * u, ccol, HORIZONTAL_ALIGNMENT_CENTER, 160.0 * u, _big)
	# You (left): skull + kills.
	HudIcons.draw(_overlay, "skull", Vector2(cx - 150.0 * u, 50.0 * u), 15.0 * u, p.color)
	_txt(Vector2(cx - 128.0 * u, 66.0 * u), str(p.kills), 40.0 * u, p.color.lightened(0.2), HORIZONTAL_ALIGNMENT_LEFT, -1, _big)
	# Leader (right): crown + their colour + kills (or you, if you lead).
	var st: Array = game.standings()
	var lead = st[0] if st.size() > 0 else null
	if lead != null:
		var other = lead if lead != p else (st[1] if st.size() > 1 else null)
		if other != null:
			var oc: Color = other.color.lightened(0.2)
			HudIcons.draw(_overlay, "crown" if other == lead else "skull", Vector2(cx + 112.0 * u, 50.0 * u), 15.0 * u, oc)
			_txt(Vector2(cx + 132.0 * u, 66.0 * u), str(other.kills), 40.0 * u, oc, HORIZONTAL_ALIGNMENT_LEFT, -1, _big)
	if lead == p and p.kills > 0:
		HudIcons.draw(_overlay, "crown", Vector2(cx - 150.0 * u, 26.0 * u), 11.0 * u, Color(1, 0.8, 0.2))
	# Kill-target pips under the slab.
	var n: int = game.kill_target
	var pw := 18.0 * u
	var gap := 6.0 * u
	var total := n * pw + (n - 1) * gap
	HudIcons.pips(_overlay, Vector2(cx - total * 0.5, 96.0 * u), p.kills, n, Vector2(pw, 7.0 * u), gap,
		p.color, Color(1, 1, 1, 0.14))


# --------------------------------------------------------- kill feed (top-left)

func _draw_feed(_vp: Vector2) -> void:
	var y := 30.0 * u
	var x := 26.0 * u
	var fs := 22.0 * u
	for e in _feed:
		var age: float = _clock - e.t
		if age > 6.0:
			continue
		var a := clampf((6.0 - age) / 0.6, 0.0, 1.0)
		var slide := clampf(age / 0.18, 0.0, 1.0)
		var ox := (1.0 - slide) * -60.0 * u
		var kw := _big.get_string_size(e.killer, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs)).x if e.killer != "" else 22.0 * u
		var vw := _big.get_string_size(e.victim, HORIZONTAL_ALIGNMENT_LEFT, -1, int(fs)).x
		var total := 14.0 * u + kw + 56.0 * u + vw + 14.0 * u
		HudIcons.banner(_overlay, Rect2(x + ox - 6.0 * u, y - 4.0 * u, total + 20.0 * u, 40.0 * u), Color(INK, 0.6 * a), int(e.t * 10.0), 0.3)
		var cx := x + ox + 14.0 * u
		_overlay.draw_rect(Rect2(cx - 10.0 * u, y + 3.0 * u, 5.0 * u, 26.0 * u), Color(e.kcol, a))
		if e.killer != "":
			_txt(Vector2(cx, y + 26.0 * u), e.killer, fs, Color(e.kcol.lightened(0.3), a), HORIZONTAL_ALIGNMENT_LEFT, -1, _big)
		else:
			HudIcons.draw(_overlay, "skull", Vector2(cx + 10.0 * u, y + 16.0 * u), 11.0 * u, Color(0.8, 0.8, 0.8, a))
		cx += kw + 28.0 * u
		var wk: String = e.weapon
		HudIcons.draw(_overlay, wk, Vector2(cx, y + 16.0 * u), 14.0 * u, Color(HudIcons.color_for(wk), a))
		cx += 28.0 * u
		if e.victim != "":
			var vc: Color = e.vcol.lightened(0.2)
			vc = vc.lerp(Color(0.6, 0.6, 0.6), 0.35)
			vc.a = a
			_txt(Vector2(cx, y + 26.0 * u), e.victim, fs, vc, HORIZONTAL_ALIGNMENT_LEFT, -1, _big)
			_overlay.draw_line(Vector2(cx - 2.0 * u, y + 17.0 * u), Vector2(cx + vw + 2.0 * u, y + 17.0 * u), Color(0.85, 0.1, 0.05, a), 3.0 * u)
		y += 46.0 * u


# --------------------------------------------------------- world markers

func _draw_world_markers(cam: Camera3D, p) -> void:
	if cam == null:
		return
	var t = p.target
	# Health bars over every on-screen enemy (replaces the 3D text tags).
	for e in game.combatants:
		if e == p or not e.alive:
			continue
		var wp: Vector3 = e.car.global_position + Vector3.UP * 2.0
		if cam.is_position_behind(wp):
			continue
		var d := cam.global_position.distance_to(wp)
		if d > 120.0 or e == t:
			continue
		var sp := cam.unproject_position(wp)
		if not Rect2(Vector2.ZERO, _overlay.size).grow(64).has_point(sp):
			continue
		var w := clampf(1400.0 / maxf(d, 1.0), 26.0, 64.0) * u
		var hf: float = clampf(e.health / e.max_health, 0.0, 1.0)
		_overlay.draw_rect(Rect2(sp.x - w * 0.5 - 2.0, sp.y - 2.0, w + 4.0, 9.0 * u + 4.0), Color(INK, 0.8))
		_overlay.draw_rect(Rect2(sp.x - w * 0.5, sp.y, w * hf, 9.0 * u), e.color.lightened(0.2))
		_overlay.draw_colored_polygon(PackedVector2Array([sp + Vector2(-6, 13) * u, sp + Vector2(6, 13) * u,
			sp + Vector2(0, 20) * u]), e.color.lightened(0.2))
	# Lock-on reticle on the current target.
	if t != null and is_instance_valid(t) and t.alive:
		var wp: Vector3 = t.car.global_position + Vector3.UP * 0.5
		if not cam.is_position_behind(wp):
			var sp := cam.unproject_position(wp)
			var d := cam.global_position.distance_to(wp)
			var r := clampf(1100.0 / maxf(d, 1.0), 30.0, 90.0) * u
			var col := Color(1.0, 0.25, 0.15)
			var rot := _clock * 1.6
			for i in 4:
				var a := rot + i * PI * 0.5
				var dir := Vector2.from_angle(a)
				var tip := sp + dir * r * 0.72
				var base := sp + dir * r * 1.05
				var side := dir.orthogonal() * r * 0.16
				_overlay.draw_colored_polygon(PackedVector2Array([tip, base + side, base - side]), Color(INK, 0.6))
				_overlay.draw_colored_polygon(PackedVector2Array([tip + dir * 3.0, base + side * 0.7, base - side * 0.7]), col)
			_overlay.draw_arc(sp, r * 1.12, rot * -0.7, rot * -0.7 + PI * 1.4, 32, Color(col, 0.6), 2.5 * u, true)
			# Name chip + segmented health over the target.
			var hf: float = clampf(t.health / t.max_health, 0.0, 1.0)
			var top := sp + Vector2(0, -r * 1.25 - 36.0 * u)
			var nm: String = t.display_name
			var nw := _big.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, int(22.0 * u)).x
			var bw := maxf(nw, 120.0 * u) + 24.0 * u
			HudIcons.banner(_overlay, Rect2(top.x - bw * 0.5, top.y - 26.0 * u, bw, 50.0 * u), Color(INK, 0.75), 11, 0.3)
			_overlay.draw_rect(Rect2(top.x - bw * 0.5 + 8.0 * u, top.y - 20.0 * u, 5.0 * u, 38.0 * u), t.color)
			_txt(Vector2(top.x - nw * 0.5, top.y - 1.0 * u), nm, 22.0 * u, t.color.lightened(0.35), HORIZONTAL_ALIGNMENT_LEFT, -1, _big)
			var segw := (bw - 40.0 * u) / 10.0
			for i in 10:
				var on := float(i) < hf * 10.0
				var hc := Color(1, 0.25, 0.15) if hf < 0.3 else Color(1, 0.85, 0.2) if hf < 0.6 else Color(0.4, 0.95, 0.35)
				_overlay.draw_rect(Rect2(top.x - bw * 0.5 + 22.0 * u + i * segw, top.y + 8.0 * u, segw - 3.0 * u, 9.0 * u),
					hc if on else Color(1, 1, 1, 0.12))
			# Distance as a small tag under the reticle (number only).
			_txt(Vector2(sp.x - 40.0 * u, sp.y + r * 1.15 + 22.0 * u), "%dm" % int(d), 16.0 * u, Color(col, 0.9),
				HORIZONTAL_ALIGNMENT_CENTER, 80.0 * u)
	# Last attacker: pulsing red diamond while they are on screen.
	var la = p.last_attacker
	if la != null and is_instance_valid(la) and la.alive and _clock - p.last_hit_time < 4.0 and la != t:
		var wp2: Vector3 = la.car.global_position + Vector3.UP * 3.2
		if not cam.is_position_behind(wp2):
			var sp2 := cam.unproject_position(wp2)
			var pulse := 0.6 + 0.4 * sin(_clock * 12.0)
			var s := 13.0 * u
			_overlay.draw_colored_polygon(PackedVector2Array([sp2 + Vector2(0, -s), sp2 + Vector2(s * 0.8, 0),
				sp2 + Vector2(0, s), sp2 + Vector2(-s * 0.8, 0)]), Color(1.0, 0.2, 0.15, pulse))


func _draw_damage_arcs(cam: Camera3D, center: Vector2, _p) -> void:
	if cam == null:
		return
	var keep: Array = []
	for a in _arcs:
		var age: float = _clock - a.t
		if age > 1.3:
			continue
		keep.append(a)
		var local: Vector3 = cam.global_transform.affine_inverse() * (a.src as Vector3)
		var ang := atan2(local.x, -local.z)
		var alpha: float = clampf(1.0 - age / 1.3, 0.0, 1.0) * (0.55 + 0.45 * a.strength)
		var rad := 190.0 * u
		var base := ang - PI * 0.5
		var spread := deg_to_rad(22.0 + 14.0 * a.strength)
		_overlay.draw_arc(center, rad, base - spread, base + spread, 24, Color(1, 0.15, 0.1, alpha), 12.0 * u, true)
		var tip := center + Vector2(cos(base), sin(base)) * (rad + 22.0 * u)
		var side := Vector2(cos(base + PI * 0.5), sin(base + PI * 0.5)) * 13.0 * u
		var inner := center + Vector2(cos(base), sin(base)) * (rad + 5.0 * u)
		_overlay.draw_colored_polygon(PackedVector2Array([tip, inner + side, inner - side]), Color(1, 0.2, 0.1, alpha))
	_arcs = keep


func _draw_incoming(vp: Vector2, p) -> void:
	var keep: Array = []
	var warn := false
	for r in _rockets:
		if not is_instance_valid(r) or r.is_queued_for_deletion():
			continue
		keep.append(r)
		if r.get("target") == p and r.global_position.distance_to(p.car.global_position) < 55.0:
			warn = true
	_rockets = keep
	if warn and fmod(_clock, 0.3) < 0.2:
		var c := Vector2(vp.x * 0.5, vp.y * 0.5 + 140.0 * u)
		var s := 34.0 * u
		_overlay.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 1.1, s * 0.8),
			c + Vector2(-s * 1.1, s * 0.8)]), Color(1, 0.2, 0.1, 0.9))
		HudIcons.draw(_overlay, "rocket", c + Vector2(0, 6) * u, 15.0 * u, HudIcons.BONE)


func _draw_pops(vp: Vector2) -> void:
	for pop in _pops:
		var age: float = _clock - pop.t
		if age > 1.0:
			continue
		var c := Vector2(200.0 * u, vp.y - 196.0 * u) if pop.at_cluster else Vector2(vp.x - 270.0 * u, vp.y - 150.0 * u)
		var col := HudIcons.color_for(pop.kind)
		var k := clampf(age / 0.25, 0.0, 1.0)
		var a := clampf((1.0 - age) / 0.4, 0.0, 1.0)
		# Burst lines + white flash, then the icon settles.
		for i in 12:
			var d := Vector2.from_angle(i * TAU / 12.0 + 0.1)
			_overlay.draw_line(c + d * (60.0 + 90.0 * k) * u, c + d * (80.0 + 140.0 * k) * u, Color(col, a * 0.8), 5.0 * u)
		if age < 0.12:
			_overlay.draw_circle(c, 110.0 * u, Color(1, 1, 1, 0.5 * (1.0 - age / 0.12)))
		var s := lerpf(120.0, 60.0, k) * u
		HudIcons.draw(_overlay, pop.kind, c + Vector2(0, -150.0 * u * k), s * 0.6, Color(col, a))


func _draw_menu_fallback(vp: Vector2) -> void:
	# Tools/tests that run the deathmatch without the front end: logo + ENTER keycap.
	_overlay.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.03, 0.02, 0.015, 0.45))
	var cy := vp.y * 0.42
	HudIcons.banner(_overlay, Rect2(vp.x * 0.5 - 420.0 * u, cy - 80.0 * u, 840.0 * u, 120.0 * u), Color(HudIcons.BLOOD, 0.9), 5, 0.3)
	_txt(Vector2(0, cy + 6.0 * u), "JUNKYARD HEAT", 92.0 * u, HudIcons.BONE, HORIZONTAL_ALIGNMENT_CENTER, vp.x, _big)
	var pulse := 0.6 + 0.4 * sin(_clock * 4.0)
	var k := Rect2(vp.x * 0.5 - 70.0 * u, cy + 80.0 * u, 140.0 * u, 50.0 * u)
	_overlay.draw_rect(k, Color(HudIcons.BONE, pulse))
	_txt(Vector2(k.position.x, k.position.y + 36.0 * u), "ENTER", 26.0 * u, INK, HORIZONTAL_ALIGNMENT_CENTER, k.size.x, null)

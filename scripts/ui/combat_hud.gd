extends CanvasLayer

## The portrait viewport is refreshed only when the car variant changes.
## Game events enqueue short-lived feedback. Screen-space markers never change simulation.
const D := preload("res://scripts/ui/race_instruments.gd")
const RADAR_RADIUS := 72.0
const ARROW := [Vector2(0, -1.3), Vector2(0.9, 0.95), Vector2(0, 0.5), Vector2(-0.9, 0.95)]
const RESULTS := preload("res://scripts/ui/results_screen.gd")
const RADAR_RANGE := 95.0
const ROUTES := {"shuwaikh": "Hoist", "souq": "SpiceGate", "mutla": "ServiceGate"}

var game

var _root: Control
var _overlay: Control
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
var _pops: Array = []        ## [{kind, t}] pickup icon pops
var _pickups_wired = null
var _hurt_t := -10.0
var _health_prev := -1.0
var _stage: CarStage
var _portrait_variant := ""
var _portrait_pearl := false
var _portrait_night := false
var _speaker := ""
var _face: Texture2D
const NIGHT := preload("res://scripts/game/night_shift.gd")
var _results = null
var _hp_lag := 1.0
const LABELS := preload("res://scripts/ui/supply_labels.gd")
var _supply := preload("res://scripts/ui/supply_reader.gd").new()
var _rack := preload("res://scripts/ui/weapon_rack.gd").new()
var _reticle: TargetReticle
var _lock_voice: AudioStreamPlayer
var _last_ko := -10.0
var _chain := 0
var _crown
var _marked
var _bounty_score := 0
var _claim_time := -10.0
var _route: Destructible
var _route_open := false
var _route_check := 0.0
var _route_visible := false
var _route_start := -1.0


func _ready() -> void:
	if game and game.options.get("night_duel", false):
		_speaker = NIGHT.CASES[game.options.variant].rival
	elif game and game.options.get("tour") is int:
		_speaker = game.options.get("variant", "hero")
	if not _speaker.is_empty():
		_face = load("res://assets/drivers/%s.png" % _speaker)
	if game and game.map and ROUTES.has(game.map.id):
		_route = game.main.get_node_or_null("%s/%s" % [game.map.world_node_name, ROUTES[game.map.id]])
	layer = 5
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
	_stage.look(Vector3(-6, 2.2, -6), Vector3(0, 0.3, 0))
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
	if game.mode_id() == "bounty":
		_update_bounty()
	if game.player != null:
		var h: float = game.player.health
		if _health_prev >= 0.0 and h < _health_prev - 0.5:
			_hurt_t = _clock
		_health_prev = h
		var pct := clampf(h / game.player.max_health, 0, 1)
		if pct >= _hp_lag or _clock - _hurt_t > 0.23:
			_hp_lag = maxf(pct, _hp_lag - delta * 0.65)
		_update_reticle(delta)
		_rack.update(game.player, delta)


func _update_reticle(delta: float) -> void:
	if _reticle == null or _reticle.viewer != game.player:
		_reticle = TargetReticle.new(game.player)
	if _lock_voice == null:
		_lock_voice = AudioStreamPlayer.new()
		_lock_voice.bus = "SFX"
		_lock_voice.volume_db = -9.0
		add_child(_lock_voice)
	var event := _reticle.update(delta)
	if event != "" and game.state == game.PLAYING and AudioDirector.playback_enabled():
		var s := AudioDirector.load_stream("lock_on" if event == "locked" else "lock_acquire")
		if s != null:
			_lock_voice.stream = s
			_lock_voice.play()


func _update_bounty() -> void:
	if _crown == null:
		_crown = preload("res://scripts/ui/bounty_crown.gd").new()
		game.main.add_child(_crown)
	var live: bool = game.state == game.PLAYING
	_marked = game.bounty.marked(game.combatants) if live else null
	# Show the leader a gold HUD badge to keep their chase view clear.
	_crown.place(_marked if _marked != game.player else null, _clock)
	var points: int = game.score_for(game.player)
	if live and points - _bounty_score >= 3:
		_claim_time = _clock
	if not live or points < _bounty_score:
		_claim_time = -10.0
	_bounty_score = points


func _update_portrait() -> void:
	var v := "hero"
	var vis = game.player_car.get_node_or_null("Visual") if game.player_car else null
	if vis != null and vis.get("variant") != null:
		v = vis.variant
	var pearl: bool = vis is CarVisual and vis.pearl
	var night: bool = vis is CarVisual and vis.night
	if v == _portrait_variant and pearl == _portrait_pearl and night == _portrait_night:
		return
	_portrait_variant = v
	_portrait_pearl = pearl
	_portrait_night = night
	_stage.clear_cars()
	var preview = _stage.add_car(v, Vector3.ZERO, 0.0)
	if pearl and preview is CarVisual:
		preview.set_pearl(true)
	if night and preview is CarVisual:
		preview.set_night(true)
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
		if _reticle != null and victim != null:
			_reticle.on_hit_dealt(victim, float(info.get("amount", 0.0)), info.get("point", victim.car.global_position))


func on_kill(victim, killer, weapon: String) -> void:
	var kname: String = killer.display_name if killer != null else ""
	var kcol: Color = killer.color if killer != null else Color(0.8, 0.8, 0.8)
	_feed.push_front({"killer": kname, "kcol": kcol, "victim": victim.display_name, "vcol": victim.color,
		"weapon": HudIcons.kind_for_weapon(weapon), "t": _clock})
	if _feed.size() > 5:
		_feed.pop_back()
	var p = game.player if game else null
	if killer == p and p != null and killer != victim:
		_hitmark_t = _clock
		_hitmark_kill = true
		if _reticle != null:
			_reticle.on_kill(victim)
		_chain = _chain + 1 if _clock - _last_ko <= 4.0 else 1
		_last_ko = _clock
		var sub := "KNOCKOUT" if _chain == 1 else "%d  IN A ROW" % _chain
		flash_message(victim.display_name, victim.color.lightened(0.3), 1.6, sub, "skull")
	elif victim == p and p != null:
		_chain = 0
		var other: bool = killer != victim and not kname.is_empty()
		flash_message(kname if other else "WRECKED", kcol.lightened(0.3), 2.0, "WRECKED BY" if other else "", "wreck")


func _wire_pickups() -> void:
	if game == null or game.get("pickups") == null or game.pickups == _pickups_wired:
		return
	_pickups_wired = game.pickups
	if not game.pickups.picked.is_connected(on_pickup):
		game.pickups.picked.connect(on_pickup)


func on_pickup(kind: String, by, _pos: Vector3) -> void:
	var p = game.player if game else null
	if by == p and p != null:
		_pops.push_front({"kind": kind, "t": _clock, "label": LABELS.confirmation(kind, p)})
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

func _draw_overlay() -> void:
	if game == null or game.player == null or game.state == game.ENDED:
		return
	var size := _overlay.size
	var scale_ui := clampf(size.y / 720.0, 0.5, 3.0)
	var vp := size / scale_ui
	_overlay.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * scale_ui)
	var c := vp * 0.5
	var p = game.player
	if game.state == game.MENU:
		if game is OnlineMode or game.main == null or not game.main.has_node("TitleScreen"):
			_overlay.draw_rect(Rect2(Vector2.ZERO, vp), Color("060812ac"))
			var online := game is OnlineMode
			var title: String = game.lobby_status if online else "JUNKYARD HEAT"
			var hint: String = game.map.display_name.to_upper() + "   /   MENU" if online else "PLAY"
			var key := "ESC" if online else "ENTER"
			if UITheme.using_pad():
				key = UITheme.pad_label("START" if online else "A")
			D.label(_overlay, c, title, 44, D.IVORY)
			UITheme.hint_row(_overlay, c + Vector2(0, 50), [key], [hint], D.GOLD, 20)
		return
	var cam := _overlay.get_viewport().get_camera_3d()
	var live: bool = game.state == game.PLAYING
	var royale: bool = game.mode_id() == "royale"
	if royale and live and not p.alive:
		_draw_feed()
		return
	_draw_edges(vp, p)
	if p.alive and live and cam:
		if _route_visible and not cam.is_position_behind(_route.centre()):
			_draw_route(cam.unproject_position(_route.centre()) / scale_ui)
		if not game.options.get("drills", false):
			_supply.draw(_overlay, cam, vp, p)
		_draw_world_markers(cam, p, vp, scale_ui)
		_draw_damage_arcs(cam, c)
		var sight := c + Vector2(0, 27)
		if cam.has_method("sight_point"):
			sight = cam.sight_point(sight * scale_ui) / scale_ui
		if Rect2(Vector2.ZERO, vp).grow(-24.0).has_point(sight):
			_draw_sight(sight)
		_draw_incoming(c, p)
	if not royale and not game.options.get("drills", false):
		_draw_round_info(vp, p)
	_draw_feed()
	if not live:
		_chain = 0
		_draw_countdown(c)
	else:
		if p.alive:
			_draw_cluster(vp, p)
			if not game.options.get("drills", false) or p.read_player_input:
				_rack.draw(_overlay, vp, p)
			if not royale:
				_draw_radar(vp, p)
			_draw_pops(vp)
		_draw_message(c)
		if _face:
			_draw_radio(vp)
		if p.stunned > 0.0:
			HudIcons.draw(_overlay, "freeze", c + Vector2(0, 102), 28 + 4 * sin(_clock * 10), D.CYAN)


func _draw_radio(vp: Vector2) -> void:
	var duel: bool = game.options.get("night_duel", false)
	var profile := CarRoster.info(_speaker)
	var color: Color = profile.accent
	var line := ""
	if game.flow.time_in_state < 5.0:
		if duel:
			line = game.job.quip
		else:
			line = NIGHT.CASES[_speaker].radio[game.options.tour]
	elif duel and game.reply_time > 0:
		line = game.job.reply
	if not line.is_empty():
		var box := Rect2(32, 163, 364, 98)
		D.field(_overlay, box, Color(D.INK, 0.93))
		_overlay.draw_texture_rect(_face, Rect2(34, 174, 87, 87), false)
		UITheme.type(_overlay, Vector2(125, 193), profile.driver + "    /    " + profile.district, 21, color, true)
		_overlay.draw_multiline_string(ThemeDB.fallback_font, Vector2(125, 220), line,
			HORIZONTAL_ALIGNMENT_LEFT, 232, 17, 2, D.IVORY)
	if duel and game.flow.time_in_state >= 5 and game.ceasefire_left() > 1:
		# The gift is in the rack, but the first pull still belongs to rockets.
		var gift: String = game.job.gift
		var label: String = SpecialWeapons.WEAPONS[gift].name
		var input = game.player_car.input_source
		var slot: String = _rack.slot_label(gift)
		if not input is LocalCarInput or input.prompt_device() >= 0 or slot in ["", "—"]:
			slot = _rack.label("weapon_next")
		var key := _rack.label("weapon_fire")
		D.field(_overlay, Rect2(32, 163, 380, 82), Color(D.INK, 0.93))
		if _rack.selected == gift:
			UITheme.hint_row(_overlay, Vector2(222, 187), [key], ["FIRE " + label], D.GOLD, 17)
		else:
			UITheme.hint_row(_overlay, Vector2(222, 187), [slot, key], [label, "FIRE"], D.GOLD, 17)
		UITheme.hint_row(_overlay, Vector2(222, 220), [_rack.label("mg_fire")], ["HOLD MG WHILE FIRING"], D.IVORY, 15)
	if duel:
		var rival = game.bots[0]
		# Same order as the KO strip. Keep the tiebreak visible on both sides.
		for i in 2:
			var driver = rival if i else game.player
			var mid := Vector2(vp.x * 0.5 + (1 if i else -1) * 231, 40)
			var tint := color if i else D.HOT
			D.field(_overlay, Rect2(mid - Vector2(83, 19), Vector2(166, 38)), Color(D.INK, 0.90))
			D.label(_overlay, mid - Vector2(0, 6), "%s   /   %d DMG" % [driver.display_name, game.damage_score(driver)], 16, D.IVORY)
			var hp := clampf(driver.health / driver.max_health, 0, 1)
			_overlay.draw_rect(Rect2(mid + Vector2(-68, 7), Vector2(136, 5)), Color(tint, 0.23))
			_overlay.draw_rect(Rect2(mid + Vector2(-68, 7), Vector2(136 * hp, 5)), tint)


func _draw_edges(vp: Vector2, p) -> void:
	# Ground the instruments on bright surfaces without a solid full-width bottom bar.
	D.plate(_overlay, Rect2(0, vp.y - 140, vp.x, 140), Color(D.INK, 0), Color(D.INK, 0.38), 0)
	D.plate(_overlay, Rect2(0, 0, vp.x, 90), Color(D.INK, 0.28), Color(D.INK, 0), 0)
	if not p.alive:
		_overlay.draw_rect(Rect2(0, 0, vp.x, 32), D.INK)
		_overlay.draw_rect(Rect2(0, vp.y - 32, vp.x, 32), D.INK)
		return
	var pct := clampf(p.health / p.max_health, 0, 1)
	var hurt := clampf(1.0 - (_clock - _hurt_t) / 0.35, 0.0, 1.0)
	var low := clampf(1.0 - pct / 0.35, 0, 1) * (0.55 + 0.45 * sin(_clock * 6.0))
	var alpha := maxf(hurt * 0.48, low * 0.5)
	if alpha < 0.005:
		return
	var red := Color(D.ALERT, alpha)
	var corners := [Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]
	var inner := Rect2(Vector2.ZERO, vp).grow(-70)
	var safe := [inner.position, Vector2(inner.end.x, 70), inner.end, Vector2(70, inner.end.y)]
	var clear := Color(D.ALERT, 0)
	for i in 4:
		_overlay.draw_polygon(PackedVector2Array([corners[i - 1], corners[i], safe[i], safe[i - 1]]),
			PackedColorArray([red, red, clear, clear]))


# ---------------------------------------------------------------- driver instruments

func _draw_cluster(vp: Vector2, p) -> void:
	var ci := _overlay
	var car = p.car
	var c := Vector2(100, vp.y - 94)
	var speed := absf(car.speed_kmh)
	var speed_fraction := clampf(speed / 240.0, 0, 1)
	var tach := D.CYAN if car.nitro_active else D.HOT
	var pct := clampf(p.health / p.max_health, 0, 1)
	var armor := D.CYAN if pct > 0.5 else (D.GOLD if pct > 0.25 else D.ALERT)
	var heat := clampf(car.heat / car.heat_max, 0, 1)
	var heat_color := D.CYAN if car.nitro_active else D.HOT
	if pct <= 0.25:
		armor = armor.lerp(D.IVORY, 0.25 + 0.25 * sin(_clock * 10))
	if _clock - _hurt_t < 0.10:
		armor = Color.WHITE
	# Fixed footprint for all armor classes. The number shows absolute health.
	D.field(ci, Rect2(c + Vector2(28, -30), Vector2(231, 71)), Color(D.INK, 0.85), 15)
	_meter(c + Vector2(87, -16), "armor", armor, pct, _hp_lag, ceili(maxf(0, p.health)), 10)
	_meter(c + Vector2(83, 13), "heat", heat_color, heat, heat, roundi(car.heat), 5)
	_rack.draw_heat(ci, c + Vector2(165, 58), car,
		_rack.label("powerslide" if _rack.needs_heat else "boost"))
	# One texture rendered on variant change, then reused until another car is selected.
	var tint := Color(1.5, 0.68, 0.57) if _clock - _hurt_t < 0.14 else Color.WHITE
	ci.draw_texture_rect(_stage.get_texture(), Rect2(c + Vector2(114, -121), Vector2(118, 118)), false, tint)
	var begin := PI * 0.72
	var span := PI * 1.56
	ci.draw_circle(c, 78, Color(D.INK, 0.8), true, -1, true)
	ci.draw_circle(c, 62, Color(D.PANEL, 0.86), true, -1, true)
	ci.draw_arc(c, 78, begin, begin + span, 64, Color(D.IVORY, 0.2), 1.4, true)
	ci.draw_arc(c, 70, begin, begin + span, 64, Color(D.STEEL, 0.26), 5, true)
	if speed_fraction > 0.002:
		var end := begin + span * speed_fraction
		ci.draw_arc(c, 70, begin, end, 64, Color(tach, 0.16), 11, true)
		ci.draw_arc(c, 70, begin, end, 64, tach, 5, true)
		var needle := Vector2.from_angle(end)
		ci.draw_line(c + needle * 61, c + needle * 79, D.IVORY, 3, true)
	for i in 25:
		var dir := Vector2.from_angle(begin + span * i / 24)
		var major := i % 4 == 0
		var col := D.HOT if i >= 20 else D.IVORY
		ci.draw_line(c + dir * (56 if major else 60), c + dir * 64, Color(col, 0.8 if major else 0.4),
			2 if major else 1, true)
	D.label(ci, c - Vector2(0, 2), str(roundi(speed)), 44, D.IVORY)
	D.label(ci, c + Vector2(0, 28), "KM/H", 13, D.STEEL, D.SMALL)
	if p.shield > 0:
		ci.draw_arc(c, 81, begin, begin + span * clampf(p.shield / 3, 0, 1), 48, D.CYAN, 3, true)
		HudIcons.draw(ci, "shield", c + Vector2(0, 60), 11, D.CYAN)
	elif car.nitro_active or car.drifting:
		D.label(ci, c + Vector2(0, 59), "BOOST" if car.nitro_active else "DRIFT", 14, tach, D.SMALL, 3)
	else:
		var info := CarRoster.info(_portrait_variant)
		HudIcons.draw_emblem(ci, info.emblem, c + Vector2(0, 60), 14, info.accent)


func _meter(at: Vector2, glyph: String, col: Color, fraction: float, lag: float, value: int, count: int) -> void:
	HudIcons.draw(_overlay, glyph, at, 10, col)
	var pitch := 108.0 / count
	for i in count:
		var box := Rect2(at + Vector2(13 + i * pitch, -5), Vector2(pitch - 2, 10))
		var level := clampf(fraction * count - i, 0, 1)
		var fill := Color(D.STEEL, 0.23)
		if lag * count - i > level:
			fill = fill.lerp(D.ALERT, clampf(lag * count - i, 0, 1))
		var face := fill.lerp(col, level)
		D.plate(_overlay, box, face.lightened(0.12), face, 2.5)
	D.label(_overlay, at + Vector2(141, 0), str(value), 17, D.IVORY)


# One short hint per approach or state change. Only check sightlines while
# the hint can appear. Both local breaks and server snapshots update is_broken.
func _physics_process(delta: float) -> void:
	if game != null and game.player != null:
		_rack.check_range(game.player, delta)
		if game.state == game.PLAYING and not game.options.get("drills", false):
			_supply.update(get_viewport().get_camera_3d(), game.player, game.pickups, delta)
	if _route == null or _clock < _route_check:
		return
	_route_check = _clock + 0.15
	_route_visible = false
	var wp := _route.centre()
	var car: Node3D = game.player_car
	var distance := car.global_position.distance_to(wp)
	if _route.is_broken != _route_open or distance > 68 or game.state != game.PLAYING:
		_route_open = _route.is_broken
		_route_start = -1.0
	if distance > 53 or game.state != game.PLAYING or not game.player.alive:
		return
	if _route_start >= 0.0 and _clock - _route_start >= 2.8:
		return
	var cam := get_viewport().get_camera_3d()
	if not cam or not cam.is_position_in_frustum(wp):
		return
	var query := PhysicsRayQueryParameters3D.create(cam.global_position, wp, 1, [game.player_car.get_rid()])
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(query)
	if hit and not _route.is_ancestor_of(hit.collider):
		return
	_route_visible = true
	if _route_start < 0.0:
		_route_start = _clock


func _route_icon(at: Vector2, alpha := 1.0) -> void:
	var col := Color(D.CYAN if _route.is_broken else D.GOLD, alpha)
	var ink := Color(D.INK, alpha)
	HudIcons._shape(_overlay, [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT], at, 10, col)
	for side: int in [-1, 1]:
		var x := (1.5 if _route.is_broken else 3.0) * side
		var tip := at + Vector2(5 * side if _route.is_broken else 0, 0)
		var path := PackedVector2Array([at + Vector2(x, -3), tip, at + Vector2(x if _route.is_broken else -x, 3)])
		_overlay.draw_polyline(path, ink, 2, true)


func _draw_route(point: Vector2) -> void:
	var age := _clock - _route_start
	var alpha := smoothstep(0.0, 0.18, age) * (1.0 - smoothstep(2.35, 2.8, age))
	var label := "ROUTE OPEN" if _route.is_broken else "SHOOT TO OPEN"
	if _route.name == &"Hoist":
		label = "BRIDGE DOWN" if _route.is_broken else "SHOOT TO DROP BRIDGE"
	var at := point - Vector2(0, 58)
	var width := _big.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 47
	var color := Color(D.CYAN if _route.is_broken else D.GOLD, alpha)
	_overlay.draw_line(at, point - Vector2(0, 10), color, 1.5, true)
	D.field(_overlay, Rect2(at - Vector2(width / 2, 13), Vector2(width, 26)), Color(D.INK, 0.9 * alpha))
	_route_icon(at - Vector2(width / 2 - 19, 0), alpha)
	D.label(_overlay, at + Vector2(11, 0), label, 14, color)


# ---------------------------------------------------------------- heading-up radar

func _radar_point(world: Vector3, origin: Vector3, yaw: float) -> Vector2:
	return Vector2(world.x - origin.x, world.z - origin.z).rotated(-yaw) * (RADAR_RADIUS / RADAR_RANGE)


func _draw_radar(vp: Vector2, p) -> void:
	var ci := _overlay
	var r := RADAR_RADIUS
	var c := Vector2(vp.x - r - 28, r + 28)
	var car: Node3D = p.car
	var origin := car.global_position
	var fwd := -car.global_basis.z
	var yaw := atan2(fwd.x, -fwd.z)
	ci.draw_circle(c, r + 7, Color(D.INK, 0.80), true, -1, true)
	ci.draw_circle(c, r, Color(D.PANEL, 0.46), true, -1, true)
	# Field-of-view sector and heading marks. Arena north rotates around the rim.
	var fan := PackedVector2Array([c])
	var colors := PackedColorArray([Color(D.CYAN, 0.29)])
	for i in 17:
		fan.append(c + Vector2.UP.rotated(-0.84 + 1.68 * i / 16) * r)
		colors.append(Color(D.CYAN, 0.02))
	ci.draw_polygon(fan, colors)
	for i in 3:
		ci.draw_arc(c, r * ((i + 1) / 3.0), 0, TAU, 48, Color(D.STEEL, 0.4 if i == 2 else 0.13), 1, true)
	for i in 32:
		var dir := Vector2.UP.rotated(TAU * i / 32 - yaw)
		var major := i % 8 == 0
		ci.draw_line(c + dir * (r + 1), c + dir * (r + (7 if major else 4)),
			D.HOT if i == 0 else Color(D.STEEL, 0.7 if major else 0.34), 2 if major else 1, true)
	ci.draw_arc(c, r + 4, -PI * 0.59, -PI * 0.41, 14, D.CYAN, 2, true)
	var north := c + Vector2.UP.rotated(-yaw) * (r + 15)
	D.label(ci, north, "N", 12, D.IVORY, D.SMALL, 4)
	# Use the actual pad for power, which isn't always at the arena centre.
	if game.pickups:
		for s in game.pickups.slots:
			var offset := _radar_point(s.position, origin, yaw)
			var power: bool = s.kind == "power"
			if offset.length() > r - 5:
				continue
			if not s.ready:
				ci.draw_circle(c + offset, 2, Color(D.STEEL, 0.3))
				continue
			var col := HudIcons.color_for(s.kind)
			HudIcons.draw(ci, "crown" if power and _crown == null else s.kind, c + offset, 9 if power else 5, col)
	if _route:
		var delta := _radar_point(_route.centre(), origin, yaw)
		_route_icon(c + delta.limit_length(r - 9))
	# Facing arrows clamp to the rim outside radar range, and friendly cars get a ring.
	for e in game.combatants:
		if e == p or not e.alive:
			continue
		var offset := _radar_point(e.car.global_position, origin, yaw)
		var point := c + offset.limit_length(r - 6)
		if e == _marked:
			ci.draw_circle(point, 11, D.INK)
			ci.draw_arc(point, 11 + 2 * sin(_clock * 5), 0, TAU, 24, D.GOLD, 1.5, true)
			HudIcons.draw(ci, "crown", point, 8, D.GOLD)
			continue
		var ef: Vector3 = -e.car.global_basis.z
		var eyaw := atan2(ef.x, -ef.z) - yaw
		var friendly := Combatant.allied(e, p)
		var ink: Color = D.CYAN if friendly else e.color.lightened(0.20)
		HudIcons._shape(ci, ARROW, point, 5 if offset.length() > r else 7, ink, eyaw)
		if e == p.target or friendly:
			ci.draw_arc(point, 10, 0, TAU, 18, D.GOLD if e == p.target else D.CYAN, 1.5, true)
	HudIcons._shape(ci, ARROW, c, 8, Color.WHITE)


# ---------------------------------------------------------------- clock and standings

func _kill_target() -> int:
	if game is OnlineMode and game.session:
		var gm = game.session.game_match()
		if gm:
			return maxi(gm.kill_target, 1)
	return maxi(game.kill_target, 1)


func _draw_round_info(vp: Vector2, p) -> void:
	var c := Vector2(vp.x * 0.5, 40)
	var seconds := ceili(maxf(game.time_left, 0))
	var clock := "%d:%02d" % [seconds / 60, seconds % 60]
	var target := _kill_target()
	var bounty := _crown != null
	var left: int = game.score_for(p) if bounty else p.kills
	var right := 0
	var ours := D.HOT
	var rival := D.CYAN
	var team_game: bool = game is OnlineMode and game.session and p.team in [1, 2]
	if team_game and game.session.match_id:
		ours = OnlineMode.TEAM_COLORS[p.team]
		rival = OnlineMode.TEAM_COLORS[3 - p.team]
		left = 0
		for row in game.session.client.db.match_player.find_by_match_id(game.session.match_id):
			if row.team == p.team:
				left += row.kills
			elif row.team == 3 - p.team:
				right += row.kills
	else:
		# A single scan avoids sorting the entire standings every rendered frame.
		var best := -1
		for opponent in game.combatants:
			var points: int = game.score_for(opponent) if bounty else opponent.kills
			if opponent != p and points > best:
				best = points
				right = best
				rival = opponent.color.lightened(0.16)
	# Each lower line fills from the clock outward toward the current target.
	for i in 2:
		var dir := -1 if i == 0 else 1
		var color := ours if i == 0 else rival
		var tally := left if i == 0 else right
		var center := c + Vector2(dir * 92, 0)
		var box := Rect2(center - Vector2(47, 19), Vector2(94, 38))
		D.field(_overlay, box, Color(D.INK, 0.90), -dir * 11)
		var cap := Rect2(box.position + Vector2(0 if i == 0 else 78, 0), Vector2(16, 38))
		D.plate(_overlay, cap, color, color.darkened(0.25), -dir * 11)
		var leading := tally > (right if i == 0 else left)
		var glyph := "crown" if bounty or leading else "skull"
		HudIcons.draw(_overlay, glyph, center + Vector2(dir * 13, 0), 10, color)
		D.label(_overlay, center - Vector2(dir * 11, 0), str(tally), 24, D.IVORY)
		var progress := clampf(tally / float(target), 0, 1)
		var start := center + Vector2(-dir * 29, 22)
		_overlay.draw_line(start, start + Vector2(dir * 60, 0), Color(D.INK, 0.8), 4)
		if progress > 0:
			_overlay.draw_line(start, start + Vector2(dir * 60 * progress, 0), color, 3)
	var pts := PackedVector2Array([
		c + Vector2(-61, -24), c + Vector2(61, -24), c + Vector2(49, 24), c + Vector2(-49, 24)
	])
	_overlay.draw_polygon(pts, PackedColorArray([D.PANEL, D.PANEL, D.INK, D.INK]))
	_overlay.draw_line(pts[0], pts[1], Color(D.IVORY, 0.4), 1)
	var tc := D.IVORY if seconds > 30 else D.ALERT.lerp(D.IVORY, 0.25 + 0.25 * sin(_clock * TAU))
	D.label(_overlay, c, clock, 30, tc)
	if bounty:
		_draw_bounty(c + Vector2(0, 44), target)


func _draw_bounty(at: Vector2, target: int) -> void:
	var ci := _overlay
	var marked := is_instance_valid(_marked)
	var label := "BOUNTY  %d PTS" % target
	var claim := _clock - _claim_time
	var gold: bool = marked and _marked == game.player
	if marked:
		label = "YOU" if gold else str(_marked.display_name).left(12).to_upper()
	if claim < 1.25:
		label = "CLAIMED"
		gold = true
	D.field(ci, Rect2(at - Vector2(113, 14), Vector2(226, 28)), D.GOLD if gold else D.INK, 8)
	HudIcons.draw(ci, "crown", at - Vector2(87, 0), 11, D.INK if gold else D.GOLD)
	D.label(ci, at - Vector2(12, 0), label, 14, D.INK if gold else D.IVORY)
	D.field(ci, Rect2(at + Vector2(64, -14), Vector2(52, 28)), D.INK if gold else D.GOLD, 8)
	D.label(ci, at + Vector2(89, 0), "+3", 18, D.GOLD if gold else D.INK)


func _draw_feed() -> void:
	var y := 34.0
	for item in _feed:
		var age: float = _clock - item.t
		if age > 5:
			continue
		var alpha := clampf((5 - age) / 0.4, 0, 1)
		var x := 28.0 - 85 * pow(clampf(1 - age / 0.24, 0, 1), 3)
		var killer := str(item.killer).left(11)
		var victim := str(item.victim).left(11)
		var kw := _big.get_string_size(killer, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x if killer else 16.0
		var vw := _big.get_string_size(victim, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var box := Rect2(x, y - 13, kw + 65 + vw, 27)
		D.field(_overlay, box, Color(D.INK, 0.78 * alpha))
		D.plate(_overlay, Rect2(box.position, Vector2(11, 27)), Color(item.kcol, alpha), Color(item.kcol, alpha))
		var at := Vector2(x + 19, y)
		if killer:
			D.label(_overlay, at + Vector2(kw * 0.5, 0), killer, 15, Color(item.kcol.lightened(0.35), alpha))
		else:
			HudIcons.draw(_overlay, "skull", at + Vector2(8, 0), 8, Color(D.STEEL, alpha))
		HudIcons.draw(_overlay, item.weapon, at + Vector2(kw + 16, 0), 9, Color(HudIcons.color_for(item.weapon), alpha))
		if victim:
			D.label(_overlay, at + Vector2(kw + 31 + vw * 0.5, 0), victim, 15, Color(item.vcol.lightened(0.45), alpha))
		y += 30


func _draw_countdown(center: Vector2) -> void:
	var c := center - Vector2(0, 86)
	var count := maxi(1, ceili(game.countdown_left))
	var phase := clampf(count - game.countdown_left, 0, 1)
	var col := D.HOT if count > 1 else D.GOLD
	var scale := 1.0 + 0.36 * pow(1 - phase, 5)
	_overlay.draw_circle(c, 58, Color(D.INK, 0.8), true, -1, true)
	_overlay.draw_arc(c, 65, 0, TAU, 64, Color(D.INK, 0.65), 7, true)
	_overlay.draw_arc(c, 65, -PI / 2, TAU * (1 - phase) - PI / 2, 64, col, 4, true)
	for side in [-1, 1]:
		for i in 3:
			var x: float = side * (80 + i * 17 + 95 * pow(1 - phase, 4))
			var points := PackedVector2Array([c + Vector2(x + side * 9, -22), c + Vector2(x, 0),
				c + Vector2(x + side * 9, 22)])
			_overlay.draw_polyline(points, Color(D.INK, 0.7), 11, true)
			_overlay.draw_polyline(points, col if i < count else Color(D.STEEL, 0.3), 7, true)
	D.label(_overlay, c, str(count), roundi(87 * scale), D.IVORY)
	if game.mode_id() == "royale":
		D.field(_overlay, Rect2(c + Vector2(-145,78),Vector2(290,37)))
		D.label(_overlay,c+Vector2(0,96),"ONE LIFE   /   STAY IN THE EYE",22,D.GOLD)
	else:
		D.field(_overlay, Rect2(c + Vector2(-56, 78), Vector2(112, 33)))
		HudIcons.draw(_overlay, "skull", c + Vector2(-26, 94), 11, D.IVORY)
		D.label(_overlay, c + Vector2(13, 94), "× %d" % _kill_target(), 21, col)
	if game.options.get("tour") is int:
		var i:int = game.options.tour
		var stop:Dictionary = preload("res://scripts/game/driver_pass.gd").CUP[i]
		D.field(_overlay, Rect2(center+Vector2(-345,54),Vector2(690,78)),Color(D.INK,0.92),12)
		D.label(_overlay,center+Vector2(0,77),"FINAL CALL    /    %d OF 3    /    %s" % [i+1,stop.event],24,D.GOLD)
		D.label(_overlay,center+Vector2(0,106),stop.brief,19,D.IVORY,ThemeDB.fallback_font)
	elif game.options.get("night_duel", false):
		var gift: String = SpecialWeapons.WEAPONS[game.job.gift].name
		var bout := "%s   VS   %s      /      +1 %s PER LIFE" % [game.player.display_name, game.bots[0].display_name, gift]
		D.field(_overlay, Rect2(center + Vector2(-345, 54), Vector2(690, 78)), Color(D.INK, 0.92), 12)
		D.label(_overlay, center + Vector2(0, 77), bout, 24, D.GOLD)
		D.label(_overlay, center + Vector2(0, 106), "First to two KOs. Damage breaks ties at the buzzer.", 19, D.IVORY, ThemeDB.fallback_font)
	var row := center + Vector2(0, 185)
	D.field(_overlay, Rect2(row - Vector2(342, 25), Vector2(684, 86)))
	UITheme.hint_row(_overlay, row, [
		_rack.label("drive_forward"), _rack.label("drive_back"), _rack.label("jump"),
		_rack.label("boost"), _rack.label("powerslide")
	], ["DRIVE", "BRAKE", "JUMP", "BOOST", "SLIDE"], D.IVORY)
	UITheme.hint_row(_overlay, row + Vector2(0, 36), [
		_rack.label("mg_fire"), _rack.label("weapon_fire"), _rack.label("weapon_next"),
		_rack.label("cam_target"), _rack.label("cam_rear")
	], ["MG", "FIRE", "CYCLE", "TARGET CAM", "REAR VIEW"], D.GOLD)


func _draw_message(center: Vector2) -> void:
	var elapsed := _clock - _msg_t
	if elapsed >= _msg_dur or _msg.is_empty():
		return
	var alpha := clampf((_msg_dur - elapsed) / 0.25, 0, 1)
	var entrance := pow(clampf(1 - elapsed / 0.18, 0, 1), 3)
	var c := center - Vector2(0, 198 - 28 * entrance)
	var scored := _msg_icon == "skull"
	var wreck := _msg_icon == "wreck"
	var label := _msg.left(18)
	var tint := Color(D.GOLD if scored else (D.ALERT if wreck else _msg_color), alpha)
	var scale := 1.0 + entrance * 0.25
	var size := roundi(32 * scale)
	var w := _big.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var offset := 23.0 if _msg_icon else 0.0
	var rect := Rect2(c - Vector2(w * 0.5 + offset + 26, 24), Vector2(w + offset * 2 + 52, 49))
	D.field(_overlay, rect, Color(D.INK, 0.88 * alpha), 13)
	D.plate(_overlay, Rect2(rect.position, Vector2(19, 49)), tint, tint, 13)
	if _msg_icon:
		HudIcons.draw(_overlay, _msg_icon, c - Vector2(w * 0.5, 0), 17 * scale, tint)
	D.label(_overlay, c + Vector2(offset, 0), label, size, Color(D.IVORY, alpha))
	if not _sub.is_empty():
		var y := -39 if wreck else 39
		D.label(_overlay, c + Vector2(0, y), _sub, 15, tint, D.SMALL, 4)


# ---------------------------------------------------------------- target and danger cues

func _draw_sight(c: Vector2) -> void:
	var age := _clock - _hitmark_t
	var response := clampf(1 - age / (0.45 if _hitmark_kill else 0.18), 0, 1)
	var size := 1 + 0.6 * response
	if _reticle != null:
		_reticle.draw_sight_meter(_overlay, c)
	_overlay.draw_circle(c, 3, D.INK)
	_overlay.draw_circle(c, 1.7, _reticle.lock_color() if _reticle != null and game.player.target != null else D.IVORY)
	for side in [-1, 1]:
		var offset := Vector2(9 * side * size, 0)
		_overlay.draw_line(c + offset, c + offset * 1.65, Color(D.INK, 0.8), 4)
		_overlay.draw_line(c + offset, c + offset * 1.65, D.IVORY, 2)
	if response <= 0:
		return
	var col := D.ALERT if _hitmark_kill else D.GOLD
	for dir in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
		var tip: Vector2 = c + dir * (5 + 4 * response)
		_overlay.draw_line(tip, tip + dir * 8, Color(D.INK, response), 5, true)
		_overlay.draw_line(tip, tip + dir * 8, Color(col, response), 3, true)


func _draw_world_markers(cam: Camera3D, p, vp: Vector2, scale_ui: float) -> void:
	var bounds := Rect2(Vector2.ZERO, vp).grow(-5)
	for e in game.combatants:
		# The lock is drawn by the reticle (it also handles the lock going off-screen).
		if e == p or not e.alive or e == p.target:
			continue
		var wp: Vector3 = e.car.global_position + Vector3.UP * 0.6
		if cam.is_position_behind(wp):
			continue
		var distance := cam.global_position.distance_to(wp)
		if distance > 120.0 and e != _marked:
			continue
		var point := cam.unproject_position(wp) / scale_ui
		if not bounds.has_point(point):
			continue
		var pct := clampf(e.health / e.max_health, 0, 1)
		var friendly := Combatant.allied(e, p)
		var color := D.CYAN if friendly else (e.color as Color).lightened(0.24)
		if e == _marked:
			color = D.GOLD
		var w := clampf(1060 / maxf(distance, 1), 22, 54)
		var top := cam.unproject_position(wp + Vector3.UP * 1.7) / scale_ui
		if not bounds.has_point(top):
			continue
		var origin := top + Vector2(-w * 0.5, -5)
		_overlay.draw_rect(Rect2(origin - Vector2(2, 2), Vector2(w + 4, 8)), Color(D.INK, 0.83))
		_overlay.draw_rect(Rect2(origin, Vector2(w * pct, 4)), color)
		# The chevron over an ally points upwards. A recent attacker gets an extra red chevron.
		var vertical := -1 if friendly else 1
		var mark := PackedVector2Array([top + Vector2(-5, 4), top + Vector2(0, 4 + 4 * vertical), top + Vector2(5, 4)])
		_overlay.draw_polyline(mark, D.INK, 5, true)
		_overlay.draw_polyline(mark, color, 2.5, true)
		if e == p.last_attacker and _clock - p.last_hit_time < 4:
			_overlay.draw_polyline(PackedVector2Array([top + Vector2(-7, -18), top + Vector2(0, -12),
				top + Vector2(7, -18)]), Color(D.ALERT, 0.75 + 0.25 * sin(_clock * 12)), 4, true)
	if _reticle != null:
		_reticle.draw(_overlay, cam, Transform2D.IDENTITY.scaled(Vector2.ONE / scale_ui), bounds, _marked)


func _draw_damage_arcs(cam: Camera3D, center: Vector2) -> void:
	var keep: Array = []
	for a in _arcs:
		var age: float = _clock - a.t
		if age > 1.3:
			continue
		keep.append(a)
		var local: Vector3 = cam.to_local(a.src)
		var alpha: float = (1 - age / 1.3) * (0.55 + 0.45 * a.strength)
		var base := atan2(local.x, -local.z) - PI * 0.5
		var spread := deg_to_rad(18.0 + 12.0 * a.strength)
		var radius := 113 + 17 * minf(1, age * 7)
		var color := Color(D.ALERT, alpha)
		_overlay.draw_arc(center, radius, base - spread, base + spread, 24, Color(D.INK, alpha * 0.73), 8, true)
		_overlay.draw_arc(center, radius, base - spread, base + spread, 24, color, 5, true)
		var dir := Vector2.from_angle(base)
		var tip := center + dir * (radius + 14)
		var side := dir.orthogonal() * 8
		var inner := center + dir * (radius + 3)
		_overlay.draw_colored_polygon(PackedVector2Array([tip, inner + side, inner - side]), color)
	_arcs = keep


func _draw_incoming(center: Vector2, p) -> void:
	var keep: Array = []
	var warn := false
	for r in _rockets:
		if not is_instance_valid(r) or r.is_queued_for_deletion():
			continue
		keep.append(r)
		if r.get("target") == p and r.global_position.distance_to(p.car.global_position) < 55:
			warn = true
	_rockets = keep
	if warn:
		var c := center + Vector2(0, 97)
		var col := D.ALERT.lerp(D.IVORY, 0.35 + 0.35 * sin(_clock * 20))
		_overlay.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -24), c + Vector2(26, 18),
			c + Vector2(-26, 18)]), col)
		HudIcons.draw(_overlay, "rocket", c + Vector2(0, 3), 11, D.INK)


func _draw_pops(vp: Vector2) -> void:
	# Weapon gains are already confirmed by the live ammo snapshot at the rack.
	for pop in _pops:
		var age: float = _clock - pop.t
		if age > 1.65 or SpecialWeapons.is_weapon(pop.kind):
			continue
		var col := HudIcons.color_for(pop.kind)
		var k := clampf(age / 0.25, 0, 1)
		var a := clampf((1.65 - age) / 0.35, 0, 1)
		var c := Vector2(100, vp.y - 94)
		_overlay.draw_arc(c, 43 + 54 * k, 0, TAU, 40, Color(col, a * (1 - k)), 4, true)
		var origin := c + Vector2(-72, -148 + 28 * (1 - k))
		D.field(_overlay, Rect2(origin, Vector2(189, 54)), Color(D.INK, a * 0.95))
		LABELS.draw(_overlay, pop.kind, origin + Vector2(31, 27), 23, a)
		D.label(_overlay, origin + Vector2(116, 17), pop.label, 20, Color(col, a))
		D.label(_overlay, origin + Vector2(116, 38), LABELS.TIPS.get(pop.kind, ""), 15, Color(D.IVORY, a))
		break

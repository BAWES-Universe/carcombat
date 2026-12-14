extends CanvasLayer
## One shared scoreboard along the seam. Everything else is projected by seat.
const D := preload("res://scripts/ui/race_instruments.gd")
const LABELS := preload("res://scripts/ui/supply_labels.gd")
const READER := preload("res://scripts/ui/supply_reader.gd")
const RACK := preload("res://scripts/ui/weapon_rack.gd")
const SPECTATOR := preload("res://scripts/ui/spectator_strip.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
var game
var damage := [0.0, 0.0]
var confirm := [0.0, 0.0]
var _ui := Control.new()
var _voice := AudioStreamPlayer.new()
var _banners := [{}, {}]
var _visible_rival := [false, false]
var _supplies := [READER.new(), READER.new()]
var _racks := [RACK.new(), RACK.new()]
var _reticles: Array = [null, null]
var _lock_voices: Array = []
var _marked
var chapter_art: Texture2D


func _ready() -> void:
	layer = 6
	add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw)
	_voice.bus = "SFX"
	_voice.volume_db = -5
	add_child(_voice)


func cue(id: String) -> void:
	if not AudioDirector.playback_enabled():
		return
	_voice.stream = AudioDirector.load_stream("heatball_" + id)
	_voice.play()


func on_burn(info: Dictionary) -> void:
	for reticle in _reticles:
		if reticle:
			reticle.on_burn(info)


## Seat damage dealt (from ClashMode._on_hit): feeds the seat's reticle numbers and kicks.
func on_hit_dealt(seat: int, victim, info: Dictionary) -> void:
	if seat >= 0 and _reticles[seat] != null:
		_reticles[seat].on_hit_dealt(victim, float(info.get("amount", 0.0)),
			info.get("point", victim.car.global_position), info.get("weapon", ""))


func on_kill(victim, killer) -> void:
	var i: int = game.seats.find(killer)
	if i >= 0 and killer != victim and _reticles[i] != null:
		_reticles[i].on_kill(victim)
	if i >= 0 and killer != victim:
		_banners[i] = {"icon": "skull", "color": D.GOLD, "label": victim.display_name, "life": 1.4}


func on_pickup(kind: String, who, _position: Vector3) -> void:
	var i: int = game.seats.find(who)
	if i >= 0 and not SpecialWeapons.is_weapon(kind):
		_banners[i] = {
			"icon": kind, "color": HudIcons.color_for(kind), "label": LABELS.confirmation(kind, who), "life": 1.5
		}


# The storm owns its permanent spectator assignments. In a respawning
# split round, a viewer can also cut away from the KO for the brief wait.
func _unhandled_input(event: InputEvent) -> void:
	if game == null or game.storm or not visible:
		return
	var seat := SPECTATOR.seat_for(game, event, true)
	if seat >= 0:
		_watch_next(seat, -1 if event.is_action_pressed("ui_left") else 1)
		get_viewport().set_input_as_handled()


func _watch_next(seat: int, step: int) -> void:
	var camera = game.cameras[seat]
	var driver: Combatant = game.seats[seat]
	var candidates := []
	for c in game.combatants:
		if is_instance_valid(c) and c.alive and (not driver.team or Combatant.allied(driver, c)):
			candidates.append(c.car)
	if candidates.is_empty():
		if camera.watching:
			camera.return_to_driver(driver.car)
		return
	var old := candidates.find(camera.target)
	var subject = candidates[posmod(old + step, candidates.size())] if old >= 0 else candidates[0 if step > 0 else -1]
	if subject != camera.target:
		camera.watch_car(subject)


func _physics_process(delta: float) -> void:
	if game.state == GameMode.PLAYING:
		for i in 2:
			var camera = game.cameras[i]
			if not game.storm and camera.watching:
				if game.seats[i].alive:
					camera.return_to_driver(game.seats[i].car)
				elif not is_instance_valid(camera.target) or not camera.target.get_node("Combat").alive:
					_watch_next(i, 1)
			if not game.seats[i].alive:
				continue
			_racks[i].check_range(game.seats[i], delta)
			_supplies[i].update(game.cameras[i], game.seats[i], game.pickups, delta, i)
			_visible_rival[i] = game.seats[i].has_line_of_sight(game.seats[1 - i])


func _process(delta: float) -> void:
	_update_reticles(delta)
	for i in 2:
		damage[i] = maxf(0, damage[i] - delta)
		confirm[i] = maxf(0, confirm[i] - delta)
		if not _banners[i].is_empty():
			_banners[i].life -= delta
			if _banners[i].life <= 0:
				_banners[i].clear()
	_ui.queue_redraw()


func _update_reticles(delta: float) -> void:
	if game == null or game.get("seats") == null or game.seats.size() < 2:
		return
	while _lock_voices.size() < 2:
		var v := AudioStreamPlayer.new()
		v.bus = "SFX"
		v.volume_db = -11.0
		v.pitch_scale = 1.0 + 0.08 * _lock_voices.size()   # tell the two seats' tones apart
		add_child(v)
		_lock_voices.append(v)
	for i in 2:
		_racks[i].update(game.seats[i], delta)
		if _reticles[i] == null or _reticles[i].viewer != game.seats[i]:
			_reticles[i] = TargetReticle.new(game.seats[i])
		var event: String = _reticles[i].update(delta)
		if event != "" and game.state == GameMode.PLAYING and AudioDirector.playback_enabled():
			var s := AudioDirector.load_stream("lock_on" if event == "locked" else "lock_acquire")
			if s != null:
				_lock_voices[i].stream = s
				_lock_voices[i].play()


func show_chapter() -> void:
	chapter_art = load("res://assets/night/%s.webp" % game.options.variant)


func _draw() -> void:
	var factor := minf(_ui.size.x / 1280, _ui.size.y / 720)
	if factor <= 0:
		return
	var scale := Vector2.ONE * factor
	var screen := _ui.size / factor
	var mid := screen * 0.5
	if game.state == GameMode.ENDED:
		_ui.draw_set_transform(Vector2.ZERO, 0, scale)
		if chapter_art:
			_ui.draw_set_transform(mid * factor - Vector2(640, 360) * factor, 0, scale)
			preload("res://scripts/ui/night_album.gd").read(_ui, chapter_art, game.options.variant,
				"win", game.flow.time_in_state, "NIGHT SHIFT    /    CREW VICTORY", game.cameras)
		else:
			_results(mid)
		return
	for seat in 2:
		_ui.draw_set_transform(Vector2(0, seat * _ui.size.y * 0.5), 0, scale)
		_view(seat, Vector2(screen.x, mid.y))
	_ui.draw_set_transform(Vector2.ZERO, 0, scale)
	_ui.draw_rect(Rect2(0, mid.y - 2, screen.x, 4), D.INK)
	# The rolling start owns this strip until both drivers can fire.
	if game.state == GameMode.PLAYING and game._deployment_hud and game._deployment_hud.visible:
		return
	var seconds := ceili(maxf(0, game.time_left))
	var clock := "OT" if game.overtime else "%d:%02d" % [seconds / 60, seconds % 60]
	var goal := "SUDDEN DEATH" if game.overtime else "FIRST TO %d" % game.kill_target
	if game.coop:
		_team_strip(mid, clock, goal, Vector2i(game.team_score(1), game.team_score(2)),
			["CREW", "RIVALS"], [D.CYAN, D.HOT])
		return
	var count: int = game.combatants.size()
	if game.bounty and not game.overtime:
		goal = "BOUNTY    /    %d PTS" % game.kill_target
	var top: int = game.score_for(game.standings()[0])
	for n in count:
		var c: Combatant = game.combatants[n]
		var dir := -1 if n % 2 == 0 else 1
		var pos := mid + Vector2(dir * (122 + (n / 2) * 142), 0)
		D.field(_ui, Rect2(pos - Vector2(75, 18), Vector2(150, 36)))
		D.plate(_ui, Rect2(pos + Vector2(40 * dir - 29, -18), Vector2(58, 36)), c.color, c.color.darkened(0.2))
		D.label(_ui, pos + Vector2(40 * dir, 0), str(game.score_for(c)), 25, D.INK)
		D.label(_ui, pos - Vector2(27 * dir, 0), c.display_name, 17, c.color.lightened(0.26))
		if (_marked == c if game.bounty else top > 0 and top == c.kills):
			HudIcons.draw(_ui, "crown", pos + Vector2(40 * dir, -21), 10, D.GOLD)
	D.field(_ui, Rect2(mid - Vector2(62, 23), Vector2(124, 46)))
	D.label(_ui, mid - Vector2(0, 6), clock, 24, D.IVORY if seconds > 15 else D.GOLD)
	D.label(
		_ui,
		mid + Vector2(0, 12),
		goal,
		12,
		D.GOLD,
		D.SMALL
	)


## Shared by offline co-op and online team battles. The outer chips show
## personal KOs, since either local driver can be on either team online.
func _team_strip(mid: Vector2, clock: String, goal: String, points: Vector2i, names: Array, colors: Array) -> void:
	for i in 2:
		var side := -1 if i == 0 else 1
		var accent: Color = colors[i]
		var pos := mid + Vector2(137 * side, 0)
		D.field(_ui, Rect2(pos - Vector2(82, 18), Vector2(164, 36)))
		var tally := pos - Vector2(42 * side, 0)
		D.plate(_ui, Rect2(tally - Vector2(30, 18), Vector2(60, 36)), accent, accent.darkened(0.2))
		D.label(_ui, tally, str(points[i]), 26, D.INK)
		D.label(_ui, pos + Vector2(29 * side, 0), names[i], 19, accent.lightened(0.28))
		var player: Combatant = game.seats[i]
		var chip := mid + Vector2(283 * side, 0)
		D.field(_ui, Rect2(chip - Vector2(62, 16), Vector2(124, 32)))
		D.label(_ui, chip, "P%d    %d KO" % [i + 1, player.kills], 18, player.color.lightened(0.28))
	D.field(_ui, Rect2(mid - Vector2(62, 23), Vector2(124, 46)))
	D.label(_ui, mid - Vector2(0, 6), clock, 24, D.IVORY if game.time_left > 15 else D.GOLD)
	D.label(_ui, mid + Vector2(0, 12), goal, 12, D.GOLD, D.SMALL)


func _view(i: int, size: Vector2) -> void:
	var player: Combatant = game.seats[i]
	var car: CarController = player.car
	var camera = game.cameras[i]
	var controls: LocalCarInput = camera.seat_controls
	var accent := player.color
	var center := size / 2
	var y := size.y - 51
	if game.state == GameMode.PLAYING and not player.alive:
		var subject = camera.target.get_node_or_null("Combat") if camera.watching and is_instance_valid(camera.target) else null
		SPECTATOR.draw(_ui, game, i, size, player, subject, camera)
		return
	if game.state == GameMode.PLAYING and player.stunned <= 0:
		_supplies[i].draw(_ui, camera, size, player, true)
	if damage[i] > 0:
		_ui.draw_rect(Rect2(Vector2.ZERO, size), Color(D.ALERT, damage[i] * 2.0), false, 18)
	D.field(_ui, Rect2(21, y - 28, 310, 56))
	D.plate(_ui, Rect2(21, y - 28, 71, 56), accent.lightened(0.14), accent.darkened(0.2))
	D.label(_ui, Vector2(56, y), player.display_name, 29, D.INK)
	var driver_id: String = car.get_meta("visual_variant", "") if game is OnlineMode else GameMode.local_driver(game.options, i)
	if driver_id:
		FACES.badge(_ui, driver_id, Rect2(334, y - 27, 54, 54))
	_gauge(
		Vector2(104, y - 11),
		"armor",
		player.health / player.max_health,
		D.CYAN if player.shield > 0 else (D.ALERT if player.health < 30 else D.IVORY)
	)
	_gauge(Vector2(104, y + 11), "heat", car.heat / car.heat_max, D.CYAN if car.nitro_active else D.HOT)
	D.label(_ui, Vector2(277, y - 5), str(roundi(absf(car.speed_kmh))), 27, D.IVORY)
	D.label(_ui, Vector2(277, y + 13), "KM/H", 12, accent, D.SMALL)
	# Keyboard and gamepad labels are derived from each seat's live device.
	if controls != null and controls.prompt_device() == -2 and not game.options.get("player_autopilot", false):
		D.field(_ui, Rect2(size.x - 312, y - 28, 289, 56))
		D.label(_ui, Vector2(size.x - 168, y), "CONNECT P2 CONTROLLER", 24, D.GOLD)
		return
	var rack: RACK = _racks[i]
	if game.state == GameMode.PLAYING:
		rack.draw(_ui, size, player, true)
		rack.draw_heat(_ui, Vector2(160, y - 47), car, rack.label("powerslide" if rack.needs_heat else "boost"))
	if game.state == GameMode.COUNTDOWN:
		if driver_id:
			var bio := CarRoster.info(driver_id)
			var detail: String = bio.signature
			D.field(_ui, Rect2(22, 40, 285, 44))
			D.label(_ui, Vector2(164, 62), bio.driver + "    /    " + detail, 20, accent)
		D.label(_ui, center - Vector2(0, 48), str(ceili(game.countdown_left)), 70, accent, null, 6)
		D.field(_ui, Rect2(center - Vector2(280, -32), Vector2(560, 68)))
		UITheme.hint_row(_ui, center + Vector2(0, 52),
			[rack.label("drive_forward"), rack.label("boost"), rack.label("jump")],
			["DRIVE", "BOOST", "JUMP"])
		UITheme.hint_row(_ui, center + Vector2(0, 80),
			[rack.label("mg_fire"), rack.label("weapon_fire"), rack.label("weapon_next"), rack.label("cam_target")],
			["MG", "FIRE", "CYCLE", "TARGET CAM"], accent)
	elif player.stunned > 0:
		D.label(
			_ui,
			center - Vector2(0, 54),
			"FROZEN",
			36,
			D.CYAN,
			null,
			5
		)
	else:
		_markers(player, camera, size)
		var b: Dictionary = _banners[i]
		if not b.is_empty():
			var badge := Vector2(center.x, 54)
			D.field(_ui, Rect2(badge - Vector2(102, 16), Vector2(204, 32)))
			HudIcons.draw(_ui, b.icon, badge - Vector2(77, 0), 13, b.color)
			D.label(_ui, badge + Vector2(13, 0), b.label, 17, b.color)
		elif game.flow.time_in_state < 0.7:
			D.label(_ui, center - Vector2(0, 58), "GO!", 46, D.GOLD, null, 5)


func _gauge(p: Vector2, kind: String, amount: float, col: Color) -> void:
	HudIcons.draw(_ui, kind, p, 10, col)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for j in 10:
		var a := clampf(amount * 10 - j, 0, 1)
		var tint := Color("334052").lerp(col, a)
		points.append(p + Vector2(22 + j * 11, -5.4))
		points.append(p + Vector2(19 + j * 11, 5.4))
		colors.append(tint)
	_ui.draw_multiline_colors(points, colors, 8.0)


func _markers(player: Combatant, camera: Camera3D, size: Vector2) -> void:
	var separation := [0, 0]
	var seat: int = game.seats.find(player)
	for c in game.combatants:
		# The seat's lock (on or off screen) belongs to its reticle.
		if c == player or not c.alive or c == player.target:
			continue
		var pos: Vector3 = c.car.global_position
		var local := camera.to_local(pos)
		# Frontier contacts beyond this range belong on the radar, never
		# stacked against the edge of the other seat.
		if game.storm and local.length_squared() > 100.0 * 100.0:
			continue
		var p := camera.unproject_position(pos) * size / camera.get_viewport().get_visible_rect().size
		if local.z >= 0 or not Rect2(Vector2(42, 71), size - Vector2(84, 159)).has_point(p):
			# Large online grids use the radar for distant traffic. Keep the
			# remaining arrows inside this player's half of the shared screen.
			if game is OnlineMode and local.length_squared() > 100.0 * 100.0:
				continue
			var dir := 1 if local.x >= 0 else -1
			var side := int(dir > 0)
			if separation[side] + 15 >= size.y * 0.5:
				continue
			var tip := size * 0.5 + Vector2((size.x * 0.5 - 19) * dir, separation[side])
			separation[side] += 28
			var path := PackedVector2Array([tip - Vector2(11 * dir, 11), tip, tip - Vector2(11 * dir, -11)])
			_ui.draw_polyline(path, D.INK, 8, true)
			_ui.draw_polyline(path, c.color, 4, true)
			continue
		var extent := clampf(870.0 / local.length(), 17.0, 47.0)
		# Only bots have a 3D nameplate. A player's tag belongs on the other screen.
		var ally := Combatant.allied(player, c)
		if c.is_player and (_visible_rival[seat] or ally):
			var bar := p - Vector2(0, extent * 0.74 + 9)
			var tag: String = "ALLY  " + c.display_name if ally else c.display_name
			D.label(_ui, bar - Vector2(0, 14), tag, 18, c.color, null, 3)
			_ui.draw_rect(Rect2(bar - Vector2(32, 4), Vector2(64, 8)), D.INK)
			var life: float = clampf(c.health / c.max_health, 0, 1)
			_ui.draw_rect(Rect2(bar - Vector2(30, 2), Vector2(60 * life, 4)), D.CYAN if c.shield > 0 else c.color)
	var r: TargetReticle = _reticles[seat] if seat >= 0 else null
	if r != null:
		var xf := Transform2D.IDENTITY.scaled(size / camera.get_viewport().get_visible_rect().size)
		var view := Rect2(Vector2(42, 71), size - Vector2(84, 159))
		r.draw(_ui, camera, xf, view, null, 0.8)
		var viewport := camera.get_viewport().get_visible_rect().size
		var anchor: Vector2 = camera.sight_point(viewport * Vector2(0.5, 0.55))
		if anchor.is_finite():
			var sight: Vector2 = xf * anchor
			if view.has_point(sight):
				r.draw_sight_meter(_ui, sight)
				_ui.draw_circle(sight, 3.0, D.INK)
				_ui.draw_circle(sight, 1.7, D.IVORY)


func _results(mid: Vector2) -> void:
	_ui.draw_rect(Rect2(Vector2.ZERO, mid * 2), Color("080e18e9"))
	var win: Combatant = game.winner
	var selected: bool = game.options.has("garage_ids") or game.options.has("rivals")
	if selected and win in game.seats and not game.coop:
		var id := GameMode.local_driver(game.options, game.seats.find(win))
		var bio := CarRoster.info(id)
		FACES.figure(_ui, id, Rect2(mid + Vector2(-461, -313), Vector2(239, 239)), game.flow.time_in_state)
		D.plate(_ui, Rect2(mid + Vector2(-463, -96), Vector2(240, 33)), bio.accent, bio.accent.darkened(0.17))
		D.label(_ui, mid + Vector2(-343, -80), bio.driver + "    /    " + bio.name, 21, D.INK)
	var title := "CO-OP VS AI" if game.coop else ("BOUNTY" if game.bounty else "SPLIT SCREEN")
	var night: bool = game.options.get("night_crew", false)
	if night:
		title = game.chapter.title
	var cup: bool = game.options.has("split_cup")
	var totals: Array = []
	if cup:
		title = "FINAL CALL    /    %d OF 3" % (game.options.split_cup + 1)
		totals = preload("res://scripts/game/split_cup.gd").scores(game)
	D.label(_ui, mid - Vector2(0, 273), title + "    /    " + game.map.display_name.to_upper(), 19, D.STEEL, D.SMALL)
	HudIcons.draw(_ui, "crown", mid - Vector2(0, 215), 28, D.GOLD)
	var headline := win.display_name + " WINS"
	if game.coop:
		headline = "CREW WINS" if win in game.seats else "RIVALS WIN"
		headline += "    %d - %d" % [game.team_score(win.team), game.team_score(3 - win.team)]
	D.label(_ui, mid - Vector2(0, 144), headline, 72, win.color)
	var ranks: Array = game.standings()
	for j in 3:
		D.label(_ui, mid + Vector2(26 + 129 * j, -69), ["POINTS" if game.bounty else "KOS", "WRECKS", "CUP" if cup else "WINS"][j], 15, D.STEEL, D.SMALL)
	for rank in ranks.size():
		var c: Combatant = ranks[rank]
		var pos := mid + Vector2(0, rank * 57 - 19)
		var winning: bool = rank == 0 or Combatant.allied(win, c)
		D.field(_ui, Rect2(pos - Vector2(350, 26), Vector2(700, 52)), c.color.darkened(0.6) if winning else D.PANEL)
		D.plate(_ui, Rect2(pos - Vector2(350, 26), Vector2(70, 52)), c.color, c.color.darkened(0.25))
		D.label(_ui, pos - Vector2(315, 0), str((rank / 2 if game.coop else rank) + 1), 29, D.INK)
		if game.coop or (selected and c in game.seats):
			var id: String = c.car.get_meta("visual_variant")
			var driver: String = CarRoster.info(id).driver
			var tag := c.display_name if c in game.seats else "AI"
			FACES.badge(_ui, id, Rect2(pos + Vector2(-265, -23), Vector2(46, 46)))
			D.label(_ui, pos - Vector2(122, 0), tag + "    " + driver, 22, c.color)
		else:
			D.label(_ui, pos - Vector2(166, 0), c.display_name, 26, c.color)
		var series: String = str(game.series.get(game.series_key(c), 0))
		if cup:
			series = str(totals[game.seats.find(c)]) if c in game.seats else "–"
		for j in 3:
			D.label(
				_ui,
				pos + Vector2(26 + 129 * j, 0),
				str([game.score_for(c), c.deaths, series][j]),
				26,
				D.IVORY
			)
	var alternate := "DEMO HOME" if game.options.get("demo", false) else "NEXT ARENA"
	var primary := "REMATCH"
	if night:
		alternate = "READ STORY" if win in game.seats else ""
		if not alternate:
			primary = "RETRY"
	if cup:
		alternate = "RETRY"
		primary = "NEXT STAGE"
	var center := mid + Vector2(0, 249)
	var gap := 282.0 if alternate else 150.0
	UITheme.pair_prompt(_ui, center - Vector2(gap, 0), game.cameras, "ENTER", "A", primary)
	if alternate:
		UITheme.pair_prompt(_ui, center, game.cameras, "TAB", "Y", alternate)
	UITheme.pair_prompt(_ui, center + Vector2(gap, 0), game.cameras, "ESC", "START", "MENU")

extends CanvasLayer
## Presentation is downstream of local or server confirmation. A cue never
## spends ammo, selects targets, applies damage, or predicts a successful hit.
const RADIO := preload("res://scripts/audio/signature_radio.gd")
const MARKER := preload("res://scripts/steam/signature_marker.gd")
const ART := preload("res://scripts/fx/signature_field.gd")
const FACE := preload("res://scripts/ui/driver_faces.gd")
const D := preload("res://scripts/ui/race_instruments.gd")
const GROUP := &"signature_stages"
const DRAW_RANGE := 150.0
const INVITED := preload("res://scripts/game/challengers.gd")
const LIFE := 4.4
const RESULT := 2.1
const STING_AT := 0.66

var _game
var _screen := Control.new()
var _events: Array[Cast] = []
var _sting: AudioStreamPlayer


class Cast:
	var actor: int
	var start_ms := Time.get_ticks_msec()
	var local_driver: bool
	var variant: String
	var face: String
	var contacts := {}
	var loss := 0.0
	var kill_index := 0
	var kos := {}
	var lifted := false
	var played := false
	var callsign: String
	var team: int
	var center: Vector3
	var radius: float
	var windup: float
	var age := 0.0
	var resolved := -1.0
	var ring: MeshInstance3D

	func _init(driver, id: String, origin: Vector3, reach: float, delay: float) -> void:
		actor = driver.get_instance_id()
		local_driver = driver.is_player
		variant = id
		face = driver.get_meta("challenger", id)
		callsign = driver.display_name.strip_escapes().left(16)
		team = driver.team
		center = origin
		radius = reach
		windup = delay

	## Use only confirmed kills logged since this driver made the call.
	## Kill and damage rows can be delivered in either order. Neither an
	## unrelated wreck nor a downed team member earns a KO.
	func tally(log: Array, source) -> void:
		for i in range(kill_index, log.size()):
			var entry: Dictionary = log[i]
			if is_instance_valid(entry.killer) and entry.killer == source \
					and is_instance_valid(entry.victim) and str(entry.weapon).to_lower() == "special":
				kos[entry.victim.get_instance_id()] = true
		kill_index = log.size()

	func headline() -> String:
		match kos.size():
			0:
				return "%d HITS" % contacts.size() if contacts.size() >= 2 else ""
			1:
				return "KNOCKOUT"
			2:
				return "DOUBLE KO"
			3:
				return "TRIPLE KO"
		return "%d KOs" % kos.size()

	func clear_warning() -> void:
		if is_instance_valid(ring):
			ring.hide()
			ring.queue_free()
			ring = null

	func danger(viewer, offset: Vector3) -> bool:
		if radius <= 0 or resolved >= 0 or age >= windup or not viewer.alive:
			return false
		if viewer.get_instance_id() == actor or (team != 0 and viewer.team == team):
			return false
		var left := windup - age
		if viewer.shield > left:
			return false
		# Warn a fast driver who will cross the rim just as the wave breaks.
		var approach: Vector3 = viewer.car.linear_velocity * left
		return minf(offset.length(), (offset - approach).length()) <= radius + 0.6


func _init(game) -> void:
	_game = game
	name = "SignatureShow"
	layer = 7
	set_process(false)


func _ready() -> void:
	add_to_group(GROUP)
	add_child(_screen)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.draw.connect(_paint)


static func _stage(driver):
	for stage in driver.get_tree().get_nodes_in_group(GROUP):
		if stage.has_method("_announce") and driver in stage._game.combatants:
			return stage
	return null


static func nearby(driver, origin: Vector3) -> bool:
	var show = _stage(driver)
	return driver.is_player or (show != null and show._distance(origin) < DRAW_RANGE)


static func cue(driver, variant: String, origin: Vector3, radius: float, delay: float) -> void:
	RADIO.play(driver, variant, origin)
	var show = _stage(driver)
	if show == null or (not driver.is_player and show._distance(origin) >= DRAW_RANGE):
		return
	show._announce(driver, variant, origin, radius, delay)


static func resolve(driver, variant: String, origin: Vector3, radius: float) -> void:
	RADIO.impact(driver, variant, origin)
	var show = _stage(driver)
	if show == null or (not driver.is_player and show._distance(origin) >= DRAW_RANGE):
		return
	show._payoff(driver, variant, origin, radius)


## These come only from accepted hit events. In networked play they may
## arrive in the same transaction as the release, in either order.
static func contact(driver, victim, amount: float) -> void:
	if amount <= 0:
		return
	var show = _stage(driver)
	if show:
		show._register(driver, victim, amount)


func _register(driver, victim, amount: float) -> void:
	var id: int = victim.get_instance_id()
	for pulse in _events:
		if pulse.actor != driver.get_instance_id() or pulse.radius <= 0 or pulse.contacts.has(id):
			continue
		pulse.contacts[id] = amount
		pulse.loss += amount
		for i in (2 if _split() else 1):
			var cam = _camera(i)
			if not UserSettings.reduced_motion and _viewer(i) == victim and is_instance_valid(cam) and cam.has_method("add_shake"):
				cam.add_shake(0.23)
		break


func _split() -> bool:
	return _game.get("cameras") != null and _game.cameras.size() == 2


func _camera(seat: int):
	return _game.cameras[seat] if _split() else _game.cam


func _viewer(seat: int):
	# A spectator gets transmissions from the fight on camera.
	var cam = _camera(seat)
	if is_instance_valid(cam) and is_instance_valid(cam.target):
		var watched = cam.target.get_node_or_null("Combat")
		if watched:
			return watched
	return _game.seats[seat] if _split() else _game.player


func _distance(origin: Vector3) -> float:
	var best := INF
	for i in (2 if _split() else 1):
		var person = _viewer(i)
		if is_instance_valid(person) and is_instance_valid(person.car):
			best = minf(best, person.car.global_position.distance_to(origin))
	return best


func _announce(driver, variant: String, origin: Vector3, radius: float, delay: float) -> void:
	for old in _events:
		if old.actor == driver.get_instance_id():
			_close(old)
			_events.erase(old)
			break
	var cast := Cast.new(driver, variant, origin, radius, delay)
	cast.kill_index = _game.kill_log.size()
	_events.append(cast)
	set_process(true)
	if delay <= 0:
		return
	cast.ring = ART.telegraph(_game.main, variant, origin, radius, delay)
	for i in (2 if _split() else 1):
		var cam = _camera(i)
		if _viewer(i) == driver and is_instance_valid(cam) and cam.has_method("signature_focus"):
			cam.signature_focus(delay, variant)


func _payoff(driver, variant: String, origin: Vector3, radius: float) -> void:
	for cast in _events:
		if driver.get_instance_id() == cast.actor and cast.variant == variant:
			cast.resolved = cast.age
			cast.clear_warning()
			break
	var near := _distance(origin) < 60
	ART.break_wave(_game.main, driver.car, variant, origin, radius, near)
	for i in (2 if _split() else 1):
		var cam = _camera(i)
		if _viewer(i) == driver and is_instance_valid(cam) and cam.has_method("signature_focus"):
			cam.signature_focus(0.0, variant)


## A one-bar answer from the game's lute and hand percussion. One SFX
## voice shared by both seats, never played for a spectator or remote AI.
func _celebrate(cast: Cast, source) -> void:
	cast.tally(_game.kill_log, source)
	if cast.played or cast.resolved < 0.0 or (cast.kos.is_empty() and cast.contacts.size() < 2):
		return
	if not cast.lifted:
		cast.lifted = true
		for seat in (2 if _split() else 1):
			var cam = _camera(seat)
			if _viewer(seat) == source and is_instance_valid(cam) and cam.has_method("signature_encore"):
				cam.signature_encore()
	if cast.age - cast.resolved < STING_AT:
		return
	cast.played = true
	if not AudioDirector.playback_enabled() or (is_instance_valid(_sting) and _sting.playing):
		return
	if not is_instance_valid(_sting):
		_sting = AudioStreamPlayer.new()
		_sting.bus = "SFX"
		_sting.stream = AudioDirector.load_stream("encore")
		add_child(_sting)
	_sting.volume_db = -8.5 if not cast.kos.is_empty() else -12.0
	if _sting.stream:
		_sting.play()


func _close(cast: Cast) -> void:
	cast.clear_warning()
	if cast.local_driver and cast.radius > 0.0 and cast.resolved >= 0:
		# The final KO can end the round in the same frame as the hit.
		cast.tally(_game.kill_log, instance_from_id(cast.actor))
		MARKER.finish(self, cast)


func _process(dt: float) -> void:
	for i in range(_events.size() - 1, -1, -1):
		var cast := _events[i]
		cast.age += dt
		var source := instance_from_id(cast.actor)
		var canceled: bool = cast.resolved < 0 and (not source or not source.alive)
		if cast.age >= LIFE or _game.state != _game.PLAYING or canceled:
			if canceled or _game.state != _game.PLAYING:
				for seat in (2 if _split() else 1):
					var cam = _camera(seat)
					if is_instance_valid(cam) and cam.has_method("clear_signature_focus") and _viewer(seat) == source:
						cam.clear_signature_focus()
			_close(cast)
			_events.remove_at(i)
		elif source and source.is_player and cast.radius > 0.0:
			_celebrate(cast, source)
	if _game.state != _game.PLAYING and is_instance_valid(_sting):
		_sting.stop()
	_screen.queue_redraw()
	set_process(not _events.is_empty())


func _paint() -> void:
	if _events.is_empty() or _game.state != _game.PLAYING:
		return
	var split := _split()
	var scale_ui := minf(_screen.size.x / 1280.0, _screen.size.y / 720.0)
	if scale_ui <= 0:
		return
	var span := _screen.size / scale_ui
	if split:
		span.y *= 0.5
	for seat in (2 if split else 1):
		var viewer = _viewer(seat)
		var camera = _camera(seat)
		if not is_instance_valid(viewer) or not is_instance_valid(viewer.car) or not is_instance_valid(camera):
			continue
		var top := Vector2(0.0, span.y * seat) * scale_ui
		_screen.draw_set_transform(top, 0.0, Vector2.ONE * scale_ui)
		var best: Cast
		var priority := -INF
		var hazard := false
		for cast in _events:
			var offset: Vector3 = cast.center - viewer.car.global_position
			var owned: bool = cast.actor == viewer.get_instance_id()
			var struck := cast.contacts.has(viewer.get_instance_id())
			if not owned and not struck and (cast.age >= 2.25 or offset.length_squared() > RADIO.RANGE * RADIO.RANGE):
				continue
			var threat := cast.danger(viewer, offset)
			# Imminent threats outrank my own cast. Only one caption per
			# viewport, but expose bearings for simultaneous hostile waves.
			if threat:
				_bearing(camera, offset, span, split)
			var score := 100.0 - cast.age * 30.0 - offset.length()
			if threat:
				score = 400.0 - (cast.windup - cast.age)
			elif owned:
				score = 200.0 - cast.age
			elif struck:
				score = 150.0 - cast.age
			if score > priority:
				best = cast
				priority = score
				hazard = threat
		if best == null:
			continue
		var mine: bool = best.actor == viewer.get_instance_id()
		var friendly: bool = not mine and best.team != 0 and best.team == viewer.team
		var tone: Color = CarRoster.info(best.variant).accent
		if hazard or mine:
			_edges(best, span, D.ALERT if hazard else tone, hazard)
		if mine:
			_glints(best, span, tone)
		if best.windup > best.age and best.resolved < 0 and (mine or hazard):
			_fuse(best, span, split, tone, hazard)
		var k := scale_ui * (0.84 if split else 1.0)
		# In a short viewport, leave room for the unlock and freeze receipts
		# above this card, and for the Heat strip below it.
		var base := Vector2(24, 128 if split else 177)
		if not UserSettings.reduced_motion:
			base.x -= 125 * pow(1.0 - minf(1.0, best.age / 0.18), 3.0)
			base.x -= 470 * pow(maxf(0, 1.0 - (LIFE - best.age) / 0.21), 2.0)
		_screen.draw_set_transform(top + base * scale_ui, 0, Vector2.ONE * k)
		if best.age >= RESULT and best.resolved >= 0 and (mine or best.contacts.has(viewer.get_instance_id())):
			_result(best, tone, viewer, mine)
		elif best.age < 2.25:
			_card(best, tone, mine, friendly, hazard)


## Once the driver has spoken, leave room for the fight. The camera and
## near-field lens glints are optional. The scored result is always readable.
func _result(cast: Cast, tone: Color, viewer, mine: bool) -> void:
	var kit := CarRoster.info(cast.variant)
	if mine and (cast.contacts.size() > 1 or not cast.kos.is_empty()):
		_finish(cast, tone)
		return
	var own_loss := float(cast.contacts.get(viewer.get_instance_id(), 0))
	var ink := D.ALERT if own_loss > 0 else tone
	var label: String = kit.signature
	if mine and cast.loss > 0:
		var hits := cast.contacts.size()
		label = "%d HIT%s     %d DMG" % [hits, "S" if hits > 1 else "", roundi(cast.loss)]
	elif own_loss > 0:
		label = "%s    -%d" % [kit.signature, roundi(own_loss)]
	elif mine and cast.radius <= 0:
		label = "HEAT REFILL" if cast.variant == "raider" else "REPAIR PULSE"
	var width := 263.0
	D.plate(_screen, Rect2(-38, 0, width + 34, 68), Color(D.INK, 0.92), D.INK, 17)
	FACE.badge(_screen, cast.face, Rect2(1, 2, 64, 64))
	var bio := INVITED.info(cast.face)
	_screen.draw_string(D.SMALL, Vector2(78, 24), bio.driver, HORIZONTAL_ALIGNMENT_LEFT, 150, 19, ink)
	_screen.draw_string(D.SMALL, Vector2(76, 53), label, HORIZONTAL_ALIGNMENT_LEFT, 181, 25, D.IVORY)
	var life := (LIFE - cast.age) / (LIFE - RESULT)
	_screen.draw_rect(Rect2(65, 64, 180 * life, 3), ink)


## Fold the transmission into a race-poster strip in the same gutter.
## The winning kit is still visible, and the last edge is a lifetime bar.
func _finish(cast: Cast, tone: Color) -> void:
	var bio := INVITED.info(cast.face)
	var ink := D.GOLD if not cast.kos.is_empty() else tone
	var t := cast.age - RESULT
	var pop := 0.0 if UserSettings.reduced_motion else sin(PI * minf(t / .32, 1.0))
	var dark := Color(D.INK, 0.94)
	D.plate(_screen, Rect2(-48, 5, 404, 102), ink.darkened(.74), dark, 27)
	D.plate(_screen, Rect2(-48, 9, 403, 96), dark, D.INK, 27)
	D.plate(_screen, Rect2(-45, 3, 176, 102), tone.darkened(.07), tone.darkened(.78), 24)
	for i in 4:
		var corner := Vector2(104 + 5 * i, 89 - 22 * i)
		var points := PackedVector2Array([corner + Vector2.UP * 9, corner + Vector2.RIGHT * 7,
				corner + Vector2.DOWN * 9, corner + Vector2.LEFT * 7, corner + Vector2.UP * 9])
		_screen.draw_polyline(points, dark, 2, true)
	var box := Rect2(-10, -14, 120, 120).grow(pop * 4.0)
	FACE.figure(_screen, cast.face, box, cast.age)
	var banner := "%s   /   %s" % [bio.driver, CarRoster.info(cast.variant).signature]
	_screen.draw_string(D.SMALL, Vector2(145, 29), banner, HORIZONTAL_ALIGNMENT_LEFT, 192, 20, D.IVORY)
	_screen.draw_string(D.SMALL, Vector2(134, 67), cast.headline(), HORIZONTAL_ALIGNMENT_LEFT, 198, 42 + roundi(2 * pop), ink)
	var detail := "%d DMG" % roundi(cast.loss)
	if not cast.kos.is_empty() and cast.contacts.size() > 1:
		detail = "%d HITS     " % cast.contacts.size() + detail
	if cast.loss > 0.0:
		_screen.draw_string(D.SMALL, Vector2(124, 94), detail, HORIZONTAL_ALIGNMENT_LEFT, 194, 23, D.IVORY)
	var remaining := (LIFE - cast.age) / (LIFE - RESULT)
	_screen.draw_rect(Rect2(-35, 104, 362 * remaining, 4), ink)
	UITheme.slashes(_screen, Vector2(346, 10), 24, 3, ink)


func _glints(cast: Cast, span: Vector2, ink: Color) -> void:
	if cast.resolved < 0 or UserSettings.reduced_motion:
		return
	var t := (cast.age - cast.resolved) / .67
	if t >= 1:
		return
	# Bars of reflected light run outwards along the screen edge after a
	# strike. Keep the central 64% clear for bodies, aiming and split HUDs.
	for side: int in [-1, 1]:
		var edge := span.x * (1 if side == 1 else 0)
		for j in 9:
			var line := clampf((t - (j % 4) * .04) / .84, 0., 1.)
			var front := 1.0 - pow(1.0 - line, 2.)
			var trail := sin(line*PI)
			var x := -side * (1.0 - front) * span.x * (.11 + (j % 3) * .025)
			var y := span.y * (.16 + .085 * j)
			var tip := Vector2(edge + x, y)
			var tail := tip - Vector2(side * 80.0, (j - 4) * 8.0) * trail
			_screen.draw_line(tip, tail, Color(ink, .55 * trail), 3.5, true)
			_screen.draw_line(tip, tip.lerp(tail, .45), Color(D.IVORY, .84 * trail), 1.5, true)


func _card(cast: Cast, tone: Color, mine: bool, friendly: bool, hazard: bool) -> void:
	var kit := CarRoster.info(cast.variant)
	var face := INVITED.info(cast.face)
	var label: String = face.driver
	if not mine and cast.callsign and cast.callsign.to_upper() != face.driver:
		label += "    /    " + cast.callsign.to_upper()
	else:
		label += "    /    " + face.district
	var ink := D.ALERT if hazard else (D.CYAN if friendly else tone)
	var quote: String = face.get("line", RADIO.line(cast.variant)) if UserSettings.driver_captions else ""
	var h := 108 if quote else 86
	# A sun disk behind the printed driver, framed by a woven end stop.
	D.plate(_screen, Rect2(-64, 4, 464, h), Color(D.INK, 0.95), D.INK, 26)
	D.plate(_screen, Rect2(-39, 0, 193, h + 5), ink.darkened(0.33), ink.darkened(0.75), 31)
	_screen.draw_circle(Vector2(55, 43), 59.0, tone, true, -1, true)
	for i in 5:
		var p := Vector2(102 + 4 * i, 102 - 20 * i)
		_screen.draw_polyline(PackedVector2Array([p + Vector2.UP * 10, p + Vector2.RIGHT * 8,
			p + Vector2.DOWN * 10, p + Vector2.LEFT * 8, p + Vector2.UP * 10]), Color(D.INK, 0.75), 2.0, true)
	var portrait := 145 if quote else 123
	FACE.figure(_screen, cast.face, Rect2(59 - portrait * 0.5, -32, portrait, portrait), cast.age)
	D.plate(_screen, Rect2(-55, h, 425, 5), tone, tone, 2)
	var name_size := mini(19, floori(19 * 221.0 / maxf(1, D.SMALL.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x)))
	_screen.draw_string(D.SMALL, Vector2(159, 26), label, HORIZONTAL_ALIGNMENT_LEFT, 221, maxi(15, name_size), ink.lightened(0.12))
	_screen.draw_string(D.SMALL, Vector2(142, 66), kit.signature, HORIZONTAL_ALIGNMENT_LEFT, 228, 39, D.IVORY)
	HudIcons.draw_emblem(_screen, kit.emblem, Vector2(353, 47), 18, tone)
	if quote:
		var font := ThemeDB.fallback_font
		var px := 21
		while px > 15 and font.get_string_size(quote, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 229:
			px -= 1
		_screen.draw_string(font, Vector2(139, 94), quote, HORIZONTAL_ALIGNMENT_LEFT, 229, px, D.IVORY)
	UITheme.slashes(_screen, Vector2(394, 8), 18, 3, ink)


func _fuse(cast: Cast, span: Vector2, split: bool, tone: Color, hazard: bool) -> void:
	# Leave the centre clear for the opening signal, storm and duos strip.
	var y := 104.0
	match _game.mode_id():
		"bounty":
			y = 120.0
		"royale", "duos":
			y = 205.0
	var c := Vector2(span.x * 0.5, 74.0 if split else y)
	var color := D.ALERT if hazard else tone
	var left := cast.windup - cast.age
	D.field(_screen, Rect2(c.x - 109, c.y - 19, 218, 44), Color(D.INK, 0.92))
	var title: String = "EVADE" if hazard else CarRoster.info(cast.variant).signature
	D.label(_screen, c + Vector2(-21, -2), title, 25, D.IVORY)
	D.label(_screen, c + Vector2(71, -2), "%.1f" % (ceilf(left * 10) / 10), 25, color.lightened(0.14))
	var width := 203 * clampf(left / cast.windup, 0, 1)
	_screen.draw_rect(Rect2(c.x - width * 0.5, c.y + 17, width, 5), color)


func _bearing(camera: Camera3D, offset: Vector3, span: Vector2, split: bool) -> void:
	var dir := Vector2(offset.dot(camera.global_basis.x), offset.dot(camera.global_basis.z))
	dir = dir.normalized() if dir.length() > 0.1 else Vector2.UP
	var half := dir.orthogonal() * 16
	var tip := span * 0.5 + dir * (65.0 if split else 111.0)
	var edge := PackedVector2Array([tip - dir * 12 - half, tip + dir * 3, tip - dir * 12 + half])
	_screen.draw_polyline(edge, D.INK, 12.0, true)
	_screen.draw_polyline(edge, D.ALERT, 7.0, true)


func _edges(cast: Cast, span: Vector2, ink: Color, hazard: bool) -> void:
	if UserSettings.reduced_motion:
		return
	var amp := 0.45 if hazard else 0.25
	if cast.resolved >= 0:
		amp = 0.7 * maxf(0, 1.0 - (cast.age - cast.resolved) / 0.41)
	if amp <= 0:
		return
	for x in [0.0, span.x]:
		var sign_x := 1 if x == 0 else -1
		UITheme.fade(_screen, Rect2(x, 0, sign_x * 96, span.y), Color(ink, amp * 0.57), Color(ink, 0.0))
		_screen.draw_rect(Rect2(x if x == 0 else span.x - 5, 0, 5, span.y), Color(ink, amp))

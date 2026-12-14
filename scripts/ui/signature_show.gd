extends CanvasLayer
## Presentation is downstream of local or server confirmation. A cue never
## spends ammo, selects targets, applies damage, or predicts a successful hit.
const RADIO := preload("res://scripts/audio/signature_radio.gd")
const ART := preload("res://scripts/fx/signature_field.gd")
const FACE := preload("res://scripts/ui/driver_faces.gd")
const D := preload("res://scripts/ui/race_instruments.gd")
const GROUP := &"signature_stages"
const DRAW_RANGE := 150.0
const LIFE := 2.1

var _game
var _screen := Control.new()
var _events: Array[Cast] = []


class Cast:
	var actor: int
	var variant: String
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
		variant = id
		callsign = driver.display_name.strip_escapes().left(16)
		team = driver.team
		center = origin
		radius = reach
		windup = delay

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
			old.clear_warning()
			_events.erase(old)
			break
	var cast := Cast.new(driver, variant, origin, radius, delay)
	_events.append(cast)
	set_process(true)
	if delay <= 0:
		return
	cast.ring = ART.telegraph(_game.main, variant, origin, radius, delay)
	for i in (2 if _split() else 1):
		var cam = _camera(i)
		if _viewer(i) == driver and is_instance_valid(cam) and cam.has_method("signature_focus"):
			cam.signature_focus(delay)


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
			cam.signature_focus(0.0)


func _process(dt: float) -> void:
	for i in range(_events.size() - 1, -1, -1):
		var cast := _events[i]
		cast.age += dt
		var source := instance_from_id(cast.actor)
		var canceled: bool = cast.resolved < 0 and (not source or not source.alive)
		if cast.age >= LIFE or _game.state != _game.PLAYING or canceled:
			cast.clear_warning()
			_events.remove_at(i)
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
			if not owned and offset.length_squared() > RADIO.RANGE * RADIO.RANGE:
				continue
			var threat := cast.danger(viewer, offset)
			# Imminent threats outrank my own cast. Only one caption per
			# viewport, but expose bearings for simultaneous hostile waves.
			if threat:
				_bearing(camera, offset, span, split)
			var score := 400.0 - (cast.windup - cast.age) if threat else (
				200.0 - cast.age if owned else 100.0 - cast.age * 30.0 - offset.length())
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
		_card(best, tone, mine, friendly, hazard)


func _card(cast: Cast, tone: Color, mine: bool, friendly: bool, hazard: bool) -> void:
	var face := CarRoster.info(cast.variant)
	var label: String = face.driver
	if not mine and cast.callsign and cast.callsign.to_upper() != face.driver:
		label += "    /    " + cast.callsign.to_upper()
	else:
		label += "    /    " + face.district
	var ink := D.ALERT if hazard else (D.CYAN if friendly else tone)
	var quote := RADIO.line(cast.variant) if UserSettings.driver_captions else ""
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
	FACE.figure(_screen, cast.variant, Rect2(59 - portrait * 0.5, -32, portrait, portrait), cast.age)
	D.plate(_screen, Rect2(-55, h, 425, 5), tone, tone, 2)
	var name_size := mini(19, floori(19 * 232.0 / maxf(1, D.SMALL.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x)))
	_screen.draw_string(D.SMALL, Vector2(148, 26), label, HORIZONTAL_ALIGNMENT_LEFT, 232, maxi(15, name_size), ink.lightened(0.12))
	_screen.draw_string(D.SMALL, Vector2(142, 66), face.signature, HORIZONTAL_ALIGNMENT_LEFT, 228, 39, D.IVORY)
	HudIcons.draw_emblem(_screen, face.emblem, Vector2(353, 47), 18, tone)
	if quote:
		var font := ThemeDB.fallback_font
		var px := 21
		while px > 15 and font.get_string_size(quote, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > 229:
			px -= 1
		_screen.draw_string(font, Vector2(139, 94), quote, HORIZONTAL_ALIGNMENT_LEFT, 229, px, D.IVORY)
	UITheme.slashes(_screen, Vector2(394, 8), 18, 3, ink)


func _fuse(cast: Cast, span: Vector2, split: bool, tone: Color, hazard: bool) -> void:
	var c := Vector2(span.x * 0.5, 74 if split else 176)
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

extends Control
## Seat-local navigation. A single metre projection drives the HUD, the shader,
## cursor hit tests and pin distances. No gameplay action is read through Input.
const ROUTES := preload("res://scripts/ai/frontier_routes.gd")
const ATLAS := preload("res://scripts/ui/arena_atlas.gd")
const D := preload("res://scripts/ui/race_instruments.gd")
const SIGNS := preload("res://scripts/ui/supply_labels.gd")
const LAND := preload("res://scripts/world/wafra_land.gd")
const RULES := preload("res://scripts/game/storm_rules.gd")
const PAPER := preload("res://scripts/shaders/frontier_chart.gdshader")
const MARK := preload("res://scripts/ui/navigation_marks.gd")
const CONTACT := 200.0
const PRIORITIES := ["repair", "shield", "power", "heat"]
const HOLD := 0.42

var storm
var game
var expanded := false
var _subject
var _seat := 0
var _split := false
var _camera
var _car: Node3D
var _view: LocalCarInput
var _mode := ""
var _pitch
var _sheet := {}
var _paper := ColorRect.new()
var _ink := ShaderMaterial.new()
var _marks := Control.new()
var _ratio := 1.0
var _at := Vector2.ZERO
var _here := Vector2.ZERO
var _centre := Vector2.ZERO
var _heading := 0.0
var _yaw := 0.0
var _radius := 75.0
var _span := 220.0
var _cursor := Vector2.ZERO
var _pin := {}
var _roads: ROUTES
var _trail := PackedVector2Array()
var _trail_start := Vector2.INF
var _trail_end := Vector2.INF
var _hold := -1.0
var _nearest := {}
var _pads := []
var _scan_in := 0.0
var _place := ""
var _goal := {}
var _round := -1


static func install(match_game) -> void:
	# CrownStorm mounts the same chart alongside its storm readouts. Online
	# clients may learn the playlist later, when their first match row arrives.
	if match_game.storm or DisplayServer.get_name() == "headless":
		return
	var layer := CanvasLayer.new()
	layer.layer = 8
	layer.name = "Navigation"
	match_game.add_child(layer)
	var cameras = match_game.get("cameras")
	var split: bool = cameras is Array and cameras.size() > 1
	for i in (2 if split else 1):
		layer.add_child(new(null, match_game, i, split))


func _init(front, match_game = null, seat := 0, split := false) -> void:
	name = "FrontierChart" if seat == 0 else "FrontierChartP2"
	storm = front
	game = storm.game if storm else match_game
	_seat = seat
	_split = split
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if split:
		anchor_top = seat * 0.5
		anchor_bottom = anchor_top + 0.5
		clip_contents = true
	_ink.shader = PAPER
	_ink.set_shader_parameter("dust", storm != null)
	_paper.material = _ink
	for child in [_paper, _marks]:
		child.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(child)
	_marks.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_marks.draw.connect(_symbols)


func _ready() -> void:
	# Build at scene setup, before countdown. The second seat reuses the
	# first seat's texture and dynamic route references.
	_sheet = ATLAS.for_game(game)
	if RULES.is_frontier(game.map.id):
		var world := game.main.get_node_or_null(game.map.world_node_name) as Node3D
		if world:
			_roads = ROUTES.for_world(world, _sheet.bounds)
	_ink.set_shader_parameter("atlas", _sheet.texture)
	_ink.set_shader_parameter("bounds", _sheet.bounds)


func _exit_tree() -> void:
	_close()


func _close() -> void:
	_hold = -1.0
	expanded = false
	if is_instance_valid(_camera) and _camera.map_focus == self:
		_camera.map_focus = null


func _toggle() -> void:
	if expanded:
		_close()
	else:
		expanded = true
		_camera.map_focus = self
		_cursor = _pin.get("pos", _here)
		_scan_in = 0.0
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -8.0)


func pan_pointer(pixels: Vector2) -> void:
	if expanded and _seat == 0:
		_pan(pixels * (0.76 * UserSettings.mouse_sensitivity / _ratio))


func _pan(pixels: Vector2) -> void:
	_cursor = (_cursor + pixels * (_span / _radius)).limit_length(_sheet.bounds)


func _physics_process(delta: float) -> void:
	if not visible or not _view or _sheet.is_empty() or not _camera.controls_enabled:
		_hold = -1.0
		return
	if game.state != GameMode.PLAYING or game.storm != storm:
		return
	if _view.tapped("field_map"):
		# Tap once to open. While open, a tap closes and a deliberate hold
		# plants a pin. An edge delivered between ticks is still a full tap.
		if expanded and _wheel():
			# Wheel impulses cannot be held. A second notch confirms the
			# reticle, or closes without a pin when still on the driver.
			if _clearing():
				_pin.clear()
			elif _cursor.distance_to(_here) > 6.0:
				_pin = _selection()
			_toggle()
			return
		if not expanded or not _view.pressed("field_map"):
			_toggle()
			return
		_hold = 0.0
	if not expanded:
		return
	var stick := _view.look_vector().limit_length()
	var amount := clampf((stick.length() - 0.18) / 0.82, 0, 1)
	if amount > 0.0:
		_pan(stick.normalized() * amount * amount * delta * _radius * 2.6)
	if _hold < 0:
		return
	if not _view.pressed("field_map"):
		_toggle()
		return
	_hold += delta
	if _hold >= HOLD:
		_pin = {} if _clearing() else _selection()
		_toggle()


func _wheel() -> bool:
	if not _view or _view.prompt_device() != -1:
		return false
	var code := -UserSettings.display_key("field_map")
	return code >= MOUSE_BUTTON_WHEEL_UP and code <= MOUSE_BUTTON_WHEEL_RIGHT


func _clearing() -> bool:
	return not _pin.is_empty() and _cursor.distance_to(_pin.pos) < 14 * _span / _radius


func _selection() -> Dictionary:
	# A little magnetic padding for a controller. Never snap to vehicles or
	# live tracks that could reveal a target beyond contact range.
	var best := 14.0 * _span / _radius
	var result := {"name": "PIN", "pos": _cursor}
	for site in _sheet.landmarks:
		var dist := _cursor.distance_to(site.pos)
		if dist < best:
			best = dist
			result = {"name": site.name, "pos": site.pos}
	for slot in _pads:
		var point := RULES.flat(slot.position)
		var dist := _cursor.distance_to(point)
		if slot.ready and dist < best:
			best = dist
			result = {"name": "FULL CHARGE" if slot.get("icon") and slot.icon.has_meta(&"supply_run") else slot.kind.to_upper(), "pos": point, "pad": slot}
	return result


func _bind_driver() -> void:
	_mode = game.mode_id()
	_pitch = game.pitch if game.get("pitch") else game
	if _mode == "clash" and game.options.get("bounty", false):
		_mode = "bounty"
	var split_drive: bool = _split and _mode != "rush" and (_mode != "heatball" or _pitch != game)
	_subject = game.seats[_seat] if split_drive else game.player
	_camera = game.cameras[_seat] if _split or _mode == "heatball" else game.cam
	var owner_car: Node3D = _subject.car if split_drive else (_camera.target if _split else game.player_car)
	_view = owner_car.input_source as LocalCarInput
	if storm and not _subject.alive:
		var watched = storm.watching if _seat == 0 else storm.watching_guest
		if is_instance_valid(watched):
			_subject = watched
	elif split_drive and _camera.get("watching") and is_instance_valid(_camera.target):
		var watched := _camera.target.get_node_or_null("Combat") as Combatant
		if watched:
			_subject = watched
	_car = _subject.car if is_instance_valid(_subject) else owner_car


func _process(delta: float) -> void:
	visible = game.storm == storm and game.state in [GameMode.PLAYING, GameMode.COUNTDOWN]
	if game.round_index != _round or not visible:
		_round = game.round_index
		_pin.clear()
		_close()
	if not is_visible_in_tree() or size.y <= 0:
		return
	_bind_driver()
	if expanded and (not _view or _view.prompt_device() == -2):
		_close()
	if not is_instance_valid(_car) or not is_instance_valid(_camera):
		hide()
		return
	_here = RULES.flat(_car.global_position)
	var forward := RULES.flat(-_car.global_basis.z)
	if forward.length_squared() > 0.04:
		_heading = atan2(forward.x, -forward.y)
	_layout()
	_scan_in -= delta
	if _scan_in <= 0.0:
		_scan_in = 0.10
		_scan()
	if not _pin.is_empty() and (_here.distance_to(_pin.pos) < 6 or ("pad" in _pin and not _pin.pad.ready)):
		_pin.clear()
	_goal = _guidance()
	queue_redraw()
	_marks.queue_redraw()


func _layout() -> void:
	_ratio = minf(size.x / 1280.0, size.y / (360.0 if _split else 720.0))
	var vp := size / _ratio
	if expanded:
		if _split:
			# Heatball has a clock at the top of each seat. Clash shares
			# the seam, so leave both edges clear for the score strip.
			var arena_sport := _mode == "heatball"
			_radius = 118.0 if arena_sport else 124.0
			_at = Vector2(vp.x - _radius - 308, vp.y * 0.5 + (16 if arena_sport else 0))
		else:
			_radius = 225.0
			_at = Vector2(vp.x - 560, vp.y * 0.5 + 16)
		_span = _sheet.bounds * 1.04
	else:
		_radius = 62.0 if _split else 89.0
		_at = Vector2(vp.x - (_radius + 34), _radius + (21 if _split else 26))
		_span = clampf(_sheet.bounds * 0.86, 76, 126)
		if storm:
			_span = clampf(storm.radius + 24, 60, 220 if storm.frontier else 126)
	_centre = Vector2.ZERO if expanded else _here
	_yaw = 0.0 if expanded else _heading
	_paper.position = (_at - Vector2.ONE * _radius) * _ratio
	_paper.size = Vector2.ONE * 2.0 * _radius * _ratio
	_ink.set_shader_parameter("centre", _centre)
	_ink.set_shader_parameter("heading", Vector2.from_angle(_yaw))
	_ink.set_shader_parameter("look", RULES.flat(-_camera.global_basis.z).normalized().rotated(-_yaw))
	_ink.set_shader_parameter("span", _span)
	_ink.set_shader_parameter("metres_per_pixel", _span / _radius)
	_ink.set_shader_parameter("local_view", not expanded)
	if storm:
		_ink.set_shader_parameter("eye", Vector3(storm.center.x, storm.center.y, storm.radius))
		_ink.set_shader_parameter("forecast", Vector3(storm.next_center.x, storm.next_center.y, storm.next_radius))


func _project(point: Vector2) -> Vector2:
	return _at + (point - _centre).rotated(-_yaw) * (_radius / _span)


func _within_radar(point: Vector2) -> bool:
	return not storm or point.distance_squared_to(_here) <= CONTACT * CONTACT


func _scan() -> void:
	_pads.clear()
	_nearest.clear()
	_place = _location()
	if _roads:
		_route_pin()
	if not game.pickups:
		return
	for slot in game.pickups.slots:
		if not slot.ready or (storm and storm.distance_outside(slot.position) > 0):
			continue
		var pos := RULES.flat(slot.position)
		var kind: String = slot.kind
		if kind not in _nearest or pos.distance_squared_to(_here) < _here.distance_squared_to(_nearest[kind]):
			_nearest[kind] = pos
		# Keep local detail in a fast-moving window, reserving the wide
		# Wafra view for strategic supplies and clusters of nearby pads.
		if not (storm and storm.frontier) or pos.distance_squared_to(_here) < 260 * 260 or kind in PRIORITIES:
			_pads.append(slot)


## Shared terrain search, per-seat trip. Recalculate only when a driver
## pins a new destination or moves another 32 m. No live opponent input.
func _route_pin() -> void:
	if _pin.is_empty():
		_trail.clear()
		return
	if _trail_end == _pin.pos and _here.distance_squared_to(_trail_start) < 32 * 32 and not _trail.is_empty():
		# Drop a passed bend before the next search, especially on boost.
		while _trail.size() > 2 and (_trail[1] - _here).dot(_trail[1] - _trail[0]) < 0:
			_trail.remove_at(0)
		return
	_trail_start = _here
	_trail_end = _pin.pos
	var path := _roads.path(_here, _pin.pos)
	if path.size() >= 2:
		path[0] = _here
		path[-1] = _pin.pos
	_trail = NavigationServer2D.simplify_path(path, 6.0)


func _location() -> String:
	var name_here: String = game.map.display_name.to_upper()
	var nearest := INF
	# Large arenas also support custom games without a storm. A town
	# label takes precedence over its approach road on either seat.
	if game.map.id in ["wafra", "jal"]:
		nearest = 160.0
		name_here = _jal_land() if game.map.id == "jal" else _wafra_land()
	for site in _sheet.landmarks:
		var metres := _here.distance_to(site.pos)
		if metres < nearest and metres <= site.get("radius", INF):
			nearest = metres
			name_here = site.name
	return name_here


func _jal_land() -> String:
	var r := _here.length()
	if absf(r - 832) < 26:
		return "RIDGE ROAD"
	if r > 1240 and _here.y > 630:
		return "BAY RIM"
	var h := preload("res://scripts/world/jal_land.gd").height(_here.x, _here.y)
	if h < -7:
		return "SALT BASIN"
	if _here.y <= -465 and h > 19:
		return "NORTH SHELF"
	if h > 18:
		return "BLUFFS"
	if absf(absf(_here.x) - absf(_here.y)) < 28:
		return "RIDGE TRAIL"
	return "LOWLANDS"


func _wafra_land() -> String:
	if absf(absf(_here.x) - LAND.wadi(_here.y)) < 60:
		var crossing := minf(absf(_here.y), absf(absf(_here.y) - 480))
		if crossing < 10 and _car and _car.global_position.y >= 0:
			return "CAUSEWAY"
		return "WADI"
	if absf(_here.length() - 792) < 32:
		return "RING ROAD"
	if _here.abs().distance_squared_to(Vector2(640, 356)) < 64 * 64:
		return "PIVOT FIELDS"
	return "OPEN DESERT"


func _gate() -> int:
	return game.indexes[_seat] if _split else game.index


func _guidance() -> Dictionary:
	if _mode == "duos":
		var ally = preload("res://scripts/game/duos.gd").partner(game, _subject)
		if ally and ally.has_meta(&"duos_stranded"):
			return {"name": "REVIVE", "pos": RULES.flat(ally.car.global_position), "color": D.GOLD}
	if storm:
		var to_eye: Vector2 = storm.next_center - _here
		if to_eye.length() > storm.next_radius and (_pin.is_empty() or storm.exposed):
			var edge: Vector2 = storm.next_center - to_eye.normalized() * storm.next_radius
			return {"name": "NEXT EYE", "pos": edge, "color": MARK.SAFE}
	if not _pin.is_empty():
		return {"name": _pin.name, "pos": _pin.pos, "color": MARK.PIN}
	if _mode == "heatball":
		return {"name": "BALL", "pos": RULES.flat(_pitch.ball.global_position), "color": D.GOLD}
	if _mode == "rush" and _gate() < game.gates.size():
		return {"name": "GATE %02d" % (_gate() + 1), "pos": RULES.flat(game.gates[_gate()]), "color": D.GOLD}
	if is_instance_valid(_subject) and _subject.alive and _subject.health < _subject.max_health * 0.35 and "repair" in _nearest:
		return {"name": "REPAIR", "pos": _nearest.repair, "color": MARK.SAFE}
	if storm and not storm.supply.is_empty():
		return {"name": "FULL CHARGE %dS" % storm.run_left, "pos": RULES.flat(storm.supply.position), "color": D.GOLD}
	var marked = game.hud.get("_marked") if _mode == "bounty" else null
	if is_instance_valid(marked) and marked != _subject and marked.alive:
		return {"name": "BOUNTY", "pos": RULES.flat(marked.car.global_position), "color": D.GOLD}
	return {}


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * _ratio)
	if expanded:
		MARK.panel(self, _at, _radius, _split)
	draw_circle(_at, _radius + 9, Color(D.INK, 0.95), true, -1, true)


func _symbols() -> void:
	if not is_instance_valid(_car) or _sheet.is_empty():
		return
	var ci := _marks
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * _ratio)
	var key := _view.label("field_map") if _view else UITheme.action_label("field_map")
	var driver := _project(_here)
	MARK.bezel(ci, _at, _radius, _yaw, expanded)
	if storm:
		var eye := _project(storm.next_center)
		if eye.distance_to(_at) <= _radius:
			MARK.eye(ci, eye)
	if _has_trail():
		var last := driver
		for i in range(1, _trail.size()):
			var next := _project(_trail[i])
			MARK.segment(ci, last, next, _at, _radius - 3, MARK.PIN)
			last = next
	if _mode == "rush":
		_course(ci)
	if _mode == "heatball":
		_sport(ci)
	var occupied := _supplies(ci)
	var supply_box := Rect2()
	if storm and not storm.supply.is_empty():
		var cache := _project(RULES.flat(storm.supply.position))
		if cache.distance_to(_at) < _radius - 12:
			ci.draw_circle(cache, 13, D.INK)
			ci.draw_arc(cache, 12, 0, TAU, 24, D.GOLD, 2.0, true)
			SIGNS.draw(ci, "salvage", cache, 10)
			supply_box = Rect2(cache - Vector2.ONE * 14, Vector2.ONE * 28)
	for gate in _sheet.routes:
		if not is_instance_valid(gate):
			continue
		var pos := _project(RULES.flat(gate.centre()))
		if pos.distance_to(_at) < _radius - 8:
			MARK.route(ci, pos, gate.is_broken)
			occupied.append(Rect2(pos - Vector2.ONE * 10, Vector2.ONE * 20))
	if expanded:
		var pin_box := Rect2()
		if not _pin.is_empty():
			pin_box = Rect2(_project(_pin.pos) - Vector2.ONE * 18, Vector2.ONE * 36)
		MARK.labels(ci, _sheet.landmarks, _at, _radius, _span, driver, _split, occupied, supply_box, pin_box)
		_legend(ci, key)
	else:
		MARK.caption(ci, _at, _radius, key, _place, _goal, _here)
		if not _pin.is_empty() and _goal.get("color") == MARK.PIN:
			_beacon(ci)
	_contacts(ci)
	_waypoint(ci, driver)
	MARK.driver(ci, driver, _heading - _yaw)
	if expanded:
		MARK.cursor(ci, _project(_cursor), maxf(0, _hold) / HOLD)


## A personal waypoint gets a single bearing on the horizon. Stay above
## the sight and clear of the side HUD. No automatic callouts in this space.
func _beacon(ci: Control) -> void:
	var vp := size / _ratio
	var target := Vector3(_pin.pos.x, _car.global_position.y, _pin.pos.y)
	var delta: Vector3 = target - _camera.global_position
	var local: Vector3 = _camera.global_basis.inverse() * delta
	var edge := minf(0.29 * vp.x, 378)
	var side := 1.0 if local.x >= 0 else -1.0
	var x := edge * side
	if local.z < -0.1:
		x = _camera.unproject_position(target).x / _camera.get_viewport().get_visible_rect().size.x * vp.x - vp.x * 0.5
	var p := Vector2(vp.x * 0.5 + clampf(x, -edge, edge), vp.y * 0.30)
	var text := "%d M" % ceili(_here.distance_to(_pin.pos))
	D.field(ci, Rect2(p - Vector2(40, 12), Vector2(80, 24)), Color(D.INK, 0.87), 4)
	MARK.pin(ci, p + Vector2(-25, 6))
	D.label(ci, p + Vector2(9, 0), text, 14, D.IVORY, D.SMALL)
	if absf(x) >= edge:
		MARK.chevron(ci, p, Vector2.RIGHT * side, 49, MARK.PIN)
	else:
		MARK.chevron(ci, p, Vector2.DOWN, 20, MARK.PIN)


func _course(ci: Control) -> void:
	var last := _project(RULES.flat(game.start))
	var active := _gate()
	for i in game.gates.size():
		var point := _project(RULES.flat(game.gates[i]))
		var tint := D.CYAN if i < active else (D.GOLD if i == active else D.STEEL)
		MARK.segment(ci, last, point, _at, _radius - 2, tint)
		if point.distance_to(_at) < _radius - 5:
			ci.draw_circle(point, 4.5, D.INK)
			ci.draw_circle(point, 3.2, tint)
		last = point


func _sport(ci: Control) -> void:
	for i in 2:
		var point := _project(RULES.flat(_pitch.goals[i].pos))
		var tint: Color = FurnaceBay.COLORS[i]
		var direction := Vector2.RIGHT.rotated(-_yaw) * 11
		if point.distance_to(_at) < _radius - 5:
			ci.draw_line(point - direction, point + direction, D.INK, 7)
			ci.draw_line(point - direction, point + direction, tint, 4)
		elif i != _car.get_meta("team"):
			MARK.chevron(ci, _at, point - _at, _radius - 2, tint)


func _supplies(ci: Control) -> Array:
	var boxes := []
	var radius := 9.5 if not _split else 7.5
	var wide: bool = expanded and storm and storm.frontier
	# In overview mode suppress overlapping signs. Pads are still selectable
	# under the reticle and full detail returns on the local view.
	var occupied := {}
	if wide:
		radius = 7
	for slot in _pads:
		if not slot.ready:
			continue
		var p := _project(RULES.flat(slot.position))
		if p.distance_to(_at) > _radius - 3:
			continue
		if wide:
			var cell := (p / 14).round()
			if cell in occupied:
				continue
			occupied[cell] = true
		SIGNS.draw(ci, slot.kind, p, radius)
		if expanded:
			boxes.append(Rect2(p - Vector2.ONE * radius, Vector2.ONE * 2 * radius))
	return boxes


func _contacts(ci: Control) -> void:
	if _mode == "rush" and _split:
		_contact(ci, game.cars[1 - _seat], false, false, false)
		return
	if _mode == "heatball":
		for rival in _pitch.cars:
			if rival != _car:
				_contact(ci, rival, rival.get_meta("team") == _car.get_meta("team"), false, false)
		return
	var marked = game.hud.get("_marked") if _mode == "bounty" else null
	for person in game.combatants:
		if _mode == "duos" and person.has_meta(&"duos_stranded") and Combatant.allied(person, _subject):
			var delta := _project(RULES.flat(person.car.global_position)) - _at
			var target := _at + delta.limit_length(_radius - 9)
			ci.draw_circle(target, 9, D.INK)
			ci.draw_arc(target, 9, 0, TAU, 20, D.GOLD, 2, true)
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				ci.draw_line(target - axis * 5, target + axis * 5, D.GOLD, 3)
		if person == _subject or not person.alive or not is_instance_valid(person.car):
			continue
		_contact(ci, person.car, Combatant.allied(person, _subject), person == _subject.target, person == marked)


func _contact(ci: Control, rival: Node3D, friendly: bool, locked: bool, crown: bool) -> void:
	var p := RULES.flat(rival.global_position)
	if not (_mode == "duos" and friendly) and not _within_radar(p):
		return
	var delta := _project(p) - _at
	var dir := delta.normalized()
	var color := D.CYAN if friendly else MARK.RIVAL
	if not expanded and delta.length() >= _radius - 7:
		MARK.chevron(ci, _at, dir, _radius - 5, D.GOLD if locked or crown else color)
		if not crown:
			return
	var point := _at + delta.limit_length(_radius - 9)
	if not expanded and point.distance_to(_at) < 17:
		# A contact overlapping the driver stays readable on the correct side.
		point = _at + dir * 17
		var angle := dir.angle()
		ci.draw_arc(_at, _radius + 3, angle - 0.14, angle + 0.14, 12, color, 4, true)
	var nose := RULES.flat(-rival.global_basis.z).rotated(-_yaw).normalized()
	MARK.contact(ci, point, nose, friendly, locked, crown, rival.global_position.y - _car.global_position.y)


func _has_trail() -> bool:
	return _goal.get("color") == MARK.PIN and _trail.size() >= 2 and _goal.pos == _trail_end


func _waypoint(ci: Control, driver: Vector2) -> void:
	if expanded and not _pin.is_empty():
		MARK.pin(ci, _project(_pin.pos))
	if not _pin.is_empty() and _mode == "heatball":
		var ball := _project(RULES.flat(_pitch.ball.global_position))
		MARK.ball(ci, _at + (ball - _at).limit_length(_radius - 8), _pitch.ball.global_position.y - _car.global_position.y)
	if _goal.is_empty():
		return
	var point := _project(_goal.pos)
	var tint: Color = _goal.color
	var direction := driver.direction_to(point)
	if not expanded and _at.distance_to(point) > _radius - 10:
		MARK.chevron(ci, _at, direction, _radius - 9, tint, 9)
		point = _at + direction * (_radius - 21)
	if tint in [MARK.PIN, MARK.SAFE] and not _has_trail():
		MARK.segment(ci, driver, point, _at, _radius - 3, tint)
	if _goal.name == "BALL":
		MARK.ball(ci, point, _pitch.ball.global_position.y - _car.global_position.y)
	elif tint == MARK.PIN:
		if not expanded:
			MARK.pin(ci, point)
	elif _goal.name != "BOUNTY":
		ci.draw_arc(point, 10.5, 0, TAU, 24, D.INK, 4.5, true)
		ci.draw_arc(point, 10.5, 0, TAU, 24, tint, 2.3, true)


func _legend(ci: Control, key: String) -> void:
	var selected := _selection()
	var input := "STICK" if _view and _view.prompt_device() >= 0 else "MOUSE"
	var metrics := {
		"mode": _mode, "arena": game.map.display_name.to_upper(), "place": _place,
		"key": key, "input": input, "clearing": _clearing(), "here": _here, "nearest": _nearest,
		"selected": selected, "routes": not _sheet.routes.is_empty(), "storm": storm, "split": _split,
		"span": _span, "wheel": _wheel(), "team": _mode == "heatball" or (_subject and _subject.team != 0)
	}
	if _roads:
		var p: Vector2 = selected.pos
		var y := preload("res://scripts/world/jal_land.gd").height(p.x, p.y) if game.map.id == "jal" else LAND.height(p.x, p.y)
		if selected.has("pad"):
			y = selected.pad.position.y
		metrics.elevation = roundi(y)
	if _mode == "rush":
		metrics.cleared = _gate()
		metrics.total = game.gates.size()
	MARK.legend(ci, _at + Vector2(_radius + (150 if _split else 169), 0), metrics)

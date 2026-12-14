extends RefCounted
class_name TargetReticle

## One viewer's targeting overlay: lock-on brackets that converge while the lock settles, a red
## LOCKED state when rockets will home at full rate, a lead pip, a target card with chip-damage
## health, hit kicks, damage numbers, kill confirms and an off-screen arrow for the lock.
## Pure presentation: reads Combatant state, never changes simulation. One instance per viewport
## (CombatHud: the player; ClashHud: one per seat).

const D := preload("res://scripts/ui/race_instruments.gd")
const ACQUIRE := Color("fff8e8")
const SETTLE := Color("ffd06b")
const LOCK := Color("ff3b30")

var viewer                       ## Combatant whose lock this draws
var font: Font
var _clock := 0.0
var _target_id := 0
var _acquired_at := -10.0
var _locked_at := -10.0
var _was_ready := false
var _kick_at := -10.0
var _shown_hp := {}              ## target id -> lagging health fraction (chip damage)
var _burns := {}                ## one running total per side, no entity references
var _numbers: Array = []         ## [{victim, wp, amount, t, big}]
var _kills: Array = []           ## [{wp, t, color}]


func _init(who = null) -> void:
	viewer = who
	font = HudIcons.display_font()


## Advance timers. Returns "acquire" when a new target is picked up, "locked" when the lock
## settles (rockets now home at full rate), else "".
func update(delta: float) -> String:
	_clock += delta
	var event := ""
	var t = _target()
	var id: int = t.get_instance_id() if t != null else 0
	if id != _target_id:
		_target_id = id
		_acquired_at = _clock
		_was_ready = false
		if id != 0:
			event = "acquire"
	var ready: bool = t != null and viewer.lock_ready()
	if ready and not _was_ready:
		_locked_at = _clock
		event = "locked"
	_was_ready = ready
	for k in _shown_hp.keys():
		var c = instance_from_id(k)
		if c == null or not is_instance_valid(c):
			_shown_hp.erase(k)
			continue
		var pct := clampf(c.health / c.max_health, 0, 1)
		var shown: float = _shown_hp[k]
		# Hold the chip briefly after a hit, then drain it.
		_shown_hp[k] = pct if pct >= shown else maxf(pct, shown - delta * (0.0 if _clock - _kick_at < 0.25 else 0.9))
	_numbers = _numbers.filter(func(n): return _clock - n.t < 0.9)
	_kills = _kills.filter(func(k): return _clock - k.t < 0.75)
	return event


## Both HUDs feed this the same confirmed event, after armour and shield.
## A ground hit is worth calling out even if the viewer has turned away.
func on_burn(info: Dictionary) -> void:
	if info.get("weapon") != "NAPALM" or info.get("amount", 0.0) <= 0.0 or not is_instance_valid(viewer):
		return
	var hurt: bool = info.get("victim") == viewer
	if not hurt and info.get("attacker") != viewer:
		return
	var amount := float(info.amount)
	AudioDirector.play_burn_tick(viewer.car, hurt, amount)
	if _burns.has(hurt) and _clock - _burns[hurt].at < 0.55:
		amount += _burns[hurt].amount
	_burns[hurt] = {"amount": amount, "at": _clock}


## One actionable warning in the same lane as the damage receipt. Predict
## along the car's velocity (including reverse), never the camera's aim.
func oil_warning() -> String:
	if not is_instance_valid(viewer) or not viewer.alive or viewer.ceasefire or viewer.car.airborne:
		return ""
	var tree: SceneTree = viewer.get_tree()
	if not tree.has_group("oil_pool"):
		return ""
	var velocity: Vector3 = viewer.car.linear_velocity
	var speed2 := velocity.length_squared()
	if speed2 < 36.0:
		return ""
	for pool: SpecialOrdnance in tree.get_nodes_in_group("oil_pool"):
		if pool.is_queued_for_deletion() or pool.shooter == viewer or Combatant.allied(viewer, pool.shooter):
			continue
		var ahead: Vector3 = pool.global_position - viewer.car.global_position
		var eta := ahead.dot(velocity) / speed2
		if eta < 0.17 or eta > (0.95 if speed2 >= 32.0 ** 2 else 1.12) or eta > pool.life or eta < viewer.shield:
			continue
		var miss := ahead - velocity * eta
		var height := miss.dot(pool.global_basis.y)
		if absf(height) < SpecialOrdnance.POOL_HEIGHT and miss.length_squared() - height * height < SpecialOrdnance.POOL_RADIUS ** 2:
			return "HOLD JUMP" if speed2 >= 32.0 ** 2 else "SWERVE"
	return ""


func _draw_burns(ci: CanvasItem, bounds: Rect2, scale: float) -> void:
	if not is_instance_valid(viewer) or not viewer.alive:
		return
	if not _burns.has(true) or _clock - _burns[true].at >= 0.94:
		var warning := oil_warning()
		if not warning.is_empty():
			var at := bounds.get_center() + Vector2(-222, 54) * scale
			var r := Rect2(at - Vector2(72, 16) * scale, Vector2(144, 32) * scale)
			D.plate(ci, r, D.PANEL, D.INK)
			HudIcons.draw(ci, "napalm", at - Vector2(53, 0) * scale, 10 * scale, D.HOT)
			D.label(ci, at + Vector2(11, 0) * scale, warning, int(16 * scale), D.GOLD, D.SMALL)
	for hurt in _burns:
		var report: Dictionary = _burns[hurt]
		var elapsed: float = _clock - report.at
		if elapsed >= 0.94:
			continue
		# Each side has its own fixed lane clear of the target and road.
		var at := bounds.get_center() + Vector2(-222 if hurt else 222, 54) * scale
		var a := clampf((0.94 - elapsed) / 0.32, 0.0, 1.0)
		var hot := D.ALERT if hurt else D.GOLD
		var r := Rect2(at - Vector2(72, 16) * scale, Vector2(144, 32) * scale)
		D.plate(ci, r, Color(D.PANEL, a), Color(D.INK, 0.84 * a))
		D.plate(ci, Rect2(r.position, Vector2(r.size.x, 2 * scale)), Color(hot, a), Color(hot, a), 1)
		HudIcons.draw(ci, "napalm", at - Vector2(53, 0) * scale, 10 * scale, Color(hot, a))
		D.label(ci, at - Vector2(9, 0) * scale, "ON FIRE" if hurt else "BURN", int(14 * scale), Color(D.IVORY, a), D.SMALL)
		var flash := clampf(1.0 - elapsed * 6.0, 0.0, 1.0)
		var value := maxi(1, roundi(report.amount))
		D.label(ci, at + Vector2(39, 0) * scale, ("-" if hurt else "") + str(value), int(21 * scale),
			Color(D.IVORY.lerp(hot, flash), a))


## The viewer dealt damage to a victim (any weapon). Kicks the brackets if it is the lock.
func on_hit_dealt(victim, amount: float, point: Vector3, weapon := "") -> void:
	if victim == null or not is_instance_valid(victim) or amount <= 0.0:
		return
	if victim == _target():
		_kick_at = _clock
	var id: int = victim.get_instance_id()
	if not _shown_hp.has(id):
		_shown_hp[id] = clampf((victim.health + amount) / victim.max_health, 0, 1)
	if weapon == "NAPALM":
		return  # The dedicated burn counter already reports this hit.
	# Merge MG ticks into one rising number per victim instead of a stream of small ones.
	for n in _numbers:
		if n.victim == victim and _clock - n.t < 0.35:
			n.amount += amount
			n.t = _clock
			n.big = n.amount >= 18.0
			return
	_numbers.append({"victim": victim, "wp": point, "amount": amount, "t": _clock, "big": amount >= 18.0})


## The viewer wrecked a victim: brackets burst and an X stamps where it died.
func on_kill(victim) -> void:
	if victim == null or not is_instance_valid(victim):
		return
	_kills.append({"wp": victim.car.global_position + Vector3.UP * 0.6, "t": _clock, "color": victim.color})


func _target():
	if viewer == null or not is_instance_valid(viewer) or not viewer.alive:
		return null
	var t = viewer.target
	return t if t != null and is_instance_valid(t) and t.alive else null


static func _ease(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0, 1), 3)


func lock_color() -> Color:
	var t = _target()
	if t == null:
		return ACQUIRE
	var s: float = viewer.lock_strength()
	if s >= 1.0:
		return LOCK.lerp(ACQUIRE, clampf(1.0 - (_clock - _locked_at) / 0.18, 0, 1) * 0.8)
	return ACQUIRE.lerp(SETTLE, s)


## Ring around the centre sight that fills while the lock settles; solid red once locked.
func draw_sight_meter(ci: CanvasItem, c: Vector2) -> void:
	var t = _target()
	if t == null:
		return
	var s: float = viewer.lock_strength()
	var col := lock_color()
	ci.draw_arc(c, 15, 0, TAU, 32, Color(D.INK, 0.45), 4, true)
	if s >= 1.0:
		ci.draw_arc(c, 15, 0, TAU, 32, col, 2.5, true)
		for i in 4:
			var dir := Vector2.from_angle(PI * 0.25 + i * PI * 0.5)
			ci.draw_line(c + dir * 18, c + dir * 24, Color(D.INK, 0.8), 4, true)
			ci.draw_line(c + dir * 18, c + dir * 24, col, 2, true)
	else:
		ci.draw_arc(c, 15, -PI * 0.5, -PI * 0.5 + TAU * s, 32, col, 2.5, true)


## Draw the lock, numbers and kill stamps. xf maps camera viewport pixels into the canvas's
## current draw units; bounds is the visible area in those units. marked is the Bounty mark
## (its card moves below the car to leave room for the 3D crown).
func draw(ci: CanvasItem, cam: Camera3D, xf: Transform2D, bounds: Rect2, marked = null, scale := 1.0) -> void:
	if cam == null:
		return
	_draw_burns(ci, bounds, scale)
	_draw_ice_warning(ci, cam, bounds, scale)
	_draw_numbers(ci, cam, xf, bounds, scale)
	_draw_kills(ci, cam, xf, bounds, scale)
	var t = _target()
	if t == null:
		return
	var wp: Vector3 = t.car.global_position + Vector3.UP * 0.6
	var distance := cam.global_position.distance_to(wp)
	var inner := bounds.grow(-6)
	var point := xf * cam.unproject_position(wp)
	if cam.is_position_behind(wp) or not inner.has_point(point):
		_draw_offscreen(ci, cam, bounds, wp, distance, scale)
		return
	var s: float = viewer.lock_strength()
	var ready := s >= 1.0
	var k := _ease(s)
	var col := lock_color()
	if t == marked:
		col = col.lerp(D.GOLD, 0.55)
	var base := clampf(1250.0 / maxf(distance, 1), 27.0, 98.0) * scale
	var kick := clampf(1.0 - (_clock - _kick_at) / 0.14, 0, 1)
	var settle := clampf(1.0 - (_clock - _locked_at) / 0.22, 0, 1)
	var spread := lerpf(1.9, 1.0, k) + 0.22 * kick + 0.25 * settle * settle
	var half := Vector2(base, base * 0.66) * spread
	var rot := lerpf(PI * 0.25, 0.0, k)
	_corners(ci, point, half, clampf(base * 0.34, 9, 18), rot, col, 2.6 if ready else 2.0)
	if not ready:
		# Settling sweep: an arc that closes as the lock firms up.
		var r := half.length() * 0.92
		var a0 := _clock * 5.0
		ci.draw_arc(point, r, a0, a0 + TAU * 0.18 * (1.0 - s) + 0.2, 14, Color(col, 0.55), 2, true)
	else:
		# Leave the lower part of the lock pulse open. A chase-camera
		# shot approaches from below and would cross the pulse twice.
		var d := 5.0 * scale
		var diamond := PackedVector2Array([point + Vector2(0, -d), point + Vector2(d, 0), point + Vector2(0, d),
			point + Vector2(-d, 0), point + Vector2(0, -d)])
		ci.draw_polyline(diamond, Color(D.INK, 0.8), 4, true)
		ci.draw_polyline(diamond, col, 2, true)
		var ping := clampf((_clock - _locked_at) / 0.35, 0, 1)
		if ping < 1.0:
			ci.draw_arc(point, half.x * (1.0 + ping * 0.9), PI * 0.86, TAU + PI * 0.14,
				32, Color(LOCK, 1.0 - ping), 3, true)
	if s > 0.45:
		_draw_lead(ci, cam, xf, bounds, t, point, col, s)
	_draw_card(ci, t, point, half, distance, col, ready, t == marked, scale, bounds)


func _corners(ci: CanvasItem, c: Vector2, half: Vector2, size: float, rot: float, col: Color, width: float) -> void:
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			var corner := Vector2(half.x * sx, half.y * sy)
			var path := PackedVector2Array([corner - Vector2(size * sx, 0), corner, corner - Vector2(0, size * sy)])
			for j in path.size():
				path[j] = c + path[j].rotated(rot)
			var opacity := 0.56 if sy > 0 else 1.0
			ci.draw_polyline(path, Color(D.INK, 0.78 * opacity), width + 2.5, true)
			ci.draw_polyline(path, Color(col, opacity), width, true)


## One cue per seat, even under a volley. Losing lock removes it immediately.
## Only flag a closing bolt that could actually stun this driver on arrival.
func incoming_ice() -> SpecialOrdnance:
	if not is_instance_valid(viewer) or not viewer.alive or viewer.ceasefire:
		return null
	var tree: SceneTree = viewer.get_tree()
	if not tree.has_group("freeze_flight"):
		return null
	var protection := maxf(viewer.shield, SpecialWeapons.guard_left(viewer))
	var soonest := 1.1
	var incoming: SpecialOrdnance
	for bolt: SpecialOrdnance in tree.get_nodes_in_group("freeze_flight"):
		if bolt.target != viewer or bolt.is_queued_for_deletion():
			continue
		var to_car: Vector3 = viewer.car.global_position - bolt.global_position
		var motion: Vector3 = bolt.velocity - viewer.car.linear_velocity
		var closing := motion.dot(to_car.normalized())
		if closing <= 0:
			continue
		var eta := maxf(0.0, to_car.length() - SpecialOrdnance.FREEZE_FUSE) / closing
		if eta < soonest and eta >= protection and eta <= bolt.life:
			incoming = bolt
			soonest = eta
	return incoming


func _draw_ice_warning(ci: CanvasItem, cam: Camera3D, bounds: Rect2, scale: float) -> void:
	var bolt := incoming_ice()
	if not bolt:
		return
	var offset: Vector3 = bolt.global_position - viewer.car.global_position
	var local: Vector3 = cam.global_basis.inverse() * offset
	var bearing := Vector2(local.x, local.z).normalized()
	if bearing == Vector2.ZERO:
		bearing = Vector2.UP
	var radius := 15.0 * scale
	var at := bounds.get_center() + bearing * 68 * scale
	var tip := at + bearing * (radius + 10 * scale)
	var side := bearing.orthogonal() * 9.0 * scale
	ci.draw_circle(at, radius + 2, D.INK)
	ci.draw_arc(at, radius, 0, TAU, 24, D.CYAN, 2.0, true)
	HudIcons.draw(ci, "freeze", at, radius * 0.64, D.IVORY)
	ci.draw_colored_polygon(PackedVector2Array([tip, at + bearing * radius + side,
		at + bearing * radius - side]), D.CYAN)


## Lead belongs to the selected missile, independent of simultaneous MG fire.
## Keep the ordinary aim mark for the MG even if a mine or pulse is selected.
func _draw_lead(ci: CanvasItem, cam: Camera3D, xf: Transform2D, bounds: Rect2, t, point: Vector2, col: Color,
		s: float) -> void:
	var speed: float = maxf(float(viewer.rocket_speed), 1.0)
	var controls := viewer.car.input_source as LocalCarInput
	if controls and controls.loadout.selected != "rocket":
		var weapon: Dictionary = SpecialWeapons.WEAPONS.get(controls.loadout.selected, {})
		if not weapon.has("speed"):
			return
		speed = weapon.speed
	var tp: Vector3 = t.car.global_position + Vector3.UP * 0.25
	var lead: Vector3 = tp + t.car.linear_velocity * (viewer.car.global_position.distance_to(tp) / speed)
	if cam.is_position_behind(lead):
		return
	var lp := xf * cam.unproject_position(lead + Vector3.UP * 0.35)
	if lp.distance_to(point) < 10.0 or not bounds.has_point(lp):
		return
	var a := clampf((s - 0.45) / 0.3, 0, 1)
	var dir := (lp - point).normalized()
	var length := point.distance_to(lp)
	var at := 6.0
	while at < length - 6.0:
		ci.draw_line(point + dir * at, point + dir * minf(at + 3.0, length - 6.0), Color(col, 0.6 * a), 2, true)
		at += 7.0
	ci.draw_arc(lp, 5, 0, TAU, 16, Color(D.INK, 0.8 * a), 4, true)
	ci.draw_arc(lp, 5, 0, TAU, 16, Color(col, a), 2, true)


func _draw_card(ci: CanvasItem, t, point: Vector2, half: Vector2, distance: float, col: Color, ready: bool,
		marked: bool, scale: float, bounds: Rect2) -> void:
	var pct := clampf(t.health / t.max_health, 0, 1)
	var id: int = t.get_instance_id()
	var shown: float = _shown_hp.get(id, pct)
	var driver: String = t.display_name.left(12)
	var fs := int(15 * scale)
	var width := maxf(104 * scale, font.get_string_size(driver, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 60 * scale)
	var above := point.y - half.y - 29 * scale
	var below := point.y + half.y + 25 * scale
	# A lob arcs straight through the usual nameplate. Lift it for our
	# own launch and a visible locked rival's incoming shot.
	for lob in ci.get_tree().get_nodes_in_group("napalm_flight"):
		if lob.shooter == viewer or (lob.shooter == t and viewer._sight_lost_t == 0.0):
			above = maxf(bounds.position.y + 22 * scale, above - 81 * scale)
			break
	var flip := (marked or above < bounds.position.y + 14 * scale) and below <= bounds.end.y - 20 * scale
	var at := Vector2(clampf(point.x, bounds.position.x + width * 0.5, bounds.end.x - width * 0.5),
		clampf(below if flip else above, bounds.position.y + 14 * scale, bounds.end.y - 20 * scale))
	var h := 34.0 * scale
	D.field(ci, Rect2(at - Vector2(width * 0.5, 14 * scale), Vector2(width, h)), Color(D.INK, 0.86))
	D.plate(ci, Rect2(at - Vector2(width * 0.5, 14 * scale), Vector2(5 * scale, h)), col, col, 0)
	D.label(ci, at - Vector2(16 * scale, 0), driver, fs, D.GOLD if marked else D.IVORY)
	D.label(ci, at + Vector2(width * 0.5 - 22 * scale, 0), "%d" % roundi(distance), int(13 * scale),
		Color(D.STEEL, 0.9), D.SMALL)
	var step := (width - 19 * scale) / 10
	var flash := clampf(1.0 - (_clock - _kick_at) / 0.12, 0, 1)
	for i in 10:
		var cell := Rect2(at + Vector2(-width / 2 + i * step + 9 * scale, 10 * scale), Vector2(step - 1.5, 5 * scale))
		var fill := clampf(pct * 10 - i, 0, 1)
		var chip := clampf(shown * 10 - i, 0, 1)
		var live := (D.ALERT if pct < 0.3 else D.HOT).lerp(D.IVORY, flash * 0.6)
		ci.draw_rect(cell, Color(D.STEEL, 0.25))
		if chip > fill:
			ci.draw_rect(Rect2(cell.position, Vector2(cell.size.x * chip, cell.size.y)), Color(D.IVORY, 0.85))
		if fill > 0:
			ci.draw_rect(Rect2(cell.position, Vector2(cell.size.x * fill, cell.size.y)), live)
	if t.shield > 0.0:
		ci.draw_rect(Rect2(at - Vector2(width * 0.5, 14 * scale), Vector2(width, h)), Color(D.CYAN, 0.8), false, 2)
	if ready:
		# The space between our roof and the locked car is where a shot
		# actually travels. Dock the label to the nameplate instead.
		var tw := 62.0 * scale
		var dx := (width + tw) * 0.5 + 5.0 * scale
		var side := -1.0 if at.x + dx + tw * 0.5 > bounds.end.x else 1.0
		var tag := at + Vector2(dx * side, 0)
		D.plate(ci, Rect2(tag - Vector2(tw * 0.5, 8 * scale), Vector2(tw, 16 * scale)), LOCK,
			LOCK.darkened(0.25), 4)
		D.label(ci, tag, "LOCKED", int(11 * scale), D.INK, D.SMALL)


func _draw_offscreen(ci: CanvasItem, cam: Camera3D, bounds: Rect2, wp: Vector3, distance: float,
		scale: float) -> void:
	var local := cam.global_transform.affine_inverse() * wp
	var dir := Vector2(local.x, -local.y)
	if dir.length() < 0.01:
		dir = Vector2.DOWN
	dir = dir.normalized()
	var centre := bounds.get_center()
	var inner := bounds.grow(-34 * scale)
	var tx := (inner.size.x * 0.5) / maxf(absf(dir.x), 0.001)
	var ty := (inner.size.y * 0.5) / maxf(absf(dir.y), 0.001)
	var tip := centre + dir * minf(tx, ty)
	var col := lock_color()
	var pulse := 0.75 + 0.25 * sin(_clock * 10.0)
	var side := dir.orthogonal() * 12 * scale
	var tri := PackedVector2Array([tip + dir * 14 * scale, tip + side, tip - side])
	var outline := PackedVector2Array([tip + dir * 18 * scale, tip + side * 1.3 - dir * 3, tip - side * 1.3 - dir * 3])
	ci.draw_colored_polygon(outline, Color(D.INK, 0.8))
	ci.draw_colored_polygon(tri, Color(col, pulse))
	D.label(ci, tip - dir * 22 * scale, "%d M" % roundi(distance), int(13 * scale), D.IVORY, D.SMALL, 3)


func _draw_numbers(ci: CanvasItem, cam: Camera3D, xf: Transform2D, bounds: Rect2, scale: float) -> void:
	for n in _numbers:
		var victim = n.victim
		var wp: Vector3 = victim.car.global_position if is_instance_valid(victim) else n.wp
		var age: float = _clock - n.t
		wp += Vector3.UP * (2.3 + age * 1.6)
		if cam.is_position_behind(wp):
			continue
		var p := xf * cam.unproject_position(wp)
		if not bounds.has_point(p):
			continue
		var pop := 1.0 + 0.5 * clampf(1.0 - age / 0.12, 0, 1)
		var a := clampf((0.9 - age) / 0.35, 0, 1)
		var col: Color = D.GOLD if n.big else D.IVORY
		# Beside the car, clear of the target card above it.
		D.label(ci, p + Vector2(46, 14) * scale, "%d" % roundi(n.amount), int((24 if n.big else 18) * pop * scale),
			Color(col, a), null, 3)


func _draw_kills(ci: CanvasItem, cam: Camera3D, xf: Transform2D, bounds: Rect2, scale: float) -> void:
	for k in _kills:
		if cam.is_position_behind(k.wp):
			continue
		var p := xf * cam.unproject_position(k.wp)
		if not bounds.has_point(p):
			continue
		var age: float = _clock - k.t
		var a := clampf((0.75 - age) / 0.3, 0, 1)
		var burst := 1.0 + _ease(age / 0.3) * 1.4
		_corners(ci, p, Vector2(30, 20) * scale * burst, 12 * scale, age * 2.0, Color(LOCK, a), 2.5)
		var x := 13.0 * scale * (1.0 + 0.3 * clampf(1.0 - age / 0.1, 0, 1))
		for d in [Vector2(1, 1), Vector2(1, -1)]:
			ci.draw_line(p - d * x, p + d * x, Color(D.INK, a * 0.85), 7, true)
			ci.draw_line(p - d * x, p + d * x, Color(D.IVORY, a), 3.5, true)

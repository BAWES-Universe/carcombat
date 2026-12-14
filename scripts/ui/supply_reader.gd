extends RefCounted

## One camera, one approach tag. Prioritize the driver's line through the
## world, not necessarily the closest pad (which could be behind the camera).
## Only do a single LOS check per scan. Never advertise loot through a roof.
const D := preload("res://scripts/ui/race_instruments.gd")
const LABELS := preload("res://scripts/ui/supply_labels.gd")
const PERIOD := 0.10
var kind := ""
var _anchor: Node3D
var _scan := 0.0
var _side := 1.0
var _score := INF
var _candidate: Node3D
var _candidate_kind := ""
var _full := ""


func update(camera: Camera3D, driver: Combatant, field, delta: float, seat := -1) -> void:
	_full = ""
	if camera and field is PickupField:
		field.set_sight(maxi(seat, 0), camera, driver)
		if driver.alive and not driver.ceasefire:
			_full = field.full_kind(driver.car)
	if not camera or not driver.alive or not field:
		_anchor = null
		kind = ""
		return
	_scan -= delta
	if _scan > 0:
		return
	_scan = PERIOD
	_candidate = null
	_score = INF
	var pos := driver.car.global_position
	var range_m := 39.0 if seat >= 0 else 54.0
	for slot in field.slots:
		if slot.ready and pos.distance_squared_to(slot.position) < range_m * range_m:
			_consider(camera, slot.icon, slot.kind)
	for drop in camera.get_tree().get_nodes_in_group("salvage_pickup"):
		if pos.distance_squared_to(drop.global_position) < range_m * range_m:
			_consider(camera, drop, "salvage")
	if _candidate:
		var ray := PhysicsRayQueryParameters3D.create(camera.global_position, _candidate.global_position,
			1, [driver.car.get_rid()])
		if camera.get_world_3d().direct_space_state.intersect_ray(ray):
			_candidate = null
	if _candidate and _candidate != _anchor:
		_side = -1.0 if camera.to_local(_candidate.global_position).x < 0.0 else 1.0
	_anchor = _candidate
	kind = _candidate_kind if _anchor else ""


func _consider(camera: Camera3D, node: Node3D, id: String) -> void:
	var at := node.global_position
	if not node.is_visible_in_tree() or not camera.is_position_in_frustum(at):
		return
	var offset := camera.to_local(at)
	var cost := offset.length() + absf(offset.x) * 1.7
	if node == _anchor:
		cost *= 0.80  # Keep the same label as two pads cross in a drift.
	if cost < _score:
		_score = cost
		_candidate = node
		_candidate_kind = id


func benefit(driver: Combatant) -> String:
	if driver.ceasefire:
		return "LOCKED"
	if kind == "repair" and driver.health >= driver.max_health:
		return "ARMOR FULL"
	if kind == "heat" and driver.car.heat >= driver.car.heat_max:
		return "HEAT FULL"
	if SpecialWeapons.is_weapon(kind):
		var sp: SpecialWeapons = driver.car.get_node_or_null("Specials")
		var cap := SpecialWeapons.ammo_cap(kind)
		if sp and sp.count(kind) >= cap:
			return "AMMO FULL"
		if kind == "power" and sp and sp.signature and not sp.count("special"):
			return "+25 CHARGE"
	return LABELS.TIPS.get(kind, "")


func draw(ci: CanvasItem, camera: Camera3D, size: Vector2, driver: Combatant, split := false) -> void:
	if _full != "":
		var at := Vector2(size.x * 0.5, size.y - (52 if split else 62))
		var text := "ARMOR FULL"
		if SpecialWeapons.is_weapon(_full):
			var cap := SpecialWeapons.ammo_cap(_full)
			text = "%s   FULL %d/%d" % [SpecialWeapons.WEAPONS[_full].name, cap, cap]
		D.field(ci, Rect2(at - Vector2(115, 20), Vector2(230, 40)), Color(D.INK, 0.91))
		LABELS.draw(ci, _full, at - Vector2(88, 0), 16)
		D.label(ci, at + Vector2(17, 0), text, 17, D.IVORY)
	if not is_instance_valid(_anchor) or not _anchor.is_visible_in_tree() or not camera:
		return
	var point := _anchor.global_position
	if not camera.is_position_in_frustum(point):
		return
	var p := camera.unproject_position(point) * size / camera.get_viewport().get_visible_rect().size
	var near := camera.global_position.distance_to(point)
	if p.y < (100 if split else 196) or p.y > size.y - 52 or near < 5.0:
		return
	# Float to the side of the driver's sight, tracking the badge every frame.
	var width := 166 if split else 188
	var target = driver.target
	var side := _side
	var avoid_target := false
	if is_instance_valid(target) and target.alive and not camera.is_position_behind(target.car.global_position):
		var aim := camera.unproject_position(target.car.global_position) * size / camera.get_viewport().get_visible_rect().size
		if absf(p.x - aim.x) < 370 and absf(p.y - aim.y) < 156:
			# Yield to the reticle inside the lock and put nearby tags
			# on the opposite side of their pad.
			if absf(p.x - aim.x) < 110:
				return
			avoid_target = true
			side = signf(p.x - aim.x)
	if p.x + side * (width + 55) < 10 or p.x + side * (width + 55) > size.x - 10:
		if avoid_target:
			return
		side *= -1
	var h := 42 if split else 48
	var c := p + Vector2(side * (width * 0.5 + 43), -43 if split else -68)
	# Preserve both the trigger and the acquisition plate. These take up a
	# large fraction of a split view, so displace the tag and stretch the lead.
	if c.x + width * 0.5 > size.x - 440:
		c.y = minf(c.y, size.y - (192 if split else 231))
	if c.x - width * 0.5 < 360:
		c.y = minf(c.y, size.y - (144 if split else 278))
	if not split:
		var radar := c.x + width * 0.5 > size.x - 218
		c.y = maxf(229.0 if radar else 158.0, c.y)
	var supply := _anchor.has_meta(&"supply_run")
	var tint := D.GOLD if supply or kind == "salvage" else HudIcons.color_for(kind)
	var tip := "HEAT  +2 SALVAGE" if supply and not driver.ceasefire else benefit(driver)
	var value := int(_anchor.get_meta("amount", 0))
	var elbow := c + Vector2(-side * (width * 0.5 - 11), h * 0.5 - 2)
	var tail := p.move_toward(elbow, minf(42, size.y / near))
	ci.draw_line(tail, elbow, Color(D.INK, 0.78), 4, true)
	ci.draw_line(tail, elbow, tint, 1.5, true)
	ci.draw_circle(tail, 3, tint)
	var rect := Rect2(c - Vector2(width, h) * 0.5, Vector2(width, h))
	D.field(ci, rect, Color(D.INK, 0.92))
	D.plate(ci, Rect2(rect.position, Vector2(11, h)), tint, tint.darkened(0.3))
	LABELS.draw(ci, "special" if supply else kind, rect.position + Vector2(30, h * 0.5), 18 if split else 21)
	D.label(ci, c + Vector2(21, -8), "FULL CHARGE" if supply else LABELS.title(kind, value), 16 if split else 18, D.IVORY)
	D.label(ci, c + Vector2(21, 10), tip, 14 if split else 16, D.GOLD if driver.ceasefire else tint.lightened(0.25))

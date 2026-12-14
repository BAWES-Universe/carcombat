extends Node3D
class_name PickupField

## Weapon/repair pickups around the arena (#9). Small, readable, drive-over: no menu, no button.
## Heat is the ammo (#8), so the "ammo" pickup gives Heat rather than a magazine count — that keeps
## one currency and makes looting a reason to cross the map instead of camping an angle.
##
## Kinds: heat (+45 Heat), repair (+35 armour), shield (3 s spawn shield).
## Each slot re-arms after RESPAWN_S. Bots see the field through the "pickup_field" group.

signal picked(kind: String, by, position: Vector3)

## Arena v2 (#23): pads sit at fixed contested spots (MapDef.pads of the loaded map, #33), best weapon on the
## most exposed one (top of the Crown). Weapon kinds hand out SpecialWeapons ammo; the original
## three (#9) are the power-ups. Badges face each camera independently, even in Couch Clash.
const BADGES := preload("res://scripts/ui/supply_labels.gd")
const KINDS := {
	"heat": {"color": Color(1.0, 0.55, 0.12), "heat": 45.0, "health": 0.0, "shield": 0.0, "label": "HEAT", "respawn": 10.0},
	"repair": {"color": Color(0.35, 0.95, 0.45), "heat": 0.0, "health": 35.0, "shield": 0.0, "label": "REPAIR", "respawn": 18.0},
	"shield": {"color": Color(0.30, 0.85, 1.0), "heat": 0.0, "health": 0.0, "shield": 3.0, "label": "SHIELD", "respawn": 20.0},
	"homing": {"color": Color(0.35, 0.65, 1.0), "label": "HOMING", "respawn": 14.0},
	"napalm": {"color": Color(1.0, 0.38, 0.08), "label": "NAPALM", "respawn": 16.0},
	"power": {"color": Color(1.0, 0.86, 0.15), "label": "POWER MISSILE", "respawn": 30.0},
	"mines": {"color": Color(0.95, 0.22, 0.28), "label": "MINES", "respawn": 15.0},
	"freeze": {"color": Color(0.55, 0.95, 1.0), "label": "FREEZE", "respawn": 18.0},
}
const SLOTS := 8               ## legacy (#9) minimum; arena v2 places Junkyard.PICKUP_SPOTS.size()
const RESPAWN_S := 12.0        ## default re-arm when a kind has no "respawn"
# The badge floats above the floor. Its highest edge is at 2.80 m (3.78 m
# on the larger Power badge), plus about a metre from wheels to car centre.
# Match server/carcombat/src/rules.rs. The locator beam isn't a pickup.
const RADIUS := 3.4
const BELOW := -1.0
const HEIGHT := 3.8
const POWER_HEIGHT := 4.75
const MAX_STEP := 2.0  # 120 m/s at 60 Hz. Never sweep a respawn or correction.

var slots: Array = []        ## [{kind, position, node, ready_at, ready}]
const CELL_SIZE := 24.0
const CULL_DISTANCE := 180.0
var _clock := 0.0
var _run_pad := ""
var _run_end := 0.0
var _salvage
var _cells := {}
var _previous := {}
var _full := {}
var _by_id := {}
var _visible_slots: Array = []
var _next_cull := 0.0
var _rearming: Array = []
var _badges := ShaderMaterial.new()
var _views: Array[Camera3D] = [null, null]


func _ready() -> void:
	name = "Pickups"
	add_to_group("pickup_field")
	_badges.shader = preload("res://scripts/shaders/pickup_badge.gdshader")
	_badges.set_shader_parameter("sheet", BADGES.SHEET)
	_build_slots()


## Don't hide a car behind a pad marker. Update one shared material per
## viewer, not every pad. The two couch cameras share the same World3D.
func set_sight(seat: int, camera: Camera3D, viewer: Combatant) -> void:
	_views[seat] = camera
	var focus := Vector4.ZERO
	if viewer.alive and is_instance_valid(viewer.target) and viewer.target.alive:
		var point: Vector3 = viewer.target.car.global_position + Vector3.UP * 0.6
		focus = Vector4(point.x, point.y, point.z, 1.0)
	var eye := camera.global_position
	if seat == 0:
		_badges.set_shader_parameter("eye_a", eye)
		_badges.set_shader_parameter("focus_a", focus)
	else:
		_badges.set_shader_parameter("eye_b", Vector4(eye.x, eye.y, eye.z, 1.0))
		_badges.set_shader_parameter("focus_b", focus)


func _build_slots() -> void:
	# Pads come from the loaded map (#33), each with a stable id (a server can own pad state).
	for p in MapRegistry.active().pads:
		_add_slot(p.kind, p.pos, p.id)


func _add_slot(kind: String, pos: Vector3, pad_id: String = "") -> void:
	if pad_id.is_empty():
		pad_id = "extra_%d" % slots.size()
	var node := _make_pad(kind)
	node.position = pos
	node.set_meta("pad_id", pad_id)
	add_child(node)
	var slot := {"id": pad_id, "kind": kind, "position": pos, "node": node,
		"icon": node.get_node("Icon"), "timer": node.get_node("Timer"),
		"ready_at": 0.0, "ready": true, "armed_at": _clock}
	slots.append(slot)
	_by_id[pad_id] = slot
	_visible_slots.append(slot)
	# Include pads touched along the way, even on a diagonal across a cell
	# corner. One cell lookup per car, no search of the whole royale field.
	var lo := _cell(pos - Vector3.ONE * (RADIUS + MAX_STEP))
	var hi := _cell(pos + Vector3.ONE * (RADIUS + MAX_STEP))
	for x in range(lo.x, hi.x + 1):
		for z in range(lo.y, hi.y + 1):
			_cells.get_or_add(Vector2i(x, z), []).append(slot)


static func _cell(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / CELL_SIZE), floori(pos.z / CELL_SIZE))


## Slot by stable pad id, or {}. Network hook: a server-owned pad state can be applied with
## set_pad_ready(id, ready, seconds_left).
func slot_by_id(pad_id: String) -> Dictionary:
	return _by_id.get(pad_id, {})


func set_pad_ready(pad_id: String, is_ready: bool, seconds_left: float = 0.0) -> bool:
	var s := slot_by_id(pad_id)
	if s.is_empty():
		return false
	s.ready_at = 0.0 if is_ready else _clock + seconds_left
	_set_armed(s, is_ready)
	return true


## A rotating supply run reuses the existing Heat collider, badge atlas
## and claim. No synthetic pad, extra draw call or client-awarded prize.
func _supply_badge(slot: Dictionary, live: bool) -> void:
	var tone: Color = SpecialWeapons.WEAPONS.special.color if live else KINDS[slot.kind].color
	slot.icon.frame = BADGES.KINDS.find("special" if live else slot.kind)
	slot.icon.scale = Vector3.ONE * (1.65 if live else 1.0)
	slot.node.get_node("Rim").material_override.set_shader_parameter("tint", tone)
	slot.node.get_node("Beam").material_override.set_shader_parameter("signal_color", tone)
	if live:
		slot.icon.set_meta(&"supply_run", true)
	else:
		slot.icon.remove_meta(&"supply_run")


func supply_run(id: String, seconds: float, bank) -> void:
	if _run_pad in _by_id:
		_supply_badge(_by_id[_run_pad], false)
	_run_pad = id
	_run_end = _clock + seconds
	_salvage = bank
	if id in _by_id:
		_supply_badge(_by_id[id], true)


func _make_pad(kind: String) -> Node3D:
	var def: Dictionary = KINDS[kind]
	var col: Color = def.color
	var big := kind == "power"
	var pad := Node3D.new()
	pad.name = "Pickup_" + kind

	# Base: dark steel disc with a glowing rim, stays put while the pad re-arms.
	var base := MeshInstance3D.new()
	base.name = "Base"
	var bm := CylinderMesh.new()
	bm.top_radius = 2.0 if not big else 2.6
	bm.bottom_radius = bm.top_radius + 0.15
	bm.height = 0.12
	bm.radial_segments = 24
	base.mesh = bm
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.13, 0.12, 0.12)
	steel.metallic = 0.8
	steel.roughness = 0.35
	base.material_override = steel
	base.position.y = 0.06
	pad.add_child(base)
	var rim := MeshInstance3D.new()
	rim.name = "Rim"
	var disc := PlaneMesh.new()
	disc.size = Vector2.ONE * bm.top_radius * 2.15
	rim.mesh = disc
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var weave := ShaderMaterial.new()
	weave.shader = preload("res://scripts/shaders/pickup_ring.gdshader")
	weave.set_shader_parameter("tint", col)
	rim.material_override = weave
	rim.position.y = 0.13
	pad.add_child(rim)

	var icon := Sprite3D.new()
	icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	icon.material_override = _badges
	icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	icon.texture = BADGES.SHEET
	icon.hframes = 4
	icon.vframes = 3
	icon.frame = BADGES.KINDS.find(kind)
	icon.pixel_size = 0.009
	icon.name = "Icon"
	icon.position.y = 1.5 if not big else 1.9
	if big:
		icon.scale = Vector3.ONE * 1.5
	pad.add_child(icon)

	# Light column: readable across the arena through dust.
	var beam := MeshInstance3D.new()
	beam.name = "Beam"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.10
	cm.bottom_radius = 0.45 if not big else 0.8
	cm.height = 10.0 if not big else 22.0
	cm.radial_segments = 10
	beam.mesh = cm
	var bmat := ShaderMaterial.new()
	bmat.shader = preload("res://scripts/shaders/beacon.gdshader")
	bmat.set_shader_parameter("signal_color", col)
	bmat.set_shader_parameter("badge_height", icon.position.y)
	bmat.set_shader_parameter("height", cm.height)
	beam.material_override = bmat
	beam.position = Vector3(0.0, cm.height * 0.5, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.add_child(beam)

	var timer := Label3D.new()
	timer.name = "Timer"
	timer.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	timer.font_size = 96
	timer.pixel_size = 0.012
	timer.outline_size = 18
	timer.modulate = col.lightened(0.2)
	timer.outline_modulate = Color(0.05, 0.04, 0.03)
	timer.position.y = 1.6
	timer.visible = false
	timer.font = HudIcons.display_font()
	pad.add_child(timer)
	for part in pad.get_children():
		part.visibility_range_end = CULL_DISTANCE
	return pad


## Stop the marker at the underside of the next road. The pad itself is
## authoritative. This is a one-time visual query once physics has synced.
func _clip_beams() -> void:
	var exclude: Array[RID] = []
	for c in get_tree().get_nodes_in_group("car"):
		if c is CollisionObject3D:
			exclude.append(c.get_rid())
	var space := get_world_3d().direct_space_state
	for slot in slots:
		var beam: MeshInstance3D = slot.node.get_node_or_null("Beam")
		if beam == null:
			continue
		var base: Vector3 = slot.node.global_position
		# Seat the disc on sloped wings and hills. Keep the floating badge
		# upright and the authoritative map coordinates exactly as authored.
		var floor_ray := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 0.5,
			base - Vector3.UP * 0.5, 1, exclude)
		var floor_hit := space.intersect_ray(floor_ray)
		if floor_hit and floor_hit.normal.y > 0.72:
			for part in ["Base", "Rim"]:
				var disc: Node3D = slot.node.get_node(part)
				disc.quaternion = Quaternion(Vector3.UP, floor_hit.normal)
				disc.position = floor_hit.position - base + floor_hit.normal * (0.06 if part == "Base" else 0.13)
		var top := base + Vector3.UP * float(beam.mesh.height)
		var ray := PhysicsRayQueryParameters3D.create(base + Vector3.UP * 0.4, top, 1, exclude)
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			var height := maxf(0.2, hit.position.y - base.y - 0.1)
			beam.mesh.height = height
			beam.position.y = height * 0.5
			beam.material_override.set_shader_parameter("height", height)


# The renderer culls by camera (including both split views). On big worlds
# also skip hidden nodes' script updates. Server timers and claims never pause.
func _update_visible() -> void:
	_visible_slots.clear()
	var views: Array[Vector3] = []
	var camera := get_viewport().get_camera_3d()
	if camera:
		views.append(camera.global_position)
	# In split-screen the main viewport may retain its menu camera. Cull
	# against the union of active seat views, including a spectator seat.
	for seat in _views:
		if is_instance_valid(seat) and seat != camera and seat.is_inside_tree():
			views.append(seat.global_position)
	for slot in slots:
		var near := views.is_empty()
		for eye in views:
			if eye.distance_squared_to(slot.position) < 196.0 * 196.0:
				near = true
				break
		slot.node.visible = near
		if near:
			_visible_slots.append(slot)


func _physics_process(delta: float) -> void:
	if _clock == 0.0:
		_clip_beams()
	_clock += delta
	if slots.size() > 48 and _clock >= _next_cull:
		_next_cull = _clock + 0.2
		_update_visible()
	for s in _visible_slots:
		if s.ready:
			s.icon.position.y = (1.9 if s.kind == "power" else 1.5) + sin(_clock * 2.2 + s.position.x) * 0.15
	for i in range(_rearming.size() - 1, -1, -1):
		var s: Dictionary = _rearming[i]
		if _clock >= s.ready_at:
			_set_armed(s, true)
		elif s.node.visible:
			s.timer.text = str(ceili(s.ready_at - _clock))
	for car in get_tree().get_nodes_in_group("car"):
		var pos: Vector3 = car.global_position
		var id := car.get_instance_id()
		var start: Vector3 = _previous.get(id, pos)
		_previous[id] = pos
		var key := _cell(pos)
		if not _cells.has(key):
			continue
		var c := car.get_node_or_null("Combat") as Combatant
		if not _active(car, c):
			_previous.erase(id)
			_full.erase(id)
			continue
		if pos.distance_squared_to(start) > MAX_STEP * MAX_STEP:
			start = pos
		for s in _cells[key]:
			if not s.ready:
				continue
			var at := contact(pos if s.armed_at >= _clock else start, pos, s.position, s.kind)
			if not at.is_finite():
				continue
			if _can_collect(s, car):
				if _reachable(at, s, car):
					_full.erase(id)
					_collect(s, car)
			elif c and c.is_player and s.kind != "heat" and full_kind(car).is_empty() and _reachable(at, s, car):
				_full[id] = {"kind": s.kind, "until": _clock + 1.1}


## The approach tag is behind the car within a few frames at boost speed.
## Explain a refused pickup to the seat that crossed it, never the other car.
func full_kind(car: Node3D) -> String:
	var receipt = _full.get(car.get_instance_id())
	return receipt.kind if receipt and receipt.until > _clock else ""


## Clip the segment to the badge's vertical band, then find its nearest
## horizontal point. Testing the endpoint or distance to the floor misses
## jump arcs, particularly on the outer wing at Safat.
static func contact(start: Vector3, end: Vector3, pad: Vector3, kind: String) -> Vector3:
	if absf(end.x - pad.x) > RADIUS + MAX_STEP or absf(end.z - pad.z) > RADIUS + MAX_STEP:
		return Vector3.INF
	var top := POWER_HEIGHT if kind == "power" else HEIGHT
	var local := start - pad
	var dy := end.y - pad.y
	if minf(local.y, dy) > top or maxf(local.y, dy) < BELOW:
		return Vector3.INF
	var travel := end - start
	var lo := 0.0
	var hi := 1.0
	if not is_zero_approx(travel.y):
		var a := (BELOW - local.y) / travel.y
		var b := (top - local.y) / travel.y
		lo = maxf(lo, minf(a, b))
		hi = minf(hi, maxf(a, b))
	var step := Vector2(travel.x, travel.z)
	var offset := Vector2(local.x, local.z)
	var d2 := step.length_squared()
	var t := clampf(-offset.dot(step) / d2, lo, hi) if d2 > 0.0 else hi
	return start + travel * t if (offset + step * t).length_squared() <= RADIUS * RADIUS else Vector3.INF


## Reject short grabs through the side of a ramp, deck or wall. Only query
## physics for a live, eligible contact. A rival isn't a wall.
func _reachable(at: Vector3, slot: Dictionary, car: RigidBody3D) -> bool:
	var badge: Vector3 = slot.position + Vector3.UP * 1.5
	var ray := PhysicsRayQueryParameters3D.create(at, badge, 1, [car.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or hit.collider.is_in_group("car")


## A parked full car must neither monopolize a pad nor spam claims online.
## The outer cell loop already visits overlapping cars in collection order.
func _active(_car: RigidBody3D, combat: Combatant) -> bool:
	return combat != null and combat.alive and not combat.ceasefire


func _can_collect(slot: Dictionary, car: RigidBody3D) -> bool:
	if slot.kind == "repair":
		var combat := car.get_node("Combat") as Combatant
		return combat.health < combat.max_health
	if SpecialWeapons.is_weapon(slot.kind):
		var sp := car.get_node_or_null("Specials") as SpecialWeapons
		return not sp or sp.count(slot.kind) < SpecialWeapons.ammo_cap(slot.kind)
	return true


## A car is on an armed pad: the match authority decides who gets it (local: this car, now).
func _collect(s: Dictionary, car: RigidBody3D) -> void:
	MatchAuthority.current().submit_pickup(self, s, car)


## Give pad `s`'s contents to `car` and start the pad's cooldown. Called by the authority.
func apply_pickup(s: Dictionary, car: RigidBody3D) -> void:
	var def: Dictionary = KINDS[s.kind]
	var combat = car.get_node_or_null("Combat")
	if not s.get("ready", true) or combat == null or combat.get("ceasefire"):
		return
	var applied := false
	if SpecialWeapons.is_weapon(s.kind):
		var sp = SpecialWeapons.of(combat)
		applied = sp != null and sp.give(s.kind) > 0
	elif float(def.heat) > 0.0 and car.has_method("add_heat"):
		car.add_heat(def.heat)
		applied = true
	if float(def.get("health", 0.0)) > 0.0 and combat.has_method("heal"):
		applied = combat.heal(def.health) > 0.0 or applied
	if float(def.get("shield", 0.0)) > 0.0:
		combat.shield = maxf(combat.shield, def.shield)
		applied = true
	if not applied:
		return
	s.ready_at = _clock + float(def.get("respawn", RESPAWN_S))
	# Only a completed claim can add charge. Failed drive-throughs at
	# full ammo and scripted round gifts never pay for a signature.
	var supply: bool = s.id == _run_pad and _clock < _run_end
	if s.kind == "power" or supply:
		var rack := car.get_node_or_null("Specials") as SpecialWeapons
		if rack:
			rack.collected_charge(supply)
	if _salvage and supply:
		_salvage.set_balance(combat, combat.salvage + 2)
		s.ready_at = maxf(s.ready_at, _run_end + 0.1)
	_set_armed(s, false)
	celebrate(s.kind, s.position, car, 2.0 if combat.is_player else -3.0)
	picked.emit(s.kind, combat, s.position)


## Called only for a successful claim. A snapshot of a spent pad is silent.
func celebrate(kind: String, pos: Vector3, car: Node3D, volume: float) -> void:
	var sound: String = {"heat": "heat_pickup", "power": "pickup_power"}.get(kind, "pickup")
	AudioDirector.play_sfx(sound, pos, volume)
	if DisplayServer.get_name() == "headless" or not KINDS.has(kind):
		return
	var surge := preload("res://scripts/fx/pickup_surge.gd").new()
	add_child(surge)
	surge.start(car, pos, KINDS[kind].color)


## Armed: icon and beam visible. Re-arming: just the dimmed base and a countdown.
func _set_armed(s: Dictionary, on: bool) -> void:
	if on != s.ready:
		if on:
			_rearming.erase(s)
			s.armed_at = _clock
		else:
			_rearming.append(s)
	s.ready = on
	var node: Node3D = s.node
	s.icon.visible = on
	node.get_node("Beam").visible = on
	s.timer.visible = not on
	var rim = node.get_node_or_null("Rim")
	if rim and rim.material_override:
		rim.material_override.set_shader_parameter("ready", on)


## Re-arm every pad (new round, or a tool setting up a deterministic test).
func reset() -> void:
	_previous.clear()
	_full.clear()
	supply_run("", 0.0, null)
	for s in slots:
		s.ready_at = 0.0
		_set_armed(s, true)
	# New round: nobody keeps last round's specials.
	get_tree().call_group("specials", "clear")


## Test/tool hook: put a known pickup on the ground right now.
func spawn_at(kind: String, pos: Vector3) -> Node3D:
	_add_slot(kind, Vector3(pos.x, maxf(pos.y, 0.0), pos.z))
	return slots[slots.size() - 1].node


## Bots (#23): the armed pad most worth a detour for this combatant right now, or {}.
## Need-weighted: hurt -> repair (and shield), out of Heat -> turbo, unarmed -> weapons (the power
## missile most of all). Never leaves a close fight for anything but what is right there.
func best_for(c, dist_to_target: float, max_dist: float = 90.0) -> Dictionary:
	var car: RigidBody3D = c.car
	var hurt: bool = c.health < 55.0
	var critical: bool = c.health < 35.0
	var poor: bool = car.heat < c.rocket_heat_cost + 5.0
	var sp = car.get_node_or_null("Specials")
	var armed: bool = sp != null and sp.has_any()
	var best := {}
	var best_score := 0.0
	for s in slots:
		if not s.ready:
			continue
		var d: float = car.global_position.distance_to(s.position)
		if d > max_dist:
			continue
		var w := 0.0
		match s.kind:
			"repair":
				w = (3.0 if critical else 1.6) if hurt else 0.0
			"shield":
				w = 1.0 if hurt else 0.0
			"heat":
				w = 1.0 if poor else 0.0
			_:
				if not armed:
					w = 1.8 if s.kind == "power" else 1.0
					# A weapon is worth it on the way, not as a trip across the map mid-hunt.
					if d > maxf(dist_to_target * 0.8, 25.0):
						w = 0.0
		if w <= 0.0:
			continue
		if dist_to_target < 22.0 and d > 12.0:
			continue
		var score := w / (d + 15.0)
		if score > best_score:
			best_score = score
			best = s
	return best


## Nearest armed pad to `from`, or {} when none. Bots use this; the game mode uses reset().
func nearest_ready(from: Vector3, max_dist: float) -> Dictionary:
	var best := {}
	var best_d := max_dist
	for s in slots:
		if not s.ready:
			continue
		var d: float = from.distance_to(s.position)
		if d < best_d:
			best_d = d
			best = s
	return best


func ready_count() -> int:
	var n := 0
	for s in slots:
		if s.ready:
			n += 1
	return n

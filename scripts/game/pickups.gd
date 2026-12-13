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
const RADIUS := 3.4          ## drive-over radius, metres
const MIN_Y := 3.0           ## must be roughly on this side of the sand

var slots: Array = []        ## [{kind, position, node, ready_at, ready}]
const CELL_SIZE := 24.0
const CULL_DISTANCE := 180.0
var _clock := 0.0
var _run_pad := ""
var _run_end := 0.0
var _salvage
var _cells := {}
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
		"ready_at": 0.0, "ready": true}
	slots.append(slot)
	_by_id[pad_id] = slot
	_visible_slots.append(slot)
	# Every cell touched by the drive-over sphere. Cars check one cell, including
	# on boundaries. Keep the same slot and claimant priority as the small arenas.
	var lo := _cell(pos - Vector3.ONE * RADIUS)
	var hi := _cell(pos + Vector3.ONE * RADIUS)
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


## Tag an existing Heat pad. Only local authority calls apply_pickup. The
## replicated pad timer and salvage rows are authoritative for online play.
func supply_run(id: String, seconds: float, bank) -> void:
	if _run_pad in _by_id:
		var old: Dictionary = _by_id[_run_pad]
		old.icon.scale = Vector3.ONE
		old.icon.remove_meta(&"supply_run")
	_run_pad = id
	_run_end = _clock + seconds
	_salvage = bank
	if id in _by_id:
		var slot: Dictionary = _by_id[id]
		slot.icon.scale = Vector3.ONE * 1.65
		slot.icon.set_meta(&"supply_run", true)


func _make_pad(kind: String) -> Node3D:
	var def: Dictionary = KINDS[kind]
	var col: Color = def.color
	var big := kind == "power"
	var pad := Node3D.new()
	pad.name = "Pickup_" + kind

	# Base: dark steel disc with a glowing rim, stays put while the pad re-arms.
	var base := MeshInstance3D.new()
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
	var cars := get_tree().get_nodes_in_group("car")
	for car in cars:
		var pos: Vector3 = car.global_position
		var key := _cell(pos)
		if not _cells.has(key):
			continue
		for s in _cells[key]:
			if s.ready and pos.distance_squared_to(s.position) < RADIUS * RADIUS:
				if _can_collect(s, car):
					_collect(s, car)


## A parked full car must neither monopolize a pad nor spam claims online.
## The outer cell loop already visits overlapping cars in collection order.
func _can_collect(slot: Dictionary, car: RigidBody3D) -> bool:
	var height: float = car.global_position.y - slot.position.y
	if height < -1.0 or height >= MIN_Y:
		return false
	var combat := car.get_node_or_null("Combat") as Combatant
	if not combat or not combat.alive or combat.ceasefire:
		return false
	if slot.kind == "repair":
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
	if _salvage and s.id == _run_pad and _clock < _run_end:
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

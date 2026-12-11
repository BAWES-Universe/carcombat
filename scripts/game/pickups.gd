extends Node3D
class_name PickupField

## Weapon/repair pickups around the arena (#9). Small, readable, drive-over: no menu, no button.
## Heat is the ammo (#8), so the "ammo" pickup gives Heat rather than a magazine count — that keeps
## one currency and makes looting a reason to cross the map instead of camping an angle.
##
## Kinds: heat (+45 Heat), repair (+35 armour), shield (3 s spawn shield).
## Each slot re-arms after RESPAWN_S. Bots see the field through the "pickup_field" group.

signal picked(kind: String, by, position: Vector3)

const KINDS := {
	"heat": {"color": Color(1.0, 0.55, 0.12), "heat": 45.0, "health": 0.0, "shield": 0.0},
	"repair": {"color": Color(0.35, 0.95, 0.45), "heat": 0.0, "health": 35.0, "shield": 0.0},
	"shield": {"color": Color(0.30, 0.85, 1.0), "heat": 0.0, "health": 0.0, "shield": 3.0},
}
const SLOTS := 8
const RESPAWN_S := 12.0
const RADIUS := 3.4          ## drive-over radius, metres
const MIN_Y := 3.0           ## must be roughly on this side of the sand

var slots: Array = []        ## [{kind, position, node, ready_at, ready}]
var _clock := 0.0


func _ready() -> void:
	name = "Pickups"
	add_to_group("pickup_field")
	_build_slots()


func _build_slots() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261210
	for i in SLOTS:
		var a := TAU * float(i) / float(SLOTS) + 0.2
		var r := 34.0 if i % 2 == 0 else 66.0
		var p := _find_clear(Vector3(cos(a) * r, 0.0, sin(a) * r))
		# Weighted: ammo is the common drop, repair and shield are the reason to detour.
		var roll := float(i % 4)
		var kind := "heat"
		if roll == 1.0:
			kind = "repair"
		elif roll == 3.0:
			kind = "shield"
		_add_slot(kind, p)


func _find_clear(p: Vector3) -> Vector3:
	# Nudge outward/inward until the pad is not buried inside a container, tyre stack or wreck.
	var tries: Array[float] = [0.0, 8.0, -8.0, 16.0, -16.0, 24.0]
	var flat := Vector2(p.x, p.z)
	if flat.length() < 1.0:
		flat = Vector2(1.0, 0.0)
	var d := flat.normalized()
	for off in tries:
		var q: Vector3 = p + Vector3(d.x, 0.0, d.y) * float(off)
		q.y = 0.0
		var r: float = Vector2(q.x, q.z).length()
		if r > 84.0:
			q = Vector3(d.x, 0.0, d.y) * 84.0
		elif r < 22.0:
			q = Vector3(d.x, 0.0, d.y) * 22.0
		if _is_open(q):
			return q
	return p


func _is_open(p: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var shape := SphereShape3D.new()
	shape.radius = 2.2
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.0)
	q.collision_mask = 1
	for h in space.intersect_shape(q, 4):
		var col = h.get("collider")
		if col != null and col.name != "Ground" and not col.is_in_group("car"):
			return false
	return true


func _add_slot(kind: String, pos: Vector3) -> void:
	var node := _make_pad(kind)
	node.position = pos
	add_child(node)
	slots.append({"kind": kind, "position": pos, "node": node, "ready_at": 0.0, "ready": true})


func _make_pad(kind: String) -> Node3D:
	var def: Dictionary = KINDS[kind]
	var col: Color = def.color
	var pad := Node3D.new()
	pad.name = "Pickup_" + kind

	# Crates sit on the sand so the pickup reads as an object, not a floating icon.
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.15, 0.9, 1.15)
	box.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col.darkened(0.15)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 0.75
	mat.roughness = 0.55
	mat.metallic = 0.35
	box.material_override = mat
	box.position = Vector3(0.0, 0.47, 0.0)
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	pad.add_child(box)

	# Light column: the only reason a player notices an ammo box 40 m away through dust.
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.10
	cm.bottom_radius = 0.34
	cm.height = 7.0
	cm.radial_segments = 8
	beam.mesh = cm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(col.r, col.g, col.b, 0.20)
	bmat.emission_enabled = true
	bmat.emission = col
	bmat.emission_energy_multiplier = 1.25
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = bmat
	beam.position = Vector3(0.0, 3.6, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.add_child(beam)

	var light := OmniLight3D.new()
	light.light_color = col
	light.light_energy = 1.8
	light.omni_range = 7.0
	light.position = Vector3(0.0, 1.4, 0.0)
	pad.add_child(light)
	return pad


func _physics_process(delta: float) -> void:
	_clock += delta
	var alive_cars := get_tree().get_nodes_in_group("car")
	for s in slots:
		var node: Node3D = s.node
		node.rotation.y += delta * 0.9
		if not s.ready:
			if _clock >= s.ready_at:
				s.ready = true
				node.visible = true
			continue
		var car := _car_on_pad(s.position, alive_cars)
		if car != null:
			_collect(s, car)


func _car_on_pad(pos: Vector3, cars: Array) -> RigidBody3D:
	for c in cars:
		if c is RigidBody3D and c.global_position.distance_to(pos) < RADIUS \
				and absf(c.global_position.y - pos.y) < MIN_Y:
			var combat = c.get_node_or_null("Combat")
			if combat != null and combat.alive:
				return c
	return null


func _collect(s: Dictionary, car: RigidBody3D) -> void:
	var def: Dictionary = KINDS[s.kind]
	var combat = car.get_node_or_null("Combat")
	if combat == null:
		return
	var applied := false
	if float(def.heat) > 0.0 and car.has_method("add_heat"):
		car.add_heat(def.heat)
		applied = true
	if float(def.health) > 0.0 and combat.has_method("heal"):
		applied = combat.heal(def.health) > 0.0 or applied
	if float(def.shield) > 0.0:
		combat.shield = maxf(combat.shield, def.shield)
		applied = true
	if not applied:
		return
	s.ready = false
	s.ready_at = _clock + RESPAWN_S
	s.node.visible = false
	picked.emit(s.kind, combat, s.position)


## Re-arm every pad (new round, or a tool setting up a deterministic test).
func reset() -> void:
	for s in slots:
		s.ready = true
		s.ready_at = 0.0
		s.node.visible = true


## Test/tool hook: put a known pickup on the ground right now.
func spawn_at(kind: String, pos: Vector3) -> Node3D:
	_add_slot(kind, Vector3(pos.x, 0.0, pos.z))
	return slots[slots.size() - 1].node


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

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
## three (#9) are the power-ups. Every pad: glowing base + rim, light beam, spinning icon in its
## own colour, no text tag (#32), and a countdown over the empty base while it re-arms.
const KINDS := {
	"heat": {"color": Color(1.0, 0.55, 0.12), "heat": 45.0, "health": 0.0, "shield": 0.0, "label": "TURBO", "respawn": 10.0},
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
var _clock := 0.0


func _ready() -> void:
	name = "Pickups"
	add_to_group("pickup_field")
	_build_slots()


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
	slots.append({"id": pad_id, "kind": kind, "position": pos, "node": node, "ready_at": 0.0, "ready": true})


## Slot by stable pad id, or {}. Network hook: a server-owned pad state can be applied with
## set_pad_ready(id, ready, seconds_left).
func slot_by_id(pad_id: String) -> Dictionary:
	for s in slots:
		if s.id == pad_id:
			return s
	return {}


func set_pad_ready(pad_id: String, is_ready: bool, seconds_left: float = 0.0) -> bool:
	var s := slot_by_id(pad_id)
	if s.is_empty():
		return false
	s.ready_at = 0.0 if is_ready else _clock + seconds_left
	_set_armed(s, is_ready)
	return true


static func _glow(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.4
	m.metallic = 0.3
	return m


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

	var icon := _make_icon(kind, col)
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
	bmat.set_shader_parameter("height", cm.height)
	beam.material_override = bmat
	beam.position = Vector3(0.0, cm.height * 0.5, 0.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad.add_child(beam)

	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = col
	light.light_energy = 1.8 if not big else 3.0
	light.omni_range = 7.0 if not big else 11.0
	light.position = Vector3(0.0, 1.4, 0.0)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 21.0
	light.distance_fade_length = 14.0
	pad.add_child(light)

	# No floating name tag (#32): the spinning icon and its colour say what the pad is, and the
	# HUD radar shows the same glyph. Only the re-arm countdown is text.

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
	if ResourceLoader.exists("res://assets/fonts/black_ops_one.ttf"):
		timer.font = load("res://assets/fonts/black_ops_one.ttf")
	pad.add_child(timer)
	return pad


func _part(root: Node3D, m: Material, mesh: Mesh, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	if mesh is CylinderMesh:
		mesh.radial_segments = 12
	elif mesh is SphereMesh:
		mesh.radial_segments = 14
		mesh.rings = 7
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


## A readable primitive icon per kind (no imported art): spins and bobs over the pad.
func _make_icon(kind: String, col: Color) -> Node3D:
	var root := Node3D.new()
	var m := _glow(col, 3.2)
	match kind:
		"homing", "power":
			# Missile(s): body + nose cone + fins, pointing up.
			var n := 3 if kind == "homing" else 1
			for i in n:
				var off := Vector3((float(i) - float(n - 1) * 0.5) * 0.5, 0.0, 0.0)
				var body := CylinderMesh.new()
				body.top_radius = 0.13
				body.bottom_radius = 0.13
				body.height = 0.9
				_part(root, m, body, off)
				var nose := CylinderMesh.new()
				nose.top_radius = 0.0
				nose.bottom_radius = 0.13
				nose.height = 0.3
				_part(root, m, nose, off + Vector3(0.0, 0.6, 0.0))
				var fin := BoxMesh.new()
				fin.size = Vector3(0.5, 0.22, 0.04)
				_part(root, m, fin, off + Vector3(0.0, -0.38, 0.0))
				_part(root, m, fin, off + Vector3(0.0, -0.38, 0.0), Vector3(0.0, 90.0, 0.0))
		"napalm":
			var drum := CylinderMesh.new()
			drum.top_radius = 0.35
			drum.bottom_radius = 0.35
			drum.height = 0.8
			_part(root, m, drum, Vector3.ZERO)
			var flame := SphereMesh.new()
			flame.radius = 0.3
			flame.height = 0.9
			_part(root, m, flame, Vector3(0.0, 0.75, 0.0))
		"mines":
			var disc := CylinderMesh.new()
			disc.top_radius = 0.45
			disc.bottom_radius = 0.55
			disc.height = 0.22
			_part(root, m, disc, Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
			var spike := CylinderMesh.new()
			spike.top_radius = 0.0
			spike.bottom_radius = 0.08
			spike.height = 0.3
			for k in 6:
				var a := TAU * float(k) / 6.0
				_part(root, m, spike, Vector3(cos(a) * 0.55, sin(a) * 0.55, 0.0), Vector3(0.0, 0.0, rad_to_deg(a) - 90.0))
		"freeze":
			# Snowflake: three crossed bars + a core.
			var bar := BoxMesh.new()
			bar.size = Vector3(1.1, 0.12, 0.12)
			for k in 3:
				_part(root, m, bar, Vector3.ZERO, Vector3(0.0, 0.0, 60.0 * float(k)))
			var core := SphereMesh.new()
			core.radius = 0.2
			core.height = 0.4
			_part(root, m, core, Vector3.ZERO)
		"repair":
			var arm := BoxMesh.new()
			arm.size = Vector3(0.95, 0.3, 0.3)
			_part(root, m, arm, Vector3.ZERO)
			_part(root, m, arm, Vector3.ZERO, Vector3(0.0, 0.0, 90.0))
		"shield":
			var sph := SphereMesh.new()
			sph.radius = 0.5
			sph.height = 1.0
			var sm := _glow(col, 2.0)
			sm.albedo_color = Color(col.r, col.g, col.b, 0.45)
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var mi := MeshInstance3D.new()
			mi.mesh = sph
			mi.material_override = sm
			root.add_child(mi)
			var ring := TorusMesh.new()
			ring.inner_radius = 0.55
			ring.outer_radius = 0.65
			_part(root, m, ring, Vector3.ZERO, Vector3(90.0, 0.0, 0.0))
		_:  # heat / turbo: a double chevron
			var chev := BoxMesh.new()
			chev.size = Vector3(0.6, 0.16, 0.2)
			for k in 2:
				var y := float(k) * 0.35 - 0.15
				_part(root, m, chev, Vector3(-0.2, y, 0.0), Vector3(0.0, 0.0, 40.0))
				_part(root, m, chev, Vector3(0.2, y, 0.0), Vector3(0.0, 0.0, -40.0))
	# Icons rotate as one unit. Merge the pieces into a single surface.
	if root.get_child_count() > 1:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for part in root.get_children():
			st.append_from(part.mesh, 0, part.transform)
			part.free()
		_part(root, m, st.commit(), Vector3.ZERO)
	return root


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


func _physics_process(delta: float) -> void:
	if _clock == 0.0:
		_clip_beams()
	_clock += delta
	var alive_cars := get_tree().get_nodes_in_group("car")
	for s in slots:
		var node: Node3D = s.node
		var icon: Node3D = node.get_node_or_null("Icon")
		if icon:
			icon.rotation.y += delta * 1.6
			icon.position.y = (1.9 if s.kind == "power" else 1.5) + sin(_clock * 2.2 + s.position.x) * 0.15
		if not s.ready:
			if _clock >= s.ready_at:
				_set_armed(s, true)
			else:
				var t: Label3D = node.get_node_or_null("Timer")
				if t:
					t.text = "%d" % int(ceil(s.ready_at - _clock))
			continue
		var car := _car_on_pad(s.position, alive_cars)
		if car != null:
			_collect(s, car)


func _car_on_pad(pos: Vector3, cars: Array) -> RigidBody3D:
	for c in cars:
		if c is RigidBody3D and c.global_position.distance_to(pos) < RADIUS \
				and c.global_position.y >= pos.y - 1.0 and c.global_position.y - pos.y < MIN_Y:
			var combat = c.get_node_or_null("Combat")
			if combat != null and combat.alive:
				return c
	return null


## A car is on an armed pad: the match authority decides who gets it (local: this car, now).
func _collect(s: Dictionary, car: RigidBody3D) -> void:
	MatchAuthority.current().submit_pickup(self, s, car)


## Give pad `s`'s contents to `car` and start the pad's cooldown. Called by the authority.
func apply_pickup(s: Dictionary, car: RigidBody3D) -> void:
	var def: Dictionary = KINDS[s.kind]
	var combat = car.get_node_or_null("Combat")
	if combat == null:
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


## Armed: icon, beam, light and name visible. Re-arming: just the dimmed base and a countdown.
func _set_armed(s: Dictionary, on: bool) -> void:
	s.ready = on
	var node: Node3D = s.node
	node.visible = true
	for n in ["Icon", "Beam", "Light", "Tag"]:
		var c = node.get_node_or_null(n)
		if c:
			c.visible = on
	var t = node.get_node_or_null("Timer")
	if t:
		t.visible = not on
	var rim = node.get_node_or_null("Rim")
	if rim and rim.material_override:
		rim.material_override.set_shader_parameter("ready", on)


## Re-arm every pad (new round, or a tool setting up a deterministic test).
func reset() -> void:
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

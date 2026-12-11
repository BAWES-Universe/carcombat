extends Node3D
class_name Projectile

## One projectile. Every weapon is a force on a rigid body (#3): hits apply an impulse at the
## contact point; nothing is hitscan. Collision is a swept ray per physics step so ~200 m/s
## bullets never tunnel at the 60 Hz tick.

const FX := preload("res://scripts/fx/combat_fx.gd")

const KIND_MG := 0
const KIND_ROCKET := 1

var kind := KIND_MG
var shooter = null          ## Combatant that fired it
## Stable id (NetIds.projectile_id): shooter net_id * SHOT_SPAN + shot_id. 0 = untagged.
var net_id := 0
var shot_id := 0
var velocity := Vector3.ZERO
var damage := 4.0
var impulse := 220.0        ## N·s applied to the body hit
var life := 1.2
var target = null           ## rocket: Combatant to steer toward (weak, dodgeable homing)
var homing_rate := 1.0      ## rad/s
var splash_radius := 7.0
var splash_damage := 26.0
var color := Color(1.0, 0.8, 0.35)
## Special weapons (#23) reuse the rocket body: tint, size, blast scale and kill-feed name.
var glow_color := Color(1.0, 0.55, 0.2)
var body_scale := 1.0
var fx_scale := 1.0
var weapon_name := "ROCKET"

var _trail: CPUParticles3D
var _light: OmniLight3D
var _exclude: Array[RID] = []
var _done := false


func setup(p_kind: int, p_shooter, origin: Vector3, vel: Vector3) -> void:
	kind = p_kind
	shooter = p_shooter
	velocity = vel
	position = origin
	if shooter and shooter.car:
		_exclude.append(shooter.car.get_rid())


func _ready() -> void:
	if kind == KIND_MG:
		var t := FX.tracer_mesh(color, 3.2)
		add_child(t)
	else:
		var body := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.09
		cyl.bottom_radius = 0.12
		cyl.height = 0.9
		body.mesh = cyl
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.2, 0.2)
		m.metallic = 0.6
		body.material_override = m
		body.rotation_degrees.x = 90.0
		add_child(body)
		var glow := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.22
		sp.height = 0.44
		glow.mesh = sp
		glow.material_override = FX.glow_mat(glow_color, 8.0)
		glow.position = Vector3(0, 0, 0.5)
		add_child(glow)
		_light = OmniLight3D.new()
		_light.light_color = glow_color
		_light.light_energy = 2.5
		_light.omni_range = 7.0
		_light.position = Vector3(0, 0, 0.6)
		add_child(_light)
		_trail = FX.trail("rocket")
		_trail.position = Vector3(0, 0, 0.6)
		add_child(_trail)
		if body_scale != 1.0:
			body.scale = Vector3.ONE * body_scale
			glow.scale = Vector3.ONE * body_scale
			glow.position.z *= body_scale
	_orient()


func _orient() -> void:
	if velocity.length() > 0.1:
		var up := Vector3.UP if absf(velocity.normalized().dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
		look_at(global_position + velocity, up)


func _physics_process(delta: float) -> void:
	if _done:
		return
	life -= delta
	if kind == KIND_ROCKET:
		_steer(delta)
		velocity += Vector3(0, -2.0, 0) * delta  # slight drop: rockets are heavy, not lasers
	else:
		velocity += Vector3(0, -3.0, 0) * delta
	var from := global_position
	var to := from + velocity * delta
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = _exclude
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		_impact(hit)
		return
	global_position = to
	_orient()
	if kind == KIND_ROCKET and _proximity_fuse():
		return
	if life <= 0.0:
		if kind == KIND_ROCKET:
			_explode(global_position, null, Vector3.UP)
		else:
			_finish()


func _steer(delta: float) -> void:
	if target == null or not is_instance_valid(target) or not target.alive:
		return
	var aim: Vector3 = target.car.global_position + Vector3.UP * 0.3 - global_position
	var cur := velocity.normalized()
	var want := aim.normalized()
	if cur.dot(want) < 0.5:   # beyond ~60°: lock lost, the target dodged
		target = null
		return
	var ang := cur.angle_to(want)
	var step := minf(ang, homing_rate * delta)
	if ang > 0.0001:
		var axis := cur.cross(want).normalized()
		if axis.length() > 0.5:
			velocity = cur.rotated(axis, step) * velocity.length()


func _proximity_fuse() -> bool:
	for c in get_tree().get_nodes_in_group("combatant"):
		if c == shooter or not c.alive or Combatant.allied(c, shooter):
			continue
		if c.car.global_position.distance_to(global_position) < 2.3:
			_explode(global_position, c, -velocity.normalized())
			return true
	return false


func _victim_of(collider):
	if collider is Node and collider.is_in_group("car"):
		return collider.get_node_or_null("Combat")
	return null


func _impact(hit: Dictionary) -> void:
	var collider = hit.get("collider")
	var point: Vector3 = hit.get("position", global_position)
	var normal: Vector3 = hit.get("normal", Vector3.UP)
	var victim = _victim_of(collider)
	var parent := get_parent()
	# Map landmarks (Destructible): MG chips them, explosives hit them directly.
	if collider is Node and collider.has_meta("destructible"):
		var dest = collider.get_meta("destructible")
		if is_instance_valid(dest):
			dest.hit(0.08 if kind == KIND_MG else (3.0 if fx_scale > 1.5 else 1.0), shooter, true)
	if kind == KIND_MG:
		if victim:
			victim.take_hit({"attacker": shooter, "shot_id": shot_id, "amount": damage, "point": point, "normal": normal,
				"dir": velocity.normalized(), "impulse": velocity.normalized() * impulse, "weapon": "MG"})
			FX.sparks(parent, point, normal)
			AudioDirector.play_bullet_hit(point)
		else:
			if collider is RigidBody3D:
				(collider as RigidBody3D).apply_impulse(velocity.normalized() * impulse * 0.5,
					point - (collider as RigidBody3D).global_position)
			FX.sparks(parent, point, normal, Color(1.0, 0.7, 0.3))
			FX.dust_puff(parent, point)
		_finish()
	else:
		_explode(point + normal * 0.3, victim, normal)


func _explode(pos: Vector3, direct, normal: Vector3) -> void:
	if _done:
		return
	_done = true
	var parent := get_parent()
	FX.explosion(parent, pos, fx_scale)
	AudioDirector.play_explosion(pos, fx_scale > 1.5)   # also shakes the camera (GameMode doesn't, no double)
	for c in get_tree().get_nodes_in_group("combatant"):
		if not c.alive or Combatant.allied(c, shooter):
			continue
		var cpos: Vector3 = c.car.global_position
		var d := cpos.distance_to(pos)
		var is_direct: bool = c == direct
		if d > splash_radius and not is_direct:
			continue
		var fall := clampf(1.0 - d / splash_radius, 0.0, 1.0)
		if is_direct:
			fall = maxf(fall, 0.85)
		var push := (cpos - pos)
		push.y = 0.0
		push = (push.normalized() if push.length() > 0.05 else -velocity.normalized()) + Vector3.UP * 0.55
		var dmg := (damage if is_direct else 0.0) + splash_damage * fall
		if c == shooter:
			dmg = 0.0  # no self-damage, but rocket-jumping off your own blast is allowed
		c.take_hit({"attacker": shooter, "shot_id": shot_id, "amount": dmg, "point": pos, "normal": normal,
			"dir": push.normalized(), "impulse": push.normalized() * impulse * fall,
			"weapon": weapon_name, "central": true})
	# Loose props and debris get shoved too.
	_finish()
	get_tree().call_group("explosion_listener", "on_explosion", pos, fx_scale, shooter)


func _finish() -> void:
	_done = true
	if _trail and is_instance_valid(_trail):
		# Leave the smoke trail hanging in the air: it is the telegraph of where the shot came from.
		var tpos := _trail.global_position
		remove_child(_trail)
		get_parent().add_child(_trail)
		_trail.global_position = tpos
		_trail.emitting = false
		FX._free_after(_trail, _trail.lifetime + 0.2)
	queue_free()

extends Node3D
class_name Projectile

## One projectile. Every weapon is a force on a rigid body (#3): hits apply an impulse at the
## contact point; nothing is hitscan. Collision is a swept ray per physics step so ~200 m/s
## bullets never tunnel at the 60 Hz tick.

const FX := preload("res://scripts/fx/combat_fx.gd")

const ART := preload("res://scripts/fx/shot_art.gd")
const WAKE := preload("res://scripts/fx/missile_wake.gd")
const GUN := preload("res://scripts/fx/gunfire.gd")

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
var tracer_color := Color(1.0, 0.8, 0.35)
## Special weapons (#23) reuse the rocket body: tint, size, blast scale and kill-feed name.
var glow_color := Color(1.0, 0.55, 0.2)
var body_scale := 1.0
var fx_scale := 1.0
var weapon_name := "ROCKET"

var _tail: Vector3
var _wake: WAKE
var _dodger: Combatant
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
	add_to_group("round_ordnance")
	if kind == KIND_MG:
		# A short exposure centred on the round. Its transform and lifetime
		# are exactly the projectile's, including the final contact tick.
		add_child(GUN.tracer(tracer_color))
		# Remote fire rows and both couch seats use the same muzzle.
		if is_instance_valid(shooter) and is_instance_valid(shooter.car):
			var car: Node3D = shooter.car
			var size := 0.55 if UserSettings.reduced_motion else 1.0
			var flash := FX.muzzle_flash(car, car.to_local(global_position), Color(1.0, 0.75, 0.3), size)
			flash.name = "Muzzle"
	else:
		var body := ART.missile(weapon_name, glow_color)
		body.scale = Vector3.ONE * body_scale
		add_child(body)
		_tail = Vector3.BACK * 0.61 * body_scale
		_light = OmniLight3D.new()
		_light.light_color = glow_color
		_light.light_energy = 2.5
		_light.omni_range = 7.0
		_light.position = _tail
		add_child(_light)
		_orient()
		var style := WAKE.Style.ROCKET
		if weapon_name == "HOMING":
			style = WAKE.Style.HOMING
		elif weapon_name == "POWER":
			style = WAKE.Style.POWER
		_wake = WAKE.new()
		_wake.ignite(self, to_global(_tail), style, body_scale)
		return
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
	if kind == KIND_ROCKET:
		_wake.advance(to_global(_tail))
		if _proximity_fuse():
			return
		if is_instance_valid(_dodger):
			# Only call out a miss once the round has actually gone past.
			# A close turn can still trigger its proximity fuse after lock loss.
			var to_car := _dodger.car.global_position - global_position
			if to_car.length_squared() > 144.0 or not _dodger.alive:
				_dodger = null
			elif to_car.dot(velocity) <= 0.0:
				AudioDirector.play_sfx("flyby", global_position)
				_dodger = null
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
		if target.is_player and aim.length_squared() <= 144.0:
			_dodger = target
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
		if c.car.global_position.distance_to(global_position) < 2.3 and c.exposed_to(global_position):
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
			GUN.impact(parent, point, normal, true)
			AudioDirector.play_bullet_hit(point)
		else:
			if collider is RigidBody3D:
				(collider as RigidBody3D).apply_impulse(velocity.normalized() * impulse * 0.5,
					point - (collider as RigidBody3D).global_position)
			GUN.impact(parent, point, normal, false)
			AudioDirector.play_ground_hit(point)
			FX.dust_puff(parent, point)
		_finish()
	else:
		_explode(point + normal * 0.3, victim, normal)


func _explode(pos: Vector3, direct, normal: Vector3) -> void:
	if _done:
		return
	_done = true
	var parent := get_parent()
	FX.explosion(parent, pos, fx_scale, glow_color)
	AudioDirector.play_explosion(pos, fx_scale > 1.5)   # also shakes the camera (GameMode doesn't, no double)
	for c in get_tree().get_nodes_in_group("combatant"):
		if not c.alive or Combatant.allied(c, shooter):
			continue
		var cpos: Vector3 = c.car.global_position
		var d := cpos.distance_to(pos)
		var is_direct: bool = c == direct
		if d > splash_radius and not is_direct:
			continue
		if not is_direct and c != shooter and not c.exposed_to(pos):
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
	if is_instance_valid(_wake):
		_wake.dissipate(get_parent())
	queue_free()

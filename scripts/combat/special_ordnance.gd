extends Node3D
class_name SpecialOrdnance

## Special-weapon ordnance that is not a rocket (#23): napalm canister (lobbed, leaves a fire
## pool), proximity mine (dropped behind), freeze bolt (fast homing stun). Homing and power
## missiles reuse Projectile. Every hit still goes through Combatant.take_hit (#4) as a force.

const FX := preload("res://scripts/fx/combat_fx.gd")

const NAPALM := 0
const MINE := 1
const FREEZE := 2
const FIRE_POOL := 3

var kind := NAPALM
var shooter = null
## Stable id (NetIds.projectile_id): shooter net_id * SHOT_SPAN + shot_id. 0 = untagged.
var net_id := 0
var shot_id := 0
var velocity := Vector3.ZERO
var target = null
var life := 4.0

## Napalm
const NAPALM_GRAVITY := 18.0
const POOL_RADIUS := 6.0
const POOL_TIME := 4.5
const POOL_DPS := 10.0
const NAPALM_SPLASH := 12.0
## Mine
const MINE_ARM_S := 0.8
const MINE_TRIGGER_R := 3.4
const MINE_RADIUS := 6.5
const MINE_DAMAGE := 32.0
const MINE_IMPULSE := 9500.0
const MINE_LIFE := 40.0
## Freeze
const FREEZE_SPEED := 85.0
const FREEZE_TURN := 4.5        ## rad/s
const FREEZE_SECONDS := 2.2
const FREEZE_DAMAGE := 6.0

var _exclude: Array[RID] = []
var _done := false
var _age := 0.0
var _tick := 0.0
var _blink: MeshInstance3D
var _light: OmniLight3D

static var _mines := {}   ## shooter -> Array of live mines (cap per owner)


static func spawn(p_kind: int, p_shooter, pos: Vector3, vel: Vector3, p_target = null) -> SpecialOrdnance:
	var o := SpecialOrdnance.new()
	o.kind = p_kind
	o.shooter = p_shooter
	o.velocity = vel
	o.target = p_target
	o.position = pos
	if p_shooter and p_shooter.car:
		o._exclude.append(p_shooter.car.get_rid())
	if p_shooter and p_shooter.has_method("tag_shot"):
		p_shooter.tag_shot(o)
	return o


func _ready() -> void:
	match kind:
		NAPALM:
			life = 4.0
			var can := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.22
			cm.bottom_radius = 0.22
			cm.height = 0.6
			can.mesh = cm
			can.material_override = FX.glow_mat(Color(1.0, 0.35, 0.05), 3.0)
			can.rotation_degrees.x = 90.0
			add_child(can)
			var t := FX.trail("fire")
			t.amount = 18
			t.emission_box_extents = Vector3(0.15, 0.15, 0.15)
			add_child(t)
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.45, 0.1)
			_light.light_energy = 2.0
			_light.omni_range = 6.0
			add_child(_light)
		MINE:
			life = MINE_LIFE
			var body := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.42
			cm.bottom_radius = 0.55
			cm.height = 0.22
			body.mesh = cm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.12, 0.12, 0.13)
			m.metallic = 0.7
			m.roughness = 0.4
			body.material_override = m
			body.position.y = 0.11
			add_child(body)
			_blink = MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.13
			sm.height = 0.26
			_blink.mesh = sm
			_blink.material_override = FX.glow_mat(Color(1.0, 0.15, 0.1), 7.0)
			_blink.position.y = 0.27
			add_child(_blink)
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.15, 0.1)
			_light.light_energy = 1.2
			_light.omni_range = 3.5
			_light.position.y = 0.5
			add_child(_light)
			var list: Array = _mines.get(shooter, [])
			list.append(self)
			while list.size() > 6:
				var old = list.pop_front()
				if is_instance_valid(old):
					old._detonate(null)
			_mines[shooter] = list
		FREEZE:
			life = 1.8
			var core := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.35
			sm.height = 0.7
			core.mesh = sm
			core.material_override = FX.glow_mat(Color(0.55, 0.95, 1.0), 9.0)
			add_child(core)
			var tr := FX.tracer_mesh(Color(0.5, 0.9, 1.0), 4.0)
			add_child(tr)
			_light = OmniLight3D.new()
			_light.light_color = Color(0.5, 0.9, 1.0)
			_light.light_energy = 3.0
			_light.omni_range = 8.0
			add_child(_light)
		FIRE_POOL:
			life = POOL_TIME
			for i in 7:
				var f := FX.trail("fire")
				var a := TAU * float(i) / 7.0
				var rr := 0.0 if i == 0 else POOL_RADIUS * 0.55
				f.position = Vector3(cos(a) * rr, 0.1, sin(a) * rr)
				f.emission_box_extents = Vector3(1.4, 0.2, 1.4)
				f.amount = 26
				add_child(f)
			var scorch := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = POOL_RADIUS
			cyl.bottom_radius = POOL_RADIUS
			cyl.height = 0.02
			scorch.mesh = cyl
			var sm2 := StandardMaterial3D.new()
			sm2.albedo_color = Color(1.0, 0.35, 0.05, 0.35)
			sm2.emission_enabled = true
			sm2.emission = Color(1.0, 0.3, 0.05)
			sm2.emission_energy_multiplier = 1.5
			sm2.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			sm2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			scorch.material_override = sm2
			scorch.position.y = 0.03
			add_child(scorch)
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.45, 0.12)
			_light.light_energy = 3.0
			_light.omni_range = 11.0
			_light.position.y = 1.5
			add_child(_light)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	life -= delta
	match kind:
		NAPALM:
			velocity += Vector3.DOWN * NAPALM_GRAVITY * delta
			if _sweep(delta):
				return
		FREEZE:
			_home(delta)
			if _sweep(delta):
				return
			for c in _enemies():
				if c.car.global_position.distance_to(global_position) < 2.6:
					_freeze_hit(c, global_position)
					return
		MINE:
			_blink.visible = _age < MINE_ARM_S or fmod(_age, 0.8) < 0.15
			if _age >= MINE_ARM_S:
				for c in _enemies():
					if c.car.global_position.distance_to(global_position) < MINE_TRIGGER_R:
						_detonate(c)
						return
		FIRE_POOL:
			_tick -= delta
			if _tick <= 0.0:
				_tick = 0.25
				for c in get_tree().get_nodes_in_group("combatant"):
					if not c.alive or c == shooter or Combatant.allied(c, shooter):
						continue
					var d := Vector2(c.car.global_position.x - global_position.x,
						c.car.global_position.z - global_position.z).length()
					if d < POOL_RADIUS and absf(c.car.global_position.y - global_position.y) < 3.0:
						c.take_hit({"attacker": shooter, "shot_id": shot_id, "amount": POOL_DPS * 0.25, "point": c.car.global_position,
							"normal": Vector3.UP, "dir": Vector3.UP, "impulse": Vector3.ZERO, "weapon": "NAPALM"})
			if _light:
				_light.light_energy = 3.0 * clampf(life / 1.0, 0.0, 1.0) * randf_range(0.8, 1.2)
	if life <= 0.0:
		if kind == NAPALM:
			_ignite(global_position)
		elif kind == MINE:
			_detonate(null)
		else:
			_finish()


func _enemies() -> Array:
	var out: Array = []
	for c in get_tree().get_nodes_in_group("combatant"):
		if c != shooter and c.alive and not Combatant.allied(c, shooter):
			out.append(c)
	return out


func _home(delta: float) -> void:
	if target == null or not is_instance_valid(target) or not target.alive:
		return
	var want: Vector3 = (target.car.global_position + Vector3.UP * 0.4 - global_position).normalized()
	var cur := velocity.normalized()
	var ang := cur.angle_to(want)
	if ang > 0.0001:
		var axis := cur.cross(want)
		if axis.length() > 0.001:
			velocity = cur.rotated(axis.normalized(), minf(ang, FREEZE_TURN * delta)) * velocity.length()


## Swept ray for this tick. Returns true when it hit something (and handled it).
func _sweep(delta: float) -> bool:
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = _exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position = to
		if velocity.length() > 0.1:
			var up := Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.RIGHT
			look_at(global_position + velocity, up)
		return false
	var point: Vector3 = hit.position
	var col = hit.get("collider")
	var victim = col.get_node_or_null("Combat") if col is Node and col.is_in_group("car") else null
	if kind == FREEZE:
		if victim != null and victim.alive and victim != shooter:
			_freeze_hit(victim, point)
		else:
			FX.sparks(get_parent(), point, hit.get("normal", Vector3.UP), Color(0.6, 0.95, 1.0))
			_finish()
		return true
	# Napalm: burst on whatever it hits; the pool lands on the floor under the impact.
	_ignite(point)
	return true


func _freeze_hit(victim, point: Vector3) -> void:
	victim.take_hit({"attacker": shooter, "shot_id": shot_id, "amount": FREEZE_DAMAGE, "point": point, "normal": Vector3.UP,
		"dir": velocity.normalized(), "impulse": Vector3.ZERO, "weapon": "FREEZE"})
	var sp = SpecialWeapons.of(victim)
	if sp:
		sp.apply_freeze(FREEZE_SECONDS)
	FX.burst(get_parent(), point, {"amount": 26, "lifetime": 0.7, "size": 0.8, "vel_min": 3.0, "vel_max": 9.0,
		"ramp": FX._ramp([[0.0, Color(0.8, 1.0, 1.0, 1.0)], [1.0, Color(0.4, 0.8, 1.0, 0.0)]])})
	AudioDirector.play_sfx("freeze_hit", point, 2.0)
	_finish()


func _ignite(point: Vector3) -> void:
	if _done:
		return
	var parent := get_parent()
	# Floor under the impact (the Crown deck counts).
	var q := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.5, point + Vector3.DOWN * 40.0, 1)
	q.exclude = _exclude
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	var floor_p: Vector3 = (h.position as Vector3) if not h.is_empty() else Vector3(point.x, 0.0, point.z)
	if not h.is_empty() and h.get("collider") is Node and (h.collider as Node).is_in_group("car"):
		floor_p.y = maxf(floor_p.y - 1.0, 0.0)
	FX.explosion(parent, point, 0.8)
	AudioDirector.play_sfx("napalm", point, 3.0)
	_splash(point, POOL_RADIUS, NAPALM_SPLASH, 3500.0, "NAPALM")
	var pool := SpecialOrdnance.spawn(FIRE_POOL, shooter, floor_p, Vector3.ZERO)
	# The burn belongs to this napalm shot (server: one napalm fire event covers splash + burn).
	pool.shot_id = shot_id
	pool.net_id = net_id
	parent.add_child(pool)
	_finish()


func _detonate(direct) -> void:
	if _done:
		return
	var p := global_position + Vector3.UP * 0.3
	FX.explosion(get_parent(), p, 1.3)
	AudioDirector.play_explosion(p, false)
	_splash(p, MINE_RADIUS, MINE_DAMAGE, MINE_IMPULSE, "MINE", direct)
	get_tree().call_group("explosion_listener", "on_explosion", p, 1.3, shooter)
	var list: Array = _mines.get(shooter, [])
	list.erase(self)
	_finish()


func _splash(pos: Vector3, radius: float, damage: float, impulse: float, weapon: String, direct = null) -> void:
	for c in get_tree().get_nodes_in_group("combatant"):
		if not c.alive or Combatant.allied(c, shooter):
			continue
		var cpos: Vector3 = c.car.global_position
		var d := cpos.distance_to(pos)
		if d > radius and c != direct:
			continue
		var fall := clampf(1.0 - d / radius, 0.0, 1.0)
		if c == direct:
			fall = maxf(fall, 0.9)
		var push := cpos - pos
		push.y = 0.0
		push = (push.normalized() if push.length() > 0.05 else Vector3.FORWARD) + Vector3.UP * 0.8
		c.take_hit({"attacker": shooter, "shot_id": shot_id, "amount": 0.0 if c == shooter else damage * fall, "point": pos,
			"normal": Vector3.UP, "dir": push.normalized(), "impulse": push.normalized() * impulse * fall,
			"weapon": weapon, "central": true})


func _finish() -> void:
	_done = true
	queue_free()

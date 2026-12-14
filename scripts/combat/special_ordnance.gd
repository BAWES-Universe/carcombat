extends Node3D
class_name SpecialOrdnance

## Special-weapon ordnance that is not a rocket (#23): napalm canister (lobbed, leaves a fire
## pool), proximity mine (dropped behind), freeze bolt (fast homing stun). Homing and power
## missiles reuse Projectile. Every hit still goes through Combatant.take_hit (#4) as a force.

const FX := preload("res://scripts/fx/combat_fx.gd")
const WAKE := preload("res://scripts/fx/missile_wake.gd")
const SKIN := preload("res://scripts/fx/special_fx.gd")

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
## The public fire event carries a unit direction. One fixed speed for
## players, AI and replicas keeps the entire arc reproducible from it.
const NAPALM_SPEED := 54.0
const NAPALM_GRAVITY := 32.0
const NAPALM_LIFE := 1.45
const NAPALM_RANGE := 68.0
const POOL_INTERVAL := 0.25
const POOL_RADIUS := 6.0
# A held jump clears the 12 m strip at 140 km/h from ~0.45–0.85 s out.
# Measure from the road normal, so the same jump works on a hillside.
const POOL_HEIGHT := 2.4
const POOL_TIME := 4.5
const MAX_SPILL := 12.0  # Same deck check as the server. No fire far below an airburst.
const POOL_TICKS := 18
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
const FREEZE_SECONDS := 1.3
const FREEZE_DAMAGE := 6.0
const FREEZE_FUSE := 2.6

var _exclude: Array[RID] = []
var _done := false
var _age := 0.0
var _next_burn := {}       ## driver instance id -> earliest next paid tick
var _exposure := {}        ## quarter-seconds paid by that car, retained on re-entry
var _wake: WAKE
var _blink: MeshInstance3D
var _light: OmniLight3D
var _surface: ShaderMaterial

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
	add_to_group("round_ordnance")
	match kind:
		NAPALM:
			life = NAPALM_LIFE
			add_to_group("napalm_flight")
			SKIN.canister(self)
			AudioDirector.follow_fire(self)
			_wake = WAKE.new()
			_wake.ignite(self, global_position, WAKE.Style.EMBER)
			FX.muzzle_flash(self, Vector3.ZERO, SKIN.EMBER, 1.35)
		MINE:
			life = MINE_LIFE
			_surface = SKIN.mine(self, MINE_TRIGGER_R)
			_blink = SKIN.beacon(self)
			var list: Array = _mines.get(shooter, [])
			list.append(self)
			while list.size() > 6:
				var old = list.pop_front()
				if is_instance_valid(old):
					old._detonate(null)
			_mines[shooter] = list
		FREEZE:
			add_to_group("freeze_flight")
			life = 1.8
			SKIN.ice_bolt(self)
			_wake = WAKE.new()
			_wake.ignite(self, global_position, WAKE.Style.ICE)
			FX.muzzle_flash(self, Vector3.ZERO, SKIN.FROST.COLD, 1.55)
		FIRE_POOL:
			life = POOL_TIME
			add_to_group("oil_pool")
			_surface = SKIN.oil_pool(self, POOL_RADIUS)
			AudioDirector.follow_fire(self, true)
			_light = get_node("PoolLight")


func _physics_process(delta: float) -> void:
	if _done:
		return
	_age += delta
	life -= delta
	match kind:
		NAPALM:
			# Integrate through the midpoint, like the module's continuous arc.
			velocity.y -= NAPALM_GRAVITY * delta * 0.5
			if _sweep(delta):
				return
			velocity.y -= NAPALM_GRAVITY * delta * 0.5
		FREEZE:
			_home(delta)
			if _sweep(delta):
				return
			for c in _enemies():
				if c.car.global_position.distance_to(global_position) < FREEZE_FUSE and c.exposed_to(global_position):
					_freeze_hit(c, global_position)
					return
		MINE:
			_surface.set_shader_parameter("age", _age / MINE_ARM_S)
			_blink.visible = _age < MINE_ARM_S or fmod(_age, 0.8) < 0.15
			if _age >= MINE_ARM_S:
				for c in _enemies():
					if c.car.global_position.distance_to(global_position) < MINE_TRIGGER_R and c.exposed_to(global_position + Vector3.UP * 0.3):
						_detonate(c)
						return
		FIRE_POOL:
			# Remote pools are cosmetic. Only the local shooter proposes hits.
			if not MatchAuthority.current().is_networked() or (is_instance_valid(shooter) and shooter.is_player):
				_burn_contact()
			_surface.set_shader_parameter("burn", clampf(life * 2.3, 0.0, 1.0))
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
	# Like Homing, crossing the 60° pursuit cone breaks lock for good.
	if cur.dot(want) < 0.5:
		target = null
		return
	var ang := cur.angle_to(want)
	if ang > 0.0001:
		var axis := cur.cross(want)
		if axis.length() > 0.001:
			velocity = cur.rotated(axis.normalized(), minf(ang, FREEZE_TURN * delta)) * velocity.length()


## Mirror napalm.rs. Ignition pays once per car. The first second matters
## most, but holding a lane for 4.5 s stays within the same 45 HP budget.
static func pool_damage(paid: int) -> float:
	if paid == 0:
		return 14.0
	if paid <= 4:
		return 4.5
	return 1.0 if paid < POOL_TICKS else 0.0


## One hit on entry, then at most one per driver per quarter second. Check
## occupancy at physics rate: a boosting car clears the pool in <0.2 s.
## Leaving and re-entering the edge cannot reset a driver's cooldown.
func _burn_contact() -> void:
	if _age > POOL_TIME + 0.00001:
		return
	for c in get_tree().get_nodes_in_group("combatant"):
		if not c.alive or c == shooter or c.shield > 0.0 or c.ceasefire:
			continue
		var pos: Vector3 = c.car.global_position
		var offset := pos - global_position
		var height := offset.dot(global_basis.y)
		if absf(height) >= POOL_HEIGHT or offset.length_squared() - height * height >= POOL_RADIUS * POOL_RADIUS:
			continue
		if Combatant.allied(c, shooter):
			continue
		var id: int = c.get_instance_id()
		if _age + 0.00001 < _next_burn.get(id, 0.0) or not c.exposed_to(global_position + Vector3.UP * 0.15):
			continue
		var paid: int = _exposure.get(id, 0)
		if paid >= POOL_TICKS:
			continue
		_next_burn[id] = _age + POOL_INTERVAL
		_exposure[id] = paid + 1
		var before: float = c.health
		c.take_hit({"attacker": shooter, "shot_id": shot_id, "amount": pool_damage(paid),
			"point": pos, "normal": Vector3.UP, "dir": Vector3.UP, "impulse": Vector3.ZERO, "weapon": "NAPALM"})
		if c.alive and c.health < before and not MatchAuthority.current().is_networked():
			SKIN.burn_wake(c.car)


## Swept ray for this tick. Returns true when it hit something (and handled it).
func _sweep(delta: float) -> bool:
	var from := global_position
	var to := from + velocity * delta
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = _exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		global_position = to
		_wake.advance(to)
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
			SKIN.FROST.spray(get_parent(), point, 14)
			_finish()
		return true
	# Napalm: burst on whatever it hits; the pool lands on the floor under the impact.
	_ignite(point, hit.normal)
	return true


func _freeze_hit(victim, point: Vector3) -> void:
	if not victim.alive or victim == shooter or victim.ceasefire or Combatant.allied(victim, shooter):
		SKIN.FROST.spray(get_parent(), point, 14)
		_finish()
		return
	victim.take_hit({"attacker": shooter, "shot_id": shot_id, "amount": FREEZE_DAMAGE, "point": point, "normal": Vector3.UP,
		"dir": velocity.normalized(), "impulse": Vector3.ZERO, "weapon": "FREEZE"})
	# Replicated projectiles can visually connect even after a dodge. Only
	# the server's frozen_until is allowed to take online controls away.
	if victim.alive and not MatchAuthority.current().is_networked():
		SpecialWeapons.of(victim).apply_freeze(FREEZE_SECONDS)
	FX.burst(get_parent(), point, {"amount": 26, "lifetime": 0.7, "size": 0.8, "vel_min": 3.0, "vel_max": 9.0,
		"ramp": FX._ramp([[0.0, Color(0.8, 1.0, 1.0, 1.0)], [1.0, Color(0.4, 0.8, 1.0, 0.0)]])})
	AudioDirector.play_sfx("freeze_hit", point, 2.0)
	_finish()


func _ignite(point: Vector3, normal := Vector3.ZERO) -> void:
	if _done:
		return
	var parent := get_parent()
	# Floor under the impact (the Crown deck counts).
	var q := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.5, point + Vector3.DOWN * (MAX_SPILL + 0.01), 1)
	# A vehicle roof is never the floor. Preserve the actual deck height
	# even under a moving or airborne target, including below sea level.
	var cars: Array[RID] = []
	for c in get_tree().get_nodes_in_group("combatant"):
		cars.append(c.car.get_rid())
	q.exclude = cars
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	SKIN.fire_burst(parent, point)
	AudioDirector.play_sfx("napalm", point, 3.0)
	_splash(point, POOL_RADIUS, NAPALM_SPLASH, 3500.0, "NAPALM", null, normal)
	if h.is_empty() or point.y - h.position.y > MAX_SPILL + 0.001:
		_finish()
		return
	var pool := SpecialOrdnance.spawn(FIRE_POOL, shooter, h.position, Vector3.ZERO)
	var up: Vector3 = h.get("normal", Vector3.UP)
	if up.y > 0.5:
		pool.basis = Basis(Quaternion(Vector3.UP, up))
	# The burn belongs to this napalm shot (server: one napalm fire event covers splash + burn).
	pool.shot_id = shot_id
	pool.net_id = net_id
	parent.add_child(pool)
	_finish()


func _detonate(direct) -> void:
	if _done:
		return
	var p := global_position + Vector3.UP * 0.3
	FX.explosion(get_parent(), p, 1.3, SKIN.WARNING)
	AudioDirector.play_explosion(p, false)
	_splash(p, MINE_RADIUS, MINE_DAMAGE, MINE_IMPULSE, "MINE", direct)
	get_tree().call_group("explosion_listener", "on_explosion", p, 1.3, shooter)
	_finish()


func _exit_tree() -> void:
	if kind == MINE and _mines.has(shooter):
		var list: Array = _mines[shooter]
		list.erase(self)
		if list.is_empty():
			_mines.erase(shooter)


func _splash(pos: Vector3, radius: float, damage: float, impulse: float, weapon: String, direct = null, normal := Vector3.ZERO) -> void:
	for c in get_tree().get_nodes_in_group("combatant"):
		if not c.alive or Combatant.allied(c, shooter):
			continue
		var cpos: Vector3 = c.car.global_position
		var d := cpos.distance_to(pos)
		if d > radius and c != direct:
			continue
		if c != direct and c != shooter and not c.exposed_to(pos + normal * 0.05):
			continue
		var fall := clampf(1.0 - d / radius, 0.0, 1.0)
		if c == direct:
			fall = maxf(fall, 0.9)
		var push := cpos - pos
		push.y = 0.0
		push = (push.normalized() if push.length() > 0.05 else Vector3.FORWARD) + Vector3.UP * 0.8
		var before: float = c.health
		c.take_hit({"attacker": shooter, "shot_id": shot_id, "amount": 0.0 if c == shooter else damage * fall, "point": pos,
			"normal": Vector3.UP, "dir": push.normalized(), "impulse": push.normalized() * impulse * fall,
			"weapon": weapon, "central": true})
		# Catch a driver who escapes the pool immediately after the splash.
		# Online, only an authoritative damage row lights the car.
		if weapon == "NAPALM" and c.alive and c.health < before and not MatchAuthority.current().is_networked():
			SKIN.burn_wake(c.car)


func _finish() -> void:
	_done = true
	if is_instance_valid(_wake):
		_wake.dissipate(get_parent())
	queue_free()

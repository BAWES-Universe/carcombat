extends Node3D
class_name Combatant

## Health, weapons, death and respawn for one car. Added as a child named "Combat" of any
## CarController, so the player and every bot fight with identical physics and rules.
## Weapons are forces (#3): MG = fast projectiles with a small impulse, rockets = slow, smoky,
## dodgeable, big impulse to the target and recoil to the shooter. Rockets spend Heat (#8).

signal hit_taken(info: Dictionary)   ## the shared Hit signal (#4): every weapon goes through it
signal hit_dealt(info: Dictionary)
signal died(victim, killer, weapon: String)
signal respawned(who)

const PROJECTILE := preload("res://scripts/combat/projectile.gd")
const FX := preload("res://scripts/fx/combat_fx.gd")

@export_group("Health")
@export var max_health := 100.0
@export var respawn_delay := 2.0
@export var spawn_shield := 1.5

@export_group("Machine gun")
@export var mg_rate := 11.0            ## rounds/s
@export var mg_speed := 200.0          ## m/s
@export var mg_damage := 1.5          ## 67 connected shots against a balanced driver
@export var mg_impulse := 260.0        ## N·s per round (~0.2 m/s per hit on a 1250 kg car)
@export var mg_spread_deg := 1.1
@export var mg_range := 140.0

@export_group("Rockets")
@export var rocket_speed := 52.0
@export var rocket_damage := 22.0      ## direct-hit bonus on top of splash
@export var rocket_splash := 26.0
@export var rocket_radius := 7.5
@export var rocket_impulse := 10500.0  ## N·s (≈ 8 m/s on a 1250 kg car)
@export var rocket_recoil := 1800.0    ## N·s pushed back into the shooter
@export var rocket_heat_cost := 20.0
@export var rocket_cooldown := 0.7

# Keep in sync with server/carcombat/src/rules.rs. Physics mass and the
# suspension tune stay identical on every driver.
const RAM_MIN_SPEED := 10.0
const RAM_MIN_THRUST := 6.0
const RAM_DMG_PER_MS := 0.62
const RAM_CAP := 30.0
const RAM_COOLDOWN_S := 1.0

@export_group("Targeting")
@export var lock_cone_deg := 26.0
@export var lock_range := 130.0
## A lock must hold this long before plain rockets home at the full rate (the server's
## rules::ROCKET_HOMING_RAD_S). Rockets fired on a fresh lock still home, but gently.
@export var lock_ready_s := 0.4
@export var lock_sight_grace_s := 0.35  ## keep a lock through a pillar or a crest this long
const LOCK_STICKY := 0.6                ## a rival must score this much better to steal the lock
const ROCKET_HOMING_FULL := 1.0         ## rad/s, must not exceed rules::ROCKET_HOMING_RAD_S
const ROCKET_HOMING_FRESH := 0.55

var car: RigidBody3D
var display_name := "CAR"
var color := Color(1, 0.5, 0.1)
var is_player := false

var health := 100.0
var salvage := 0
var upgrades := {"armor": 0, "speed": 0, "firepower": 0}
var alive := true
var kills := 0
var deaths := 0
## Only offline Duos installs this after local authority accepts a fatal hit.
## A stranded car delays its kill, loot and inventory wipe until rescue fails.
var defer_elimination: Callable
var shield := 0.0
var last_attacker = null
var last_hit_time := -100.0
var target = null                ## current lock (or null)
var lock_time := 0.0             ## s the current lock has been held
var _sight_lost_t := 0.0
## Unlocked bots in large fields can stagger scans. Never defer a held
## lock, a human player's controls or the line-of-sight grace timer.
var search_stride := 1
var _search_tick := 0
var shots_fired := 0
var hits_landed := 0
## FREEZE special (#23): seconds left frozen. No driving, no firing (SpecialWeapons drives it).
var stunned := 0.0
## Stable network id (NetIds): 1 = player slot, bots 2.. (GameMode); 0 = not in a match.
var net_id := 0
## 0 = free for all; 1 / 2 = team (online team deathmatch). Allies never target or damage each other.
var team := 0


## True when a and b are different combatants on the same team (never in free for all).
static func allied(a, b) -> bool:
	return a != null and b != null and a != b and is_instance_valid(a) and is_instance_valid(b) \
		and int(a.team) != 0 and int(a.team) == int(b.team)
## Per-shooter shot counter: the server's `shot_id`. Projectile net_id = NetIds.projectile_id().
var shot_seq := 0

## Fire intents. The player's are read from input; bots write them directly.
var want_mg := false
var want_rocket := false
var read_player_input := false
## Game mode hook: returns a Transform3D to respawn at. Null → respawn where we died.
var spawn_provider: Callable
var respawn_enabled := true

var _mg_cd := 0.0
var _rocket_cd := 0.0
var _rocket_side := 1.0
var _mg_side := 1.0
var _was_boosting := false
var _impact_cd := 0.0
var _dead_t := 0.0
var _prev_vel := Vector3.ZERO
var _ram_cd := 0.0
## A remote body is kinematic. Its last accepted velocity comes from car_state.
var remote_velocity := Vector3.ZERO
## Match opening allows driving but blocks all damage and weapon use.
var ceasefire := false
var _smoke: CPUParticles3D
var _fire: CPUParticles3D
var _beacon: MeshInstance3D
var _tag: Label3D
var _tag_bars := -1
var _tag_name := ""
var _clock := 0.0


func _ready() -> void:
	car = get_parent() as RigidBody3D
	name = "Combat"
	add_to_group("combatant")
	health = max_health
	car.can_sleep = false   # a parked/wrecked car must wake for respawn teleports and AI forces
	car.contact_monitor = true
	car.max_contacts_reported = 6
	car.body_entered.connect(_on_body_entered)
	_build_identity()


func _visual():
	return car.get_node_or_null("Visual")


func _build_identity() -> void:
	# Team colour. With the hero model, GameMode picks a paint variant per bot (set_meta before
	# add_child) and paints it in the bot's colour; nothing to do here but the name tag.
	# Fallback for the primitive blockout car: tint its textured panels and add a roof beacon.
	var vis = _visual()
	if not is_player and vis == null:
		for c in car.get_children():
			if c is MeshInstance3D and c.material_override is StandardMaterial3D:
				var m: StandardMaterial3D = c.material_override
				if m.albedo_texture != null:
					var dup: StandardMaterial3D = m.duplicate()
					dup.albedo_color = color
					c.material_override = dup
	if vis != null:
		_make_tag()
		_update_tag()
		return
	_beacon = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.1, 0.08, 0.22)
	_beacon.mesh = bm
	_beacon.material_override = FX.glow_mat(color.lightened(0.2), 3.0)
	_beacon.position = Vector3(0, 0.98, 0.1)
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	car.add_child.call_deferred(_beacon)
	_make_tag()
	_update_tag()


func _make_tag() -> void:
	if not is_player:
		_tag = Label3D.new()
		_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_tag.pixel_size = 0.012
		_tag.font_size = 40
		_tag.outline_size = 10
		_tag.modulate = color.lightened(0.35)
		_tag.position = Vector3(0, 2.1, 0)
		_tag.fixed_size = false
		_tag.no_depth_test = false
		if ResourceLoader.exists("res://assets/fonts/kenney_future_narrow.ttf"):
			_tag.font = load("res://assets/fonts/kenney_future_narrow.ttf")
		add_child(_tag)


func _update_tag() -> void:
	if _tag == null:
		return
	var bars := int(ceil(clampf(health / max_health, 0.0, 1.0) * 16.0))
	if bars != _tag_bars or display_name != _tag_name:
		_tag_bars = bars
		_tag_name = display_name
		_tag.text = "%s\n%s" % [display_name, "|".repeat(bars) + ".".repeat(16 - bars)]
	var recent := _clock - last_hit_time < 0.25
	_tag.modulate = Color(1, 1, 1) if recent else color.lightened(0.35)


func _physics_process(delta: float) -> void:
	_clock += delta
	_mg_cd = maxf(_mg_cd - delta, 0.0)
	_rocket_cd = maxf(_rocket_cd - delta, 0.0)
	shield = maxf(shield - delta, 0.0)
	_ram_cd = maxf(_ram_cd - delta, 0.0)

	if not alive:
		_dead_t += delta
		if respawn_enabled and _dead_t >= respawn_delay and MatchAuthority.current().may_respawn(self):
			respawn()
		_prev_vel = car.linear_velocity
		return

	var pull_special := false
	if read_player_input:
		var source: CarInput = car.input_source if car.input_source != null else car.active_input()
		var w := source.weapons(car)
		pull_special = source.is_local_human() and w.get("special", false)
		want_mg = w.get("mg", false)
		want_rocket = w.get("rocket", false)
	if stunned > 0.0 or ceasefire:
		want_mg = false
		want_rocket = false

	_impact_cd = maxf(_impact_cd - delta, 0.0)
	if car.nitro_active and not _was_boosting:
		AudioDirector.play_boost(car.global_position)
	_was_boosting = car.nitro_active
	var held = target
	_search_tick += 1
	if ceasefire or car.input_source is RemoteCarInput:
		# Network replicas use the authoritative target in fire_event.
		target = null
	elif held != null or search_stride == 1 or (_search_tick + net_id) % search_stride == 0:
		target = find_target()
	if target != null and target == held:
		lock_time += delta
	else:
		lock_time = 0.0
		_sight_lost_t = 0.0
	if want_mg and _mg_cd <= 0.0:
		_fire_mg()
	if want_rocket and _rocket_cd <= 0.0:
		fire_rocket()
	if pull_special and not ceasefire and stunned <= 0.0:
		var rack := car.get_node_or_null("Specials") as SpecialWeapons
		if rack:
			rack.fire()
	_prev_vel = car.linear_velocity
	_update_damage_fx()
	_update_tag()


## 0..1 how settled the current lock is (1 = rockets home at the full rate).
func get_mg_cooldown() -> float:
	return _mg_cd


func get_rocket_cooldown() -> float:
	return _rocket_cd


func lock_strength() -> float:
	return clampf(lock_time / maxf(lock_ready_s, 0.001), 0.0, 1.0) if target != null else 0.0


func lock_ready() -> bool:
	return target != null and lock_time >= lock_ready_s


## Best enemy inside the forward lock cone with line of sight, or null. The current lock is
## sticky: a rival must score clearly better to take it, and it survives a brief loss of sight.
## The cone itself never widens, so the server's MG re-aim and rocket checks still hold.
func find_target():
	var fwd := -car.global_transform.basis.z
	var best = null
	var best_score := INF
	var cos_cone := cos(deg_to_rad(lock_cone_deg))
	var origin := car.global_position + Vector3.UP * 0.6
	var flat_fwd := Vector3(fwd.x, 0, fwd.z).normalized()
	for c in get_tree().get_nodes_in_group("combatant"):
		if c == self or not c.alive or Combatant.allied(c, self):
			continue
		var to: Vector3 = c.car.global_position + Vector3.UP * 0.4 - origin
		var d2 := to.length_squared()
		if d2 > lock_range * lock_range or d2 < 0.25:
			continue
		var flat_to := Vector3(to.x, 0, to.z).normalized()
		var dotv := flat_fwd.dot(flat_to)
		if dotv < cos_cone:
			continue
		var score := sqrt(d2) * (2.0 - dotv)
		if not has_line_of_sight(c):
			if c != target:
				continue
			_sight_lost_t += get_physics_process_delta_time()
			if _sight_lost_t > lock_sight_grace_s:
				continue
		elif c == target:
			_sight_lost_t = 0.0
		if c == target:
			score *= LOCK_STICKY
		if score < best_score:
			best_score = score
			best = c
	return best


func has_line_of_sight(other) -> bool:
	var space := car.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP * 0.7,
		other.car.global_position + Vector3.UP * 0.5, 1)
	q.exclude = [car.get_rid(), other.car.get_rid()]
	return space.intersect_ray(q).is_empty()


## Hard cover blocks blast waves and proximity sensors. Call only after
## the cheap radius check so the cost scales with nearby drivers.
func exposed_to(origin: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(origin, car.global_position + Vector3.UP * 0.45, 1)
	ray.exclude = [car.get_rid()]
	return car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _muzzle(local: Vector3) -> Vector3:
	return car.global_transform * local


## Real muzzle marker on the hero model (MG_L/MG_R/Rocket_L/Rocket_R), or the blockout fallback.
func _muzzle_point(id: String, fallback_local: Vector3) -> Vector3:
	var vis = _visual()
	if vis != null:
		var m = vis.get_muzzle(id)
		if m != null:
			return m.global_position
	return car.global_transform * fallback_local


func _aim_dir(origin: Vector3, speed: float) -> Vector3:
	var fwd := -car.global_transform.basis.z
	if target == null:
		# No lock: straight ahead, levelled a touch so bullets don't plough into the sand.
		var f := fwd
		f.y = clampf(f.y, -0.05, 0.25)
		return f.normalized()
	var tp: Vector3 = target.car.global_position + Vector3.UP * 0.25
	var tv: Vector3 = target.car.linear_velocity
	var t := origin.distance_to(tp) / speed
	var lead := tp + tv * t
	return (lead - origin).normalized()


func _fire_mg() -> void:
	if not alive or ceasefire or stunned > 0.0:
		return
	_mg_cd = 1.0 / mg_rate
	_mg_side = -_mg_side
	var origin := _muzzle_point("MG_L" if _mg_side < 0.0 else "MG_R", Vector3(0.0, 0.58, -2.4))
	var dir := _aim_dir(origin, mg_speed)
	var spread := deg_to_rad(mg_spread_deg)
	dir = dir.rotated(Vector3.UP, MatchRng.frange(-spread, spread))
	dir = dir.rotated(car.global_transform.basis.x, MatchRng.frange(-spread, spread) * 0.5)
	var p := PROJECTILE.new()
	p.setup(PROJECTILE.KIND_MG, self, origin, dir * mg_speed + car.linear_velocity)
	p.damage = mg_damage
	p.impulse = mg_impulse
	p.life = mg_range / mg_speed
	p.tracer_color = color.lerp(Color(1.0, 0.85, 0.4), 0.6)
	tag_shot(p)
	car.get_parent().add_child(p)
	shots_fired += 1
	# Every shot for the player; every other shot for bots so 5 guns don't flood the voice pool.
	if is_player or shots_fired % 2 == 0:
		AudioDirector.play_mg(origin, car)


func fire_rocket() -> bool:
	if not alive or ceasefire or stunned > 0.0 or _rocket_cd > 0.0:
		return false
	if not car.spend_heat(rocket_heat_cost):
		return false
	_rocket_cd = rocket_cooldown
	_rocket_side = -_rocket_side
	var local := Vector3(0.75 * _rocket_side, 0.62, -1.6)
	var origin := _muzzle_point("Rocket_L" if _rocket_side < 0.0 else "Rocket_R", local)
	local = car.to_local(origin)
	var dir := _aim_dir(origin, rocket_speed)
	var p := PROJECTILE.new()
	p.setup(PROJECTILE.KIND_ROCKET, self, origin, dir * rocket_speed + car.linear_velocity * 0.5)
	p.damage = rocket_damage
	p.splash_damage = rocket_splash
	p.splash_radius = rocket_radius
	p.impulse = rocket_impulse
	p.life = 3.0
	p.target = target
	p.homing_rate = ROCKET_HOMING_FULL if lock_ready() else ROCKET_HOMING_FRESH
	tag_shot(p)
	car.get_parent().add_child(p)
	# Recoil: a rocket is a force on the shooter too.
	car.apply_central_impulse(car.global_transform.basis.z * rocket_recoil)
	FX.muzzle_flash(car, local, p.glow_color, 1.5)
	FX.burst(car.get_parent(), origin, {"amount": 8, "lifetime": 0.6, "size": 1.0, "additive": false,
		"vel_min": 1.0, "vel_max": 3.0, "radius": 0.2})
	AudioDirector.play_rocket(origin)
	get_tree().call_group("rocket_listener", "on_rocket_fired", self, p)
	return true


## Every damage source ends here (#4: one shared Hit path). The match authority decides whether
## and when it lands (local: immediately, through apply_hit).
func take_hit(info: Dictionary) -> void:
	if not alive or ceasefire or Combatant.allied(self, info.get("attacker")):
		return
	var attacker = info.get("attacker")
	if is_instance_valid(attacker) and attacker is Combatant and attacker.upgrades.firepower and info.get("weapon") != "RAM":
		# Some splash attacks reuse the hit dictionary across targets.
		info = info.duplicate()
		info["amount"] = float(info.get("amount", 0)) * (1.0 + 0.06 * attacker.upgrades.firepower)
	MatchAuthority.current().submit_hit(self, info)


func set_upgrades(armor: int, speed: int, firepower: int) -> void:
	upgrades = {"armor": armor, "speed": speed, "firepower": firepower}
	car.speed_scale = 1.0 + 0.05 * speed


## Apply a hit the authority accepted: impulse, damage, signals, death.
func apply_hit(info: Dictionary) -> void:
	if not alive:
		return
	var imp: Vector3 = info.get("impulse", Vector3.ZERO)
	if imp.length() > 0.0:
		if info.get("central", false):
			car.apply_central_impulse(imp)
			# A little spin so blasts tumble cars instead of sliding them.
			car.apply_torque_impulse(Vector3(MatchRng.frange(-1, 1), MatchRng.frange(-0.6, 0.6), MatchRng.frange(-1, 1)) * imp.length() * 0.35)
		else:
			var at: Vector3 = info.get("point", car.global_position)
			car.apply_impulse(imp, at - car.global_position)
	# Online the server applies armor and sends authoritative health.
	var amount: float = float(info.get("amount", 0.0)) * (1.0 - 0.08 * upgrades.armor)
	var attacker = info.get("attacker")
	if attacker == self:
		attacker = null
	# Exposure is environmental. Same flat penalty as the server through armor and shields.
	if info.get("weapon") == "STORM":
		amount = float(info.amount)
	elif shield > 0.0:
		amount = 0.0
	info["victim"] = self
	info["attacker"] = attacker
	if attacker != null:
		last_attacker = attacker
	last_hit_time = _clock
	if amount > 0.0:
		health -= amount
	info["amount"] = amount
	hit_taken.emit(info)
	if attacker != null and is_instance_valid(attacker):
		attacker.on_hit_dealt(info)
	if health <= 0.0:
		var weapon: String = info.get("weapon", "")
		if defer_elimination.is_valid() and defer_elimination.call(self, attacker, weapon):
			return
		_die(attacker, weapon)


## Repair pickups go through here so the name tag and death state stay consistent.
## Returns the amount actually restored (0 at full health, so the pickup is not consumed).
func heal(amount: float) -> float:
	if not alive or amount <= 0.0:
		return 0.0
	var before := health
	health = minf(max_health, health + amount)
	_update_tag()
	return health - before


func on_hit_dealt(info: Dictionary) -> void:
	hits_landed += 1
	if info.get("weapon", "") == "MG" and info.get("amount", 0.0) > 0.0:
		# Fighting pays (#8): landed MG rounds charge Heat.
		car.add_heat(car.heat_hit_gain)
	hit_dealt.emit(info)


## Project both pre-contact velocities onto the line of impact. Only pay
## for the part of closing speed this driver contributed. Equal head-ons
## split the impact. A pass across someone's doors hits a weaker flank.
## Max chassis HP is the weight class, independent of remaining health and
## salvage. Altering actual rigid-body mass would change the driving tune.
static func ram_damage(closing: float, thrust: float, alignment: float,
		attacker_hp: float, victim_hp: float) -> float:
	if closing <= RAM_MIN_SPEED or thrust < RAM_MIN_THRUST:
		return 0.0
	var share := minf(thrust / closing, 1.0)
	var weight := clampf(sqrt(attacker_hp / maxf(1.0, victim_hp)), 0.8, 1.25)
	var flank := 1.0 + 0.25 * (1.0 - absf(alignment))
	return minf(RAM_CAP, (closing - RAM_MIN_SPEED) * RAM_DMG_PER_MS * share * weight * flank)


func _on_body_entered(body: Node) -> void:
	if not alive:
		return
	if not body.is_in_group("car"):
		if _impact_cd > 0.0 or not body is StaticBody3D:
			return
		var hit_speed := AudioDirector.wall_approach(car, body, _prev_vel)
		if hit_speed > 7.0:
			_impact_cd = 0.4
			AudioDirector.play_impact(car.global_position, clampf((hit_speed - 7.0) / 25.0, 0.15, 1.0))
		return
	var other = body.get_node_or_null("Combat")
	if other == null or not other.alive or _ram_cd > 0.0 or ceasefire or other.ceasefire or allied(self, other):
		return
	var to: Vector3 = (other.car.global_position - car.global_position)
	to.y = 0.0
	to = to.normalized()
	var incoming: Vector3 = other.remote_velocity if other.car.freeze else other._prev_vel
	var closing := (_prev_vel - incoming).dot(to)
	var nose: Vector3 = -other.car.global_basis.z
	nose.y = 0.0
	var dmg := ram_damage(closing, _prev_vel.dot(to), nose.normalized().dot(to), max_health, other.max_health)
	if dmg <= 0:
		return
	_ram_cd = RAM_COOLDOWN_S
	AudioDirector.play_impact((car.global_position + other.car.global_position) * 0.5,
		clampf((closing - RAM_MIN_SPEED) / 20.0 + 0.4, 0.4, 1.0))
	FX.sparks(car.get_parent(), (car.global_position + other.car.global_position) * 0.5 + Vector3.UP * 0.4, -to)
	other.take_hit({"attacker": self, "amount": dmg, "point": other.car.global_position, "normal": -to,
		"dir": to, "impulse": Vector3.ZERO, "weapon": "RAM", "closing_speed": closing})


func _die(killer, weapon: String) -> void:
	alive = false
	health = 0.0
	deaths += 1
	_dead_t = 0.0
	car.input_enabled = false
	car.heat = 0.0   # death costs Heat and position, never a restart
	MatchAuthority.current().submit_kill(self, killer, weapon)
	var parent := car.get_parent()
	FX.explosion(parent, car.global_position, 1.8)
	AudioDirector.play_explosion(car.global_position, true)   # also shakes the camera
	car.apply_central_impulse(Vector3.UP * 7500.0 + Vector3(MatchRng.frange(-1, 1), 0, MatchRng.frange(-1, 1)) * 2500.0)
	car.apply_torque_impulse(Vector3(MatchRng.frange(-1, 1), MatchRng.frange(-0.5, 0.5), MatchRng.frange(-1, 1)).normalized() * 3800.0)
	_set_fire(true)
	_tag_visible(false)
	if car.input_source is LocalCarInput:
		car.input_source.loadout.reset()
	died.emit(self, killer, weapon)
	get_tree().call_group("explosion_listener", "on_explosion", car.global_position, 1.8, killer)


func respawn() -> void:
	var xf: Transform3D = car.global_transform
	if spawn_provider.is_valid():
		xf = spawn_provider.call(self)
	else:
		xf = Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y), xf.origin + Vector3.UP * 1.5)
	_leave_husk()
	car.global_transform = xf
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	_ram_cd = 0.0
	_search_tick = 0
	car.input_enabled = true
	health = max_health
	alive = true
	shield = spawn_shield
	last_attacker = null
	_dead_t = 0.0
	_set_fire(false)
	_tag_visible(true)
	respawned.emit(self)


## Last-resort unstick (bot watchdog): put the car back on its wheels somewhere clear without
## killing it — no husk, no score change, health kept, a short shield so it isn't farmed.
func unstick_reset() -> void:
	var xf: Transform3D
	if spawn_provider.is_valid():
		xf = spawn_provider.call(self)
	else:
		var p := car.global_position
		var inward := -Vector3(p.x, 0.0, p.z).normalized() if Vector2(p.x, p.z).length() > 1.0 else Vector3.FORWARD
		xf = Transform3D(Basis(Vector3.UP, car.global_rotation.y), p + inward * 6.0 + Vector3.UP * 1.5)
	car.global_transform = xf
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	shield = maxf(shield, 1.0)


## Full reset for a new round.
func reset_for_round(xf: Transform3D) -> void:
	if car.input_source is LocalCarInput:
		car.input_source.loadout.reset()
	car.global_transform = xf
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	_prev_vel = Vector3.ZERO
	_ram_cd = 0.0
	_search_tick = 0
	car.input_enabled = true
	car.heat = 0.0
	health = max_health
	alive = true
	kills = 0
	deaths = 0
	_mg_cd = 0.0
	_rocket_cd = 0.0
	want_mg = false
	want_rocket = false
	target = null
	lock_time = 0.0
	_sight_lost_t = 0.0
	last_hit_time = -100.0
	shield = 0.0
	last_attacker = null
	_set_fire(false)
	_tag_visible(true)


func _tag_visible(v: bool) -> void:
	if _tag:
		_tag.visible = v
	if _beacon:
		_beacon.visible = v


func _set_fire(on: bool) -> void:
	if on:
		if _fire == null:
			_fire = FX.trail("fire")
			car.add_child(_fire)
			_fire.position = Vector3(0, 0.6, -0.6)
		if _smoke == null:
			_smoke = FX.trail("smoke")
			car.add_child(_smoke)
			_smoke.position = Vector3(0, 0.9, 0)
		_fire.emitting = true
		_smoke.emitting = true
	else:
		if _fire:
			_fire.emitting = false
		if _smoke:
			_smoke.emitting = false


func _update_damage_fx() -> void:
	# Damage reads on the car itself: smoke under 45%, flames under 20%.
	var frac := health / max_health
	if frac < 0.45:
		if _smoke == null:
			_smoke = FX.trail("smoke")
			car.add_child(_smoke)
			_smoke.position = Vector3(0, 0.9, -1.2)
		_smoke.emitting = true
	elif _smoke:
		_smoke.emitting = false
	if frac < 0.2:
		if _fire == null:
			_fire = FX.trail("fire")
			car.add_child(_fire)
			_fire.position = Vector3(0, 0.6, -1.2)
		_fire.emitting = true
	elif _fire:
		_fire.emitting = false


static var _husks: Array = []

func _leave_husk() -> void:
	# Kills leave a burning wreck that stays as cover (design rule 3), capped so nodes stay bounded.
	var parent := car.get_parent()
	var husk := StaticBody3D.new()
	husk.name = "Husk"
	var xf := car.global_transform
	husk.add_child(FX.wreck_mesh())
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.85, 0.7, 4.2)
	cs.shape = sh
	husk.add_child(cs)
	parent.add_child(husk)
	# Settle the husk upright on the sand where the car died.
	var p := xf.origin
	# Arena v2 (#23): the floor may be the Crown deck, so settle on whatever is under the wreck.
	var floor_y := 0.0
	var rq := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.5, p + Vector3.DOWN * 30.0, 1)
	rq.exclude = [car.get_rid()]
	var fh := car.get_world_3d().direct_space_state.intersect_ray(rq)
	if not fh.is_empty():
		floor_y = maxf((fh.position as Vector3).y, 0.0)
	husk.global_transform = Transform3D(Basis(Vector3.UP, xf.basis.get_euler().y).rotated(Vector3.FORWARD, randf_range(-0.08, 0.08)),
		Vector3(p.x, floor_y + 0.35, p.z))
	# Settle first, then pre-warm the world-space plumes at their final position.
	var fire := FX.trail("fire")
	fire.amount = 20
	fire.position = Vector3(0, 0.4, 0)
	husk.add_child(fire)
	var smoke := FX.trail("smoke")
	smoke.position = Vector3(0, 0.8, 0)
	husk.add_child(smoke)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.light_energy = 1.6
	light.omni_range = 6.0
	light.position = Vector3(0, 1.2, 0)
	husk.add_child(light)
	_husks.append(husk)
	while _husks.size() > 6:
		var old = _husks.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	FX._free_after(husk, 25.0)


## Next shot id for a projectile this car fires (NetIds); also the server's per-shooter shot_id.
func next_shot_id() -> int:
	shot_seq += 1
	return shot_seq


## Tag a projectile / ordnance node with this shooter's next stable id.
func tag_shot(p: Object) -> void:
	var sid := next_shot_id()
	p.set("shot_id", sid)
	p.set("net_id", NetIds.projectile_id(net_id, sid))
	MatchAuthority.current().on_shot(self, p)

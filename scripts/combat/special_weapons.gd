extends Node
class_name SpecialWeapons

## Special weapons picked up from arena pads (#23), Twisted Metal style: limited ammo on top of
## the free MG and Heat rockets. A car can hold several and cycle them. Lives as a child named
## "Specials" of the car. Loadouts survive arena changes only through the Garage.

signal changed
signal fired(kind: String)
signal signature_ready

const PROJECTILE := preload("res://scripts/combat/projectile.gd")
const ORD := preload("res://scripts/combat/special_ordnance.gd")
const FX := preload("res://scripts/fx/combat_fx.gd")

const FROST := preload("res://scripts/fx/flash_freeze.gd")
const SIGNATURE := preload("res://scripts/combat/driver_signature.gd")
var signature: SIGNATURE
# Match-scoped sequence survives death. An old ack must never spend the
# next life’s charge or play a second cast on a resubscribed connection.
var cast_seq := 0
var _awaiting_until := 0
var _cast_live := false

const WEAPONS := {
	"special": {"name": "SIGNATURE", "ammo": 1, "color": Color("ffcf56"), "cd": 0.8},
	"homing": {"name": "HOMING", "ammo": 4, "color": Color(0.35, 0.65, 1.0), "cd": 0.45, "speed": 46.0},
	"napalm": {"name": "NAPALM", "ammo": 3, "color": Color(1.0, 0.38, 0.08), "cd": 0.9},
	"power": {"name": "POWER MISSILE", "ammo": 1, "color": Color(1.0, 0.86, 0.15), "cd": 1.0, "speed": 34.0},
	"mines": {"name": "MINES", "ammo": 3, "color": Color(0.95, 0.22, 0.28), "cd": 0.55},
	"freeze": {"name": "FREEZE", "ammo": 2, "color": Color(0.55, 0.95, 1.0), "cd": 1.0},
}
const ORDER := ["power", "homing", "freeze", "napalm", "mines", "special"]
# The victim owns this window. Even two different attackers cannot refresh it.
const THAW_GUARD := 4.5

var combat
var car: RigidBody3D
var ammo := {}                 ## kind -> rounds left
## Local layout only. Neither AI priority nor the wire format depends on it.
var pockets := ["", "", "", "", ""]
var current := ""
var want_fire := false
var frozen := 0.0
var freeze_guard := 0.0         ## seconds to next possible freeze, including current stun
var _server_thaw_us := 0

var _cd := 0.0
var _prev_fire := false
var _prev_next := false
var _prev_prev := false
var _ice: FROST


static func of(p_combat) -> SpecialWeapons:
	if p_combat == null or p_combat.car == null:
		return null
	var n = p_combat.car.get_node_or_null("Specials")
	if n == null:
		n = SpecialWeapons.new()
		n.combat = p_combat
		n.name = "Specials"
		p_combat.car.add_child(n)
	return n


static func is_weapon(kind: String) -> bool:
	return kind != "special" and WEAPONS.has(kind)


## Only light Homing rounds can stack two full pickups. Leave high-impact
## pads on the map for the next driver, including teammates.
static func ammo_cap(kind: String) -> int:
	return WEAPONS[kind].ammo * (2 if kind == "homing" else 1) if is_weapon(kind) else 0


static func guard_left(driver) -> float:
	var rack: SpecialWeapons = driver.car.get_node_or_null("Specials")
	return rack.freeze_guard if rack else 0.0


static func ensure_actions() -> void:
	UserSettings.ensure_actions()


func _ready() -> void:
	name = "Specials"
	changed.connect(_arrange)
	_arrange()
	FROST.prewarm()
	add_to_group("specials")
	car = get_parent() as RigidBody3D
	if combat == null:
		combat = car.get_node_or_null("Combat")
	ensure_actions()
	if combat and not combat.died.is_connected(_on_died):
		combat.died.connect(_on_died)


## The same notification covers a pickup, a last shot and an authoritative
## inventory snapshot. Empty spent pockets first, then fill in arrival order.
## A reconnect has quantities only, so ties follow snapshot insertion order.
func _arrange() -> void:
	for i in pockets.size():
		if not pockets[i].is_empty() and count(pockets[i]) == 0:
			pockets[i] = ""
	for kind in ammo:
		if is_weapon(kind) and count(kind) > 0 and not pockets.has(kind):
			var index := pockets.find("")
			if index >= 0:
				pockets[index] = kind


func equip_signature(variant: String) -> void:
	if signature and signature.variant == variant:
		return
	ammo.erase("special")
	if current == "special":
		current = held_list().front() if has_any() else ""
	signature = SIGNATURE.new(variant)
	if not combat.hit_dealt.is_connected(_on_damage):
		combat.hit_dealt.connect(_on_damage)


func _on_damage(info: Dictionary) -> void:
	if combat.alive and not MatchAuthority.current().is_networked() and signature.add_hit(info):
		_unlock()


func _unlock(receipt := true) -> void:
	if count("special") > 0:
		return
	ammo["special"] = 1
	if current.is_empty():
		current = "special"
	changed.emit()
	if receipt:
		signature.received(combat)
		if combat.is_player:
			signature_ready.emit()
			AudioDirector.play_signature_ready(car)


func collected_charge(supply: bool) -> void:
	if signature and combat.alive and not MatchAuthority.current().is_networked():
		var bonus := SIGNATURE.THRESHOLD if supply else SIGNATURE.POWER_CHARGE
		if signature.add_hit({"amount": bonus}):
			_unlock()


func awaiting_signature() -> bool:
	return _awaiting_until > Time.get_ticks_msec()


func refused_signature(seq: int) -> void:
	if seq == cast_seq + 1:
		_awaiting_until = 0


## MatchPlayer owns armor, health, shield and freeze. This row owns the
## charge, the origin of the visible warning and the phase of a cast.
## Never run local damage simulation in response to a replicated warning.
func sync_signature(row: CarcombatSignatureState, now_us: int, snapshot: bool) -> void:
	if row.cast_seq < cast_seq or not CarRoster.CARS.has(row.variant):
		return
	equip_signature(row.variant)
	signature.charge = clampf(row.charge, 0.0, SIGNATURE.THRESHOLD)
	if signature.charge >= SIGNATURE.THRESHOLD:
		_unlock(not snapshot)
	elif ammo.erase("special"):
		if current == "special":
			current = held_list().front() if has_any() else ""
		changed.emit()

	var fresh := row.cast_seq > cast_seq
	var resolved := _cast_live and not row.pending and not fresh
	cast_seq = row.cast_seq
	if fresh or snapshot or row.cast_at == 0:
		_awaiting_until = 0
	_cast_live = row.pending
	if row.cast_at == 0 or not combat.alive:
		return
	# Keep the server origin even if a late join misses the entire warning.
	signature.origin = Vector3(row.x, row.y, row.z)
	var age := maxf(0.0, (now_us - row.cast_at) / 1_000_000.0)
	# Restore an active warning for a live join, never replay an old
	# one-shot, haptic, movement bonus, impulse or hit from the snapshot.
	var left := clampf((row.resolves_at - now_us) / 1_000_000.0, 0.0, SIGNATURE.TELEGRAPH)
	if fresh or snapshot:
		_cd = maxf(_cd, WEAPONS.special.cd - age)
	if fresh and (not snapshot or (row.pending and left > 0.0)):
		signature.announce(combat, signature.origin, left)
		if not snapshot:
			if row.variant == "raider" and combat.is_player:
				car.add_heat(car.heat_max)
			fired.emit("special")
	if not snapshot and (resolved or (fresh and not row.pending)):
		signature.payoff(combat)


func get_cooldown() -> float:
	return _cd


func signature_in_range() -> bool:
	return signature != null and signature.can_use(combat)


func _on_died(_victim, _killer, _weapon) -> void:
	reset_for_round()


func cancel_signature() -> void:
	if signature:
		signature.windup = 0.0
	_awaiting_until = 0
	_cast_live = false


## Remove every special (death, new round).
func clear() -> void:
	ammo.clear()
	cancel_signature()
	if signature:
		signature.charge = 0.0
	current = ""
	changed.emit()


func reset_for_round() -> void:
	clear()
	_cd = 0.0
	want_fire = false
	freeze_guard = 0.0
	_server_thaw_us = 0
	if frozen > 0.0:
		_end_freeze()


func has_any() -> bool:
	return not ammo.is_empty()


func count(kind: String) -> int:
	return int(ammo.get(kind, 0))


## Add a pad's ammo. Returns rounds actually added (0 = already full: the pad stays armed).
func give(kind: String, amount: int = -1) -> int:
	if kind == "special" or not WEAPONS.has(kind):
		return 0
	var base: int = WEAPONS[kind].ammo
	if amount < 0:
		amount = base
	var have := count(kind)
	var add := mini(amount, ammo_cap(kind) - have)
	if add <= 0:
		return 0
	ammo[kind] = have + add
	if current == "" or not ammo.has(current):
		current = kind
	elif kind == "power":
		current = kind     # the big one goes straight to the trigger
	changed.emit()
	return add


func select(kind: String) -> bool:
	if not ammo.has(kind):
		return false
	current = kind
	changed.emit()
	return true


func cycle(dir: int = 1) -> void:
	if ammo.is_empty():
		return
	var held: Array = []
	for k in ORDER:
		if ammo.has(k):
			held.append(k)
	var i := held.find(current)
	current = held[(i + dir + held.size()) % held.size()] if i >= 0 else held[0]
	changed.emit()
	AudioDirector.play_selector(car, "rack_" + current)


func held_list() -> Array:
	var out: Array = []
	for k in ORDER:
		if ammo.has(k):
			out.append(k)
	return out


func _physics_process(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)
	freeze_guard = maxf(freeze_guard - delta, 0.0)
	if frozen > 0.0:
		frozen -= delta
		combat.stunned = maxf(frozen, 0.0)
		car.input_enabled = false
		# Frozen solid: bleed off speed fast and kill the spin.
		car.linear_velocity = car.linear_velocity.lerp(Vector3(0.0, car.linear_velocity.y, 0.0), clampf(delta * 6.0, 0.0, 1.0))
		car.angular_velocity = car.angular_velocity.lerp(Vector3.ZERO, clampf(delta * 6.0, 0.0, 1.0))
		if _ice:
			_ice.advance(delta, frozen)
		if frozen <= 0.0:
			_end_freeze()
	if combat == null or not combat.alive:
		return
	if signature and signature.windup > 0.0:
		signature.advance(combat, delta)
	# Combatant samples both local triggers in one pass. Preserve
	# the original held-frame protocol for remote and scripted input sources.
	if combat.read_player_input and car.input_source != null and not car.input_source.is_local_human():
		var src: CarInput = car.input_source
		var w: Dictionary = src.weapons(car)
		var f: bool = w.get("special", false)
		var n: bool = w.get("special_next", false)
		var p: bool = w.get("special_prev", false)
		if n and not _prev_next:
			cycle(1)
		if p and not _prev_prev:
			cycle(-1)
		want_fire = f and not _prev_fire
		_prev_fire = f
		_prev_next = n
		_prev_prev = p
	if want_fire:
		want_fire = false
		fire()


## Fire the selected special. Returns true when something left the car.
func fire() -> bool:
	if combat == null or not combat.alive or combat.ceasefire or frozen > 0.0 or _cd > 0.0 or current == "" or count(current) <= 0:
		return false
	if awaiting_signature():
		return false
	var kind := current
	var ok := false
	match kind:
		"special":
			if MatchAuthority.current().is_networked():
				if not signature or _cast_live or not MatchAuthority.current().request_signature(combat, cast_seq + 1):
					return false
				# The request carries no variant, target, position or effect.
				# Nothing is spent until the server broadcasts the new sequence.
				_awaiting_until = Time.get_ticks_msec() + 1200
				return true
			ok = signature != null and signature.activate(combat)
		"homing":
			ok = _fire_missile(kind, 12.0, 14.0, 5.5, 7000.0)
		"power":
			ok = _fire_missile(kind, 42.0, 30.0, 9.0, 21000.0)
			if ok:
				car.apply_central_impulse(car.global_transform.basis.z * 4200.0)
		"napalm":
			ok = _fire_napalm()
		"mines":
			ok = _drop_mine()
		"freeze":
			ok = _fire_freeze()
	if not ok:
		return false
	_cd = WEAPONS[kind].cd
	ammo[kind] = count(kind) - 1
	if ammo[kind] <= 0:
		ammo.erase(kind)
		var held := held_list()
		current = held[0] if held.size() > 0 else ""
	fired.emit(kind)
	changed.emit()
	return true


## Best enemy for a special: the current lock, else the nearest visible enemy in a wide cone.
func pick_target(cone_deg: float = 60.0, max_d: float = 120.0):
	if is_instance_valid(combat.target) and combat.target.alive and not Combatant.allied(combat, combat.target):
		return combat.target
	var fwd := -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var best = null
	var best_d := max_d
	for c in get_tree().get_nodes_in_group("combatant"):
		if c == combat or not c.alive or Combatant.allied(c, combat):
			continue
		var to: Vector3 = c.car.global_position - car.global_position
		var d := to.length()
		to.y = 0.0
		if d > best_d or fwd.dot(to.normalized()) < cos(deg_to_rad(cone_deg)):
			continue
		if not combat.has_line_of_sight(c):
			continue
		best_d = d
		best = c
	return best


func _muzzle() -> Vector3:
	return car.global_transform * Vector3(0.0, 0.9, -2.4)


## Match the replicated cosmetic shot to the local missile. Damage and impulse
## stay with the firing client and MatchAuthority.
static func dress_missile(p, kind: String) -> void:
	var power := kind == "power"
	p.glow_color = WEAPONS[kind].color
	p.body_scale = 2.3 if power else 1.0
	p.fx_scale = 2.2 if power else 0.9
	p.homing_rate = 0.8 if power else 3.4
	p.life = 5.0 if power else 4.0
	p.weapon_name = kind.to_upper()


func _fire_missile(kind: String, dmg: float, splash: float, radius: float, impulse: float) -> bool:
	var speed: float = WEAPONS[kind].speed
	var tgt = pick_target()
	var origin := _muzzle()
	var dir := -car.global_transform.basis.z
	dir.y = clampf(dir.y, -0.05, 0.2)
	if tgt != null:
		dir = (dir * 0.6 + (tgt.car.global_position + Vector3.UP * 0.4 - origin).normalized() * 0.4).normalized()
	var p := PROJECTILE.new()
	p.setup(PROJECTILE.KIND_ROCKET, combat, origin, dir.normalized() * speed + car.linear_velocity * 0.5)
	p.damage = dmg
	p.splash_damage = splash
	p.splash_radius = radius
	p.impulse = impulse
	p.target = tgt
	dress_missile(p, kind)
	if combat != null:
		combat.tag_shot(p)
	car.get_parent().add_child(p)
	FX.muzzle_flash(car, car.to_local(origin), p.glow_color, 1.5)
	if kind == "homing":
		AudioDirector.play_sfx("homing_launch", origin)
	else:
		AudioDirector.play_rocket(origin)
		AudioDirector.play_sfx("power_launch", origin, 3.0)
	get_tree().call_group("rocket_listener", "on_rocket_fired", combat, p)
	return true


## Predict a short crossing without homing. Lead is bounded: a hard turn,
## boost or jump after release still works, and manual fire seals a lane.
static func napalm_velocity(to: Vector3, motion: Vector3) -> Vector3:
	var lead := 0.0
	var v2 := ORD.NAPALM_SPEED * ORD.NAPALM_SPEED
	var g := ORD.NAPALM_GRAVITY
	var dir := Vector3.FORWARD
	for i in 4:
		var aim := (to + motion * lead).limit_length(ORD.NAPALM_RANGE)
		var flat := Vector2(aim.x, aim.z).length()
		if flat < 0.01:
			break
		var disc := v2 * v2 - g * (g * flat * flat + 2.0 * aim.y * v2)
		aim.y = (v2 - sqrt(maxf(0.0, disc))) / g
		dir = aim.normalized()
		lead = minf(1.15, aim.length() / ORD.NAPALM_SPEED)
	return dir * ORD.NAPALM_SPEED


func _fire_napalm() -> bool:
	var origin := car.global_transform * Vector3(0.0, 1.4, -1.6)
	var tgt = pick_target(40.0, ORD.NAPALM_RANGE)
	var fwd := -car.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var vel := napalm_velocity(fwd * 41.0 - Vector3.UP * 2.0, Vector3.ZERO)
	if tgt != null:
		vel = napalm_velocity(tgt.car.global_position - origin, tgt.car.linear_velocity)
	var o := ORD.spawn(ORD.NAPALM, combat, origin, vel)
	car.get_parent().add_child(o)
	AudioDirector.play_sfx("napalm_launch", origin, 0.0)
	return true


func _drop_mine() -> bool:
	var back := car.global_transform * Vector3(0.0, 0.5, 3.0)
	var q := PhysicsRayQueryParameters3D.create(back + Vector3.UP * 1.0, back + Vector3.DOWN * 20.0, 1)
	q.exclude = [car.get_rid()]
	var h := car.get_world_3d().direct_space_state.intersect_ray(q)
	var p: Vector3 = (h.position as Vector3) if not h.is_empty() else Vector3(back.x, 0.0, back.z)
	# Online the mine's ground contact is its reported origin. Don't spend
	# ammo or spawn a ghost while clearing a roof (rules::MUZZLE_SLACK_M).
	if MatchAuthority.current().is_networked() and (h.is_empty() or car.global_position.distance_to(p) > 8.0):
		return false
	var o := ORD.spawn(ORD.MINE, combat, p, Vector3.ZERO)
	car.get_parent().add_child(o)
	AudioDirector.play_sfx("mine_drop", p, -2.0)
	return true


func _fire_freeze() -> bool:
	var tgt = pick_target(45.0, 90.0)
	var origin := _muzzle()
	var dir := -car.global_transform.basis.z
	if tgt != null:
		dir = (tgt.car.global_position + Vector3.UP * 0.4 - origin).normalized()
	var o := ORD.spawn(ORD.FREEZE, combat, origin, dir * ORD.FREEZE_SPEED + car.linear_velocity * 0.3, tgt)
	car.get_parent().add_child(o)
	AudioDirector.play_sfx("freeze_fire", origin, 0.0)
	return true


## Local bolts and Whiteout share one lockout. An immune hit still does
## normal damage but buys neither an extra stun nor extra protection.
func apply_freeze(secs: float) -> bool:
	if combat == null or not combat.alive or combat.ceasefire or combat.shield > 0.0:
		return false
	if secs <= 0.0 or freeze_guard > 0.0:
		return false
	_show_freeze(minf(ORD.FREEZE_SECONDS, secs))
	freeze_guard = frozen + THAW_GUARD
	return true


## Server time is absolute. Repeated match_player updates for ammo, damage
## or score cannot restart either timer. A late join may see only recovery.
func sync_freeze(thaw_us: int, now_us: int) -> void:
	if thaw_us == 0:
		_server_thaw_us = 0
		freeze_guard = 0.0
		if frozen > 0.0:
			_end_freeze()
		return
	if thaw_us < _server_thaw_us:
		return
	var remaining := minf((thaw_us - now_us) / 1_000_000.0, ORD.FREEZE_SECONDS)
	if thaw_us == _server_thaw_us:
		remaining = minf(remaining, freeze_guard - THAW_GUARD)
	_server_thaw_us = thaw_us
	freeze_guard = maxf(0.0, remaining + THAW_GUARD)
	if remaining > 0.0 and combat.alive and not combat.ceasefire:
		_show_freeze(remaining)
	elif frozen > 0.0:
		_end_freeze()


func _show_freeze(secs: float) -> void:
	if secs <= 0.0:
		return
	frozen = secs
	combat.stunned = frozen
	car.input_enabled = false
	if _ice == null:
		_ice = FROST.new()
		car.add_child(_ice)


func _end_freeze() -> void:
	frozen = 0.0
	if combat:
		combat.stunned = 0.0
		if combat.alive:
			car.input_enabled = true
	if _ice:
		if combat.alive:
			AudioDirector.play_sfx("thaw", car.global_position)
		_ice.shatter()
		_ice = null

extends Node3D
class_name Destructible

## A map landmark you can blow up (V8 / TM style: the break changes the arena or hurts whoever is
## next to it). The map builds an `intact` subtree (with colliders) and optionally a `wreck`
## subtree that replaces it when broken. Rockets and specials damage it through the
## "explosion_listener" group (1 hit per explosion, 3 for big ones); MG rounds chip it through the
## projectile hook (bodies carry meta "destructible"). The breaker gets credit for blast damage.
## Online (step 8) the server owns the state: with `net_driven` set, hits are only requested
## (net_hit -> hit_object) and OnlineMode applies the map_object rows (break_now / restore).

signal broken(by)
signal restored
signal net_hit(amount: float, by)

var net_driven := false
var net_key := ""

var max_hp := 3.0
var hp := 3.0
var catch_radius := 5.0          ## explosions this close to `centre()` count as hits
var centre_h := 2.0              ## height of the hit centre above the node origin
var blast_radius := 10.0
var blast_damage := 35.0
var blast_impulse := 9000.0
var respawn_s := 30.0            ## <= 0: stays broken for the match
var weapon_name := "Landmark"
var intact: Node3D
var wreck: Node3D                ## kept out of the tree until the break
var on_break: Callable           ## optional (by) -> void, runs after the blast
var on_restore: Callable         ## optional () -> void
var is_broken := false
var _restore_at := -1.0
var _clock := 0.0
var _shake := 0.0
var _direct_frame := -1


func _ready() -> void:
	add_to_group("explosion_listener")
	add_to_group("map_destructible")
	add_to_group("map_hazard")
	hp = max_hp
	if intact != null:
		_tag(intact)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# Whichever subtree is not in the scene is ours to free.
		if wreck != null and is_instance_valid(wreck) and not wreck.is_inside_tree():
			wreck.free()
		if intact != null and is_instance_valid(intact) and not intact.is_inside_tree():
			intact.free()


func _tag(n: Node) -> void:
	if n is CollisionObject3D:
		n.set_meta("destructible", self)
	for c in n.get_children():
		_tag(c)


func centre() -> Vector3:
	return global_position + Vector3(0.0, centre_h, 0.0)


func on_explosion(pos: Vector3, fx_scale: float, shooter) -> void:
	if is_broken or _direct_frame == Engine.get_physics_frames():
		return
	if pos.distance_to(centre()) <= catch_radius + 2.0 * fx_scale:
		hit(3.0 if fx_scale > 1.5 else 1.0, shooter)


## Damage it by `amount` (1 = one rocket). Returns true when this hit broke it.
func hit(amount: float, by = null, direct := false) -> bool:
	if is_broken:
		return false
	if net_driven:
		net_hit.emit(amount, by)
		_shake = 0.35
		return false
	if direct:
		_direct_frame = Engine.get_physics_frames()
	hp -= amount
	_shake = 0.35
	if hp <= 0.0:
		break_now(by)
		return true
	return false


func break_now(by = null) -> void:
	if is_broken:
		return
	is_broken = true
	hp = 0.0
	var p := centre()
	if intact != null and intact.is_inside_tree():
		remove_child(intact)
	if wreck != null and not wreck.is_inside_tree():
		add_child(wreck)
	var parent := get_parent()
	CombatFX.explosion(parent, p, 2.2)
	AudioDirector.play_explosion(p, true)
	if by != null and not is_instance_valid(by):
		by = null
	for c in ArenaKit.combatants_near(get_tree(), p, blast_radius):
		var q: Vector3 = c.car.global_position
		var fall := clampf(1.0 - q.distance_to(p) / blast_radius, 0.0, 1.0)
		var push := q - p
		push.y = 0.0
		push = (push.normalized() if push.length() > 0.05 else Vector3.FORWARD) + Vector3.UP * 0.7
		c.take_hit({"attacker": by, "amount": blast_damage * maxf(fall, 0.35), "point": p,
			"normal": Vector3.UP, "dir": push.normalized(), "impulse": push.normalized() * blast_impulse * maxf(fall, 0.3),
			"weapon": weapon_name, "central": true, "env_key": net_key})
	if on_break.is_valid():
		on_break.call(by)
	if respawn_s > 0.0:
		_restore_at = _clock + respawn_s
	broken.emit(by)


func restore() -> void:
	if not is_broken:
		return
	is_broken = false
	hp = max_hp
	_restore_at = -1.0
	if wreck != null and wreck.is_inside_tree():
		remove_child(wreck)
	if intact != null and not intact.is_inside_tree():
		add_child(intact)
		intact.scale = Vector3.ONE
	if on_restore.is_valid():
		on_restore.call()
	restored.emit()


func _physics_process(delta: float) -> void:
	_clock += delta
	if _restore_at > 0.0 and _clock >= _restore_at and not net_driven:
		# Do not rebuild on top of a car.
		if ArenaKit.combatants_near(get_tree(), global_position, catch_radius + 2.0, true).is_empty():
			restore()
	if _shake > 0.0 and intact != null and intact.is_inside_tree():
		_shake = maxf(_shake - delta, 0.0)
		var k := sin(_clock * 70.0) * _shake * 0.12
		intact.rotation = Vector3(k, 0.0, -k)
		if _shake == 0.0:
			intact.rotation = Vector3.ZERO

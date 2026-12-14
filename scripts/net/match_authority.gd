extends RefCounted
class_name MatchAuthority

## Who decides the match (multiplayer plan step 2). Gameplay code proposes; the authority decides:
##   hits     Combatant.take_hit()    -> submit_hit()    -> victim.apply_hit()
##   pickups  PickupField._collect()  -> submit_pickup() -> field.apply_pickup()
##   score    Combatant._die()        -> submit_kill()   -> killer.kills += 1
## The base class IS the local (offline) authority: it applies everything at once, which is
## exactly the pre-refactor behaviour. A network authority overrides these to send reducer
## calls and applies results when the server's rows come back (server/README.md).

static var _current: MatchAuthority = null


static func current() -> MatchAuthority:
	if _current == null:
		_current = MatchAuthority.new()
	return _current


## Install an authority for the next match (null = back to local).
static func install(a: MatchAuthority) -> void:
	_current = a


func is_networked() -> bool:
	return false


## A weapon / ram / blast says `victim` was hit. Local: applied immediately.
func submit_hit(victim, info: Dictionary) -> void:
	victim.apply_hit(info)


## `car` drove over pad slot `slot` of `field`. Local: collected immediately.
func submit_pickup(field, slot: Dictionary, car) -> void:
	field.apply_pickup(slot, car)


## `victim` died; credit `killer` (may be null for self / world kills).
func submit_kill(victim, killer, _weapon: String) -> void:
	if killer != null and is_instance_valid(killer) and killer != victim:
		killer.kills += 1


## `shooter` just tagged projectile/ordnance `p` (before it enters the tree). Local: nothing to
## do. Online: the local player's shots are announced with fire_weapon.
func on_shot(_shooter, _p) -> void:
	pass


## May this combatant respawn now? Local: yes once its timer ran out. Online: when the server
## says so (match_player.respawn_at / car_state.spawn_seq).
func may_respawn(_who) -> bool:
	return true


## Heatball is a local playlist. Online scoring requires a server-owned ball.
func submit_goal(match_mode, team: int) -> void:
	if not is_networked():
		match_mode.apply_goal(team)


func collect_salvage(field, id: int, c) -> void:
	if not is_networked():
		field.apply_collection(id, c)


func buy_upgrade(field, c, stat: String) -> void:
	if not is_networked():
		field.apply_purchase(c, stat)


## Offline casts run in SpecialWeapons. Only the owning
## network session can submit an intent for a replicated charge.
func request_signature(_driver, _seq: int) -> bool:
	return false

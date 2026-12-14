extends MatchAuthority
class_name NetworkAuthority

## Online authority (server/README.md client contract). The SpacetimeDB module decides hits,
## damage, kills, score, pickups and respawns; this client only proposes:
##   own signature -> activate_signature (match and next sequence only)
##   own shots   -> fire_weapon (MG rounds grouped into ~0.95 s bursts, one shot_id each)
##   own hits    -> report_hit(shot_id, victim_mp, damage) — only the shooter reports
##   own rams    -> report_ram(victim_mp, closing_speed)
##   own pickups -> claim_pickup(pad_id)
## Nothing is applied locally: health, kills, ammo and pads come back as rows (OnlineMode).

## One global authority routes proposals to the seat that owns them. A second
## instance keeps burst IDs, pad throttling and refused shots independent.
var guest: NetworkAuthority
var session: NetSession
var local = null          ## the local player's Combatant
var _shot_weapon := {}    ## shot_id -> server weapon id, for shots this client announced
var _mg_burst_id := 0
var _mg_burst_t := -10.0
var _claim_t := {}        ## pad_id -> last claim time (s), so a car parked on a pad spams nothing


func _init(p_session: NetSession, p_local) -> void:
	session = p_session
	local = p_local
	session.fire_refused.connect(_discard_shot)


# A shot racing an authoritative freeze, KO or cooldown can still be in
# flight when the refusal returns. Don't report damage for a nonexistent shot.
func _discard_shot(id: int, _weapon: String) -> void:
	_shot_weapon.erase(id)
	if id == _mg_burst_id:
		_mg_burst_id = 0


func is_networked() -> bool:
	return true


func request_signature(driver, seq: int) -> bool:
	if session.resyncing or session._leaving:
		return false
	if guest and driver == guest.local:
		return guest.request_signature(driver, seq)
	if not local or driver != local or not session.match_id or not session.mp_id:
		return false
	session.activate_signature(seq)
	return true


func submit_hit(victim, info: Dictionary) -> void:
	if session.resyncing or session._leaving:
		return
	var env := str(info.get("env_key", ""))
	if guest and (victim if env != "" else info.get("attacker")) == guest.local:
		guest.submit_hit(victim, info)
		return
	if env != "":
		# Landmark blast / hazard: each car reports only its own damage; the server checks the
		# object is dangerous right now and credits whoever set it off.
		if victim == local and session.match_id != 0 and float(info.get("amount", 0.0)) > 0.0:
			session.report_env_damage(env, float(info.get("amount", 0.0)))
		return
	if local == null or info.get("attacker") != local or victim == local or victim.net_id <= 0:
		return   # someone else's projectile (cosmetic here) or a hit on us: the server decides
	var amount: float = info.get("amount", 0.0)
	if amount <= 0.0 or session.match_id == 0:
		return
	if str(info.get("weapon", "")) == "RAM":
		session.report_ram(victim.net_id, info.closing_speed)
		return
	var sid := int(info.get("shot_id", 0))
	if _shot_weapon.has(sid):
		session.report_hit(sid, victim.net_id, amount)


func submit_pickup(_field, slot: Dictionary, car) -> void:
	if session.resyncing or session._leaving:
		return
	if guest and car == guest.local.car:
		guest.submit_pickup(_field, slot, car)
		return
	if local == null or car != local.car or session.match_id == 0:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_claim_t.get(slot.id, -10.0)) < 0.5:
		return
	_claim_t[slot.id] = now
	# At boost speed the last 20 Hz pose can still be three metres before
	# contact. A rejected claim can't be retried in the middle of a jump.
	if car.linear_velocity.length_squared() > 18.0 * 18.0:
		session.claim_on_next_pose(slot.id)
	else:
		session.claim_pickup(slot.id)


func submit_kill(_victim, _killer, _weapon: String) -> void:
	pass   # kill_event / match_player rows carry the score


func may_respawn(_who) -> bool:
	return false   # the server respawns (car_state.spawn_seq)


func on_shot(shooter, p) -> void:
	if session.resyncing or session._leaving:
		return
	if guest and shooter == guest.local:
		guest.on_shot(shooter, p)
		return
	if local == null or shooter != local or session.match_id == 0:
		return
	var w := weapon_of(p)
	if w == "":
		return
	var sid := int(p.shot_id)
	if w == "mg":
		var now := Time.get_ticks_msec() / 1000.0
		if _mg_burst_id > 0 and now - _mg_burst_t < 0.95:
			p.shot_id = _mg_burst_id   # same burst: same server shot, hits share its damage cap
			return
		_mg_burst_id = sid
		_mg_burst_t = now
	_shot_weapon[sid] = w
	var vel: Vector3 = p.velocity
	var dir: Vector3 = vel.normalized() if vel.length() > 0.1 else -shooter.car.global_transform.basis.z
	var tgt = p.get("target")
	var tgt_id := 0
	if tgt != null and is_instance_valid(tgt) and tgt.get("net_id") != null:
		tgt_id = int(tgt.net_id)
	session.fire(sid, w, p.position, dir, tgt_id)


## Server weapon id (server/carcombat/src/rules.rs) for a projectile or ordnance node.
static func weapon_of(p) -> String:
	if p is SpecialOrdnance:
		match p.kind:
			SpecialOrdnance.NAPALM:
				return "napalm"
			SpecialOrdnance.MINE:
				return "mines"
			SpecialOrdnance.FREEZE:
				return "freeze"
		return ""   # fire pools burn under no shot of their own (see OnlineMode notes)
	if p.kind == 0:
		return "mg"
	match str(p.weapon_name):
		"HOMING":
			return "homing"
		"POWER":
			return "power"
	return "rocket"

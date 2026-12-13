extends DeathmatchMode
## A two-car bout. An ordinary KO wins at match point, with actual enemy
## armor damage breaking clock ties. A dead heat awards neither driver a win.
const NIGHT := preload("res://scripts/game/night_shift.gd")
var damage := {}
var job: Dictionary
var reply_time := 0.0
var _owned_wrap := false


func _ready() -> void:
	job = NIGHT.CASES[options.variant]
	_owned_wrap = CarRoster.PASS.has_wrap(options.variant)
	options.player_name = CarRoster.info(options.variant).driver
	super._ready()


func _spawn_bot(model: Dictionary, i: int) -> void:
	super._spawn_bot(NIGHT.rival(job.rival, model), i)
	var rival: Combatant = bots.back()
	CarRoster.equip_signature(rival, job.rival)
	var visual = rival.car.get_node_or_null("Visual")
	if visual and visual.has_method("set_night"):
		visual.set_night(true)


func start_round() -> void:
	damage.clear()
	reply_time = 0
	super.start_round()
	if round_index > 1 and not _owned_wrap and CarRoster.PASS.has_wrap(options.variant):
		# Show a first win on the immediate rematch. Replaying a chapter
		# must never overwrite a later Garage choice with a legacy wrap.
		_owned_wrap = true
		var visual := player.car.get_node_or_null("Visual") as CarVisual
		if visual and not visual.pearl and CarRoster.use_night(options.variant):
			visual.set_night(true)
	for c in combatants:
		_equip(c)


func _equip(c: Combatant) -> void:
	# Every life gets one hometown pickup. Respect the driver's selection.
	var id: String = options.variant if c == player else job.rival
	SpecialWeapons.of(c).give(NIGHT.CASES[id].gift, 1)


func _on_respawned(who) -> void:
	super._on_respawned(who)
	if state == PLAYING:
		_equip(who)
		reply_time = 3.0


func _on_hit(info: Dictionary, victim) -> void:
	var source = info.get("attacker")
	if state == PLAYING and source != victim and source in combatants:
		var dealt := maxf(0.0, float(info.get("amount", 0)) + minf(0, victim.health))
		damage[source.net_id] = damage.get(source.net_id, 0.0) + dealt
	super._on_hit(info, victim)


func damage_score(c) -> int:
	return roundi(damage.get(c.net_id, 0.0))


func _ranks_before(a, b) -> bool:
	if a.kills == b.kills:
		return damage_score(a) > damage_score(b)
	return a.kills > b.kills


func _step_clock(delta: float) -> void:
	super._step_clock(delta)
	reply_time = maxf(0, reply_time - delta)


func _end_round() -> void:
	super._end_round()
	if not _ranks_before(winner, bots[0] if winner == player else player):
		winner = null
	for c in combatants:
		c.ceasefire = true
		c.respawn_enabled = false

extends RefCounted

## The marker and the podium use the same ordering offline and on the network.
## Keep the authoritative row snapshot separate from Combatant's cosmetic death
## animation. A kill event and its MatchPlayer update may arrive in either order.
var _scores: Dictionary[int, int] = {}
var _rows := {}


func observe(row) -> void:
	_rows[row.id] = row


func forget(id: int) -> void:
	_rows.erase(id)


func score_for(c) -> int:
	var row = _rows.get(c.net_id)
	return int(row.score) if row else int(_scores.get(c.net_id, 0))


func deaths_for(c) -> int:
	var row = _rows.get(c.net_id)
	return int(row.deaths) if row else c.deaths


func ranks_before(a, b) -> bool:
	if score_for(a) != score_for(b):
		return score_for(a) > score_for(b)
	if deaths_for(a) != deaths_for(b):
		return deaths_for(a) < deaths_for(b)
	return a.net_id < b.net_id


## The last elimination signal fires after alive goes false. Include that driver
## once to evaluate the mark just before the KO, even for chained explosions.
func marked(drivers: Array, victim = null):
	var best := 0
	var leader = null
	for c in drivers:
		var row = _rows.get(c.net_id)
		var alive: bool = row.alive if row else c.alive
		if not alive and c != victim:
			continue
		var points := score_for(c)
		if points > best or (points == best and leader != null and c.net_id < leader.net_id):
			best = points
			leader = c
	return leader


## Only called for local matches. Server scoring is in rules.rs.
func award(drivers: Array, killer, victim) -> void:
	if not is_instance_valid(killer) or killer == victim:
		return
	var value := 3 if marked(drivers, victim) == victim else 1
	_scores[killer.net_id] = score_for(killer) + value

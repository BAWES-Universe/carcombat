extends GameMode

## One living driver carries the gold crown. Catch that car for three points.
const BOARD := preload("res://scripts/game/bounty_board.gd")
var bounty := BOARD.new()


func mode_id() -> String:
	return "bounty"


func start_round() -> void:
	bounty = BOARD.new()
	super.start_round()


func score_for(c) -> int:
	return bounty.score_for(c)


func _ranks_before(a, b) -> bool:
	return bounty.ranks_before(a, b)


func _on_kill_scored(victim, killer, _weapon: String) -> void:
	if state != PLAYING:
		return
	bounty.award(combatants, killer, victim)
	if is_instance_valid(killer) and score_for(killer) >= kill_target:
		_end_round()

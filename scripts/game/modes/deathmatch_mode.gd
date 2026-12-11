extends GameMode
class_name DeathmatchMode

## Free-for-all deathmatch: first to `kill_target` kills, or the most kills when the clock runs
## out (fewest deaths breaks a tie). Same rules as the server's `deathmatch` ModeRules.

func mode_id() -> String:
	return "deathmatch"


func _ranks_before(a, b) -> bool:
	if a.kills != b.kills:
		return a.kills > b.kills
	return a.deaths < b.deaths


func _on_kill_scored(_victim, killer, _weapon: String) -> void:
	if state == PLAYING and killer != null and killer.kills >= kill_target:
		_end_round()

extends RefCounted
## Local, cosmetic progression only. Network identities and server XP stay independent.
const FILE := "user://driver_pass.cfg"
static var save_path := FILE
const TIER := 150
const CUP := [
	{
		"map": "shuwaikh",
		"mode": "deathmatch",
		"kill_target": 5,
		"round_time": 100.0,
		"place": "SHUWAIKH PORT",
		"event": "BREAKOUT",
		"brief": "Take the first five wrecks. Clear the quay before the storm hits."
	},
	{
		"map": "souq",
		"mode": "bounty",
		"kill_target": 7,
		"round_time": 115.0,
		"place": "SOUQ AFTER DARK",
		"event": "THE COURIER",
		"brief": "The leader has the last boarding pass. Hunt the crown for triple points."
	},
	{
		"map": "safat",
		"mode": "royale",
		"place": "SAFAT AIRFIELD",
		"event": "LAST FLIGHT",
		"brief": "The runway is closing. Stay inside the sand wall and be the last car running."
	}
]
const TROPHY := 20
const RANKS := ["ROOKIE", "PEARL DIVER", "PILOT", "FALCON", "NIGHT RUNNER", "STORM CHASER", "CHAMPION"]
static var _record: ConfigFile


static func book() -> ConfigFile:
	if _record == null:
		_record = ConfigFile.new()
		_record.load(save_path)
	return _record


static func value(key: String) -> int:
	return clampi(int(book().get_value("career", key, 0)), 0, 9999999)


static func rank() -> int:
	return 1 + int(value("xp") / TIER)


static func title() -> String:
	return RANKS[mini(rank() - 1, RANKS.size() - 1)]


static func stage(id: int, points := 0, variant := "") -> Dictionary:
	var options: Dictionary = CUP[id].duplicate()
	options.merge({"tour": id, "points": points, "autostart": true, "career": true})
	if variant != "":
		options.variant = variant
	return options


static func points_for(placement: int) -> int:
	return [10, 8, 6, 4, 2, 1][clampi(placement - 1, 0, 5)]


static func goal() -> String:
	return ["SCORE 2 KNOCKOUTS", "FINISH ON THE PODIUM", "WIN A ROUND"][value("contracts") % 3]


static func settle(placement: int, kills: int, won: bool, opts: Dictionary, commit: bool) -> Dictionary:
	var tour := int(opts.get("tour", -1)) if opts.get("tour") is int else -1
	var points := int(opts.get("points", 0)) + points_for(placement)
	var cup := tour == 2 and points >= TROPHY
	var goal_id := value("contracts") % 3
	var award: bool = [kills >= 2, placement <= 3, won][goal_id]
	var gain := 75 + mini(5, kills) * 10 + (75 if won else 0) + (40 if award else 0) + (100 if cup else 0)
	var receipt := {
		"before": value("xp"),
		"gain": gain,
		"goal": goal(),
		"award": award,
		"cup": cup,
		"tour": tour,
		"points": points,
		"place": placement,
		"saved": false
	}
	if commit:
		for pair in [["xp", gain], ["finishes", 1], ["wins", int(won)], ["contracts", int(award)], ["cups", int(cup)]]:
			book().set_value("career", pair[0], value(pair[0]) + pair[1])
		if tour == 2:
			book().set_value("career", "personal_best", maxi(points, value("personal_best")))
		receipt.saved = book().save(save_path) == OK
	return receipt

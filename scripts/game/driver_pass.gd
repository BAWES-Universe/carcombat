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


## Write beside the destination first. An interrupted save never truncates
## the previous profile, and Steam Auto-Cloud only watches the final name.
static func save() -> Error:
	var pending := save_path + ".pending"
	var err := book().save(pending)
	if err == OK:
		err = DirAccess.rename_absolute(pending, save_path)
	if err != OK and FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	return err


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


static func settle(placement: int, kills: int, won: bool, opts: Dictionary, commit: bool, result := {}) -> Dictionary:
	var tour := int(opts.get("tour", -1)) if opts.get("tour") is int else -1
	var points := int(opts.get("points", 0)) + points_for(placement)
	var cup := tour == 2 and points >= TROPHY
	var goal_id := value("contracts") % 3
	var award: bool = [kills >= 2, placement <= 3, won][goal_id]
	var gain := 75 + mini(5, kills) * 10 + (75 if won else 0) + (40 if award else 0) + (100 if cup else 0)
	var pearl_run := bool(result.get("pearl_run", false)) and value("pearl_run") == 0
	if pearl_run:
		gain += 100
	var id := str(opts.get("variant", ""))
	var duel := bool(opts.get("night_duel", false))
	var receipt := {
		"duel": duel, "variant": id, "chapter": "", "wrap": false, "pearl_run": pearl_run,
		"clean": false, "personal_best": false, "ms": int(result.get("ms", 0)),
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
		if pearl_run:
			book().set_value("career", "pearl_run", 1)
		if (duel or tour >= 0) and id in CarRoster.ORDER:
			book().set_value("career", "last_driver", CarRoster.ORDER.find(id))
			_save_chapter(id, receipt, won, result)
		for pair in [["xp", gain], ["finishes", 1], ["wins", int(won)], ["contracts", int(award)], ["cups", int(cup)]]:
			book().set_value("career", pair[0], value(pair[0]) + pair[1])
		if tour == 2:
			book().set_value("career", "personal_best", maxi(points, value("personal_best")))
		receipt.saved = save() == OK
	return receipt


## One line in the book per local driver. Old profiles keep their rank, cups,
## settings and Pearl paint. No new keys are necessary until a result is earned.
static func record(id: String, field: String) -> int:
	return maxi(0, int(book().get_value("driver_" + id, field, 0)))


static func has_wrap(id: String) -> bool:
	return record(id, "wins") > 0 or record(id, "cups") > 0


static func checkpoint(id: String) -> Dictionary:
	var stop := clampi(record(id, "stage"), 0, 2)
	var pts := clampi(record(id, "points"), stop, stop * 10)
	return stage(stop, pts, id)


static func _save_chapter(id: String, receipt: Dictionary, won: bool, result: Dictionary) -> void:
	var section := "driver_" + id
	var had_wrap := has_wrap(id)
	if receipt.tour >= 0:
		var next: int = (receipt.tour + 1) % CUP.size()
		book().set_value(section, "stage", next)
		book().set_value(section, "points", receipt.points if next else 0)
		if receipt.cup:
			receipt.chapter = "end"
			book().set_value(section, "cups", record(id, "cups") + 1)
	if receipt.duel and won:
		receipt.chapter = "win"
		book().set_value(section, "wins", record(id, "wins") + 1)
		if result.get("clean", false):
			receipt.clean = true
			book().set_value(section, "clean", 1)
		var ms := int(result.get("ms", 0))
		var best := record(id, "fastest")
		if ms > 0 and (not best or ms < best):
			book().set_value(section, "fastest", ms)
			receipt.personal_best = true
	if not had_wrap and has_wrap(id):
		receipt.wrap = true
		if not book().get_value("garage", "pearl", false):
			book().set_value(section, "wrap", true)

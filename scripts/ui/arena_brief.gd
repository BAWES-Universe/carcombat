extends RefCounted
## Show the real wall-to-wall diameter separately from suggested group sizes.
## Recommendations describe sightlines, route density and vertical play.
const RULES := preload("res://scripts/game/storm_rules.gd")
const FRONTIER := "wafra"
const FIT := {
	# Suggested party, local playlist, online playlist
	"junkyard": ["2-4", "DUEL", "FREE FOR ALL"],
	"canyon": ["4-6", "BOUNTY", "BOUNTY"],
	"flare_field": ["4-6", "FREE FOR ALL", "TEAM BATTLE"],
	"corniche": ["4-6", "BOUNTY", "BOUNTY"],
	"desal": ["4-6", "FREE FOR ALL", "TEAM BATTLE"],
	"furnace": ["2-4", "DUEL", "FREE FOR ALL"],
	"shuwaikh": ["4-8", "FREE FOR ALL", "TEAM BATTLE"],
	"souq": ["4-6", "BOUNTY", "BOUNTY"],
	"mutla": ["4-8", "FREE FOR ALL", "TEAM BATTLE"],
	"safat": ["6-12", "CROWN SPRINT", "CROWN SPRINT"],
	"jal": ["8-32", "DUST CROWN", "DUST CROWN"],
	"wafra": ["8-32", "DUST CROWN", "DUST CROWN"]
}


static func diameter(arena: MapDef) -> String:
	var m := roundi(arena.bounds_radius * 2.0)
	return "%.1f KM" % (m / 1000.0) if m >= 1000 else "%d M" % m


static func best(arena: MapDef, online := false) -> String:
	var fit: Array = FIT.get(arena.id, ["4-6", "FREE FOR ALL", "FREE FOR ALL"])
	var group: String = fit[0]
	if not online and fit[1] == "DUEL":
		group = "2"
	return "BEST   %s   /   %s CARS" % [fit[2 if online else 1], group]


static func format_storm(id: String) -> String:
	var seconds := roundi(RULES.duration(RULES.is_frontier(id)))
	var variant := "STORM" if RULES.is_frontier(id) else "SPRINT"
	return "%d:%02d %s" % [seconds / 60, seconds % 60, variant]


static func crown_default() -> String:
	return FRONTIER if MapRegistry.has(FRONTIER) else "safat"


static func capacity(id: String, mode: String) -> int:
	if mode == "heatball":
		return 4
	if mode in ["royale", "duos"]:
		return 32 if RULES.is_frontier(id) else 16
	return 8

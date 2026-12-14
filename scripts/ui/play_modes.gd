extends RefCounted
## A playlist row describes a player's intent. It never sets game rules.
## The same human-readable names lead to different local and network scenes.
const SOLO := ["ffa", "royale", "bounty", "heatball", "soccer_coop", "soccer_vs", "rush", "tour", "story"]
const SPLIT := ["duel", "ffa", "soccer_coop", "soccer_vs", "royale", "duos", "local_coop", "bounty", "rush", "tour", "night_crew", "rivals", "together"]
const ONLINE := ["royale", "duos", "coop", "teams", "ffa", "bounty", "heatball", "ball_coop"]
const RULE := {"ffa": 0, "teams": 1, "bounty": 2, "royale": 3, "coop": 4, "duos": 5, "heatball": 6, "ball_coop": 7}
const TITLES := {
	"night_crew": "NIGHT SHIFT CO-OP",
	"ball_coop": "HEATBALL CO-OP",
	"local_coop": "CO-OP VS BOTS", "duos": "DUST DUOS",
	"ffa": "FREE FOR ALL", "duel": "DUEL", "bounty": "BOUNTY", "royale": "DUST CROWN",
	"coop": "CO-OP VS BOTS", "teams": "TEAM BATTLE", "heatball": "HEATBALL",
	"soccer_coop": "HEATBALL CO-OP", "soccer_vs": "HEATBALL VERSUS",
	"rush": "965 RUSH", "tour": "FINAL CALL", "story": "NIGHT SHIFT",
	"rivals": "DRIVER DUEL", "together": "ONLINE TOGETHER"
}
const ICONS := {
	"night_crew": "garage",
	"ball_coop": "handling",
	"local_coop": "shield", "duos": "crown",
	"ffa": "skull", "duel": "ram", "bounty": "target", "royale": "crown",
	"coop": "shield", "teams": "flag", "heatball": "handling",
	"soccer_coop": "handling", "soccer_vs": "handling", "rush": "clock",
	"tour": "star", "story": "garage", "rivals": "car", "together": "shield"
}
const ART := {
	"night_crew": "play/hunt",
	"ball_coop": "maps/heatball",
	"local_coop": "play/crew", "duos": "maps/jal_thumb",
	"ffa": "play/duel", "duel": "play/duel", "bounty": "play/hunt",
	"royale": "maps/wafra_thumb", "coop": "play/crew", "teams": "play/duel",
	"heatball": "maps/heatball", "soccer_coop": "maps/heatball", "soccer_vs": "maps/heatball",
	"rush": "play/rush", "tour": "maps/safat_thumb", "story": "play/hunt",
	"rivals": "play/duel", "together": "play/crew"
}
const TAGS := {
	"night_crew": "DRIVER STORIES    /    SAME TEAM",
	"ball_coop": "SAME TEAM",
	"local_coop": "SAME TEAM", "duos": "SQUAD ROYALE",
	"ffa": "EVERY CAR FOR ITSELF", "duel": "HEAD TO HEAD", "bounty": "HUNT THE LEADER",
	"royale": "BATTLE ROYALE", "coop": "SAME TEAM", "teams": "MIXED TEAMS",
	"heatball": "CAR SOCCER", "soccer_coop": "SAME TEAM", "soccer_vs": "OPPOSITE TEAMS",
	"rush": "TIME TRIAL", "tour": "TOURNAMENT", "story": "DRIVER STORIES",
	"rivals": "SIGNATURE MOVES", "together": "BRING BOTH PLAYERS"
}
const BRIEFS := {
	"night_crew": "P1 picks a story. P2 rides backup. Beat the home rivals to four KOs.",
	"ball_coop": "Share a goal with a friend or a bot. Score five against two bots.",
	"local_coop": "You and player 2 against two bots. First team to ten knockouts wins.",
	"duos": "Stay within 10 m of a downed partner for 3 seconds to revive them. Last pair wins.",
	"duel": "Just you and player 2. First to five knockouts wins.",
	"bounty": "The leader wears the crown. Take them out for triple points.",
	"royale": "One life. Loot the arena, outrun the storm and be the last car standing.",
	"coop": "Friends join your team. Take down the bots together.",
	"teams": "Fight for a shared score. Friends can end up on opposite teams.",
	"heatball": "Team up with a bot to score goals. Boost only, no weapons.",
	"soccer_coop": "Share a goal with player 2 and take on two bots.",
	"soccer_vs": "Go head to head. A bot joins each side.",
	"rush": "Race through the gates and chase your best time.",
	"tour": "From the port to Safat. Earn 20 points in three rounds to win the cup.",
	"story": "Meet six Kuwaiti drivers. Win home duels to unlock their stories.",
	"rivals": "Pick two drivers and fight on player 1's home turf. First to three wins.",
	"together": "Join the same team against bots or compete with players online."
}


static func list(online: bool, split: bool) -> Array:
	return ONLINE if online else (SPLIT if split else SOLO)


static func brief(id: String, split: bool, online: bool) -> String:
	if split and not online:
		match id:
			"royale": return "One life each. Fight your friend and 30 bots to be the last car standing."
			"duos": return "Stay within 10 m of your downed partner for 3 seconds to revive them."
			"rush": return "Race side by side through the gates. Lowest total time after three legs wins."
			"tour": return "Outscore your friend across three stages. Finish higher to earn more points."
			"bounty": return "Wreck the marked leader for triple points. First to ten wins."
	if id == "heatball" and online:
		return "Mixed teams. First to five goals wins. Choose Heatball Co-op to team up."
	if id == "ffa":
		return "Fight each other and two bots. First to five knockouts wins." if split and not online \
			else "No teams. Race to ten knockouts before the clock runs out."
	return BRIEFS[id]


static func format(id: String, online: bool, split: bool, frontier: bool) -> String:
	match id:
		"duos": return "16 PAIRS" if frontier else "8 PAIRS"
		"royale":
			if online or split:
				return "32 CARS" if frontier else "16 CARS"
			return "16 CARS" if frontier else "UP TO 12 CARS"
		"coop", "teams", "together": return "4 V 4"
		"local_coop", "night_crew", "heatball", "ball_coop", "soccer_vs", "soccer_coop": return "2 V 2"
		"duel", "rivals": return "1 V 1"
		"story": return "6 STORIES"
		"tour": return "3 ROUNDS"
		"rush": return "1 V 1" if split else "SOLO"
	return "8 CARS" if online else ("4 CARS" if split else "5 CARS")


static func action(id: String, online: bool, split: bool) -> String:
	if online:
		return "HOST ROOM"
	if not split and id in ["soccer_coop", "soccer_vs"]:
		return "ADD PLAYER 2"
	match id:
		"story": return "VIEW STORIES"
		"together": return "GO ONLINE"
		"rivals": return "PICK DRIVERS"
	return "PICK DRIVERS" if split else "CHOOSE DRIVER"

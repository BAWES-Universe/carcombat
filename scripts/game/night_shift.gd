extends RefCounted
## Each chapter has a duel at home, an incoming transmission on the way to
## Safat, and an illustrated epilogue. The tournament field reuses the cast.
const CASES := {
	"hero": {
		"title": "THE FIRST PISTON", "map": "junkyard", "weather": "dust",
		"rival": "toxic", "gift": "napalm",
		"pitch": "Dad's lease runs out at sunrise. Noor wants the bay for her prototype. I want one more night with the tools.",
		"quip": "You kept that piston? I would've melted it.",
		"reply": "Tell your father the lift still squeaks.",
		"win": "Noor leaves the lease on the workbench. The price is a spot on the grid. Ghalia enters the cup in her father's name.",
		"radio": ["Baba, I got the old girl running.", "Open the shutters. Let them hear it in Jahra.", "Save me a spot next to the lathe."],
		"end": "Her father puts the cup on the floor to catch an oil leak. On the shelf, where the trophy should go, stands the piston she burnt at sixteen. He's engraved it with the date the shop became hers.",
	},
	"raider": {
		"title": "TWO WITH CARDAMOM", "map": "souq", "weather": "rain",
		"rival": "police", "gift": "homing",
		"pitch": "Bader says I only know the back streets. Fine. Two teas from the souq to Qurain. Loser pays for both.",
		"quip": "Two sugars, Mishal. Don't take the tunnel.",
		"reply": "Tea's getting cold. Want a head start?",
		"win": "Bader pays up. The receipt has an address on the back. Gate 6, Safat. His old crew has a delivery for the fastest driver in Qurain.",
		"radio": ["Got a package at the port. No return address.", "That's my mother's handwriting on the tag.", "Leave the arrivals lane open. Two minutes."],
		"end": "Inside the parcel is his mother's old thermos and a note. Come home before the tea gets cold. For the first time in years Mishal switches off the meter. They sit under the water towers until the call to prayer.",
	},
	"scrap": {
		"title": "THE LAST TOW", "map": "shuwaikh", "weather": "fog",
		"rival": "hero", "gift": "mines",
		"pitch": "The yard sold our tow truck by the kilo. Ghalia bought the hook. She'll put it back if I can still drive the quay blind.",
		"quip": "You welded that bumper on backwards.",
		"reply": "I'll get the hook. You get the dents.",
		"win": "The red hook swings into place. Ghalia reads out the scrapyard bill. First prize at Safat would buy back every kilo, with change for paint.",
		"radio": ["Leave the gate open, boys. I'm buying her back.", "All the welders have a share in this one.", "One flight left. Keep the crane warm."],
		"end": "At dawn a red truck rolls past the grain silos. Rashed has painted a name on the door for each man who welded it back together. He runs out of door halfway down the list. The rest go on the bonnet.",
	},
	"desert": {
		"title": "FOLLOW THE LIGHTS", "map": "mutla", "weather": "dust",
		"rival": "raider", "gift": "freeze",
		"pitch": "My brother keeps missing the turn to camp in a shamal. Mishal says his map can find it. I say follow my lights.",
		"quip": "No signal up here. Just your tail lights.",
		"reply": "That ridge looks different in the dark.",
		"win": "Mishal hands over the map. Six families have marked the same wrong turn. Hessa circles a line of high ground and starts pricing solar lamps.",
		"radio": ["The wind's turning. I can taste the dust.", "Found a dealer in the market. Six lamps left.", "Mutla can see the runway lights tonight."],
		"end": "A thread of amber runs along the ridge. The first lamp marks the turn, the last marks the tent. Her brother reaches camp without calling. Hessa pretends she wasn't standing outside counting headlights.",
	},
	"police": {
		"title": "ONE LAST CAST", "map": "corniche", "weather": "auto",
		"rival": "desert", "gift": "freeze",
		"pitch": "Hessa borrowed my favourite rod. She says I can have it back the day I beat her on Gulf Road. There goes my quiet retirement.",
		"quip": "You still brake at the old roundabout.",
		"reply": "The fish can wait another lap.",
		"win": "Hessa opens the boot. Two rods, a bait tin and the entry fee for Final Call. She wants to see what the old man can do away from the sea.",
		"radio": ["No fishing off the quay, they said.", "Pick up some ice. I'll bring the silverware.", "Tell the crew it's the early tide tomorrow."],
		"end": "The crew crowds around his phone on the Salmiya pier. Nobody asks about the cup. They want to see the biggest zubaidi Bader ever caught. In the corner of the picture Hessa holds the rod.",
	},
	"toxic": {
		"title": "SECOND LIFE", "map": "flare_field", "weather": "auto",
		"rival": "scrap", "gift": "power",
		"pitch": "Rashed thinks my test car belongs in his crusher. If I wreck his tow truck twice, I get his whole bin of dead motors.",
		"quip": "I left a space for you in the scrap pile.",
		"reply": "Going to need a bigger truck.",
		"win": "Rashed drops off the motors himself. One still turns. Noor bolts it to the bench and writes the cost of a battery pack on her race number.",
		"radio": ["A motor's just copper until you give it a job.", "Found the last cell behind a radio shop.", "Hear that whine? That's the next car."],
		"end": "The Ahmadi workshop lights stay on until sunrise. For once, nobody complains about the noise. The second car leaves the garage so quietly the neighbours only notice when their children start chasing it.",
	},
}


static func duel(id: String) -> Dictionary:
	var job: Dictionary = CASES[id]
	return {"mode": "night_duel", "night_duel": true, "map": job.map, "variant": id,
		"weather": job.weather, "autostart": true, "career": true, "bots": 1,
		"kill_target": 2, "round_time": 105.0, "countdown": 3.0}


## A shared home fight, independent of the solo time trial and its rewards.
static func crew(id: String) -> Dictionary:
	var job: Dictionary = CASES[id]
	return {"mode": "clash", "night_crew": true, "coop": true, "map": job.map, "variant": id,
		"weather": job.weather, "autostart": true, "career": false, "bots": 2,
		"kill_target": 4, "round_time": 105.0, "countdown": 3.0}


static func time_label(ms: int) -> String:
	return "%d:%02d.%02d" % [ms / 60000, ms / 1000 % 60, ms / 10 % 100]


## Build a fresh profile so the shared bot defaults remain unchanged. Each
## local rival gets a different appetite for chasing, leading and shooting.
static func rival(id: String, model: Dictionary) -> Dictionary:
	var result := model.duplicate()
	var info := CarRoster.info(id)
	var style: Array = {
		"hero": [1.25, 0.85, 0.21], "raider": [1.38, 0.70, 0.19],
		"scrap": [0.94, 0.91, 0.31], "desert": [1.04, 0.78, 0.26],
		"police": [0.91, 0.99, 0.29], "toxic": [1.17, 0.81, 0.23]
	}.get(id, [model.aggression, model.aim, model.reaction])
	result.merge({"name": info.driver, "variant": id, "color": info.accent, "paint": info.accent.darkened(0.32),
		"aggression": style[0], "aim": style[1], "reaction": style[2]}, true)
	return result

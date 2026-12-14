extends RefCounted
## Dust Crown's invitational field. The first six are the Garage regulars.
## Rows 7–32 drive their team's existing machinery. Order is the stable slot
## from the server's synthetic identity, independent of team, score or name.
## Art tooling reads these IDs and colours too (tools/branding/challengers.py).
## Name, district, day job, radio line, race number, enamel, highlight.
const SHEET := [
	["AMAL", "AL RAI", "Glass artist", "Watch it glow!", 22, "dd3667", "ffcd4d"],
	["FAHAD", "FAHAHEEL", "Skater", "Catch my wheels!", 17, "0c86b2", "e1f869"],
	["LULWA", "FAILAKA", "Boatbuilder", "Hull sealed.", 52, "267967", "ffbc81"],
	["SALEH", "WAFRA", "Grower", "Clear my row!", 1, "817f39", "ffe5a4"],
	["MARIAM", "SULAIBIKHAT", "Wildlife guide", "Stay still…", 44, "463b9d", "79f6df"],
	["HAMAD", "SABIYA", "Turbine tech", "Grid is mine!", 38, "367083", "ffea3e"],
	["WAFA", "SHUWAIKH", "Kiln master", "Fired to red!", 58, "aa3933", "ffd789"],
	["YOUSIF", "MIRQAB", "Barber", "Close shave!", 21, "94235b", "46d8f8"],
	["MONA", "MINA ABDULLAH", "Crane operator", "Lock it in!", 11, "eca42a", "394457"],
	["TURKI", "ABDALI", "Kite maker", "Take the wind!", 73, "ab4132", "74ecf2"],
	["FAJER", "SHAAB", "Swim coach", "Hold your breath!", 49, "215993", "ffc888"],
	["NASSER", "BAYAN", "Solar engineer", "Power transfer!", 87, "498654", "d6fe9f"],
	["ALI", "KHALDIYA", "Roaster", "Extra hot!", 12, "8d423a", "f9c770"],
	["DANA", "SALWA", "Violinist", "Double time!", 34, "b44b86", "ffbf87"],
	["JASSIM", "MUBARAKIYA", "Watchmaker", "Good as new.", 16, "416578", "ffc950"],
	["SHAHAD", "KABD", "Horse trainer", "Out of the gate!", 14, "b43f16", "ffe5ce"],
	["OMAR", "SABAH AL SALEM", "Ice rink keeper", "Fresh ice!", 2, "2c6e84", "9bedff"],
	["DALAL", "HAWALLI", "Arcade owner", "My extra life!", 26, "75268a", "4defc3"],
	["TALAL", "MISHREF", "Stage rigger", "Lights up!", 94, "e24526", "4f294e"],
	["SARA", "JABRIYA", "Photographer", "Missed your shot!", 36, "1d6973", "ff9142"],
	["KHALED", "RIGGAE", "Metalworker", "Rivets hold.", 68, "506957", "fa9f22"],
	["ANOUD", "SAAD AL ABDULLAH", "Surveyor", "Off my line!", 24, "714350", "ffad94"],
	["SAAD", "SHAMIYA", "Chess captain", "Your move.", 92, "242d59", "ffce50"],
	["REEM", "EGAILA", "Marine biologist", "Riptide!", 67, "1c7e8b", "bdff65"],
	["NAWAF", "DOHA", "Dhow captain", "Red sunrise!", 77, "732f27", "60dfc7"],
	["LATIFA", "QORTUBA", "Roller racer", "Last lap!", 63, "8d2fcd", "fedb3e"],
]

const FIRST := 7
static var _guests := {}


static func _static_init() -> void:
	for row in SHEET:
		var ink := Color(row[5])
		_guests[row[0].to_lower()] = {
			"driver": row[0], "district": row[1], "role": row[2], "line": row[3], "number": row[4],
			"paint": ink, "accent": ink.lightened(.48), "trim": Color(row[6]),
		}


static func id(number: int) -> String:
	return SHEET[number - FIRST][0].to_lower() if number >= FIRST and number < FIRST + SHEET.size() else ""


static func guest(who: String) -> bool:
	return _guests.has(who)


static func info(who: String) -> Dictionary:
	return _guests[who] if guest(who) else CarRoster.info(who)


static func name_for(row) -> String:
	var who := id(NetSession.bot_number(row))
	return info(who).driver.capitalize() if who else row.name


static func enroll(c: Combatant, who: String) -> void:
	if guest(who):
		c.set_meta("challenger", who)
		c.display_name = info(who).driver.capitalize()


static func livery(vis: CarVisual, who: String) -> void:
	if vis and guest(who):
		var rival := info(who)
		vis.set_racing_colors(rival.paint, rival.trim, rival.number)


## Keep every AI on the same kit and handling. A seeded local invitational
## rotates challengers without consuming a random draw from the match.
static func invitation(slot: int, seed_value: int, pick: int) -> String:
	var kit := posmod(slot, CarRoster.ORDER.size())
	var count := 1 + (SHEET.size() - 1 - kit) / CarRoster.ORDER.size()
	var tour := posmod(seed_value, count)
	return id(FIRST + kit + posmod(tour + pick, count) * CarRoster.ORDER.size())

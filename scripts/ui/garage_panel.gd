extends RefCounted
## Screen-print overlay in the game's 1280 x 720 logical canvas. Only local
## seats get a live turntable. The carousel follows a growing roster in pages.
const D := preload("res://scripts/ui/ui_theme.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
const CLEAR := Color("090f1800")
const PANEL := Color("0d1926f9")
const MODES := {
	"deathmatch": "FREE FOR ALL", "royale": "DUST CROWN", "rush": "965 RUSH",
	"heatball": "HEATBALL", "clash": "DUEL", "night_duel": "NIGHT SHIFT",
	"bounty": "BOUNTY", "team_deathmatch": "TEAM BATTLE", "duos": "DUST DUOS"
}


static func text(ci: Control, p: Vector2, content: String, size: int, color: Color, limit: int, wide := true) -> void:
	var font := HudIcons.display_font() if wide else ThemeDB.fallback_font
	while size > 14 and font.get_string_size(content, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > limit:
		size -= 1
	ci.draw_string(font, p, content, HORIZONTAL_ALIGNMENT_LEFT, limit, size, color)


static func context(bay) -> Array:
	var o: Dictionary = bay.options
	var mode: String = bay.session.mode_id if bay.online else o.get("mode", "deathmatch")
	var name: String = MODES.get(mode, "FREE FOR ALL")
	var arena: String = bay.session.arena_id if bay.online else o.get("map", "")
	if mode == "heatball":
		var game: String = o.get("seats", "solo")
		if game == "coop" or (bay.online and bay.session.bot_coop):
			name += " CO-OP"
		elif game == "duel":
			name += " VERSUS"
		return [name, "2 V 2"]
	if o.has("split_cup"):
		name = "FINAL CALL"
	elif o.has("tour"):
		name = "FINAL CALL"
		if o.has("variant"):
			arena = CarRoster.PASS.checkpoint(bay.variant()).map
	elif o.get("drills", false):
		name = "FIRST DRIVE" if o.get("first_drive", false) else "FLIGHT SCHOOL"
	elif o.get("night_crew", false):
		name = "NIGHT SHIFT CO-OP"
		arena = bay.NIGHT.CASES[bay.variant()].map
	elif o.get("driver_duel", false) or o.get("night_duel", false):
		name = "DRIVER DUEL" if bay.split else "NIGHT SHIFT"
		arena = bay.NIGHT.CASES.get(bay.variant(), {}).get("map", arena)
	elif o.get("coop", false) or (bay.online and bay.session.bot_coop):
		name = "CO-OP VS BOTS"
	elif mode == "clash" and o.get("bots", 0):
		name = "BOUNTY" if o.get("bounty", false) else "FREE FOR ALL"
	var map := MapRegistry.get_def(arena) if arena else MapRegistry.active()
	return [name, map.display_name.to_upper() if map else "SHUWAIKH"]


static func header(ci: Control, bay) -> void:
	var labels := context(bay)
	D.fade(ci, Rect2(0, 0, 1280, 101), D.INK, CLEAR, false)
	D.slashes(ci, Vector2(43, 23), 30, 3, D.HOT)
	D.type(ci, Vector2(93, 54), "GARAGE", 43, D.IVORY, true)
	ci.draw_rect(Rect2(273, 21, 2, 35), Color(D.IVORY, 0.32))
	text(ci, Vector2(293, 36), labels[0], 22, D.GOLD, 315)
	text(ci, Vector2(293, 57), labels[1], 15, D.IVORY, 315, false)
	if not bay.online:
		var info := "TWO DRIVERS" if bay.split else "SHUWAIKH    /    %02d OF %02d" % [bay.index + 1, CarRoster.ORDER.size()]
		if bay.options.get("night_crew", false):
			info = "P1    /    STORY      +      P2    /    BACKUP"
		elif bay.split and bay.options.get("mode") == "royale":
			info = "VERSUS    /    2 PLAYERS + 30 BOTS"
		elif bay.split and bay.options.get("mode") == "duos":
			info = "SAME TEAM    /    16 PAIRS"
		elif bay.split and bay.options.get("mode") == "rush":
			info = "VERSUS    /    3 STAGES"
		ci.draw_string(ThemeDB.fallback_font, Vector2(781, 46), info, HORIZONTAL_ALIGNMENT_RIGHT, 458, 17, D.SOFT)
	ci.draw_rect(Rect2(36, 72, 1208, 1), Color(D.IVORY, 0.23))


static func draw(ci: Control, bay) -> void:
	ci.draw_rect(Rect2(0, 0, 1280, 720), D.INK)
	for i in bay._stages:
		var stage: CarStage = bay._stages[i]
		var view := Rect2(i * 640, 42, 640, 360) if bay.split else Rect2(0, -38 if bay.online else 0, 1280, 720)
		ci.draw_texture_rect(stage.get_texture(), view, false)
	D.fade(ci, Rect2(0, 0, 1280, 168), D.INK, CLEAR, false)
	if bay.split:
		ci.draw_rect(Rect2(0, 0, 1280, 74), Color("09111d"))
		ci.draw_rect(Rect2(637, 76, 6, 560), D.INK)
		for seat in 2:
			_half(ci, bay, seat)
	else:
		_full(ci, bay)
	header(ci, bay)
	if not bay.online:
		if bay.split:
			if bay._seat_notice().is_empty():
				_local_hint(ci, bay)
		else:
			D.fade(ci, Rect2(0, 437, 1280, 120), CLEAR, D.INK, false)
	ci.draw_rect(Rect2(0, 514, 1280, 206), D.INK)
	for i in bay.seat_count():
		_rail(ci, bay, i)
		_actions(ci, bay, i)
	if not bay.online:
		notice_bar(ci, bay._seat_notice())


static func notice_bar(ci: Control, notice: String) -> void:
	if notice:
		D.plate(ci, Rect2(400, 456, 480, 43), D.GOLD)
		ci.draw_string(HudIcons.display_font(), Vector2(413, 485), notice, HORIZONTAL_ALIGNMENT_CENTER, 454, 22, D.INK)


static func _bars(ci: Control, bay, seat: int, start: Vector2, spacing: int) -> void:
	var stats: Dictionary = bay.ratings(seat)
	var accent: Color = CarRoster.info(bay.variant(seat)).accent
	for j in 2:
		var stat: String = ["armor", "speed"][j]
		var p := start + Vector2(j * spacing, 0)
		HudIcons.draw(ci, stat, p, 13, accent)
		D.type(ci, p + Vector2(19, 6), stat.to_upper(), 15, D.IVORY)
		for n in 5:
			D.plate(ci, Rect2(p + Vector2(86 + n * 18, -7), Vector2(15, 15)), accent if n < stats[stat] else Color("344453"), 3)


static func _full(ci: Control, bay) -> void:
	var id: String = bay.variant()
	var bio := CarRoster.info(id)
	var tint: Color = bio.accent
	var bottom := 432 if bay.online else 494
	var head := 98 if bay.online else 120
	var line := 241 if bay.online else 292
	D.fade(ci, Rect2(634, 0, 646, 520), CLEAR, D.INK)
	D.plate(ci, Rect2(767, head, 479, bottom - head), PANEL, 15)
	D.fade(ci, Rect2(783, head, 463, line - head), Color(tint, 0), Color(tint, 0.35))
	ci.draw_rect(Rect2(783, head, 463, 4), tint)
	for j in 6:
		var tip := Vector2(1080 + 23 * j, head)
		ci.draw_line(tip, tip + Vector2(-75, line - head), Color(tint, 0.14), 9)
	var side := 170 if bay.online else 211
	FACES.figure(ci, id, Rect2(1028, line - side, side, side), bay._clock - bay._switch[0])
	text(ci, Vector2(792, head + 32), "#%02d    /    %s" % [bio.number, bio.district], 17, tint, 223, false)
	text(ci, Vector2(789, line - 55), bio.driver, 59, D.IVORY, 227)
	text(ci, Vector2(792, line - 14), bio.name, 33, tint, 230)
	ci.draw_rect(Rect2(790, line, 455, 1), Color(tint, 0.6))
	ci.draw_multiline_string(ThemeDB.fallback_font, Vector2(792, line + 25), bio.story, HORIZONTAL_ALIGNMENT_LEFT,
		431, 18, 2, D.IVORY)
	_bars(ci, bay, 0, Vector2(807, line + 72), 217)
	var y := bottom - 91
	D.fade(ci, Rect2(767, y, 462, 87), Color(tint, 0.2), Color(tint, 0))
	HudIcons.draw_emblem(ci, bio.emblem, Vector2(820, y + 47), 32, tint)
	text(ci, Vector2(877, y + 24), "SIGNATURE    /    CHARGE WITH 65 DAMAGE" if bay.signatures() else "SIGNATURE    /    OFF IN THIS MODE", 15, D.SOFT, 349, false)
	text(ci, Vector2(875, y + 56), bio.signature, 32, tint, 350)
	text(ci, Vector2(877, y + 78), bio.effect, 17, D.IVORY, 352, false)
	var label := "STOCK TUNING" if bay.options.get("mode") in ["rush", "heatball"] or bay.options.get("drills", false) else ""
	if bay.online:
		label = "STOCK TUNING" if bay.session.mode_id == "heatball" else CarRoster.chassis(bay.wire()).to_upper() + " CLASS"
	if label:
		D.plate(ci, Rect2(35, 94, 189, 32), Color(D.INK, 0.86))
		text(ci, Vector2(52, 117), label, 18, D.IVORY, 158)


static func _half(ci: Control, bay, i: int) -> void:
	var x := i * 640
	var id: String = bay.variant(i)
	var bio := CarRoster.info(id)
	var col: Color = bio.accent
	var player := D.ICE if i == 1 else D.GOLD
	D.fade(ci, Rect2(x + 380, 74, 260, 253), CLEAR, Color(col.darkened(0.78), 0.87))
	D.fade(ci, Rect2(x, 74, 640, 110), Color(D.INK, 0.92), CLEAR, false)
	D.plate(ci, Rect2(x + 28, 89, 58, 39), player)
	D.type(ci, Vector2(x + 43, 117), "P%d" % (i + 1), 26, D.INK, true)
	text(ci, Vector2(x + 100, 120), bio.driver, 39, D.IVORY, 154)
	text(ci, Vector2(x + 262, 118), bio.name, 27, col, 171)
	text(ci, Vector2(x + 35, 150), "#%02d   /   %s" % [bio.number, bio.district], 15, D.IVORY, 173, false)
	if bay.online:
		text(ci, Vector2(x + 216, 150), bio.signature + ("   /   65 DMG" if bay.signatures() else "   /   OFF"), 15, D.IVORY, 211, false)
	FACES.figure(ci, id, Rect2(x + 398, 99, 235, 235), bay._clock - bay._switch[i])
	D.fade(ci, Rect2(x, 265, 640, 75), CLEAR, D.INK, false)
	ci.draw_rect(Rect2(x, 334, 640, 118), D.INK)
	ci.draw_rect(Rect2(x + 28, 333, 585, 3), col)
	var story: String = bio.story
	if i == 0 and bay.options.get("night_crew", false):
		story = bay.NIGHT.CASES[id].pitch
	ci.draw_multiline_string(ThemeDB.fallback_font, Vector2(x + 32, 358), story, HORIZONTAL_ALIGNMENT_LEFT, 570, 17, 2, D.IVORY,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_START_EDGE_SPACES)
	_bars(ci, bay, i, Vector2(x + 44, 409), 194)
	var special: bool = bay.signatures()
	var label: String = bio.signature if special else "STOCK TUNING"
	if bay.online and bay.session.mode_id != "heatball":
		label = CarRoster.chassis(bay.wire(i)).to_upper() + " CLASS"
	text(ci, Vector2(x + 442, 415), label, 19, col, 168)


static func _local_hint(ci: Control, bay) -> void:
	for i in 2:
		var x := i * 640
		var bio := CarRoster.info(bay.variant(i))
		var col: Color = bio.accent
		D.plate(ci, Rect2(x + 28, 447, 584, 57), Color("172331"))
		HudIcons.draw_emblem(ci, bio.emblem, Vector2(x + 62, 476), 20, col)
		var title: String = "SIGNATURE    /    CHARGE WITH 65 DAMAGE" if bay.signatures() else bio.signature + "    /    OFF IN THIS MODE"
		var detail: String = bio.effect
		if bay.options.get("night_crew", false):
			var job: Dictionary = bay.NIGHT.CASES[bay.variant()]
			var rival: String = CarRoster.info(job.rival).driver
			title = job.title if i == 0 else "BACKUP    /    FIRST TEAM TO FOUR KOS"
			detail = rival + "    /    " + job.quip if i == 0 else "Every life starts with " + SpecialWeapons.WEAPONS[job.gift].name + "."
		elif bay.options.get("mode") == "rush":
			title = "965 RUSH    /    NO WEAPONS"
			detail = "Gates refill boost. Finish within 20 s of your rival."
		elif bay.options.get("mode") == "heatball":
			title = "HEATBALL    /    NO WEAPONS"
			detail = "First to five goals wins. Jump, flip and boost into the ball."
		text(ci, Vector2(x + 101, 470), title, 16, col, 474, false)
		text(ci, Vector2(x + 101, 492), detail, 18, D.IVORY, 475, false)


static func _rail(ci: Control, bay, seat: int) -> void:
	var split: bool = bay.split
	var current: int = bay.choices[seat]
	var roster_size := CarRoster.ORDER.size()
	if seat == 0 and bay.options.get("night_crew", false):
		roster_size = bay.NIGHT.CASES.size()
	var count := mini(roster_size, 6)
	var first := clampi(current - 2, 0, roster_size - count)
	var x := seat * 640
	for j in count:
		var i := j + first
		var id: String = CarRoster.ORDER[i]
		var info := CarRoster.info(id)
		var on := current == i
		var r := Rect2(x + 69 + j * 84, 529, 79, 79) if split else Rect2(83 + j * 187, 526, 180, 87)
		if not seat:
			bay._hits[i] = r
		var hover := not seat and r.has_point(ci.get_local_mouse_position())
		D.plate(ci, r, info.accent if on else (D.SOFT if hover else Color("1c2938")), 7)
		if on:
			ci.draw_rect(Rect2(r.position - Vector2(0, 5), Vector2(r.size.x, 3)), info.accent)
		FACES.badge(ci, id, Rect2(r.position + Vector2(5, 5 if split else 9), Vector2(69, 69)))
		if not split:
			text(ci, r.position + Vector2(82, 37), info.driver, 16, D.INK if on else info.accent, 92, false)
			text(ci, r.position + Vector2(82, 63), info.name, 22, D.INK if on else D.IVORY, 92)
	for direction in [-1, 1]:
		var rect: Rect2 = Rect2(x + 14, 527, 52, 85) if direction == -1 else bay._seat_card(seat)
		if not split:
			rect.position.x = 26 if direction == -1 else 1201
		if not seat:
			bay._hits["next" if direction == 1 else "prev"] = rect
		var p: Vector2 = rect.get_center()
		var paint := D.IVORY if rect.has_point(ci.get_local_mouse_position()) and not seat else D.GOLD
		ci.draw_polyline(PackedVector2Array([p + Vector2(-direction * 7, -13), p + Vector2(direction * 4, 0), p + Vector2(-direction * 7, 13)]), paint, 4, true)


static func _actions(ci: Control, bay, seat: int) -> void:
	var x := 640 * seat
	var device: int = bay.prompt_device(seat)
	var pad := device >= 0
	var split: bool = bay.split
	var color := D.ICE if seat else D.GOLD
	var go: Rect2 = bay._seat_ready(seat) if split else Rect2(967, 638, 278, 62)
	var label: String = bay.action_label(seat)
	var on: bool = bay.locked[seat]
	var active: bool = bay._available(seat) and (on or bay._seat_notice().is_empty())
	ci.draw_rect(Rect2(x + 31, 624, 578 if split else 1216, 1), Color(D.IVORY, 0.25))
	var finish_x := x + (166 if split else 424)
	if not seat:
		bay._hits.back = Rect2(22, 637, 133, 67)
		bay._hits.confirm = go
		bay._hits.finish = Rect2(finish_x, 637, 223, 67)
		D.prompt(ci, Vector2(34, 669), "B" if pad else "ESC", "BACK" if not bay.online or on else "LEAVE", D.IVORY, device)
	elif pad:
		if not bay.online and bay._pad(0) < 0 and not on:
			D.prompt(ci, Vector2(x + 29, 669), "B", "BACK", D.IVORY, device)
		else:
			D.prompt(ci, Vector2(x + 29, 669), "D-PAD", "PICK", D.IVORY, device)
	if not split:
		D.prompt(ci, Vector2(186, 669), "R-STICK" if pad else "DRAG", "ROTATE", D.SOFT, device)
	var id: String = bay.variant(seat)
	var unlocked := CarRoster.finishes(id).size() > 1
	if unlocked:
		D.prompt(ci, Vector2(finish_x, 669), "Y" if pad else "V", "FINISH    /    " + bay.finish_name(seat), D.ICE, device)
	else:
		text(ci, Vector2(finish_x, 664), "FACTORY", 19, D.IVORY, 189)
		text(ci, Vector2(finish_x, 686), "PEARL AT RANK 02", 14, D.SOFT, 192, false)
	if not split and bay.online and bay._hub and bay._hub.connected:
		bay._hits.friends = Rect2(707, 635, 218, 64)
		D.prompt(ci, Vector2(719, 669), "START" if pad else "F", "FRIENDS", D.ICE, device)
	elif not split:
		D.prompt(ci, Vector2(719, 669), "D-PAD" if pad else "A / D", "PICK", D.SOFT, device)
	var tint := color if active else D.SOFT
	if on:
		tint = Color("89f7af")
	elif not seat and active and go.has_point(ci.get_local_mouse_position()):
		tint = D.IVORY
	D.plate(ci, go, tint)
	var button := D.pad_label("A", device) if pad else "ENTER"
	if not pad and seat:
		button = "P2"
	var span := D.PADS.width(button, 28)
	D.PADS.draw_key(ci, go.position + Vector2(20 + span / 2, 30), button, D.INK)
	text(ci, go.position + Vector2(span + 34, 40), label, 30, D.INK, int(go.size.x - span - 43))

extends RefCounted
## A live pit wall and full roll call, drawn from server rows. There are no
## remote car viewports, even in a full 32-seat lobby.
const D := preload("res://scripts/ui/ui_theme.gd")
const INVITED := preload("res://scripts/game/challengers.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
const PANEL := preload("res://scripts/ui/garage_panel.gd")


static func draw(ci: Control, lobby) -> void:
	var rows: Array = lobby._field
	var mine = lobby.me()
	var gm = lobby.session.game_match()
	var minimum: int = gm.min_players if gm else 2
	var capacity: int = gm.max_players if gm else rows.size()
	if lobby._roll_call:
		PANEL.header(ci, lobby)
	var copied: bool = lobby._clock < lobby._copied_until
	var code := NetSession.room_code(lobby.session.match_id)
	var color := D.ICE if copied else D.GOLD
	var device: int = lobby.prompt_device(0)
	D.plate(ci, lobby.COPY_RECT, color)
	D.plate(ci, lobby.COPY_RECT.grow(-2), Color("122333"))
	D.prompt(ci, Vector2(924, 39), "X" if device >= 0 else "C", "COPIED" if copied else "COPY", color, device)
	PANEL.text(ci, Vector2(1033, 49), code, 30, D.IVORY, 194)
	var status := "%d / %d READY" % [maxi(0, lobby._previous_ready), maxi(minimum, rows.size())]
	if lobby.session.resyncing:
		status = "RECONNECTING"
	PANEL.text(ci, Vector2(610, 37), status, 23, D.ICE, 267)
	var bots := 0
	for row in rows:
		if NetSession.is_bot(row):
			bots += 1
	var info := "%d AI    /    %s" % [bots, lobby.SKILLS[clampi(lobby.session.bot_skill, 0, 2)]] if bots else "SHARE THE ROOM CODE"
	if lobby.session.series.rounds:
		info = "DIWANIYA    /    ROUND %02d" % (lobby.session.series.rounds + 1)
	if lobby.session.mode_id == "duos" and mine:
		info = "YOUR PAIR    /    %02d" % mine.team
	elif rows.size() < minimum:
		info = "INVITE MORE DRIVERS"
	PANEL.text(ci, Vector2(610, 58), info, 15, D.IVORY, 270, false)
	if lobby._roll_call:
		_grid(ci, lobby, rows, maxi(rows.size(), capacity), device)
		return
	ci.draw_rect(Rect2(0, 442, 1280, 72), D.INK)
	var notice: String = lobby._seat_notice()
	if notice:
		PANEL.notice_bar(ci, notice)
	else:
		# Keep your partner and other people in view even on the largest grid.
		var focus: Array = []
		for row in rows:
			if mine and mine.team and mine.team == row.team and row.id != mine.id and (not NetSession.is_bot(row) or lobby.session.mode_id == "duos"):
				focus.append(row)
		for row in rows:
			if not NetSession.is_bot(row) and not focus.has(row) and row != mine:
				focus.append(row)
		for row in rows:
			if focus.size() >= 4:
				break
			if row != mine and not focus.has(row):
				focus.append(row)
		for i in 4:
			var r := Rect2(32 + 250 * i, 448, 244, 60)
			if i < focus.size():
				_card(ci, lobby, focus[i], r, false)
			elif i + 1 < minimum:
				D.plate(ci, r, Color("192737"))
				D.type(ci, r.position + Vector2(17, 37), "AWAITING DRIVER", 17, D.SOFT)
	D.plate(ci, lobby.LIST_RECT, D.ICE if lobby.LIST_RECT.has_point(ci.get_local_mouse_position()) else D.IVORY)
	D.prompt(ci, Vector2(1054, 478), "RB" if device >= 0 else "TAB", "LOBBY  /  %02d" % rows.size(), D.INK, device)


static func _card(ci: Control, lobby, row, r: Rect2, detail: bool) -> void:
	var id: String = lobby._look(row)
	var label := CarRoster.info(id)
	var local: String = lobby._local_tag(row)
	var partner = lobby.me()
	var ally: bool = row.team != 0 and partner != null and row.team == partner.team
	var team := D.ICE if ally else (D.HOT if row.team else D.SOFT)
	var p := r.position
	var base := Color("183545") if ally else Color("1c2736")
	if local:
		base = Color("423427")
	D.plate(ci, r, base)
	var entrant := INVITED.id(NetSession.bot_number(row))
	var bio := INVITED.info(entrant) if entrant else label
	FACES.badge(ci, entrant if entrant else id, Rect2(p + Vector2(6, 5), Vector2(50, 50)))
	ci.draw_rect(Rect2(p.x + 57, p.y + 5, 3, 50), team)
	var tag := local
	if not tag:
		if NetSession.is_bot(row):
			tag = "AI %02d" % NetSession.bot_number(row)
		else:
			tag = lobby._grid_name(row)
	if lobby.session.mode_id == "duos":
		tag = "%02d   %s" % [row.team, tag]
	elif row.team:
		tag = ("ALLY   " if ally else "VS   ") + tag
	if not row.connected:
		tag = "OFFLINE"
	var max_w := int(minf(281, r.size.x - 79))
	var finish := CarRoster.wire_finish(row.car_variant)
	var show_paint := detail and r.size.x <= 365 and finish != "FACTORY" and not NetSession.is_bot(row)
	if show_paint:
		PANEL.text(ci, p + Vector2(r.size.x - 88, 25), finish, 14, D.IVORY, 56)
	PANEL.text(ci, p + Vector2(69, 25), tag, 16, team if row.team else D.IVORY, max_w - (85 if show_paint else 18), false)
	var line: String = bio.driver + "  /  " + label.name
	PANEL.text(ci, p + Vector2(69, 48), line, 19, bio.accent, max_w)
	if detail and r.size.x > 365:
		PANEL.text(ci, p + Vector2(345, 25), bio.district if entrant else finish, 17, D.IVORY, 182)
		PANEL.text(ci, p + Vector2(345, 48), label.signature, 17, D.SOFT, 204)
	var dot := Vector2(r.end.x - 19, r.position.y + 18)
	if row.ready and row.connected:
		ci.draw_polyline(PackedVector2Array([dot + Vector2(-6, 0), dot + Vector2(-1, 5), dot + Vector2(7, -5)]), Color("8cfcbf"), 3, true)
	else:
		ci.draw_arc(dot, 6, 0, TAU, 16, D.SOFT, 2, true)


static func _grid(ci: Control, lobby, rows: Array, capacity: int, device: int) -> void:
	D.type(ci, Vector2(40, 103), "LOBBY    /    DRIVERS", 21, D.IVORY, true)
	if lobby.session.steam_verified:
		for profile in lobby.session.client.db.player.iter():
			if profile.identity == lobby.session.identity:
				var status := "STEAM   /   ONLINE LV %d    %d XP" % [profile.level, profile.xp]
				PANEL.text(ci, Vector2(298, 103), status, 18, D.ICE, 350)
				break
	var series = lobby.session.series
	var notice := "DIWANIYA    /    FIRST TO THREE WINS"
	if series.rounds:
		notice = "DIWANIYA    /    %d WINS" % series.wins_for(lobby.session.identity)
	ci.draw_string(ThemeDB.fallback_font, Vector2(560, 102), notice, HORIZONTAL_ALIGNMENT_RIGHT, 672, 16, D.GOLD)
	for i in mini(capacity, 32):
		var rect: Rect2 = lobby.grid_slot_rect(i, capacity)
		if i < rows.size():
			_card(ci, lobby, rows[i], rect, true)
		else:
			D.plate(ci, rect, Color(D.SOFT, 0.06))
			D.type(ci, rect.position + Vector2(20, 36), "OPEN SEAT", 15, D.SOFT)
	D.prompt(ci, Vector2(41, 683), "RB" if device >= 0 else "TAB", "GARAGE", D.GOLD, device)
	if lobby._hub and lobby._hub.connected:
		D.prompt(ci, Vector2(343, 683), "START" if device >= 0 else "F", "FRIENDS", D.ICE, device)
	D.type(ci, Vector2(872, 688), "CHECK MARK    /    READY", 16, D.SOFT)

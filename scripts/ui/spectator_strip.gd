extends RefCounted
## One seat's broadcast lower third. The HUD follows the live subject. Bindings
## always come from the eliminated driver, including a keyboard and pad mixed pair.
const D := preload("res://scripts/ui/race_instruments.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
const DUOS := preload("res://scripts/game/duos.gd")


static func seat_for(game, event: InputEvent, split: bool) -> int:
	if game.state != GameMode.PLAYING or not event.is_pressed() or event.is_echo():
		return -1
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return -1
	if not (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		return -1
	var pause = game.main.get_node_or_null("MatchMenu")
	if pause and pause.visible:
		return -1
	for i in (2 if split else 1):
		var driver: Combatant = game.seats[i] if split else game.player
		var view = game.cameras[i] if split else game.cam
		if not driver.alive and not is_instance_valid(view.map_focus):
			if not split or driver.car.input_source.accepts(event):
				return i
	return -1


static func draw(ui: Control, game, seat: int, extent: Vector2, driver: Combatant, subject, cam) -> void:
	var local: LocalCarInput = cam.seat_controls
	var y := extent.y - 55
	var down := driver.has_meta(DUOS.DOWN)
	var team_only: bool = game.mode_id() == "duos" and is_instance_valid(subject) and subject.team == driver.team
	var label := "P%d" % (seat + 1)
	if game.storm:
		var rank: int = game.score_for(driver)
		label += "    /    " + ("DOWN" if down else ("#%d" % rank if rank > 0 else "OUT"))
	elif game is OnlineMode:
		label += "    /    WRECKED"
	else:
		label += "    /    BACK IN %d" % ceili(maxf(0.0, driver.respawn_delay - driver._dead_t))
	var flip: bool = cam.wide_view if cam.watching else false
	var live: bool = is_instance_valid(subject) and subject.alive and is_instance_valid(subject.car)
	if live:
		var tint: Color = subject.color.lightened(0.22)
		var name: String = str(subject.display_name).strip_escapes().to_upper().left(13)
		var id: String = subject.get_meta("challenger", subject.car.get_meta("visual_variant", ""))
		if name in ["P1", "P2"] and id in CarRoster.ORDER:
			name += "  /  " + CarRoster.info(id).driver
		D.field(ui, Rect2(20, y - 35, 392, 70), D.PANEL)
		if id:
			FACES.badge(ui, id, Rect2(30, y - 31, 62, 62))
		var mode := "TEAM CAM" if team_only else ("HIGH CAM" if flip else "CHASE CAM")
		D.label(ui, Vector2(178, y - 21), mode, 15, D.CYAN, D.SMALL)
		D.label(ui, Vector2(178, y), name, 21, D.IVORY)
		var from := Vector2(107, y + 20)
		var hp := clampf(float(subject.health) / subject.max_health, 0, 1)
		ui.draw_line(from, from + Vector2(142, 0), Color("374351"), 6)
		ui.draw_line(from, from + Vector2(142 * hp, 0), D.ALERT if hp < 0.3 else tint, 6)
		HudIcons.draw(ui, "skull", Vector2(284, y - 6), 11, D.GOLD)
		D.label(ui, Vector2(285, y + 15), str(subject.kills), 21, D.IVORY)
		var speed: float = subject.remote_velocity.length() * 3.6 if subject.car.freeze else absf(subject.car.speed_kmh)
		D.label(ui, Vector2(358, y - 4), str(roundi(speed)), 29, D.IVORY)
		D.label(ui, Vector2(358, y + 17), "KM/H", 13, D.STEEL, D.SMALL)
		var status := ""
		if game.storm and game.storm.distance_outside(subject.car.global_position) > 0.0:
			status = "IN STORM"
		elif subject.stunned > 0.0:
			status = "FROZEN"
		if status:
			D.field(ui, Rect2(26, y - 61, 119, 26), D.ALERT)
			D.label(ui, Vector2(86, y - 48), status, 15, D.IVORY)
	# Keep the controls and placement clear of the full map when expanded.
	if is_instance_valid(cam.map_focus):
		return
	var mid := extent.x - 223
	D.field(ui, Rect2(mid - 201, y - 31, 402, 62))
	D.label(ui, Vector2(mid, y - 16), label, 18, D.GOLD)
	if not local or local.prompt_device() == -2:
		D.label(ui, Vector2(mid, y + 10), "CONNECT CONTROLLER", 17, D.IVORY)
		return
	var hints := []
	var titles := []
	if not team_only and not down:
		hints = ["D-LEFT", "D-RIGHT"] if local.prompt_device() >= 0 else ["LEFT", "RIGHT"]
		titles = ["PREV", "NEXT"]
	if live and local.label("cam_target") != "—":
		hints.append(local.label("cam_target"))
		titles.append("CHASE" if flip else "HIGH CAM")
	if not hints.is_empty():
		UITheme.hint_row(ui, Vector2(mid, y + 10), hints, titles, D.IVORY, 16)

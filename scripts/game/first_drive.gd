extends CanvasLayer
## The runway teaches the same pickup, trigger and charge rules as a match.
## This is an optional, local range. No record, XP, achievement or network result.
const D := preload("res://scripts/ui/ui_theme.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
const SCHOOL := preload("res://scripts/game/runway_drills.gd")
const SIGNATURE := preload("res://scripts/combat/driver_signature.gd")
const INVITE := Rect2(838, 42, 363, 89)
const START := Vector3(0, 0.86, 88)
const LINE := Vector3(10, 0.86, 106)

enum Drill { HEAT, BOOST, RUNOUT, DAMAGE, SPECIAL, SALUTE, DONE }
var stage := Drill.HEAT
var _game: GameMode
var _car: CarController
var _controls: LocalCarInput
var _rack: SpecialWeapons
var _rival: Combatant
var _driver: String
var _round := 0
var _age := 0.0
var _peak := 0.0
var _board := Control.new()
var _saved := true
var _leaving := false


static func invited() -> bool:
	return PASS.value("finishes") == 0 and not PASS.book().get_value("training", "first_drive", false)


static func requested(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	return (event is InputEventKey and event.keycode == KEY_F) \
		or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_RIGHT_SHOULDER) \
		or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and INVITE.has_point(event.position))


static func card(ci: Control) -> void:
	var hover := INVITE.has_point(ci.get_local_mouse_position())
	D.plate(ci, INVITE, D.ICE if hover else Color("081625f5"))
	D.plate(ci, Rect2(838, 42, 77, 89), D.GOLD)
	HudIcons.draw(ci, "heat", Vector2(876, 87), 24, D.INK)
	var ink := D.INK if hover else D.IVORY
	D.type(ci, Vector2(930, 80), "FIRST DRIVE", 35, ink, true)
	D.type(ci, Vector2(931, 110), "Learn combat at Safat", 18, ink)
	D.PADS.draw_key(ci, Vector2(1159, 71), D.pad_label("RB") if D.using_pad() else "F", D.INK if hover else D.GOLD, 33)


static func options() -> Dictionary:
	var opts := SCHOOL.options()
	opts.first_drive = true
	return opts


func _init(game: GameMode) -> void:
	name = "FirstDrive"
	layer = 6
	_game = game
	_car = game.player_car
	_controls = _car.active_input() as LocalCarInput
	_rival = game.bots[0]
	_driver = GameMode.local_driver(game.options, 0)
	if _driver.is_empty():
		_driver = CarRoster.ORDER[0]


func _ready() -> void:
	add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.draw.connect(_draw)
	CarRoster.equip_signature(_game.player, _driver)
	_rack = SpecialWeapons.of(_game.player)
	_game.pickups.picked.connect(_picked)
	_rack.signature_ready.connect(_armed)
	_rack.fired.connect(_fired)
	_reset()


func _reset() -> void:
	_round = _game.round_index
	_peak = 0.0
	_game.pickups.reset()
	_place(START, Vector3(-30, 0.86, 80))
	_game.player.read_player_input = false
	_advance(Drill.HEAT)


func _place(at: Vector3, mark: Vector3) -> void:
	_rival.car.get_node("Brain").enabled = false
	_rival.read_player_input = false
	_rival.reset_for_round(Transform3D(Basis(Vector3.UP, PI), mark))
	_game.player.reset_for_round(Transform3D(Basis.IDENTITY, at))
	_game.cam.snap_to_target()


func _advance(next: Drill) -> void:
	stage = next
	_age = 0.0


func _picked(kind: String, by, _point: Vector3) -> void:
	if stage == Drill.HEAT and kind == "heat" and by == _game.player:
		_advance(Drill.BOOST)


func _range() -> void:
	# Cut back to the line with a clear, close target. A stationary firing
	# exercise lets either stick rest. All firing still uses the local bindings.
	_game.pickups.reset()
	_place(LINE, LINE + Vector3.FORWARD * 11)
	_car.input_enabled = false
	_game.player.read_player_input = true
	# Drydock requires real missing armor. Let Noor demonstrate the drain too.
	if _driver in ["scrap", "toxic"]:
		_game.player.health -= 35
	_advance(Drill.DAMAGE)


func _armed() -> void:
	if stage == Drill.DAMAGE:
		# End the first burst cleanly even if the player holds the trigger.
		_controls.clear_edges()
		_advance(Drill.SPECIAL)


func _fired(kind: String) -> void:
	if kind == "special" and stage == Drill.SPECIAL:
		_game.player.read_player_input = false
		_game.player.want_mg = false
		_game.player.want_rocket = false
		_advance(Drill.SALUTE)


func _physics_process(dt: float) -> void:
	if _round != _game.round_index:
		_reset()
	_age += dt
	match stage:
		Drill.HEAT, Drill.BOOST:
			_peak = maxf(_peak, _car.speed_kmh)
			if stage == Drill.BOOST and _car.nitro_active:
				_advance(Drill.RUNOUT)
			elif not _game.player.alive or _car.position.distance_to(START) > 126 or \
					(stage == Drill.HEAT and (_car.position.z < 40 or absf(_car.position.x) > 12)):
				_reset()
		Drill.RUNOUT:
			_peak = maxf(_peak, _car.speed_kmh)
			if _age > 0.78:
				_range()
		Drill.DAMAGE, Drill.SPECIAL:
			if not _game.player.alive:
				_range()
			# A player can keep shooting after arming. If that wrecks the
			# target, bring it back in range without stealing the earned charge.
			if not _rival.alive or _rival.car.position.distance_to(_car.position) > 14.0:
				_rival.reset_for_round(Transform3D(Basis(Vector3.UP, PI), LINE + Vector3.FORWARD * 11))
		Drill.SALUTE:
			if _age >= 3.6:
				_finish()
	_board.queue_redraw()


func _finish() -> void:
	_advance(Drill.DONE)
	_game.menu_enter_starts = false
	_game.flow.go(MatchState.LOBBY)
	_game.hud.hide()
	if invited():
		PASS.book().set_value("training", "first_drive", true)
		_saved = PASS.save() == OK
	_board.mouse_filter = Control.MOUSE_FILTER_STOP
	var first: Button
	var prev: Button
	for i in 3:
		var b := Button.new()
		var extra := "VIEW FULL GAME" if _game.options.get("demo", false) else "FLIGHT SCHOOL"
		b.text = ["PLAY FREE FOR ALL", extra, "MAIN MENU"][i]
		b.position = Vector2(626, 364 + i * 80)
		b.custom_minimum_size = Vector2(527, 65)
		b.add_theme_font_override("font", HudIcons.display_font())
		b.add_theme_font_size_override("font_size", 31)
		D.style_button(b)
		b.pressed.connect(_continue.bind(i))
		_board.add_child(b)
		if i == 0:
			first = b
		prev = b
	prev.focus_neighbor_bottom = first.get_path()
	first.focus_neighbor_top = prev.get_path()
	first.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if stage == Drill.DONE and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_continue(2)


func _continue(index: int) -> void:
	if _leaving:
		return
	if index == 1 and _game.options.get("demo", false):
		get_node("/root/SteamHub").view_full_game()
		return
	_leaving = true
	if index == 2:
		get_tree().change_scene_to_file("res://main.tscn")
		return
	var opts := SCHOOL.options() if index == 1 else {"mode": "deathmatch", "map": "safat", "autostart": true}
	for key in ["variant", "garage_ids", "garage_finishes"]:
		if _game.options.has(key):
			opts[key] = _game.options[key]
	MatchMenu.launch(get_tree(), opts)


func _draw() -> void:
	if stage in [Drill.RUNOUT, Drill.SALUTE]:
		return
	if stage == Drill.DONE:
		_draw_pass()
		return
	var number := 1
	var title := "COLLECT HEAT"
	var detail := "Drive straight through the flame on the runway."
	var keys := [_controls.label("drive_forward"), _controls.label("boost")]
	var verbs := ["GAS", "THEN BOOST"]
	var icon := "heat"
	var accent := D.GOLD
	var progress := 1.0 - clampf((_car.position.z - 49.0) / (START.z - 49.0), 0.0, 1.0)
	if stage == Drill.BOOST:
		title = "AFTERBURNER"
		detail = "Boost and rockets use Heat. Drift to earn more."
		keys = [_controls.label("boost")]
		verbs = ["HOLD TO BOOST"]
	elif stage == Drill.DAMAGE:
		number = 2
		title = "CHARGE YOUR SIGNATURE"
		detail = "Parked at the range. Aim with your nose. Deal 65 damage."
		keys = [_controls.label("mg_fire")]
		verbs = ["HOLD MACHINE GUN"]
		icon = "mg"
		progress = _rack.signature.charge / SIGNATURE.THRESHOLD
	elif stage == Drill.SPECIAL:
		number = 3
		var info := CarRoster.info(_driver)
		title = info.signature
		detail = info.effect
		# Prefer the direct key, then the short way from rockets on a pad.
		var choice := _controls.label("slot_7")
		if choice == "—":
			choice = _controls.label("weapon_prev")
		if choice == "—":
			choice = _controls.label("weapon_next")
		keys = [choice]
		verbs = ["SELECT SIGNATURE"]
		if _controls.loadout.selected == "special":
			keys = [_controls.label("weapon_fire")]
			verbs = ["RELEASE TRIGGER" if _controls.loadout.release_required else "FIRE SIGNATURE"]
		icon = "special"
		accent = D.ICE
		progress = 1.0
	if keys.has("—"):
		detail = "Missing binding. Open Settings from Pause."
		keys = [D.pad_label("START", _controls.prompt_device()) if _controls.prompt_device() >= 0 else "ESC"]
		verbs = ["PAUSE"]
	D.plate(_board, Rect2(275, 21, 730, 121), Color("081322f5"), 15)
	D.plate(_board, Rect2(270, 21, 92, 121), accent, 15)
	HudIcons.draw(_board, icon, Vector2(316, 69), 27, D.INK)
	D.type(_board, Vector2(285, 122), "0%d / 03" % number, 21, D.INK, true)
	D.type(_board, Vector2(390, 66), title, 35, D.IVORY, true)
	D.type(_board, Vector2(391, 96), detail, 18, D.IVORY)
	D.hint_row(_board, Vector2(680, 119), keys, verbs, accent, 19)
	_board.draw_rect(Rect2(371, 139, 615 * progress, 3), accent)


func _draw_pass() -> void:
	D.backdrop(_board)
	var info := CarRoster.info(_driver)
	D.fade(_board, Rect2(0, 0, 628, 720), Color(info.accent, 0.35), Color(info.accent, 0.0))
	FACES.figure(_board, _driver, Rect2(-90, 66, 698, 698), _age)
	D.fade(_board, Rect2(0, 475, 630, 245), Color(D.INK, 0.0), D.INK, false)
	D.slashes(_board, Vector2(74, 584), 47, 3, D.HOT)
	D.type(_board, Vector2(152, 630), info.driver, 59, D.IVORY, true)
	D.type(_board, Vector2(153, 667), info.district + "    /    " + info.name, 22, D.GOLD)
	D.type(_board, Vector2(628, 105), "SAFAT AIRFIELD     /     03 OF 03", 22, D.ICE)
	D.type(_board, Vector2(623, 185), "RUNWAY CLEAR", 78, D.IVORY, true)
	D.type(_board, Vector2(628, 243), "%d KM/H     /     %s" % [roundi(_peak), info.signature], 29, D.GOLD, true)
	D.type(_board, Vector2(628, 314), "Keep your driver. Fight four rivals at Safat.", 22, D.IVORY)
	var note := "Flight School teaches jumps, dodges and drifting."
	if _game.options.get("demo", false):
		note = "Return to the menu for Dust Crown and split screen."
	D.type(_board, Vector2(628, 631), note, 18, D.SOFT)
	if not _saved:
		D.type(_board, Vector2(628, 669), "Could not save training progress.", 18, D.HOT)

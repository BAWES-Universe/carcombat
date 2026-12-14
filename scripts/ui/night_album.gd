extends Control
## A local record sleeve for each driver. The same chapter reader opens on
## the podium and in the archive. Only Intermission can award a result.
signal cancelled
signal garage_requested(opts: Dictionary)

const D := preload("res://scripts/ui/ui_theme.gd")
const NIGHT := preload("res://scripts/game/night_shift.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
const FEATURE := Rect2(838, 145, 363, 84)
const DUEL := Rect2(60, 402, 438, 65)
const CUP := Rect2(60, 477, 438, 65)
const TWO_PLAYER := Rect2(905, 451, 313, 44)
const REPLAY := Rect2(905, 506, 313, 40)
const BACK := Rect2(42, 655, 150, 65)
var index := 0
var chapter := ""
const FACES := preload("res://scripts/ui/driver_faces.gd")
const RADIO := preload("res://scripts/audio/driver_radio.gd")
const ROLL := preload("res://scripts/ui/driver_lineup.gd")
const VIEW := Rect2(939, 91, 279, 43)
var lineup := false
var art: Texture2D
var age := 0.0
var _stick := false


static func feature(ci: Control) -> void:
	var on := FEATURE.has_point(ci.get_local_mouse_position())
	D.plate(ci, FEATURE, D.GOLD if on else Color("0b1424f9"), 11)
	var ink := D.INK if on else D.IVORY
	ci.draw_rect(Rect2(838, 145, 5, 84), D.HOT)
	D.type(ci, Vector2(855, 178), "NIGHT SHIFT", 30, ink, true)
	D.prompt(ci, Vector2(855, 205), "Y" if D.using_pad() else "N", "DRIVER STORIES", ink)
	for i in 3:
		var id: String = CarRoster.ORDER[posmod(PASS.value("last_driver") + i, CarRoster.ORDER.size())]
		FACES.badge(ci, id, Rect2(1034 + i * 53, 157, 59, 59))


func _ready() -> void:
	name = "NightShift"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	select(PASS.value("last_driver"))


func select(n: int) -> void:
	if art:
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -5)
	index = posmod(n, CarRoster.ORDER.size())
	var sleeve := "res://assets/night/%s.webp" % CarRoster.ORDER[index]
	art = load(sleeve) if ResourceLoader.exists(sleeve) else null
	age = 0
	RADIO.preview(self, CarRoster.ORDER[index])
	queue_redraw()


## The album is a story browser. Only the Garage confirms a driver or finish.
static func driver_duel(id: String) -> Dictionary:
	var home: Dictionary = NIGHT.CASES.get(id, {})
	var opponent: String = home.get("rival", CarRoster.ORDER[(CarRoster.ORDER.find(id) + 1) % CarRoster.ORDER.size()])
	return {"mode": "clash", "driver_duel": true, "variant": id, "rivals": [id, opponent],
		"map": home.get("map", MapRegistry.DEFAULT_ID), "kill_target": 3, "round_time": 120.0,
		"autostart": true, "bots": 0, "career": false}


func _open_garage(opts: Dictionary) -> void:
	RADIO.preview(self, "")
	_stick = false
	garage_requested.emit(opts)


func go_back() -> void:
	if lineup:
		lineup = false
		RADIO.preview(self, "")
	elif chapter.is_empty():
		cancelled.emit()
	else:
		chapter = ""
		AudioDirector.stop_ending()


func _exit_tree() -> void:
	if not chapter.is_empty():
		AudioDirector.stop_ending()


func _tab(i: int) -> Rect2:
	return Rect2(60 + 195 * (i - ROLL.start(index)), 572, 184, 76)


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadMotion and event.axis == JOY_AXIS_LEFT_X:
		if absf(event.axis_value) < 0.35:
			_stick = false
		elif chapter.is_empty() and not _stick and absf(event.axis_value) > 0.65:
			_stick = true
			select(index + signi(roundi(event.axis_value)))
			get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or event.is_echo():
		return
	var click: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
	var key: int = event.keycode if event is InputEventKey else 0
	var pad: int = event.button_index if event is InputEventJoypadButton else -1
	var id: String = CarRoster.ORDER[index]
	if event.is_action_pressed("ui_cancel"):
		go_back()
	elif not chapter.is_empty():
		if click or event.is_action_pressed("ui_accept"):
			if chapter == "win" and PASS.record(id, "cups"):
				chapter = "end"
				age = 0
				AudioDirector.play_ending()
			else:
				go_back()
	elif event.is_action_pressed("ui_left") or key == KEY_A:
		select(index - 1)
	elif event.is_action_pressed("ui_right") or key == KEY_D:
		select(index + 1)
	elif key == KEY_TAB or pad == JOY_BUTTON_LEFT_SHOULDER or (click and not lineup and VIEW.has_point(event.position)):
		lineup = not lineup
		RADIO.preview(self, id if lineup else "")
	elif lineup:
		if click and not BACK.has_point(event.position):
			var n := ROLL.at(event.position, index)
			if n < 0:
				return
			if n != index:
				select(n)
			else:
				go_back()
		elif event.is_action_pressed("ui_accept") or click:
			go_back()
		else:
			return
	elif event.is_action_pressed("ui_accept") or (click and DUEL.has_point(event.position)):
		if NIGHT.CASES.has(id):
			_open_garage(NIGHT.duel(id))
	elif key == KEY_C or pad == JOY_BUTTON_X or (click and CUP.has_point(event.position)):
		if NIGHT.CASES.has(id):
			_open_garage(PASS.checkpoint(id))
	elif key == KEY_F or pad == JOY_BUTTON_RIGHT_SHOULDER or (click and TWO_PLAYER.has_point(event.position)):
		_open_garage(driver_duel(id))
	elif key == KEY_R or pad == JOY_BUTTON_Y or (click and REPLAY.has_point(event.position)):
		if NIGHT.CASES.has(id) and PASS.has_wrap(id):
			RADIO.preview(self, "")
			chapter = "win" if PASS.record(id, "wins") else "end"
			age = 0
			AudioDirector.play_ending()
	elif click:
		if BACK.has_point(event.position):
			go_back()
		else:
			for i: int in ROLL.slots(index):
				if _tab(i).has_point(event.position):
					select(i)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	age += dt
	queue_redraw()


static func spread(ci: Control, image: Texture2D, age_s: float) -> void:
	var drift := 0.0 if UserSettings.reduced_motion else 12.0 * exp(-age_s * 0.65)
	if image:
		ci.draw_texture_rect(image, Rect2(-drift * 1.45, -drift * 0.5, 1280 + drift * 1.78, 720 + drift), false)
	else:
		D.backdrop(ci)
	D.fade(ci, Rect2(0, 0, 388, 720), D.INK, Color("0a0d1bf5"))
	D.fade(ci, Rect2(388, 0, 420, 720), Color("0a0d1bf5"), Color(D.INK, 0))
	D.fade(ci, Rect2(0, 405, 1280, 315), Color(D.INK, 0), D.INK, false)


static func _body(ci: Control, pos: Vector2, text: String, width: float, px: int) -> void:
	ci.draw_multiline_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, width, px, -1, D.IVORY,
		TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_START_EDGE_SPACES)


static func read(ci: Control, image: Texture2D, id: String, page: String, age_s: float, reward := "", views := []) -> void:
	var bio := CarRoster.info(id)
	var job: Dictionary = NIGHT.CASES[id]
	var tint: Color = bio.accent
	spread(ci, image, age_s)
	FACES.figure(ci, id, Rect2(658, 102, 528, 528), age_s)
	D.fade(ci, Rect2(556, 484, 724, 146), Color(D.INK, 0), D.INK, false)
	ci.draw_rect(Rect2(0, 0, 1280, 30), D.INK)
	ci.draw_rect(Rect2(0, 630, 1280, 90), D.INK)
	var label := "FINAL CALL    /    EPILOGUE" if page == "end" else "RIVAL DEFEATED"
	D.slashes(ci, Vector2(65, 98), 26, 3, tint)
	D.type(ci, Vector2(118, 122), label, 21, tint, true)
	D.type(ci, Vector2(60, 209), bio.driver, 94, D.IVORY, true)
	D.type(ci, Vector2(65, 254), job.title, 36, tint, true)
	_body(ci, Vector2(66, 319), job[page], 462, 23)
	D.type(ci, Vector2(66, 598), "KUWAIT     /     " + bio.district, 20, tint, true)
	D.type(ci, Vector2(66, 686), reward if reward else "NIGHT SHIFT     /     DRIVER ARCHIVE", 23, D.GOLD, true)
	if views:
		D.pair_prompt(ci, Vector2(1100, 677), views, "ENTER", "A", "CONTINUE", D.IVORY)
	else:
		D.prompt(ci, Vector2(1020, 677), "A" if D.using_pad() else "ENTER", "CONTINUE", D.IVORY)


func _draw() -> void:
	if lineup:
		ROLL.draw(self, index, age)
		return
	var id: String = CarRoster.ORDER[index]
	if not chapter.is_empty():
		read(self, art, id, chapter, age)
		return
	var bio := CarRoster.info(id)
	var job: Dictionary = NIGHT.CASES.get(id, {})
	var tint: Color = bio.accent
	var pad := D.using_pad()
	spread(self, art, age)
	FACES.figure(self, id, Rect2(555, 67, 505, 505), age)
	D.fade(self, Rect2(520, 394, 577, 178), Color(D.INK, 0), D.INK, false)
	D.slashes(self, Vector2(60, 38), 27, 3, D.HOT)
	D.type(self, Vector2(114, 63), "NIGHT SHIFT", 33, D.IVORY, true)
	D.type(self, Vector2(312, 62), "DRIVER    %02d / %02d" % [index + 1, CarRoster.ORDER.size()], 17, D.SOFT)
	D.plate(self, Rect2(60, 100, 109, 99), Color(tint, 0.16))
	HudIcons.draw_emblem(self, bio.emblem, Vector2(114, 149), 38, tint)
	D.type(self, Vector2(189, 154), bio.driver, 70, D.IVORY, true)
	D.type(self, Vector2(192, 190), "#%02d   %s    /    %s" % [bio.number, bio.name, bio.district], 23, tint, true)
	draw_rect(Rect2(60, 218, 438, 3), tint)
	if job.is_empty():
		D.type(self, Vector2(60, 263), bio.district, 33, tint, true)
		_body(self, Vector2(60, 297), bio.story, 446, 20)
	else:
		D.type(self, Vector2(60, 263), job.title, 33, tint, true)
		_body(self, Vector2(60, 297), job.pitch, 446, 20)
		var best := PASS.record(id, "fastest")
		var duel: String = "DUEL    /    " + CarRoster.info(job.rival).driver
		var arena := MapRegistry.get_def(job.map).display_name.to_upper()
		var gift: String = SpecialWeapons.WEAPONS[job.gift].name
		_action(DUEL, "A" if pad else "ENTER", duel, arena + "    +    " + gift, tint, true)
		var resume := PASS.checkpoint(id)
		var title := "FINAL CALL    /    %d OF 3" % (resume.tour + 1)
		var task := "20 POINTS FOR THE ENDING" if not resume.tour else "RESUME    /    %d PTS    /    %s" % [resume.points, resume.place]
		_action(CUP, "X" if pad else "C", title, task, tint, false)
		var note := "WIN THE DUEL TO UNLOCK NIGHT PAINT"
		if PASS.has_wrap(id):
			note = "NIGHT PAINT UNLOCKED"
		if best:
			note = ("CLEAN    /    " if PASS.record(id, "clean") else "") + "BEST    " + NIGHT.time_label(best)
		var banner := Rect2(848, 38, 370, 45)
		D.plate(self, banner, Color("090f18ed"), 8)
		draw_string(HudIcons.display_font(), Vector2(848, 68), note, HORIZONTAL_ALIGNMENT_CENTER, 370, 21, tint)
	D.plate(self, TWO_PLAYER, Color("172839f9"), 7)
	D.prompt(self, TWO_PLAYER.position + Vector2(28, 22), "RB" if pad else "F", "DRIVER DUEL    /    2P", D.IVORY)
	if NIGHT.CASES.has(id) and PASS.has_wrap(id):
		D.plate(self, REPLAY, Color("090f18ef"), 6)
		var page := "REPLAY STORIES" if PASS.record(id, "cups") else "REPLAY DUEL STORY"
		D.prompt(self, REPLAY.position + Vector2(28, 20), "Y" if pad else "R", page, D.GOLD)
	D.plate(self, VIEW, Color("090f18ed"), 7)
	D.prompt(self, VIEW.position + Vector2(23, 22), "LB" if pad else "TAB", "MEET THE DRIVERS", D.GOLD)
	if id == "police":
		var hint := "PEARL RUN    /    COMPLETE" if PASS.value("pearl_run") else "PEARL RUN    /    FIND THE SHELL UNDER THE SOUQ"
		D.plate(self, Rect2(609, 400, 609, 37), D.INK)
		D.type(self, Vector2(636, 425), hint, 18, D.ICE, true)
	for i: int in ROLL.slots(index):
		var v: String = CarRoster.ORDER[i]
		var b := CarRoster.info(v)
		var box := _tab(i)
		var p := box.position
		var active := index == i
		var hover := box.has_point(get_local_mouse_position())
		var ink := D.INK if active else D.IVORY
		D.plate(self, box, tint if active else Color("374352" if hover else "162233"), 9)
		FACES.badge(self, v, Rect2(p + Vector2(6, 6), Vector2(64, 64)))
		D.type(self, p + Vector2(76, 33), b.driver, 22, ink, true)
		for j in 3:
			var got: bool = PASS.record(v, ["wins", "clean", "cups"][j]) > 0
			HudIcons.draw(self, ["skull", "star", "crown"][j], p + Vector2(86 + 31 * j, 54), 10,
				(ink if active else D.GOLD) if got else Color(ink, 0.28))
	D.prompt(self, Vector2(60, 686), "B" if pad else "ESC", "BACK")
	D.prompt(self, Vector2(218, 686), "D-PAD" if pad else "LEFT / RIGHT", "DRIVER")
	for j in 3:
		var x := [612, 801, 1011][j] as int
		HudIcons.draw(self, ["skull", "star", "crown"][j], Vector2(x, 685), 12, D.GOLD)
		D.type(self, Vector2(x + 22, 691), ["DUEL WIN", "CLEAN  2 – 0", "CUP CHAMPION"][j], 18, D.IVORY, true)


func _action(r: Rect2, key: String, title: String, subtitle: String, tint: Color, primary: bool) -> void:
	var hover := r.has_point(get_local_mouse_position())
	var light := primary or hover
	var ink := D.INK if light else D.IVORY
	D.plate(self, r, (D.IVORY if hover else tint) if light else Color("273244"), 9)
	D.prompt(self, r.position + Vector2(14, 33), key, "", ink)
	D.type(self, r.position + Vector2(103, 31), title, 26, ink, true)
	D.type(self, r.position + Vector2(103, 52), subtitle, 16, ink if light else D.SOFT)

extends RefCounted
## Two independent picks. Device ownership mirrors SeatInput, including
## keeping the surviving pad in its seat after a disconnect.
const D := preload("res://scripts/ui/ui_theme.gd")
const FACES := preload("res://scripts/ui/driver_faces.gd")
const NIGHT := preload("res://scripts/game/night_shift.gd")
const BACK := Rect2(40, 648, 160, 72)
const CONFIRM := Rect2(202, 557, 236, 55)
const ARROWS := [Rect2(38, 420, 72, 100), Rect2(528, 420, 72, 100)]
var choices := []
var pair: Array[int] = []
var locked := [false, false]
var ages := [0.0, 0.0]
var _sticks := [false, false]
var _covers := [null, null]
var _desktop := true
var _launching := false


func _init(home: int) -> void:
	var id: String = CarRoster.ORDER[home]
	choices = [home, CarRoster.ORDER.find(NIGHT.CASES[id].rival)]
	for i in 2:
		_choose(i, 0)
	connect_pads(Input.get_connected_joypads())
	_desktop = not D.using_pad() or pair[0] < 0


func connect_pads(pads: Array) -> void:
	var active := SeatInput.allocate(pads, pair)
	if active == pair:
		return
	for i in pair.size():
		if active[i] != pair[i]:
			locked[i] = false
			_sticks[i] = false
	pair = active


func _choose(i: int, dir: int) -> void:
	ages[i] = 0.0
	choices[i] = posmod(choices[i] + dir, CarRoster.ORDER.size())
	_covers[i] = load("res://assets/night/%s.webp" % CarRoster.ORDER[choices[i]])
	if dir:
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -6.0)


func options() -> Dictionary:
	var first: String = CarRoster.ORDER[choices[0]]
	var second: String = CarRoster.ORDER[choices[1]]
	return {"mode": "clash", "rivals": [first, second], "map": NIGHT.CASES[first].map,
		"devices": pair.duplicate(), "autostart": true, "kill_target": 3, "round_time": 120.0,
		"bots": 0, "career": false}


## Returns "leave" or "start" once. A second press can unready a waiting seat.
func handle(event: InputEvent) -> String:
	if _launching:
		return ""
	var pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	var i := pair.find(event.device) if pad else 0
	if i < 0 or (pad and event.device < 0):
		return ""
	var step := 0
	var confirm := false
	if event is InputEventJoypadMotion:
		if event.axis != JOY_AXIS_LEFT_X:
			return ""
		if absf(event.axis_value) < 0.35:
			_sticks[i] = false
		if absf(event.axis_value) <= 0.65 or _sticks[i]:
			return ""
		_sticks[i] = true
		step = signi(roundi(event.axis_value))
	elif not event.is_pressed() or event.is_echo():
		return ""
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if BACK.has_point(event.position):
			return "leave"
		confirm = CONFIRM.has_point(event.position)
		for side in 2:
			if ARROWS[side].has_point(event.position):
				step = side * 2 - 1
	elif event.is_action_pressed("ui_cancel"):
		if locked[i]:
			locked[i] = false
			return ""
		return "leave"
	else:
		confirm = event.is_action_pressed("ui_accept")
		var key: int = event.keycode if event is InputEventKey else 0
		if event.is_action_pressed("ui_left") or key == KEY_A:
			step = -1
		elif event.is_action_pressed("ui_right") or key == KEY_D:
			step = 1
	if i == 0 and (step or confirm):
		_desktop = not pad
	if confirm:
		locked[i] = not locked[i]
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -4.0)
		if locked[0] and locked[1] and pair[1] >= 0:
			_launching = true
			return "start"
	elif step and not locked[i]:
		_choose(i, step)
	return ""


func draw(ci: Control) -> void:
	for i in 2:
		var id: String = CarRoster.ORDER[choices[i]]
		var bio := CarRoster.info(id)
		var tint: Color = FurnaceBay.COLORS[i].lightened(0.19)
		var pad := i == 1 or (not _desktop and pair[0] >= 0)
		var x := 640 * i
		ci.draw_texture_rect_region(_covers[i], Rect2(x, 0, 640, 720), Rect2(550, 0, 640, 720))
		D.fade(ci, Rect2(x, 112, 640, 380), Color(D.INK, 0.05), D.INK, false)
		ci.draw_rect(Rect2(x, 492, 640, 228), D.INK)
		ci.draw_circle(Vector2(x + 320, 237), 121, Color(bio.accent, 0.40), true, -1, true)
		for j in 3:
			ci.draw_line(Vector2(x + 417 + 23 * j, 98), Vector2(x + 290 + 23 * j, 344), Color(tint, 0.42), 12, true)
		FACES.figure(ci, id, Rect2(x + 192, 84, 256, 256), ages[i])
		D.fade(ci, Rect2(x, 280, 640, 68), Color(D.INK, 0), D.INK, false)
		ci.draw_rect(Rect2(x, 348, 640, 144), D.INK)
		D.plate(ci, Rect2(x + 278, 315, 84, 37), tint)
		_text(ci, x, 342, "P%d" % (i + 1), 28, D.INK)
		_text(ci, x, 410, bio.driver, 62, D.IVORY)
		_text(ci, x, 449, bio.name + "    /    " + bio.signature, 26, tint)
		ci.draw_string(ThemeDB.fallback_font, Vector2(x, 482), bio.effect, HORIZONTAL_ALIGNMENT_CENTER, 640, 19, D.IVORY)
		for j in CarRoster.ORDER.size():
			var bar := Rect2(x + 186 + 46 * j, 511, 38, 5)
			ci.draw_rect(bar, tint if j == choices[i] else Color(D.IVORY, 0.28))
		if i == 1 and pair[1] < 0:
			_text(ci, x, 592, "CONNECT A CONTROLLER FOR P2", 26, D.GOLD)
			continue
		var button := Rect2(CONFIRM.position + Vector2(x, 0), CONFIRM.size)
		D.plate(ci, button, tint if locked[i] else Color("223349"))
		if not locked[i]:
			for side in 2:
				var at: Vector2 = ARROWS[side].get_center() + Vector2(x, 0)
				D.PADS.draw_key(ci, at, ["D-LEFT", "D-RIGHT"][side] if pad else ["A", "D"][side], tint, 42)
		var key := "A" if pad else "ENTER"
		D.prompt(ci, button.position + Vector2(30, 27), key, "READY!" if locked[i] else "LOCK IN",
			D.INK if locked[i] else tint, pair[i])
	ci.draw_line(Vector2(640, 0), Vector2(640, 633), D.GOLD, 3)
	ci.draw_rect(Rect2(0, 0, 1280, 78), Color("090f18ed"))
	D.slashes(ci, Vector2(53, 22), 30, 3, D.HOT)
	D.type(ci, Vector2(109, 53), "COUCH RIVALS", 39, D.IVORY, true)
	var arena := MapRegistry.get_def(options().map)
	D.type(ci, Vector2(555, 49), "P1 HOME    /    " + arena.display_name.to_upper(), 24, D.GOLD, true)
	D.type(ci, Vector2(1050, 49), "FIRST TO 3 KOs", 24, D.IVORY, true)
	ci.draw_rect(Rect2(0, 639, 1280, 1), D.SOFT)
	D.prompt(ci, Vector2(54, 681), "B" if D.using_pad() else "ESC", "BACK")
	D.type(ci, Vector2(382, 687), "EQUAL SPEED AND ARMOR     /     DEAL DAMAGE TO CHARGE YOUR SIGNATURE", 19, D.SOFT, true)


func _text(ci: Control, x: int, y: int, msg: String, px: int, color: Color) -> void:
	ci.draw_string(HudIcons.display_font(), Vector2(x, y), msg, HORIZONTAL_ALIGNMENT_CENTER, 640, px, color)

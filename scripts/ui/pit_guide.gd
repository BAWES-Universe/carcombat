extends Control
## The live control reference uses the same actions for solo and both split-screen seats.
signal cancelled
signal garage_requested(opts: Dictionary)
const D := preload("res://scripts/ui/ui_theme.gd")
const SELECTOR := preload("res://scripts/input/weapon_selector.gd")
const LABELS := preload("res://scripts/ui/supply_labels.gd")
const RELEASE := preload("res://scripts/release_info.gd")
const DRIVE := [
	["Throttle", "drive_forward"],
	["Brake / reverse", "drive_back"],
	["Steer", "steer_left", "steer_right"],
	["Jump / flip", "jump"],
	["Boost", "boost"],
	["Drift / air roll", "powerslide"],
	["Pitch down / up", "air_pitch_down", "air_pitch_up"],
	["Roll left / right", "air_roll_left", "air_roll_right"],
	["Field map", "field_map"],
	["Armor / speed / damage", "upgrade_1", "upgrade_2", "upgrade_3"],
	["Hold for cursor", "free_cursor"],
]
const COMBAT := [
	["Hold machine gun", "mg_fire"],
	["Fire selected", "weapon_fire"],
	["Next weapon", "weapon_next"],
	["Previous weapon", "weapon_prev"],
	["Swap to last", "weapon_last"],
	["Target / ball cam", "cam_target"],
	["Hold rear view", "cam_rear"],
	["Center view", "cam_center"],
	["Look left / right", "cam_look_left", "cam_look_right"],
	["Look up / down", "cam_look_up", "cam_look_down"],
	["Pause", "pause"],
]
const CARDS := [
	["mg", "Fire alongside any weapon.", "No Heat or ammo cost."],
	["rocket", "Each launch costs 20 Heat.", "Save some for a getaway."],
	["heat", "Fuels boost and rockets.", "Drifting also builds Heat."],
	["homing", "Carry up to 8 seekers.", "Dodge across their path."],
	["power", "One shot. Lead your mark.", "Pickup gives +25 charge."],
	["freeze", "Stop a car for 1.3 s.", "Then 4.5 s stun immunity."],
	["napalm", "14 on entry, then burns.", "Swerve or jump at speed."],
	["mines", "Arm behind you in 0.8 s.", "Jump clear or swerve."],
	["shield", "Blocks hits and Freeze.", "Storm damage still gets in."],
	["repair", "Patch up lost armor.", "Drive over it while hurt."],
	["salvage", "Wrecks drop brass nuts.", "Buy armor, speed or damage."],
	["special", "Deal 65 damage to charge.", "Escape the warning ring."]
]
var _guide := false
var _toggle: Button
var _pad_count := -1
var _last_device := -1
var _preview: Button
var _seat := 0
var _pad_id := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var close := _action("BACK", Vector2(60, 626), 132)
	close.pressed.connect(go_back)
	# Steam handles its own updates. No external browser needed on Deck.
	var demo := preload("res://scripts/ui/demo_sampler.gd").enabled
	if not OS.has_feature("steam") and not demo:
		var updates := _action("RELEASES", Vector2(1033, 626), 185)
		updates.pressed.connect(func(): OS.shell_open(RELEASE.DOWNLOADS))
	_preview = _action("", Vector2(695, 23), 222)
	_preview.pressed.connect(_switch_preview)
	_update_preview()
	_toggle = _action("PICKUP GUIDE", Vector2(204, 626), 237)
	_toggle.pressed.connect(_toggle_guide)
	var training := _action("FIRST DRIVE", Vector2(453, 626), 386 if demo else 222)
	training.pressed.connect(func(): garage_requested.emit(preload("res://scripts/game/first_drive.gd").options()))
	var primary := training
	if not demo:
		primary = _action("SAFAT FLIGHT SCHOOL", Vector2(687, 626), 334)
		primary.pressed.connect(func(): garage_requested.emit(preload("res://scripts/game/runway_drills.gd").options()))
	visibility_changed.connect(func():
		if is_visible_in_tree():
			primary.grab_focus()
	)
	primary.grab_focus()


func _action(text: String, at: Vector2, w: float) -> Button:
	var b := Button.new()
	b.text = text
	D.style_button(b)
	b.position = at
	b.size = Vector2(w, 52)
	add_child(b)
	return b


func _process(_delta: float) -> void:
	# Bindings can only be edited once this page is closed.
	var count := Input.get_connected_joypads().size()
	var device := D.PADS.active_device()
	if _pad_count != count or _last_device != device:
		_pad_count = count
		_last_device = device
		var pads := Input.get_connected_joypads()
		if count > 1 and device in [pads[0], pads[1]]:
			_seat = pads.find(device)
		_update_preview()


func _switch_preview() -> void:
	_seat = 1 - _seat
	_update_preview()


## One connected controller drives P1 solo and P2 on the couch. Let players
## inspect either profile even before connecting the second controller.
func _update_preview() -> void:
	var pads := Input.get_connected_joypads()
	var distinct := pads.size() > 1 or not UserSettings.p2_layout.is_empty()
	if not distinct:
		_seat = 0
	_pad_id = -1 if pads.is_empty() else pads[mini(_seat, pads.size() - 1)]
	_preview.visible = distinct and not _guide
	_preview.text = "PREVIEW  P%d  PAD" % (2 - _seat)
	queue_redraw()


func _pad_key(action: String) -> String:
	return D.pad_label(UserSettings.pad_label(action, _seat), _pad_id)


func go_back() -> void:
	if _guide:
		_toggle_guide()
	else:
		cancelled.emit()


func _toggle_guide() -> void:
	_guide = not _guide
	_toggle.text = "CONTROLS" if _guide else "PICKUP GUIDE"
	_toggle.grab_focus()
	_update_preview()


func _draw() -> void:
	D.backdrop(self)
	if _guide:
		_draw_guide()
		return
	D.heading(self, "CONTROLS", "CHANGE BINDINGS IN SETTINGS     /     " + RELEASE.version())
	var hint := "FIRE BOTH AT ONCE"
	if not _preview.visible:
		hint += "    /    PICKUPS FILL THE FIRST OPEN SLOT"
	D.type(self, Vector2(349, 58), hint, 19, D.GOLD, true)
	_draw_slots()
	_draw_bank(60, "WEAPONS  /  VIEW", COMBAT)
	_draw_bank(649, "DRIVE  /  GEAR", DRIVE)
	var pads := Input.get_connected_joypads()
	var help := "P1 uses the keyboard and mouse. Connect a controller for P2."
	if pads.size() == 1:
		help = "P1 uses the keyboard and mouse. P2 has the controller."
	elif pads.size() >= 2:
		help = "P1 has the first controller or keyboard and mouse. P2 has the second controller."
	D.type(self, Vector2(72, 599), "SPLIT SCREEN", 20, D.GOLD, true)
	D.type(self, Vector2(218, 599), help, 19, D.IVORY)


func _draw_slots() -> void:
	# Avoid assigning a fixed pickup icon to a slot in the controls guide.
	for i in SELECTOR.SLOTS.size() + 1:
		var kind: String = {0: "mg", 1: "rocket", 7: "special"}.get(i, "")
		var action: String = "mg_fire" if i == 0 else SELECTOR.SLOTS[i - 1]
		var color := HudIcons.color_for(kind) if kind else D.ICE
		var origin := Vector2(60 + i * 146, 104)
		D.plate(self, Rect2(origin, Vector2(138, 99)), Color("493426") if i == 0 else Color("1d3044"), 10)
		D.fade(self, Rect2(origin + Vector2(9, 0), Vector2(119, 91)), Color(color, 0.11), Color(color, 0), false)
		draw_rect(Rect2(origin + Vector2(10, 0), Vector2(128, 3)), color)
		if kind:
			LABELS.draw(self, kind, origin + Vector2(94, 39), 30)
		else:
			var p := origin + Vector2(94, 39)
			draw_arc(p, 23, 0, TAU, 32, Color(D.ICE, 0.36), 2, true)
			for axis in [Vector2.RIGHT, Vector2.DOWN]:
				draw_line(p - axis * 10, p + axis * 10, D.ICE, 3, true)
		var pad := _pad_key(action)
		var direct := pad != "—"
		_chips(origin + Vector2(33, 24 if direct else 39), [UserSettings.keyboard_label(action)], D.GOLD, 56)
		if direct:
			_chips(origin + Vector2(33, 55), [pad], D.ICE, 56)
		var title := LABELS.title(kind).get_slice("  ", 0) if kind else "PICKUP SLOT %d" % i
		draw_string(HudIcons.display_font(), origin + Vector2(0, 89), title, HORIZONTAL_ALIGNMENT_CENTER, 138, 18, color.lightened(0.25))


func _draw_bank(x: float, title: String, rows: Array) -> void:
	D.type(self, Vector2(x + 12, 237), title, 21, D.IVORY, true)
	var pad_title := "PLAYSTATION" if D.PADS.is_playstation(_pad_id) else "CONTROLLER"
	if _preview.visible:
		pad_title = "P%d  /  %s" % [_seat + 1, pad_title]
	var keys_title := "P1  /  KEYS + MOUSE" if _preview.visible else "KEYS  /  MOUSE"
	for pair in [[288, keys_title, D.GOLD], [471, pad_title, D.ICE]]:
		draw_string(HudIcons.display_font(), Vector2(x + pair[0] - 90, 237), pair[1], HORIZONTAL_ALIGNMENT_CENTER, 180, 17, pair[2])
	for i in rows.size():
		var row: Array = rows[i]
		var y := 262 + i * 29
		if i % 2 == 0:
			D.plate(self, Rect2(x, y - 14, 570, 29), Color("213045"), 5)
		D.type(self, Vector2(x + 12, y + 6), row[0], 17, D.IVORY)
		var keyboard := []
		var pad := []
		var actions := row.slice(1)
		if (row[1] == "air_pitch_down" and UserSettings.invert_y) or (row[1] == "cam_look_up" and UserSettings.stick_invert_y):
			actions.reverse()
		for action in actions:
			if action == "pause":
				keyboard.append("ESC")
				pad.append(D.pad_label("START", _pad_id))
				continue
			var key := UserSettings.keyboard_label(action)
			if key != "—":
				keyboard.append(key)
			var button := _pad_key(action)
			if button != "—":
				pad.append(button)
		if row[1].begins_with("cam_look_"):
			keyboard.push_front("MOUSE")
		_chips(Vector2(x + 288, y), keyboard, D.GOLD, 166)
		_chips(Vector2(x + 471, y), pad, D.ICE, 184)


## Keep long localized or remapped keys inside their own column.
func _chips(at: Vector2, keys: Array, tint: Color, space: float) -> void:
	if keys.is_empty():
		draw_line(at + Vector2(-8, 0), at + Vector2(8, 0), Color(D.SOFT, 0.5), 2)
		return
	var h := 24.0
	var span := 0.0
	while h >= 12:
		span = (keys.size() - 1) * 6.0
		for key in keys:
			span += D.PADS.width(key, h)
		if span <= space or h == 12:
			break
		h -= 1
	var left := at.x - span * 0.5
	for key in keys:
		var w := D.PADS.width(key, h)
		D.PADS.draw_key(self, Vector2(left + w * 0.5, at.y), key, tint, h)
		left += w + 6


func _draw_guide() -> void:
	D.heading(self, "PICKUP GUIDE", "DRIVE OVER LIT PADS    /    EMPTY PADS COUNT DOWN TO REFILL")
	for i in CARDS.size():
		var card: Array = CARDS[i]
		var kind: String = card[0]
		var tint := D.GOLD if kind == "salvage" else HudIcons.color_for(kind)
		var pos := Vector2(60 + i % 3 * 390, 109 + floori(i / 3.0) * 115)
		D.plate(self, Rect2(pos, Vector2(379, 105)), Color("172536"), 10)
		D.fade(self, Rect2(pos + Vector2(11, 1), Vector2(105, 103)), Color(tint, 0.16), Color(tint, 0))
		LABELS.draw(self, kind, pos + Vector2(56, 53), 42)
		D.type(self, pos + Vector2(109, 34), LABELS.title(kind), 26, tint.lightened(0.14), true)
		D.type(self, pos + Vector2(109, 61), card[1], 17, D.IVORY)
		D.type(self, pos + Vector2(109, 84), card[2], 17, D.IVORY)
	var keys := []
	for action in ["mg_fire", "weapon_next", "weapon_fire", "powerslide", "boost"]:
		keys.append(_pad_key(action) if D.using_pad() else UserSettings.keyboard_label(action))
	D.hint_row(self, Vector2(640, 591), keys,
		["HOLD MG", "NEXT WEAPON", "FIRE SELECTED", "DRIFT TO CHARGE", "BOOST"], D.GOLD, 17)

extends Control
## Live, device-aware control reference. Single-seat remaps and shared
## keyboard bindings differ, so display them in separate columns.
signal cancelled
const D := preload("res://scripts/ui/ui_theme.gd")
const LABELS := preload("res://scripts/ui/supply_labels.gd")
const RELEASE := preload("res://scripts/release_info.gd")
const ROWS := [
	["Throttle", "drive_forward", "R2", "W", "UP"],
	["Brake / reverse", "drive_back", "L2", "S", "DOWN"],
	["Steer", "steer_left", "LEFT STICK", "A  D", "LEFT  RIGHT"],
	["Jump / flip", "jump", "A", "SPACE", "L"],
	["Boost", "boost", "B", "SHIFT", "K"],
	["Powerslide", "powerslide", "X", "CTRL", "J"],
	["Primary", "mg_fire", "LB", "F", "U"],
	["Rocket", "rocket_fire", "Y", "G", "O"],
	["Special", "special_fire", "RB", "E", "Y"],
	["Cycle special", "special_next", "D-RIGHT", "Q", "H"],
	["Target / ball cam", "", "R3", "C", "I"],
	["Pause", "", "START", "ESC", "ESC"]
]

const CARDS := [
	["mg", "Hold fire to keep shooting.", "No Heat or ammo cost."],
	["rocket", "Each launch costs 20 Heat.", "Save some for a getaway."],
	["heat", "Fuels boost and rockets.", "Drifting also builds Heat."],
	["homing", "Face a rival before firing.", "The missile follows turns."],
	["power", "One heavy blast.", "Equips right away."],
	["freeze", "Stop a rival in their tracks.", "Follow up before they thaw."],
	["napalm", "Lob a firebomb ahead.", "Flames block the road."],
	["mines", "Drop a mine behind you.", "Lure a chaser over it."],
	["shield", "Stops incoming hits.", "Storm damage still gets in."],
	["repair", "Patch up lost armor.", "Drive over it while hurt."],
	["salvage", "Wrecks drop brass nuts.", "Buy armor, speed or damage."],
	["special", "Deal 65 damage to charge", "your driver's skill offline."]
]
var _guide := false
var _toggle: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var close := _action("BACK", Vector2(60, 626), 179)
	close.pressed.connect(go_back)
	var updates := _action("RELEASES", Vector2(1014, 626), 205)
	updates.pressed.connect(func(): OS.shell_open(RELEASE.DOWNLOADS))
	_toggle = _action("PICKUP GUIDE", Vector2(257, 626), 285)
	_toggle.pressed.connect(_toggle_guide)
	var school := _action("SAFAT FLIGHT SCHOOL", Vector2(560, 626), 436)
	school.pressed.connect(func(): MatchMenu.launch(get_tree(), preload("res://scripts/game/runway_drills.gd").options()))
	school.grab_focus()


func _action(text: String, at: Vector2, w: float) -> Button:
	var b := Button.new()
	b.text = text
	D.style_button(b)
	b.position = at
	b.size = Vector2(w, 52)
	add_child(b)
	return b


func _process(_delta: float) -> void:
	queue_redraw()


func go_back() -> void:
	if _guide:
		_toggle_guide()
	else:
		cancelled.emit()


func _toggle_guide() -> void:
	_guide = not _guide
	_toggle.text = "CONTROLS" if _guide else "PICKUP GUIDE"
	_toggle.grab_focus()
	queue_redraw()


func _key(action: String) -> String:
	return UserSettings.key_label(UserSettings.display_key(action))


func _draw() -> void:
	D.backdrop(self)
	if _guide:
		_draw_guide()
		return
	var sony := D.PADS.is_playstation()
	D.heading(self, "CONTROLS", "JUNKYARD HEAT    /    " + RELEASE.version())
	for pair in [
		[79, "ACTION"],
		[345, "PLAYSTATION" if sony else "CONTROLLER"],
		[582, "SOLO KEYS"],
		[801, "COUCH   /   P1"],
		[1024, "COUCH   /   P2"]
	]:
		D.type(self, Vector2(pair[0], 131), pair[1], 17, D.GOLD, true)
	for i in ROWS.size():
		var row: Array = ROWS[i]
		var action: String = row[1]
		var key: String = _key(action) if action else row[3]
		var pad: String = UserSettings.pad_label(action) if action else row[2]
		if i <= 2:
			pad = ["RT", "LT", "LEFT STICK"][i]
		if i == 2:
			key += "   " + _key("steer_right")
		if i == 11:
			key = "ESC / P"
		var y := 165 + i * 34
		if i % 2 == 0:
			D.plate(self, Rect2(61, y - 22, 1155, 34), Color("213045"), 6)
		D.type(self, Vector2(79, y), row[0], 18, D.IVORY)
		D.PADS.draw_key(self, Vector2(408, y - 6), D.pad_label(pad), D.IVORY, 25)
		D.type(self, Vector2(582, y), key.to_upper(), 17, D.IVORY)
		D.type(self, Vector2(801, y), row[3], 17, D.ICE)
		D.type(self, Vector2(1024, y), row[4], 17, D.HOT)
	var pads := Input.get_connected_joypads()
	var help := "Couch play    /    Use both sides of the keyboard or connect controllers."
	if pads.size() == 1:
		help = "Couch play    /    P1 uses the keyboard. P2 has the controller."
	if pads.size() >= 2:
		help = "Couch play    /    First controller is P1. Second controller is P2."
	D.type(self, Vector2(76, 589), help, 19, D.GOLD)
	var center := "" if UserSettings.key_overrides.values().has(KEY_V) else "       V  /  Center view"
	D.type(self, Vector2(76, 613), "Mouse  /  Look around" + center + "       Left  /  Primary       Right  /  Rocket"
		+ "       Middle  /  Special       Wheel  /  Cycle       Hold Alt  /  Click upgrades", 17, D.ICE)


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
	D.hint_row(self, Vector2(640, 591),
		[D.action_label("special_next"), D.action_label("special_fire"), D.action_label("powerslide"), D.action_label("boost")],
		["CYCLE SPECIALS", "FIRE SELECTED", "DRIFT TO CHARGE", "BOOST"], D.GOLD, 17)

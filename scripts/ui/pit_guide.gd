extends Control
## Live, device-aware control reference. Single-seat remaps and shared
## keyboard bindings differ, so display them in separate columns.
signal cancelled
const D := preload("res://scripts/ui/ui_theme.gd")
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


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var close := _action("BACK", Vector2(60, 626), 179)
	close.pressed.connect(func(): cancelled.emit())
	var updates := _action("RELEASES", Vector2(1014, 626), 205)
	updates.pressed.connect(func(): OS.shell_open(RELEASE.DOWNLOADS))
	var school := _action("SAFAT FLIGHT SCHOOL", Vector2(355, 626), 480)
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
	cancelled.emit()


func _key(action: String) -> String:
	return UserSettings.key_label(UserSettings.display_key(action))


func _draw() -> void:
	D.backdrop(self)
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

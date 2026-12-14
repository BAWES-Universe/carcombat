extends Control
## Four local tickets, the same Garage and the full match rules. The export
## feature is the only switch. No launch argument or saved profile can opt in.
signal selected(options: Dictionary)
signal settings
signal controls
signal quit

const D := preload("res://scripts/ui/ui_theme.gd")
const FIRST := preload("res://scripts/game/first_drive.gd")
const BADGE := Rect2(984, 40, 229, 51)
const MAPS := ["safat", "wafra", "safat", "furnace"]
const TITLES := ["FIRST DRIVE", "DUST CROWN", "FREE FOR ALL", "HEATBALL"]
const TAGS := ["LEARN COMBAT", "16-CAR ROYALE", "4 RIVALS", "CAR SOCCER"]
const RULES := [
	"Boost, earn a signature and fire it.",
	"Escape the storm. Last car wins.",
	"Race four rivals to the most knockouts.",
	"Boost into the ball to score."
]
static var enabled := OS.has_feature("steam_demo")
var split := false
var tickets: Array[Button] = []
var last: Button
var _index := 0
var _toggle: Button
var _thumbs := {}


## Whitelist the demo's destinations at scene entry too. This keeps alternate
## routes such as replays, saved picks and map shortcuts inside the sampler.
static func allowed(opts: Dictionary) -> bool:
	if opts.has("online") or opts.has("tour") or opts.get("night_duel", false):
		return false
	if opts.get("drills", false) and not opts.get("first_drive", false):
		return false
	match opts.get("mode"):
		"deathmatch": return opts.get("map") == "safat"
		"clash": return opts.get("map") == "safat" and opts.get("coop", false)
		"royale": return opts.get("map") == "wafra"
		"heatball": return opts.get("map") == "furnace" and opts.get("seats") in ["solo", "duel"]
	return false


func _ready() -> void:
	name = "DemoSampler"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	for i in 4:
		var box := Rect2(67 + i % 2 * 267, 315 + i / 2 * 143, 254, 130)
		var tile := Button.new()
		tile.position = box.position
		tile.size = box.size
		tile.flat = true
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			tile.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		tile.mouse_entered.connect(tile.grab_focus)
		tile.focus_entered.connect(_focus.bind(i))
		tile.pressed.connect(_pick.bind(i))
		add_child(tile)
		tickets.append(tile)
		var md := MapRegistry.get_def(MAPS[i])
		if md and not _thumbs.has(md.id) and ResourceLoader.exists(md.thumbnail):
			_thumbs[md.id] = load(md.thumbnail)
	_toggle = _action(67, 254, "", toggle)
	_action(334, 173, "CONTROLS", controls.emit)
	_action(520, 178, "SETTINGS", settings.emit).name = "Settings"
	_action(711, 310, "VIEW FULL GAME", _store).name = "Store"
	_action(1034, 179, "QUIT", quit.emit)
	_update_labels()
	last = tickets[0] if FIRST.invited() else tickets[1]


func _store() -> void:
	get_node("/root/SteamHub").view_full_game()


func _action(x: int, width: int, label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.position = Vector2(x, 625)
	b.size = Vector2(width, 56)
	b.add_theme_font_override("font", HudIcons.display_font())
	b.add_theme_font_size_override("font_size", 25)
	D.style_button(b)
	b.focus_entered.connect(func(): last = b)
	b.pressed.connect(action)
	add_child(b)
	return b


func _focus(i: int) -> void:
	last = tickets[i]
	_index = i


func _title(i: int) -> String:
	return "CO-OP VS AI" if split and i == 2 else TITLES[i]


func _tag(i: int) -> String:
	if split and i >= 2:
		return "2 VS 2" if i == 2 else "SPLIT SCREEN"
	return TAGS[i]


func _update_labels() -> void:
	_toggle.text = "REMOVE PLAYER 2" if split else "ADD PLAYER 2"
	for i in tickets.size():
		tickets[i].accessibility_name = _title(i) + "   /   " + _tag(i)
		var inactive := split and i < 2
		tickets[i].disabled = inactive
		tickets[i].focus_mode = FOCUS_NONE if inactive else FOCUS_ALL
		tickets[i].mouse_filter = MOUSE_FILTER_IGNORE if inactive else MOUSE_FILTER_STOP


func _process(_dt: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func shortcut(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	if (event is InputEventKey and event.keycode == KEY_P) or (
		event is InputEventJoypadButton and event.button_index == JOY_BUTTON_START
	) or (split and event.is_action_pressed("ui_cancel")):
		toggle()
		return true
	if (event is InputEventKey and event.keycode == KEY_H) or (
		event is InputEventJoypadButton and event.button_index == JOY_BUTTON_X
	):
		controls.emit()
		return true
	return false


func toggle() -> void:
	split = not split
	_update_labels()
	tickets[maxi(2, _index)].grab_focus()
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -6.0)


func _pick(i: int) -> void:
	if split and i < 2:
		return
	match i:
		0: selected.emit(FIRST.options())
		1: selected.emit({"mode": "royale", "map": "wafra"})
		2:
			if split:
				selected.emit({"mode": "clash", "coop": true, "bots": 2, "map": "safat"})
			else:
				selected.emit({"mode": "deathmatch", "map": "safat"})
		3: selected.emit({"mode": "heatball", "map": "furnace", "seats": "duel" if split else "solo"})


func _draw() -> void:
	D.plate(self, BADGE, D.GOLD, 11)
	D.type(self, Vector2(1009, 76), "OFFLINE  /  DEMO", 29, D.INK, true)
	for i in tickets.size():
		var b := tickets[i]
		var box := b.get_rect()
		var on := b.has_focus()
		var ink := D.INK if on else D.IVORY
		var tint := D.GOLD if on else Color("0c1929f5")
		var accent := D.INK if on else D.ICE
		var p := box.position
		D.plate(self, box, tint, 10)
		if on:
			D.plate(self, Rect2(p - Vector2(6, 0), Vector2(6, box.size.y)), D.HOT)
		D.type(self, p + Vector2(22, 40), _tag(i), 19, accent, true)
		D.type(self, p + Vector2(20, 92), _title(i), 37, ink, true)
		if b.disabled:
			D.plate(self, box, Color("071220bf"), 10)
		elif on:
			D.PADS.draw_key(self, p + Vector2(207, 34), D.pad_label("A") if D.using_pad() else "ENTER", D.INK, 27)
	var md := MapRegistry.get_def(MAPS[_index])
	D.plate(self, Rect2(645, 464, 568, 124), Color("071220f5"), 14)
	if _thumbs.has(md.id):
		draw_texture_rect(_thumbs[md.id], Rect2(663, 481, 156, 88), false)
	D.type(self, Vector2(837, 512), md.display_name.to_upper(), 30, D.GOLD, true)
	var tip: String = RULES[_index]
	if split:
		tip = "Team up against two rivals." if _index == 2 else "Go head to head in the Furnace."
		if Input.get_connected_joypads().is_empty():
			tip = "Connect a controller for Player 2."
	D.type(self, Vector2(838, 551), tip, 17, D.IVORY)

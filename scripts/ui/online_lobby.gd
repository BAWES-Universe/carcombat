extends CanvasLayer
class_name OnlineLobby

## Online pre-match lobby: who is seated, which car each picked, who is ready. The local player
## picks BALANCED / SPEED / ARMOR (choose_car) and presses READY (set_ready). The server starts
## the countdown when every seated player is ready and there are enough of them, and it owns the
## car stats (rules::car_stats): max health at spawn/repair and the movement speed cap.

## Mirror of server rules::car_stats + the look used for each choice (CarVisual variants).
const CARS := {
	"balanced": {"label": "BALANCED", "look": "hero",   "health": 100.0, "speed": 1.00},
	"speed":    {"label": "SPEED",    "look": "raider", "health": 85.0,  "speed": 1.10},
	"armor":    {"label": "ARMOR",    "look": "scrap",  "health": 125.0, "speed": 0.92},
}
const ORDER := ["balanced", "speed", "armor"]

var session: NetSession
var _list: VBoxContainer
var _title: Label
var _car_btns := {}
var _ready_btn: Button
var _font: Font
var _sig := ""


static func stats(variant: String) -> Dictionary:
	return CARS.get(variant, CARS["balanced"])


func _init(s: NetSession) -> void:
	session = s
	layer = 20


func _ready() -> void:
	_font = HudIcons.display_font()
	var shade := ColorRect.new()
	shade.color = Color(HudIcons.INK, 0.9)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(640, 0)
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	_title = _label("LOBBY", 46, HudIcons.HOT)
	col.add_child(_title)
	col.add_child(_label("DRIVERS", 22, Color(HudIcons.BONE, 0.7)))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 6)
	_list.custom_minimum_size = Vector2(0, 150)
	col.add_child(_list)
	col.add_child(_label("YOUR CAR", 22, Color(HudIcons.BONE, 0.7)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(row)
	for v in ORDER:
		var info: Dictionary = CARS[v]
		var b := _button("%s\nHP %d  SPD %d%%" % [info.label, int(info.health), int(round(info.speed * 100.0))], 24)
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(200, 84)
		b.pressed.connect(pick.bind(v))
		row.add_child(b)
		_car_btns[v] = b
	_ready_btn = _button("READY", 38)
	_ready_btn.toggle_mode = true
	_ready_btn.custom_minimum_size = Vector2(0, 70)
	_ready_btn.pressed.connect(func(): set_ready(_ready_btn.button_pressed))
	col.add_child(_ready_btn)


func _label(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", HudIcons.INK)
	l.add_theme_constant_override("outline_size", 6)
	return l


func _button(t: String, size: int) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", size)
	for s in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.1, 0.08, 0.9) if s in ["normal", "hover"] else Color(HudIcons.HOT, 0.85)
		sb.border_color = HudIcons.HOT if s != "normal" else Color(HudIcons.BONE, 0.35)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(s, sb)
	b.add_theme_color_override("font_color", HudIcons.BONE)
	b.add_theme_color_override("font_pressed_color", HudIcons.INK)
	b.add_theme_color_override("font_hover_pressed_color", HudIcons.INK)
	return b


## Choose a car (the server clears ready on a change, like a real lobby).
func pick(variant: String) -> void:
	if session.match_id:
		session.choose_car(variant)


func set_ready(on: bool) -> void:
	if session.match_id:
		session.set_ready(on)


func me():
	return session.player(session.mp_id) if session.mp_id else null


func _process(_d: float) -> void:
	var mine = me()
	if mine:
		for v in _car_btns:
			_car_btns[v].set_pressed_no_signal(mine.car_variant == v)
		_ready_btn.set_pressed_no_signal(mine.ready)
		_ready_btn.text = "READY ✓" if mine.ready else "READY"
	var rows: Array = session.client.db.match_player.find_by_match_id(session.match_id) if session.match_id else []
	var gm = session.game_match()
	var need: int = gm.min_players if gm else 2
	var lines: Array = []
	for r in rows:
		lines.append("%s|%s|%s|%s" % [r.name, r.car_variant, r.ready, r.id == session.mp_id])
	var sig := "|".join(lines) + str(need)
	if sig == _sig:
		return
	_sig = sig
	for c in _list.get_children():
		c.queue_free()
	var ready_n := 0
	for r in rows:
		if r.ready:
			ready_n += 1
		var who: String = r.name + ("  (YOU)" if r.id == session.mp_id else "")
		var l := _label("%s   %s   %s" % [who, stats(r.car_variant).label, "READY" if r.ready else "..."], 26,
			HudIcons.HOT if r.ready else HudIcons.BONE)
		_list.add_child(l)
	if not session.match_id:
		_title.text = "CONNECTING..."
	elif rows.size() < need:
		_title.text = "LOBBY  -  WAITING FOR %d MORE" % (need - rows.size())
	else:
		_title.text = "LOBBY  -  %d / %d READY" % [ready_n, rows.size()]

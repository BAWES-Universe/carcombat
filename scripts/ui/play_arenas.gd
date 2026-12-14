extends Control
## Local and online arena choices are a draft. Only a confirmed tile changes the Play screen.
signal picked(id: String, weather: int)
signal cancelled

const D := preload("res://scripts/ui/ui_theme.gd")
const AIR := preload("res://scripts/world/airborne.gd")
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
const RUSH := preload("res://scripts/game/rush_records.gd")
const SKY := Rect2(850, 23, 378, 51)
const BACK := Rect2(43, 649, 185, 60)
const APPLY := Rect2(969, 649, 261, 60)
const NAMES := {"browse": "ALL ARENAS", "royale": "DUST CROWN", "clash": "SPLIT SCREEN", "bounty": "BOUNTY",
	"deathmatch": "FREE FOR ALL", "team_deathmatch": "TEAM BATTLE",
	"duos": "DUST DUOS", "rush": "965 RUSH"}

var index := 0
var weather := 0
var _mode := ""
var _online := false
var _storm := false
var _full := false
var _ids: Array[String] = []
var _textures: Array[Texture2D] = []
var _records := {}
var _stick := Vector2.ZERO


func configure(mode: String, current_map: String, current_weather: int, online := false, full_only := false) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_mode = mode
	_online = online
	_full = full_only
	_storm = mode in ["royale", "duos", "browse"]
	weather = clampi(current_weather, 0, AIR.CHOICES.size() - 1)
	_ids.clear()
	_textures.clear()
	_records.clear()
	for arena: MapDef in MapRegistry.maps_for_mode("royale" if mode == "browse" else mode):
		if _full and not BRIEF.RULES.is_frontier(arena.id):
			continue
		if BRIEF.RULES.is_frontier(arena.id) and not _storm:
			continue
		_ids.append(arena.id)
	for id in ["safat", "jal", BRIEF.FRONTIER]:
		if id in _ids:
			_ids.erase(id)
			_ids.push_front(id)
	for id in _ids:
		_textures.append(load(MapRegistry.get_def(id).thumbnail))
		if mode == "rush":
			_records[id] = RUSH.best_time(id)
	select_arena(current_map)


func current_id() -> String:
	return _ids[index]


func select_arena(id: String) -> void:
	index = maxi(0, _ids.find(id))
	queue_redraw()


func confirm() -> void:
	picked.emit(current_id(), weather)


func _weather(dir: int) -> void:
	if _mode == "rush" or _online:
		return
	weather = posmod(weather + dir, AIR.CHOICES.size())
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -7.0)
	queue_redraw()


## Two full storms above the ten Sprints. Moving vertically follows
## the column back to its nearest half. The first Sprint is Safat.
func _tile(i: int) -> Rect2:
	var cols := 3 if _mode == "rush" else 5
	var cell := i
	var start := Vector2(51, 142)
	var height := 416.0
	if _storm:
		if i < 2:
			return Rect2(start + Vector2(i * 595, 0), Vector2(581, 395 if _full else 150))
		cell -= 2
		start.y += 164
		height -= 164
	var rows := ceili(float(_ids.size() - (2 if _storm else 0)) / cols)
	var pitch := Vector2(1190.0 / cols, height / rows)
	return Rect2(start + Vector2(cell % cols, cell / cols) * pitch, pitch - Vector2(14, 14))


func _move(dx: int, dy: int) -> void:
	if _mode == "rush":
		_focus(posmod(index + dx + dy, _ids.size()))
		return
	var offset := 2 if _storm else 0
	if _storm and index < 2:
		if dx:
			_focus(1 - index)
		elif dy > 0 and not _full:
			_focus(offset + index * 3)
		return
	var col := (index - offset) % 5
	if dx and (col + dx < 0 or col + dx >= 5):
		return
	var cell := index + dx + dy * 5
	if cell < offset:
		if _storm:
			_focus(0 if col < 3 else 1)
	elif cell < _ids.size():
		_focus(cell)


func _focus(i: int) -> void:
	if index != i:
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -10.0)
		index = i
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or _ids.is_empty() or event.is_echo():
		return
	if event is InputEventMouse:
		var p := make_canvas_position_local(event.position)
		var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
		if click:
			get_viewport().set_input_as_handled()
			if BACK.has_point(p):
				cancelled.emit()
				return
			if APPLY.has_point(p):
				confirm()
				return
			if SKY.has_point(p):
				_weather(-1 if p.x < SKY.position.x + 65 else 1)
				return
		for i in _ids.size():
			if _tile(i).has_point(p):
				_focus(i)
				if click:
					confirm()
				break
		return
	var key: int = event.keycode if event is InputEventKey and event.pressed else 0
	var button: int = event.button_index if event is InputEventJoypadButton and event.pressed else -1
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var axis: int = event.axis
		if absf(event.axis_value) < 0.35:
			_stick[axis] = 0
		elif not _stick[axis] and absf(event.axis_value) > 0.65:
			_stick[axis] = signf(event.axis_value)
			_move(int(_stick.x) if axis == 0 else 0, int(_stick.y) if axis == 1 else 0)
	elif key in [KEY_Q, KEY_E] or button in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_weather(-1 if key == KEY_Q or button == JOY_BUTTON_LEFT_SHOULDER else 1)
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
		return
	elif event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		confirm()
		return
	elif event.is_action_pressed("ui_left") or key == KEY_A:
		_move(-1, 0)
	elif event.is_action_pressed("ui_right") or key == KEY_D:
		_move(1, 0)
	elif event.is_action_pressed("ui_up") or key == KEY_W:
		_move(0, -1)
	elif event.is_action_pressed("ui_down") or key == KEY_S:
		_move(0, 1)
	else:
		return
	get_viewport().set_input_as_handled()
	queue_redraw()


func _draw() -> void:
	if _ids.is_empty():
		return
	var rush := _mode == "rush"
	var pad := D.using_pad()
	D.backdrop(self)
	D.heading(self, "CHOOSE COURSE" if rush else "CHOOSE ARENA", "")
	if not rush and not _online:
		D.plate(self, SKY, Color("273d51"))
		D.PADS.draw_key(self, Vector2(885, 49), D.pad_label("LB") if pad else "Q", D.GOLD, 27)
		D.PADS.draw_key(self, Vector2(1193, 49), D.pad_label("RB") if pad else "E", D.GOLD, 27)
		draw_string(HudIcons.display_font(), Vector2(920, 57), AIR.LABELS[weather], HORIZONTAL_ALIGNMENT_CENTER, 238, 22, D.IVORY)
	D.type(self, Vector2(51, 121), NAMES[_mode], 22, D.ICE, true)
	var detail := "ONLINE    /    HOST ROOM" if _online else ""
	if _mode == "browse":
		detail = "PICK A MAP TO PREVIEW DUST CROWN OR FREE FOR ALL"
	elif _full:
		detail = "FULL STORM    /    32 DRIVERS    /    2 LOCAL + 30 BOTS"
	elif _storm:
		detail = "FULL STORM   /   32 DRIVERS        SPRINT   /   16 DRIVERS" if _online else "FULL STORM   /   16 DRIVERS        SPRINT   /   UP TO 12 DRIVERS"
	if _mode == "clash":
		detail = "P1 KEYBOARD + MOUSE   /   P2 CONTROLLER" if Input.get_connected_joypads().size() < 2 else "P1 + P2   /   TWO CONTROLLERS"
	draw_string(ThemeDB.fallback_font, Vector2(280, 121), detail, HORIZONTAL_ALIGNMENT_RIGHT, 945, 16, D.SOFT)
	for i in _ids.size():
		_card(i)
	var arena := MapRegistry.get_def(current_id())
	var hint := arena.description
	if rush:
		var course: Dictionary = RUSH.COURSES[arena.id]
		hint = "%d gates      /      Bronze %d s      /      Silver %d s      /      Gold %d s" % [
			course.gates.size(), course.limits.z, course.limits.y, course.limits.x]
	D.type(self, Vector2(51, 583), arena.display_name.to_upper(), 29, D.GOLD, true)
	draw_multiline_string(ThemeDB.fallback_font, Vector2(51, 607), hint, HORIZONTAL_ALIGNMENT_LEFT, 1174, 17, 2, D.IVORY)
	if not rush:
		var climate: String = AIR.CLIMATE.get(arena.id, "clear") if _online or weather == 0 else AIR.CHOICES[weather]
		var fit: Array = BRIEF.FIT.get(arena.id, ["4-6", "FREE FOR ALL", "FREE FOR ALL"])
		var best: String = fit[2 if _online else 1]
		if _mode == "duos" and BRIEF.RULES.is_frontier(arena.id):
			best = "DUST DUOS"
		draw_string(HudIcons.display_font(), Vector2(430, 581), "BEST FOR " + best + "    /    " + climate.to_upper(), HORIZONTAL_ALIGNMENT_RIGHT, 795, 21, D.ICE)
	draw_rect(Rect2(50, 643, 1178, 1), Color(D.IVORY, 0.24))
	D.prompt(self, BACK.position + Vector2(10, 30), "B" if pad else "ESC", "BACK")
	D.plate(self, APPLY, D.GOLD)
	D.prompt(self, APPLY.position + Vector2(30, 30), "A" if pad else "ENTER", "USE COURSE" if rush else "USE ARENA", D.INK)


func _card(i: int) -> void:
	var r := _tile(i)
	var arena := MapRegistry.get_def(_ids[i])
	var flagship := BRIEF.RULES.is_frontier(arena.id)
	if index == i:
		draw_rect(r.grow(4), D.GOLD)
	var tex := _textures[i]
	var crop := r.size * minf(tex.get_width() / r.size.x, tex.get_height() / r.size.y)
	draw_texture_rect_region(tex, r, Rect2((tex.get_size() - crop) * 0.5, crop))
	D.fade(self, r, Color(D.INK, 0), Color(D.INK, 0.97), false)
	var tag := BRIEF.diameter(arena)
	if _mode == "browse":
		tag = ("DUST CROWN    /    " if flagship else "FREE FOR ALL    /    ") + tag
	elif _storm:
		tag = ("FULL STORM    /    " if flagship else "SPRINT    /    ") + tag
	var w := HudIcons.display_font().get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 22
	D.plate(self, Rect2(r.position + Vector2(10, 10), Vector2(w, 28)), D.GOLD if flagship else Color("08121ef2"), 5)
	D.type(self, r.position + Vector2(21, 31), tag, 17, D.INK if flagship else D.IVORY, true)
	var base := r.position + Vector2(14, r.size.y - 38)
	var big := flagship or _mode == "rush"
	D.type(self, base, arena.display_name.to_upper(), 29 if big else 24, D.GOLD if i == index else D.IVORY, true)
	var fit: Array = BRIEF.FIT.get(arena.id, ["4-6", "FREE FOR ALL", "FREE FOR ALL"])
	var note := "BEST FOR %s CARS" % ("8-16" if flagship and not _online and not _full and _mode != "browse" else fit[0])
	var tint := D.ICE
	if _mode == "rush":
		var best: float = _records[arena.id]
		var medal := RUSH.medal(arena.id, best)
		note = RUSH.NAMES[medal] + "    /    BEST  " + RUSH.stamp(best) if best > 0 else "NO TIME SET"
		tint = RUSH.MEDALS[medal] if best > 0 else D.ICE
	D.type(self, base + Vector2(0, 23), note.to_upper(), 17, tint, true)

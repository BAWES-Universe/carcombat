extends Control
## Meet the invitational field without touching a Garage selection, save or lobby.
## The demo has the same cast and voice previews but no route into Night Shift.
signal cancelled

const D := preload("res://scripts/ui/ui_theme.gd")
const FACE := preload("res://scripts/ui/driver_faces.gd")
const INVITED := preload("res://scripts/game/challengers.gd")
const RADIO := preload("res://scripts/audio/driver_radio.gd")
const TEXT := preload("res://scripts/audio/driver_lines.gd")
const STENCIL := preload("res://assets/fonts/black_ops_one.ttf")
const COLUMNS := 8
const STEP := 77
const ORIGIN := Vector2(624, 93)
const BACK := Rect2(45, 654, 143, 53)
const LISTEN := Rect2(926, 654, 305, 53)
const FEATURE := Rect2(353, 658, 180, 47)
const DEMO_FEATURE := Rect2(984, 102, 229, 47)
const NOTES := {
	"amal": "Her first trophy was a melted tail light. Now the Al Rai crew brings her glass from every wreck.",
	"fahad": "A broken deck got him into cars. He still sees a skate park in every loading bay in Fahaheel.",
	"lulwa": "She rebuilt her grandfather's fishing boat on Failaka. She knows what to patch first under pressure.",
	"saleh": "He laid the pipes under half the farm. At night he finds his way home by the hum of the pumps.",
	"mariam": "She counts flamingos on the mudflats at dawn. One twitch in the reeds and she knows you're there.",
	"hamad": "From a tower in Sabiya he can spot a shamal coming. His little brother bets on him when it does.",
	"wafa": "She fired every tile in her mother's courtyard. The cracked ones spell her name on the pit wall.",
	"yousif": "The last chair in his shop is always booked. After midnight, he cuts corners for a living.",
	"mona": "She can land a steel pipe on a painted line from seven floors up. Imagine her in a parking spot.",
	"turki": "He races his daughter's kites across the farms. Only one of them needs a full tank.",
	"fajer": "At the pool she shouts the splits. At the track her students fill the rail and return the favour.",
	"nasser": "His first solar car made it to the end of the driveway. His neighbours still turn up to push.",
	"ali": "At dawn, the first pot of gahwa goes to his pit crew. Last one up crushes the cardamom.",
	"dana": "The orchestra gave her one night off. She picked a backfire in B flat for her solo.",
	"jassim": "The souq sets its clocks by his counter. His own watch stopped the night he won his first race.",
	"shahad": "The fastest mare in Kabd taught her to take the outside lane. She's named her car after her.",
	"omar": "He used to race the clock resurfacing the rink. His old crew still judges him on the corners.",
	"dalal": "She kept the high scores when her arcade moved. The only name above hers belongs to her mum.",
	"talal": "He can black out a stage with one hand. He keeps the other on the wheel until the crowd goes quiet.",
	"sara": "She spent ten seasons at the finish line with a camera. Tonight her sister has the camera.",
	"khaled": "He kept the dent from his first defeat. Every panel around it has been replaced at least twice.",
	"anoud": "She marked the roads before the first asphalt truck arrived. She knows where the plans changed.",
	"saad": "He plays chess in the diwaniya until the tea runs out. His best trap starts with an open lane.",
	"reem": "She logs the reefs off Qaruh for a living. Out here the same patience earns her the last word.",
	"nawaf": "He taught Lulwa to steer by the stars. She taught him to stop looking up on the final turn.",
	"latifa": "She still trains on skates before sunrise. When the wheels come off, she has eight to spare."
}

var index := 0
var _field: Array[String] = []
var _background: Texture2D
var _grid := Control.new()
var _stage: CarStage
var _car: CarVisual
var _hover := -1
var _age := 0.0
var _stick := Vector2.ZERO
var _airtime := 0.0
var _muted := 0.0


static func feature(ci: Control, demo: bool) -> void:
	var box := DEMO_FEATURE if demo else FEATURE
	var hover := box.has_point(ci.get_local_mouse_position())
	D.plate(ci, box, D.GOLD if hover else Color("392921f9"), 7)
	var count := CarRoster.ORDER.size() + INVITED.SHEET.size()
	D.prompt(ci, box.position + Vector2(17, 23), "LB" if D.using_pad() else "G",
		"%d DRIVERS" % count, D.INK if hover else D.GOLD)


static func requested(event: InputEvent, demo: bool) -> bool:
	return event.is_pressed() and not event.is_echo() and (
		(event is InputEventKey and event.keycode == KEY_G)
		or (event is InputEventJoypadButton and event.button_index == JOY_BUTTON_LEFT_SHOULDER)
		or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT
			and (DEMO_FEATURE if demo else FEATURE).has_point(event.position)))


func _ready() -> void:
	name = "DriverGallery"
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for id: String in CarRoster.ORDER:
		_field.append(id)
	for i in INVITED.SHEET.size():
		_field.append(INVITED.id(i + INVITED.FIRST))
	_grid.mouse_filter = MOUSE_FILTER_IGNORE
	_grid.draw.connect(_draw_grid)
	add_child(_grid)
	# One thumbnail per selection. Show the actual challenger paint and number,
	# using a single shared car with no simulation or ongoing render pass.
	if DisplayServer.get_name() != "headless" and CarVisual.is_available():
		_stage = CarStage.new()
		_stage.size = Vector2i(340, 150)
		_stage.look(Vector3(-8, 2, -4.5), Vector3(0, .35, 0))
		_stage.cam.fov = 19.5
		_stage.key.rotation_degrees = Vector3(-35, -130, 0)
		add_child(_stage)
		_car = _stage.add_car(_kit()) as CarVisual
	var radio = get_tree().get_first_node_in_group(&"driver_radio")
	if radio:
		radio.spoke.connect(_spoke)
	_focus(0, false)


func go_back() -> void:
	cancelled.emit()


func _spoke(id: String, cue: String, _seat: int, duration: float) -> void:
	if cue == "skill" and id == _field[index]:
		_airtime = duration


func _listen() -> void:
	_airtime = 0
	_muted = 0
	if not RADIO.preview_signature(self, _field[index]):
		_muted = 1.6


func _kit() -> String:
	# Same six-slot rotation as the online bot seat and local invitation.
	return CarRoster.ORDER[index % CarRoster.ORDER.size()]


func _focus(n: int, feedback := true) -> void:
	if feedback:
		AudioDirector.play_sfx("cycle", Vector3.ZERO, -8)
		RADIO.preview(self, "")
	index = posmod(n, _field.size())
	_age = 0
	_airtime = 0
	_muted = 0
	var file := "res://assets/night/%s.webp" % _kit()
	_background = load(file) if ResourceLoader.exists(file) else null
	if _car:
		_car.apply_variant(_kit())
		INVITED.livery(_car, _field[index])
		_stage.render_target_update_mode = SubViewport.UPDATE_ONCE
	_grid.queue_redraw()
	queue_redraw()


func _cell(n: int) -> Rect2:
	return Rect2(ORIGIN + STEP * Vector2(n % COLUMNS, n / COLUMNS), Vector2(68, 68))


func _point_at(p: Vector2) -> int:
	for i in _field.size():
		if _cell(i).has_point(p):
			return i
	return -1


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	D.PADS.observe(event)
	if event is InputEventMouseMotion:
		_hover = _point_at(event.position)
		var hit := _hover >= 0 or LISTEN.has_point(event.position) or BACK.has_point(event.position)
		mouse_default_cursor_shape = CURSOR_POINTING_HAND if hit else CURSOR_ARROW
		return
	if event is InputEventKey or event is InputEventJoypadButton:
		_hover = -1
	if event is InputEventJoypadMotion:
		var axis: int = event.axis
		if axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			return
		var v: float = event.axis_value
		if absf(v) < .35:
			_stick[axis] = 0
		elif absf(v) > .65 and _stick == Vector2.ZERO:
			_hover = -1
			_stick[axis] = signf(v)
			_focus(index + int(_stick.x + COLUMNS * _stick.y))
			get_viewport().set_input_as_handled()
		return
	if not event.is_pressed():
		return
	var key: int = event.keycode if event is InputEventKey else 0
	if event.is_action_pressed("ui_cancel"):
		go_back()
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				go_back()
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP:
				_focus(index + (1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
			MOUSE_BUTTON_LEFT:
				if BACK.has_point(event.position):
					go_back()
				elif LISTEN.has_point(event.position):
					_listen()
				else:
					var n := _point_at(event.position)
					if n < 0:
						return
					if n != index:
						_focus(n)
					else:
						_listen()
			_:
				return
	elif event.is_action_pressed("ui_accept"):
		_listen()
	elif event.is_action_pressed("ui_left", true) or key == KEY_A:
		_focus(index - 1)
	elif event.is_action_pressed("ui_right", true) or key == KEY_D:
		_focus(index + 1)
	elif event.is_action_pressed("ui_up", true) or key == KEY_W:
		_focus(index - COLUMNS)
	elif event.is_action_pressed("ui_down", true) or key == KEY_S:
		_focus(index + COLUMNS)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_age += delta
	_airtime = maxf(0, _airtime - delta)
	_muted = maxf(0, _muted - delta)
	queue_redraw()


func _draw_grid() -> void:
	# Cache 32 badges and team marks independently from the animated hero.
	for i in _field.size():
		var cell := _cell(i)
		if i == index:
			_grid.draw_rect(cell.grow(4), D.GOLD)
			_grid.draw_rect(cell.grow(2), D.INK)
		FACE.badge(_grid, _field[i], cell)
		if i < CarRoster.ORDER.size():
			_playable_mark(_grid, cell.position)


func _playable_mark(ci: Control, p: Vector2) -> void:
	ci.draw_colored_polygon(PackedVector2Array([p, p + Vector2(18, 0), p + Vector2(0, 18)]), D.GOLD)


func _draw() -> void:
	var id := _field[index]
	var bio := INVITED.info(id)
	var guest := INVITED.guest(id)
	var kit := CarRoster.info(_kit())
	var tint: Color = bio.accent
	var quote: String = bio.line if guest else TEXT.LINES[id].skill
	var story: String = NOTES[id] if guest else bio.story
	D.backdrop(self)
	_poster(id, bio, guest, quote, tint)
	D.slashes(self, Vector2(641, 32), 32, 3, D.HOT)
	D.type(self, Vector2(693, 65), "DRIVERS", 46, D.IVORY, true)
	_playable_mark(self, Vector2(941, 40))
	D.type(self, Vector2(968, 57), "%d PLAYABLE" % CarRoster.ORDER.size(), 22, D.GOLD, true)
	D.type(self, Vector2(1105, 57), "%d AI RIVALS" % INVITED.SHEET.size(), 22, D.SOFT, true)
	if _hover >= 0 and _hover != index:
		draw_rect(_cell(_hover).grow(2), D.IVORY, false, 2)
	draw_multiline_string(ThemeDB.fallback_font, Vector2(624, 442), story, HORIZONTAL_ALIGNMENT_LEFT,
		602, 21, -1, D.IVORY, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_TRIM_START_EDGE_SPACES)
	var plate := Rect2(624, 520, 607, 93)
	D.plate(self, plate, Color(tint, .11))
	D.plate(self, Rect2(624, 520, 92, 93), tint)
	HudIcons.draw_emblem(self, kit.emblem, Vector2(670, 566), 39, tint)
	D.type(self, Vector2(736, 559), kit.signature, 34, tint, true)
	D.type(self, Vector2(736, 591), kit.effect, 18, D.IVORY)
	if _stage:
		draw_texture_rect(_stage.get_texture(), Rect2(1045, 510, 170, 75), false)
	draw_string(HudIcons.display_font(), Vector2(1045, 603), kit.name, HORIZONTAL_ALIGNMENT_CENTER, 170, 19, D.IVORY)
	_footer(tint)


func _poster(id: String, bio: Dictionary, guest: bool, quote: String, tint: Color) -> void:
	var panel := Rect2(0, 0, 604, 641)
	if _background:
		draw_texture_rect_region(_background, panel, Rect2(0, 0, 678, 720))
	D.fade(self, panel, Color(tint, .28), Color(D.INK, .8), false)
	D.fade(self, Rect2(410, 0, 194, 641), Color(D.INK, 0), D.INK)
	draw_set_transform_matrix(Transform2D(Vector2.RIGHT, Vector2(-.15, 1), Vector2(52, 166)))
	draw_string(STENCIL, Vector2.ZERO, "%02d" % bio.number, HORIZONTAL_ALIGNMENT_LEFT, -1, 182, Color(D.IVORY, .44))
	draw_set_transform(Vector2.ZERO)
	FACE.figure(self, id, Rect2(27, 48, 552, 552), _age)
	D.fade(self, Rect2(0, 318, 604, 276), Color(D.INK, 0), D.INK, false)
	draw_rect(Rect2(0, 594, 604, 48), D.INK)
	var tag := "AI RIVAL" if guest else "PLAYABLE"
	D.plate(self, Rect2(44, 458, 132, 33), tint, 6)
	D.type(self, Vector2(56, 481), "%02d   /   %s" % [bio.number, tag], 17, D.INK, true)
	var credit: String = bio.role.to_upper() + "    /    " + bio.district
	D.type(self, Vector2(193, 483), credit, 20, Color(D.INK, .88), true)
	D.type(self, Vector2(191, 481), credit, 20, D.IVORY, true)
	draw_set_transform_matrix(Transform2D(Vector2.RIGHT, Vector2(-.13, 1), Vector2(39, 565)))
	draw_string(STENCIL, Vector2(0, 5), bio.driver, HORIZONTAL_ALIGNMENT_LEFT, -1, 82, D.INK)
	draw_string(STENCIL, Vector2.ZERO, bio.driver, HORIZONTAL_ALIGNMENT_LEFT, -1, 82, D.IVORY)
	draw_set_transform(Vector2.ZERO)
	D.type(self, Vector2(49, 610), "“%s”" % quote, 25, tint)


func _footer(tint: Color) -> void:
	var pad := D.using_pad()
	draw_rect(Rect2(0, 641, 1280, 79), D.INK)
	draw_rect(Rect2(0, 641, 1280, 1), Color(D.SOFT, .25))
	var mouse := get_local_mouse_position()
	D.prompt(self, Vector2(48, 681), "B" if pad else "ESC", "BACK", D.GOLD if BACK.has_point(mouse) else D.IVORY)
	D.prompt(self, Vector2(240, 681), "D-PAD" if pad else "W A S D", "BROWSE")
	D.plate(self, LISTEN, D.IVORY if LISTEN.has_point(mouse) else tint)
	var label := "REPLAY" if _airtime > 0 else "PLAY CALLOUT"
	if _muted > 0:
		label = "VOICE OFF"
	D.prompt(self, Vector2(947, 681), "A" if pad else "ENTER", label, D.INK)
	for i in 11:
		var amp := 8 * absf(cos(i * .8))
		if _airtime > 0 and not UserSettings.reduced_motion:
			amp = 16 * absf(sin(_airtime * 13 + 2.97 * i) * sin(2 * i + _airtime * 4))
		var c := Vector2(1154 + 5 * i, 681)
		draw_line(c - Vector2(0, amp + 2), c + Vector2(0, amp + 2), D.INK, 3)

extends TitleScreen
class_name FrontEnd

## Play owns mode selection and optional setup. An invitation skips both.
## Menu camera and showroom car live in the arena and leave together before play.

const D := preload("res://scripts/ui/ui_theme.gd")
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
const GALLERY := preload("res://scripts/ui/driver_gallery.gd")
const ALBUM := preload("res://scripts/ui/night_album.gd")
const PREFS := preload("res://scripts/ui/garage_prefs.gd")
const NIGHT := preload("res://scripts/game/night_shift.gd")
const LOGO := preload("res://assets/fonts/black_ops_one.ttf")
const FIRST_DRIVE := preload("res://scripts/game/first_drive.gd")
const DEMO := preload("res://scripts/ui/demo_sampler.gd")
const HELP_RECT := Rect2(855, 658, 275, 47)
const SPLIT_RECT := Rect2(547, 658, 294, 47)
const RELEASE := preload("res://scripts/release_info.gd")
var _sampler: DEMO
var _rookie := false
var _direct_training := false
var _showroom: Node3D
var _hidden_in_menu: Array[Node3D] = []
var _ui: Control
var _fx: Control
var _buttons: Array = []         ## [{btn, icon}]
var _orbit: Camera3D
var _orbit_mask := 0
var _select: CarSelect
var _playlist: Playlist
var _second := false  # A direct code entry can add a guest before Play is opened.
var _from_play := false
var _match_options := {}
var _settings: SettingsMenu
var _clock2 := 0.0
var _panel: Control
var _arenas: OptionButton
var _desk_focus: Control
var _return_focus: Button
var _big: Font
var _map_thumb: Texture2D
var _map_hit := {}               ## "prev"/"next"/"card" -> Rect2 (screen) for mouse picks


func _ready() -> void:
	layer = 20
	_rookie = FIRST_DRIVE.invited()
	_big = HudIcons.display_font()
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	_ui.add_child(_fx)

	if DEMO.enabled:
		_sampler = DEMO.new()
		_sampler.selected.connect(_choose_match)
		_sampler.controls.connect(_on_controls)
		_sampler.settings.connect(_on_settings)
		_sampler.quit.connect(_on_quit)
		_ui.add_child(_sampler)
		_play_button = _sampler.last
	else:
		var col := VBoxContainer.new()
		col.name = "Buttons"
		col.add_theme_constant_override("separation", 14)
		_ui.add_child(col)
		_play_button = _make_btn("PLAY", "play", col)
		_play_button.pressed.connect(_on_play)
		_make_btn("JOIN BY CODE", "car", col).pressed.connect(_on_join)
		_make_btn("SETTINGS", "settings", col).pressed.connect(_on_settings)
		_make_btn("QUIT", "quit", col).pressed.connect(_on_quit)
		var hub = get_node_or_null("/root/SteamHub")
		if hub and hub.connected:
			col.add_theme_constant_override("separation", 5)
			var friends := _make_btn("FRIENDS", "crown", col)
			friends.pressed.connect(hub.open_friends)
			col.move_child(friends, 2)
		var md := MapRegistry.active()
		if md != null and ResourceLoader.exists(md.thumbnail):
			_map_thumb = load(md.thumbnail)
		_layout()
		get_viewport().size_changed.connect(_layout)

	if game != null and game.hud != null:
		game.hud.visible = false
	if game != null:
		game.menu_enter_starts = false
	if game != null and game.main != null:
		_orbit = Camera3D.new()
		_orbit.name = "MenuOrbitCam"
		_orbit.fov = 34.0
		_orbit_mask = _orbit.cull_mask
		game.main.add_child(_orbit)
		_orbit.current = true
		_park()
		_update_orbit(0.0)
	_play_button.grab_focus()
	if not _sampler and game != null and game.options.has("return_play"):
		var last: Dictionary = game.options.return_play
		_on_play()
		_playlist.restore_online(last.mode, last.arena, last.split)


func _make_btn(text: String, icon: String, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_ALL
	var empty := StyleBoxEmpty.new()
	for s in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(s, empty)
	b.add_theme_font_override("font", _big)
	b.add_theme_color_override("font_color", D.IVORY)
	for state in ["hover", "focus", "pressed"]:
		b.add_theme_color_override("font_" + state + "_color", D.INK)
	b.add_theme_constant_override("outline_size", 0)
	b.mouse_entered.connect(b.grab_focus)
	parent.add_child(b)
	_buttons.append({"btn": b, "icon": icon})
	return b


func _layout() -> void:
	var col: VBoxContainer = _ui.get_node("Buttons")
	col.position = Vector2(78, 315)
	for e in _buttons:
		var b: Button = e.btn
		b.custom_minimum_size = Vector2(320, 60)
		b.add_theme_font_size_override("font_size", 34)
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 70
		for style in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(style, pad)


func _process(delta: float) -> void:
	super._process(delta)
	_clock2 += delta
	_update_orbit(delta)
	if _fx:
		_fx.queue_redraw()


## Clear patches of level ground. Use a visual model only, with no colliders,
## network id or gameplay attachments. Keep the model separate from the free-driving player.
func _park() -> void:
	for c in game.combatants:
		if c.car.visible:
			c.car.hide()
			_hidden_in_menu.append(c.car)
	if game.pickups and game.pickups.visible:
		game.pickups.hide()
		_hidden_in_menu.append(game.pickups)
	_showroom = Node3D.new()
	game.main.add_child(_showroom)
	var spots := {
		"junkyard": Vector3(-38, 0, -13),
		"canyon": Vector3(-47, 0, -9),
		"corniche": Vector3(-31, 0, 7),
		"desal": Vector3(-32, 0, -46),
		"flare_field": Vector3(-42, 0, 14),
		"furnace": Vector3(-16, 0, -10),
		"souq": Vector3(0,0,29),
		"shuwaikh": Vector3(-18,0,-41),
		"mutla": Vector3(-5,0,51),
		"safat": Vector3(0,0,22)
	}
	var map_id := game.map.id if game.map else MapRegistry.active().id
	_showroom.position = spots.get(map_id, Vector3.ZERO)
	_showroom.rotation.y = 0.49 if map_id == "corniche" else -0.06
	var hero := CarVisual.new()
	hero.position.y = 0.54
	_showroom.add_child(hero)
	var id: String = CarRoster.ORDER[clampi(PASS.value("last_driver"), 0, CarRoster.ORDER.size() - 1)]
	var saved := PREFS.saved_wire(0)
	if saved:
		id = CarRoster.from_wire(saved)
	hero.apply_variant(id)
	CarRoster.paint_finish(hero, id, PREFS.paint(id, 0))
	for side in [-1, 1]:
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(2.6 * side, 2.5, -1.6 * side)
		lamp.omni_range = 6.0
		lamp.light_color = Color("90d5ff") if side == -1 else Color("ffa04b")
		lamp.light_energy = 3.1
		_showroom.add_child(lamp)


func _update_orbit(_delta: float) -> void:
	if not is_instance_valid(_orbit) or not is_instance_valid(_showroom):
		return
	# Hide the showroom under opaque pages, including settings and the guide.
	if _select != null or _panel or _settings or (_playlist and _playlist.visible):
		_orbit.cull_mask = 0
		return
	if _orbit.cull_mask == 0:
		_orbit.cull_mask = _orbit_mask
	# A slow dolly around the front wheel, leaving the left third free for navigation.
	var clock := 0.0 if UserSettings.reduced_motion else _clock2
	var a := 0.77 + sin(clock * 0.18) * 0.24
	var back := Vector3(-sin(a), 0, -cos(a))
	var right := Vector3.UP.cross(back)
	var d := 8.5 + 0.35 * cos(clock * 0.31)
	var at := Vector3(0, 0.76, 0) - right * 1.60
	var eye := Vector3(0, 1.85 + 0.46 * sin(clock * 0.27), 0) + back * d
	_orbit.look_at_from_position(_showroom.to_global(eye), _showroom.to_global(at), Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if _select != null or _settings != null or (_playlist and _playlist.visible):
		return
	if _panel:
		if event.is_action_pressed("ui_cancel"):
			_panel.go_back()
			get_viewport().set_input_as_handled()
		return
	if GALLERY.requested(event, _sampler != null):
		get_viewport().set_input_as_handled()
		var current := get_viewport().gui_get_focus_owner() as Button
		_open_desk(GALLERY.new(), current if current else _play_button)
		return
	if _sampler:
		if _sampler.shortcut(event):
			get_viewport().set_input_as_handled()
		return
	if _rookie and FIRST_DRIVE.requested(event):
		get_viewport().set_input_as_handled()
		_direct_training = true
		_choose_match(FIRST_DRIVE.options())
		return
	if (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
				and SPLIT_RECT.has_point(event.position)) \
			or (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P):
		get_viewport().set_input_as_handled()
		_on_play()
		if not _playlist.split:
			_playlist.toggle_split()
		return
	if (
		(event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_N)
		or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y)
		or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
			and ALBUM.FEATURE.has_point(event.position))
	):
		get_viewport().set_input_as_handled()
		_open_desk(ALBUM.new(), _play_button)
		return
	if (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H) \
			or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X) \
			or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
				and HELP_RECT.has_point(event.position)):
		get_viewport().set_input_as_handled()
		_on_controls()
		return
	if event.is_pressed() and not event.is_echo() and (
		(event is InputEventKey and event.keycode == KEY_M) or
		(event is InputEventJoypadButton and event.button_index == JOY_BUTTON_LEFT_STICK)):
		get_viewport().set_input_as_handled()
		_open_maps()
		return
	# The card opens the full grid. Its arrows still audition the next setting.
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		cycle_map(-1 if event.is_action_pressed("ui_left") else 1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for k in _map_hit:
			if (_map_hit[k] as Rect2).has_point(event.position):
				if k == "card":
					_open_maps()
				else:
					cycle_map(-1 if k == "prev" else 1)
				get_viewport().set_input_as_handled()
				return
	# Gamepad / arrow focus wrap so the menu never loses focus.
	if event.is_action_pressed("ui_down") or event.is_action_pressed("ui_up"):
		var f := get_viewport().gui_get_focus_owner()
		if f == null:
			_play_button.grab_focus()
			get_viewport().set_input_as_handled()


func _draw_fx() -> void:
	if _select != null or _settings != null:
		return
	var ci := _fx
	var clear := Color(D.INK, 0)
	D.fade(ci, Rect2(0, 0, 750, 720), Color("070b13fc"), clear)
	D.fade(ci, Rect2(0, 0, 520, 720), Color("070b13ec"), clear)
	D.fade(ci, Rect2(0, 0, 1280, 155), Color("070b138a"), clear, false)
	D.fade(ci, Rect2(0, 445, 1280, 275), clear, Color("060811ed"), false)
	for i in 14:
		ci.draw_line(Vector2(18 + i * 22, 0), Vector2(-310 + i * 22, 720), Color(D.IVORY, 0.035), 9)
	# Stencilled wordmark with a deep red extrusion and a skew shared by the cuts.
	ci.draw_set_transform_matrix(Transform2D(Vector2.RIGHT, Vector2(-0.16, 1), Vector2(96, 78)))
	for i in [9, 4, 0]:
		var base := Color("0a0c12") if i == 9 else Color("78311e")
		ci.draw_string(LOGO, Vector2(0,68+i), "JUNKYARD", HORIZONTAL_ALIGNMENT_LEFT,-1,80,D.IVORY if i==0 else base)
		ci.draw_string(LOGO, Vector2(-2,188+i),"HEAT",HORIZONTAL_ALIGNMENT_LEFT,-1,161,D.HOT if i==0 else base)
	D.slashes(ci, Vector2(474, 89), 100, 2, D.GOLD)
	ci.draw_set_transform(Vector2.ZERO)
	if _sampler:
		GALLERY.feature(ci, true)
		return
	for e in _buttons:
		var b: Button = e.btn
		var r := Rect2(b.global_position, b.size)
		var focus := b.has_focus()
		if focus:
			D.plate(ci, Rect2(r.position + Vector2(-15, 0), r.size + Vector2(30, 0)), D.GOLD, 16)
			D.plate(ci, Rect2(r.position + Vector2(-23, 0), Vector2(8, 60)), D.HOT, 5)
			var stop := r.end.x - 23 + 3 * sin(6.0 * _clock2)
			D.slashes(ci, Vector2(stop, r.position.y + 17), 26, 2, D.INK)
		else:
			D.fade(ci, r, Color("233142a0"), clear)
		HudIcons.draw(ci, e.icon, r.position + Vector2(31, 30), 15, D.INK if focus else D.IVORY)
	D.type(ci, Vector2(231, 351), "OFFLINE  /  ONLINE", 16, D.INK if _play_button.has_focus() else D.SOFT, true)
	_draw_map_picker(ci)
	if _rookie:
		FIRST_DRIVE.card(ci)
	else:
		_driver_card(ci)
	ALBUM.feature(ci)
	ci.draw_rect(Rect2(0, 645, 1280, 75), Color("090e17dc"))
	ci.draw_rect(Rect2(0, 645, 1280, 1), Color(D.IVORY, 0.25))
	var pad := D.using_pad()
	D.prompt(ci, Vector2(46, 681), "A" if pad else "ENTER", "SELECT", D.GOLD)
	D.prompt(ci, Vector2(177, 681), "D-PAD" if pad else "LEFT / RIGHT", "ARENA")
	GALLERY.feature(ci, false)
	var pairing := SPLIT_RECT.has_point(_fx.get_local_mouse_position())
	D.plate(ci, SPLIT_RECT, D.ICE if pairing else Color("172839"), 7)
	var split_ink := D.INK if pairing else D.ICE
	D.PADS.draw_join(ci, Rect2(561, 658, 165, 47), split_ink)
	D.type(ci, Vector2(735, 686), "SPLIT SCREEN", 16, split_ink)
	var hover := HELP_RECT.has_point(_fx.get_local_mouse_position())
	D.plate(ci, HELP_RECT, D.GOLD if hover else Color("213045"), 7)
	D.prompt(ci, Vector2(870, 681), "X" if pad else "H", "CONTROLS  /  FLIGHT SCHOOL", D.INK if hover else D.IVORY)
	D.type(ci, Vector2(1154, 687), "v" + RELEASE.version(), 15, D.GOLD)


func _driver_card(ci: Control) -> void:
	var xp := PASS.value("xp") % PASS.TIER
	var box := Rect2(848, 43, 353, 88)
	D.plate(ci, box, Color("07121ef1"), 14)
	D.plate(ci, Rect2(838, 43, 60, 88), D.GOLD, 12)
	ci.draw_string(_big, Vector2(838, 105), "%02d" % PASS.rank(), HORIZONTAL_ALIGNMENT_CENTER, 60, 36, D.INK)
	D.type(ci, Vector2(854, 69), "REP", 16, D.INK, true)
	D.type(ci, Vector2(916, 74), PASS.title(), 25, D.IVORY, true)
	D.type(ci, Vector2(1096, 73), "%d / %d XP" % [xp, PASS.TIER], 16, D.GOLD)
	ci.draw_rect(Rect2(917, 84, 262, 4), Color("405061"))
	ci.draw_rect(Rect2(917, 84, 262.0*xp/PASS.TIER, 4), D.GOLD)
	D.type(ci, Vector2(916, 115), "NEXT    /    "+PASS.goal(), 17, D.ICE)


## Select the previous / next map and reload the menu scene on it. Returns the new map id.
func cycle_map(dir: int) -> String:
	var ids := MapRegistry.ids()
	var cur := MapRegistry.active().id if MapRegistry.active() != null else MapRegistry.DEFAULT_ID
	var nid := ids[posmod(ids.find(cur) + dir, ids.size())]
	MapRegistry.select(nid)
	AudioDirector.play_sfx("cycle", Vector3.ZERO, -6.0)
	if game != null and game.main != null and get_tree().current_scene == game.main:
		get_tree().reload_current_scene.call_deferred()
	return nid


func _draw_map_picker(ci: CanvasItem) -> void:
	var md := MapRegistry.active()
	if md == null:
		return
	var panel := Rect2(822, 514, 392, 104)
	D.plate(ci, panel, Color("0b111bec"))
	if _map_thumb:
		ci.draw_texture_rect(_map_thumb, Rect2(835, 535, 112, 62), false)
	var ids := MapRegistry.ids()
	var sel := ids.find(md.id)
	var tag := "ARENA   %02d / %02d     /     %s" % [sel + 1, ids.size(), BRIEF.diameter(md)]
	D.type(ci, Vector2(964, 541), tag, 15, D.GOLD)
	D.PADS.draw_key(ci, Vector2(1187, 536), D.pad_label("L3") if D.using_pad() else "M", D.GOLD, 22)
	D.type(ci, Vector2(963, 573), md.display_name.to_upper(), 27, D.IVORY, true)
	D.type(ci, Vector2(964, 598), BRIEF.best(md), 17, D.ICE, true)
	_map_hit.clear()
	for dir in [-1, 1]:
		var c := Vector2(1018 + dir * 213, 566)
		var pts := PackedVector2Array([c + Vector2(-dir * 4, -10), c + Vector2(dir * 5, 0), c + Vector2(-dir * 4, 10)])
		ci.draw_polyline(pts, D.GOLD, 4, true)
		_map_hit["prev" if dir < 0 else "next"] = Rect2(c - Vector2(20, 52), Vector2(40, 104))
	_map_hit.card = panel


# ------------------------------------------------------------ flow (Muse's hooks)

func _open_maps() -> void:
	_on_play()
	_playlist.open_arenas(true)


func _on_play() -> void:
	_ui.hide()
	if _playlist == null:
		_playlist = Playlist.new()
		_playlist.name = "Playlist"
		add_child(_playlist)
		_playlist.selected.connect(_choose_match)
		_playlist.cancelled.connect(_close_playlist)
		_playlist.online_action.connect(_online_action)
		_playlist.stories.connect(_play_story)
		if not MapRegistry.selected_id.is_empty():
			_playlist.focus_arena(game.map.id)
		if _second:
			_playlist.toggle_split()
	_playlist.resume()


func _close_playlist() -> void:
	_playlist.hide()
	_match_options.clear()
	_ui.show()
	_play_button.grab_focus()


func _choose_match(opts: Dictionary) -> void:
	_match_options = opts.duplicate(true)
	if _sampler:
		_match_options.demo = true
	if _panel:
		_desk_focus = get_viewport().gui_get_focus_owner()
		_panel.hide()
	if _playlist:
		_playlist.hide()
	open_car_select()


func open_car_select() -> void:
	if _select != null:
		return
	var two: bool = _match_options.get("mode") == "clash" or _match_options.get("seats") in ["coop", "duel"]
	_select = CarSelect.new()
	_select.name = "CarSelect"
	if _playlist:
		_select.arena_loader = _playlist.take_loader()
	_select.configure(_match_options, two)
	_select.chosen.connect(_on_car_chosen)
	_select.cancelled.connect(_close_select)
	_ui.hide()
	add_child(_select)


func _close_select() -> void:
	if _select != null:
		_select.hide()
		_select.queue_free()
		_select = null
	_match_options = {}
	if _direct_training:
		_direct_training = false
		_ui.show()
		_play_button.grab_focus()
	elif _panel:
		_panel.show()
		if is_instance_valid(_desk_focus) and _desk_focus.is_visible_in_tree():
			_desk_focus.grab_focus()
	elif _sampler:
		_ui.show()
		_sampler.last.grab_focus()
	elif _playlist:
		_playlist.resume()
	else:
		_ui.show()
		_play_button.grab_focus()


func _on_car_chosen(v: String) -> void:
	var opts := _match_options.duplicate(true)
	var finish := _select.finish_name()
	var ids: Array[String] = [v]
	var finishes: Array[String] = [finish]
	if opts.get("night_crew", false):
		opts = NIGHT.crew(v)
	elif opts.get("night_duel", false):
		opts = NIGHT.duel(v)
	elif opts.has("tour") and _panel:
		opts = PASS.checkpoint(v)
	if _select.split:
		ids.append(_select.variant(1))
		finishes.append(_select.finish_name(1))
		if opts.get("driver_duel", false):
			opts = ALBUM.driver_duel(v)
			opts.rivals = ids
		opts.devices = _select.pair.duplicate()
	if not opts.is_empty() and (_sampler or opts.get("mode") != "deathmatch" or opts.get("map") != game.map.id or
			opts.has("tour") or opts.get("drills", false) or opts.get("weather", "auto") != "auto"):
		opts.merge({"variant": v, "garage_ids": ids, "garage_finishes": finishes, "autostart": true}, true)
		_depart(opts)
		return
	if game != null:
		game.options.merge({"variant": v, "garage_ids": ids, "garage_finishes": finishes}, true)
		CarRoster.apply(game.player_car, game.player, v, finish)
	super._on_play()


func _on_settings() -> void:
	# Full settings menu (#25) — superset of the old volume-only panel; volume
	# persistence stays in sync with AudioDirector's [audio] keys (UserSettings).
	if _settings != null:
		return
	_settings = SettingsMenu.new()
	_settings.name = "SettingsMenu"
	_settings.scene_root = game.main if game != null else null
	add_child(_settings)
	_settings.closed.connect(_close_settings)
	if _sampler:
		_sampler.hide()
	else:
		_ui.get_node("Buttons").hide()


func _close_settings() -> void:
	_settings = null
	if _sampler:
		_sampler.show()
		_sampler.last.grab_focus()
		return
	_ui.get_node("Buttons").show()
	(_buttons[2].btn as Button).grab_focus()   # SETTINGS


func _open_desk(desk: Control, focus: Button) -> void:
	_return_focus = focus
	_ui.hide()
	_panel = desk
	desk.connect("cancelled", _close_panel)
	if desk.has_signal("garage_requested"):
		desk.connect("garage_requested", _choose_match)
	add_child(desk)


func _on_controls() -> void:
	var current := get_viewport().gui_get_focus_owner() as Button
	_open_desk(preload("res://scripts/ui/pit_guide.gd").new(), current if current else _play_button)


func _on_online() -> void:
	# Steam's party leader shortcut should land on playlists, never a keypad.
	if _panel:
		_close_panel()
	_on_play()
	_playlist.set_online(true)


func _on_join() -> void:
	_online_action("join", 4, "", split_enabled())


func split_enabled() -> bool:
	return _playlist.split if _playlist else _second


func _play_story(duel: bool) -> void:
	if duel:
		var saved := PREFS.saved_wire(0)
		var id: String = CarRoster.from_wire(saved) if saved else CarRoster.ORDER[PASS.value("last_driver") % CarRoster.ORDER.size()]
		_choose_match(ALBUM.driver_duel(id))
		return
	_from_play = true
	_playlist.hide()
	_open_desk(ALBUM.new(), _play_button)


func _online_action(action: String, rule: int, arena: String, split: bool) -> void:
	_from_play = _playlist != null and _playlist.visible
	if _from_play:
		_playlist.hide()
	var desk := preload("res://scripts/ui/online_desk.gd").new()
	desk.launch.connect(_launch_online)
	_open_desk(desk, _buttons[1].btn)
	desk.configure(rule, arena, split, action == "join")
	_arenas = desk.arenas
	if action in ["host", "find"]:
		desk.quick_launch(action == "find")


func _depart(opts: Dictionary) -> void:
	var tree := get_tree()
	MatchMenu.launch(tree, opts)
	preload("res://scripts/ui/grid_departure.gd").show_between(tree, opts)


func _launch_online(opts: Dictionary) -> void:
	if _from_play:
		# Carry UI intent across an arena reload. Discard search IDs and room
		# credentials when backing out, so the next action is the player's.
		opts.return_play = {"mode": _playlist.mode, "arena": _playlist.arena_id(), "split": opts.online.couch}
	_depart(opts)


func _close_panel() -> void:
	if _panel.has_method("split_enabled"):
		_second = _panel.split_enabled()
		if _playlist and _playlist.split != _second:
			_playlist.toggle_split()
			_playlist.hide()
	_panel.hide()
	_panel.queue_free()
	_panel = null
	if _from_play:
		_from_play = false
		_playlist.resume()
	else:
		_ui.show()
		_return_focus.grab_focus()


func _hide_title() -> void:
	for item in _hidden_in_menu:
		if is_instance_valid(item):
			item.show()
	_hidden_in_menu.clear()
	if is_instance_valid(_showroom):
		_showroom.queue_free()
	if _orbit != null and is_instance_valid(_orbit):
		_orbit.queue_free()
		_orbit = null
	if game != null and game.cam != null:
		game.cam.current = true
	if game != null:
		game.menu_enter_starts = true
	super._hide_title()

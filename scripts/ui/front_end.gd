extends TitleScreen
class_name FrontEnd

## Play opens the playlist, then the garage for deathmatch or a Heatball kickoff.
## Menu camera and showroom car live in the arena and leave together before play.

const D := preload("res://scripts/ui/ui_theme.gd")
var _showroom: Node3D
var _hidden_in_menu: Array[Node3D] = []
const QUALITY := ["performance", "balanced", "cinematic"]
var _quality: OptionButton
var _original_quality: String

var _ui: Control
var _fx: Control
var _buttons: Array = []         ## [{btn, icon}]
var _orbit: Camera3D
var _orbit_mask := 0
var _select: CarSelect
var _playlist: Playlist
var _match_options := {}
var _clock2 := 0.0
var _panel: CenterContainer
var _dim: ColorRect
var _big: Font
var _map_thumb: Texture2D
var _map_hit := {}               ## "prev"/"next"/"card" -> Rect2 (screen) for mouse picks


func _ready() -> void:
	layer = 20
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

	var col := VBoxContainer.new()
	col.name = "Buttons"
	col.add_theme_constant_override("separation", 14)
	_ui.add_child(col)
	_play_button = _make_btn("PLAY", "play", col)
	_play_button.pressed.connect(_on_play)
	_make_btn("ONLINE", "car", col).pressed.connect(_on_online)
	_make_btn("SETTINGS", "settings", col).pressed.connect(_on_settings)
	_make_btn("QUIT", "quit", col).pressed.connect(_on_quit)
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
	col.add_theme_constant_override("separation", 8)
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
		"furnace": Vector3(-16, 0, -10)
	}
	var map_id := game.map.id if game.map else MapRegistry.active().id
	_showroom.position = spots.get(map_id, Vector3.ZERO)
	_showroom.rotation.y = 0.49 if map_id == "corniche" else -0.06
	var hero := CarVisual.new()
	hero.position.y = 0.54
	_showroom.add_child(hero)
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
	# Avoid rendering the world behind the full-screen playlist or garage.
	if _select != null or (_playlist and _playlist.visible):
		_orbit.cull_mask = 0
		return
	if _orbit.cull_mask == 0:
		_orbit.cull_mask = _orbit_mask
	# A slow dolly around the front wheel, leaving the left third free for navigation.
	var a := 0.77 + sin(_clock2 * 0.18) * 0.24
	var back := Vector3(-sin(a), 0, -cos(a))
	var right := Vector3.UP.cross(back)
	var d := 8.5 + 0.35 * cos(_clock2 * 0.31)
	var at := Vector3(0, 0.76, 0) - right * 1.60
	var eye := Vector3(0, 1.85 + 0.46 * sin(_clock2 * 0.27), 0) + back * d
	_orbit.look_at_from_position(_showroom.to_global(eye), _showroom.to_global(at), Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if _select != null or (_playlist and _playlist.visible):
		return
	if _panel:
		if event.is_action_pressed("ui_cancel"):
			_close_panel()
			get_viewport().set_input_as_handled()
		return
	# Map picker: left / right (or click the arrows / card) cycles the arena; the menu reloads
	# with the new map orbiting behind it.
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
		cycle_map(-1 if event.is_action_pressed("ui_left") else 1)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for k in _map_hit:
			if (_map_hit[k] as Rect2).has_point(event.position):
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
	if _select != null:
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
		D.type(ci, Vector2(0, 68 + i), "JUNKYARD", 80, D.IVORY if i == 0 else base, true)
		D.type(ci, Vector2(-2, 188 + i), "HEAT", 161, D.HOT if i == 0 else base, true)
	D.slashes(ci, Vector2(474, 89), 100, 2, D.GOLD)
	ci.draw_set_transform(Vector2.ZERO)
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
	_draw_map_picker(ci)
	ci.draw_rect(Rect2(0, 645, 1280, 75), Color("090e17dc"))
	ci.draw_rect(Rect2(0, 645, 1280, 1), Color(D.IVORY, 0.25))
	var pad := not Input.get_connected_joypads().is_empty()
	D.prompt(ci, Vector2(65, 681), "A" if pad else "ENTER", "SELECT", D.GOLD)
	D.prompt(ci, Vector2(265, 681), "D-PAD" if pad else "LEFT / RIGHT", "ARENA")
	HudIcons.draw(ci, "car", Vector2(882, 680), 13, D.ICE)
	HudIcons.draw(ci, "car", Vector2(913, 680), 13, D.HOT)
	D.type(ci, Vector2(944, 686), "HEATBALL   /   SPLIT SCREEN", 15, D.IVORY)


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
	var panel := Rect2(822, 534, 392, 84)
	D.plate(ci, panel, Color("0b111bec"))
	if _map_thumb:
		ci.draw_texture_rect(_map_thumb, Rect2(835, 545, 112, 62), false)
	var ids := MapRegistry.ids()
	var sel := ids.find(md.id)
	D.type(ci, Vector2(965, 562), "ARENA    %02d   /   %02d" % [sel + 1, ids.size()], 13, D.GOLD)
	D.type(ci, Vector2(966, 595), md.display_name.to_upper(), 24, D.IVORY, true)
	_map_hit.clear()
	for dir in [-1, 1]:
		var c := Vector2(1018 + dir * 213, 576)
		var pts := PackedVector2Array([c + Vector2(-dir * 4, -10), c + Vector2(dir * 5, 0), c + Vector2(-dir * 4, 10)])
		ci.draw_polyline(pts, D.GOLD, 4, true)
		_map_hit["prev" if dir < 0 else "next"] = Rect2(c - Vector2(20, 42), Vector2(40, 84))
	_map_hit.card = panel


# ------------------------------------------------------------ flow (Muse's hooks)

func _on_play() -> void:
	_ui.hide()
	if _playlist == null:
		_playlist = Playlist.new()
		_playlist.name = "Playlist"
		add_child(_playlist)
		_playlist.selected.connect(_choose_match)
		_playlist.cancelled.connect(_close_playlist)
	if not MapRegistry.selected_id.is_empty():
		_playlist.index = 3 + MapRegistry.ids().find(game.map.id)
	_playlist.show()


func _close_playlist() -> void:
	_playlist.hide()
	_match_options.clear()
	_ui.show()
	_play_button.grab_focus()


func _choose_match(opts: Dictionary) -> void:
	_match_options = opts
	if opts.mode == "heatball":
		MatchMenu.launch(get_tree(),opts)
		return
	_playlist.hide()
	open_car_select()


func open_car_select() -> void:
	if _select != null:
		return
	_select = CarSelect.new()
	_select.name = "CarSelect"
	var cur := "hero"
	if game != null and game.player_car != null and game.player_car.has_meta("visual_variant"):
		cur = str(game.player_car.get_meta("visual_variant"))
	add_child(_select)
	_select.select(maxi(CarRoster.ORDER.find(cur), 0))
	_select.chosen.connect(_on_car_chosen)
	_select.cancelled.connect(_close_select)
	var col: Control = _ui.get_node("Buttons")
	col.visible = false


func _close_select() -> void:
	if _select != null:
		_select.queue_free()
		_select = null
	var col: Control = _ui.get_node("Buttons")
	col.visible = true
	if _playlist and not _match_options.is_empty():
		_playlist.show()
	else:
		_play_button.grab_focus()


func _on_car_chosen(v: String) -> void:
	if not _match_options.is_empty() and _match_options.map != game.map.id:
		_match_options.merge({"variant":v,"autostart":true})
		MatchMenu.launch(get_tree(),_match_options)
		return
	if game != null:
		CarRoster.apply(game.player_car, game.player, v)
	super._on_play()


func _on_settings() -> void:
	var box := _open_panel("SETTINGS")
	_caption(box, "GRAPHICS")
	_quality = OptionButton.new()
	for q in QUALITY:
		_quality.add_item(q.to_upper())
	var cfg := ConfigFile.new()
	cfg.load(NetSession.SETTINGS)
	_original_quality = str(cfg.get_value("video", "quality", "balanced"))
	var preset := QUALITY.find(_original_quality)
	_quality.select(preset if preset >= 0 else 1)
	_quality.custom_minimum_size.y = 42
	box.add_child(_quality)
	for bus in ["Master","Music","Engine","SFX"]:
		var idx := AudioServer.get_bus_index(bus)
		if idx < 0:
			continue
		_caption(box,bus.to_upper())
		var slider := HSlider.new()
		slider.max_value = 100
		slider.value = roundi(100*db_to_linear(AudioServer.get_bus_volume_db(idx)))
		slider.custom_minimum_size = Vector2(430,25)
		slider.value_changed.connect(_volume.bind(bus))
		box.add_child(slider)
	_panel_button(box, "APPLY", _close_panel)
	_quality.grab_focus()


func _volume(value: float, bus: String) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus),linear_to_db(value / 100.0))
	var cfg := ConfigFile.new()
	cfg.load(NetSession.SETTINGS)
	cfg.set_value("audio",bus,value)
	cfg.save(NetSession.SETTINGS)


func _open_panel(title: String) -> VBoxContainer:
	_ui.hide()
	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.color = Color("060b16a9")
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)
	_panel = CenterContainer.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)
	var plate := PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("101a27f9")
	bg.border_color = HudIcons.HOT
	bg.border_width_top = 5
	bg.set_content_margin_all(32)
	plate.add_theme_stylebox_override("panel",bg)
	_panel.add_child(plate)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	plate.add_child(box)
	var header := Label.new()
	header.text = title
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.add_theme_font_override("font",_big)
	header.add_theme_font_size_override("font_size",34)
	box.add_child(header)
	return box


func _caption(box: VBoxContainer, label: String) -> void:
	var text := Label.new()
	text.text = label
	text.add_theme_color_override("font_color", D.GOLD)
	text.add_theme_font_size_override("font_size",15)
	box.add_child(text)


func _panel_button(parent: Control, label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size.y = 46
	D.style_button(b)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _close_panel() -> void:
	if is_instance_valid(_quality):
		var q: String = QUALITY[_quality.selected]
		if q != _original_quality:
			var cfg := ConfigFile.new()
			cfg.load(NetSession.SETTINGS)
			cfg.set_value("video", "quality", q)
			cfg.save(NetSession.SETTINGS)
			if game.main == get_tree().current_scene:
				get_tree().reload_current_scene.call_deferred()
		_quality = null
	_dim.queue_free()
	_panel.queue_free()
	_panel = null
	_ui.show()
	_play_button.grab_focus()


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


# --- Online (multiplayer plan step 3) ------------------------------------------------------------
# A small panel: server host and database name (saved to user://settings.cfg, defaults local / carcombat) and
# CREATE / JOIN. Either reloads the arena as an OnlineMode match on that host.

var _host_edit: LineEdit
var _db_edit: LineEdit
var _arenas: OptionButton


func _on_online() -> void:
	var box := _open_panel("ONLINE DEATHMATCH")
	_caption(box,"SERVER")
	_host_edit = LineEdit.new()
	_host_edit.custom_minimum_size = Vector2(490,40)
	_host_edit.text = NetSession.saved_host()
	_host_edit.placeholder_text = NetSession.DEFAULT_HOST
	box.add_child(_host_edit)
	_caption(box,"DATABASE")
	_db_edit = LineEdit.new()
	_db_edit.text = NetSession.saved_database()
	_db_edit.placeholder_text = NetSession.DEFAULT_DB
	box.add_child(_db_edit)
	_caption(box,"ARENA   /   MATCH THE HOST")
	_arenas = OptionButton.new()
	for arena in MapRegistry.maps_for_mode("deathmatch"):
		_arenas.add_item(arena.display_name.to_upper())
		var i := _arenas.item_count-1
		_arenas.set_item_metadata(i,arena.id)
		if arena.id == game.map.id:
			_arenas.select(i)
	box.add_child(_arenas)
	var row := HBoxContainer.new()
	box.add_child(row)
	_panel_button(row,"CREATE",_go_online.bind(true)).grab_focus()
	_panel_button(row,"TEAMS",_go_online.bind(true, "team_deathmatch"))
	_panel_button(row,"JOIN",_go_online.bind(false))
	_panel_button(row,"BACK",_close_panel)


func _go_online(create: bool, mode := "deathmatch") -> void:
	var h := _host_edit.text.strip_edges()
	if h == "":
		h = NetSession.DEFAULT_HOST
	NetSession.save_host(h)
	var db := _db_edit.text.strip_edges()
	if db == "":
		db = NetSession.DEFAULT_DB
	NetSession.save_database(db)
	MatchMenu.launch(get_tree(),{"map":_arenas.get_item_metadata(_arenas.selected),
		"online":{"host":h, "database":db, "create":create, "mode":mode, "one_time_token":false}})

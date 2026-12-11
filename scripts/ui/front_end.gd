extends TitleScreen
class_name FrontEnd

## Visual main menu (#32) built ON Muse's TitleScreen (#24): same wiring (game, arena_name),
## Play opens the playlist, then the garage for a deathmatch or a Heatball kickoff.
## This subclass only replaces the look — live arena behind a slow orbiting camera, dark grit
## vignette, logo, big stencil buttons with glyphs, controls as keycaps + glyphs — and puts the
## car select (CarSelect) between PLAY and the countdown. title_screen.gd is not modified.

var _ui: Control
var _fx: Control
var _buttons: Array = []         ## [{btn, icon}]
var _orbit: Camera3D
var _select: CarSelect
var _playlist: Playlist
var _match_options := {}
var _clock2 := 0.0
var _panel: CenterContainer
var _big: Font
var u := 1.0
var _map_thumb: TextureRect      ## map picker (#maps): thumbnail of the loaded arena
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
	_make_btn("ONLINE", "play", col).pressed.connect(_on_online)
	_make_btn("SETTINGS", "settings", col).pressed.connect(_on_settings)
	_make_btn("QUIT", "quit", col).pressed.connect(_on_quit)
	_map_thumb = TextureRect.new()
	_map_thumb.name = "MapThumb"
	_map_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_map_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var md := MapRegistry.active()
	if md != null and ResourceLoader.exists(md.thumbnail):
		_map_thumb.texture = load(md.thumbnail)
	_ui.add_child(_map_thumb)
	_layout()
	get_viewport().size_changed.connect(_layout)

	if game != null and game.hud != null:
		game.hud.visible = false
	if game != null:
		game.menu_enter_starts = false
	if game != null and game.main != null:
		_orbit = Camera3D.new()
		_orbit.name = "MenuOrbitCam"
		_orbit.fov = 55.0
		game.main.add_child(_orbit)
		_orbit.current = true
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
	b.add_theme_color_override("font_color", Color(HudIcons.BONE, 0.75))
	b.add_theme_color_override("font_hover_color", HudIcons.BONE)
	b.add_theme_color_override("font_focus_color", HudIcons.BONE)
	b.add_theme_color_override("font_pressed_color", HudIcons.HOT)
	b.add_theme_color_override("font_outline_color", HudIcons.INK)
	b.add_theme_constant_override("outline_size", 8)
	b.mouse_entered.connect(b.grab_focus)
	parent.add_child(b)
	_buttons.append({"btn": b, "icon": icon})
	return b


func _layout() -> void:
	var vs := get_viewport().get_visible_rect().size
	u = clampf(vs.y / 1080.0, 0.5, 2.0)
	var col: VBoxContainer = _ui.get_node("Buttons")
	col.position = Vector2(170.0 * u, vs.y * 0.47)
	col.add_theme_constant_override("separation", int(16.0 * u))
	for e in _buttons:
		var b: Button = e.btn
		b.custom_minimum_size = Vector2(520.0 * u, 84.0 * u)
		b.add_theme_font_size_override("font_size", int(54.0 * u))
		b.add_theme_constant_override("outline_size", int(8.0 * u))
		var pad := StyleBoxEmpty.new()
		pad.content_margin_left = 96.0 * u
		for s in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(s, pad)


func _process(delta: float) -> void:
	super._process(delta)
	_clock2 += delta
	_update_orbit(delta)
	if _fx:
		_fx.queue_redraw()


func _update_orbit(_delta: float) -> void:
	if _orbit == null or not is_instance_valid(_orbit):
		return
	var a := 0.6 + _clock2 * 0.06
	var pos := Vector3(cos(a) * 58.0, 16.0 + 3.0 * sin(_clock2 * 0.15), sin(a) * 58.0)
	_orbit.look_at_from_position(pos, Vector3(0, 3.0, 0), Vector3.UP)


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
	var ci := _fx
	var vp := ci.size
	u = clampf(vp.y / 1080.0, 0.5, 2.0)
	if _map_thumb != null:
		_map_thumb.visible = _select == null
	if _select != null:
		return
	# Vignette: heavy dark on the left (menu side), fading right so the arena reads.
	var dark := Color(0.02, 0.012, 0.008, 0.88)
	var clear := Color(0.02, 0.012, 0.008, 0.0)
	ci.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(vp.x * 0.62, 0), Vector2(vp.x * 0.62, vp.y), Vector2(0, vp.y)]),
		PackedColorArray([dark, clear, clear, dark]))
	ci.draw_polygon(PackedVector2Array([Vector2(0, vp.y * 0.72), Vector2(vp.x, vp.y * 0.72), Vector2(vp.x, vp.y), Vector2(0, vp.y)]),
		PackedColorArray([clear, clear, Color(dark, 0.8), Color(dark, 0.8)]))
	ci.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(vp.x, 0), Vector2(vp.x, vp.y * 0.16), Vector2(0, vp.y * 0.16)]),
		PackedColorArray([Color(dark, 0.7), Color(dark, 0.7), clear, clear]))
	# Grit: deterministic scratches + film grain specks.
	var rng := RandomNumberGenerator.new()
	rng.seed = 99 + int(_clock2 * 12.0) % 3
	for i in 70:
		var p := Vector2(rng.randf() * vp.x, rng.randf() * vp.y)
		ci.draw_rect(Rect2(p, Vector2(2, 2) * u), Color(1, 0.9, 0.7, 0.05))
	rng.seed = 7
	for i in 14:
		var p := Vector2(rng.randf() * vp.x, rng.randf() * vp.y)
		ci.draw_line(p, p + Vector2(rng.randf_range(-1, 1) * 40.0, rng.randf_range(60, 220)) * u, Color(1, 0.85, 0.6, 0.035), 1.0)
	# Logo: JUNKYARD over a blood-red brush stroke HEAT.
	var lx := 150.0 * u
	var ly := vp.y * 0.13
	HudIcons.text(ci, _big, Vector2(lx, ly + 96.0 * u), "JUNKYARD", int(120.0 * u), HudIcons.BONE, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u))
	HudIcons.banner(ci, Rect2(lx + 60.0 * u, ly + 116.0 * u, 560.0 * u, 140.0 * u), Color(HudIcons.BLOOD, 0.95), 21, 0.3)
	var flick := 0.92 + 0.08 * sin(_clock2 * 17.0) * sin(_clock2 * 5.3)
	HudIcons.text(ci, _big, Vector2(lx + 130.0 * u, ly + 230.0 * u), "HEAT", int(130.0 * u), Color(1.0, 0.78 * flick, 0.3), HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u))
	HudIcons.draw(ci, "napalm", Vector2(lx + 82.0 * u, ly + 188.0 * u), 42.0 * u, Color(1.0, 0.6, 0.12))
	# Button slabs: focused one gets a hot brush stroke + glyph, others a faint plate.
	for e in _buttons:
		var b: Button = e.btn
		var r := Rect2(b.global_position, b.size)
		var focused := b.has_focus()
		if focused:
			var wob := 6.0 * u * sin(_clock2 * 6.0)
			HudIcons.banner(ci, Rect2(r.position.x - 30.0 * u, r.position.y + 4.0 * u, r.size.x + wob, r.size.y - 8.0 * u),
				Color(HudIcons.HOT, 0.92), 33, 0.3)
		else:
			HudIcons.banner(ci, Rect2(r.position.x - 30.0 * u, r.position.y + 10.0 * u, r.size.x * 0.8, r.size.y - 20.0 * u),
				Color(HudIcons.INK, 0.55), 34, 0.3)
		HudIcons.draw(ci, e.icon, Vector2(r.position.x + 46.0 * u, r.get_center().y), 24.0 * u,
			HudIcons.BONE if focused else Color(HudIcons.BONE, 0.6))
	# Feature art doubles as a preview of the new playlist.
	if _play_button.has_focus():
		var r := Rect2(vp.x-657*u,85*u,566*u,318*u)
		ci.draw_rect(r.grow(6*u),Color("0a1020"))
		ci.draw_texture_rect(preload("res://assets/maps/heatball.jpg"),r,false)
		HudIcons.banner(ci,Rect2(r.position+Vector2(-25,253)*u,Vector2(478,85)*u),Color("09233e"),2)
		HudIcons.text(ci,_big,r.position+Vector2(10,315)*u,"HEATBALL",int(64*u),Color("42dfff"))
		HudIcons.text(ci,_big,r.position+Vector2(0,381)*u,"2 V 2     /     SPLIT SCREEN",int(29*u),HudIcons.BONE)
	_draw_map_picker(ci, vp)
	# Controls strip: keycaps + glyphs instead of a sentence.
	var cx := 150.0 * u
	var cy := vp.y - 52.0 * u
	cx = _cap(ci, cx, cy, "WASD", "car")
	cx = _cap(ci, cx, cy, "SPACE", "handling")
	cx = _cap(ci, cx, cy, "LMB", "mg")
	cx = _cap(ci, cx, cy, "RMB", "rocket")
	cx = _cap(ci, cx, cy, "SHIFT", "heat")
	cx = _cap(ci, cx, cy, "E", "homing")
	cx = _cap(ci, cx, cy, "Q", "garage")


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


func _draw_map_picker(ci: CanvasItem, vp: Vector2) -> void:
	var md := MapRegistry.active()
	if md == null:
		return
	var w := 440.0 * u
	var h := w * 9.0 / 16.0
	var x := vp.x - w - 50.0 * u
	var y := 582.0 * u
	HudIcons.banner(ci, Rect2(x - 26.0 * u, y - 12.0 * u, w + 52.0 * u, h + 96.0 * u), Color(HudIcons.INK, 0.72), 52, 0.2)
	if _map_thumb != null:
		_map_thumb.position = Vector2(x, y)
		_map_thumb.size = Vector2(w, h)
		_map_thumb.visible = _map_thumb.texture != null
	if _map_thumb == null or _map_thumb.texture == null:
		ci.draw_rect(Rect2(x, y, w, h), Color(0.15, 0.1, 0.07, 0.9))
	ci.draw_rect(Rect2(x, y, w, h), Color(HudIcons.BONE, 0.6), false, 2.0 * u)
	# Name with < > arrows, then one pip per map.
	var ny := y + h + 50.0 * u
	HudIcons.text(ci, _big, Vector2(x, ny), md.display_name.to_upper(), int(38.0 * u), HudIcons.BONE, HORIZONTAL_ALIGNMENT_CENTER, w, int(6 * u))
	var pulse := 1.0 + 0.12 * sin(_clock2 * 5.0)
	var ay := ny - 14.0 * u
	var al := Vector2(x + 18.0 * u, ay)
	var ar := Vector2(x + w - 18.0 * u, ay)
	ci.draw_colored_polygon(PackedVector2Array([al + Vector2(14, -16) * u * pulse, al + Vector2(14, 16) * u * pulse, al + Vector2(-12, 0) * u * pulse]), HudIcons.HOT)
	ci.draw_colored_polygon(PackedVector2Array([ar + Vector2(-14, -16) * u * pulse, ar + Vector2(12, 0) * u * pulse, ar + Vector2(-14, 16) * u * pulse]), HudIcons.HOT)
	_map_hit = {"prev": Rect2(al - Vector2(30, 30) * u, Vector2(60, 60) * u), "next": Rect2(ar - Vector2(30, 30) * u, Vector2(60, 60) * u),
		"card": Rect2(x, y, w, h)}
	var ids := MapRegistry.ids()
	var pw := 22.0 * u
	var px := x + w * 0.5 - (ids.size() * (pw + 8.0 * u)) * 0.5
	for i in ids.size():
		var on := ids[i] == md.id
		ci.draw_rect(Rect2(px + i * (pw + 8.0 * u), ny + 16.0 * u, pw, 7.0 * u), HudIcons.HOT if on else Color(HudIcons.BONE, 0.35))


func _cap(ci: CanvasItem, x: float, y: float, label: String, icon: String) -> float:
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17.0 * u)).x + 20.0 * u
	var r := Rect2(x, y - 26.0 * u, w, 34.0 * u)
	ci.draw_rect(r.grow(2.0 * u), Color(HudIcons.INK, 0.9))
	ci.draw_rect(r, Color(HudIcons.BONE, 0.85))
	HudIcons.text(ci, f, Vector2(x, y - 2.0 * u), label, int(17.0 * u), HudIcons.INK, HORIZONTAL_ALIGNMENT_CENTER, w, 0)
	HudIcons.draw(ci, icon, Vector2(r.end.x + 24.0 * u, y - 9.0 * u), 13.0 * u, HudIcons.color_for(icon) if icon in ["mg", "rocket", "heat", "homing"] else HudIcons.BONE)
	return r.end.x + 58.0 * u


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
	var first: HSlider
	for bus in ["Master","Music","Engine","SFX"]:
		var idx := AudioServer.get_bus_index(bus)
		_caption(box,bus.to_upper())
		var slider := HSlider.new()
		slider.max_value = 100
		slider.value = roundi(100*db_to_linear(AudioServer.get_bus_volume_db(idx)))
		slider.custom_minimum_size = Vector2(430,25)
		slider.value_changed.connect(_volume.bind(bus))
		box.add_child(slider)
		if not first:
			first = slider
	_panel_button(box,"BACK",_close_panel)
	first.grab_focus()


func _volume(value: float, bus: String) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(bus),linear_to_db(value / 100.0))
	var cfg := ConfigFile.new()
	cfg.load(NetSession.SETTINGS)
	cfg.set_value("audio",bus,value)
	cfg.save(NetSession.SETTINGS)


func _open_panel(title: String) -> VBoxContainer:
	_ui.hide()
	_panel = CenterContainer.new()
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_panel)
	var plate := PanelContainer.new()
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("070d1af0")
	bg.border_color = HudIcons.HOT
	bg.border_width_top = 4
	bg.set_content_margin_all(32)
	plate.add_theme_stylebox_override("panel",bg)
	_panel.add_child(plate)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",12)
	plate.add_child(box)
	var header := Label.new()
	header.text = title
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_override("font",_big)
	header.add_theme_font_size_override("font_size",34)
	box.add_child(header)
	return box


func _caption(box: VBoxContainer, label: String) -> void:
	var text := Label.new()
	text.text = label
	text.add_theme_color_override("font_color",Color("ffce80"))
	text.add_theme_font_size_override("font_size",15)
	box.add_child(text)


func _panel_button(parent: Control, label: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size.y = 46
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _close_panel() -> void:
	_panel.queue_free()
	_panel = null
	_ui.show()
	_play_button.grab_focus()


func _hide_title() -> void:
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

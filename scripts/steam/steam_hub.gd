extends Node

## Steam is an optional transport for social actions. No native dependency in the
## editor, CI, portable release or offline game. Keep this node across arena loads.
const DIAG := preload("res://scripts/steam/steam_diagnostics.gd")
const RELEASE := preload("res://scripts/release_info.gd")
const TYPES := CarcombatTypes.MatchState
const NAMES := {"deathmatch": "Free for all", "team_deathmatch": "Teams", "royale": "Dust Crown", "duos": "Dust Duos",
	"bounty": "Bounty", "heatball": "Heatball", "rush": "965 Rush", "clash": "Split Screen"}

var social = preload("res://scripts/steam/steam_social.gd").new()
var progress = preload("res://scripts/steam/steam_progress.gd").new()
var connected := false
var _demo := OS.has_feature("steam_demo")
var deck := false
var panel
var _api
var _pad_identity := false
var _pad_poll := 0.0
var _poll := 0.0
var _overlay_active := false
var _transition := false
var _alert: Label
var _alert_time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	DIAG.start()
	if OS.has_feature("steam") and Engine.has_singleton("Steam"):
		_api = Engine.get_singleton("Steam")
		var app := int(ProjectSettings.get_setting("steam/initialization/app_data/app_id", 0))
		if app > 0 and _api.steamInit(app, false):
			if _api.getAppID() == app and _api.getSteamID() > 0:
				connected = true
				# Optional even on Steam. Missing APIs fall back to SDL metadata.
				if _api.has_method("inputInit") and _api.has_method("inputShutdown") and \
						_api.has_method("getControllerForGamepadIndex") and _api.has_method("getInputTypeForHandle"):
					_pad_identity = _api.inputInit(false)
				deck = OS.get_environment("SteamDeck") == "1" or _api.isRunningOnSteamHardware() == ClassDB.class_get_integer_constant(_api.get_class(), "STEAM_HARDWARE_TYPE_STEAM_DECK")
				UserSettings.deck = deck
				if not _demo:
					progress.start(_api)
					social.start(_api)
					social.room_requested.connect(_request, CONNECT_DEFERRED)
					social.notice.connect(_notify)
				_api.overlay_toggled.connect(_overlay)
				if deck:
					get_viewport().gui_focus_changed.connect(_keyboard)
				set_process(true)
				if not _demo:
					_cold_start.call_deferred()
			else:
				_api.steamShutdown()
	DIAG.platform(connected, deck)
	# The sampler always runs offline and already labels its mode. A
	# connection notice would cover the badge and imply a failed login.
	if OS.has_feature("steam") and not connected and not _demo:
		var offline := not str(ProjectSettings.get_setting("steam/accounts/issuer", "")).is_empty()
		_notify("Steam unavailable   /   Playing offline." if offline else "Steam unavailable   /   Local play and room codes are available.")
	elif DIAG.interrupted:
		_notify("Session interrupted   /   Settings   /   Display + Support")


func _cold_start() -> void:
	if not social.launch(_api.getLaunchCommandLine()):
		if not social.launch(" ".join(OS.get_cmdline_args())):
			social.launch(" ".join(OS.get_cmdline_user_args()))


func _keyboard(control: Control) -> void:
	if control is LineEdit and control.editable:
		var rect: Rect2 = control.get_screen_transform() * Rect2(Vector2.ZERO, control.size)
		_api.showFloatingGamepadTextInput(0, int(rect.position.x), int(rect.position.y), int(rect.size.x), int(rect.size.y))


func _overlay(active: bool, _initiated: bool, _app: int) -> void:
	_overlay_active = active
	if active and get_tree().current_scene:
		var menu = get_tree().current_scene.get_node_or_null("MatchMenu")
		if menu:
			menu.open_pause()


func _exit_tree() -> void:
	if connected:
		if not _demo:
			social.stop()
		if _pad_identity:
			_api.inputShutdown()
		_api.steamShutdown()
	DIAG.finish()


func _process(delta: float) -> void:
	if not connected:
		return
	_api.run_callbacks()
	if _pad_identity:
		_pad_poll -= delta
		if _pad_poll <= 0:
			_pad_poll = 1.0
			UITheme.PADS.refresh_steam(_api)
	progress.tick(delta)
	if _overlay_active and get_tree().current_scene:
		var menu = get_tree().current_scene.get_node_or_null("MatchMenu")
		if menu and not menu.visible:
			menu.open_pause()
	if _demo:
		return
	_poll += delta
	if _poll >= 1.0:
		refresh(_poll)
		_poll = 0.0


func refresh(delta := 0.0) -> void:
	var scene := get_tree().current_scene
	var game = scene.get_node_or_null("Game") if scene else null
	if not game or scene.has_node("TitleScreen"):
		social.update(delta, "In a party" if social.lobby else "In the garage", "", false, 0)
		return
	var arena: String = game.map.display_name
	var mode: String = NAMES.get(game.mode_id(), "Junkyard Heat")
	if not game is OnlineMode:
		social.update(delta, "%s — %s" % [mode, arena], "", false, 0)
		return
	var session: NetSession = game.session
	var gm = session.game_match() if session else null
	if not gm or session.resyncing or session.error_message or session._leaving:
		social.update(delta, "Online desk", "", false, 0)
		return
	var active := ""
	if session.host == RELEASE.HOST and session.database == RELEASE.DATABASE and gm.state in [TYPES.Live, TYPES.Lobby, TYPES.Countdown]:
		active = NetSession.room_code(session.match_id)
	var players: Array = session.client.db.match_player.find_by_match_id(session.match_id)
	var joinable: bool = active != "" and NetSession.accepts_friend(gm, players, session.bot_coop)
	if gm.mode_id == "team_deathmatch":
		var a := players.filter(func(p): return p.team == 1).size()
		mode = ("Co-op " if session.bot_coop else "") + "%dv%d" % [a, players.size() - a]
	var status := "On the podium — " + arena
	if gm.state == TYPES.Live:
		var left := ceili(game.time_left)
		status = "Fighting in %s — %s, %d:%02d left" % [arena, mode, left / 60, left % 60]
	elif gm.state in [TYPES.Lobby, TYPES.Countdown]:
		status = "%s — %s, %d drivers" % [arena, mode, players.size()]
	var humans := 0
	for p in players:
		if not p.connected or NetSession.is_bot(p):
			continue
		humans += 1
		if gm.state == TYPES.Live and p.id != session.mp_id and (not game.couch_session or p.id != game.couch_session.mp_id):
			social.remember(p.name)
	social.update(delta, status, active, joinable, humans)


func view_full_game() -> bool:
	var parent := int(ProjectSettings.get_setting("steam/parent_app_id", 0))
	if not _demo or parent <= 0 or parent == 480:
		_notify("Store page unavailable in this preview.")
		return false
	if connected and _api.isOverlayEnabled():
		_api.activateGameOverlayToStore(parent, 0)
		return true
	return OS.shell_open("https://store.steampowered.com/app/%d/" % parent) == OK


func open_friends() -> void:
	if _demo or not connected or not get_tree().current_scene or is_instance_valid(panel):
		return
	refresh()
	panel = load("res://scripts/steam/steam_friends.gd").new(self)
	get_tree().current_scene.add_child(panel)


func _notify(message: String) -> void:
	if is_instance_valid(panel):
		panel.message(message)
		return
	if not is_instance_valid(_alert):
		var layer := CanvasLayer.new()
		layer.layer = 90
		add_child(layer)
		_alert = Label.new()
		_alert.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_alert.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_alert.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		# The sampler has room beside its badge. The full title has a
		# wider First Drive card, so use the strip above it instead.
		_alert.position = Vector2(300, 14) if _demo else Vector2(210, 0)
		_alert.size = Vector2(680, 52) if _demo else Vector2(860, 36)
		_alert.add_theme_font_size_override("font_size", 20)
		_alert.add_theme_color_override("font_color", UITheme.GOLD)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("091424f5")
		_alert.add_theme_stylebox_override("normal", bg)
		layer.add_child(_alert)
	_alert.text = message
	_alert.show()
	_alert_time = Time.get_ticks_msec()
	var stamp := _alert_time
	await get_tree().create_timer(4.0).timeout
	if stamp == _alert_time:
		_alert.hide()


func _request(code: String, following: bool) -> void:
	var scene := get_tree().current_scene
	if _transition or not scene or not NetSession.parse_code(code):
		return
	if following and (not social.lobby or social.following != code):
		return
	var game = scene.get_node_or_null("Game")
	if game is OnlineMode and game.session:
		var s: NetSession = game.session
		if s.host == RELEASE.HOST and s.database == RELEASE.DATABASE and (s.match_id == code.to_int() or (s.requested_id == code.to_int() and not s.error_message)):
			_notify("You're already in this room.")
			return
	if scene.has_node("TitleScreen"):
		enter(code)
	elif following:
		# Never pull a driver out of a fight, a reconnect or a podium.
		_notify("New party room   /   Open Steam Friends to follow.")
	else:
		var menu = scene.get_node_or_null("MatchMenu")
		if menu:
			menu.open_pause()
		open_friends()
		if is_instance_valid(panel):
			panel.confirm_switch(code)


func enter(code: String) -> void:
	if _transition or not NetSession.parse_code(code):
		return
	var scene := get_tree().current_scene
	var game = scene.get_node_or_null("Game")
	var desk = get_tree().get_first_node_in_group("online_desk")
	if not desk or not desk.is_visible_in_tree():
		desk = scene.get_node_or_null("TitleScreen")
	var couch: bool = desk != null and desk.has_method("split_enabled") and desk.split_enabled()
	var devices := []
	if game is OnlineMode and game.couch_session:
		couch = true
		devices = [game.seats[0].car.input_source.device(), game.seats[1].car.input_source.device()]
	if couch and Input.get_connected_joypads().is_empty():
		_notify("Connect a controller for P2 to join together.")
		return
	_transition = true
	if game is OnlineMode and game.session:
		await game._leave_both()
	_transition = false
	if not is_instance_valid(scene) or scene != get_tree().current_scene:
		return
	var settings := ConfigFile.new()
	settings.load(NetSession.SETTINGS)
	var driver := str(settings.get_value("online", "driver", "")).strip_edges().left(16)
	if driver.is_empty():
		driver = "FALCON %03d" % (social.user % 1000)
	MatchMenu.launch(get_tree(), {"map": "safat", "devices": devices, "online": {"host": RELEASE.HOST,
		"database": RELEASE.DATABASE, "create": false, "code": code, "name": driver,
		"one_time_token": false, "steam_join": true, "couch": couch}})

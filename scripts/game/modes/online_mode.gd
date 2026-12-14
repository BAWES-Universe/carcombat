extends DeathmatchMode
class_name OnlineMode

## Online matches against the SpacetimeDB module (multiplayer plan step 3).
## - The local car is simulated here and sent with update_car_state at SEND_HZ. When the server
##   bumps spawn_seq (respawn) or correction_seq (clamped / rejected move) the car snaps to it.
## - Remote cars are kinematic copies placed INTERP_DELAY_S behind the newest car_state rows
##   (position lerp, rotation slerp, short velocity extrapolation), with RemoteCarInput.
## - Shots: the local player's go out through NetworkAuthority (fire_weapon / report_hit);
##   other players' fire_event rows spawn cosmetic projectiles that never deal damage here.
## - Health, kills, deaths, ammo, shield, pads and the match phase come from the server rows.
## Options: online = {host, database, create, name, one_time_token, [code]}.
## A friend code selects exactly one lobby. The authoritative mode and arena
## come from game_match. No player needs the host's local map selection.

const INVITED := preload("res://scripts/game/challengers.gd")
const GARAGE := preload("res://scripts/ui/garage_prefs.gd")
const DUOS := preload("res://scripts/game/duos.gd")
const SEND_HZ := 20.0
## Team deathmatch: team 1 / 2 colours for HUD and vehicle accents.
const TEAM_COLORS := {1: Color(1.0, 0.45, 0.1), 2: Color(0.25, 0.6, 1.0)}
const INTERP_DELAY_S := 0.10
const EXTRAPOLATE_MAX_S := 0.25
const ORD := preload("res://scripts/combat/special_ordnance.gd")
const PROJ := preload("res://scripts/combat/projectile.gd")

const DRIVER := preload("res://scripts/net/online_driver.gd")
const CHASE := preload("res://scripts/camera/chase_camera.gd")
const SPLIT_HUD := preload("res://scripts/ui/online_split_hud.gd")
const SEAT_UPGRADES := preload("res://scripts/ui/online_seat_upgrades.gd")

## The primary connection drives a single shared world. P2 sends independent
## proposals and state, never duplicate projectile, impact or world events.
var couch_session: NetSession
var seats: Array[Combatant] = []
var cameras: Array[CHASE] = []
var _drivers: Array[DRIVER] = []
var _split_hud: SPLIT_HUD
var _guest_upgrades: SEAT_UPGRADES
var bounty: RefCounted
var pitch   ## Shared online Heatball presentation, created once we know the actual playlist.
var session: NetSession
var authority: NetworkAuthority
var remotes := {}            ## mp_id -> Combatant
var _clock_off := {}         ## mp_id -> local - server clock offset (s)
var _buffers := {}           ## mp_id -> Array of {t, p: Vector3, q: Quaternion, v: Vector3}
var _send_acc := 0.0
var _pad_ready := {}
var _was_alive := {}
var lobby: OnlineLobby
var series_board
var upgrades_ui: OnlineUpgrades
var lobby_status := "CONNECTING"
var _placements := {}   ## server score = -place in Dust Crown
var _replaying := false
var _server_epoch_us := 0   ## sampled against a monotonic clock, independent of PC clock skew
var self_destructs := 0      ## arena or kill-floor deaths reported
var snaps := 0               ## spawn/correction snaps applied (tests read it)
var sent := 0                ## car updates sent


func mode_id() -> String:
	return session.mode_id if session and session.match_id else "deathmatch"


## Team points belong to the server seat. Personal kills reset on replacement.
## Older rooms may contain negative seats. Match TeamDeathmatch::apply_score.
static func team_scores(drivers: Array) -> Vector2i:
	var points := Vector2i.ZERO
	for c in drivers:
		if c.team in [1, 2]:
			points[c.team - 1] += maxi(0, int(c.get_meta("team_points", 0)))
	return points


func score_for(c) -> int:
	if storm:
		return _placements.get(c.net_id, 0)
	return bounty.score_for(c) if bounty else c.kills


func _ranks_before(a, b) -> bool:
	if storm:
		if score_for(a) != score_for(b):
			return score_for(a) < score_for(b)
		return preload("res://scripts/game/storm_rules.gd").strongest_first(a, b)
	return bounty.ranks_before(a, b) if bounty else super._ranks_before(a, b)


func _ready() -> void:
	options["bots"] = 0
	options["autostart"] = false
	super._ready()
	var o: Dictionary = options.get("online", {})
	session = NetSession.new()
	session.host = str(o.get("host", NetSession.saved_host()))
	session.database = str(o.get("database", NetSession.DEFAULT_DB if o.has("host") else NetSession.saved_database()))
	session.arena_id = map.id
	session.filter_mode = bool(o.get("filter_mode", false)) and not o.get("create", true) \
		and not o.has("code") and not o.has("rematch_after")
	session.bot_count = int(o.get("bot_count", 0))
	session.bot_skill = int(o.get("bot_skill", session.bot_skill))
	session.bot_coop = bool(o.get("bot_coop", false))
	session.couch = bool(o.get("couch", false))
	session.join_live = not session.filter_mode and (bool(o.get("join_live", false)) or o.has("code") or session.couch)
	if session.filter_mode:
		session.requested_id = int(o.get("search_room", 0))
	if o.has("series"):
		session.series = o.series
	if o.has("rematch_after"):
		session.rematch_after = o.rematch_after
		session.rematch_host = o.rematch_host
		session.join_wait_s = 45.0
	if o.has("code"):
		session.requested_id = NetSession.parse_code(str(o.code))
		if session.requested_id == 0:
			session.requested_id = -1
	session.arena_required.connect(_switch_arena, CONNECT_DEFERRED)
	session.create = bool(o.get("create", true))
	session.mode_id = str(o.get("mode", "deathmatch"))
	session.player_name = str(o.get("name", player.display_name))
	session.one_time_token = bool(o.get("one_time_token", true))
	authority = NetworkAuthority.new(session, player)
	MatchAuthority.install(authority)
	session.joined.connect(_on_joined)
	session.failed.connect(_on_failed)
	session.match_state_changed.connect(_on_match_state)
	session.player_row.connect(_on_player_row)
	session.player_left.connect(_on_player_left)
	session.car_row.connect(_on_car_row)
	session.pad_row.connect(_on_pad_row)
	session.fire_row.connect(_on_fire_row)
	session.signature_row.connect(_on_signature_row)
	session.signature_refused.connect(_on_signature_refused.bind(player))
	session.fire_refused.connect(_on_fire_refused)
	session.damage_row.connect(_on_damage_row)
	session.kill_row.connect(_on_kill_row)
	session.object_row.connect(_on_object_row)
	session.connection_lost.connect(_on_connection_lost)
	session.reconnected.connect(_on_reconnected)
	add_child(session)
	_hook_map_objects()
	_drivers.append(DRIVER.new(session, player))
	if session.couch:
		_prepare_couch()
	else:
		upgrades_ui = OnlineUpgrades.new(session)
	upgrades_ui.visible = false
	add_child(upgrades_ui)
	lobby = OnlineLobby.new(session)
	lobby.exit_requested.connect(_leave_lobby)
	add_child(lobby)
	series_board = preload("res://scripts/ui/online_series_board.gd").new(self)
	add_child(series_board)


## Construct both local seats before MatchMouse and DriveFeedback bind to the
## game. The second connection starts only after P1 has an exact room ID.
func _prepare_couch() -> void:
	couch_session = NetSession.new()
	couch_session.couch_guest = true
	couch_session.couch = true
	couch_session.create = false
	couch_session.one_time_token = session.one_time_token
	couch_session.join_live = session.join_live
	couch_session.player_name = session.player_name.left(13) + " P2"
	couch_session.joined.connect(_guest_joined)
	couch_session.failed.connect(_guest_failed)
	couch_session.connection_lost.connect(_guest_lost)
	couch_session.reconnected.connect(_guest_restored)
	couch_session.fire_refused.connect(_guest_refused)
	var previous: Array = options.get("devices", [])
	player_car.input_source = SeatInput.new(0, true, previous)
	player.display_name = "P1"
	player.color = FurnaceBay.COLORS[0]
	var car: CarController = CAR_SCENE.instantiate()
	car.name = "SecondCar"
	car.position = Vector3(0, -50, 0)
	car.input_source = SeatInput.new(1, true, previous)
	car.freeze = true
	car.hide()
	main.add_child(car)
	var second := Combatant.new()
	second.display_name = "P2"
	second.is_player = true
	couch_session.signature_refused.connect(_on_signature_refused.bind(second))
	second.color = FurnaceBay.COLORS[1]
	car.add_child(second)
	_wire(second, -1)   # Reserved until the server confirms this identity.
	if options.get("player_autopilot", false):
		var brain := BOT.new()
		brain.enabled = false
		car.add_child(brain)
	_drivers.append(DRIVER.new(couch_session, second))
	authority.guest = NetworkAuthority.new(couch_session, second)
	for i in 2:
		seats.append(_drivers[i].person)
		_add_view(i, seats[i].car)
	cam.queue_free()
	cam = cameras[0]
	main.cam = cam
	main.hud.hide()
	hud.hide()
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	_split_hud = SPLIT_HUD.new()
	_split_hud.game = self
	main.add_child(_split_hud)
	pickups.picked.connect(_split_hud.on_pickup)
	upgrades_ui = SEAT_UPGRADES.new(session)
	_guest_upgrades = SEAT_UPGRADES.new(couch_session)
	_guest_upgrades.seat_index = 1
	_guest_upgrades.hide()
	add_child(_guest_upgrades)
	_show_views(false)


func _add_view(index: int, car: CarController) -> void:
	var panel := SubViewportContainer.new()
	panel.stretch = true
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.anchor_right = 1.0
	panel.anchor_top = index * 0.5
	panel.anchor_bottom = panel.anchor_top + 0.5
	add_child(panel)
	var view := SubViewport.new()
	view.world_3d = main.get_world_3d()
	view.scaling_3d_scale = get_viewport().scaling_3d_scale
	view.audio_listener_enable_3d = index == 0
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	panel.add_child(view)
	var camera := CHASE.new()
	camera.target = car
	camera.seat_controls = car.input_source
	camera.fov_base = 52.0
	camera.fov_max = 63.0
	camera.distance = 9.0
	view.add_child(camera)
	PostFX.seat(camera, main.get_world_3d().environment)
	camera.snap_to_target()
	camera.current = true
	cameras.append(camera)
	_drivers[index].camera = camera


func _show_views(on: bool) -> void:
	_split_hud.visible = on
	_split_hud.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	for camera in cameras:
		var view := camera.get_viewport() as SubViewport
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _start_guest() -> void:
	couch_session.couch_owner = session.identity
	couch_session.host = session.host
	couch_session.database = session.database
	couch_session.arena_id = map.id
	couch_session.mode_id = session.mode_id
	couch_session.requested_id = session.match_id
	var holder := Node.new()
	holder.name = "GuestLink"
	add_child(holder)
	holder.add_child(couch_session)


## Request the saved loadout once, through the same per-seat acknowledgement
## path as player input. Live substitutes and reconnects keep server authority.
func _restore_pick(link: NetSession, seat: int) -> void:
	if link.match_state != CarcombatTypes.MatchState.Lobby or link.resyncing:
		return
	var row = link.player(link.mp_id)
	if not row or row.ready:
		return
	var online: Dictionary = options.get("online", {})
	var key := "car2" if seat else "car"
	var chosen := str(online[key]) if online.has(key) else GARAGE.saved_wire(seat)
	if CarRoster.valid_wire(chosen) and chosen != row.car_variant:
		lobby.pick(chosen, seat)


func _guest_joined(mid: int, mp: int) -> void:
	if mid != session.match_id or mp == session.mp_id or couch_session.identity == session.identity:
		_guest_failed("Could not reserve a separate seat.")
		return
	_bind_guest(mp)
	_restore_pick(couch_session, 1)
	var row = couch_session.player(mp)
	if row:
		_on_player_row(row)
	var pose = couch_session.car_state(mp)
	if pose:
		_on_car_row(pose)
	# A live insert may have populated a short-lived proxy on P1 before
	# the guest socket announced its identity. Carry over the shared row.
	var kit := session.client.db.signature_state.first_by_mp_id(mp)
	if kit:
		_on_signature_row(kit, true)
	if session.mode_id == "duos":
		session.duos_paired = await DUOS.pair(session, couch_session)
		if not session.duos_paired:
			_guest_failed("Could not pair both drivers. Retry before countdown.")
			return
	if state == PLAYING:
		_enable_guest()


func _bind_guest(mp: int) -> void:
	if seats[1].net_id == mp:
		return
	# Either socket can receive the insert first. Never leave an interpolated
	# copy of the guest in the local world.
	if remotes.has(mp):
		_on_player_left({"id": mp})
	NetIds.unregister(-1)
	seats[1].net_id = mp
	NetIds.register(mp, seats[1])
	seats[1].car.show()
	seats[1].car.freeze = pitch != null and (not seats[1].alive or not pitch._live)


func _enable_guest() -> void:
	if not couch_session.mp_id or couch_session.resyncing or session.resyncing:
		return
	var seat := seats[1]
	var menu := main.get_node_or_null("MatchMenu")
	seat.read_player_input = seat.alive and not options.get("player_autopilot", false) and not (menu and menu.visible)
	if seat.alive and seat.stunned <= 0.0:
		seat.car.input_enabled = true


func _guest_failed(reason: String) -> void:
	if not session.error_message and not session._leaving:
		session.error_message = "P2  /  " + reason
		_on_failed(session.error_message)
		session.leave(true)


func _guest_lost() -> void:
	_set_guest_neutral(true)


func _guest_restored() -> void:
	if session.resyncing or couch_session.resyncing:
		return
	# The other connection may have been delivering the stand-in's pose
	# during the outage. Restore only an active seat from the latest snapshot.
	var guest = couch_session.player(couch_session.mp_id)
	var row = couch_session.car_state(couch_session.mp_id)
	if guest and guest.alive and row:
		_drivers[1].forget_pose()
		_on_car_row(row)
	_set_guest_neutral(false)
	_split_hud.note("P2  /  BACK ONLINE")


func _set_guest_neutral(blocked: bool) -> void:
	var second := seats[1]
	var pause := main.get_node_or_null("MatchMenu")
	var neutral: bool = blocked or (pause and pause.visible) or session.resyncing or couch_session.resyncing
	if neutral:
		second.read_player_input = false
		second.want_mg = false
		second.want_rocket = false
		second.car.override_in = {"throttle": 0.0, "steer": 0.0, "handbrake": false, "nitro": false}
		second.car.use_override = true
	else:
		second.car.use_override = options.get("player_autopilot", false)
		if state == PLAYING:
			_enable_guest()


func _guest_refused(_shot_id: int, weapon: String) -> void:
	_restore_ammo(couch_session, seats[1], weapon)


func _link_for(c) -> NetSession:
	if c == player:
		return session
	if couch_session and c == seats[1]:
		return couch_session
	return null


func _local_driver(mp: int) -> Combatant:
	if session.mp_id == mp:
		return player
	if couch_session and seats[1].net_id == mp:
		return seats[1]
	return null


func _driver_for(c) -> DRIVER:
	for driver in _drivers:
		if c == driver.person:
			return driver
	return null


func _leave_both() -> void:
	if couch_session and couch_session.is_inside_tree():
		await couch_session.leave(true)
	await session.leave(true)


func _exit_tree() -> void:
	if couch_session:
		if couch_session.get_parent():
			couch_session.leave()
		else:
			couch_session.free()
	if session:
		session.leave()
	MatchAuthority.install(null)


func _switch_arena(next_map: String) -> void:
	if not is_inside_tree() or lobby.exiting:
		return
	var next := options.duplicate(true)
	next.map = next_map
	if session.rematch_after > 0:
		next.online.code = NetSession.room_code(session.requested_id)
	elif session.filter_mode:
		# A search result is not an invitation. Keep the lobby-only rule.
		next.online.search_room = session.requested_id
	MatchMenu.launch(get_tree(), next)


func _leave_lobby(retry: bool) -> void:
	await _leave_both()
	if not is_inside_tree():
		return
	if retry:
		var next := options.duplicate(true)
		next.online.erase("search_room")
		MatchMenu.launch(get_tree(), next)
	elif options.has("return_play"):
		MatchMenu.launch(get_tree(), {"title_screen": true, "return_play": options.return_play})
	else:
		get_tree().change_scene_to_file("res://main.tscn")


func _on_failed(reason: String) -> void:
	lobby_status = reason
	if pitch:
		pitch.hud.hide()
	print("NET failed: ", reason)
	# The menu state has no pause menu. Keep a real, navigable error panel
	# until the player chooses Retry or Back, even when the connection fails early.
	if state != MENU:
		flow.go(MENU)
		_set_frozen(true, true)
	if lobby:
		lobby.show()
	if upgrades_ui:
		upgrades_ui.hide()
	if hud:
		hud.hide()
	if couch_session:
		_show_views(false)
		_guest_upgrades.hide()
		couch_session.leave()


# --- map objects: destructible landmarks + hazard zones (server: map_object) -------------------

var map_objects := {}        ## key -> Destructible / HazardZone
var objects_broken := 0      ## breaks applied from server rows (tests read it)
var hazards_fired := 0       ## hazard WARN / ACTIVE applied from server rows

func _hook_map_objects() -> void:
	var nodes: Array = get_tree().get_nodes_in_group("map_destructible") + get_tree().get_nodes_in_group("map_hazard_zone")
	for n in nodes:
		var world: Node = n
		while world != null and not world.has_meta("map_id"):
			world = world.get_parent()
		if world == null:
			continue
		var key := str(world.get_path_to(n))
		n.net_key = key
		n.net_driven = true
		map_objects[key] = n
		if n is Destructible:
			n.net_hit.connect(func(amount: float, by):
				var link := _link_for(by)
				if link:
					link.hit_object(key, amount))
		else:
			n.net_trigger.connect(func(by, expl: bool):
				var link := _link_for(by)
				if link:
					link.trigger_hazard(key, expl))
	print("NET map objects: ", map_objects.keys())


func _on_object_row(row) -> void:
	var n = map_objects.get(row.key)
	if n == null:
		return
	var by = combatant_by_net_id(int(row.by_mp.unwrap())) if row.by_mp.is_some() else null
	if n is Destructible:
		n.hp = row.hp
		if row.state == 1 and not n.is_broken:
			objects_broken += 1
			n.break_now(by)
		elif row.state == 0 and n.is_broken:
			n.restore()
	else:
		if row.state in [1, 2] and n.state == HazardZone.IDLE:
			hazards_fired += 1
		n.net_apply(int(row.state), by)


func _on_connection_lost() -> void:
	# A disconnected driver's server car stays in play. Re-anchor to that
	# pose even if the server did not issue a correction during the outage.
	if (storm or pitch or session.bot_count > 0) and state == PLAYING:
		_drivers[0].forget_pose()
	if couch_session:
		_set_guest_neutral(true)
	if hud:
		hud.flash_message("RECONNECTING", Color(1.0, 0.75, 0.2), 30.0, "", "clock")


## Back after a drop: the server kept our seat. Drop remotes whose seats went away meanwhile;
## the resync rows (re-emitted by NetSession) refresh health, score and pads.
func _on_reconnected() -> void:
	for id in remotes.keys():
		if session.player(id) == null:
			_on_player_left({"id": id})
	if couch_session and couch_session.mp_id:
		_guest_restored()
	if hud:
		hud.flash_message("BACK ONLINE", Color(0.45, 1.0, 0.35), 1.2)


func _on_joined(_mid: int, mp: int) -> void:
	# Existing seats can be delivered by the SDK before the joined signal.
	if NetIds.lookup(player.net_id) == player:
		NetIds.unregister(player.net_id)
	player.net_id = mp
	NetIds.register(mp, player)
	# Joiners discover the playlist from the subscribed match, never a local hint.
	var gm = session.game_match()
	if gm and gm.mode_id == "heatball":
		pitch = preload("res://scripts/heatball/online_pitch.gd").new(self)
	if gm and gm.mode_id == "bounty":
		bounty = preload("res://scripts/game/bounty_board.gd").new()
	if gm and gm.mode_id in ["royale", "duos"]:
		match_seed = int(gm.seed)
		round_index = 1
		round_time = float(gm.time_limit_s)
		time_left = round_time
		setup_storm()
	_restore_pick(session, 0)
	lobby.visible = session.match_state == CarcombatTypes.MatchState.Lobby
	if couch_session:
		_start_guest()


# --- match phase -------------------------------------------------------------------------------

func ceasefire_left() -> float:
	if state != PLAYING or not session:
		return 0.0
	var gm = session.game_match()
	if gm == null or gm.state != CarcombatTypes.MatchState.Live or session.resyncing:
		return deployment_time()
	var age := maxf(0.0, (_now_us() - int(gm.state_changed_at)) / 1_000_000.0)
	return maxf(0.0, deployment_time() - age)


func _on_match_state(s: int) -> void:
	var room = session.game_match()
	if room:
		_sync_time(room.state_changed_at)
	if lobby:
		lobby.visible = s == CarcombatTypes.MatchState.Lobby
	if pitch:
		pitch.phase(s)
		return
	if upgrades_ui:
		upgrades_ui.visible = s == CarcombatTypes.MatchState.Live
	if couch_session:
		var playing := s == CarcombatTypes.MatchState.Live
		_show_views(playing or s == CarcombatTypes.MatchState.Countdown)
		_guest_upgrades.visible = playing
		if not playing:
			seats[1].read_player_input = false
	match s:
		CarcombatTypes.MatchState.Lobby:
			# A countdown can be cancelled if the second driver leaves.
			if state != MENU:
				flow.go(MENU)
				_set_frozen(true, true)
				countdown_left = 0
		CarcombatTypes.MatchState.Countdown:
			winner = null
			kill_log.clear()
			if state != COUNTDOWN:
				flow.go(COUNTDOWN)
			_update_deployment()
			_set_frozen(true, true)
		CarcombatTypes.MatchState.Live:
			if state != PLAYING:
				_begin_fight()
				if couch_session and couch_session.mp_id:
					_enable_guest()
				var menu = main.get_node_or_null("MatchMenu")
				if menu and menu.visible:
					player.read_player_input = false
				if storm and hud and not _rolling:
					hud.flash_message("LAST DUO STANDING" if mode_id() == "duos" else "LAST CAR STANDING", UITheme.GOLD, 1.35, "", "crown")
		CarcombatTypes.MatchState.Results, CarcombatTypes.MatchState.Finished:
			if state != ENDED:
				_end_round()
				if couch_session:
					hud.process_mode = Node.PROCESS_MODE_INHERIT
					hud.show()
			var gm = session.game_match()
			if gm and gm.winner_mp.is_some():
				winner = combatant_by_net_id(int(gm.winner_mp.unwrap()))
			if gm and gm.winner_team.is_some() and hud:
				var t := int(gm.winner_team.unwrap())
				hud.flash_message("TEAM WINS" if t == player.team else "TEAM LOSES", TEAM_COLORS.get(t, Color.WHITE), 4.0, "", "crown")


## Rematch requires an explicit opt-in from each driver. A guest can press
## first and wait for the same host. No old code is reused or preshared.
func start_round() -> void:
	if state != ENDED or _replaying:
		return
	var next := session.rematch_options(series_board.next_arena)
	if next.is_empty():
		return
	_replaying = true
	if couch_session:
		next.online.couch = true
		next.devices = [seats[0].car.input_source.device(), seats[1].car.input_source.device()]
		if not couch_session.joined_live:
			next.online.car2 = str(seats[1].get_meta("net_car", "balanced"))
	await _leave_both()
	if is_inside_tree():
		MatchMenu.launch(get_tree(), next)


## Newest server timestamp per local clock sample gives an estimate with the
## least network delay. A slow packet cannot rewind the moving storm wall.
func _sync_time(server_us: int) -> void:
	_server_epoch_us = maxi(_server_epoch_us, server_us - Time.get_ticks_usec())


func _now_us() -> int:
	if _server_epoch_us:
		return _server_epoch_us + Time.get_ticks_usec()
	return int(Time.get_unix_time_from_system() * 1_000_000.0)


func _on_kill_scored(_victim, _killer, _weapon: String) -> void:
	pass   # the server ends the match on its kill target


func _process(delta: float) -> void:
	if session.error_message != "":
		return
	_clock += delta
	flow.tick(delta)
	if pitch:
		pitch.update(delta)
		_interpolate_remotes()
		return
	var gm = session.game_match() if session else null
	if gm and gm.phase_ends_at.is_some():
		var left := (int(gm.phase_ends_at.unwrap()) - _now_us()) / 1_000_000.0
		if state == COUNTDOWN:
			countdown_left = maxf(left, 0.0)
		elif state == PLAYING:
			time_left = maxf(left, 0.0)
	if state == PLAYING:
		_update_deployment()
		if storm:
			upgrades_ui.visible = player.alive and not session.resyncing
		if couch_session:
			_guest_upgrades.visible = seats[1].alive and couch_session.mp_id > 0 and not session.resyncing and not couch_session.resyncing
		for driver in _drivers:
			if driver.link.mp_id and not session.resyncing and not driver.link.resyncing and driver.check_boundary(delta):
				self_destructs += 1
	_sync_salvage(delta)
	_interpolate_remotes()


# --- salvage + upgrades (server: collect_salvage / buy_upgrade) ---------------------------------

var _salvage_nodes := {}     ## drop id -> Node3D
var _claim_at := {}          ## drop id -> next claim time
var salvage_claims := 0      ## collect_salvage calls sent (tests read it)

func _sync_salvage(_delta: float) -> void:
	var seen := {}
	for d in session.salvage_drops():
		seen[d.id] = true
		var n: Node3D = _salvage_nodes.get(d.id)
		if n == null:
			n = SalvageField.make_drop(d.amount)
			n.position = Vector3(d.x, d.y + 0.8, d.z)
			main.add_child(n)
			_salvage_nodes[d.id] = n
		SalvageField.pose_drop(n, d.y, _clock + float(d.id) * 0.31)
		if state == PLAYING and not session.resyncing and _clock >= float(_claim_at.get(d.id, 0.0)):
			for driver in _drivers:
				var c := driver.person
				if driver.link.mp_id and not driver.link.resyncing and c.alive and not c.ceasefire \
						and c.car.global_position.distance_to(Vector3(d.x, d.y, d.z)) < 4.0:
					_claim_at[d.id] = _clock + 0.5
					salvage_claims += 1
					driver.link.collect_salvage(d.id)
					break
	for id in _salvage_nodes.keys():
		if not seen.has(id):
			_salvage_nodes[id].queue_free()
			_salvage_nodes.erase(id)
			_claim_at.erase(id)
	for driver in _drivers:
		driver.update_speed()


## Own car state at SEND_HZ on the fixed physics clock (holds the rate when rendering is slow).
func _physics_process(delta: float) -> void:
	if not session or not session.match_id or session.error_message or state not in [COUNTDOWN, PLAYING]:
		return
	if pitch and not pitch._live:
		return  # The grid and goal celebration belong to the referee.
	_send_acc += delta
	if _send_acc >= 1.0 / SEND_HZ - 0.0001:
		_send_acc = 0.0
		for driver in _drivers:
			if driver.link.mp_id and driver.person.alive and not driver.link._leaving:
				driver.sent += 1
				sent += 1
				driver.link.send_car(driver.person.car, driver.sent)


# --- rows --------------------------------------------------------------------------------------

## The server owns quantities. Keep a valid local selection across health/score
## updates. First pickup and reconnect snapshots must also put a round on the trigger.
static func sync_inventory(sp: SpecialWeapons, row) -> void:
	var had_power := sp.count("power")
	var before := sp.ammo.duplicate()
	for k in SpecialWeapons.ORDER:
		if not SpecialWeapons.is_weapon(k):
			continue
		# A room can survive a module update with an older, larger magazine.
		var n := mini(row.get("ammo_" + k), SpecialWeapons.ammo_cap(k))
		if n > 0:
			sp.ammo[k] = n
		else:
			sp.ammo.erase(k)
	var old := sp.current
	if sp.count("power") > had_power:
		sp.current = "power"
	elif not sp.ammo.has(old):
		sp.current = sp.held_list().front() if sp.has_any() else ""
	if before != sp.ammo or old != sp.current:
		sp.changed.emit()


func _on_player_row(row) -> void:
	if storm:
		_placements[row.id] = maxi(0, -int(row.score))
	if bounty:
		bounty.observe(row)
	var c := _local_driver(row.id)
	if not c and couch_session and not couch_session.identity.is_empty() and row.identity == couch_session.identity:
		_bind_guest(row.id)
		c = seats[1]
	if not c:
		c = _remote_for(row)
	if str(c.get_meta("net_car", "")) != row.car_variant or c.team != row.team:
		c.team = row.team
		_apply_car(c, row.car_variant)
	if pitch:
		pitch.participant(c, row)
		return
	c.health = row.health
	c.kills = row.kills
	c.deaths = row.deaths
	if mode_id() == "duos":
		DUOS.update(self, c, row)
	if row.team:
		c.set_meta("team_points", row.score)   # a replacement inherits team points, never personal KOs
	if storm and not row.alive and (c.alive or c.has_meta(DUOS.DOWN)) and row.deaths > 0:
		# kill_event normally arrives in the same transaction. Quits and
		# reconnect snapshots may only give us a dead match_player.
		_confirm_elimination.call_deferred(row.id)
	var now_us := _now_us()
	c.shield = maxf(0.0, (row.shield_until - now_us) / 1_000_000.0)
	if _link_for(c):
		var sp = SpecialWeapons.of(c)
		if sp:
			sync_inventory(sp, row)
	if row.alive and not c.alive and not _link_for(c):
		if storm:
			# Transition from an unspawned seat, never leave a stack of
			# respawn husks on the centerline when the field takes the grid.
			c.alive = true
			c._tag_visible(true)
		else:
			c.respawn()   # remote revived: wreck left behind, pose follows its car_state
	if row.alive and (row.frozen_until > now_us - int(SpecialWeapons.THAW_GUARD * 1_000_000)
			or c.car.has_node("Specials")):
		SpecialWeapons.of(c).sync_freeze(row.frozen_until, now_us)
	c._update_tag()


## The server token determines the driver's body and cosmetics on every peer.
## Team beacons and trim never replace a driver's Night or Pearl finish.
func _apply_car(c, variant: String) -> void:
	var st: Dictionary = OnlineLobby.stats(variant)
	c.set_meta("net_car", variant)
	c.max_health = 100.0 if pitch else st.health
	var look: String = c.get_meta("bot_driver", st.look)
	var car: RigidBody3D = c.car
	car.set_meta("visual_variant", look)
	if not pitch and look in CarRoster.ORDER:
		# Cosmetics choose the silhouette, the server owns charge and casts.
		SpecialWeapons.of(c).equip_signature(look)
	if c.team != 0:
		if pitch:
			c.color = FurnaceBay.COLORS[c.team - 1]
		else:
			c.color = DUOS.color(c.team) if mode_id() == "duos" else TEAM_COLORS[c.team]
	elif not _link_for(c):
		c.color = INVITED.info(c.get_meta("challenger", look)).accent
	var vis := car.get_node_or_null("Visual") as CarVisual
	if vis:
		vis.apply_variant(look)
		CarRoster.paint_finish(vis, look, CarRoster.wire_finish(variant))
		if c.has_meta("challenger"):
			INVITED.livery(vis, c.get_meta("challenger"))
		if c.team != 0:
			vis.set_team_accent(c.color)
		elif c.has_meta("bot_driver") and not c.has_meta("challenger"):
			vis.set_paint(c.color.darkened(0.28))
	var driver := _driver_for(c)
	if driver and not pitch:
		driver.apply_speed()


func _remote_for(row):
	if remotes.has(row.id):
		return remotes[row.id]
	var car: RigidBody3D = CAR_SCENE.instantiate()
	car.name = "Net_%d" % row.id
	var bot_id := NetSession.bot_driver(row)
	car.set_meta("visual_variant", NetSession.row_driver(row))
	var cs = session.car_state(row.id)
	if cs:
		car.transform = Transform3D(Basis(Quaternion(cs.qx, cs.qy, cs.qz, cs.qw).normalized()), Vector3(cs.x, cs.y, cs.z))
	else:
		car.position = Vector3(0, -50, 0)   # parked under the map until its first car_state row
	car.input_source = RemoteCarInput.new()
	main.add_child(car)
	car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	car.freeze = true
	var c = COMBATANT.new()
	c.display_name = row.name
	if bot_id in CarRoster.ORDER:
		c.set_meta("bot_driver", bot_id)
		INVITED.enroll(c, INVITED.id(NetSession.bot_number(row)))
	car.add_child(c)
	_wire(c, row.id)
	c.spawn_provider = func(_who): return car.global_transform
	c.alive = row.alive
	remotes[row.id] = c
	print("NET remote car mp=", row.id, " name=", row.name)
	return c


func _on_player_left(row) -> void:
	if bounty:
		bounty.forget(row.id)
	var c = remotes.get(row.id)
	if c:
		if pitch:
			pitch.cars.erase(c.car)
		combatants.erase(c)
		NetIds.unregister(row.id)
		c.car.queue_free()
		remotes.erase(row.id)
		_buffers.erase(row.id)
		_clock_off.erase(row.id)


func _on_car_row(row) -> void:
	_sync_time(row.updated_at)
	var c := _local_driver(row.mp_id)
	if not c and not remotes.has(row.mp_id):
		var pr = session.player(row.mp_id)
		if pr == null:
			return
		_on_player_row(pr)
		c = _local_driver(row.mp_id)
	if c:
		var driver := _driver_for(c)
		if driver and driver.sync_pose(row, storm != null or pitch != null):
			if pitch and driver.camera:
				driver.camera.snap()
			snaps += 1
		return
	c = remotes[row.mp_id]
	var p := Vector3(row.x, row.y, row.z)
	var q := Quaternion(row.qx, row.qy, row.qz, row.qw).normalized()
	c.remote_velocity = Vector3(row.vx, row.vy, row.vz)
	var buf: Array = _buffers.get(row.mp_id, [])
	if buf.size() > 0 and row.spawn_seq != int(buf[-1].seq):
		buf.clear()   # respawned: don't interpolate across the map
	# Time samples by the server's receive time (updated_at), mapped onto the local clock with the
	# smallest offset seen: rows that arrive bunched together keep their real spacing.
	var now := Time.get_ticks_msec() / 1000.0
	var server_t: float = row.updated_at / 1_000_000.0
	var off: float = minf(float(_clock_off.get(row.mp_id, INF)), now - server_t)
	_clock_off[row.mp_id] = off
	buf.append({"t": server_t + off, "p": p, "q": q, "v": Vector3(row.vx, row.vy, row.vz), "seq": row.spawn_seq})
	while buf.size() > 20:
		buf.pop_front()
	_buffers[row.mp_id] = buf


func _interpolate_remotes() -> void:
	var render_t := Time.get_ticks_msec() / 1000.0 - INTERP_DELAY_S
	for id in _buffers:
		var c = remotes.get(id)
		var buf: Array = _buffers[id]
		if c == null or buf.is_empty():
			continue
		var xf := sample(buf, render_t)
		c.car.global_transform = xf
		var ri = c.car.input_source
		if ri is RemoteCarInput and buf.size() >= 1:
			var v: Vector3 = buf[-1].v
			ri.push({"throttle": clampf(v.dot(-xf.basis.z) / 10.0, -1.0, 1.0)})


## Pose at time `t` from a buffer of timed samples: lerp/slerp between the two around `t`, or
## extrapolate along the newest velocity for at most EXTRAPOLATE_MAX_S. Static for tests.
static func sample(buf: Array, t: float) -> Transform3D:
	if buf.size() == 1 or t <= float(buf[0].t):
		var s0: Dictionary = buf[0] if t <= float(buf[0].t) else buf[-1]
		return Transform3D(Basis(s0.q), s0.p)
	for i in range(buf.size() - 1, 0, -1):
		var a: Dictionary = buf[i - 1]
		var b: Dictionary = buf[i]
		if t >= float(a.t) and t <= float(b.t):
			var k := (t - float(a.t)) / maxf(float(b.t) - float(a.t), 0.0001)
			return Transform3D(Basis((a.q as Quaternion).slerp(b.q, k)), (a.p as Vector3).lerp(b.p, k))
	var last: Dictionary = buf[-1]
	var dt := clampf(t - float(last.t), 0.0, EXTRAPOLATE_MAX_S)
	return Transform3D(Basis(last.q), last.p + (last.v as Vector3) * dt)


func _on_pad_row(row) -> void:
	if pickups == null:
		return
	var left := 0.0
	if row.respawn_at.is_some():
		left = maxf(0.0, (int(row.respawn_at.unwrap()) - _now_us()) / 1_000_000.0)
	var was: bool = _pad_ready.get(row.pad_id, false)
	_pad_ready[row.pad_id] = row.ready
	pickups.set_pad_ready(row.pad_id, row.ready, left)
	var who := _local_driver(int(row.last_taken_by.unwrap())) if row.last_taken_by.is_some() else null
	if was and not row.ready and who:
		# Ours. Ammo, health and shield arrive on our match_player row; Heat is client-side.
		if row.kind == "heat":
			who.car.add_heat(45.0)
		var pos := Vector3(row.x, row.y, row.z)
		pickups.celebrate(row.kind, pos, who.car, 2.0)
		pickups.picked.emit(row.kind, who, pos)


func _on_signature_row(row: CarcombatSignatureState, snapshot: bool) -> void:
	if pitch:
		return
	var c := _local_driver(row.mp_id)
	if not c:
		c = remotes.get(row.mp_id)
	if not c:
		# The SDK can order tables differently within a single transaction.
		var holder = session.player(row.mp_id)
		if not holder:
			return
		_on_player_row(holder)
		c = combatant_by_net_id(row.mp_id)
	if c:
		SpecialWeapons.of(c).sync_signature(row, _now_us(), snapshot)


func _on_signature_refused(seq: int, person: Combatant) -> void:
	SpecialWeapons.of(person).refused_signature(seq)


func _on_fire_refused(_shot_id: int, weapon: String) -> void:
	_restore_ammo(session, player, weapon)


func _restore_ammo(link: NetSession, who: Combatant, weapon: String) -> void:
	# A refused launch won't produce a new ammo row. Undo the predicted
	# consumption from the last authoritative inventory.
	if SpecialWeapons.is_weapon(weapon) and who.alive:
		var row = link.player(link.mp_id)
		if row and row.alive:
			sync_inventory(SpecialWeapons.of(who), row)


func _on_fire_row(row) -> void:
	if _local_driver(row.shooter_mp):
		return
	var c = remotes.get(row.shooter_mp)
	if c == null or not c.alive:
		return
	var origin := Vector3(row.ox, row.oy, row.oz)
	var dir := Vector3(row.dx, row.dy, row.dz).normalized()
	var tgt = null
	if row.target_mp.is_some():
		tgt = combatant_by_net_id(int(row.target_mp.unwrap()))
	var weapon := str(row.weapon)
	AudioDirector.play_remote_launch(weapon, origin)
	match weapon:
		"mg":
			_cosmetic_projectile(c, PROJ.KIND_MG, origin, dir * c.mg_speed, null)
			if (row.shot_id & 0x80000000) != 0:
				_bot_burst(c, dir)
		"napalm":
			main.add_child(ORD.spawn(ORD.NAPALM, c, origin, dir * ORD.NAPALM_SPEED))
		"mines":
			main.add_child(ORD.spawn(ORD.MINE, c, origin, Vector3.ZERO))
		"freeze":
			main.add_child(ORD.spawn(ORD.FREEZE, c, origin, dir * ORD.FREEZE_SPEED, tgt))
		_:
			var speed: float = SpecialWeapons.WEAPONS[weapon].speed if weapon in ["power", "homing"] else c.rocket_speed
			_cosmetic_projectile(c, PROJ.KIND_ROCKET, origin, dir * speed, tgt, weapon)


## The server sends a single event for a bot burst. Follow the moving
## muzzle for the remaining cosmetic rounds without announcing more hits.
func _bot_burst(shooter: Combatant, dir: Vector3) -> void:
	for i in 3:
		await get_tree().create_timer(1.0 / 11.0).timeout
		if state != PLAYING or not is_instance_valid(shooter) or not shooter.alive:
			return
		var origin := shooter._muzzle_point("MG_L" if i % 2 == 0 else "MG_R", Vector3(0.0, 0.58, -2.4))
		AudioDirector.play_remote_launch("mg", origin)
		_cosmetic_projectile(shooter, PROJ.KIND_MG, origin, dir * shooter.mg_speed, null)


func _cosmetic_projectile(c, kind: int, origin: Vector3, vel: Vector3, tgt, weapon := "mg") -> void:
	var p = PROJ.new()
	p.setup(kind, c, origin, vel)
	p.damage = 0.0
	p.splash_damage = 0.0
	p.target = tgt
	if kind == PROJ.KIND_ROCKET:
		p.life = 3.0
		if weapon in ["power", "homing"]:
			SpecialWeapons.dress_missile(p, weapon)
	main.add_child(p)
	if kind == PROJ.KIND_ROCKET:
		on_rocket_fired(c, p)


## Drive the existing directional warning and local reticle from accepted hits.
## match_player owns HP. Only an accepted signature contact moves the
## local body here. Other hit reports never predict damage or rewards.
func _on_damage_row(row) -> void:
	if row.amount <= 0.0 or not row.attacker_mp.is_some():
		return
	var attacker_id := int(row.attacker_mp.unwrap())
	if attacker_id == row.victim_mp:
		return
	var victim = combatant_by_net_id(row.victim_mp)
	if row.weapon == "napalm" and victim and victim.alive:
		ORD.SKIN.burn_wake(victim.car)
	if row.weapon == "special" and victim:
		var caster = combatant_by_net_id(attacker_id)
		if caster:
			var cast := SpecialWeapons.of(caster).signature
			if cast:
				cast.contact(caster, victim, row.amount)
				if victim.alive and _local_driver(row.victim_mp):
					victim.car.apply_central_impulse(cast.impulse(victim.car.global_position))
	if not _local_driver(attacker_id) and not _local_driver(row.victim_mp):
		return
	var attacker = combatant_by_net_id(attacker_id)
	if victim == null or attacker == null:
		return
	if _link_for(attacker) and row.weapon != "napalm":
		AudioDirector.play_confirm(attacker.car, row.amount)
	_on_hit({"victim": victim, "attacker": attacker, "amount": row.amount,
		"weapon": str(row.weapon).to_upper(), "point": victim.car.global_position}, victim)


func _on_kill_row(row) -> void:
	var victim = combatant_by_net_id(row.victim_mp)
	if victim == null or (not victim.alive and not victim.has_meta(DUOS.DOWN)):
		return
	DUOS.release(victim)
	var killer = combatant_by_net_id(int(row.killer_mp.unwrap())) if row.killer_mp.is_some() else null
	victim.health = 0.0
	victim._die(killer, str(row.weapon).to_upper())
	if storm:
		_retire(victim)


func _confirm_elimination(id: int) -> void:
	var victim = combatant_by_net_id(id)
	if not victim or (not victim.alive and not victim.has_meta(DUOS.DOWN)):
		return
	DUOS.release(victim)
	# A disconnected player may have missed the explosion. Do not replay
	# old kill effects, salvage or notifications when resubscribing.
	victim.alive = false
	victim._set_fire(true)
	victim._tag_visible(false)
	_retire(victim)


func _retire(victim) -> void:
	victim.deaths = 1
	victim.respawn_enabled = false
	victim.read_player_input = false
	victim.car.input_enabled = false
	victim.car.collision_layer = 0
	victim.car.collision_mask = 1
	if victim == player:
		upgrades_ui.hide()


func _on_died(victim, killer, weapon: String) -> void:
	super._on_died(victim, killer, weapon)
	if couch_session:
		_split_hud.on_kill(victim, killer)
		if victim == seats[1]:
			cameras[1].start_kill_cam(victim.car.global_position, killer.car if killer and killer != victim else null)


func _on_respawned(who) -> void:
	super._on_respawned(who)
	if couch_session and who == seats[1]:
		cameras[1].end_kill_cam(true)
		if state == PLAYING:
			_enable_guest()


func _on_hit(info: Dictionary, victim) -> void:
	super._on_hit(info, victim)
	if not couch_session:
		return
	if info.get("weapon") == "NAPALM":
		_split_hud.on_burn(info)
	var hurt := seats.find(victim)
	if hurt >= 0:
		_split_hud.damage[hurt] = 0.3
		if hurt == 1:
			cameras[1].add_shake(0.08 if info.weapon == "MG" else 0.24)
	var source := seats.find(info.get("attacker"))
	if source >= 0:
		_split_hud.on_hit_dealt(source, victim, info)


func _unhandled_input(event: InputEvent) -> void:
	if pitch and state == ENDED and event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		start_round()

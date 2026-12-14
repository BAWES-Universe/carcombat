extends Node
class_name NetSession

## One connection to the Junkyard Heat SpacetimeDB module (server/README.md "Client contract").
## Connects, subscribes, creates or joins a match, readies up and exposes the match rows.
## Gameplay never talks to the SDK directly: OnlineMode and NetworkAuthority go through here.
##
## The shipped front end uses the release endpoint. Tests can still open a local
## client with no configuration. A room code identifies a public lobby, not a secret.
signal arena_required(map_id: String)

signal joined(match_id: int, mp_id: int)
signal failed(reason: String)
signal match_state_changed(state: int)          ## CarcombatTypes.MatchState
signal player_row(row)                            ## CarcombatMatchPlayer insert/update
signal player_left(row)
signal car_row(row)                               ## CarcombatCarState insert/update
signal pad_row(row)                               ## CarcombatPickupPad insert/update
signal signature_row(row: CarcombatSignatureState, snapshot: bool)
signal signature_refused(seq: int)
signal damage_row(row)                            ## Authoritative feedback only
signal fire_refused(shot_id: int, weapon: String)
signal fire_row(row)                              ## CarcombatFireEvent insert
signal kill_row(row)                              ## CarcombatKillEvent insert
signal object_row(row)                            ## CarcombatMapObject insert/update
signal connection_lost                            ## socket dropped mid-match; auto-reconnect running
signal reconnected                                ## back, subscriptions re-applied, rows resynced

const STEAM_ACCOUNT := preload("res://scripts/steam/steam_account.gd")
const DEFAULT_HOST := "http://127.0.0.1:3000"
const DEFAULT_DB := "carcombat"
const RELEASE := preload("res://scripts/release_info.gd")
const ONLINE_MODES := ["deathmatch", "team_deathmatch", "bounty", "royale", "duos", "heatball"]
const CONNECT_TIMEOUT_MS := 16000
const SETTINGS := "user://settings.cfg"

## Subscriptions (server/README.md "Client contract"): never every table.
const LOBBY_QUERIES := [
	"SELECT * FROM player WHERE identity = :sender",
	"SELECT * FROM unlock WHERE owner = :sender",
]
const MATCH_QUERIES := [
	"SELECT * FROM match_player WHERE match_id = %d",
	"SELECT * FROM car_state WHERE match_id = %d",
	"SELECT * FROM pickup_pad WHERE match_id = %d",
	"SELECT * FROM fire_event WHERE match_id = %d",
	"SELECT * FROM damage_event WHERE match_id = %d",
	"SELECT * FROM signature_state WHERE match_id = %d",
	"SELECT * FROM kill_event WHERE match_id = %d",
	"SELECT * FROM salvage_drop WHERE match_id = %d",
	"SELECT * FROM car_upgrade WHERE match_id = %d",
	"SELECT * FROM map_object WHERE match_id = %d",
]

## P1 owns world replication, both HUDs and effects. P2 only needs its
## own identity + movement acknowledgement and the small upgrade table.
const GUEST_QUERIES := [
	"SELECT * FROM match_player WHERE match_id = %d AND identity = :sender",
	"SELECT * FROM car_state WHERE match_id = %d AND owner = :sender",
	"SELECT * FROM car_upgrade WHERE match_id = %d",
]

var host := DEFAULT_HOST
var database := DEFAULT_DB
var create := true
var arena_id := ""
## 0 searches, a positive ID pins a room, -1 flags an invalid code.
var requested_id := 0
## Zero leaves the original human-only reducer and protocol intact.
## A positive value is the target field INCLUDING the human seats.
var bot_count := 0
var bot_skill := 1
var bot_coop := false
var couch := false
var couch_guest := false
var duos_paired := false
var couch_owner := PackedByteArray()
var join_live := false  ## Explicit room codes only. No drop-in during deployment countdown.
## A rematch guest follows the last host, even when a newer public lobby exists.
## Only in memory. An invite string can never supply this identity or a URL.
var rematch_host := PackedByteArray()
var rematch_after := 0
var series := preload("res://scripts/net/online_series.gd").new()
var filter_mode := false  ## Find Game only. Search this playlist on any arena.
var error_message := ""
var _connect_deadline := 0
var _identity_retried := false
var checking_steam := false
var steam_verified := false
var _leaving := false
var player_name := "DRIVER"
## Fresh identity per run (tests, two clients on one machine). False = keep a saved token.
var one_time_token := true
## Joining: how long to wait for an open lobby before giving up.
var join_wait_s := 20.0

var client: CarcombatModuleClient
var match_id := 0
var mp_id := 0
var match_state := -1
var joined_live := false      ## Keep the live server assignment out of the next lobby.
var _joined_host := PackedByteArray()
var identity := PackedByteArray()
var _subscribed := false
var match_sub: SpacetimeDBSubscription
var mode_id := "deathmatch"


## Matches rivals::identity. Never use names or equipped cosmetics as identity.
static func rival_identity(slot: int) -> PackedByteArray:
	var id := "JHB1".to_ascii_buffer()
	id.resize(32)
	id[31] = slot
	return id


static func is_bot(row) -> bool:
	return row != null and row.identity.size() == 32 and row.identity[0] == 74 \
		and row.identity == rival_identity(row.identity[31])


static func bot_driver(row) -> String:
	return CarRoster.ORDER[row.identity[31] % CarRoster.ORDER.size()] if is_bot(row) else ""


## Human rows carry their exact garage token. AI rows still carry a chassis
## and derive their driver's identity from the stable server seat.
static func row_driver(row) -> String:
	var rival := bot_driver(row)
	if rival:
		return rival
	return CarRoster.from_wire(row.car_variant) if row and CarRoster.valid_wire(row.car_variant) else ""


## Stable across team sorting and human arrivals. Never parse a player's name.
static func bot_number(row) -> int:
	return int(row.identity[31]) + 1 if is_bot(row) else 0


## Exactly one printable representation per ID. Reject non-ASCII digits, signs,
## partial input and overflow before interpolating the resulting integer into SQL.
static func room_code(id: int) -> String:
	return "%06d" % id if id > 0 else ""


static func parse_code(text: String) -> int:
	var code := text.strip_edges()
	if code.length() < 6 or code.length() > 18:
		return 0
	for i in code.length():
		var c := code.unicode_at(i)
		if c < 48 or c > 57:
			return 0
	var id := code.to_int()
	return id if room_code(id) == code else 0


static func token_path(endpoint: String, db: String, account := "") -> String:
	# The SDK keys credentials by generated module, which is identical on every
	# deployment. Isolate the store so switching hosts cannot forward a token.
	return "user://online/%s.dat" % (endpoint.rstrip("/") + "/" + db.to_lower() + account).sha256_text()


static func saved_host() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		return str(cfg.get_value("online", "host", RELEASE.HOST))
	return RELEASE.HOST


static func save_host(h: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("online", "host", h)
	cfg.save(SETTINGS)


static func saved_database() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		return str(cfg.get_value("online", "database", RELEASE.DATABASE))
	return RELEASE.DATABASE


static func save_database(d: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("online", "database", d)
	cfg.save(SETTINGS)


func _ready() -> void:
	name = "NetSession"
	client = CarcombatModuleClient.new()
	add_child(client)
	client.connected.connect(_on_connected)
	client.connection_error.connect(_on_conn_error)
	client.disconnected.connect(func(): print("NET disconnected"))
	client.reconnecting.connect(_on_reconnecting)
	client.reconnected.connect(_on_reconnected)
	client.reconnect_failed.connect(func(): _fail("Connection lost. Check your network and try again."))
	client.row_inserted.connect(_on_row.bind(true))
	client.row_updated.connect(func(t, _old, row): _on_row(t, row, false))
	client.row_deleted.connect(_on_deleted)
	# Let the first frame finish preparing the arena and lobby before the
	# SDK starts the wall-clock limit on its identity request.
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	else:
		await get_tree().process_frame
	await get_tree().process_frame
	if _leaving or not is_inside_tree():
		return
	if requested_id < 0 or (create and requested_id != 0):
		_fail("Invalid room code. Enter all digits, including the leading zeros.")
		return
	if arena_id == "":
		arena_id = MapRegistry.active().id
	host = host.strip_edges().rstrip("/")
	database = database.strip_edges().to_lower()
	if not (host.begins_with("https://") or host.begins_with("http://")) \
			or host.contains("@") or host.contains("?") or host.contains("#") or database.is_empty():
		_fail("Check the server address and database in Online settings.")
		return
	_begin_connection()


func _steam_token() -> String:
	var hub = get_node_or_null("/root/SteamHub")
	if _leaving or not hub or not hub.connected or not Engine.has_singleton("Steam"):
		return ""
	var exchange := STEAM_ACCOUNT.new()
	exchange.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(exchange)
	var token := await exchange.obtain(Engine.get_singleton("Steam"),
		int(ProjectSettings.get_setting("steam/initialization/app_data/app_id", 0)), hub.social.user,
		str(ProjectSettings.get_setting("steam/accounts/issuer", "")), couch_guest)
	exchange.queue_free()
	return token


func _begin_connection() -> void:
	if _leaving or not is_inside_tree() or error_message != "" or _subscribed:
		return
	var hub = get_node_or_null("/root/SteamHub")
	var account := "/steam/%d" % hub.social.user if hub and hub.connected else ""
	client.token_save_path = token_path(host, database, account)
	if couch_guest:
		# Separate the second local profile by server, database and P1 account.
		# Save it only under the same policy as P1 so Diwaniya recognises P2.
		client.token_save_path += ".p2-" + couch_owner.hex_encode().sha256_text()
		if couch_owner.is_empty():
			one_time_token = true
	var o := SpacetimeDBConnectionOptions.new()
	var app := int(ProjectSettings.get_setting("steam/initialization/app_data/app_id", 0))
	if STEAM_ACCOUNT.protected(OS.has_feature("steam"), app, host, database):
		checking_steam = true
		client.auto_request_token = false
		o.save_token = false
		o.one_time_token = true
		o.token_provider = _steam_token
		o.token = await _steam_token()
		if _leaving or not is_inside_tree() or error_message != "":
			return
		if o.token.is_empty():
			_fail("Steam verification unavailable. Check Steam and retry, or play offline.")
			return
	else:
		o.one_time_token = one_time_token or _expired_token()
		o.save_token = not one_time_token
	o.threading = false
	# Reconnect (step 7): the SDK retries with backoff, reuses this session's token (same
	# identity, so the server keeps our seat, car and score) and re-sends our subscriptions.
	o.auto_reconnect = true
	o.max_reconnect_attempts = 20
	_connect_deadline = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	print("NET connecting")
	client.connect_db(host, database, o)


func _expired_token() -> bool:
	if not FileAccess.file_exists(client.token_save_path):
		return false
	var contents := FileAccess.get_file_as_string(client.token_save_path)
	var token := SpacetimeDBClient.token_store_read(contents, client.module_name)
	# The local server issues non-expiring guest tokens. The SDK's refresh
	# heuristic also flags *missing* exp, which would erase that identity
	# every time a driver returns to their lobby.
	var claims := SpacetimeDBClient.token_claims(token)
	if not claims.has("exp"):
		return claims.is_empty()
	return SpacetimeDBClient.token_needs_refresh(token, Time.get_unix_time_from_system())


func _process(_delta: float) -> void:
	if _connect_deadline > 0 and Time.get_ticks_msec() >= _connect_deadline:
		_fail("Connection timed out. Check your internet connection and server.")


func _fail(reason: String) -> void:
	if _leaving or error_message != "":
		return
	_connect_deadline = 0
	error_message = reason
	failed.emit(reason)
	client.disconnect_db.call_deferred()


## True from a drop until the SDK has re-applied our subscriptions. While it is set the cache is
## being wiped and refilled: replayed fire / kill inserts and wipe deletes are ignored.
var resyncing := false
var drops := 0               ## connection drops seen (tests read it)
var reconnects := 0


func _on_conn_error(code: int, _reason: String) -> void:
	# On a cold start an expensive first frame can starve the HTTP request.
	# Retry that handshake once, before we have any identity or room. Never
	# replay a create/join reducer or interfere with the SDK's reconnect.
	if code == HTTPRequest.RESULT_TIMEOUT and not _identity_retried and not _subscribed \
			and _connect_deadline > 0 and not _leaving:
		_identity_retried = true
		_connect_deadline = 0
		_begin_connection.call_deferred()
		return
	# Never display a raw network response, URL or token in an error or log.
	if mp_id and (resyncing or not client.is_connected_db()):
		return
	_fail("Cannot reach the game server. Check your network and game version.")


func _on_reconnecting(attempt: int, max_attempts: int) -> void:
	if not mp_id:
		_fail("Connection interrupted. Try the room again.")
		return
	print("NET reconnecting %d/%d" % [attempt, max_attempts])
	if not resyncing:
		resyncing = true
		_crossed_pads.clear()
		drops += 1
		connection_lost.emit()


func _on_reconnected() -> void:
	resyncing = false
	reconnects += 1
	var gm = game_match()
	if not gm or not player(mp_id) or (_current_match() != match_id and gm.state != CarcombatTypes.MatchState.Finished):
		_fail("Your session ended. Ask your friend for a new code.")
		return
	if gm.state != match_state:
		match_state = gm.state
		match_state_changed.emit(match_state)
	print("NET reconnected match=", match_id, " mp=", mp_id)
	reconnected.emit()
	for row in client.db.match_player.find_by_match_id(match_id):
		player_row.emit(row)
	# A resubscription may skip unchanged car rows. Dust Crown has no
	# respawn, so restore the live seat from the authoritative snapshot
	# before the first new local movement update can overwrite it.
	if (mode_id in ["royale", "duos", "heatball"] or bot_count > 0) and gm.state == CarcombatTypes.MatchState.Live and player(mp_id).alive:
		var pose = car_state(mp_id)
		if pose != null:
			car_row.emit(pose)
	if not couch_guest:
		for row in client.db.signature_state.find_by_match_id(match_id):
			signature_row.emit(row, true)
	for row in client.db.pickup_pad.find_by_match_id(match_id):
		pad_row.emit(row)
	for row in client.db.map_object.iter():
		object_row.emit(row)


func _on_connected(id: PackedByteArray, _token: String) -> void:
	if _leaving or error_message != "":
		return
	_connect_deadline = 0
	identity = id
	print("NET connected")
	if _subscribed:
		return   # the SDK re-subscribes automatically
	_subscribed = true
	if checking_steam:
		var check: SpacetimeDBReducerCall = await client.reducers.confirm_steam().wait_for_response(8.0)
		if _leaving or error_message != "":
			return
		if not check.is_ok():
			_fail("This server could not confirm your Steam account. Retry or play offline.")
			return
		checking_steam = false
		steam_verified = true
	var directory := not create and requested_id == 0
	var qs := PackedStringArray([LOBBY_QUERIES[0]] if couch_guest else LOBBY_QUERIES)
	if requested_id:
		qs.append("SELECT * FROM game_match WHERE id = %d" % requested_id)
		if filter_mode and mode_id in ["team_deathmatch", "heatball"]:
			qs.append("SELECT * FROM rival_room WHERE match_id = %d" % requested_id)
	elif directory:
		# Finished games and final scores remain addressable, but never
		# download that history to browse or follow the previous host.
		var scope := ""
		if filter_mode and mode_id in ONLINE_MODES:
			scope = " WHERE open_room.playlist = '%s'" % mode_id
		elif rematch_after > 0:
			scope = " WHERE open_room.match_id > %d" % rematch_after
		qs.append("SELECT game_match.* FROM game_match JOIN open_room ON game_match.id = open_room.match_id" + scope)
		if filter_mode and mode_id in ["team_deathmatch", "heatball"]:
			qs.append("SELECT rival_room.* FROM rival_room JOIN open_room ON rival_room.match_id = open_room.match_id" + scope)
	# Hosts need only their profile to learn the new match id.
	var sub := client.subscribe(qs)
	if sub.error != OK or (await sub.wait_for_applied(10)) != OK:
		_fail("Lobby data unavailable. Check the database and game version.")
		return

	var target: CarcombatGameMatch
	if not create:
		if requested_id:
			target = client.db.game_match.first_by_id(requested_id)
			# A party may have taken the last available seats during the reload.
			if filter_mode and _matches_playlist(target):
				target = await _probe_lobby(target)
		else:
			target = await _latest_lobby()
		if _leaving or error_message != "":
			return
		if target == null:
			if filter_mode:
				_fail("No open lobby in this playlist. Retry or host a game.")
			elif rematch_after > 0:
				_fail("The host has not opened a rematch yet. Retry or ask for a new code.")
			else:
				_fail("Room not found. Check the code with your friend." if requested_id else "No open match on this arena.")
			return
		if rematch_after > 0 and not _follows_host(target):
			_fail("This lobby does not belong to the previous host.")
			return
		var reason := lobby_error(target, join_live and requested_id > 0 and not filter_mode)
		if filter_mode and not _matches_playlist(target):
			reason = "That lobby is no longer open. Retry to find another game."
		if reason != "":
			_fail(reason)
			return
		if target.map_id != arena_id:
			# Never join a match in the wrong physics world. Reload first and
			# recheck the exact ID on the new connection before taking a seat.
			# A newer lobby appearing during load cannot redirect this connection.
			requested_id = target.id
			arena_required.emit(target.map_id)
			return
		mode_id = target.mode_id

	var existing := _current_match()
	if existing and (create or existing != target.id):
		# A previous process may have closed without delivering leave_match.
		# This explicit host/join request supersedes its seat. A bad code above
		# never disturbs that seat, and automatic reconnect never runs this path.
		var release := client.reducers.leave_match()
		await release.wait_for_response(8.0)
		if not release.is_ok():
			_fail("Could not leave the previous room. Try again.")
			return
	# Leaving an existing seat may have taken several seconds.
	if filter_mode and not _matches_playlist(client.db.game_match.first_by_id(target.id)):
		_fail("That lobby is no longer open. Retry to find another game.")
		return
	client.reducers.set_name(player_name)
	var call: SpacetimeDBReducerCall
	if not create:
		call = client.reducers.join_match(target.id)
	elif bot_count > 0:
		call = client.reducers.create_rival_match(arena_id, mode_id, bot_count, bot_skill, bot_coop)
	else:
		call = client.reducers.create_match(arena_id, mode_id, 0, 0)
	await call.wait_for_response(10.0)
	if not call.is_ok():
		if "hosting too quickly" in call.error_message:
			_fail("Too many new rooms. Wait 12 seconds or join an open room.")
		elif "rival capacity reached" in call.error_message:
			_fail("All AI rooms are busy. Try Find Game or host without bots.")
		elif "room capacity reached" in call.error_message:
			_fail("Hosting is busy. Try Find Game or join with a room code.")
		elif "co-op team is full" in call.error_message:
			_fail("Your friend's team is full. Ask them to host a larger co-op grid.")
		elif "full" in call.error_message:
			_fail("This room is full. Ask your friend to start a new room.")
		elif "countdown in progress" in call.error_message:
			_fail("The grid is locked. Retry once the race has started.")
		elif "already left" in call.error_message:
			_fail("You left this round. Join your friends again in the next lobby.")
		elif "over" in call.error_message or "unknown match" in call.error_message:
			_fail("This room has closed. Ask for a new code.")
		else:
			_fail("Cannot enter this room. Check the game version and try again.")
		return
	var seated := _current_match()
	if not seated or (not create and seated != target.id):
		_fail("No seat confirmed. Check your connection and try again.")
		return
	# Keep match_id unset while the initial snapshot arrives. Historic hits,
	# kills and shots must not replay when a friend drops into a live round.
	var match_qs := PackedStringArray()
	if directory:
		# Retire the playlist subscription after the narrow one is active.
		match_qs.append_array(PackedStringArray(LOBBY_QUERIES))
	if create or directory:
		# Retain the match subscription across host migration.
		match_qs.append("SELECT * FROM game_match WHERE id = %d" % seated)
	match_qs.append("SELECT * FROM rival_room WHERE match_id = %d" % seated)
	if mode_id == "duos" and not couch_guest:
		match_qs.append("SELECT * FROM duos_rescue WHERE match_id = %d" % seated)
	if mode_id == "heatball" and not couch_guest:
		match_qs.append("SELECT * FROM heatball_state WHERE match_id = %d" % seated)
		match_qs.append("SELECT * FROM heatball_stats WHERE match_id = %d" % seated)
	for q in GUEST_QUERIES if couch_guest else MATCH_QUERIES:
		match_qs.append(q % seated)
	match_sub = client.subscribe(match_qs)
	if match_sub.error != OK or (await match_sub.wait_for_applied(10)) != OK:
		client.reducers.leave_match()
		_fail("Match data unavailable. Check the game version.")
		return
	if directory:
		sub.unsubscribe()
	var me = _my_seat(seated)
	if me == null or seated != _current_match():
		_fail("Your seat is no longer available.")
		return
	# Only P1 subscribes to pads. Validate its complete initial snapshot before
	# exposing a seat, starting P2 or emitting joined. A rematch repeats this
	# check. A reconnect keeps the same room and its immutable pad layout.
	if not couch_guest and arena_id in ["jal", "wafra"]:
		if not frontier_matches(MapRegistry.get_def(arena_id), client.db.pickup_pad.find_by_match_id(seated)):
			await client.reducers.leave_match().wait_for_response(2.0)
			_fail("Arena version mismatch. Update the game and server, then open a new room.")
			return
	match_id = seated
	mp_id = me.id
	var gm = game_match()
	if gm == null or gm.map_id != arena_id:
		_fail("The arena could not be loaded. Check your game version.")
		return
	if not series.continues(gm.host, identity):
		series = preload("res://scripts/net/online_series.gd").new()
	var config = client.db.rival_room.first_by_match_id(match_id)
	bot_count = config.bot_count if config else 0
	bot_skill = config.bot_skill if config else 1
	bot_coop = config != null and config.bot_coop
	mode_id = gm.mode_id
	_joined_host = gm.host
	match_state = gm.state
	joined_live = match_state == CarcombatTypes.MatchState.Live
	print("NET joined match=", match_id, " mp=", mp_id)
	joined.emit(match_id, mp_id)
	var roster := client.db.match_player.find_by_match_id(match_id)
	for row in roster:
		player_row.emit(row)
	for row in roster:
		var pose = car_state(row.id)
		if pose:
			car_row.emit(pose)
	if not couch_guest:
		for row in client.db.signature_state.find_by_match_id(match_id):
			signature_row.emit(row, true)
	for row in client.db.pickup_pad.find_by_match_id(match_id):
		pad_row.emit(row)
	for row in client.db.map_object.iter():
		object_row.emit(row)
	if match_state != CarcombatTypes.MatchState.Lobby:
		match_state_changed.emit(match_state)


## The old and new frontiers have the same arena ids but different terrain.
## Pad layout is a cheap compatibility check already replicated for every
## room. Ignore order, readiness, cooldowns and ownership. Export rounds to mm.
static func frontier_matches(arena: MapDef, rows: Array) -> bool:
	if not arena or rows.size() != arena.pads.size():
		return false
	var expected := {}
	for pad in arena.pads:
		expected[pad.id] = pad
	for row in rows:
		var pad: Dictionary = expected.get(row.pad_id, {})
		var pos := Vector3(row.x, row.y, row.z)
		if pad.is_empty() or row.kind != pad.kind or not pos.is_finite() or pos.distance_to(pad.pos) > 0.05:
			return false
		expected.erase(row.pad_id)
	return expected.is_empty()


static func lobby_error(room: CarcombatGameMatch, explicit_friend := false) -> String:
	var live := explicit_friend and room.state == CarcombatTypes.MatchState.Live and room.mode_id not in ["royale", "duos"]
	if explicit_friend and room.mode_id in ["royale", "duos"] and room.state in [CarcombatTypes.MatchState.Live, CarcombatTypes.MatchState.Countdown]:
		return "Dust Crown has started. Join the party for the next round."
	if explicit_friend and room.state == CarcombatTypes.MatchState.Countdown:
		return "The grid is locked. Retry once the fight starts."
	if not live and room.state != CarcombatTypes.MatchState.Lobby:
		return "Room already started or closed. Ask your friend for a new code."
	var def = MapRegistry.get_def(room.map_id)
	if not def or room.mode_id not in ONLINE_MODES or not def.supports(room.mode_id):
		return "Unsupported arena or playlist. Update to the same version as your friend."
	return ""


## Mirror the room's admission rule for friend invites. A filled grid can
## still yield an AI seat. Only allied seats may be replaced in co-op.
static func accepts_friend(room: CarcombatGameMatch, roster: Array, coop: bool) -> bool:
	if lobby_error(room, true) != "":
		return false
	for row in roster:
		if is_bot(row) and (not coop or row.team == 1):
			return true
	return not coop and roster.size() < room.max_players


## Explicit opt-in from the podium. Keep the last choice, clear Ready and
## join a fresh match to reset salvage, steering corrections and stale scores.
func rematch_options(next_arena := "") -> Dictionary:
	var gm = game_match()
	var mine = player(mp_id)
	if not gm or not mine or gm.state not in [CarcombatTypes.MatchState.Results, CarcombatTypes.MatchState.Finished]:
		return {}
	record_series()
	var arena := arena_id
	if gm.host == identity and next_arena != "" and MapRegistry.get_def(next_arena) in series.venues(gm.mode_id):
		arena = next_arena
	var opts := {
		"host": host, "database": database, "mode": gm.mode_id, "name": player_name,
		"one_time_token": one_time_token, "create": gm.host == identity,
		"bot_count": bot_count, "bot_skill": bot_skill, "bot_coop": bot_coop, "couch": couch
	}
	# A friend who dropped into a live match did not get a Garage yet.
	# Reopen with their own saved driver instead of copying the substitute car.
	if not joined_live:
		opts.car = mine.car_variant
	if not series.complete:
		opts.series = series
	if not opts.create:
		opts.rematch_host = gm.host
		opts.rematch_after = gm.id
	return {"map": arena, "online": opts}


func record_series() -> void:
	if match_id and client:
		var room = game_match()
		var drivers := client.db.match_player.find_by_match_id(match_id)
		if room and bot_count > 0 and room.host != _joined_host:
			series.migrate_lead(_joined_host, room, drivers)
		series.record(room, drivers)


func _follows_host(m: CarcombatGameMatch) -> bool:
	return m.id > rematch_after and m.host == rematch_host and m.mode_id == mode_id


## Find Game is a lobby-only search. A room on a different map can be
## pinned through a scene load, but that pin is never a live invitation.
func _matches_playlist(room: CarcombatGameMatch) -> bool:
	if not room or room.mode_id != mode_id or lobby_error(room) != "":
		return false
	if mode_id not in ["team_deathmatch", "heatball"]:
		return true
	var policy = client.db.rival_room.first_by_match_id(room.id)
	return bot_coop == (policy != null and policy.bot_coop)


## Disconnected drivers still own their seats. In co-op only allied bots
## can yield a seat, even when the server allows eight cars on the map.
func _room_fits(room: CarcombatGameMatch, roster: Array) -> bool:
	var available := 0 if bot_coop else room.max_players - roster.size()
	var active := false
	for p in roster:
		if is_bot(p):
			if not bot_coop or p.team == 1:
				available += 1
		else:
			active = active or p.connected
			if p.identity == identity:
				available += 1
	return active and available >= (2 if couch else 1)


## The SDK returns typed rows without subscribing to anyone's live roster.
## Probe at most one candidate per pass and wait before rechecking a full
## room. The server remains the authority if two parties race for a seat.
func _probe_lobby(room: CarcombatGameMatch) -> CarcombatGameMatch:
	var updates := await client.query_sql("SELECT * FROM match_player WHERE match_id = %d" % room.id, 3.0)
	if _leaving or error_message != "" or updates.is_empty():
		return null
	var current = client.db.game_match.first_by_id(room.id)
	if _matches_playlist(current) and _room_fits(current, updates[0].inserts):
		return current
	return null


## Unfiltered legacy tools still select one arena. Rematches follow their
## original host. Direct invites don't search at all.
func _latest_lobby() -> CarcombatGameMatch:
	var retry_at := {}
	var deadline := Time.get_ticks_msec() + int(1000 * join_wait_s)
	while not _leaving and error_message == "":
		var now := Time.get_ticks_msec()
		var best: CarcombatGameMatch
		var earliest := now
		for m in client.db.game_match.iter():
			# Unchecked rooms come first so a run of full lobbies cannot
			# keep sending the same requests ahead of an older open room.
			var retry: int = retry_at.get(m.id, 0)
			if retry > earliest or (retry == earliest and best and m.id < best.id):
				continue
			if filter_mode:
				if not _matches_playlist(m):
					continue
			elif lobby_error(m) != "":
				continue
			elif rematch_after > 0:
				if not _follows_host(m):
					continue
			elif m.map_id != arena_id:
				continue
			best = m
			earliest = retry
		if best:
			if not filter_mode:
				return best
			retry_at[best.id] = now + 5000
			var found := await _probe_lobby(best)
			if found:
				return found
		if Time.get_ticks_msec() >= deadline:
			break
		await get_tree().create_timer(0.5, true, false, true).timeout
	return null


func _current_match() -> int:
	# Old match_player rows can survive for the scoreboard. Only the profile
	# identifies the active seat for a returning driver.
	for profile in client.db.player.iter():
		if profile.identity == identity and profile.current_match.is_some():
			return int(profile.current_match.unwrap())
	return 0


func _my_seat(mid: int):
	for row in client.db.match_player.iter():
		if row.identity == identity and row.match_id == mid:
			return row
	return null


func _on_row(table: StringName, row, _inserted: bool) -> void:
	if _leaving or error_message != "" or match_id == 0:
		return
	if table != &"game_match" and row.get("match_id") != match_id:
		return
	match table:
		&"game_match":
			if row.id == match_id and row.state != match_state:
				match_state = row.state
				print("NET match state ", match_state)
				match_state_changed.emit(match_state)
		&"match_player":
			player_row.emit(row)
		&"car_state":
			car_row.emit(row)
		&"pickup_pad":
			pad_row.emit(row)
		&"map_object":
			object_row.emit(row)
		&"signature_state":
			if not resyncing:
				signature_row.emit(row, false)
		&"damage_event":
			if _inserted and not resyncing and match_state == CarcombatTypes.MatchState.Live:
				damage_row.emit(row)
		&"fire_event":
			if _inserted and not resyncing:
				fire_row.emit(row)
		&"kill_event":
			if _inserted and not resyncing:
				kill_row.emit(row)


func _on_deleted(table: StringName, row) -> void:
	if resyncing:
		return
	if table == &"match_player" and row.match_id == match_id:
		player_left.emit(row)


func game_match():
	return client.db.game_match.first_by_id(match_id) if match_id else null


func player(id: int):
	return client.db.match_player.first_by_id(id)


func car_state(id: int):
	return client.db.car_state.first_by_mp_id(id)


# --- reducer calls (fire and forget; the server's rows are the answer) ---

var _crossed_pads := {}
var _last_move_tick := 0


## Order fast drive-through proposals after the next movement reducer on
## this seat's socket. Drop stale proposals on a disconnect, KO or pause.
func claim_on_next_pose(pad_id: String) -> void:
	_crossed_pads[pad_id] = {"expires": Engine.get_physics_frames() + 4}


func send_car(car: RigidBody3D, tick: int) -> void:
	if resyncing or not client.is_connected_db():
		return
	# is_connected_db() caches the last SDK poll. A physics tick can land
	# between the peer entering CLOSING and the next process-frame poll.
	if client._connection._websocket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var p := car.global_position
	var q := car.global_transform.basis.get_rotation_quaternion()
	var v := car.linear_velocity
	client.reducers.update_car_state(match_id, p.x, p.y, p.z, q.x, q.y, q.z, q.w, v.x, v.y, v.z, tick)
	_after_pose(tick)


func _after_pose(tick: int) -> void:
	_last_move_tick = tick
	if _crossed_pads.is_empty():
		return
	var batch := _crossed_pads
	_crossed_pads = {}
	for id in batch:
		if Engine.get_physics_frames() > batch[id].expires:
			continue
		# A car can cover the entire wing pickup before a round-trip.
		# Keep one retry ordered behind the very next pose. The first
		# response may still be in flight. Cooldown and contact are
		# always checked atomically by the server on both requests.
		if batch[id].has("first"):
			var first: SpacetimeDBReducerCall = batch[id].first
			if tick > batch[id].tick and (not first.is_completed() or first.error_message == "too far from the pad"):
				claim_pickup(id)
			continue
		var call := claim_pickup(id)
		if call:
			_crossed_pads[id] = {"expires": Engine.get_physics_frames() + 6, "tick": tick, "first": call}


func activate_signature(seq: int) -> void:
	var call := client.reducers.activate_signature(match_id, seq)
	await call.wait_for_response(5.0)
	if not call.is_ok():
		signature_refused.emit(seq)


func fire(shot_id: int, weapon: String, origin: Vector3, dir: Vector3, target_mp: int) -> void:
	var t: Option = Option.some(target_mp) if target_mp > 0 else Option.none()
	_track_fire(client.reducers.fire_weapon(match_id, shot_id, weapon, origin.x, origin.y, origin.z, dir.x, dir.y, dir.z, t),
		shot_id, weapon)


## Shots whose fire_weapon call never reached the server (sent while the link was down, or
## lost in a drop). Their hits come back "unknown shot"; that is a lost report, not a refusal.
var _lost_shots := {}


func _track_fire(c: SpacetimeDBReducerCall, shot_id: int, weapon: String) -> void:
	await c.wait_for_response(5.0)
	if c.is_ok():
		return
	if _link_failed(c):
		_lost_shots[shot_id] = true
	else:
		fire_refused.emit(shot_id, weapon)
	print("NET fire refused: ", weapon, " ", c.error_message)


## True when the call failed in transport (not sent, timed out, or the connection dropped)
## rather than being answered by the server.
static func _link_failed(c: SpacetimeDBReducerCall) -> bool:
	return c.error != OK or c.outcome == SpacetimeDBReducerCall.Outcome.TIMEOUT 		or c.outcome == SpacetimeDBReducerCall.Outcome.DISCONNECTED


## Hit report outcomes (smoke test and debugging):
## ok       - accepted by the server
## rejected - the server's validation refused it (aim / range / age / cap / unknown shot ...)
## raced    - the victim was already dead or the match already over when it landed (a kill
##            or the final bell beat it; the server is right to drop it and nothing is wrong)
## lost     - the report, or its shot's fire_weapon, never reached the server (link drop)
var hits_ok := 0
var hits_rejected := 0
var hits_raced := 0
var hits_lost := 0
var last_reject := ""


func report_hit(shot_id: int, victim_mp: int, damage: float) -> void:
	_track_hit(client.reducers.report_hit(match_id, shot_id, victim_mp, damage), shot_id)


func _track_hit(c: SpacetimeDBReducerCall, shot_id: int) -> void:
	await c.wait_for_response(5.0)
	var e := c.error_message
	if c.is_ok():
		hits_ok += 1
	elif _link_failed(c) or (e == "unknown shot" and _lost_shots.has(shot_id)):
		hits_lost += 1
		print("NET hit lost: ", e)
	elif e == "match is not live" or e == "victim is not alive in this match":
		hits_raced += 1
	else:
		hits_rejected += 1
		last_reject = e
		print("NET hit rejected: ", e)


func report_ram(victim_mp: int, closing: float) -> void:
	client.reducers.report_ram(match_id, victim_mp, closing)


## Our car died to the arena (fell below the kill floor / left the wall). Counts as a suicide.
## Lobby: pick "balanced" / "speed" / "armor" (server enforces the stats; clears ready).
func choose_car(variant: String) -> void:
	client.reducers.choose_car(match_id, variant)


func set_ready(on: bool) -> void:
	client.reducers.set_ready(match_id, on)


func collect_salvage(drop_id: int) -> void:
	if match_state == CarcombatTypes.MatchState.Live and not _leaving and client.is_connected_db():
		client.reducers.collect_salvage(match_id, drop_id)


func buy_upgrade(stat: String) -> void:
	client.reducers.buy_upgrade(match_id, stat)


## This player's in-match upgrade row (armor / speed / firepower levels), or null.
func upgrades():
	return client.db.car_upgrade.mp_id.find(mp_id) if mp_id else null


func salvage_drops() -> Array:
	return client.db.salvage_drop.iter() if match_id else []


func hit_object(key: String, amount: float) -> void:
	var c: SpacetimeDBReducerCall = await client.reducers.hit_object(match_id, key, amount).wait_for_response(5.0)
	if not c.is_ok():
		print("NET hit_object refused: ", key, " ", c.error_message)


func trigger_hazard(key: String, by_explosion: bool) -> void:
	client.reducers.trigger_hazard(match_id, key, by_explosion)


func report_env_damage(key: String, amount: float) -> void:
	client.reducers.report_env_damage(match_id, key, amount)


func report_self_destruct() -> void:
	client.reducers.report_self_destruct(match_id)


func claim_pickup(pad_id: String) -> SpacetimeDBReducerCall:
	if match_state == CarcombatTypes.MatchState.Live and not _leaving and client.is_connected_db():
		return client.reducers.claim_pickup(match_id, pad_id)
	return null


## Lobby exits have time for the server to release the seat before closing.
## _exit_tree still performs a best-effort leave on a direct quit or match exit.
func leave(wait_for_seat := false) -> void:
	if _leaving or not client:
		return
	_leaving = true
	if match_id and client.is_connected_db():
		var request := client.reducers.leave_match()
		if wait_for_seat:
			await request.wait_for_response(2.0)
	client.disconnect_db()

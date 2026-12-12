extends Node
class_name NetSession

## One connection to the Junkyard Heat SpacetimeDB module (server/README.md "Client contract").
## Connects, subscribes, creates or joins a match, readies up and exposes the match rows.
## Gameplay never talks to the SDK directly: OnlineMode and NetworkAuthority go through here.
##
## Host comes from user://settings.cfg [online] host (default local). Maincloud would be
## https://maincloud.spacetimedb.com with database "junkyard-heat" once it is published.

signal joined(match_id: int, mp_id: int)
signal failed(reason: String)
signal match_state_changed(state: int)          ## CarcombatTypes.MatchState
signal player_row(row)                            ## CarcombatMatchPlayer insert/update
signal player_left(row)
signal car_row(row)                               ## CarcombatCarState insert/update
signal pad_row(row)                               ## CarcombatPickupPad insert/update
signal fire_row(row)                              ## CarcombatFireEvent insert
signal kill_row(row)                              ## CarcombatKillEvent insert
signal object_row(row)                            ## CarcombatMapObject insert/update
signal connection_lost                            ## socket dropped mid-match; auto-reconnect running
signal reconnected                                ## back, subscriptions re-applied, rows resynced

const DEFAULT_HOST := "http://127.0.0.1:3000"
const DEFAULT_DB := "carcombat"
const SETTINGS := "user://settings.cfg"

## Subscriptions (server/README.md "Client contract"): never every table.
const LOBBY_QUERIES := [
	"SELECT * FROM player WHERE identity = :sender",
	"SELECT * FROM unlock WHERE owner = :sender",
	"SELECT * FROM match_player WHERE identity = :sender",
	"SELECT * FROM game_match",
]
const MATCH_QUERIES := [
	"SELECT * FROM match_player WHERE match_id = %d",
	"SELECT * FROM car_state WHERE match_id = %d",
	"SELECT * FROM pickup_pad WHERE match_id = %d",
	"SELECT * FROM fire_event WHERE match_id = %d",
	"SELECT * FROM damage_event WHERE match_id = %d",
	"SELECT * FROM kill_event WHERE match_id = %d",
	"SELECT * FROM salvage_drop WHERE match_id = %d",
	"SELECT * FROM car_upgrade WHERE match_id = %d",
	"SELECT * FROM map_object WHERE match_id = %d",
]

var host := DEFAULT_HOST
var database := DEFAULT_DB
var create := true
var player_name := "DRIVER"
## Fresh identity per run (tests, two clients on one machine). False = keep a saved token.
var one_time_token := true
## Joining: how long to wait for an open lobby before giving up.
var join_wait_s := 20.0

var client: CarcombatModuleClient
var match_id := 0
var mp_id := 0
var match_state := -1
var identity := PackedByteArray()
var _subscribed := false
var match_sub: SpacetimeDBSubscription
var mode_id := "deathmatch"   ## for create: "deathmatch", "team_deathmatch" or "bounty"


static func saved_host() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		return str(cfg.get_value("online", "host", DEFAULT_HOST))
	return DEFAULT_HOST


static func save_host(h: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("online", "host", h)
	cfg.save(SETTINGS)


static func saved_database() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		return str(cfg.get_value("online", "database", DEFAULT_DB))
	return DEFAULT_DB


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
	client.reconnect_failed.connect(func(): failed.emit("connection lost"))
	client.row_inserted.connect(_on_row.bind(true))
	client.row_updated.connect(func(t, _old, row): _on_row(t, row, false))
	client.row_deleted.connect(_on_deleted)
	await get_tree().process_frame
	var o := SpacetimeDBConnectionOptions.new()
	o.one_time_token = one_time_token
	o.save_token = not one_time_token
	o.threading = false
	# Reconnect (step 7): the SDK retries with backoff, reuses this session's token (same
	# identity, so the server keeps our seat, car and score) and re-sends our subscriptions.
	o.auto_reconnect = true
	o.max_reconnect_attempts = 20
	print("NET connecting ", host, " db=", database)
	client.connect_db(host, database, o)


## True from a drop until the SDK has re-applied our subscriptions. While it is set the cache is
## being wiped and refilled: replayed fire / kill inserts and wipe deletes are ignored.
var resyncing := false
var drops := 0               ## connection drops seen (tests read it)
var reconnects := 0


func _on_conn_error(code: int, reason: String) -> void:
	if mp_id and (resyncing or client.is_connected_db() == false):
		print("NET connection error while reconnecting %d %s" % [code, reason])
		return
	failed.emit("connection error %d %s" % [code, reason])


func _on_reconnecting(attempt: int, max_attempts: int) -> void:
	print("NET reconnecting %d/%d" % [attempt, max_attempts])
	if not resyncing:
		resyncing = true
		drops += 1
		connection_lost.emit()


func _on_reconnected() -> void:
	resyncing = false
	reconnects += 1
	var gm = game_match()
	if gm and gm.state != match_state:
		match_state = gm.state
		match_state_changed.emit(match_state)
	print("NET reconnected match=", match_id, " mp=", mp_id)
	reconnected.emit()
	for row in client.db.match_player.find_by_match_id(match_id):
		player_row.emit(row)
	for row in client.db.pickup_pad.find_by_match_id(match_id):
		pad_row.emit(row)
	for row in client.db.map_object.iter():
		object_row.emit(row)


func _on_connected(id: PackedByteArray, _token: String) -> void:
	identity = id
	print("NET connected")
	if _subscribed:
		return   # an automatic reconnect: the SDK re-subscribes, _on_reconnected resyncs
	# Before a seat: only our own profile/seat rows plus the match list (to find a lobby).
	var sub := client.subscribe(PackedStringArray(LOBBY_QUERIES))
	if sub.error != OK:
		failed.emit("subscribe failed")
		return
	await sub.applied
	_subscribed = true
	client.reducers.set_name(player_name)
	if _my_seat() != null:
		pass   # restarted with a saved identity while seated: take the seat back
	elif create:
		var c := client.reducers.create_match(MapRegistry.active().id, mode_id, 0, 0)
		await c.wait_for_response(5.0)
		if not c.is_ok():
			failed.emit("create_match: %s" % c.error_message)
			return
	else:
		var best = null
		var waited := 0.0
		while best == null and waited <= join_wait_s:   # a host may still be creating its match
			for m in client.db.game_match.iter():
				# Only lobbies on the arena this client loaded, in an online playlist the host can run.
				if m.map_id != MapRegistry.active().id or m.mode_id not in ["deathmatch", "team_deathmatch", "bounty"]:
					continue
				if m.state == CarcombatTypes.MatchState.Lobby and (best == null or m.id > best.id):
					best = m
			if best == null:
				await get_tree().create_timer(0.5).timeout
				waited += 0.5
		if best == null:
			failed.emit("no open match to join")
			return
		var j := client.reducers.join_match(best.id)
		await j.wait_for_response(5.0)
		if not j.is_ok():
			failed.emit("join_match: %s" % j.error_message)
			return
	var me = _my_seat()
	if me == null:
		failed.emit("no seat after join")
		return
	match_id = me.match_id
	mp_id = me.id
	# Seated: subscribe to this match's rows only (server/README.md "Subscribe to").
	var qs := PackedStringArray()
	for q in MATCH_QUERIES:
		qs.append(q % match_id)
	match_sub = client.subscribe(qs)
	if match_sub.error != OK:
		failed.emit("match subscribe failed")
		return
	await match_sub.applied
	var gm = client.db.game_match.first_by_id(match_id)
	if gm:
		match_state = gm.state
	print("NET joined match=", match_id, " mp=", mp_id)
	joined.emit(match_id, mp_id)
	for row in client.db.match_player.find_by_match_id(match_id):
		player_row.emit(row)
	for row in client.db.pickup_pad.find_by_match_id(match_id):
		pad_row.emit(row)
	for row in client.db.map_object.iter():
		object_row.emit(row)


func _my_seat():
	for row in client.db.match_player.iter():
		if row.identity == identity and _is_open(row.match_id):
			return row
	return null


func _is_open(mid: int) -> bool:
	var m = client.db.game_match.first_by_id(mid)
	return m != null and m.state != CarcombatTypes.MatchState.Finished


func _on_row(table: StringName, row, _inserted: bool) -> void:
	if match_id == 0 or row.get("match_id") != match_id and table != &"game_match":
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

func send_car(car: RigidBody3D, tick: int) -> void:
	if resyncing:
		return
	var p := car.global_position
	var q := car.global_transform.basis.get_rotation_quaternion()
	var v := car.linear_velocity
	client.reducers.update_car_state(match_id, p.x, p.y, p.z, q.x, q.y, q.z, q.w, v.x, v.y, v.z, tick)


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


func claim_pickup(pad_id: String) -> void:
	client.reducers.claim_pickup(match_id, pad_id)


func leave() -> void:
	if client and client.is_connected_db():
		if match_id:
			client.reducers.leave_match()
		client.disconnect_db()

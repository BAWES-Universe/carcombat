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

const SEND_HZ := 20.0
## Team deathmatch: team 1 / 2 colours (UI) and body paint.
const TEAM_COLORS := {1: Color(1.0, 0.45, 0.1), 2: Color(0.25, 0.6, 1.0)}
const TEAM_PAINT := {1: Color(0.6, 0.18, 0.04), 2: Color(0.06, 0.22, 0.55)}
const INTERP_DELAY_S := 0.10
const EXTRAPOLATE_MAX_S := 0.25
const ORD := preload("res://scripts/combat/special_ordnance.gd")
const PROJ := preload("res://scripts/combat/projectile.gd")

var bounty: RefCounted
var session: NetSession
var authority: NetworkAuthority
var remotes := {}            ## mp_id -> Combatant
var _clock_off := {}         ## mp_id -> local - server clock offset (s)
var _buffers := {}           ## mp_id -> Array of {t, p: Vector3, q: Quaternion, v: Vector3}
var _send_acc := 0.0
var _tick := 0
var _spawn_seq := -1
var _corr_seq := -1
var _server_pose := Transform3D.IDENTITY
var _pad_ready := {}
var _was_alive := {}
var lobby: OnlineLobby
var series_board
var upgrades_ui: OnlineUpgrades
var lobby_status := "CONNECTING"
var _placements := {}   ## server score = -place in Dust Crown
var _replaying := false
var _server_epoch_us := 0   ## sampled against a monotonic clock, independent of PC clock skew
var snaps := 0               ## spawn/correction snaps applied (tests read it)
var sent := 0                ## car updates sent


func mode_id() -> String:
	return session.mode_id if session and session.match_id else "deathmatch"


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
	session.allow_live = bool(o.get("steam_join", false))
	session.filter_mode = bool(o.get("filter_mode", false))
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
	session.fire_refused.connect(_on_fire_refused)
	session.damage_row.connect(_on_damage_row)
	session.kill_row.connect(_on_kill_row)
	session.object_row.connect(_on_object_row)
	session.connection_lost.connect(_on_connection_lost)
	session.reconnected.connect(_on_reconnected)
	add_child(session)
	_hook_map_objects()
	lobby = OnlineLobby.new(session)
	lobby.exit_requested.connect(_leave_lobby)
	add_child(lobby)
	series_board = preload("res://scripts/ui/online_series_board.gd").new(self)
	add_child(series_board)
	upgrades_ui = OnlineUpgrades.new(session)
	upgrades_ui.visible = false
	add_child(upgrades_ui)
	player.spawn_provider = func(_who): return _server_pose


func _exit_tree() -> void:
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
	MatchMenu.launch(get_tree(), next)


func _leave_lobby(retry: bool) -> void:
	await session.leave(true)
	if not is_inside_tree():
		return
	if retry:
		MatchMenu.launch(get_tree(), options.duplicate(true))
	else:
		get_tree().change_scene_to_file("res://main.tscn")


func _on_failed(reason: String) -> void:
	lobby_status = reason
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
			n.net_hit.connect(func(amount: float, by): if by == player: session.hit_object(key, amount))
		else:
			n.net_trigger.connect(func(by, expl: bool): if by == player: session.trigger_hazard(key, expl))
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
	if storm and state == PLAYING:
		_spawn_seq = -1
	if hud:
		hud.flash_message("RECONNECTING", Color(1.0, 0.75, 0.2), 30.0, "", "clock")


## Back after a drop: the server kept our seat. Drop remotes whose seats went away meanwhile;
## the resync rows (re-emitted by NetSession) refresh health, score and pads.
func _on_reconnected() -> void:
	for id in remotes.keys():
		if session.player(id) == null:
			_on_player_left({"id": id})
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
	if gm and gm.mode_id == "bounty":
		bounty = preload("res://scripts/game/bounty_board.gd").new()
	if gm and gm.mode_id == "royale":
		match_seed = int(gm.seed)
		round_index = 1
		round_time = float(gm.time_limit_s)
		time_left = round_time
		setup_storm()
	var chosen: String = options.get("online", {}).get("car", "balanced")
	if session.match_state == CarcombatTypes.MatchState.Lobby and chosen != "balanced" and chosen in OnlineLobby.ORDER:
		session.choose_car(chosen)
	lobby.visible = session.match_state == CarcombatTypes.MatchState.Lobby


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
	if upgrades_ui:
		upgrades_ui.visible = s == CarcombatTypes.MatchState.Live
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
				var menu = main.get_node_or_null("MatchMenu")
				if menu and menu.visible:
					player.read_player_input = false
				if storm and hud and not _rolling:
					hud.flash_message("LAST CAR STANDING", UITheme.GOLD, 1.35, "", "crown")
		CarcombatTypes.MatchState.Results, CarcombatTypes.MatchState.Finished:
			if state != ENDED:
				_end_round()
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
	await session.leave(true)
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
		if not session.resyncing:
			_check_arena_death(delta)
	_sync_salvage(delta)
	_interpolate_remotes()


# --- salvage + upgrades (server: collect_salvage / buy_upgrade) ---------------------------------

var _salvage_nodes := {}     ## drop id -> Node3D
var _claim_at := {}          ## drop id -> next claim time
var salvage_claims := 0      ## collect_salvage calls sent (tests read it)
var _speed_lvl := -1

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
		if state == PLAYING and player.alive and not player.ceasefire and not session.resyncing \
				and _clock >= float(_claim_at.get(d.id, 0.0)) \
				and player.car.global_position.distance_to(Vector3(d.x, d.y, d.z)) < 4.0:
			_claim_at[d.id] = _clock + 0.5
			salvage_claims += 1
			session.collect_salvage(d.id)
	for id in _salvage_nodes.keys():
		if not seen.has(id):
			_salvage_nodes[id].queue_free()
			_salvage_nodes.erase(id)
			_claim_at.erase(id)
	var up = session.upgrades()
	var lvl: int = int(up.speed) if up else 0
	if lvl != _speed_lvl:
		_speed_lvl = lvl
		_apply_speed()


## Top speed = base x lobby car (rules::car_stats) x speed upgrade (rules::speed_mult).
func _apply_speed() -> void:
	var car: RigidBody3D = player.car
	if not car.has_meta("base_max_speed"):
		car.set_meta("base_max_speed", car.max_speed)
	var st: Dictionary = OnlineLobby.stats(str(player.get_meta("net_car", "balanced")))
	car.max_speed = float(car.get_meta("base_max_speed")) * float(st.speed) * (1.0 + 0.05 * maxi(_speed_lvl, 0))


var _out_t := -1.0
var self_destructs := 0      ## arena / kill-floor deaths reported (tests read it)

## Offline, a car below the kill floor or through the wall is put back inside. Online that
## teleport would be rejected, so it is an arena death: report_self_destruct, and the server
## kills and respawns us (spawn_seq). If the server does not answer, fall back to the clamp.
func _check_arena_death(delta: float) -> void:
	var p: Vector3 = player.car.global_position
	var out: bool = p.y < BOUNDS.kill_y or Vector2(p.x, p.z).length() > BOUNDS.radius + 6.0
	if not out or not player.alive:
		_out_t = -1.0
		return
	if _out_t < 0.0:
		_out_t = 0.0
		self_destructs += 1
		session.report_self_destruct()
		player.car.input_enabled = false
		return
	_out_t += delta
	if _out_t > 2.0:
		BOUNDS.clamp_body(player.car)
		player.car.input_enabled = true
		_out_t = -1.0


## Own car state at SEND_HZ on the fixed physics clock (holds the rate when rendering is slow).
func _physics_process(delta: float) -> void:
	if session and session.match_id != 0 and session.error_message == "" and (state == COUNTDOWN or state == PLAYING) and player.alive:
		_send_acc += delta
		if _send_acc >= 1.0 / SEND_HZ - 0.0001:
			_send_acc = 0.0
			_tick += 1
			sent += 1
			session.send_car(player.car, _tick)


# --- rows --------------------------------------------------------------------------------------

## The server owns quantities. Keep a valid local selection across health/score
## updates. First pickup and reconnect snapshots must also put a round on the trigger.
static func sync_inventory(sp: SpecialWeapons, row) -> void:
	var had_power := sp.count("power")
	var before := sp.ammo.duplicate()
	for k in SpecialWeapons.ORDER:
		if not SpecialWeapons.is_weapon(k):
			continue
		var n: int = row.get("ammo_" + k)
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
	var c = player if row.id == session.mp_id else _remote_for(row)
	if c == null:
		return
	if str(c.get_meta("net_car", "")) != row.car_variant or c.team != row.team:
		c.team = row.team
		_apply_car(c, row.car_variant)
	c.health = row.health
	c.kills = row.kills
	c.deaths = row.deaths
	if storm and not row.alive and c.alive and row.deaths > 0:
		# kill_event normally arrives in the same transaction. Quits and
		# reconnect snapshots may only give us a dead match_player.
		_confirm_elimination.call_deferred(row.id)
	var now_us := _now_us()
	c.shield = maxf(0.0, (row.shield_until - now_us) / 1_000_000.0)
	if c == player:
		var sp = SpecialWeapons.of(player)
		if sp:
			sync_inventory(sp, row)
	if row.alive and not c.alive and c != player:
		if storm:
			# Transition from an unspawned seat, never leave a stack of
			# respawn husks on the centerline when the field takes the grid.
			c.alive = true
			c._tag_visible(true)
		else:
			c.respawn()   # remote revived: wreck left behind, pose follows its car_state
	if row.alive and row.frozen_until > now_us:
		var left := clampf((row.frozen_until - now_us) / 1_000_000.0, 0.0, ORD.FREEZE_SECONDS)
		SpecialWeapons.of(c).apply_freeze(left)
	c._update_tag()


## Lobby car choice: look + the server's stats (max health; top speed for our own car).
func _apply_car(c, variant: String) -> void:
	var st: Dictionary = OnlineLobby.stats(variant)
	c.set_meta("net_car", variant)
	c.max_health = st.health
	var car: RigidBody3D = c.car
	var vis = car.get_node_or_null("Visual")
	if vis != null and vis.has_method("apply_variant"):
		vis.apply_variant(st.look)
		if c.team != 0:
			vis.set_paint(TEAM_PAINT[c.team])
		elif c != player:
			vis.set_paint(BOT_DEFS[c.net_id % BOT_DEFS.size()].paint)
	if c.team != 0:
		c.color = TEAM_COLORS[c.team]
	if c == player:
		_apply_speed()


func _remote_for(row):
	if remotes.has(row.id):
		return remotes[row.id]
	var car: RigidBody3D = CAR_SCENE.instantiate()
	car.name = "Net_%d" % row.id
	car.set_meta("visual_variant", BOT_DEFS[row.id % BOT_DEFS.size()].variant)
	var cs = session.car_state(row.id)
	if cs:
		car.transform = Transform3D(Basis(Quaternion(cs.qx, cs.qy, cs.qz, cs.qw).normalized()), Vector3(cs.x, cs.y, cs.z))
	else:
		car.position = Vector3(0, -50, 0)   # parked under the map until its first car_state row
	car.input_source = RemoteCarInput.new()
	main.add_child(car)
	car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	car.freeze = true
	var def: Dictionary = BOT_DEFS[row.id % BOT_DEFS.size()]
	var vis = car.get_node_or_null("Visual")
	if vis:
		vis.set_paint(def.paint)
	var c = COMBATANT.new()
	c.display_name = row.name
	c.color = def.color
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
		combatants.erase(c)
		NetIds.unregister(row.id)
		c.car.queue_free()
		remotes.erase(row.id)
		_buffers.erase(row.id)


func _on_car_row(row) -> void:
	_sync_time(row.updated_at)
	var p := Vector3(row.x, row.y, row.z)
	var q := Quaternion(row.qx, row.qy, row.qz, row.qw).normalized()
	if row.mp_id == session.mp_id:
		_server_pose = Transform3D(Basis(q), p)
		var spawned: bool = row.spawn_seq != _spawn_seq
		var corrected: bool = row.correction_seq != _corr_seq and _corr_seq >= 0
		if storm and not player.alive:
			return  # an old movement correction must never revive an eliminated driver
		if spawned or corrected:
			snaps += 1
			if spawned and not player.alive:
				player.respawn()          # uses spawn_provider -> _server_pose
			player.car.global_transform = _server_pose
			player.car.linear_velocity = Vector3.ZERO if spawned else Vector3(row.vx, row.vy, row.vz)
			player.car.angular_velocity = Vector3.ZERO
		_spawn_seq = row.spawn_seq
		_corr_seq = row.correction_seq
		return
	var c = remotes.get(row.mp_id)
	if c == null:
		var pr = session.player(row.mp_id)
		if pr == null:
			return
		c = _remote_for(pr)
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
	if was and not row.ready and row.last_taken_by.is_some() and int(row.last_taken_by.unwrap()) == session.mp_id:
		# Ours. Ammo, health and shield arrive on our match_player row; Heat is client-side.
		if row.kind == "heat":
			player.car.add_heat(45.0)
		var pos := Vector3(row.x, row.y, row.z)
		pickups.celebrate(row.kind, pos, player.car, 2.0)
		pickups.picked.emit(row.kind, player, pos)


func _on_fire_refused(_shot_id: int, weapon: String) -> void:
	# A refused launch won't produce a new ammo row. Undo the predicted
	# consumption from the last authoritative inventory.
	if SpecialWeapons.is_weapon(weapon) and player.alive:
		var row = session.player(session.mp_id)
		if row and row.alive:
			sync_inventory(SpecialWeapons.of(player), row)


func _on_fire_row(row) -> void:
	if row.shooter_mp == session.mp_id:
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
		"napalm":
			main.add_child(ORD.spawn(ORD.NAPALM, c, origin, dir * 30.0))
		"mines":
			main.add_child(ORD.spawn(ORD.MINE, c, origin, Vector3.ZERO))
		"freeze":
			main.add_child(ORD.spawn(ORD.FREEZE, c, origin, dir * ORD.FREEZE_SPEED, tgt))
		_:
			var speed: float = SpecialWeapons.WEAPONS[weapon].speed if weapon in ["power", "homing"] else c.rocket_speed
			_cosmetic_projectile(c, PROJ.KIND_ROCKET, origin, dir * speed, tgt, weapon)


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
## match_player owns HP. Never apply damage, impulse, Heat or hit rewards here.
func _on_damage_row(row) -> void:
	if row.amount <= 0.0 or not row.attacker_mp.is_some():
		return
	var attacker_id := int(row.attacker_mp.unwrap())
	if attacker_id == row.victim_mp:
		return
	var victim = combatant_by_net_id(row.victim_mp)
	if row.weapon == "napalm" and victim and victim.alive:
		ORD.SKIN.burn_wake(victim.car)
	if session.mp_id not in [attacker_id, row.victim_mp]:
		return
	var attacker = combatant_by_net_id(attacker_id)
	if victim == null or attacker == null:
		return
	if attacker == player:
		AudioDirector.play_confirm(player.car, row.amount)
	_on_hit({"victim": victim, "attacker": attacker, "amount": row.amount,
		"weapon": str(row.weapon).to_upper(), "point": victim.car.global_position}, victim)


func _on_kill_row(row) -> void:
	var victim = combatant_by_net_id(row.victim_mp)
	if victim == null or not victim.alive:
		return
	var killer = combatant_by_net_id(int(row.killer_mp.unwrap())) if row.killer_mp.is_some() else null
	victim.health = 0.0
	victim._die(killer, str(row.weapon).to_upper())
	if storm:
		_retire(victim)


func _confirm_elimination(id: int) -> void:
	var victim = combatant_by_net_id(id)
	if not victim or not victim.alive:
		return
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

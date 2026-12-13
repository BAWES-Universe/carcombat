extends SceneTree
# One online client for the two-client smoke test (tools/online_smoke.sh). Joins the local
# SpacetimeDB module, lets the autopilot brain drive and fight, and prints what it saw.
#   godot --headless --path . -s tools/online_client.gd -- --role=host|join [--host=URL]
#         [--live=25] [--observe-fire] [--shot=res://online_shot.png]   (--shot needs a renderer)
# Exit code = failed checks.

var _role := "host"
var _host := "http://127.0.0.1:3000"
var _live_s := 25.0
var _shot := ""
var _scene
var _game
var _t := 0.0
var _live_t := -1.0
var _fails := 0
var _shot_done := false
var _remote_moved := 0.0
var _remote_last := Vector3.INF
var _own_rows := 0
var _peer_rows := 0
var _observe_fire := false
var _trigger_presses := 0
var _next_press := 19.0
var _dropped := false
var _lobby_shot := ""
var _mode := "deathmatch"
var _lobby_seen := false
var _lobby_t := 0.0
var _readied := false
var _live_hp := -1.0
var _car := ""
var _pick_cd := 0.0
var _drops_seen := 0
var _first_drop_t := -1.0
var _cut := false
var _poked := false
var _sent_at_cut := 0
var _mp_at_cut := 0
var _bought := false
var _credited := false


func _check(label: String, ok: bool) -> void:
	print(("  PASS " if ok else "  FAIL ") + "[" + _role + "] " + label)
	if not ok:
		_fails += 1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			_role = a.substr(7)
		elif a.begins_with("--host="):
			_host = a.substr(7)
		elif a.begins_with("--live="):
			_live_s = float(a.substr(7))
		elif a == "--observe-fire":
			_observe_fire = true
		elif a.begins_with("--mode="):
			_mode = a.substr(7)
		elif a.begins_with("--lobbyshot="):
			_lobby_shot = a.substr(12)
		elif a.begins_with("--shot="):
			_shot = a.substr(7)
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	_scene.game_options = {"online": {"host": _host, "create": _role == "host", "name": _role.to_upper(),
		"mode": _mode},
		"player_autopilot": true, "hitstop": false}
	root.add_child(_scene)
	physics_frame.connect(_exercise_fire)
	print("ONLINE_CLIENT_START role=", _role)


## The scripted disconnect at 10 s, deployment truce and forced fall at
## 15 s leave little time for the two autopilots to acquire a moving target.
## If this driver hasn't fired by the respawn, press the normal MG trigger.
## Combatant still enforces every gate and NetworkAuthority batches the shots.
func _exercise_fire() -> void:
	if _observe_fire or _own_rows or _live_t < _next_press or _game.state != GameMode.PLAYING:
		return
	var s: NetSession = _game.session
	var driver: Combatant = _game.player
	if s.resyncing or not s.client.is_connected_db() or not driver.alive or driver.ceasefire \
			or driver.stunned > 0.0 or driver.get_mg_cooldown() > 0.0:
		return
	driver.want_mg = true
	_trigger_presses += 1
	_next_press = _live_t + 1.2  # Beyond the 0.95 s burst interval if the first attempt was refused.


## The match subscription includes our own accepted shots and can include
## other drivers. Only a shot from the opposite test role proves delivery.
func _on_fire(row) -> void:
	var s: NetSession = _game.session
	if row.shooter_mp == s.mp_id:
		_own_rows += 1
	else:
		var peer = s.player(row.shooter_mp)
		if peer and not NetSession.is_bot(peer) and peer.name == ("JOIN" if _role == "host" else "HOST"):
			_peer_rows += 1


func _process(delta: float) -> bool:
	_t += delta
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		if _game:
			_game.session.fire_row.connect(_on_fire)
			_game.session.player_row.connect(func(row):
				if row.match_id == _game.session.match_id and row.salvage > 0:
					_credited = true
			)
		return false
	_car = "armor" if _role == "host" else "speed"
	var s0: NetSession = _game.session
	if s0.match_id and s0.match_state == CarcombatTypes.MatchState.Lobby and _game.lobby.visible:
		# Drive the lobby screen like a player: pick a car, wait for the other driver, press READY.
		_lobby_seen = true
		var me0 = _game.lobby.me()
		if me0 and me0.car_variant != _car:
			_pick_cd -= delta
			if _pick_cd <= 0.0:
				_pick_cd = 1.0
				_game.lobby.pick(_car)
		var seated: int = s0.client.db.match_player.find_by_match_id(s0.match_id).size()
		if seated >= 2 and me0 and me0.car_variant == _car:
			_lobby_t += delta
			if _lobby_t > 1.5 and _lobby_shot != "" and _role == "join":
				var img := root.get_viewport().get_texture().get_image()
				img.save_png(_lobby_shot)
				print("ONLINE_LOBBY_SHOT ", _lobby_shot)
				_lobby_shot = ""
			if _lobby_t > 2.0 and not _readied:
				_readied = true
				_game.lobby.set_ready(true)
	if _game.state == GameMode.PLAYING:
		if _live_t < 0.0:
			_live_t = 0.0
			var mr = _game.session.player(_game.session.mp_id)
			_live_hp = mr.health if mr else -1.0
			print("ONLINE live role=", _role, " mp=", _game.session.mp_id)
		_live_t += delta
		# Host: drop the car through the kill floor once -> must become a server-side arena death.
		if _role == "host" and not _dropped and _live_t > 15.0 and _game.player.alive:
			_dropped = true
			_game.player.car.global_position = Vector3(0.0, -20.0, 0.0)
			_game.player.car.linear_velocity = Vector3.ZERO
		_drops_seen = maxi(_drops_seen, _game._salvage_nodes.size())
		# Host: blow up every landmark and set off every plate hazard once, through the normal
		# client paths (Destructible.hit / HazardZone.on_explosion -> server -> map_object rows).
		if _role == "host" and not _poked and _live_t > 19.0 and _game.player.alive:
			_poked = true
			for key in _game.map_objects:
				var n = _game.map_objects[key]
				if n is Destructible:
					# The server caps one landmark report at objects::MAX_HIT_PER_REPORT (3 hp), so a
					# landmark with more hp (Corniche SeaTower: 4) needs several reports, like real fire.
					for k in int(ceil(n.max_hp / 3.0)) + 1:
						n.hit(3.0, _game.player)
				elif not n.triggers.is_empty():
					n.on_explosion(n.triggers[0].pos, 1.0, _game.player)
		# Join: cut the socket once mid-match; the SDK must reconnect into the same seat.
		if _role == "join" and not _cut and _live_t > 10.0:
			_cut = true
			_mp_at_cut = _game.session.mp_id
			print("ONLINE cutting the connection")
			_game.session.client._connection._websocket.close(1001, "smoke test drop")
		if _cut and _sent_at_cut == 0 and _game.session.reconnects > 0:
			_sent_at_cut = _game.sent
		if _first_drop_t < 0.0 and _drops_seen > 0:
			# Simulated time, not wall time: a slow rendered client runs fewer physics ticks per
			# second, so wall-clock budgets made this check flaky there.
			_first_drop_t = float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
		# Join: once a wreck drops salvage, stop fighting and drive over it (collect_salvage).
		var drops: Array = _game.session.salvage_drops()
		var brain = _game.player.car.get_node_or_null("Brain")
		if _role == "join" and brain and _game.player.alive and drops.size() > 0 and _game.salvage_claims < 40:
			var d = drops[0]
			var goal := Vector3(d.x, d.y, d.z)
			brain.seek = goal
		elif brain:
			brain.seek = null
		if not _bought and _game.upgrades_ui.can_buy("armor"):
			_bought = true
			_game.upgrades_ui.buy("armor")
		for id in _game.remotes:
			var p: Vector3 = _game.remotes[id].car.global_position
			if _remote_last != Vector3.INF:
				_remote_moved += p.distance_to(_remote_last)
			_remote_last = p
		if _shot != "" and not _shot_done and _live_t > _live_s * 0.6:
			_shot_done = true
			var img := root.get_viewport().get_texture().get_image()
			img.save_png(_shot)
			print("ONLINE_SHOT ", _shot)
	var done: bool = _live_t >= _live_s or (_game.state == GameMode.ENDED and _live_t > 0.0)
	if done or _t > _live_s + 60.0:
		var s: NetSession = _game.session
		var me = s.player(s.mp_id) if s.mp_id else null
		var others := []
		for id in _game.remotes:
			var r = s.player(id)
			if r:
				others.append("%s hp=%.0f k=%d d=%d" % [r.name, r.health, r.kills, r.deaths])
		print("ONLINE_RESULT role=", _role, " match=", s.match_id, " mp=", s.mp_id, " sent=", _game.sent,
			" snaps=", _game.snaps, " remotes=", _game.remotes.size(), " remote_moved=%.1f" % _remote_moved,
			" fire_rows_from_others=", _peer_rows, " hits_ok=", s.hits_ok, " hits_rejected=", s.hits_rejected,
			" hits_raced=", s.hits_raced, " hits_lost=", s.hits_lost,
			" last_reject=", s.last_reject,
			" me=", ("hp=%.0f k=%d d=%d" % [me.health, me.kills, me.deaths]) if me else "none", " others=", others)
		_check("joined a match", s.match_id > 0 and s.mp_id > 0)
		var want: Dictionary = OnlineLobby.stats(_car)
		_check("lobby screen shown; READY pressed by hand (no auto-ready)", _lobby_seen and _readied)
		_check("server spawned the chosen %s car with %.0f HP" % [_car, want.health], absf(_live_hp - want.health) < 0.1)
		_check("local car uses the chosen car's stats", absf(_game.player.max_health - want.health) < 0.1 and me != null and me.car_variant == _car)
		_check("lobby hidden once the match starts", not _game.lobby.visible)
		if _mode == "bounty" or (s.game_match() != null and s.game_match().mode_id == "bounty"):
			var gm = s.game_match()
			_check("Bounty negotiated for both roles", gm != null and gm.mode_id == "bounty" and _game.mode_id() == "bounty")
			var synced: bool = me != null and _game.score_for(_game.player) == me.score
			for id in _game.remotes:
				var row = s.player(id)
				synced = synced and row != null and _game.score_for(_game.remotes[id]) == row.score
			_check("Bounty scoreboard follows server points after reconnect", synced)
			if me:
				print("BOUNTY_SCORE ", _role, " points=", me.score, " kills=", me.kills)
		if _mode == "team_deathmatch" or (s.game_match() != null and s.game_match().mode_id == "team_deathmatch"):
			var gmt = s.game_match()
			_check("team deathmatch match with a team each", gmt != null and gmt.mode_id == "team_deathmatch" \
				and _game.player.team in [1, 2] and _game.remotes.size() > 0 \
				and _game.remotes.values()[0].team in [1, 2] and _game.remotes.values()[0].team != _game.player.team)
		if _role == "join" and _cut:
			print("ONLINE_RECONNECT drops=", s.drops, " reconnects=", s.reconnects, " sent_after=", _game.sent - _sent_at_cut)
			_check("dropped connection reconnected into the same seat", s.drops >= 1 and s.reconnects >= 1 \
				and s.mp_id == _mp_at_cut and me != null and me.connected)
			_check("kept sending car state after reconnecting", _sent_at_cut > 0 and _game.sent - _sent_at_cut > 20)
		var n_d := 0
		var n_h := 0
		for key in _game.map_objects:
			var o = _game.map_objects[key]
			if o is Destructible:
				n_d += 1
			elif not o.triggers.is_empty():
				n_h += 1
		print("ONLINE_OBJECTS role=", _role, " destructibles=", n_d, " plate_hazards=", n_h,
			" broken_applied=", _game.objects_broken, " hazards_applied=", _game.hazards_fired)
		if _live_t > 14.0:
			if n_d > 0:
				_check("server broke the landmarks and this client replayed it", _game.objects_broken >= n_d)
			if n_h > 0:
				_check("server fired the plate hazard and this client replayed it", _game.hazards_fired >= 1)
		_check("upgrade bay shown during the match", _game.upgrades_ui.visible or _game.state == GameMode.ENDED)
		_check("salvage from a wreck appears in the arena", _drops_seen >= 1)
		var sim_now := float(Engine.get_physics_frames()) / Engine.physics_ticks_per_second
		if _role == "join" and _first_drop_t >= 0.0 and sim_now - _first_drop_t > 15.0:
			# Check server credit for either driver. A second wreck can replace
			# a collected drop without changing the total visible drop count.
			_check("salvage got collected and credited by the server", me != null and _credited)
		var up = s.upgrades()
		print("ONLINE_SALVAGE role=", _role, " drops_seen=", _drops_seen, " claims=", _game.salvage_claims,
			" salvage=", me.salvage if me else -1, " bought=", _bought, " armor_lvl=", up.armor if up else -1)
		if _bought:
			_check("server applied the bought armor upgrade", up != null and up.armor >= 1)
		_check("match went Live", _live_t > 0.0)
		_check("sent car state at ~20 Hz", _game.sent >= int(_live_s * 15.0 * 0.8))
		_check("sees the other car", _game.remotes.size() >= 1)
		_check("the other car moves (interpolated from its rows)", _remote_moved > 5.0)
		print("ONLINE_FIRE role=", _role, " scripted_presses=", _trigger_presses,
			" launched=", _game.player.shot_seq, " local_rows=", _own_rows, " peer_rows=", _peer_rows)
		_check("server confirmed this client's shots", _own_rows > 0)
		_check("received the other client's shots", _peer_rows > 0)
		var dmg := false
		if me and (me.health < OnlineLobby.stats(me.car_variant).health or me.deaths > 0):
			dmg = true
		for id in _game.remotes:
			var r = s.player(id)
			if r and (r.health < OnlineLobby.stats(r.car_variant).health or r.deaths > 0):
				dmg = true
		_check("server applied damage from a reported hit", dmg)
		var foreign := 0
		for r in s.client.db.match_player.iter():
			if r.match_id != s.match_id:
				foreign += 1
		for r in s.client.db.car_state.iter():
			if r.match_id != s.match_id:
				foreign += 1
		_check("cache holds only this match's players and cars (scoped subscriptions)", foreign == 0)
		if _role == "host":
			_check("kill-floor fall reported as an arena death", _game.self_destructs >= 1 and me != null and me.deaths >= 1)
		# Only reports the server actually judged count: a kill or the final bell beating a report
		# (hits_raced) and reports lost in the test's deliberate link drop (hits_lost) are not refusals.
		var reported: int = s.hits_ok + s.hits_rejected
		_check("server accepts >= 90% of this client's hit reports", reported == 0 or s.hits_ok >= reported * 0.9)
		s.leave()
		print("ONLINE_DONE role=", _role, " fails=", _fails)
		quit(_fails)
		return true
	return false

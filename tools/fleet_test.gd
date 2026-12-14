extends SceneTree
## Loopback-only capacity rehearsal, invoked by server/tools/rehearsal.sh.
## Uses real sessions and replication. The motion is synthetic. No rendering.

const STATE := CarcombatTypes.MatchState
var _url: String
var _rooms := 4
var _seats := 2
var _seconds := 45
var _sessions: Array[NetSession] = []
var _acks: Array[int] = []
var _join_ms: Array[int] = []
var _stats: Array[Dictionary] = []
var _errors := 0


func _initialize() -> void:
	var port := 0
	for arg in OS.get_cmdline_user_args():
		var n := arg.get_slice("=", 1).to_int()
		match arg.get_slice("=", 0):
			"--port": port = n
			"--rooms": _rooms = n
			"--seats": _seats = n
			"--seconds": _seconds = n
	if port < 1 or port > 65535 or _rooms < 1 or _rooms > 8 or _seats < 2 or _seats > 8 \
			or _seconds < 35 or _seconds > 150:
		quit(2)
		return
	_url = "http://127.0.0.1:%d" % port
	_run.call_deferred()


func _check(ok: bool, why: String) -> bool:
	if not ok:
		_errors += 1
		print("FAIL ", why)
	return ok


func _await_all(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 40000
	while not _sessions.all(condition):
		if Time.get_ticks_msec() >= deadline or _errors > 0:
			return false
		await process_frame
	return true


func _room(index: int, host_id: int) -> void:
	var s := NetSession.new()
	s.host = _url
	s.arena_id = "jal" if index % 2 else "wafra"
	s.mode_id = "royale"
	s.player_name = "Test %d" % _sessions.size()
	s.bot_count = 32 if not host_id else 0
	s.create = host_id == 0
	s.requested_id = host_id
	var stats := {"poses": {}, "fire": {}, "ai": 0, "sent": 0, "accepted": 0, "shots": 0,
		"ticks": 0, "remote": 0, "next": 0, "start": Time.get_ticks_msec()}
	_sessions.append(s)
	_stats.append(stats)
	s.failed.connect(func(reason): _check(false, reason))
	s.connection_lost.connect(func(): _check(false, "connection lost"))
	s.joined.connect(func(_room_id, _mp): _join_ms.append(Time.get_ticks_msec() - stats.start))
	s.car_row.connect(func(row):
		if row.mp_id != s.mp_id:
			stats.remote += 1
		elif stats.poses.has(row.client_tick):
			_acks.append(Time.get_ticks_msec() - stats.poses[row.client_tick])
			stats.accepted += 1
			stats.poses.erase(row.client_tick))
	s.fire_row.connect(func(row):
		if not stats.has("live") or row.fired_at - stats.live >= (_seconds - 3) * 1000000:
			return
		if row.shot_id & 0x80000000:
			stats.ai += 1
		_check(not stats.fire.has(row.id), "duplicate replicated shot")
		stats.fire[row.id] = row.shooter_mp)
	root.add_child(s)


func _start() -> bool:
	for i in _rooms:
		_room(i, 0)
	if not _check(await _await_all(func(s): return s.match_id > 0), "host allocation"):
		return false
	for n in range(1, _seats):
		for i in _rooms:
			_room(i, _sessions[i].match_id)
	if not _check(await _await_all(func(s): return s.match_id > 0), "guests"):
		return false
	for s in _sessions:
		if not _check(s.client.db.game_match.iter().size() == 1, "unexpected discovery history"):
			return false
		s.set_ready(true)
	if not _check(await _await_all(func(s): return s.match_state == STATE.Live), "countdowns"):
		return false
	for i in _sessions.size():
		var s := _sessions[i]
		var c = s.car_state(s.mp_id)
		_stats[i].live = s.game_match().state_changed_at
		_stats[i].origin = Vector3(c.x, c.y, c.z)
		_check(s.client.db.match_player.find_by_match_id(s.match_id).size() == 32, "not a full room")
	return true


func _drive(s: NetSession, a: Dictionary, ms: int) -> void:
	if ms < a.next or not s.player(s.mp_id).alive:
		return
	# A late frame sends one fresh pose instead of flooding stale updates.
	a.next = (ms / 50 + 1) * 50
	var t := ms * 0.001
	var p: Vector3 = a.origin + Vector3(1.5 * sin(t), 0, cos(t) - 1.)
	a.sent += 1
	a.poses[a.sent] = Time.get_ticks_msec()
	s.client.reducers.update_car_state(s.match_id, p.x, p.y, p.z, 0,0,0,1,1.5*cos(t),0,-sin(t),a.sent)
	if ms >= 22000 + a.shots * 1100 and ms < (_seconds - 5) * 1000:
		a.shots += 1
		s.fire(a.shots, "mg", p, Vector3.FORWARD, 0)


func _quantile(values: Array[int], fraction: float) -> int:
	return values[ceili(values.size()*fraction)-1] if not values.is_empty() else -1


func _summary() -> void:
	var submitted := 0
	var accepted := 0
	var remote := 0
	var shots := 0
	var delivered := 0
	for i in _sessions.size():
		var s := _sessions[i]
		var a := _stats[i]
		var room := i % _rooms
		submitted += a.sent
		accepted += a.accepted
		remote += a.remote
		shots += a.shots
		delivered += a.fire.values().count(s.mp_id)
		_check(a.fire == _stats[room].fire and s.match_id == _sessions[room].match_id, "room fire stream diverged")
		_check(a.ai > 0 and a.accepted > 0 and a.remote > 0, "missing traffic")
		_check(s.match_state == STATE.Live, "room closed early")
		_check(s.client.db.car_state.iter().all(func(row): return row.match_id == s.match_id), "foreign room")
		if i < _rooms:
			print("FLEET_ROOM map=", s.arena_id, " id=", s.match_id, " bot_shots=", a.ai,
				" stream_rows=", a.fire.size(), " retained_shots=", s.client.db.fire_event.iter().size())
	_acks.sort()
	_join_ms.sort()
	print("FLEET rooms=", _rooms, " seats=", _sessions.size(), " bots=", _rooms*(32-_seats),
		" seconds=", _seconds, " poses=", submitted, " accepted=", accepted,
		" remote_rows=", remote, " triggers=", shots, " replicated=", delivered,
		" join_p95_ms=", _quantile(_join_ms, .95), " echo_p50_ms=", _quantile(_acks,.5),
		" echo_p95_ms=", _quantile(_acks,.95), " echo_p99_ms=", _quantile(_acks,.99))
	_check(shots > 0 and shots == delivered, "missing client fire")
	_check(submitted >= _sessions.size() * _seconds * 16, "generator below 80% of target rate")
	_check(accepted >= submitted * .8, "fewer than 80% of poses acknowledged")


func _run() -> void:
	if await _start():
		var start := Time.get_ticks_msec()
		while _errors == 0:
			var ms := Time.get_ticks_msec() - start
			if ms >= _seconds * 1000:
				break
			for i in _sessions.size():
				_drive(_sessions[i], _stats[i], ms)
			await process_frame
		await create_timer(.8).timeout
		_summary()
	for s in _sessions:
		await s.leave(true)
		s.queue_free()
	await process_frame
	print("FLEET_DONE fails=", _errors)
	quit(_errors)

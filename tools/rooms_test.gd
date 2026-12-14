extends SceneTree
## No network required. Run godot --headless --path . -s tools/rooms_test.gd

var _fails := 0


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_check(NetSession.room_code(13) == "000013", "short match IDs retain leading zeros")
	_check(NetSession.parse_code("  000013\n") == 13, "pasted code")
	for id in [1, 999999, 1000000, 999999999999999999]:
		_check(NetSession.parse_code(NetSession.room_code(id)) == id, "round trip %d" % id)
	var invalid := ["", "000000", "00001", "0000010", "+123456", "1.1234", "00000x", "000 11",
			"123456 OR 1", "1234567890123456789", "١٢٣٤٥٦"]
	_check(invalid.all(func(s): return NetSession.parse_code(s) == 0), "malformed and partial codes rejected")
	var cloud := "https://maincloud.spacetimedb.com"
	var local := "http://127.0.0.1:3000"
	_check(OnlineLobby.invite(cloud, "junkyard-heat", 7) == "000007", "default invite")
	_check(OnlineLobby.invite(cloud, "heat-dev", 7) == "heat-dev/000007", "custom publication included")
	_check(OnlineLobby.invite(local, "test", 7) == "000007", "no private server address on clipboard")
	_check(NetSession.token_path(cloud, "heat") != NetSession.token_path(local, "heat"), "token scoped by origin")
	_check(NetSession.token_path(cloud, "heat") != NetSession.token_path(cloud, "test"), "token scoped by database")
	var room := CarcombatGameMatch.new()
	room.map_id = "souq"
	room.state = CarcombatTypes.MatchState.Lobby
	for mode in ["deathmatch", "team_deathmatch", "bounty"]:
		room.mode_id = mode
		_check(NetSession.lobby_error(room) == "", "%s supported" % mode)
	room.state = CarcombatTypes.MatchState.Live
	_check(NetSession.lobby_error(room) != "", "late join to active match blocked")
	room.state = CarcombatTypes.MatchState.Lobby
	room.mode_id = "future"
	_check(NetSession.lobby_error(room) != "", "newer ruleset rejected")
	room.mode_id = "deathmatch"
	room.map_id = "future"
	_check(NetSession.lobby_error(room) != "", "newer arena rejected")
	for id in ["jal", "wafra"]:
		_frontier(MapRegistry.get_def(id))
	print("ROOMS_DONE fails=", _fails)
	quit(_fails)


func _frontier(arena: MapDef) -> void:
	var rows := []
	for pad in arena.pads:
		var row := CarcombatPickupPad.new()
		row.pad_id = pad.id
		row.kind = pad.kind
		row.x = snappedf(pad.pos.x, 0.001)
		row.y = snappedf(pad.pos.y, 0.001)
		row.z = snappedf(pad.pos.z, 0.001)
		row.ready = rows.size() % 2 == 0
		rows.push_front(row)
	_check(NetSession.frontier_matches(arena, rows), arena.id + " rounded, shuffled snapshot during cooldown")
	var removed = rows.pop_back()
	_check(not NetSession.frontier_matches(arena, rows), arena.id + " missing pad rejected")
	rows.append(rows[0])
	_check(not NetSession.frontier_matches(arena, rows), arena.id + " duplicate pad rejected")
	rows[-1] = removed
	removed.y += 1.0
	_check(not NetSession.frontier_matches(arena, rows), arena.id + " stale elevation rejected")
	removed.y -= 1.0
	removed.kind = "unknown"
	_check(not NetSession.frontier_matches(arena, rows), arena.id + " mismatched loot rejected")

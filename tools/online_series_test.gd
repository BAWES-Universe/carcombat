extends SceneTree
## godot --headless --path . -s tools/online_series_test.gd
const SERIES := preload("res://scripts/net/online_series.gd")
var failures := 0


class Room extends NetSession:
	var result: CarcombatGameMatch
	var seat: CarcombatMatchPlayer

	func game_match():
		return result

	func player(id: int):
		return seat if id == seat.id else null


func _check(ok: bool, description: String) -> void:
	print("PASS " if ok else "FAIL ", description)
	if not ok:
		failures += 1


func _room(mid: int, winner := 0, team := 0) -> CarcombatGameMatch:
	var room := CarcombatGameMatch.new()
	room.id = mid
	room.host = PackedByteArray([1])
	room.mode_id = "royale"
	room.map_id = "wafra"
	room.winner_mp = Option.some(winner) if winner else Option.none()
	room.winner_team = Option.some(team) if team else Option.none()
	room.state = CarcombatTypes.MatchState.Results
	return room


func _seat(room: int, seat: int, driver: int, kills := 1) -> CarcombatMatchPlayer:
	var p := CarcombatMatchPlayer.new()
	p.match_id = room
	p.identity = PackedByteArray([driver])
	p.id = seat
	p.name = "RACER"
	p.kills = kills
	p.team = driver % 2 + 1
	p.car_variant = "balanced"
	return p


func _initialize() -> void:
	var card := SERIES.new()
	var one := _room(11, 102)
	var seats := [_seat(11, 101, 1), _seat(11, 102, 2, 4)]
	var mine: PackedByteArray = seats[0].identity
	var rival: PackedByteArray = seats[1].identity
	one.state = CarcombatTypes.MatchState.Live
	card.record(one, seats)
	one.state = CarcombatTypes.MatchState.Results
	card.record(one, [seats[0], _seat(42, 102, 2)])
	_check(card.rounds == 0, "no points from a live or incomplete match")
	card.record(one, seats)
	one.state = CarcombatTypes.MatchState.Finished
	card.record(one, seats)
	_check(card.rounds == 1 and card.wins_for(rival) == 1 and card.wins_for(mine) == 0,
		"same names don't merge, replayed Results / Finished doesn't double count")
	_check(card.continues(mine, rival) and not card.continues(mine, PackedByteArray([3]))
		and not card.continues(rival, mine), "same host and signed-in driver to continue a card")
	var renamed := _seat(12, 105, 2, 2)
	renamed.name = "NEW NAME"
	renamed.car_variant = "toxic_pearl"
	card.record(_room(12), [renamed, _seat(12, 106, 1)])
	var rows := card.standings(mine)
	_check(rows[0].name == "NEW NAME" and rows[0].wins == 1 and rows[0].played == 2 and rows[0].kos == 6,
		"rename, changed roster order and draw preserve identity and KO total")
	_check(rows[1].mine and not rows[0].won, "draw has no false winner")
	_check(rows[0].face == "toxic" and rows[1].face == "hero", "Diwaniya shows the latest drivers, including Pearl")
	var foreign := _room(13, 110)
	foreign.host = PackedByteArray([3])
	card.record(foreign, [_seat(13, 110, 1), _seat(13, 111, 2)])
	_check(card.rounds == 2, "another host cannot inherit a scorecard")
	card.record(_room(14, 115), [_seat(14, 115, 2), _seat(14, 116, 1)])
	card.record(_room(15, 119), [_seat(15, 119, 2), _seat(15, 120, 1)])
	_check(card.complete and card.wins_for(rival) == 3, "third win closes the set")
	_check(card.history.size() == 3 and card.history[0].draw and card.history[2].result == "RACER",
		"recent finishes keep the last three server results")
	var team := SERIES.new()
	var match_team := _room(16, 0, 2)
	match_team.mode_id = "team_deathmatch"
	team.record(match_team, [_seat(16, 122, 1), _seat(16, 123, 2), _seat(16, 124, 3)])
	_check(team.wins_for(mine) == 1 and team.wins_for(PackedByteArray([3])) == 1 and team.wins_for(rival) == 0,
		"credit the actual winning drivers in team matches")
	var bots := SERIES.new()
	var rival_driver := _seat(17, 127, 3)
	rival_driver.identity = NetSession.rival_identity(4)
	rival_driver.car_variant = "armor"
	bots.record(_room(17, 127), [rival_driver, _seat(17, 126, 1)])
	_check(bots.standings(mine)[0].face == "police", "AI Bader on the armor chassis keeps his real portrait")
	var rematch := Room.new()
	rematch.result = _room(18, 129)
	rematch.seat = _seat(18, 129, 1)
	rematch.mp_id = rematch.seat.id
	rematch.identity = mine
	rematch.seat.car_variant = "police_night"
	_check(rematch.rematch_options().online.car == "police_night", "rematch preserves the exact finish token")
	rematch.joined_live = true
	rematch.seat.car_variant = "balanced"
	_check(not rematch.rematch_options().online.has("car"), "live substitutes return to their own Garage on rematch")
	rematch.free()
	var full := SERIES.new()
	var fleet := []
	for i in 32:
		fleet.append(_seat(17, i + 151, i + 1))
	full.record(_room(17, 151), fleet)
	for mode in ["royale", "duos"]:
		_check(full.venues(mode) == [MapRegistry.get_def("wafra"), MapRegistry.get_def("jal")],
			"rotate a full field without dropping any seats in " + mode)
	_check(card.venues("royale").has(MapRegistry.get_def("corniche")), "small parties can rotate")
	var guest := NetSession.new()
	guest.rematch_after = 11
	guest.rematch_host = one.host
	guest.mode_id = "royale"
	_check(guest._follows_host(_room(18)) and not guest._follows_host(one) and not guest._follows_host(match_team)
		and not guest._follows_host(foreign), "rematch needs the same host and mode in a newer room")
	guest.free()
	var migrated := SERIES.new()
	migrated.record(one, seats)
	var next := _room(20, 104)
	next.host = rival
	var same_team := [_seat(20, 104, 2), _seat(20, 105, 3)]
	migrated.migrate_lead(mine, next, same_team)
	migrated.record(next, same_team)
	_check(migrated.wins_for(rival) == 2 and migrated.rounds == 2,
		"server host migration in a joined room preserves the series")
	var ai := _seat(21, 109, 4)
	ai.identity = NetSession.rival_identity(0)
	var fake := _room(21, 109)
	fake.host = ai.identity
	migrated.migrate_lead(rival, fake, [ai, _seat(21, 108, 2)])
	_check(migrated.continues(rival, rival), "AI cannot take over the host's series")
	print("ONLINE_SERIES_DONE failures=", failures)
	quit(failures)

extends RefCounted

## A scorecard for a chain of explicit rematches. This lives in RAM and never
## awards XP, modifies server state or reads a friend's client-side profile.
## Players joining later start their own card with the first round they saw.
const INVITED := preload("res://scripts/game/challengers.gd")
const TARGET := 3
const BRIEF := preload("res://scripts/ui/arena_brief.gd")
var rounds := 0
var field := 0
var history := []
var complete := false
var _drivers := {}
var _host := PackedByteArray()
var _last_id := 0


## The identity is stable across room codes, car changes and seat swaps.
## Score the server's winner, including draws and team wins, never the cached
## HUD rank. A Results -> Finished transition or reconnect counts only once.
func record(room: CarcombatGameMatch, players: Array) -> void:
	if not room or room.id <= _last_id or complete or room.host.is_empty():
		return
	if room.state not in [CarcombatTypes.MatchState.Results, CarcombatTypes.MatchState.Finished]:
		return
	if not _host.is_empty() and _host != room.host:
		return
	var winner := int(room.winner_mp.unwrap()) if room.winner_mp.is_some() else 0
	var team := int(room.winner_team.unwrap()) if room.winner_team.is_some() else 0
	var roster := {}
	var found := false
	for row in players:
		if row.match_id == room.id and not row.identity.is_empty():
			roster[row.identity.hex_encode()] = row
			found = found or row.id == winner or (team > 0 and row.team == team)
	if roster.size() < 2 or ((winner > 0 or team > 0) and not found):
		return
	_host = room.host
	_last_id = room.id
	field = roster.size()
	rounds += 1
	var victors := PackedStringArray()
	for key in roster:
		var row = roster[key]
		if not _drivers.has(key):
			_drivers[key] = {"number": row.id, "wins": 0, "played": 0, "kos": 0}
		var driver: Dictionary = _drivers[key]
		driver.name = INVITED.name_for(row)
		driver.car = row.car_variant
		var who := INVITED.id(NetSession.bot_number(row))
		driver.face = who if who else NetSession.row_driver(row)
		driver.played += 1
		driver.kos += row.kills
		driver.last = rounds
		driver.won = row.id == winner or (team > 0 and row.team == team)
		if driver.won:
			victors.append(driver.name)
			driver.wins += 1
			complete = complete or driver.wins >= TARGET
	var result := "DRAW"
	if team:
		result = "DUO %02d" % team if room.mode_id == "duos" else "TEAM %d" % team
	elif not victors.is_empty():
		result = victors[0]
	history.append({"round": rounds, "map": room.map_id, "result": result, "draw": not team and not winner})
	if history.size() > TARGET:
		history.pop_front()


## Only a server-confirmed change within a room already joined under the
## previous leader may carry a card over. Unrelated rooms still start fresh.
func migrate_lead(previous: PackedByteArray, room: CarcombatGameMatch, players: Array) -> void:
	if _host.is_empty() or _host != previous or room.id <= _last_id or complete:
		return
	for row in players:
		if row.match_id == room.id and row.identity == room.host and not NetSession.is_bot(row):
			_host = room.host
			return


## A discarded or expired login starts over. Never transfer an old card to a
## different account, even if its display name is identical.
func continues(host: PackedByteArray, me: PackedByteArray) -> bool:
	return rounds == 0 or (_host == host and _drivers.has(me.hex_encode()))


func includes(room_id: int) -> bool:
	return room_id > 0 and _last_id == room_id


func wins_for(id: PackedByteArray) -> int:
	return _drivers.get(id.hex_encode(), {}).get("wins", 0)


func standings(id: PackedByteArray) -> Array:
	var list := []
	for key in _drivers:
		var r: Dictionary = _drivers[key].duplicate()
		r.mine = key == id.hex_encode()
		r.won = r.last == rounds and r.won
		list.append(r)
	list.sort_custom(func(a, b):
		if a.wins != b.wins:
			return a.wins > b.wins
		if a.kos != b.kos:
			return a.kos > b.kos
		return a.number < b.number)
	return list


## Keep the playlist and enough seats for the round's entire field. In
## particular a 17-32 car Wafra rematch can't quietly become a 16-car sprint.
func venues(mode: String) -> Array:
	return MapRegistry.maps_for_mode(mode).filter(func(arena: MapDef):
		return BRIEF.capacity(arena.id, mode) >= field)

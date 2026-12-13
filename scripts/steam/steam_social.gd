extends RefCounted

## Steam owns the party. SpacetimeDB owns every seat, team and clock.
## A lobby is never a source of endpoints, tokens, identities or launch flags.
signal room_requested(code: String, following: bool)
signal notice(message: String)

const RELEASE := preload("res://scripts/release_info.gd")
const FRIENDS := 4
const MAX_PARTY := 8
const TIMEOUT := 15.0
const LOBBY_FRIENDS_ONLY := 1
const OK_RESPONSE := 1

var api
var app := 0
var user := 0
var build_tag := ""
var lobby := 0
var leader := 0
var room := ""        # Joinable public room only
var playing := ""     # Also set during locked phases
var following := ""
var recent := []
var pending := ""
var _last_followed := ""
var _target := 0
var _invitee := 0
var _timeout := 0.0
var _published := {}
var _sent := {}
var _peers := {}
var _played := {}
var _online := false


func start(steam) -> void:
	api = steam
	app = api.getAppID()
	user = api.getSteamID()
	# 480 is shared by unrelated games. Never enter a random Spacewar lobby.
	build_tag = "jh1_" + ("%d/%s/%s" % [app, RELEASE.HOST, RELEASE.DATABASE]).sha256_text().left(12)
	api.join_game_requested.connect(_game_invite)
	api.join_requested.connect(_party_invite)
	api.lobby_created.connect(_created)
	api.lobby_joined.connect(_joined)
	api.lobby_data_update.connect(_data)
	api.lobby_kicked.connect(_kicked)
	api.new_launch_url_parameters.connect(_launch)
	_online = api.loggedOn()
	if app != 480 and _online:
		# Exclude players encountered in unrelated Spacewar titles.
		for player in api.getRecentPlayers().slice(0, 32):
			if player.id != user and player.id > 0:
				recent.append({"name": player.name, "id": player.id})


func _launch() -> void:
	launch(api.getLaunchCommandLine())


func connect_arg(code: String) -> String:
	return "+connect " + build_tag + "_" + code if NetSession.parse_code(code) > 0 else ""


func decode(arg: String) -> String:
	var code := arg.trim_prefix("+connect " + build_tag + "_")
	return code if not code.is_empty() and connect_arg(code) == arg else ""


func launch(command: String) -> bool:
	var arg := command.strip_edges()
	var code := decode(arg)
	if code != "":
		room_requested.emit(code, false)
		return true
	var id := arg.trim_prefix("+connect_lobby ")
	if id.length() in [17, 18] and arg == "+connect_lobby " + str(id.to_int()) and id.to_int() > 0:
		return join_party(id.to_int())
	return false


func _game_invite(_sender: int, command: String) -> void:
	if not launch(command):
		notice.emit("Invite unavailable. Check that your builds match.")


func _party_invite(id: int, _sender: int) -> void:
	join_party(id)


func _begin(action: String, id := 0) -> void:
	pending = action
	_target = id
	_timeout = TIMEOUT


func _finish(message := "") -> void:
	_begin("")
	_invitee = 0
	if message:
		notice.emit(message)


func join_party(id: int) -> bool:
	if not id or lobby == id or pending or not api.loggedOn():
		return false
	_begin("checking", id)
	if not api.requestLobbyData(id):
		_finish("Party unavailable. Ask for a fresh invite.")
		return false
	notice.emit("Checking party…")
	return true


func _data(success: int, id: int, member: int) -> void:
	if id != _target or pending != "checking" or id != member:
		return
	if not success or api.getLobbyData(id, "jh_build") != build_tag:
		_finish("Party closed or running another build.")
		return
	_begin("joining", id)
	api.joinLobby(id)


func create_party(friend := 0) -> void:
	if pending or lobby or not api.loggedOn():
		return
	_invitee = friend
	_begin("creating")
	api.createLobby(LOBBY_FRIENDS_ONLY, MAX_PARTY)
	notice.emit("Starting a party…")


func _created(result: int, id: int) -> void:
	if pending != "creating":
		if result == OK_RESPONSE:
			api.leaveLobby(id)
		return
	if result != OK_RESPONSE or not id or not api.setLobbyData(id, "jh_build", build_tag):
		if id:
			api.leaveLobby(id)
		_finish("Couldn't create a party. Check Steam and try again.")
		return
	var friend := _invitee
	_enter(id)
	if friend:
		invite(friend)


func _joined(id: int, _permissions: int, _locked: bool, response: int) -> void:
	# Creation also delivers LobbyEnter. Ignore that duplicate.
	if id == lobby or pending == "creating":
		return
	if pending != "joining" or _target != id:
		if response == OK_RESPONSE:
			api.leaveLobby(id)
		return
	if response != OK_RESPONSE:
		_finish("Party full or closed. Ask for a new invite.")
	elif api.getLobbyData(id, "jh_build") != build_tag:
		api.leaveLobby(id)
		_finish("This party is running another build.")
	else:
		_enter(id)


func _enter(id: int) -> void:
	if lobby:
		leave_party()
	lobby = id
	leader = api.getLobbyOwner(lobby)
	_finish("Party ready. The leader chooses a match." if leader == user else "Party joined. Following the leader from the menu.")
	_sync_party()


func leave_party() -> void:
	if lobby:
		api.leaveLobby(lobby)
	lobby = 0
	leader = 0
	_last_followed = ""
	following = ""
	_sent.clear()


func _kicked(id: int, _admin: int, _reason: int) -> void:
	if lobby == id:
		leave_party()
		notice.emit("Party disconnected.")


func invite(id: int, direct := false) -> void:
	if not id or not api.loggedOn():
		notice.emit("Reconnect to Steam to invite friends.")
		return
	var sent := false
	if direct and not room:
		notice.emit("This room is closed to new drivers.")
		return
	if lobby and not direct:
		sent = api.inviteUserToLobby(lobby, id)
	elif room:
		sent = api.inviteUserToGame(id, connect_arg(room))
	else:
		create_party(id)
		return
	notice.emit("Invite sent." if sent else "Steam couldn't deliver this invite.")


func overlay(id := 0) -> void:
	if not api.isOverlayEnabled():
		notice.emit("Enable the Steam overlay in Steam settings.")
	elif id:
		api.activateGameOverlayToUser("steamid", id)
	elif lobby:
		api.activateGameOverlayInviteDialog(lobby)
	elif room:
		api.activateGameOverlayInviteDialogConnectString(connect_arg(room))
	else:
		api.activateGameOverlay("Friends")


func members() -> Array:
	var ids := []
	if lobby:
		for i in clampi(api.getNumLobbyMembers(lobby), 0, MAX_PARTY):
			var id: int = api.getLobbyMemberByIndex(lobby, i)
			if id:
				ids.append(id)
	return ids


func _sync_party() -> void:
	if not lobby:
		return
	var owner: int = api.getLobbyOwner(lobby)
	if owner != leader:
		leader = owner
		_last_followed = ""
		_sent.clear()
		following = ""
	if _sent.get("playing") != playing:
		api.setLobbyMemberData(lobby, "jh_here", playing)
		_sent.playing = playing
	if user == leader:
		# Bundle the leader with the code to reject stale data on owner migration.
		if _sent.get("room") != room and api.setLobbyData(lobby, "jh_next", str(user) + "/" + room):
			_sent.room = room
	elif leader:
		var data: String = api.getLobbyData(lobby, "jh_next")
		var code := data.get_slice("/", 1)
		if data != str(leader) + "/" + code or NetSession.parse_code(code) == 0:
			following = ""
		elif following != code:
			following = code
			# Full rooms, countdown and network drops temporarily clear the
			# route. Reopening it must never undo a guest's deliberate leave.
			if code != _last_followed:
				_last_followed = code
				if following != playing:
					room_requested.emit(code, true)
	if playing:
		for id in members():
			if id != user and api.getLobbyMemberData(lobby, id, "jh_here") == playing:
				remember_peer(id)


func remember_peer(id: int) -> void:
	if id == user or not id or _played.get(id) == playing or not playing:
		return
	_played[id] = playing
	api.setPlayedWith(id)
	remember(api.getFriendPersonaName(id), id)


func remember(person: String, id := 0) -> void:
	var key := str(id) if id else person
	if _peers.get(key) == playing or not playing:
		return
	_peers[key] = playing
	var row := {"name": person, "id": id}
	recent.erase(row)
	recent.push_front(row)
	recent.resize(mini(32, recent.size()))


func friends() -> Array:
	# Only requested while the panel is on screen. Steam caches rich presence.
	var list := []
	for i in maxi(0, api.getFriendCount(FRIENDS)):
		var id: int = api.getFriendByIndex(i, FRIENDS)
		var state: int = api.getFriendPersonaState(id)
		var info: Dictionary = api.getFriendGamePlayed(id)
		var here: bool = info.get("id") == app and api.getFriendRichPresence(id, "jh_build") == build_tag
		var status := "Offline" if not state else ("Online" if state == 1 else "Away")
		var code := ""
		var party := 0
		if here:
			status = api.getFriendRichPresence(id, "status")
			code = decode(api.getFriendRichPresence(id, "connect"))
			party = int(info.get("lobby", 0))
			if code == playing and playing != "":
				remember_peer(id)
		elif not info.is_empty():
			status = "In another game"
		list.append({"id": id, "name": api.getFriendPersonaName(id), "status": status,
			"code": code, "party": party, "rank": 0 if here else (1 if state else 2)})
	list.sort_custom(func(a, b): return a.rank < b.rank if a.rank != b.rank else a.name.naturalnocasecmp_to(b.name) < 0)
	return list


## Called once a second, including when the local pause menu is open.
func update(seconds: float, status: String, active: String, joinable: bool, count: int) -> void:
	if pending:
		_timeout -= seconds
		if _timeout <= 0:
			_finish("Steam timed out. Please try again.")
	if playing != active:
		_peers.clear()
		_played.clear()
	playing = active
	room = active if joinable else ""
	if not api.loggedOn():
		if _online:
			leave_party()
			_finish("Steam is offline. Room codes still work.")
			_published.clear()
		_online = false
		return
	_online = true
	_sync_party()
	var group := "party-" + str(lobby) if lobby else room
	var size := members().size() if lobby else count
	var fields := {"jh_build": build_tag, "status": status, "steam_display": "#JH_Status",
		"connect": connect_arg(room) if room else ("+connect_lobby " + str(lobby) if lobby else ""),
		"steam_player_group": group, "steam_player_group_size": str(size) if group else ""}
	for key in fields:
		if _published.get(key) != fields[key] and api.setRichPresence(key, fields[key]):
			_published[key] = fields[key]


func stop() -> void:
	leave_party()
	api.clearRichPresence()

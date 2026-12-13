extends SceneTree
## Deterministic GodotSteam callback and controller fixture. Never connects to Steam.
## Optional rendered evidence: -- --capture=/path/out.jpg

const SOCIAL := preload("res://scripts/steam/steam_social.gd")
const PANEL := preload("res://scripts/steam/steam_friends.gd")
const PARTY := 109775240002234567
var _fails := 0
var _rooms := []
var social = SOCIAL.new()


class Client extends RefCounted:
	signal join_game_requested(user, arg)
	signal join_requested(id, sender)
	signal lobby_created(result, id)
	signal lobby_joined(id, permissions, locked, response)
	signal lobby_data_update(success, id, member)
	signal lobby_kicked(id, admin, reason)
	signal new_launch_url_parameters

	var logged := true
	var fields := {}
	var room_data := {}
	var owner := 1
	var member_data := {}
	var call := []
	var writes := 0
	var profiles := []
	var launch := ""
	var names := ["", "Falcon", "Pearl Diver", "Maha", "Dhow Racer", "Hamad", "Night Shift", "Cloud", "Azraq"]

	func getAppID(): return 480
	func getSteamID(): return 1
	func getLaunchCommandLine(): return launch
	func loggedOn(): return logged
	func setRichPresence(key, value):
		fields[key] = value
		writes += 1
		return true
	func clearRichPresence(): fields.clear()
	func createLobby(kind, cap): call = ["create", kind, cap]
	func requestLobbyData(id):
		call = ["check", id]
		return true
	func leaveLobby(id): call = ["leave", id]
	func joinLobby(id): call = ["join", id]
	func getLobbyOwner(_id): return owner
	func setLobbyData(_id, key, value):
		room_data[key] = value
		return true
	func getLobbyData(_id, key): return room_data.get(key, "")
	func getNumLobbyMembers(_id): return 2
	func getLobbyMemberByIndex(_id, i): return i + 1
	func setLobbyMemberData(_id, _key, value): member_data[1] = value
	func getLobbyMemberData(_id, member, _key): return member_data.get(member, "")
	func inviteUserToLobby(id, friend):
		call = ["invite", id, friend]
		return true
	func inviteUserToGame(friend, arg):
		call = ["match", friend, arg]
		return true
	func getFriendPersonaName(id): return names[id]
	func getFriendCount(_flags): return 7
	func getFriendByIndex(i, _flags): return i + 2
	func getFriendPersonaState(id): return 1 if id < 7 else 0
	func getFriendGamePlayed(id): return {"id": 480, "lobby": 0} if id < 6 else {}
	func getFriendRichPresence(id, key):
		if id == 5:
			return ""
		if key == "status":
			return ["", "", "Fighting in Shuwaikh — 2v2, 3:14 left", "In the garage", "Wafra Frontier — Dust Crown, 9 drivers"][id]
		if key == "connect" and id == 3:
			return ""
		return fields.get(key, "")
	func setPlayedWith(id): profiles.append(id)


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, text: String) -> void:
	print("PASS " if ok else "FAIL ", text)
	if not ok:
		_fails += 1


func _request(code: String, follow: bool) -> void:
	_rooms.append([code, follow])


func _run() -> void:
	UserSettings.ensure_ui_pad_actions()
	var hub := preload("res://scripts/steam/steam_hub.gd").new()
	_check(not hub.connected and hub.social != null, "optional platform bridge loads without Steam")
	hub.free()
	var api := Client.new()
	social.start(api)
	social.room_requested.connect(_request)
	var arg: String = social.connect_arg("000294")
	_check(social.launch(arg) and _rooms == [["000294", false]], "cold exact match invite")
	api.launch = arg
	api.new_launch_url_parameters.emit()
	api.join_game_requested.emit(2, arg)
	_check(_rooms.size() == 3, "running overlay and Steam URL")
	for invalid in ["+connect 123456", arg + " --host=example", arg + "/12", arg.replace("jh1", "jh2"),
			"junk " + arg, "+connect_lobby 0", "+connect_lobby " + str(PARTY) + " --debug", arg.replace("294", "000")]:
		_check(not social.launch(invalid), "reject " + invalid)
	social.update(1, "Online", "000294", true, 2)
	var writes := api.writes
	social.update(1, "Online", "000294", true, 2)
	_check(api.fields.connect == arg and writes == api.writes, "no repeated presence writes")
	social.invite(2)
	_check(api.call == ["match", 2, arg], "one click match invite")
	social.update(1, "Dust Crown", "000294", false, 2)
	_check(api.fields.connect == "", "locked round clears join")
	social.update(1, "Garage", "", false, 0)
	social.invite(2)
	_check(api.call == ["create", 1, 8], "invite starts friends-only party")
	api.lobby_created.emit(1, PARTY)
	api.lobby_joined.emit(PARTY, 0, false, 1)
	_check(api.call == ["invite", PARTY, 2], "one invite after create and duplicate enter")
	social.update(1, "Lobby", "000301", true, 2)
	_check(api.room_data.jh_next == "1/000301", "leader publishes exact room")
	social.invite(3, true)
	_check(api.call == ["match", 3, social.connect_arg("000301")], "party can invite directly to the match")
	api.member_data[2] = "000301"
	social.update(1, "Live", "000301", true, 2)
	social.update(1, "Live", "000301", true, 2)
	_check(api.profiles == [2], "recent party member once per game")
	api.owner = 2
	social.update(1, "Results", "", false, 0)
	_check(not social.following, "ignore stale room after owner change")
	api.room_data.jh_next = "2/000305"
	social.update(1, "Results", "", false, 0)
	social.update(1, "Garage", "", false, 0)
	_check(_rooms.size() == 4 and _rooms.back() == ["000305", true], "party follows rematch once")
	api.room_data.jh_next = "2/"
	social.update(1, "Full", "", false, 0)
	api.room_data.jh_next = "2/000305"
	social.update(1, "Open", "", false, 0)
	_check(_rooms.size() == 4 and social.following == "000305", "temporary lock never drags guest back")
	social.leave_party()
	api.room_data.jh_build = "another game"
	_check(social.launch("+connect_lobby " + str(PARTY)), "cold party link requests metadata")
	api.lobby_data_update.emit(1, PARTY, PARTY)
	_check(api.call[0] == "check" and social.pending == "", "unrelated Spacewar lobby rejected")
	api.room_data.jh_build = social.build_tag
	api.join_requested.emit(PARTY, 2)
	api.lobby_data_update.emit(1, PARTY, PARTY)
	_check(api.call == ["join", PARTY], "warm party invite")
	api.lobby_joined.emit(PARTY, 0, false, 4)
	_check(not social.lobby and not social.pending, "failed join released")
	api.join_game_requested.emit(2, "+connect_lobby " + str(PARTY))
	_check(social.pending == "checking", "warm rich presence party route")
	social.update(16, "Menu", "", false, 0)
	_check(not social.pending, "timeout releases join")
	social.join_party(PARTY)
	api.lobby_data_update.emit(1, PARTY, PARTY)
	api.lobby_joined.emit(PARTY, 0, false, 1)
	_check(social.lobby == PARTY and social.following == "000305", "joined leader's room")
	api.logged = false
	social.update(1, "Offline", "", false, 0)
	_check(not social.lobby and not social.following, "disconnect releases party")
	api.logged = true
	social.update(1, "Garage", "", false, 0)
	api.fields.connect = arg
	var room := CarcombatGameMatch.new()
	room.map_id = "souq"
	room.state = CarcombatTypes.MatchState.Live
	for mode in ["deathmatch", "team_deathmatch", "bounty"]:
		room.mode_id = mode
		_check(NetSession.lobby_error(room, true).is_empty() and not NetSession.lobby_error(room).is_empty(), mode + " only by explicit friend request")
	room.max_players = 2
	var first := {"identity": PackedByteArray([1])}
	var ally := {"identity": NetSession.rival_identity(0), "team": 1}
	var enemy := {"identity": NetSession.rival_identity(1), "team": 2}
	room.mode_id = "team_deathmatch"
	_check(NetSession.accepts_friend(room, [first, ally], true), "co-op invitation can replace an allied bot")
	_check(not NetSession.accepts_friend(room, [first, enemy], true), "co-op opponent is reserved")
	_check(NetSession.accepts_friend(room, [first, enemy], false), "mixed teams can replace either bot")
	_check(not NetSession.accepts_friend(room, [first, first], false), "no space in a human-only grid")
	room.mode_id = "royale"
	room.map_id = "wafra"
	_check(NetSession.lobby_error(room, true) != "", "no late Dust Crown")
	_check(not NetSession.accepts_friend(room, [first, ally], false), "live royale AI seats locked")
	room.state = CarcombatTypes.MatchState.Lobby
	_check(NetSession.accepts_friend(room, [first, ally], false), "royale invites before countdown")

	room.mode_id = "deathmatch"
	for phase in [CarcombatTypes.MatchState.Countdown, CarcombatTypes.MatchState.Results, CarcombatTypes.MatchState.Finished]:
		room.state = phase
		_check(NetSession.lobby_error(room, true) != "", "locked phase %d" % phase)
	_check(NetSession.token_path("cloud", "test", "/steam/1") != NetSession.token_path("cloud", "test", "/steam/2"), "per-account guest tokens")
	var panel := PANEL.new(self)
	root.add_child(panel)
	await process_frame
	_check(root.gui_get_focus_owner().name == &"Tab0" and panel._entries.size() == 7, "panel opens on friends")
	_check(panel._view.has_node("Join2") and not panel._view.has_node("Join5"), "only our friends' matching presence is joinable")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg(a.trim_prefix("--capture="), 0.95)
	_pad(panel, JOY_BUTTON_DPAD_RIGHT)
	_pad(panel, JOY_BUTTON_A)
	_check(panel.tab == 1, "controller can change tabs")
	panel.confirm_switch("000294")
	_pad(panel, JOY_BUTTON_B)
	_check(not panel._switch and not panel.is_queued_for_deletion(), "decline leaves current session untouched")
	_pad(panel, JOY_BUTTON_B)
	_check(panel.is_queued_for_deletion(), "controller dismisses panel")
	social.stop()
	_check(api.fields.is_empty(), "shutdown clears presence")
	print("STEAM_SOCIAL_DONE fails=", _fails)
	quit(_fails)


func _pad(panel, button: int) -> void:
	var event := InputEventJoypadButton.new()
	event.pressed = true
	event.button_index = button
	panel._input(event)


func enter(_code: String) -> void:
	_check(false, "must confirm before switching")

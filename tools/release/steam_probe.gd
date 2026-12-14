extends SceneTree
## Inspect the actual release PCK. Never initialize Steam or change a user's state.

const METHODS := [
	"cancelAuthTicket", "getAuthTicketForWebApi", "steamInit", "steamShutdown", "run_callbacks", "getAppID", "getSteamID", "loggedOn",
	"getLaunchCommandLine", "isRunningOnSteamHardware", "showFloatingGamepadTextInput",
	"isOverlayEnabled", "activateGameOverlayToStore", "activateGameOverlay", "activateGameOverlayToUser",
	"activateGameOverlayInviteDialog", "activateGameOverlayInviteDialogConnectString",
	"getFriendCount", "getFriendByIndex", "getFriendGamePlayed", "getFriendPersonaName",
	"getFriendPersonaState", "getFriendRichPresence", "setRichPresence", "clearRichPresence",
	"getPlayerAvatar", "getRecentPlayers",
	"inviteUserToGame", "inviteUserToLobby", "setPlayedWith",
	"createLobby", "joinLobby", "leaveLobby", "getLobbyOwner", "getNumLobbyMembers",
	"getLobbyMemberByIndex", "getLobbyMemberData", "setLobbyMemberData",
	"getLobbyData", "setLobbyData", "requestLobbyData",
	"requestUserStats", "getStatInt", "setStatInt", "getAchievement", "setAchievement", "storeStats",
	"findLeaderboard", "getLeaderboardName", "getLeaderboardSortMethod",
	"getLeaderboardDisplayType", "uploadLeaderboardScore", "downloadLeaderboardEntries"
]
const EVENTS := [
	"get_ticket_for_web_api", "overlay_toggled", "join_game_requested", "join_requested", "lobby_created", "lobby_joined",
	"lobby_data_update", "lobby_kicked", "new_launch_url_parameters", "avatar_loaded",
	"user_stats_received", "user_stats_stored", "leaderboard_find_result",
	"leaderboard_score_uploaded", "leaderboard_scores_downloaded"
]


func _initialize() -> void:
	var app_id := int(OS.get_cmdline_user_args()[0])
	if ProjectSettings.get_setting("steam/initialization/app_data/app_id", 0) != app_id:
		push_error("Steam app ID does not match this build")
		quit(1)
		return
	var expected := OS.get_cmdline_user_args()[1]
	if ProjectSettings.get_setting("steam/accounts/issuer", null) != ("" if expected == "-" else expected):
		push_error("Account issuer mismatch")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	var demo := args[3] == "demo"
	if OS.has_feature("steam_demo") != demo or int(ProjectSettings.get_setting("steam/parent_app_id", -1)) != int(args[2]) \
			or (demo and ProjectSettings.get_setting("application/config/custom_user_dir_name") != "Junkyard Heat Demo"):
		push_error("Wrong Steam channel, save root or store destination")
		quit(1)
		return
	if not OS.has_feature("steam") or not ProjectSettings.has_setting("autoload/SteamHub"):
		push_error("Missing Steam feature or boot node")
		quit(1)
		return
	for member in ["boot", "account", "hub", "friends", "progress", "social", "cloud", "rush", "diagnostics"]:
		var path: String = "res://scripts/steam/steam_" + member + ".gd"
		var resource := load(path) as Script
		if not resource or not resource.can_instantiate():
			push_error("Missing or invalid packed script: " + path)
			quit(1)
			return
	if not Engine.has_singleton("Steam"):
		push_error("Missing GodotSteam native library")
		quit(1)
		return
	var steam := Engine.get_singleton("Steam")
	for method in METHODS:
		if not steam.has_method(method):
			push_error("Missing Steam method " + method)
			quit(1)
			return
	for event in EVENTS:
		if not steam.has_signal(event):
			push_error("Missing Steam event " + event)
			quit(1)
			return
	for descriptor in steam.get_method_list() + steam.get_signal_list():
		var arity: int = {"cancelAuthTicket": 1, "getAuthTicketForWebApi": 1, "get_ticket_for_web_api": 4}.get(descriptor.name, -1)
		if arity != -1 and descriptor.args.size() != arity:
			push_error("Unexpected ticket API signature for " + str(descriptor.name))
			quit(1)
			return
	print("Steam API loaded for ", app_id, "  ", steam.call("get_godotsteam_version"),
			"  methods=", METHODS.size(), " events=", EVENTS.size())
	quit()

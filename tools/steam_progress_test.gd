extends SceneTree
## Local files + a strict stand-in for GodotSteam. No Steam client or credentials.
const PROGRESS := preload("res://scripts/steam/steam_progress.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
const RUSH := preload("res://scripts/game/rush_records.gd")
const CLOUD := preload("res://scripts/steam/steam_cloud.gd")
var failures := 0
var folder := "user://progress-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]


class FakeSteam:
	extends RefCounted
	signal user_stats_received(game, result, user)
	signal user_stats_stored(game, result)
	signal leaderboard_find_result(handle, found)
	signal leaderboard_score_uploaded(success, handle, data)
	signal leaderboard_scores_downloaded(message, handle, entries)
	var app := 480
	var user := 76561198000000001
	var requested := []
	var stats := {"JH_XP": 50000}
	var earned := {}
	var stores := 0
	var found := []
	var uploads := []
	var reads := []
	var display := 3

	func getAppID(): return app
	func getSteamID(): return user
	func requestUserStats(id): requested.append(id)
	func getStatInt(key): return stats.get(key, 0)
	func setStatInt(key, value):
		stats[key] = value
		return true
	func getAchievement(key): return {"ret": true, "achieved": earned.has(key)}
	func setAchievement(key):
		earned[key] = true
		return true
	func storeStats():
		stores += 1
		return true

	func findLeaderboard(board): found.append(board)
	func getLeaderboardName(handle): return found.back() if handle == 9 else "UNRELATED"
	func getLeaderboardSortMethod(_handle): return 1
	func getLeaderboardDisplayType(_handle): return display
	func uploadLeaderboardScore(score, keep, details, handle):
		uploads.append([score, keep, details.size(), handle])
	func downloadLeaderboardEntries(first, last, mode, handle): reads.append([first, last, mode, handle])
	func getFriendPersonaName(id): return "Buddy %d\n" % id


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _record(id: String, seconds: float) -> bool:
	var count: int = RUSH.COURSES[id].gates.size()
	var splits := PackedFloat32Array()
	for n in count:
		splits.append(seconds * (n + 1) / count)
	return RUSH.save_best(id, seconds, PackedVector3Array([Vector3.ZERO, Vector3.ONE]), splits)


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var legacy := folder.path_join("driver_pass.cfg")
	PASS.save_path = legacy
	PASS._record = null
	RUSH.directory = folder
	var opts := {"night_duel": true, "variant": "hero"}
	var receipt := PASS.settle(1, 3, true, opts, true, {"ms": 12345, "clean": true})
	CarRoster.cycle_finish("hero")
	_check(receipt.saved and CLOUD._valid_book(legacy), "existing career and paint readable")
	_check(_record("shuwaikh", 20.015), "valid legacy ghost")
	_write(folder.path_join("settings.cfg"), "local-only")
	var original := FileAccess.get_file_as_bytes(legacy)
	var game := PROGRESS.new()
	var api := FakeSteam.new()
	game.start(null, folder)
	game.start(api, folder)
	game.after_round()
	game.tick(1)
	_check(not game.active and PASS.save_path == legacy and api.requested.is_empty()
			and api.found.is_empty() and api.stores == 0, "absent SDK and Spacewar stay local")
	api.app = 99999999
	var path := folder.path_join("steam/%d/%d" % [api.app, api.user])
	DirAccess.make_dir_recursive_absolute(path)
	_write(path.path_join("steam_autocloud.vdf"), "marker")
	game.start(api, folder)
	_check(PASS.save_path == path.path_join("driver_pass.cfg") and RUSH.directory == path
			and PASS.value("wins") == 1 and RUSH.best_time("shuwaikh") == 20.015,
			"first login imports valid career and ghost into AppID / SteamID64")
	_check(not FileAccess.file_exists(path.path_join("settings.cfg")) and
			FileAccess.file_exists(PASS.save_path + ".backup"), "local backup, settings stay out")
	_check(api.requested == [api.user], "wait for user stats")
	api.user_stats_received.emit(480, 1, api.user)
	api.user_stats_received.emit(api.app, 1, api.user + 1)
	api.user_stats_received.emit(api.app, 2, api.user)
	_check(api.stores == 0, "reject other app, other user and failed callbacks")
	game.after_round()
	api.user_stats_received.emit(api.app, 1, api.user)
	_check(api.requested.size() == 2 and api.stats.JH_XP == 50000 and api.stats.JH_FINISHES == 1
			and api.stats.JH_WINS == 1 and api.stores == 1, "retry and batch monotonic counters")
	_check(api.earned.size() == 4 and api.earned.has_all(["JH_GRID", "JH_FIRST_WIN", "JH_CLEAN", "JH_NIGHT_SHIFT"]),
			"reconcile across startup, including clean duel")
	api.user_stats_stored.emit(api.app, 2)
	game.after_round()
	api.user_stats_stored.emit(api.app, 1)
	game.after_round()
	_check(api.stores == 2 and api.stats.JH_FINISHES == 1, "retry failed store, no duplicate totals")
	_boards(api, game)
	for driver in CarRoster.ORDER:
		opts.variant = driver
		PASS.settle(1, 3, true, opts, true, {"pearl_run": true})
	for i in 3:
		PASS.settle(1, 3, true, PASS.stage(i, 20, "hero"), true)
	_record("souq", 18.5)
	_record("mutla", 19.5)
	game.after_round()
	_check(api.earned.size() == 9 and api.stats.JH_CUPS == 1 and api.stats.JH_CONTRACTS == 10,
			"Driver Pass contracts, Pearl Run, all wraps, Cup and triple gold")
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://steam/stats.json"))
	_check(manifest.achievements.size() == api.earned.size() and api.earned.has_all(manifest.achievements.keys())
			and api.stats.has_all(manifest.stats.keys()) and manifest.boards == game.boards.BOARDS,
			"partner worksheet matches real IDs")
	var garage := preload("res://scripts/ui/garage_prefs.gd")
	garage.remember(0, "police", "NIGHT")
	garage.remember(1, "police", "PEARL")
	_check(CLOUD._valid_book(PASS.save_path), "two seat finishes use the validated numeric career format")
	CLOUD.checkpoint()
	_write(PASS.save_path, "[career]\nxp=Object(Fake)\n")
	_check(not CLOUD._valid_book(PASS.save_path) and CLOUD.activate(api.app, api.user, folder)
			and PASS.value("finishes") == 10, "damaged cloud file recovered from local backup")
	_check(garage.saved_wire(0) == "police_night" and garage.saved_wire(1) == "police_pearl", "Garage survives backup recovery")
	_check(CLOUD.activate(api.app, api.user + 1, folder) and PASS.value("wins") == 0
			and RUSH.best_time("souq") == 0, "second account cannot inherit the first account's career")
	_check(garage.saved_wire(0).is_empty() and garage.saved_wire(1).is_empty(), "second account starts with no picks")
	_check(CLOUD.activate(api.app, api.user, folder) and PASS.value("wins") == 10
			and original == FileAccess.get_file_as_bytes(legacy), "synced career wins and legacy is unchanged")
	_cleanup(folder)
	print("STEAM_PROGRESS_DONE fails=", failures)
	quit(failures)


func _boards(api, game) -> void:
	var b = game.boards
	b.request("shuwaikh")
	game.tick(1)
	api.leaderboard_find_result.emit(11, 1)
	_check(api.found == ["JH_RUSH_PORT_V1"] and api.uploads.is_empty(), "ignore unrelated handle")
	api.leaderboard_find_result.emit(9, 1)
	_check(api.uploads == [[20015, true, 0, 9]], "PB in milliseconds, keep best, no replay upload")
	api.leaderboard_score_uploaded.emit(true, 11, {})
	_check(api.reads.is_empty(), "no parallel reads while posting")
	api.leaderboard_score_uploaded.emit(true, 9, {})
	_check(api.reads == [[0, 0, 2, 9]], "request only friends")
	var entries := [{"steam_id": api.user, "score": 20015, "global_rank": 97}, {"steam_id": 0}]
	for i in range(7, 0, -1):
		entries.append({"steam_id": i, "score": 19020 + i, "global_rank": i + 2})
	api.leaderboard_scores_downloaded.emit("", 9, entries)
	var rows = b.results.shuwaikh
	_check(rows.size() == 5 and rows[0].rank == 3 and rows[0].name == "Buddy 1" and rows[4].me,
			"ranked, bounded, sanitized friends list always contains the local row if returned")
	b.request("shuwaikh")
	game.tick(1)
	api.leaderboard_find_result.emit(9, 1)
	api.leaderboard_scores_downloaded.emit("", 9, [])
	_check(api.uploads.size() == 1 and b.results.shuwaikh == [], "no duplicate posts on retry")
	b.request("souq")
	game.tick(1)
	game.tick(16)
	_check(b.results.souq == null, "timeout releases queue")
	api.display = 1
	b.request("mutla")
	game.tick(1)
	api.leaderboard_find_result.emit(9, 1)
	_check(b.results.mutla == null and api.reads.size() == 2, "reject wrong board display units")


func _cleanup(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_cleanup(path.path_join(sub))
	for item in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(item))
	DirAccess.remove_absolute(path)

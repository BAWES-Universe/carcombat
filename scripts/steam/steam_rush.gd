extends RefCounted
## GodotSteam binds one outstanding callback per leaderboard operation.
## Serialize all three courses. Verify handle and name before posting to
## a preconfigured board, never auto-create a board in a shared app.
const RUSH := preload("res://scripts/game/rush_records.gd")
const BOARDS := {
	"shuwaikh": "JH_RUSH_PORT_V1", "souq": "JH_RUSH_SOUQ_V1", "mutla": "JH_RUSH_MUTLA_V1"
}
const FRIENDS := 2 # k_ELeaderboardDataRequestFriends
const TIMEOUT := 15.0
enum Step { IDLE, FIND, POST, READ }

var enabled := false
var results := {}
var _steam: Object
var _user := 0
var _jobs := {}
var _submitted := {}
var _current := ""
var _handle := 0
var _score := 0
var _step := Step.IDLE
var _timeout := 0.0
var _uploads: Array[int] = []


func start(steam: Object, user: int) -> void:
	for method in ["findLeaderboard", "getLeaderboardName", "getLeaderboardSortMethod",
			"getLeaderboardDisplayType", "uploadLeaderboardScore", "downloadLeaderboardEntries", "getFriendPersonaName"]:
		if not steam.has_method(method):
			return
	for event in ["leaderboard_find_result", "leaderboard_score_uploaded", "leaderboard_scores_downloaded"]:
		if not steam.has_signal(event):
			return
	_steam = steam
	_user = user
	steam.connect("leaderboard_find_result", _found)
	steam.connect("leaderboard_score_uploaded", _uploaded)
	steam.connect("leaderboard_scores_downloaded", _downloaded)
	enabled = true
	refresh()


func refresh() -> void:
	if not enabled:
		return
	for id in BOARDS:
		var ms := roundi(best_seconds(id) * 1000.0)
		if ms and ms < _submitted.get(id, 2147483647):
			_jobs[id] = _jobs.get(id, false)


static func best_seconds(course: String) -> float:
	var data := RUSH.read(course)
	if data.is_empty():
		return 0
	# Only accept complete, ordered gates with a matching finish clock.
	var previous := 0.0
	for split in data.splits:
		if not is_finite(split) or split <= previous:
			return 0
		previous = split
	return data.time if absf(previous - data.time) < 0.01 else 0.0


func request(course: String) -> void:
	if enabled and BOARDS.has(course):
		results.erase(course)
		_jobs[course] = true


func tick(delta: float) -> void:
	if not enabled:
		return
	if _step != Step.IDLE:
		_timeout -= delta
		if _timeout <= 0:
			_end()
		return
	if _jobs.is_empty():
		return
	_current = _jobs.keys()[0]
	# A visible finish takes priority over other courses on a fresh install.
	for course in _jobs:
		if _jobs[course]:
			_current = course
			break
	_step = Step.FIND
	_timeout = TIMEOUT
	_steam.findLeaderboard(BOARDS[_current])


func _found(handle: int, found: int) -> void:
	if _step != Step.FIND:
		return
	if not found or not handle:
		_end()
		return
	if _steam.getLeaderboardName(handle) != BOARDS[_current]:
		return
	if _steam.getLeaderboardSortMethod(handle) != 1 or _steam.getLeaderboardDisplayType(handle) != 3:
		_end()
		return
	_handle = handle
	_score = roundi(best_seconds(_current) * 1000.0)
	var now := Time.get_ticks_msec()
	while not _uploads.is_empty() and now - _uploads[0] >= 601000:
		_uploads.pop_front()
	# Steam accepts at most ten uploads per ten minutes. Keep best locally
	# even if throttled. Next settlement / startup retries from the save.
	if _score and _score < _submitted.get(_current, 2147483647) and _uploads.size() < 10:
		_uploads.append(now)
		_step = Step.POST
		_timeout = TIMEOUT
		_steam.uploadLeaderboardScore(_score, true, PackedInt32Array(), handle)
	else:
		_fetch()


func _uploaded(success: bool, handle: int, _data: Dictionary) -> void:
	if _step != Step.POST or handle != _handle:
		return
	if success:
		_submitted[_current] = _score
	_fetch()


func _fetch() -> void:
	if _jobs[_current]:
		_step = Step.READ
		_timeout = TIMEOUT
		_steam.downloadLeaderboardEntries(0, 0, FRIENDS, _handle)
	else:
		_end()


func _downloaded(_message: String, handle: int, entries: Array) -> void:
	if _step != Step.READ or handle != _handle:
		return
	var rows := []
	for entry in entries:
		var id := int(entry.get("steam_id", 0))
		var score := int(entry.get("score", 0))
		var rank := int(entry.get("global_rank", 0))
		if id <= 0 or score <= 0 or score > 1000 * RUSH.MAX_TIME or rank <= 0:
			continue
		rows.append({"id": id, "rank": rank, "ms": score, "me": id == _user})
	rows.sort_custom(func(a, b): return a.rank < b.rank)
	var visible := rows.slice(0, 5)
	for row in rows.slice(5):
		if row.me:
			visible[4] = row
			break
	for row in visible:
		var name: String = "YOU" if row.me else _steam.getFriendPersonaName(row.id)
		row.name = name.strip_escapes().strip_edges().left(32)
	results[_current] = visible
	_end()


func _end() -> void:
	if _jobs.get(_current, false) and not results.has(_current):
		results[_current] = null
	_jobs.erase(_current)
	_step = Step.IDLE

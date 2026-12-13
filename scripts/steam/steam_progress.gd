extends RefCounted

## This object lives on SteamHub, across round and menu scene changes.
## Driver Pass is the source of truth. Re-project absolute totals on startup
## and committed results instead of counting duplicate callbacks or replays.
const CLOUD := preload("res://scripts/steam/steam_cloud.gd")
const PASS := preload("res://scripts/game/driver_pass.gd")
const RUSH := preload("res://scripts/game/rush_records.gd")
const BOARDS := preload("res://scripts/steam/steam_rush.gd")
const STATS := {
	"JH_FINISHES": "finishes", "JH_WINS": "wins", "JH_CONTRACTS": "contracts",
	"JH_CUPS": "cups", "JH_XP": "xp"
}

var boards := BOARDS.new()
var active := false
var _steam: Object
var _app := 0
var _user := 0
var _ready := false
var _needs_store := false
var _waiting := 0.0


func start(steam: Object, root := "user://") -> void:
	if active or not steam or not steam.has_method("getAppID") or not steam.has_method("getSteamID"):
		return
	_app = steam.getAppID()
	_user = steam.getSteamID()
	if _app <= 0 or _app == 480 or _user <= 0:
		return
	if not CLOUD.activate(_app, _user, root):
		push_warning("Steam profile unavailable. Keeping local play without publishing progression.")
		return
	active = true
	boards.start(steam, _user)
	for method in ["requestUserStats", "getStatInt", "setStatInt", "getAchievement", "setAchievement", "storeStats"]:
		if not steam.has_method(method):
			return
	if not steam.has_signal("user_stats_received") or not steam.has_signal("user_stats_stored"):
		return
	_steam = steam
	_steam.connect("user_stats_received", _received)
	_steam.connect("user_stats_stored", _stored)
	_request()


func _request() -> void:
	_waiting = 30.0
	_steam.requestUserStats(_user)


func _received(game: int, result: int, user: int) -> void:
	if game != _app or user != _user:
		return
	_waiting = 0.0
	_ready = result == 1
	if _ready:
		_publish()


func _stored(game: int, result: int) -> void:
	if game == _app:
		# StoreStats can fail asynchronously. Steam's memory may already
		# contain these totals, so retry the store on the next settlement.
		_needs_store = result != 1


func tick(delta: float) -> void:
	if active:
		_waiting = maxf(0, _waiting - delta)
		boards.tick(delta)


func after_round() -> void:
	if not active:
		return
	CLOUD.checkpoint()
	boards.refresh()
	if _ready:
		_publish()
	elif _steam and _waiting <= 0:
		_request()


func _publish() -> void:
	for key in STATS:
		var target := PASS.value(STATS[key])
		# Never lower a Steam total after restoring an older local save.
		if target > _steam.getStatInt(key) and _steam.setStatInt(key, target):
			_needs_store = true
	for key in _earned():
		var status: Dictionary = _steam.getAchievement(key)
		if status.get("ret", false) and not status.get("achieved", false) and _steam.setAchievement(key):
			_needs_store = true
	if _needs_store:
		_needs_store = false
		if not _steam.storeStats():
			_needs_store = true


func _earned() -> Array:
	var clean := false
	var wraps := 0
	for driver in CarRoster.ORDER:
		clean = clean or PASS.record(driver, "clean") > 0
		wraps += int(PASS.has_wrap(driver))
	var golds := 0
	for course in RUSH.COURSES:
		golds += int(RUSH.medal(course, BOARDS.best_seconds(course)) == 3)
	var goals := {
		"JH_GRID": PASS.value("finishes") > 0,
		"JH_FIRST_WIN": PASS.value("wins") > 0,
		"JH_NIGHT_SHIFT": wraps > 0,
		"JH_CLEAN": clean,
		"JH_THE_SIX": wraps == CarRoster.ORDER.size(),
		"JH_FINAL_CALL": PASS.value("cups") > 0,
		"JH_PEARL_RUN": PASS.value("pearl_run") > 0,
		"JH_CONTRACTOR": PASS.value("contracts") >= 10,
		"JH_TRIPLE_GOLD": golds == RUSH.COURSES.size()
	}
	var unlocked := []
	for key in goals:
		if goals[key]:
			unlocked.append(key)
	return unlocked

extends RefCounted

## Local, fixed-schema support reports. Never persist raw logs, launch arguments,
## controller names, Steam IDs, network endpoints, save data or machine names.
const DIR := "user://support"
const MARKER := DIR + "/session.json"
const LAST := DIR + "/interrupted.json"
const REPORT := DIR + "/Junkyard-Heat.txt"
const MODES := ["deathmatch", "team_deathmatch", "night_duel", "bounty", "clash", "royale", "duos", "heatball", "rush", "online", "menu"]
const MAPS := ["junkyard", "canyon", "souq", "desal", "shuwaikh", "mutla", "safat", "furnace", "corniche", "flare_field", "wafra", "jal"]
const SYSTEMS := ["Windows", "Linux", "macOS", "Android", "iOS"]
const RENDERERS := ["forward_plus", "mobile", "gl_compatibility"]
const VENDORS := ["NVIDIA", "Intel", "AMD", "Apple", "Mesa", "Qualcomm", "ARM"]
const INTERVAL_SECONDS := 30.0
# Only recognized source names can appear in a report. File paths, function
# names, log messages and backtraces may contain player-provided strings.
const SOURCES := [
	"main.gd", "steam_hub.gd", "steam_social.gd", "steam_progress.gd",
	"steam_rush.gd", "steam_cloud.gd", "steam_diagnostics.gd", "net_session.gd",
	"online_mode.gd", "game_mode.gd", "settings_menu.gd", "support_panel.gd",
	"user_settings.gd", "front_end.gd", "combat_hud.gd", "car.gd", "combatant.gd"
]

static var interrupted := false
static var _steam := false
static var _deck := false
static var _active := false
static var _counter: Counts
static var _timer: SceneTreeTimer


# Logger callbacks can run on a worker thread. Keep only aggregate counts.
class Counts extends Logger:
	var _guard := Mutex.new()
	var _values := Vector3i.ZERO
	var _source := ""
	var _source_line := 0

	func _log_error(_function: String, file: String, line: int, _code: String,
			_rationale: String, _notify: bool, kind: int, _trace: Array[ScriptBacktrace]) -> void:
		_guard.lock()
		match kind:
			ERROR_TYPE_ERROR: _values.x += 1
			ERROR_TYPE_SCRIPT:
				_values.y += 1
				if _source.is_empty() and file.begins_with("res://") and file.get_file() in SOURCES:
					_source = file.get_file()
					_source_line = line
			ERROR_TYPE_SHADER: _values.z += 1
		_guard.unlock()

	func read() -> Dictionary:
		_guard.lock()
		var current := {"engine_errors": _values.x, "script_errors": _values.y,
			"shader_errors": _values.z, "source": _source, "line": _source_line}
		_guard.unlock()
		return current


static func start() -> void:
	if _active or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR)) != OK:
		return
	var previous := _read(MARKER)
	var pid := _number(previous, "pid", 2147483647)
	if pid > 0 and pid != OS.get_process_id() and OS.is_process_running(pid):
		return  # A second local client must leave the first client's marker alone.
	interrupted = FileAccess.file_exists(MARKER)
	if interrupted:
		# The file may be truncated or modified. Strip unknown fields before
		# saving or presenting it. A forced stop can look like a crash.
		_write(LAST, JSON.stringify(_clean(previous)))
	_counter = Counts.new()
	OS.add_logger(_counter)
	_active = true
	_checkpoint()
	var tree := Engine.get_main_loop() as SceneTree
	tree.scene_changed.connect(_checkpoint)
	_schedule()


static func platform(connected: bool, deck: bool) -> void:
	_steam = connected
	_deck = deck
	if _active:
		_checkpoint()


static func finish() -> void:
	if not _active:
		return
	_active = false
	OS.remove_logger(_counter)
	_counter = null
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.scene_changed.is_connected(_checkpoint):
		tree.scene_changed.disconnect(_checkpoint)
	if _timer and _timer.timeout.is_connected(_periodic):
		_timer.timeout.disconnect(_periodic)
	_timer = null
	if FileAccess.file_exists(MARKER):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MARKER))


static func _schedule() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	_timer = tree.create_timer(INTERVAL_SECONDS, true, false, true)
	_timer.timeout.connect(_periodic, CONNECT_ONE_SHOT)


static func _periodic() -> void:
	if _active:
		_checkpoint()
		_schedule()


static func _checkpoint() -> void:
	var data := snapshot()
	data.pid = OS.get_process_id()  # Local ownership only. Excluded from exports.
	_write(MARKER, JSON.stringify(data))


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() > 4096:
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	return parsed if parsed is Dictionary else {}


static func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if not file:
		return false
	file.store_string(text)
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok and DirAccess.rename_absolute(ProjectSettings.globalize_path(path + ".tmp"),
		ProjectSettings.globalize_path(path)) == OK


static func snapshot() -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var dim := tree.root.size
	var mode := "menu"
	var map := ""
	var game := tree.current_scene.get_node_or_null("Game") if tree.current_scene else null
	if game and game.has_method("mode_id") and game.get("state") != MatchState.LOBBY:
		mode = game.mode_id()
		if game.get("map"):
			map = game.map.id
	var data := {
		"version": ProjectSettings.get_setting("application/config/version", ""),
		"engine": Engine.get_version_info().string.get_slice("-", 0).get_slice(".stable", 0),
		"os": OS.get_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"width": dim.x, "height": dim.y, "preset": UserSettings.quality,
		"fps": Engine.get_frames_per_second(), "limit": Engine.max_fps,
		"pads": Input.get_connected_joypads().size(), "steam": _steam, "deck": _deck,
		"mode": mode, "map": map
	}
	if _counter:
		data.merge(_counter.read())
	return _clean(data)


static func _number(data: Dictionary, key: String, maximum := 999999) -> int:
	var n = data.get(key)
	if (n is int or n is float) and n >= 0 and n <= maximum:
		return int(n)
	return 0


static func _version(value) -> String:
	if value is String and value.length() <= 24 and value.count(".") in [1, 2, 3]:
		for part in value.split("."):
			if not part.is_valid_int() or part.length() > 5:
				return "unknown"
		return value
	return "unknown"


static func _clean(data: Dictionary) -> Dictionary:
	var result := {}
	for key in ["engine_errors", "script_errors", "shader_errors", "line", "fps", "limit", "width", "height", "pads"]:
		result[key] = _number(data, key)
	for key in ["steam", "deck"]:
		result[key] = data.get(key) is bool and data[key]
	for key in ["version", "engine"]:
		result[key] = _version(data.get(key))
	var names := {"os": SYSTEMS, "renderer": RENDERERS, "vendor": VENDORS,
		"mode": MODES, "map": MAPS, "preset": UserSettings.QUALITIES, "source": SOURCES}
	for key in names:
		var value = data.get(key)
		result[key] = value if value is String and value in names[key] else "unknown"
	return result


static func has_previous() -> bool:
	return FileAccess.file_exists(LAST)


static func report(previous := false) -> String:
	var data := _clean(_read(LAST)) if previous else snapshot()
	return "\n".join([
		"Junkyard Heat  %s    /    Godot %s" % [data.version, data.engine],
		"Last interrupted session" if previous else "Current session",
		"%s    /    %s    /    %s" % [data.os, data.vendor, data.renderer],
		"%d × %d    /    %s" % [data.width, data.height, data.preset],
		"%d FPS    /    Cap %s" % [data.fps, str(data.limit) if data.limit else "off"],
		"Main menu" if data.mode == "menu" else "%s    /    %s" % [data.mode, data.map],
		"Steam %s    /    Deck %s    /    Pads %d" % ["active" if data.steam else "offline", "yes" if data.deck else "no", data.pads],
		"Errors    Engine %d    Script %d    Shader %d" % [data.engine_errors, data.script_errors, data.shader_errors],
		"First known script error    %s  /  line %d" % [data.source, data.line] if data.source != "unknown" else ""
	]).strip_edges()


static func save_report(text: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR)) != OK:
		return false
	return _write(REPORT, text + "\n")

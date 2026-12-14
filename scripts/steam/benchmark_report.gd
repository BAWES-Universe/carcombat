extends RefCounted
## Frame intervals at the process boundary, in microseconds. Include cap, V-sync
## and stalls. Physics delta is clamped by the engine and cannot measure these.
const DIAG := preload("res://scripts/steam/steam_diagnostics.gd")
const FILE := DIAG.DIR + "/Junkyard-Heat-benchmark.txt"
const HITCH_US := 50000
var rows: Array[Dictionary] = []
var setup := ""
var hardware := ""
var software := false
var canvas := ""
var errors := 0
var _initial_errors := 0


func start() -> void:
	var data := DIAG.snapshot()
	var adapter := RenderingServer.get_video_adapter_name()
	software = software_renderer(adapter)
	var hz := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
	var screen := "%d × %d" % [data.width, data.height]
	if hz > 0:
		screen += "   %.1f Hz" % hz
	var sync := DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED
	setup = "%s   /   %s   /   Plants %s   /   Terrain %s   /   Cap %s   /   Sync %s" % [
		screen, PostFX.quality().capitalize(), PostFX.foliage(),
		"light" if PostFX.light_terrain() else "full",
		str(Engine.max_fps) if Engine.max_fps else "off", "on" if sync else "off"]
	hardware = "JH %s   /   Godot %s   /   %s   /   %s   /   %s" % [
		data.version, data.engine, data.os, data.renderer, adapter_label(adapter, data.vendor)]
	if data.steam:
		hardware += "   /   Steam Deck" if data.deck else "   /   Steam"
	_initial_errors = _errors(data)


static func software_renderer(adapter: String) -> bool:
	var lower := adapter.to_lower()
	for name in ["llvmpipe", "lavapipe", "swiftshader", "basic render", "softpipe", "software rasterizer", "warp"]:
		if name in lower:
			return true
	return false


## An adapter string can contain arbitrary driver text. Extract only known
## product names for a report. Supply other models manually when sharing.
static func adapter_label(adapter: String, vendor: String) -> String:
	if software_renderer(adapter):
		return "Software renderer"
	var family := RegEx.new()
	family.compile("(?i)\\b(?:(?:GTX|RTX|RX|GT|Quadro|Arc|Iris Xe|Iris Plus|UHD Graphics|HD Graphics|Radeon) ?[AB]?\\d{3,4}[MX]?(?: (?:Super|Ti|XT|XTX|GRE))?|Steam Deck|AMD Custom GPU \\d{3,5}|AMD (?:VanGogh|Custom APU)|Apple M[1-9](?: Pro| Max| Ultra)?)\\b")
	var match_model := family.search(adapter)
	return vendor + " " + match_model.get_string(0) if match_model else vendor


static func _errors(data: Dictionary) -> int:
	return data.engine_errors + data.script_errors + data.shader_errors


func finish() -> void:
	# The initial viewport texture can still be the 320 × 180 placeholder
	# before the first rendered frame. A resize invalidates the whole run.
	var tree := Engine.get_main_loop() as SceneTree
	var size := tree.root.get_texture().get_size()
	canvas = "Canvas %d × %d   /   %s" % [size.x, size.y, "Fixed cameras" if UserSettings.reduced_motion else "Moving cameras"]
	errors = maxi(0, _errors(DIAG.snapshot()) - _initial_errors)


static func _percentile(sorted: PackedInt64Array, percent: float) -> float:
	return sorted[ceili(sorted.size() * percent) - 1] / 1000.0


func add(section: String, elapsed: PackedInt64Array, startup_ms: int) -> void:
	var total := 0
	var hitches := 0
	for interval in elapsed:
		total += interval
		if interval > HITCH_US:
			hitches += 1
	elapsed.sort()
	rows.append({
		"section": section,
		"ms": startup_ms,
		"frames": elapsed.size(),
		"seconds": total / 1000000.0,
		"fps": elapsed.size() * 1000000.0 / total,
		"p50": _percentile(elapsed, .50),
		"p95": _percentile(elapsed, .95),
		"p99": _percentile(elapsed, .99),
		"worst": elapsed[-1] / 1000.0,
		"hitches": hitches
	})


func guidance() -> String:
	if errors:
		return "Errors recorded. Check Display + Support and repeat the run."
	if software:
		return "Software rendering detected. Check graphics drivers before judging frame rates."
	for row in rows:
		if row.frames < 30 or row.p95 > 39.0:
			return "Try Performance or lower foliage, then compare the slowest stretch."
	return "Lower frame times are better. Compare at the same resolution, cap and sync."


func text() -> String:
	var lines := PackedStringArray([
		"JUNKYARD HEAT   /   PERFORMANCE RUN 01", hardware, setup, canvas,
		"Scene | Frames | Time s | FPS | Median ms | P95 ms | P99 ms | Worst ms | >50 ms | First frame ms"
	])
	for r in rows:
		lines.append("%s | %d | %.2f | %.1f | %.1f | %.1f | %.1f | %.1f | %d | %s" % [
			r.section, r.frames, r.seconds, r.fps, r.p50, r.p95, r.p99, r.worst, r.hitches,
			str(r.ms) if r.ms else "-"])
	lines.append("Gameplay frame intervals include waiting for V-sync or a frame cap. First frame includes scene setup.")
	lines.append("Four camera paths and a local AI match. Warm-up excluded. Reported new errors %d." % errors)
	return "\n".join(lines) + "\n"


func save() -> bool:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIAG.DIR)) != OK:
		return false
	return DIAG._write(FILE, text())

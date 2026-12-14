extends CanvasLayer

## A repeatable build-to-build route, plus a representative (not deterministic)
## seeded bot brawl. The sampling loop does no GPU readback, logging or I/O.
## One world at a time so a laptop never has to hold two frontier maps.
const REPORT := preload("res://scripts/steam/benchmark_report.gd")
const DESIGN := Vector2(1280, 720)
const WARMUP_US := 1200000
const STAGES := [
	# Eyes and targets are offsets from the same survey points as frontier_photos.
	["WAFRA  /  ORCHARD", "wafra", 4, Vector3(-547, 4, -96), Vector3(-511, 5, -11), 56],
	["WAFRA  /  CROPS", "wafra", 4, Vector3(676, 8, 388), Vector3(618, 4, 340), 55],
	["JAL  /  ESCARPMENT", "jal", 4, Vector3(-891, 9, -863), Vector3(-864, -13, -952), 60],
	["JAL  /  CANYON", "jal", 4, Vector3(745, 5, -60), Vector3(680, -15, -88), 59],
	["SAFAT  /  8 CARS", "safat", 12]
]
enum Phase { LOADING, FIRST, WARMING, SAMPLING, RESULTS }

class Survey extends Node3D:
	var game_options := {"weather": "clear"}

var _report := REPORT.new()
var _page := Control.new()
var _notice := ""
var _world: Node3D
var _camera: Camera3D
var _eye := Vector3.ZERO
var _aim := Vector3.ZERO
var _step := -1
var _phase := Phase.LOADING
var _delay := 0
var _start := 0
var _last := 0
var _progress := 0.0
var _first_ms := 0
var _samples := PackedInt64Array()
var _interrupted := false
var _leaving := false


func _ready() -> void:
	layer = 90
	add_child(_page)
	_page.size = DESIGN
	_page.draw.connect(_draw_page)
	_layout()
	get_viewport().size_changed.connect(_resized)
	get_window().focus_exited.connect(_interrupt)
	_report.start()
	_next()


func _layout() -> void:
	var size := get_viewport().get_visible_rect().size
	var ratio := minf(size.x / DESIGN.x, size.y / DESIGN.y)
	_page.scale = Vector2.ONE * ratio
	_page.position = (size - DESIGN * ratio) * 0.5


func _resized() -> void:
	_layout()
	_interrupt()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _back() -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().change_scene_to_file("res://main.tscn")


func _next() -> void:
	_step += 1
	if _step == STAGES.size():
		_finish()
		return
	if _world and STAGES[_step - 1][1] != STAGES[_step][1]:
		_world.queue_free()
		_world = null
		_camera = null
	_delay = 2  # Display the loading card and free the prior world first.
	_first_ms = 0
	_progress = 0.0
	_samples.clear()
	_phase = Phase.LOADING
	_page.queue_redraw()


func _load_stage() -> void:
	var row: Array = STAGES[_step]
	var id: String = row[1]
	_start = Time.get_ticks_usec()
	if id == "safat":
		var arena = (load("res://main.tscn") as PackedScene).instantiate()
		arena.game_options = {
			"mode": "deathmatch", "map": id, "bots": 7, "seed": 965, "countdown": 0.0, "kill_target": 99,
			"player_autopilot": true, "autostart": true, "career": false, "hitstop": false
		}
		_world = arena
		add_child(arena)
		arena.get_node("MatchMenu").set_process_input(false)
	else:
		if _world == null:
			_world = Survey.new()
			add_child(_world)
			var lighting := MapRegistry.build_environment(MapRegistry.get_def(id), _world)
			MapRegistry.load_map(id, _world)
			_camera = Camera3D.new()
			_camera.far = 1100 if PostFX.quality() == "performance" else 1700
			_world.add_child(_camera)
			PostFX.apply(lighting.environment, _camera)
			var air := AudioStreamPlayer.new()
			air.stream = AudioDirector.load_stream(id + "_wind", true)
			air.bus = "SFX"
			air.volume_db = -15.0
			_world.add_child(air)
			air.play()
		var land = load("res://scripts/world/" + id + "_land.gd")
		_eye = row[3]
		_aim = row[4]
		_eye.y += land.height(_eye.x, _eye.z)
		_aim.y += land.height(_aim.x, _aim.z)
		_camera.fov = row[5]
		_position_camera()
	_phase = Phase.FIRST
	_page.queue_redraw()


func _position_camera() -> void:
	var side := (_aim - _eye).cross(Vector3.UP).normalized()
	var slide := 0.0 if UserSettings.reduced_motion else 5.0 * (_progress - .5)
	_camera.look_at_from_position(_eye + side * slide, _aim, Vector3.UP)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	match _phase:
		Phase.LOADING:
			_delay -= 1
			if _delay <= 0:
				_load_stage()
		Phase.FIRST:
			if _step == 0 or STAGES[_step - 1][1] != STAGES[_step][1]:
				_first_ms = roundi((now - _start) / 1000.0)
			_start = now
			_phase = Phase.WARMING
		Phase.WARMING:
			if now - _start >= WARMUP_US:
				_start = now
				_last = now
				_phase = Phase.SAMPLING
		Phase.SAMPLING:
			_samples.append(maxi(1, now - _last))
			_last = now
			_progress = minf(1.0, (now - _start) / (1000000.0 * STAGES[_step][2]))
			if _progress >= 1.0:
				_report.add(STAGES[_step][0], _samples, _first_ms)
				_next()
				return
			if _camera:
				_position_camera()
			_page.queue_redraw()


func _interrupt() -> void:
	if _phase != Phase.RESULTS:
		_interrupted = true
		_finish()


func _finish() -> void:
	if _world:
		_world.queue_free()
		_world = null
	_phase = Phase.RESULTS
	set_process(false)
	_report.finish()
	var back := _button("BACK TO TITLE", 54, _back)
	var retry := _button("RUN AGAIN", 291, _retry)
	if _interrupted:
		retry.grab_focus()
	else:
		_button("COPY", 528, _copy)
		_button("SAVE FILE", 765, _save)
		_button("OPEN FOLDER", 1002, _folder)
		back.grab_focus()
	_page.queue_redraw()


func _retry() -> void:
	if not _leaving:
		_leaving = true
		get_tree().change_scene_to_node(get_script().new())


func _copy() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(_report.text())
		_notice = "Copied. Share this report only if you want to."
	else:
		_notice = "Clipboard unavailable. Choose Save File."
	_page.queue_redraw()


func _save() -> void:
	_notice = "Saved Junkyard-Heat-benchmark.txt in Support." if _report.save() else "Save failed. Check free space or use Copy."
	_page.queue_redraw()


func _folder() -> void:
	if not FileAccess.file_exists(REPORT.FILE):
		_notice = "Choose Save File first."
	elif OS.shell_show_in_file_manager(ProjectSettings.globalize_path(REPORT.FILE)) != OK:
		_notice = "Open the support folder in the game’s local data."
	_page.queue_redraw()


func _button(text: String, x: int, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.position = Vector2(x, 606)
	button.size = Vector2(222, 62)
	button.add_theme_font_override("font", HudIcons.display_font())
	button.add_theme_font_size_override("font_size", 27)
	UITheme.style_button(button)
	button.pressed.connect(action)
	_page.add_child(button)
	return button


func _draw_page() -> void:
	if _phase == Phase.RESULTS:
		_results()
		return
	var nameplate: String = STAGES[_step][0]
	var cancel := UITheme.pad_label("B") if UITheme.using_pad() else "ESC"
	if _phase == Phase.LOADING:
		UITheme.backdrop(_page)
		UITheme.heading(_page, "PERFORMANCE RUN", "AT YOUR CURRENT SETTINGS")
		UITheme.type(_page, Vector2(52, 368), nameplate, 64, UITheme.IVORY, true)
		UITheme.type(_page, Vector2(52, 416), "Loading    /    %d of %d" % [_step + 1, STAGES.size()], 25, UITheme.ICE)
		return
	UITheme.plate(_page, Rect2(389, 622, 502, 72), Color("071421ee"))
	UITheme.type(_page, Vector2(407, 653), nameplate, 26, UITheme.IVORY, true)
	UITheme.type(_page, Vector2(755, 652), cancel + "   CANCEL", 18, UITheme.SOFT)
	var fill := (_step + _progress) / STAGES.size()
	_page.draw_rect(Rect2(407, 670, 462, 6), Color("394555"))
	_page.draw_rect(Rect2(407, 670, 462 * fill, 6), UITheme.HOT)


func _results() -> void:
	UITheme.backdrop(_page)
	UITheme.heading(_page, "PERFORMANCE RUN", "STAYS ON THIS DEVICE")
	if _interrupted:
		UITheme.type(_page, Vector2(52, 306), "RUN INTERRUPTED", 48, UITheme.GOLD, true)
		UITheme.type(_page, Vector2(52, 368), "Keep the game in focus at one resolution. No partial results saved.", 24, UITheme.IVORY)
		return
	UITheme.type(_page, Vector2(54, 125), _report.hardware, 20, UITheme.IVORY)
	UITheme.type(_page, Vector2(54, 154), _report.setup, 20, UITheme.SOFT)
	var x := [69, 377, 520, 637, 754, 871, 990, 1094]
	var titles := ["SECTION", "AVG FPS", "P50", "P95", "P99", "WORST", ">50", "LOAD"]
	for col in x.size():
		UITheme.type(_page, Vector2(x[col], 211), titles[col], 21, UITheme.ICE, true)
	for i in _report.rows.size():
		var y := 227 + i * 49
		var row: Dictionary = _report.rows[i]
		UITheme.plate(_page, Rect2(54, y, 1170, 45), Color("1c3042") if i % 2 == 0 else Color("132438"), 6)
		var labels := [row.section, "%.1f" % row.fps, "%.1f" % row.p50, "%.1f" % row.p95,
			"%.1f" % row.p99, "%.1f" % row.worst, str(row.hitches), str(row.ms) if row.ms else "—"]
		for col in x.size():
			var tint := UITheme.GOLD if col == 1 else UITheme.IVORY
			UITheme.type(_page, Vector2(x[col], y + 31), labels[col], 24, tint, col == 0)
	UITheme.type(_page, Vector2(54, 505), "Times in ms. P95 covers 95% of frames. >50 counts hitches. Load includes the first frame.", 20, UITheme.SOFT)
	UITheme.type(_page, Vector2(54, 552), _report.guidance(), 23, UITheme.ICE)
	UITheme.type(_page, Vector2(54, 697), _notice, 18, UITheme.GOLD)

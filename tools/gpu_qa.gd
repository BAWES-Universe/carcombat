extends SceneTree
# GPU QA harness — one script, every renderer, no dependencies.
#
# Real-hardware run (Windows, Forward+ is the project default):
#   godot.exe --path . --resolution 1920x1080 -s tools/gpu_qa.gd -- --state=fight --seconds=45 --tag=fwd1080
#   godot.exe --path . --resolution 1920x1080 -s tools/gpu_qa.gd -- --state=fight --seconds=45 --tag=fwd1080-noextras --no-forward-extras
#   godot.exe --path . --resolution 1920x1080 --rendering-driver opengl3 -s tools/gpu_qa.gd -- --state=fight --seconds=45 --tag=compat1080
#   godot.exe --path . --resolution 1920x1080 -s tools/gpu_qa.gd -- --state=menu --tag=fwd1080-menu
#   godot.exe --path . --resolution 1920x1080 -s tools/gpu_qa.gd -- --state=results --tag=fwd1080-results
#
# Clip: add --write-movie qa.avi --fixed-fps 30 to the fight run (deterministic frames, real time
# does not matter). Convert with: ffmpeg -i qa.avi -c:v libx264 -pix_fmt yuv420p qa.mp4
#
# Writes: qa/<tag>_start.png, qa/<tag>_mid.png, qa/<tag>_explosion.png, qa/<tag>_end.png, qa/<tag>.json
# Prints one JSON line (QA_RESULT {...}) plus a human summary, so a shell can parse it.

const WARMUP := 3.0          ## shader compile + first-frame spikes must not count
const OUT_DIR := "res://qa"

var _scene = null
var _game = null
var _elapsed := 0.0
var _sampling := false
var _done := false
var _tag := "qa"
var _state := "fight"
var _seconds := 45.0
var _times: Array[float] = []
var _draws: Array[float] = []
var _prims: Array[float] = []
var _proc_ms: Array[float] = []
var _phys_ms: Array[float] = []
var _fps_marks := 0
var _shot_start := false
var _shot_mid := false
var _shot_end := false
var _shot_explosion := false
var _deaths := 0
var _peak_nodes := 0
var _vram_peak := 0.0
var _explode_delay := -1.0
var _cap_size := Vector2i.ZERO
var _results_at := -1.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--state="):
			_state = a.substr(8)
		elif a.begins_with("--seconds="):
			_seconds = float(a.substr(10))
		elif a.begins_with("--res="):
			# The window is the viewport for a SceneTree script: size it here, not with --resolution.
			var wh := a.substr(6).split("x")
			if wh.size() == 2:
				DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_scene = (load("res://main.tscn") as PackedScene).instantiate()
	var opts := {"bots": 5, "countdown": 0.0, "hitstop": true, "round_time": 999.0}
	if _state == "menu":
		opts["menu"] = true
		opts["autostart"] = false
	else:
		opts["autostart"] = true
		if _state == "results":
			opts["kill_target"] = 2     # end the round fast so the results card can be captured
		else:
			opts["kill_target"] = 99
			opts["player_autopilot"] = true
	_scene.game_options = opts
	root.add_child(_scene)
	print("QA_START tag=", _tag, " state=", _state, " renderer=",
		RenderingServer.get_current_rendering_method(), " driver=", RenderingServer.get_video_adapter_name(),
		" window=", root.get_visible_rect().size)


func _process(delta: float) -> bool:
	_elapsed += delta
	if _game == null:
		_game = _scene.get_node_or_null("Game")
		if _game == null:
			return false
		# Capture the fireball of a kill that happened *near the camera*: the player's own death
		# launches the wreck out of frame, which produced an empty "explosion" screenshot.
		for c in _game.combatants:
			c.died.connect(_on_death)
	if not _shot_start and _elapsed > WARMUP * 0.5:
		_shot_start = true
		_capture("start")
	if not _sampling and _elapsed >= WARMUP:
		_sampling = true
	if _sampling and not _done:
		_sample(delta)
	if not _shot_mid and _sampling and _elapsed >= WARMUP + _seconds * 0.5:
		_shot_mid = true
		_capture("mid")
	if not _shot_explosion and _explode_delay > 0.0 and _elapsed >= _explode_delay:
		_shot_explosion = true
		_capture("explosion")
	if _state == "menu" and _elapsed > WARMUP + 2.0:
		_report()
		return true
	if _state == "results" and _game.state == 3 and _results_at < 0.0:
		_results_at = _elapsed + 0.8   # the results card animates in after ENDED
	if _state == "results" and _results_at > 0.0 and _elapsed >= _results_at and not _shot_end:
		_shot_end = true
		_capture("end")
		_report()
		return true
	if _sampling and _elapsed >= WARMUP + _seconds:
		_capture("end")
		_report()
		return true
	return false


func _on_death(victim, _killer, _weapon) -> void:
	_deaths += 1
	if _shot_explosion or _explode_delay > 0.0 or _elapsed < WARMUP + 0.5:
		return
	var cam = _game.cam
	if cam == null:
		return
	if cam.global_position.distance_to(victim.car.global_position) < 70.0:
		_explode_delay = _elapsed + 0.12


func _sample(delta: float) -> void:
	_times.append(delta * 1000.0)
	_draws.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	_prims.append(float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	_proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_peak_nodes = maxi(_peak_nodes, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	_vram_peak = maxf(_vram_peak, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)


func _capture(what: String) -> void:
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("QA_FAIL no image - dummy renderer")
		return
	# Report the size we actually captured: the root window rect can lag the viewport resize.
	_cap_size = Vector2i(img.get_width(), img.get_height())
	var path := "%s/%s_%s.png" % [OUT_DIR, _tag, what]
	img.save_png(path)
	print("QA_SHOT ", path, " ", img.get_width(), "x", img.get_height())


func _report() -> void:
	if _done:
		return
	_done = true
	if _times.is_empty():
		print("QA_FAIL no samples")
		quit(2)
		return
	var sorted := _times.duplicate()
	sorted.sort()
	var n := sorted.size()
	var sum := 0.0
	for t in sorted:
		sum += t
	var avg_ms := sum / float(n)
	var p99: float = sorted[mini(int(float(n) * 0.99), n - 1)]
	var p50: float = sorted[int(float(n) * 0.5)]
	var worst: float = sorted[n - 1]
	var best: float = sorted[0]
	var dsum := 0.0
	var pmax := 0.0
	var prsum := 0.0
	for i in n:
		dsum += _draws[i]
		pmax = maxf(pmax, _prims[i])
		prsum += _prims[i]
	var res := _cap_size if _cap_size != Vector2i.ZERO else Vector2i(root.get_visible_rect().size)
	var out := {
		"tag": _tag,
		"state": _state,
		"renderer": RenderingServer.get_current_rendering_method(),
		"adapter": RenderingServer.get_video_adapter_name(),
		"resolution": "%dx%d" % [res.x, res.y],
		"seconds": _seconds,
		"samples": n,
		"fps_avg": snappedf(1000.0 / avg_ms, 0.1),
		"fps_1pct_low": snappedf(1000.0 / p99, 0.1),
		"fps_median": snappedf(1000.0 / p50, 0.1),
		"frame_ms_avg": snappedf(avg_ms, 2),
		"frame_ms_p99": snappedf(p99, 2),
		"frame_ms_worst": snappedf(worst, 2),
		"frame_ms_best": snappedf(best, 2),
		"draw_calls_avg": snappedf(dsum / float(n), 1),
		"primitives_avg": snappedf(prsum / float(n), 0),
		"primitives_peak": pmax,
		"process_ms_avg": snappedf(_avg(_proc_ms), 2),
		"physics_ms_avg": snappedf(_avg(_phys_ms), 2),
		"node_count_peak": _peak_nodes,
		"vram_mb": snappedf(_vram_peak, 1),
		"kills_seen": _deaths,
		"bots": 5,
	}
	var json := JSON.stringify(out)
	print("QA_RESULT ", json)
	var f := FileAccess.open("%s/%s.json" % [OUT_DIR, _tag], FileAccess.WRITE)
	if f:
		f.store_string(json + "\n")
		f.close()
	print("QA_DONE fps_avg=", out.fps_avg, " fps_1pct_low=", out.fps_1pct_low,
		" frame_ms=", out.frame_ms_avg, "/p99 ", out.frame_ms_p99,
		" draws=", out.draw_calls_avg, " res=", out.resolution,
		" renderer=", out.renderer, " adapter=", out.adapter)
	quit(0)


func _avg(a: Array[float]) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for v in a:
		s += v
	return s / float(a.size())

extends CanvasLayer
class_name FpsOverlay

## Player-facing FPS / frame-time overlay (#28). Default OFF; F3 toggles it
## in-game and the SETTINGS menu has the same switch — both flip
## UserSettings.show_fps and persist it, so the choice survives a restart.
## Distinct from the F1 dev panel (dev_overlay.gd), which stays as-is.
##
## Shows current FPS, smoothed frame time, the worst frame in the last
## ~2 s (the stutter number), and a rolling frame-time graph with 16.7 ms
## (60 fps) and 33.3 ms (30 fps) guide lines. process_mode is ALWAYS so it
## keeps reporting the real render rate while the tree is paused.

const HISTORY := 120          ## frames kept for the graph / worst-frame
const PANEL := Vector2(268, 118)
const MARGIN := 18.0

var _panel: Control
var _big: Font
var _font: Font
var _frames: Array[float] = []   ## recent frame times, ms, oldest first
var _smooth_ms := 0.0


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_big = HudIcons.display_font()
	_font = ThemeDB.fallback_font
	if not UserSettings._loaded:
		UserSettings.load_settings()
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_panel.size = PANEL
	_place()
	get_viewport().size_changed.connect(_place)
	_panel.draw.connect(_draw_panel)
	add_child(_panel)
	_panel.visible = UserSettings.show_fps


## Top right, under the #55 minimap: the top-left corner is the HUD's kill feed.
func _place() -> void:
	var vp := get_viewport().get_visible_rect().size
	_panel.position = Vector2(vp.x - PANEL.x - MARGIN - 70.0, vp.y * 0.22)   # the stats line runs ~70 px past PANEL


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_F3:
		toggle()
		get_viewport().set_input_as_handled()


## Flip the setting, persist it, show/hide immediately. The settings menu
## switch writes the same UserSettings flag; _process picks that up live.
func toggle() -> void:
	UserSettings.show_fps = not UserSettings.show_fps
	UserSettings.save_settings()
	_panel.visible = UserSettings.show_fps
	_frames.clear()
	_smooth_ms = 0.0


func is_showing() -> bool:
	return _panel.visible


func _process(delta: float) -> void:
	# Live-sync with the settings-menu switch (same flag, no signal plumbing).
	if _panel.visible != UserSettings.show_fps:
		_panel.visible = UserSettings.show_fps
		_frames.clear()
		_smooth_ms = 0.0
	if not _panel.visible or delta <= 0.0:
		return
	var ms := delta * 1000.0
	_frames.append(ms)
	if _frames.size() > HISTORY:
		_frames.pop_front()
	_smooth_ms = ms if _smooth_ms <= 0.0 else lerpf(_smooth_ms, ms, 0.08)
	_panel.queue_redraw()


func worst_ms() -> float:
	var w := 0.0
	for ms in _frames:
		w = maxf(w, ms)
	return w


static func fps_color(fps: float) -> Color:
	if fps >= 55.0:
		return Color(0.55, 0.95, 0.45)
	if fps >= 28.0:
		return Color(1.0, 0.8, 0.3)
	return HudIcons.HOT


func _draw_panel() -> void:
	# From the smoothed frame time, not Engine.get_frames_per_second():
	# the two disagree wildly under software rendering / hitches.
	var fps := 1000.0 / _smooth_ms if _smooth_ms > 0.0 else 0.0
	HudIcons.torn_rect(_panel, Rect2(Vector2.ZERO, PANEL), Color(HudIcons.INK, 0.78), 7, 3.0, 10.0)
	HudIcons.text(_panel, _big, Vector2(16, 46), "%d" % int(round(fps)), 44,
		fps_color(fps), HORIZONTAL_ALIGNMENT_LEFT, -1, 6)
	HudIcons.text(_panel, _font, Vector2(104, 30), "FPS", 20,
		Color(HudIcons.BONE, 0.75), HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	HudIcons.text(_panel, _font, Vector2(104, 54),
		"%.1f ms · worst %.0f" % [_smooth_ms, worst_ms()], 18,
		HudIcons.BONE, HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	_draw_graph(Rect2(14, 64, PANEL.x - 28, 42))


## Frame-time bars, newest on the right. Scale: graph top = 50 ms, so the
## 16.7 / 33.3 guide lines sit at 1/3 and 2/3 height. Bars over 33.3 ms
## (below 30 fps) turn hot orange.
func _draw_graph(rect: Rect2) -> void:
	_panel.draw_rect(rect, Color(0, 0, 0, 0.45))
	for guide_ms in [16.7, 33.3]:
		var y: float = rect.position.y + rect.size.y * (1.0 - guide_ms / 50.0)
		_panel.draw_line(Vector2(rect.position.x, y),
			Vector2(rect.position.x + rect.size.x, y), Color(1, 1, 1, 0.22), 1.0)
	if _frames.is_empty():
		return
	var bw := rect.size.x / float(HISTORY)
	for i in _frames.size():
		var ms: float = _frames[i]
		var h := rect.size.y * clampf(ms / 50.0, 0.02, 1.0)
		var x := rect.position.x + rect.size.x - float(_frames.size() - i) * bw
		var col := HudIcons.HOT if ms > 33.3 else Color(HudIcons.BONE, 0.85)
		_panel.draw_rect(Rect2(x, rect.position.y + rect.size.y - h, maxf(bw - 0.5, 0.5), h), col)

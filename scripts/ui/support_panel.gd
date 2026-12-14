extends Control

## Secondary Settings sheet. The preview is frozen until the user refreshes or
## changes a setting, so Copy and Save always export exactly what was reviewed.
signal closed

const DIAG := preload("res://scripts/steam/steam_diagnostics.gd")
var scene_root: Node
var _previous := false
var _limit: Button
var _sync: Button
var _run: Button
var _history: Button
var _preview: Label
var _status: Label


func _ready() -> void:
	_label("DISPLAY + SUPPORT", 146, 24, 60, UITheme.IVORY, true)
	_label("FRAME PACING", 90, 146, 34, UITheme.ICE, true)
	_limit = _button("", 90, 202, 344, _cycle_limit)
	_sync = _button("", 450, 202, 260, _toggle_sync)
	_label("Try 40 FPS at 80 Hz or 45 FPS at 90 Hz.", 90, 279, 24)
	_label("QUICK SETUP", 90, 329, 34, UITheme.ICE, true)
	var comfort := _button("REDUCE MOTION + VIBRATION", 90, 383, 620, _comfort)
	comfort.accessibility_description = "Reduce camera motion, mute rumble and turn on driver captions."
	_label("Less camera motion, rumble off, driver captions on.", 90, 452, 22)
	var safe := _button("SAFE DISPLAY", 90, 492, 620, _safe_display)
	safe.accessibility_description = "Windowed mode, performance preset, 60 FPS and V-sync."
	_label("Windowed, Performance, 60 FPS and V-sync.", 90, 561, 22)
	_run = _button("RUN BENCHMARK", 90, 624, 620, _benchmark)
	_run.accessibility_description = "Test the current graphics settings on two frontiers and in an AI match."
	_run.disabled = not _in_title()
	var hint := "About 40 seconds. No progress or settings changes." if not _run.disabled else "Available from the title screen."
	_label(hint, 90, 693, 22)

	_label("SUPPORT REPORT", 818, 146, 34, UITheme.ICE, true)
	_label("Review before sharing. Nothing is sent automatically.", 818, 204, 22)
	_preview = _label("", 842, 266, 24, UITheme.IVORY)
	_preview.add_theme_constant_override("line_spacing", 4)
	_history = _button("", 818, 595, 438, _toggle_history)
	_button("REFRESH", 1272, 595, 235, _refresh)
	_button("COPY", 818, 681, 202, _copy)
	_button("SAVE FILE", 1036, 681, 223, _save)
	_button("OPEN FOLDER", 1275, 681, 232, _folder)
	_button("BACK", 86, 806, 236, closed.emit)
	_status = _label("", 369, 822, 23, UITheme.GOLD)


func open() -> void:
	show()
	_previous = DIAG.interrupted and DIAG.has_previous()
	_history.disabled = not DIAG.has_previous()
	_refresh()
	if _previous:
		_status.text = "Last session ended unexpectedly. Try Safe Display if the problem repeats."
		_history.grab_focus()
	else:
		_limit.grab_focus()


func _draw() -> void:
	UITheme.fade(self, Rect2(0, 0, 1600, 900), Color("192531"), Color("060a12"), false)
	UITheme.slashes(self, Vector2(80, 45), 43, 3, UITheme.HOT)
	for i in 22:
		var p := Vector2(1040 + i * 32, 0)
		draw_line(p, p + Vector2(-56, 117), Color(UITheme.ICE, 0.07), 15, true)
	for y in [122, 781]:
		draw_rect(Rect2(66, y, 1468, 1), Color(UITheme.IVORY, 0.24))
	draw_rect(Rect2(760, 154, 1, 588), Color(UITheme.IVORY, 0.16))
	UITheme.plate(self, Rect2(818, 250, 689, 320), UITheme.INK, 14)
	draw_rect(Rect2(818, 250, 4, 320), UITheme.GOLD if _previous else UITheme.ICE)


func _label(text: String, x: int, y: int, px: int, color := UITheme.SOFT, wide := false) -> Label:
	var label := Label.new()
	label.text = text
	label.position = Vector2(x, y)
	label.add_theme_font_override("font", HudIcons.display_font() if wide else ThemeDB.fallback_font)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	add_child(label)
	return label


func _button(text: String, x: int, y: int, width: int, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.position = Vector2(x, y)
	button.size = Vector2(width, 62)
	button.add_theme_font_override("font", HudIcons.display_font())
	button.add_theme_font_size_override("font_size", 26)
	UITheme.style_button(button)
	button.pressed.connect(action)
	add_child(button)
	return button


func _refresh() -> void:
	var limit := str(UserSettings.frame_limit) if UserSettings.frame_limit else "OFF"
	_limit.text = "FPS LIMIT   /   " + limit
	_sync.text = "V-SYNC   /   " + ("ON" if UserSettings.vsync else "OFF")
	_history.text = "SHOW CURRENT SESSION" if _previous else "SHOW INTERRUPTED SESSION"
	if _history.disabled:
		_history.text = "NO INTERRUPTED SESSION"
	_preview.text = DIAG.report(_previous)
	_status.text = ""
	if "--safe-display" in OS.get_cmdline_user_args():
		_status.text = "Safe launch is active. Remove the launch options to use your settings."
	if UserSettings.save_error != OK:
		_status.text = "Settings could not be saved. Check storage and permissions."
	queue_redraw()


func _cycle_limit() -> void:
	var limits := UserSettings.FPS_LIMITS
	UserSettings.frame_limit = limits[(limits.find(UserSettings.frame_limit) + 1) % limits.size()]
	UserSettings.apply_pacing()
	UserSettings.save_settings()
	_refresh()


func _toggle_sync() -> void:
	UserSettings.vsync = not UserSettings.vsync
	UserSettings.apply_pacing()
	UserSettings.save_settings()
	_refresh()


func _comfort() -> void:
	UserSettings.reduced_motion = true
	UserSettings.rumble = 0.0
	UserSettings.driver_captions = true
	for device in Input.get_connected_joypads():
		Input.stop_joy_vibration(device)
	UserSettings.save_settings()
	_refresh()
	if UserSettings.save_error == OK:
		_status.text = "Comfort settings applied. Adjust each option separately in Settings."


func _safe_display() -> void:
	UserSettings.quality = "performance"
	UserSettings.fullscreen = false
	UserSettings.vsync = true
	UserSettings.frame_limit = 60
	UserSettings.save_settings()
	UserSettings.apply_graphics(scene_root)
	UserSettings.apply_window()
	_refresh()
	if UserSettings.save_error == OK:
		_status.text = "Safe Display applied. Arena detail changes start next match."


func _toggle_history() -> void:
	_previous = not _previous
	_refresh()


func _copy() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(_preview.text)
		_status.text = "Copied to clipboard. Paste into a support request."
	else:
		_status.text = "Clipboard unavailable. Use Save File instead."


func _save() -> void:
	if DIAG.save_report(_preview.text):
		_status.text = "Saved Junkyard-Heat.txt on this device. Select Open Folder to find it."
	else:
		_status.text = "Could not save the report. Check storage or use Copy."


func _folder() -> void:
	if not FileAccess.file_exists(DIAG.REPORT):
		_status.text = "Choose Save File to create your report first."
	elif OS.shell_show_in_file_manager(ProjectSettings.globalize_path(DIAG.REPORT)) != OK:
		_status.text = "Open the support folder in the game’s user data directory."


func _in_title() -> bool:
	return scene_root != null and scene_root == get_tree().current_scene and scene_root.has_node("TitleScreen")


func _benchmark() -> void:
	# Never abandon an active match or carry a network connection into a test.
	if _in_title():
		get_tree().change_scene_to_node(preload("res://scripts/ui/benchmark.gd").new())

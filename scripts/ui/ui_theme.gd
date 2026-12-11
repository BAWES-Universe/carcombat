extends RefCounted
class_name UITheme

## Game-wide UI look: Kenney Future (CC0) everywhere plus dark, orange-edged panels and bars.
## Applied once to the root Window from main.gd, so every HUD (hud.gd, combat_hud.gd, menus)
## inherits it without touching their logic. Per-label colour/size overrides still win.

const FONT := "res://assets/fonts/kenney_future.ttf"
const FONT_NARROW := "res://assets/fonts/kenney_future_narrow.ttf"


static func build() -> Theme:
	var t := Theme.new()
	if ResourceLoader.exists(FONT):
		var f: FontFile = load(FONT)
		t.default_font = f
		t.default_font_size = 18
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.05, 0.04, 0.035, 0.72)
	panel.border_color = Color(1.0, 0.55, 0.12, 0.85)
	panel.set_border_width_all(0)
	panel.border_width_left = 3
	panel.set_corner_radius_all(2)
	panel.set_content_margin_all(10)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("panel", "PanelContainer", panel)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	bg.border_color = Color(1.0, 0.8, 0.55, 0.35)
	bg.set_border_width_all(1)
	bg.skew = Vector2(-0.3, 0.0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.52, 0.12)
	fill.skew = Vector2(-0.3, 0.0)
	t.set_stylebox("background", "ProgressBar", bg)
	t.set_stylebox("fill", "ProgressBar", fill)
	t.set_color("font_color", "Label", Color(1.0, 0.96, 0.88))
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.65))
	t.set_constant("shadow_offset_x", "Label", 2)
	t.set_constant("shadow_offset_y", "Label", 2)
	t.set_constant("outline_size", "Label", 0)
	var btn := StyleBoxFlat.new()
	btn.bg_color = Color(0.08, 0.07, 0.06, 0.85)
	btn.border_color = Color(1.0, 0.55, 0.12)
	btn.set_border_width_all(2)
	btn.set_content_margin_all(12)
	var btn_h: StyleBoxFlat = btn.duplicate()
	btn_h.bg_color = Color(0.85, 0.38, 0.06, 0.95)
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_h)
	t.set_stylebox("focus", "Button", btn_h)
	return t


static func apply(win: Window) -> void:
	var t := build()
	win.theme = t
	if t.default_font:
		# Labels under CanvasLayers resolve fonts through the default theme, so set it there too.
		ThemeDB.fallback_font = t.default_font
		ThemeDB.fallback_font_size = 18
		var d := ThemeDB.get_default_theme()
		if d:
			d.default_font = t.default_font

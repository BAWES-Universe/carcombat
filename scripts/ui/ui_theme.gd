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


# Shared screen-print palette. Layout units follow the 1280 x 720 reference canvas.
const INK := Color("090f18")
const IVORY := Color("fff3de")
const HOT := Color("ff6322")
const GOLD := Color("ffca51")
const ICE := Color("6ceaff")
const SOFT := Color("afbecc")


## Clipped leading and trailing corners echo the cuts in the title stencil.
static func plate(ci: CanvasItem, r: Rect2, tint: Color, cut := 11.0) -> void:
	var p := r.position
	var end := r.end
	var a := minf(cut, minf(r.size.x, r.size.y) * 0.42)
	ci.draw_colored_polygon(PackedVector2Array([
		p + Vector2(a, 0), Vector2(end.x, p.y), end - Vector2(0, a),
		end - Vector2(a, 0), Vector2(p.x, end.y), p + Vector2(0, a)
	]), tint)


static func fade(ci: CanvasItem, r: Rect2, a: Color, b: Color, horizontal := true) -> void:
	ci.draw_polygon(PackedVector2Array([
		r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)
	]), PackedColorArray([a, b, b, a] if horizontal else [a, a, b, b]))


static func slashes(ci: CanvasItem, at: Vector2, h: float, count: int, tint: Color) -> void:
	for i in count:
		var p := at + Vector2(i * h * 0.51, 0)
		ci.draw_line(p, p + Vector2(-0.43, 1) * h, tint, 0.25 * h, true)


static func type(ci: CanvasItem, pos: Vector2, msg: String, px: int, col: Color, wide := false) -> void:
	var f := HudIcons.display_font() if wide else ThemeDB.fallback_font
	ci.draw_string(f, pos, msg, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)


static func heading(ci: CanvasItem, title: String, detail: String) -> void:
	slashes(ci, Vector2(65, 34), 34, 3, HOT)
	type(ci, Vector2(120, 68), title, 49, IVORY, true)
	var f := ThemeDB.fallback_font
	var w := f.get_string_size(detail, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	type(ci, Vector2(1224 - w, 58), detail, 16, SOFT)
	ci.draw_rect(Rect2(50, 88, 1178, 1), Color(IVORY, 0.24))


## Dark metallic background with a band of fine diagonal louvres.
static func backdrop(ci: Control) -> void:
	fade(ci, Rect2(Vector2.ZERO, ci.size), Color("192531"), Color("060a12"), false)
	for i in 52:
		var p := Vector2(730 + i * 16, 0)
		ci.draw_line(p, p + Vector2(-320, 720), Color(ICE, 0.026), 6, true)
	fade(ci, Rect2(0, 300, 1280, 420), Color(INK, 0), Color("080d16"), false)


static func prompt(ci: CanvasItem, p: Vector2, key: String, label: String, color := IVORY) -> void:
	var w := ThemeDB.fallback_font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 20
	plate(ci, Rect2(p.x, p.y - 14, w, 28), color, 5)
	type(ci, p + Vector2(10, 5), key, 13, INK)
	type(ci, p + Vector2(w + 11, 5), label, 15, color)


static func style_button(button: Button) -> void:
	var idle := StyleBoxFlat.new()
	idle.bg_color = Color("26323f")
	idle.set_content_margin_all(9)
	idle.border_color = SOFT
	idle.border_width_bottom = 1
	var active: StyleBoxFlat = idle.duplicate()
	active.bg_color = GOLD
	active.border_color = HOT
	active.border_width_bottom = 3
	button.add_theme_stylebox_override("normal", idle)
	button.add_theme_color_override("font_color", IVORY)
	for state in ["hover", "focus", "pressed"]:
		button.add_theme_stylebox_override(state, active)
		button.add_theme_color_override("font_" + state + "_color", INK)
	button.mouse_entered.connect(button.grab_focus)

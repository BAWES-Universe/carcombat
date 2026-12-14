extends RefCounted
## One high resolution print per driver. Tiny HUD and subtitle slots use a
## separately composed crop in normalized coordinates, not a shrunken torso.
const INVITED := preload("res://scripts/game/challengers.gd")
const D := preload("res://scripts/ui/ui_theme.gd")
const CROPS := {
	"hero": Rect2(0.308, 0.006, 0.43, 0.43),
	"raider": Rect2(0.365, 0.0, 0.432, 0.432),
	"scrap": Rect2(0.253, 0.018, 0.465, 0.465),
	"desert": Rect2(0.241, 0.0, 0.43, 0.43),
	"police": Rect2(0.207, 0.0, 0.525, 0.525),
	"toxic": Rect2(0.206, 0.055, 0.46, 0.46),
}
static var field_cast := OS.has_feature("steam_field_cast")
static var _prints := {}


static func print_for(id: String) -> Texture2D:
	if not _prints.has(id):
		var folder := "challengers" if INVITED.guest(id) else "drivers"
		var path := "res://assets/%s/%s.png" % [folder, id]
		if not ResourceLoader.exists(path):
			return null
		_prints[id] = load(path)
	return _prints[id]


static func badge(ci: CanvasItem, id: String, box: Rect2) -> void:
	var art := print_for(id)
	if not art:
		var driver := CarRoster.info(id)
		D.plate(ci, box, driver.accent.darkened(0.7))
		HudIcons.draw_emblem(ci, driver.emblem, box.get_center(), box.size.x * 0.36, driver.accent)
		return
	var ink: Color = INVITED.info(id).accent
	var crop: Rect2 = Rect2(0.075, 0.025, 0.85, 0.85) if field_cast or id not in CROPS else CROPS[id]
	D.fade(ci, box, D.INK, ink.darkened(0.44))
	ci.draw_texture_rect_region(art, box, Rect2(crop.position * art.get_size(), crop.size * art.get_size()))
	ci.draw_rect(Rect2(box.position.x, box.end.y - 2, box.size.x, 2), ink)


## The bust settles on its waist. Each performance has its own secondary
## motion and attachment points, all in normalized print coordinates.
static func figure(ci: CanvasItem, id: String, box: Rect2, age: float) -> void:
	var art := print_for(id)
	if not art:
		var driver := CarRoster.info(id)
		D.plate(ci, box, driver.accent.darkened(0.7))
		HudIcons.draw_emblem(ci, driver.emblem, box.get_center(), box.size.x * 0.36, driver.accent)
		return
	var moving := not UserSettings.reduced_motion
	var t := maxf(0.0, age) if moving else 1.0
	if moving:
		var arrive := pow(1.0 - clampf(t / 0.28, 0.0, 1.0), 3)
		var drift := Vector2(0, sin(t * 2.5) * 0.004)
		match id:
			"hero":
				drift += Vector2(-0.01, 0.06) * arrive
			"raider":
				drift.x = 0.16 * arrive + sin(t * 2.5) * 0.009
			"scrap":
				drift.y = -0.048 * arrive + sin(t * 1.5) * 0.003
			"desert":
				drift.x = -0.1 * arrive - sin(t * 1.3) * 0.006
			"police":
				var laugh := maxf(0.0, cos(t * 2.2))
				drift.y += 0.009 * laugh * sin(t * 21.0) + 0.03 * arrive
			"toxic":
				drift.y = 0.035 * arrive + sin(t * 1.8) * 0.003
		box.position.x += box.size.x * drift.x
		var rise := box.size.y * drift.y
		box = box.grow_individual(rise * 0.5, rise, rise * 0.5, 0.0)
	var shadow := box
	shadow.position.x -= box.size.x * 0.013
	ci.draw_texture_rect(art, shadow, false, Color(0, 0, 0, 0.65))
	ci.draw_texture_rect(art, box, false)
	if moving and box.size.y >= 205 and not field_cast:
		_motion(ci, id, box, t)


static func _motion(ci: CanvasItem, id: String, box: Rect2, t: float) -> void:
	var s := box.size.x
	var pos := box.position
	match id:
		"hero": # Hot flakes blown off the scorched piston.
			for i in 13:
				var f := fmod(t * 0.68 + 0.721 * i, 1)
				var p := pos + s * Vector2(0.285 - f * (0.12 + 0.15 * sin(i)) + 0.018 * sin(12 * f + i), 0.287 - 0.29 * f)
				ci.draw_line(p, p + s * Vector2(-0.006, -0.014), Color(D.GOLD, sin(PI * f)), s * 0.005, true)
		"raider": # The two-tone chevrons on Mishal's sleeve.
			for i in 4:
				var f := fmod(t * 0.91 + i * 0.25, 1.0)
				var p := pos + s * Vector2(0.09 + 0.25 * f, 0.59 - f * 0.18 + 0.045 * (i % 2))
				var c := D.ICE if i % 2 else Color("ff2e79")
				ci.draw_line(p, p + s * Vector2(0.065, -0.04), Color(c, sin(PI * f)), s * 0.009, true)
		"scrap": # Short shower of welding sparks.
			for i in 12:
				var f := minf(fmod(t + 0.017 * i, 2.7) * 1.45, 1)
				if f < 1:
					var v := Vector2(0.12 * sin(23 * i), -0.26 + 0.22 * cos(i))
					var p := pos + s * (Vector2(0.76, 0.681) + f * v + Vector2(0, 0.38 * f * f))
					ci.draw_line(p, p + s * (v + Vector2(0, 0.76 * f)) * 0.06, Color(D.IVORY, 1 - f), s * 0.004, true)
		"desert":
			var glow := 0.5 + 0.5 * cos(3.7 * t)
			for i in 6:
				ci.draw_circle(pos + s * Vector2(0.347, 0.745), s * (0.023 + i * 0.013), Color(D.GOLD, 0.15 * glow))
		"police":
			var glint := maxf(0, cos(3.3 * t))
			for uv in [Vector2(0.401, 0.14), Vector2(0.714, 0.673)]:
				var p: Vector2 = pos + s * uv
				for axis in [Vector2.UP, Vector2.RIGHT]:
					var step: Vector2 = axis.rotated(t * 0.4) * glint * s * 0.044
					ci.draw_line(p - step, p + step, Color(D.IVORY, glint), s * 0.004, true)
		"toxic":
			var p := pos + s * Vector2(0.67, 0.764)
			for j in 3:
				var a := t * 3 + TAU / 3 * j
				ci.draw_arc(p, s * 0.082, a, a + 0.82, 10, Color("deff74"), s * 0.005, true)

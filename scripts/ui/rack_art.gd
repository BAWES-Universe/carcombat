extends RefCounted

const STAMPS := ["power", "homing", "freeze", "napalm", "mines"]
const GLYPHS := ["power", "homing", "freeze", "napalm", "mines", "special", "mg", "rocket"]
## Original layered silhouettes for the large selected slot. The small reserve
## and map glyphs use HudIcons so pickups read the same, even on a busy street.
const D := preload("res://scripts/ui/race_instruments.gd")
const WHITE := Color("fffde9")
const SHADOW := Color("09172b")


static func _facet(ci: CanvasItem, at: Vector2, s: float, path: PackedVector2Array, tint: Color) -> void:
	for n in path.size():
		path[n] = at + path[n] * s
	ci.draw_colored_polygon(path, tint)


static func draw(ci: CanvasItem, kind: String, p: Vector2, r: float, tint: Color, emblem: String) -> void:
	var s := r / 30.0
	match kind:
		"mg":
			# Three staggered brass casings matching the small belt glyph.
			for i in 3:
				var center := p + Vector2(16 * (i - 1), abs(i - 1) * 5) * s
				_facet(ci, center, s, [Vector2(-6,-11), Vector2(0,-28), Vector2(6,-11)], WHITE)
				_facet(ci, center, s, [Vector2(0,-28), Vector2(6,-11), Vector2(-1,-11)], tint.darkened(0.25))
				ci.draw_rect(Rect2(center + Vector2(-6, -9) * s, Vector2(12, 27) * s), tint)
				ci.draw_rect(Rect2(center + Vector2(-5, -9) * s, Vector2(3, 27) * s), WHITE)
				ci.draw_rect(Rect2(center + Vector2(2, -9) * s, Vector2(4, 27) * s), tint.darkened(0.27))
				ci.draw_rect(Rect2(center + Vector2(-6, 20) * s, Vector2(12, 3) * s), tint)
		"rocket":
			# Swept fins, aperture and a trailing flame. Keep the straight
			# gold-edged power missile silhouette distinct at small sizes.
			_facet(ci, p, s, [Vector2(-12, -9), Vector2(13, -25), Vector2(28, -27),
				Vector2(25, -13), Vector2(9, 12), Vector2(-15, 8), Vector2(-8, 15),
				Vector2(-26, 1)], WHITE)
			_facet(ci, p, s, [Vector2(-7, 7), Vector2(28, -27), Vector2(25, -13),
				Vector2(12, 11), Vector2(2, 25), Vector2(-5, 12)], tint)
			ci.draw_circle(p + Vector2(11, -11) * s, 6 * s, SHADOW, true, -1, true)
			ci.draw_circle(p + Vector2(10, -12) * s, 2 * s, WHITE, true, -1, true)
			_facet(ci, p, s, [Vector2(-26, 14), Vector2(-18, 10), Vector2(-10, 18),
				Vector2(-15, 27), Vector2(-18, 22), Vector2(-29, 29)], tint)
		"homing", "power":
			if kind == "homing":
				for j in 4:
					var a := j * PI * 0.5
					var v := Vector2.from_angle(a) * r
					ci.draw_line(p + v * 0.72, p + v * 1.1, WHITE, 3 * s, true)
					ci.draw_arc(p, r * 0.91, a - 0.54, a + 0.54, 14, tint, s * 3, true)
			else:
				for j in 3:
					var q := p + Vector2(-7 - 5 * j, 18 - 5 * j) * s
					ci.draw_line(q, q + Vector2(-10, 10) * s, tint, s * 3, true)
			# Bright nose, two swept fins and a contrasting exhaust core.
			var f := s * (0.82 if kind == "homing" else 1.05)
			_facet(ci, p, f, [Vector2(-11, -2), Vector2(-19, -2), Vector2(-26, 5),
				Vector2(-17, 5)], tint.darkened(0.16))
			_facet(ci, p, f, [Vector2(2, 11), Vector2(2, 19), Vector2(-5, 26),
				Vector2(-5, 17)], tint)
			_facet(ci, p, f, [Vector2(-18, 6), Vector2(9, -21), Vector2(24, -24),
				Vector2(21, -9), Vector2(-6, 18)], WHITE)
			_facet(ci, p, f, [Vector2(-12, 12), Vector2(24, -24), Vector2(21, -9),
				Vector2(-6, 18)], tint)
			_facet(ci, p, f, [Vector2(-21, 11), Vector2(-11, 21), Vector2(-23, 23)], WHITE)
			ci.draw_line(p + Vector2(6, -18) * f, p + Vector2(18, -6) * f, SHADOW, f * 3, true)
			ci.draw_line(p + Vector2(-12, 0) * f, p + Vector2(0, 12) * f, SHADOW, f * 3, true)
		"freeze":
			# Six tapered facets and a cut-out hexagonal core.
			for j in 6:
				var axis := Vector2.UP.rotated(j * PI / 3)
				var cross := axis.orthogonal()
				_facet(ci, p, s, [axis * 4 + cross * 3, axis * 25 + cross * 2,
					axis * 31, axis * 25 - cross * 2, axis * 4 - cross * 3], WHITE)
				for side in [-1, 1]:
					var b: Vector2 = cross * side
					_facet(ci, p, s, [axis * 10, axis * 17 + b * 10, axis * 22 + b * 11,
						axis * 16], tint)
			ci.draw_circle(p, s * 9, SHADOW, true, -1, true)
			_facet(ci, p, s, [Vector2(0, -7), Vector2(5, 0), Vector2(0, 7), Vector2(-5, 0)], tint)
		"mines":
			for j in 8:
				var a := (j + 0.5) * PI * 0.25
				var dir := Vector2.from_angle(a)
				ci.draw_arc(p, r * 0.64, a - 0.32, a + 0.32, 8, tint, s * 7, true)
				ci.draw_line(p + dir * 0.72 * r, p + dir * r, WHITE, 4 * s, true)
			ci.draw_circle(p, s * 12, SHADOW, true, -1, true)
			ci.draw_circle(p, s * 10, tint, true, -1, true)
			ci.draw_arc(p, s * 7, -2.9, -1.22, 8, WHITE, 3 * s, true)
		"napalm":
			_facet(ci, p, s, [Vector2(-5, -31), Vector2(11, -13), Vector2(11, -2),
				Vector2(20, -13), Vector2(23, 7), Vector2(16, 21), Vector2(0, 29),
				Vector2(-16, 21), Vector2(-23, 7), Vector2(-20, -10), Vector2(-14, -2),
				Vector2(-5, -14)], tint)
			_facet(ci, p, s, [Vector2(0, -11), Vector2(6, 7), Vector2(13, 3),
				Vector2(10, 19), Vector2(0, 25), Vector2(-9, 18), Vector2(-10, 8)], Color("ffd645"))
			_facet(ci, p, s, [Vector2(0, 6), Vector2(5, 17), Vector2(0, 24), Vector2(-5, 17)], WHITE)
		"special":
			HudIcons.draw_emblem(ci, emblem, p, r * 0.97, tint)
		_:
			var pts := PackedVector2Array([p + Vector2.UP * r, p + Vector2.RIGHT * r,
				p + Vector2.DOWN * r, p + Vector2.LEFT * r, p + Vector2.UP * r])
			ci.draw_polyline(pts, Color(tint, 0.7), 3 * s, true)
			for v in [Vector2.UP, Vector2.RIGHT]:
				ci.draw_line(p - v * r * 0.48, p + v * r * 0.48, tint, 4 * s, true)

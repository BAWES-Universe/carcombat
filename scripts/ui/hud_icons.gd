extends RefCounted
class_name HudIcons

## Procedural glyph set for the visual-first UI (#32). Every weapon, pickup, stat and emblem is a
## few polygons drawn straight onto a CanvasItem, so the UI has no icon files to import or license
## and every glyph scales cleanly from a 10 px radar blip to a 120 px carousel slot.
##
##     HudIcons.draw(canvas_item, "homing", centre, half_size, colour)
##
## Shapes are authored in a unit box (-1..1, y down). Plus "grit" helpers for the dark, torn,
## high-contrast panels (torn_rect, banner, ring segments). See docs/ui-design-brief.md.

const DISPLAY_FONT := "res://assets/fonts/BarlowCondensed-Bold.ttf"
const INK := Color(0.04, 0.03, 0.025)
const HOT := Color(1.0, 0.42, 0.08)
const BLOOD := Color(0.82, 0.08, 0.05)
const BONE := Color(0.96, 0.92, 0.84)

## Colour per pickup/weapon kind. The source of truth stays in SpecialWeapons / PickupField; this
## only covers the always-on kinds those tables do not list.
const EXTRA_COLORS := {
	"mg": Color(1.0, 0.9, 0.55),
	"rocket": Color(1.0, 0.5, 0.15),
	"ram": Color(0.95, 0.95, 0.95),
	"crown": Color(1.0, 0.8, 0.2),
	"storm": Color("ff843e"),
}

static var _display: Font = null


static func display_font() -> Font:
	if _display == null:
		if ResourceLoader.exists(DISPLAY_FONT):
			_display = load(DISPLAY_FONT)
		else:
			_display = ThemeDB.fallback_font
	return _display


static func color_for(kind: String) -> Color:
	if SpecialWeapons.WEAPONS.has(kind):
		return SpecialWeapons.WEAPONS[kind].color
	if PickupField.KINDS.has(kind):
		return PickupField.KINDS[kind].color
	return EXTRA_COLORS.get(kind, Color.WHITE)


## Weapon tag from the kill pipeline ("MG", "ROCKET", "RAM", "homing", ...) -> glyph kind.
static func kind_for_weapon(w: String) -> String:
	var l := w.to_lower()
	if l == "storm":
		return "storm"
	if l.begins_with("mg") or l == "machine gun":
		return "mg"
	if l.begins_with("rocket"):
		return "rocket"
	if l.begins_with("ram") or l == "impact" or l == "crash":
		return "ram"
	for k in SpecialWeapons.WEAPONS:
		if l.begins_with(k) or l == String(SpecialWeapons.WEAPONS[k].name).to_lower():
			return k
	if l.contains("mine"):
		return "mines"
	if l.contains("fire") or l.contains("burn"):
		return "napalm"
	return "skull"


# ------------------------------------------------------------------ primitives

static func _xf(pts: Array, c: Vector2, s: float, rot: float = 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cs := cos(rot)
	var sn := sin(rot)
	for p in pts:
		var v: Vector2 = p
		out.append(c + Vector2(v.x * cs - v.y * sn, v.x * sn + v.y * cs) * s)
	return out


static func _poly(ci: CanvasItem, pts: Array, c: Vector2, s: float, col: Color, rot: float = 0.0) -> void:
	var p := _xf(pts, c, s, rot)
	if Geometry2D.triangulate_polygon(p).is_empty():
		return
	ci.draw_colored_polygon(p, col)


static func _outline(ci: CanvasItem, pts: Array, c: Vector2, s: float, col: Color, w: float, rot: float = 0.0) -> void:
	var p := _xf(pts, c, s, rot)
	p.append(p[0])
	ci.draw_polyline(p, col, w, true)


static func _circle(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(c, r, col)


## Shape + dark keyline, so a glyph reads on sand, sky and fire alike.
static func _shape(ci: CanvasItem, pts: Array, c: Vector2, s: float, col: Color, rot: float = 0.0) -> void:
	_outline(ci, pts, c, s, Color(INK, 0.85 * col.a), maxf(2.0, s * 0.14), rot)
	_poly(ci, pts, c, s, col, rot)


# ------------------------------------------------------------------ glyphs

const _ROCKET := [Vector2(0, -1), Vector2(0.28, -0.55), Vector2(0.28, 0.45), Vector2(0.55, 0.85),
	Vector2(0.2, 0.75), Vector2(0.0, 0.95), Vector2(-0.2, 0.75), Vector2(-0.55, 0.85), Vector2(-0.28, 0.45),
	Vector2(-0.28, -0.55)]
const _BOLT := [Vector2(0.25, -1), Vector2(-0.55, 0.12), Vector2(-0.05, 0.12), Vector2(-0.3, 1),
	Vector2(0.55, -0.18), Vector2(0.05, -0.18)]
const _SHIELD := [Vector2(0, -1), Vector2(0.85, -0.68), Vector2(0.78, 0.1), Vector2(0, 1),
	Vector2(-0.78, 0.1), Vector2(-0.85, -0.68)]
const _FLAME := [Vector2(0, -1), Vector2(0.35, -0.45), Vector2(0.62, -0.62), Vector2(0.72, 0.2),
	Vector2(0.45, 0.78), Vector2(0, 1), Vector2(-0.45, 0.78), Vector2(-0.72, 0.2), Vector2(-0.55, -0.3),
	Vector2(-0.3, -0.05)]
const _FLAME_IN := [Vector2(0.05, -0.3), Vector2(0.35, 0.25), Vector2(0.22, 0.7), Vector2(-0.22, 0.7),
	Vector2(-0.35, 0.3), Vector2(-0.12, 0.05)]
const _CROWN := [Vector2(-1, -0.45), Vector2(-0.5, 0.05), Vector2(0, -0.75), Vector2(0.5, 0.05),
	Vector2(1, -0.45), Vector2(0.8, 0.65), Vector2(-0.8, 0.65)]
const _CAR := [Vector2(-1, 0.3), Vector2(-0.95, -0.05), Vector2(-0.55, -0.15), Vector2(-0.3, -0.55),
	Vector2(0.35, -0.55), Vector2(0.6, -0.15), Vector2(0.98, -0.05), Vector2(1, 0.3)]


static func draw(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color) -> void:
	var dark := Color(INK, col.a)
	match kind:
		"mg":
			for i in 3:
				var x := (float(i) - 1.0) * 0.55
				var b := [Vector2(x - 0.18, -0.35), Vector2(x, -0.85), Vector2(x + 0.18, -0.35),
					Vector2(x + 0.18, 0.8), Vector2(x - 0.18, 0.8)]
				_shape(ci, b, c, s, col)
		"rocket":
			_shape(ci, _ROCKET, c, s, col, PI * 0.25)
			_circle(ci, c + Vector2(0.12, -0.12) * s, s * 0.12, dark)
		"homing":
			ci.draw_arc(c, s * 0.95, 0, TAU, 32, Color(col, 0.9 * col.a), maxf(2.0, s * 0.1), true)
			for a in 4:
				var d := Vector2.from_angle(a * PI * 0.5)
				ci.draw_line(c + d * s * 0.75, c + d * s * 1.1, col, maxf(2.0, s * 0.12))
			_shape(ci, _ROCKET, c, s * 0.62, col, PI * 0.25)
		"power":
			for a in 8:
				var d := Vector2.from_angle(a * PI * 0.25 + 0.2)
				ci.draw_line(c + d * s * 0.55, c + d * s * 1.05, Color(col, 0.75 * col.a), maxf(2.0, s * 0.1))
			_shape(ci, _ROCKET, c, s * 0.95, col, PI * 0.25)
			_shape(ci, [Vector2(-0.28, -0.1), Vector2(0.28, -0.1), Vector2(0.28, 0.12), Vector2(-0.28, 0.12)],
				c, s * 0.95, BLOOD if col.a > 0 else col, PI * 0.25)
		"napalm":
			_shape(ci, _FLAME, c, s, col)
			_poly(ci, _FLAME_IN, c, s, Color(1, 0.9, 0.4, col.a))
		"mines":
			for a in 8:
				var d := Vector2.from_angle(a * PI * 0.25)
				ci.draw_line(c, c + d * s * 0.98, dark, maxf(3.0, s * 0.26))
				ci.draw_line(c, c + d * s * 0.92, col, maxf(2.0, s * 0.14))
			_circle(ci, c, s * 0.62, dark)
			_circle(ci, c, s * 0.52, col)
			_circle(ci, c, s * 0.18, Color(1, 0.95, 0.6, col.a))
		"freeze":
			for a in 3:
				var d := Vector2.from_angle(a * PI / 3.0 + PI * 0.5)
				for sgn in [-1.0, 1.0]:
					var tip: Vector2 = c + d * s * sgn
					ci.draw_line(c, tip, dark, maxf(3.0, s * 0.24))
				ci.draw_line(c - d * s, c + d * s, col, maxf(2.0, s * 0.13))
				for sgn in [-1.0, 1.0]:
					var m: Vector2 = c + d * s * 0.6 * sgn
					var side := d.orthogonal() * s * 0.28
					ci.draw_line(m, m + d * s * 0.3 * sgn + side, col, maxf(1.5, s * 0.1))
					ci.draw_line(m, m + d * s * 0.3 * sgn - side, col, maxf(1.5, s * 0.1))
		"heat", "turbo":
			_shape(ci, _BOLT, c, s, col)
		"repair":
			var w := 0.32
			_shape(ci, [Vector2(-w, -0.95), Vector2(w, -0.95), Vector2(w, -w), Vector2(0.95, -w),
				Vector2(0.95, w), Vector2(w, w), Vector2(w, 0.95), Vector2(-w, 0.95), Vector2(-w, w),
				Vector2(-0.95, w), Vector2(-0.95, -w), Vector2(-w, -w)], c, s, col)
		"shield", "armor":
			_shape(ci, _SHIELD, c, s, col)
			_poly(ci, [Vector2(0, -0.7), Vector2(0.55, -0.48), Vector2(0.5, 0.05), Vector2(0, 0.72)], c, s,
				Color(1, 1, 1, 0.28 * col.a))
		"storm":
			# Three swept rings, tapering toward the eye.
			for i in 3:
				var r := s * (1.0 - i * 0.24)
				var p := c + Vector2(0.12 - i * 0.12, i * 0.58 - 0.58) * s
				ci.draw_line(p - Vector2(r, 0), p + Vector2(r, -0.26 * s), col, maxf(1.6, s * 0.29), true)
		"skull":
			_circle(ci, c + Vector2(0, -0.15) * s, s * 0.82, dark)
			_circle(ci, c + Vector2(0, -0.15) * s, s * 0.72, col)
			_shape(ci, [Vector2(-0.42, 0.35), Vector2(0.42, 0.35), Vector2(0.38, 0.95), Vector2(-0.38, 0.95)], c, s, col)
			_circle(ci, c + Vector2(-0.3, -0.12) * s, s * 0.21, dark)
			_circle(ci, c + Vector2(0.3, -0.12) * s, s * 0.21, dark)
			_poly(ci, [Vector2(0, 0.12), Vector2(0.1, 0.32), Vector2(-0.1, 0.32)], c, s, dark)
			for i in 3:
				var x := -0.2 + 0.2 * float(i)
				ci.draw_line(c + Vector2(x, 0.55) * s, c + Vector2(x, 0.92) * s, dark, maxf(1.0, s * 0.07))
		"crown":
			_shape(ci, _CROWN, c, s, col)
			for x in [-1.0, 0.0, 1.0]:
				_circle(ci, c + Vector2(x, -0.62 if x == 0.0 else -0.38) * s, s * 0.14, col)
		"wreck":
			_shape(ci, _CAR, c + Vector2(0, 0.2) * s, s, col, 0.25)
			ci.draw_line(c + Vector2(-0.6, -0.7) * s, c + Vector2(0.6, 0.7) * s, BLOOD, maxf(2.0, s * 0.2))
			ci.draw_line(c + Vector2(0.6, -0.7) * s, c + Vector2(-0.6, 0.7) * s, BLOOD, maxf(2.0, s * 0.2))
		"ram":
			_shape(ci, _CAR, c + Vector2(-0.15, 0.2) * s, s * 0.8, col)
			for a in [-0.5, 0.0, 0.5]:
				var d := Vector2.from_angle(a)
				ci.draw_line(c + Vector2(0.75, 0.1) * s + d * s * 0.1, c + Vector2(0.75, 0.1) * s + d * s * 0.45,
					col, maxf(2.0, s * 0.12))
		"car":
			_shape(ci, _CAR, c, s, col)
		"speed":
			ci.draw_arc(c + Vector2(0, 0.25) * s, s * 0.85, PI * 1.05, PI * 1.95, 20, dark, maxf(3.0, s * 0.3), true)
			ci.draw_arc(c + Vector2(0, 0.25) * s, s * 0.85, PI * 1.05, PI * 1.95, 20, col, maxf(2.0, s * 0.18), true)
			ci.draw_line(c + Vector2(0, 0.25) * s, c + Vector2(0.55, -0.35) * s, col, maxf(2.0, s * 0.16))
			_circle(ci, c + Vector2(0, 0.25) * s, s * 0.16, col)
		"handling":
			ci.draw_arc(c, s * 0.85, 0, TAU, 28, dark, maxf(3.0, s * 0.32), true)
			ci.draw_arc(c, s * 0.85, 0, TAU, 28, col, maxf(2.0, s * 0.2), true)
			for a in [PI * 0.5, PI * 1.17, PI * 1.83]:
				ci.draw_line(c, c + Vector2.from_angle(a) * s * 0.8, col, maxf(2.0, s * 0.16))
			_circle(ci, c, s * 0.22, col)
		"special", "star":
			var pts := []
			for i in 10:
				var r := 1.0 if i % 2 == 0 else 0.45
				pts.append(Vector2.from_angle(-PI * 0.5 + i * PI / 5.0) * r)
			_shape(ci, pts, c, s, col)
		"clock":
			_circle(ci, c, s, dark)
			ci.draw_arc(c, s * 0.82, 0, TAU, 28, col, maxf(2.0, s * 0.14), true)
			ci.draw_line(c, c + Vector2(0, -0.6) * s, col, maxf(2.0, s * 0.14))
			ci.draw_line(c, c + Vector2(0.45, 0.1) * s, col, maxf(2.0, s * 0.14))
		"target":
			ci.draw_arc(c, s * 0.7, 0, TAU, 28, col, maxf(2.0, s * 0.12), true)
			_circle(ci, c, s * 0.18, col)
			for a in 4:
				var d := Vector2.from_angle(a * PI * 0.5)
				ci.draw_line(c + d * s * 0.45, c + d * s, col, maxf(2.0, s * 0.12))
		"gear", "settings":
			var g := []
			for i in 16:
				var r := 1.0 if (i % 4) < 2 else 0.72
				g.append(Vector2.from_angle(i * TAU / 16.0 + 0.2) * r)
			_shape(ci, g, c, s, col)
			_circle(ci, c, s * 0.32, dark)
		"flag", "play":
			_shape(ci, [Vector2(-0.6, -0.85), Vector2(0.85, 0), Vector2(-0.6, 0.85)], c, s, col)
		"exit", "quit":
			ci.draw_line(c + Vector2(-0.7, -0.7) * s, c + Vector2(0.7, 0.7) * s, dark, maxf(4.0, s * 0.42))
			ci.draw_line(c + Vector2(0.7, -0.7) * s, c + Vector2(-0.7, 0.7) * s, dark, maxf(4.0, s * 0.42))
			ci.draw_line(c + Vector2(-0.7, -0.7) * s, c + Vector2(0.7, 0.7) * s, col, maxf(3.0, s * 0.26))
			ci.draw_line(c + Vector2(0.7, -0.7) * s, c + Vector2(-0.7, 0.7) * s, col, maxf(3.0, s * 0.26))
		"garage":
			_shape(ci, [Vector2(-1, -0.2), Vector2(0, -0.95), Vector2(1, -0.2), Vector2(0.85, -0.2), Vector2(0.85, 0.9),
				Vector2(-0.85, 0.9), Vector2(-0.85, -0.2)], c, s, col)
			_poly(ci, _CAR, c + Vector2(0, 0.45) * s, s * 0.6, dark)
		_:
			if kind.begins_with("emblem_"):
				draw_emblem(ci, kind.trim_prefix("emblem_"), c, s, col)
			else:
				_circle(ci, c, s * 0.6, col)


## One emblem per car variant (car select, portrait badge, results).
static func draw_emblem(ci: CanvasItem, emblem: String, c: Vector2, s: float, col: Color) -> void:
	var dark := Color(INK, col.a)
	var ring := []
	for i in 6:
		ring.append(Vector2.from_angle(i * TAU / 6.0 + PI / 6.0))
	_shape(ci, ring, c, s, dark)
	_outline(ci, ring, c, s * 0.9, col, maxf(2.0, s * 0.08))
	var g := s * 0.62
	match emblem:
		"flame":
			_poly(ci, _FLAME, c, g, col)
			_poly(ci, _FLAME_IN, c, g, Color(1, 0.95, 0.6, col.a))
		"blades":
			for sgn in [-1.0, 1.0]:
				var a := Vector2(-0.8 * sgn, 0.8)
				var b := Vector2(0.75 * sgn, -0.75)
				ci.draw_line(c + a * g, c + b * g, col, maxf(3.0, g * 0.2))
				_poly(ci, [b + Vector2(0.18 * sgn, 0.0), b + Vector2(0.0, -0.18), b + Vector2(0.25 * sgn, -0.25)], c, g, col)
		"gear":
			draw(ci, "gear", c, g, col)
		"sun":
			for a in 12:
				var d := Vector2.from_angle(a * TAU / 12.0)
				ci.draw_line(c + d * g * 0.55, c + d * g, col, maxf(2.0, g * 0.14))
			_circle(ci, c, g * 0.45, col)
		"badge":
			draw(ci, "star", c, g, col)
		"toxic":
			for a in 3:
				var d := Vector2.from_angle(-PI * 0.5 + a * TAU / 3.0)
				_circle(ci, c + d * g * 0.45, g * 0.42, col)
				_circle(ci, c + d * g * 0.58, g * 0.2, dark)
			_circle(ci, c, g * 0.2, dark)
			_circle(ci, c, g * 0.12, col)
		_:
			draw(ci, "skull", c, g, col)


# ------------------------------------------------------------------ grit

## Dark panel with torn, jittered edges. Deterministic per seed so it does not shimmer.
static func torn_rect(ci: CanvasItem, r: Rect2, col: Color, seed_value: int = 1, jag: float = 5.0, step: float = 18.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pts := PackedVector2Array()
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var n := maxi(2, int(a.distance_to(b) / step))
		var inward := (b - a).normalized().orthogonal()
		for k in n:
			var t := float(k) / float(n)
			var off := rng.randf_range(0.0, jag) if k > 0 else 0.0
			pts.append(a.lerp(b, t) - inward * off)
	ci.draw_colored_polygon(pts, col)


## Brush-stroke banner: a skewed slab with ragged ends (menu headers, buttons, name plates).
static func banner(ci: CanvasItem, r: Rect2, col: Color, seed_value: int = 7, skew: float = 0.25) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var k := r.size.y * skew
	var top := PackedVector2Array()
	var bot := PackedVector2Array()
	var n := maxi(4, int(r.size.x / 22.0))
	for i in n + 1:
		var t := float(i) / float(n)
		var x := r.position.x + k + (r.size.x - k) * t
		top.append(Vector2(x, r.position.y + rng.randf_range(0.0, r.size.y * 0.08)))
	for i in n + 1:
		var t := 1.0 - float(i) / float(n)
		var x := r.position.x + (r.size.x - k) * t
		bot.append(Vector2(x, r.end.y - rng.randf_range(0.0, r.size.y * 0.08)))
	# Ragged right end.
	var pts := top
	for j in 3:
		pts.append(Vector2(r.end.x - rng.randf_range(0, k * 0.6), r.position.y + r.size.y * (0.3 + 0.2 * j)))
	pts.append_array(bot)
	for j in 3:
		pts.append(Vector2(r.position.x + k * 0.5 + rng.randf_range(-k * 0.4, 0), r.end.y - r.size.y * (0.3 + 0.2 * j)))
	if not Geometry2D.triangulate_polygon(pts).is_empty():
		ci.draw_colored_polygon(pts, col)
	else:
		ci.draw_rect(r, col)


## Segmented arc meter. frac of `segs` are lit; angles in radians, 0 = right, clockwise (y down).
static func ring(ci: CanvasItem, c: Vector2, radius: float, width: float, segs: int, frac: float,
		on: Color, off: Color, a0: float = -PI * 0.5, sweep: float = TAU, gap_deg: float = 2.5) -> void:
	var gap := deg_to_rad(gap_deg)
	var per := sweep / float(segs)
	var lit := frac * float(segs)
	for i in segs:
		var s0 := a0 + per * i + gap * 0.5
		var s1 := a0 + per * (i + 1) - gap * 0.5
		var col := off
		if float(i) + 1.0 <= lit + 0.001:
			col = on
		elif float(i) < lit:
			col = off.lerp(on, lit - float(i))
		ci.draw_arc(c, radius, s0, s1, 6, col, width, true)


## Text helper with a heavy dark outline (Godot draw_string + draw_string_outline).
static func text(ci: CanvasItem, font: Font, pos: Vector2, s: String, size: int, col: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, outline := 6) -> void:
	if outline > 0:
		ci.draw_string_outline(font, pos, s, align, width, size, outline, Color(INK, 0.9 * col.a))
	ci.draw_string(font, pos, s, align, width, size, col)


## Small horizontal pip row (ammo, kills). Returns the x after the last pip.
static func pips(ci: CanvasItem, pos: Vector2, n_on: int, n_total: int, size: Vector2, gap: float,
		on: Color, off: Color) -> float:
	var x := pos.x
	for i in n_total:
		var r := Rect2(Vector2(x, pos.y), size)
		ci.draw_rect(r.grow(1.5), Color(INK, 0.9))
		ci.draw_rect(r, on if i < n_on else off)
		x += size.x + gap
	return x

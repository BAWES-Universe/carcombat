extends RefCounted

## Combat instruments. All coordinates are 720p design pixels. These simple, convex
## gradients are batched into the existing overlay, with no new textures or viewports.
const INK := Color("080e18")
const PANEL := Color("101c2af0")
const IVORY := Color("fff8e8")
const STEEL := Color("a9bfcc")
const CYAN := Color("5bf2ff")
const HOT := Color("ff7330")
const GOLD := Color("ffd06b")
const ALERT := Color("ff4738")
const SMALL := preload("res://assets/fonts/SafatDisplay.ttf")


static func plate(ci: CanvasItem, r: Rect2, top: Color, bottom: Color, slant := 7.0) -> void:
	# Keep both forward and reversed slants inside the requested bounding box.
	var left := maxf(0, slant)
	var right := maxf(0, -slant)
	var p := PackedVector2Array(
		[
			r.position + Vector2(left, 0),
			Vector2(r.end.x - right, r.position.y),
			r.end - Vector2(left, 0),
			Vector2(r.position.x + right, r.end.y)
		]
	)
	# One convex quad. Avoid triangulating a polygon per HUD plate each frame.
	ci.draw_primitive(p, PackedColorArray([top, top, bottom, bottom]), PackedVector2Array())


static func field(ci: CanvasItem, r: Rect2, color := PANEL, slant := 7.0) -> void:
	plate(ci, r, color.lightened(0.058), color.darkened(0.3), slant)
	ci.draw_line(
		r.position + Vector2(maxf(slant, 0), 0),
		Vector2(r.end.x + minf(slant, 0), r.position.y),
		Color(IVORY, 0.18 * color.a),
		1
	)


static func label(
	ci: CanvasItem, at: Vector2, text: String, px: int, col: Color, font: Font = null, outline := 0
) -> void:
	var face := font if font else HudIcons.display_font()
	var width := face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var origin := (at + Vector2(-width * 0.5, px * 0.34)).round()
	HudIcons.text(ci, face, origin, text, px, col, HORIZONTAL_ALIGNMENT_LEFT, -1, outline)


## Four disconnected corners, preserving the vehicle silhouette.
static func brackets(ci: CanvasItem, c: Vector2, half: Vector2, size: float, color: Color) -> void:
	for sign_x in [-1, 1]:
		for sign_y in [-1, 1]:
			var corner := c + half * Vector2(sign_x, sign_y)
			var path := PackedVector2Array(
				[corner - Vector2(size * sign_x, 0), corner, corner - Vector2(0, size * sign_y)]
			)
			ci.draw_polyline(path, Color(INK, 0.76), 4, true)
			ci.draw_polyline(path, color, 2, true)

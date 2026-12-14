extends RefCounted
## Local details on the large guest prints, authored against the source
## illustrations. All coordinates are relative to the undistorted square.
## The pulse follows an action or material, never the whole screen.
const FOCUS := {
	"amal": Vector2(.33, .551), "fahad": Vector2(.735, .359),
	"lulwa": Vector2(.363, .301), "saleh": Vector2(.631, .508),
	"mariam": Vector2(.353, .751), "hamad": Vector2(.642, .049),
	"wafa": Vector2(.689, .495), "yousif": Vector2(.29, .271),
	"mona": Vector2(.312, .37), "turki": Vector2(.24, .48),
	"fajer": Vector2(.778, .516), "nasser": Vector2(.292, .285),
	"ali": Vector2(.299, .319), "dana": Vector2(.686, .502),
	"jassim": Vector2(.512, .32), "shahad": Vector2(.646, .091),
	"omar": Vector2(.208, .19), "dalal": Vector2(.576, .289),
	"talal": Vector2(.598, .369), "sara": Vector2(.536, .403),
	"khaled": Vector2(.47, .082), "anoud": Vector2(.8, .401),
	"saad": Vector2(.492, .461), "reem": Vector2(.789, .33),
	"nawaf": Vector2(.464, .621), "latifa": Vector2(.708, .332),
}


static func draw(ci: CanvasItem, id: String, box: Rect2, t: float) -> void:
	if not FOCUS.has(id):
		return
	var s := box.size.x
	var p: Vector2 = box.position + FOCUS[id] * s
	var glow := Color("ffd382")
	match id:
		"ali":
			# Two curls of steam rising from the finjan.
			for i in 2:
				var prev := p
				for n in range(1, 15):
					var f := n / 14.0
					var point := p + Vector2(sin(9 * f - t * 3 + i * 2) * .013 + i * .012, -f * .123) * s
					ci.draw_line(prev, point, Color(1, .91, .81, .39 * (1 - f)), s * .004, true)
					prev = point
			return
		"omar", "amal", "khaled":
			if id == "omar":
				glow = Color("bcf5ff")
			# Flecks of ice fall, hot embers lift. No nodes or allocations per fleck.
			for i in 9:
				var f := fmod(t * .74 + i * .413, 1.0)
				var delta := Vector2(.08 * sin(i * 2.4), .165 if id == "omar" else -.117)
				var a := p + s * (Vector2((i % 3 - 1) * .044, .016) + f * delta)
				ci.draw_line(a, a + s * .055 * delta, Color(glow, .88 * sin(f * PI)), s * .003, true)
			if id != "amal":
				return
			glow = Color("ff672e")
		"talal", "mona", "hamad":
			var pulse := .5 + .5 * cos(6 * t + sin(11 * t))
			var radius := .024 if id == "hamad" else .008
			for i in 5:
				ci.draw_circle(p, s * radius * (1 + i * .53), Color(glow, pulse * .22))
			return
		"turki", "dana":
			# Plucked strings on Dana's violin and the kite reel.
			for i in 3:
				var dir := Vector2(.062, .076) if id == "dana" else Vector2(.11, -.031)
				var lead := p + dir.orthogonal() * i * s * .062
				var f := fmod(t * 1.4 + .34 * i, 1.0)
				ci.draw_line(lead + dir * s * f, lead + dir * s * (f + .21), Color(glow, .7 * sin(f * PI)), s * .002, true)
			return
		"jassim":
			# The hand advances in one-second steps.
			var hand := box.position + s * Vector2(.371, .479)
			ci.draw_line(hand, hand + Vector2.UP.rotated(floor(t) * TAU / 60.0 + .53) * s * .061,
				Color("ffcb68"), s * .003, true)
		"reem", "wafa", "fajer", "mariam", "nasser":
			glow = Color("90faff")
	var phase := fmod(t + .26, 3.6)
	var flare := smoothstep(.30, .51, phase) * (1 - smoothstep(.51, .93, phase))
	if flare <= 0:
		return
	var size := s * (.084 if id == "sara" else .045) * flare
	for i in 5:
		ci.draw_circle(p, size * (.33 + i * .22), Color(glow, .12 * flare))
	for axis in [Vector2.RIGHT, Vector2.UP]:
		var ray: Vector2 = axis.rotated(phase - .75) * size
		ci.draw_line(p - ray, p + ray, Color(Color.WHITE, .94 * flare), s * .003, true)

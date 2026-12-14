extends RefCounted
## One opaque cutout atlas for the grove, wadi, irrigation plots and the steppe.
## UV boxes in pixels correspond to tools/branding/frontier_flora.py. The tree
## meshes retain their real 3D silhouettes in the distance and from both seats.
const FROND := Rect2(0, 0, 512, 768)
const SCARS := Rect2(0, 768, 256, 256)
const DATES := Rect2(256, 768, 128, 256)
const CROWN := Rect2(512, 0, 512, 384)
const TAMARISK := Rect2(512, 384, 256, 256)
const SALTBUSH := Rect2(768, 384, 256, 256)
const CROP := Rect2(512, 640, 256, 192)
const DESERT := Rect2(768, 640, 256, 192)
const BOOTS := Rect2(512, 832, 512, 192)
const SAND := Rect2(384, 768, 128, 256)

var _st := SurfaceTool.new()
var _r := RandomNumberGenerator.new()


func mesh(kind: String, detail: String) -> Mesh:
	_r.seed = 965
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"palm": _date_palm(detail)
		"shelter": _shelter(detail)
		"acacia": _crown(detail, false)
		"tamarisk": _crown(detail, true)
		"meadow": _clump(Rect2(0, 0, 1024, 1024), 1.23, 1.1)
		"lucerne": _lucerne(detail)
		"basin": _basin(detail)
		"windfall":
			_basin(detail)
			_litter()
		"hose": _lateral()
	_st.index()
	return _st.commit()


func _point(p: Vector3, normal: Vector3, rect: Rect2, u: float, v: float, light: Color, flex: float) -> void:
	_st.set_normal(normal)
	_st.set_uv((rect.position + Vector2(3, 3) + Vector2(u, v) * (rect.size - Vector2(6, 6))) / 1024)
	_st.set_uv2(Vector2(flex, 0))
	_st.set_color(light)
	_st.add_vertex(p)


func _strip(rect: Rect2, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3,
		shade: Color, sun: Color, bend: float, tip: float, uv := Rect2(0, 0, 1, 1)) -> void:
	_point(a, n, rect, uv.position.x, uv.end.y, shade, bend)
	_point(b, n, rect, uv.end.x, uv.end.y, shade, bend)
	_point(c, n, rect, uv.end.x, uv.position.y, sun, tip)
	_point(c, n, rect, uv.end.x, uv.position.y, sun, tip)
	_point(d, n, rect, uv.position.x, uv.position.y, sun, tip)
	_point(a, n, rect, uv.position.x, uv.end.y, shade, bend)


func _axis(angle: float) -> Vector3:
	return Vector3(cos(angle), 0, sin(angle))


func _limb(a: Vector3, b: Vector3, r0: float, r1: float, sides: int, tint: Color) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.92 else Vector3.RIGHT).normalized()
	for i in sides:
		var v := side.rotated(up, TAU * i / sides)
		var w := side.rotated(up, TAU * (i + 1) / sides)
		var uv := Rect2(float(i) / sides, 0, 1.0 / sides, 1)
		_strip(SCARS, a + v*r0, a + w*r0, b + w*r1, b + v*r1,
			(v + w).normalized(), tint.darkened(0.08), tint, 0, 0, uv)


func _bole(detail: String, tint: Color, shelter := false) -> void:
	# Fluted root flare, a narrow waist and the swelling leaf boots under
	# the crown. Rings are shared at the seams. Match the trunk to its
	# 47 cm collision radius at the height of a door. Neighbouring faces
	# have continuous normals instead of one normal per facet.
	var lean := detail == "low"
	var sides := 26 if detail == "high" else 18
	var heights := [-0.9, 0.38, 2.24, 4.61, 7.11, 9.52]
	var girth: Array[float] = [0.69, 0.51, 0.436, 0.417, 0.45, 0.65]
	if detail == "high":
		heights = [-0.9, 0.08, 0.6, 1.85, 3.39, 5.25, 6.84, 8.5, 9.52]
		girth = [0.69, 0.585, 0.46, 0.43, 0.415, 0.42, 0.45, 0.54, 0.66]
	if lean or shelter:
		sides = 8 if shelter and lean else 12
		heights = [-0.9, 1.7, 6.62, 9.52]
		girth = [0.62, 0.44, 0.42, 0.56]
	var strip := SCARS if shelter else BOOTS
	# Alternate lighter and darker grooves around the wrinkled stem.
	var axes := PackedVector3Array()
	for i in sides:
		var theta := i * TAU / sides
		var gain := 1.0 + 0.036 * sin(theta*5.0) + 0.013 * sin(theta*8.)
		axes.append(_axis(theta)*gain)
	var step := 1.0 / sides
	for j in range(1, heights.size()):
		var bottom := Vector3.UP * float(heights[j-1])
		var top := Vector3.UP * float(heights[j])
		var lower := tint.darkened(0.66 if j == 1 else 0.05)
		var upper := tint.darkened(0.29 if j == heights.size()-1 else 0.05)
		for i in sides:
			var n := axes[i]
			var m := axes[(i+1)%sides]
			var a := bottom + n*girth[j-1]
			var b := bottom + m*girth[j-1]
			var c := top + m*girth[j]
			var d := top + n*girth[j]
			var u := float(i) * step
			var v := u + step
			var l := n.normalized()
			var r := m.normalized()
			_point(a, l, strip, u, 1, lower, 0)
			_point(b, r, strip, v, 1, lower, 0)
			_point(c, r, strip, v, 0, upper, 0)
			_point(c, r, strip, v, 0, upper, 0)
			_point(d, l, strip, u, 0, upper, 0)
			_point(a, l, strip, u, 1, lower, 0)


func _date_palm(detail: String) -> void:
	var lean := detail == "low"
	var folded := detail == "high"
	_bole(detail, Color.WHITE)
	if not lean:
		_limb(Vector3.UP * 9.49, Vector3.UP * 10.06, 0.75, 0.12, 9, Color("b2a264"))
		for j in 6:
			var stalk := _axis(j * 1.0472 + 0.17)
			var origin := Vector3.UP * 9.43
			var bunch := origin + stalk * _r.randf_range(1.08, 1.39) + Vector3.UP * 0.11
			_limb(origin, bunch, 0.061, 0.041, 3, Color("ffca63"))
			var end := bunch + Vector3.DOWN * _r.randf_range(1.12, 1.72) - stalk*0.14
			for tangent in [stalk, stalk.cross(Vector3.UP)]:
				var half_width: Vector3 = tangent * 0.42
				_strip(DATES, end - half_width, end + half_width, bunch + half_width, bunch - half_width,
					(stalk + Vector3.UP).normalized(), Color("d9dbd8"), Color("dad9c9"), 0.29, 0)
	# Three staggered tiers. The oldest fronds hook down, fresh spears reach
	# for the sun, and each folded blade has two independently lit halves.
	_r.seed = 3011
	var rings := 2 if lean else (5 if folded else 3)
	var blades := 14 if lean else (29 if folded else 21)
	for i in blades:
		var age := float(i) / (blades - 1)
		var radial := _axis(2.39996 * i + _r.randf_range(-0.08, 0.08))
		var side := radial.cross(Vector3.UP)
		var fall := 4.32 - 8.42 * age + _r.randf_range(-0.37, 0.37)
		var reach := (1.1 + 4.8 * sin(age * PI * 0.87)) * _r.randf_range(0.84, 1.13)
		var width := 0.79 + 0.58 * sin(age * PI)
		var lift := 0.82 + 1.34 * sin(age * PI)
		var hue := Color("c7d2d8").lerp(Color("a5b6c0"), age)
		if age >= 0.84:
			hue = hue.lerp(Color("c08d65"), 0.91)
		var foot := Vector3.UP * (9.91 - age * 0.86)
		for j in rings:
			var t0 := float(j) / rings
			var t1 := float(j+1) / rings
			var root := foot + radial * (reach * t0) + Vector3.UP * (fall * t0 + lift * 4*t0*(1-t0))
			var tip := foot + radial * (reach * t1) + Vector3.UP * (fall * t1 + lift * 4*t1*(1-t1))
			var n := side.cross(tip - root).normalized()
			var tint := hue.darkened(0.5 * (1.0 - t0))
			var bright := hue.darkened(0.5 * (1.0 - t1))
			if not folded:
				var wing := side * width * (1.16 if lean else 1.05)
				_strip(FROND, root - wing, root + wing, tip + wing, tip - wing, n,
					tint, bright, t0*t0, t1*t1, Rect2(0, 1-t1, 1, t1-t0))
			else:
				# Use the derivative at each edge so neighbouring folds join.
				var tangent := radial * reach + Vector3.UP * (fall + 4*lift)
				var edge0 := side.cross(tangent - Vector3.UP * (8*lift*t0)).normalized()
				var edge1 := side.cross(tangent - Vector3.UP * (8*lift*t1)).normalized()
				for sign_x: int in [-1, 1]:
					var lateral := side * sign_x
					var wing0 := root + (lateral - edge0 * 0.42) * width
					var wing1 := tip + (lateral - edge1 * 0.42) * width
					var uv := Rect2(0.5, 1-t1, 0.5 * sign_x, t1-t0)
					_strip(FROND, root, wing0, wing1, tip, (n + lateral*0.36).normalized(),
						tint, bright, t0*t0, t1*t1, uv)


func _crown(detail: String, salt: bool) -> void:
	var simple := detail != "high"
	# Umbrella thorn and saltcedar have different silhouettes and habitat.
	var bark := Color("968774") if not salt else Color("b7a594")
	var fork := Vector3(0.27, 1.76 if not salt else 0.39, 0.09)
	_limb(Vector3(0, -0.8, 0), fork, 0.43, 0.24, 5 if simple else 8, bark)
	var limbs := 6 if simple else 9
	for i in limbs:
		var radial := _axis(i * 2.4)
		var elbow := fork + radial * _r.randf_range(0.58, 1.65) + Vector3.UP * 1.23
		var top := fork + radial * _r.randf_range(1.55, 3.83) + Vector3.UP * _r.randf_range(2.6, 3.31)
		if salt:
			top = fork + radial * _r.randf_range(0.38, 1.67) + Vector3.UP * _r.randf_range(0.99, 2.61)
		if simple:
			_limb(fork, top, 0.18, 0.07, 3, bark)
		else:
			_limb(fork, elbow, 0.19, 0.105, 5, bark)
			_limb(elbow, top, 0.106, 0.047, 4, bark)
		for j in (1 if detail == "low" else (2 if simple else 5)):
			var v := _axis(j * 2.4 + i * 2.4)
			var side := v.cross(Vector3.UP)
			var span := _r.randf_range(1.50, 2.17) if salt else _r.randf_range(2.05, 3.26)
			if simple:
				span *= 1.27
			var branch := top - Vector3.UP * (1.1 if salt else 0.96)
			var top_edge := branch + v * span * _r.randf_range(0.19, 0.92) + Vector3.UP * _r.randf_range(1.52, 3.25)
			var light := Color("b6c6ad") if salt else Color("d0d5c2")
			var map := TAMARISK if salt else CROWN
			_strip(map, branch-side*span, branch+side*span, top_edge+side*span, top_edge-side*span,
				(v*0.53 + Vector3.UP).normalized(), light.darkened(0.58), light, 0.12, 0.86)


func _clump(rect: Rect2, width: float, height: float) -> void:
	for i in 3:
		var side := _axis(i * PI / 3.0)
		var outward := side.cross(Vector3.UP)
		var foot := Vector3.DOWN * (0.17 * height) + side * _r.randf_range(-0.14, 0.14)
		var tip := foot + Vector3.UP * (height * _r.randf_range(0.91, 1.13)) + outward * (width * 0.18)
		var edge := side * (width * 0.5)
		_strip(rect, foot-edge, foot+edge, tip+edge, tip-edge, (Vector3.UP + outward * 0.15).normalized(),
			Color("876747"), Color("d9ceba"), 0, 0.34)


func _shelter(detail: String) -> void:
	# Tall shelter belt with branching boughs. A bunch of smaller leaf fans
	# breaks the skyline without obscuring the road below the 5 m fork.
	var lean := detail == "low"
	var bark := Color("ad9b83")
	_bole(detail, bark, true)
	var tips := 6 if lean else (12 if detail == "high" else 8)
	for j in tips:
		var axis := _axis(2.4*j)
		var stem := Vector3.UP * (5.3 + 3.65 * j/tips)
		var extension := axis * _r.randf_range(1.46, 3.26)
		var top := stem + extension + Vector3.UP * _r.randf_range(1.62, 2.73)
		_limb(stem, top, 0.27, 0.085, 5 if detail == "high" else 3, bark)
		for k in (1 if lean else (4 if detail == "high" else 3)):
			var facing := _axis(k * 1.79 + j)
			var side := facing.cross(Vector3.UP)
			var fan := side * _r.randf_range(2.1, 3.3)
			var foot := top - Vector3.UP * 0.88
			var tip := foot + facing * 1.28 + Vector3.UP * _r.randf_range(2.6, 4.21)
			_strip(CROWN, foot-fan, foot+fan, tip+fan, tip-fan,
				(facing*0.76 + Vector3.UP).normalized(), Color("564331"), Color("c5c6ac"), 0, 0.73)


func _lucerne(detail: String) -> void:
	# Overlapping fans rooted either side of the bed. The outside leaves
	# bend towards the furrow and the new shoots catch the Gulf breeze.
	var columns := 5 if detail == "high" else (2 if detail == "low" else 3)
	var span := 3. / columns
	var root := Color("96936a")
	for s: int in [-1, 1]:
		var normal := Vector3(0, 1, .13*s).normalized()
		for i in columns:
			var x := (i+.5)*span - 1.5 + _r.randf_range(-.12, .12)
			var base := Vector3(x, -.08, _r.randf_range(.09, .36)*s)
			var top := Vector3(x + _r.randf_range(-.21,.23),
					_r.randf_range(.48,.86), _r.randf_range(.99,1.34)*s)
			var width := span*_r.randf_range(.68,.94)
			var edge := Vector3(width, 0, _r.randf_range(-.27,.24))
			var tip := Color("cddfd3").darkened(_r.randf()*.13)
			_strip(CROP, base-edge, base+edge, top+edge, top-edge,
					normal, root, tip, 0, .51)
	if detail == "low":
		return
	for j in columns:
		var foot := Vector3(1.5 - (j+.5)*span, -.1, _r.randf_range(-.25,.25))
		var edge := Vector3(.66*span, .0, _r.randf_range(-.32,.32))
		var tip := Vector3(foot.x+.15, _r.randf_range(.76, .99), -3.2*foot.z)
		_strip(CROP, foot-edge, foot+edge, tip+edge, tip-edge, Vector3.UP,
				root, Color("d7e5cf"), .0, .66)


func _basin(detail: String) -> void:
	# Raised earth rim, damp inner basin. The outer skirt crosses the
	# ground plane so there is no hovering disk, decal or z-fighting.
	var steps := 9 if detail == "low" else (26 if detail == "high" else 16)
	var profile := [Vector2(0.25, 0.04), Vector2(1.20, 0.028), Vector2(1.52, 0.18),
					Vector2(1.73, 0.15), Vector2(2.25, -0.06)]
	var tints := [Color("362920"), Color("65564a"), Color("baa78d"),
				Color("c2b298"), Color("d2c6a7")]
	if detail == "low":
		profile = [profile[0], profile[2], profile[4]]
		tints = [tints[0], tints[2], tints[4]]
	for i in steps:
		var a := _axis(TAU * i / steps)
		var b := _axis(TAU * (i + 1) / steps)
		var left := a * (1.0 + 0.071*sin(i*2.4))
		var right := b * (1.0 + 0.071*sin(((i+1)%steps)*2.4))
		var rise := Vector3.UP * (1.0 + 0.21 * sin(i*1.73))
		var fall := Vector3.UP * (1.0 + 0.21 * sin(((i+1)%steps)*1.73))
		for j in range(1, profile.size()):
			var p: Vector2 = profile[j-1]
			var q: Vector2 = profile[j]
			var normal := (Vector3.UP * (q.x-p.x) + a * (p.y-q.y)).normalized()
			_strip(SAND, left*p.x + rise*p.y, right*p.x + fall*p.y,
				right*q.x + fall*q.y, left*q.x + rise*q.y,
				normal, tints[j-1], tints[j], 0, 0)
	if detail == "low":
		return
	# Polyethylene riser with a blue emitter cap.
	var tap := Vector3(0.92, 0.08, 0)
	_limb(tap, tap + Vector3.UP * 0.28, 0.072, 0.072, 7, Color("302f2d"))
	_limb(tap + Vector3.UP * 0.28, tap + Vector3.UP * 0.37, 0.1, 0.095, 7, Color("3bbcff"))


func _litter() -> void:
	# A wind-blown dry frond rests along one berm. The few loose dates
	# nestle in the soil inside. No extra physics, particles or decals.
	var straw := Color("c67952")
	var tip := Color("db9862")
	var root := Vector3(-2.09, 0.012, -1.57)
	var mid := Vector3(-2.08, 0.124, -0.32)
	var end := Vector3(-2.52, 0.014, 1.06)
	var side := Vector3(0.49, 0.024, 0.06)
	_strip(FROND, root-side, root+side, mid+side, mid-side,
		Vector3.UP, straw, tip, 0, 0, Rect2(0, 0.5, 1, 0.5))
	_strip(FROND, mid-side, mid+side, end+side, end-side,
		Vector3.UP, tip, straw, 0, 0, Rect2(0, 0, 1, 0.5))
	for i in 7:
		var seed := _axis(i*2.4) * _r.randf_range(0.72, 1.11) + Vector3.UP * 0.052
		var edge := _axis(i*1.5) * 0.057
		var width := edge.cross(Vector3.UP) * 0.59
		var tint := Color("81543c") if i % 2 else Color("c88648")
		_strip(SAND, seed-edge-width, seed+edge-width, seed+edge+width, seed-edge+width,
			Vector3.UP, tint.darkened(0.35), tint, 0, 0)


func _lateral() -> void:
	# The feeder follows the irrigation berm, disappearing into the soil
	# between trees. Z scales to match the row pitch.
	var line := Color("57574e")
	var taps := [Vector3(0.92, 0.13, 0.0), Vector3(0.92, 0.18, 0.09),
				Vector3(0.92, 0.04, 0.16), Vector3(0.88, 0.03, 0.84),
				Vector3(0.92, 0.18, 0.91), Vector3(0.92, 0.13, 1.0)]
	for i in range(1, taps.size()):
		var a: Vector3 = taps[i-1]
		var b: Vector3 = taps[i]
		for j in 5:
			var n := Vector3.RIGHT.rotated(Vector3.BACK, TAU * j / 5)
			var m := Vector3.RIGHT.rotated(Vector3.BACK, TAU * (j+1) / 5)
			_strip(SAND, a+n*0.039, a+m*0.039, b+m*0.039, b+n*0.039, n, line, line, 0, 0)

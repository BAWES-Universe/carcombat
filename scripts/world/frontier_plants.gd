extends RefCounted
## One opaque cutout atlas for the grove, wadi, irrigation plots and the steppe.
## UV boxes in pixels correspond to tools/branding/frontier_flora.py. The tree
## meshes retain their real 3D silhouettes in the distance and from both seats.
const FROND := Rect2(0, 0, 512, 768)
const SCARS := Rect2(0, 768, 256, 256)
const DATES := Rect2(256, 768, 128, 256)
const REED := Rect2(384, 768, 128, 256)
const CROWN := Rect2(512, 0, 512, 384)
const TAMARISK := Rect2(512, 384, 256, 256)
const SALTBUSH := Rect2(768, 384, 256, 256)
const CROP := Rect2(512, 640, 256, 192)
const DESERT := Rect2(768, 640, 256, 192)
const YELLOW := Rect2(512, 832, 256, 192)
const LILAC := Rect2(768, 832, 256, 192)

var _st := SurfaceTool.new()
var _r := RandomNumberGenerator.new()


func mesh(kind: String, distant := false, lean := false) -> Mesh:
	_r.seed = 965
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match kind:
		"palm": _date_palm(distant, lean)
		"acacia": _crown(distant, false)
		"tamarisk": _crown(distant, true)
		"meadow": _clump(Rect2(0, 0, 1024, 1024), 1.23, 1.1)
		"scree": _scree()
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


func _date_palm(distant: bool, lean: bool) -> void:
	# The player can thread a gap between date rows. Keep the bole centered
	# within the established trunk collider. A flared root meets sloping sand.
	if distant:
		_limb(Vector3.DOWN * 1.6, Vector3.UP * 9.54, 0.58, 0.38, 5, Color.WHITE)
	else:
		var heights := [-1.6, 0.15, 1.22, 3.85, 6.55, 8.58, 9.52]
		var girth := [0.68, 0.63, 0.46, 0.43, 0.39, 0.5, 0.74]
		var sides := 8 if lean else 10
		for i in range(1, heights.size()):
			var tint := Color.WHITE.darkened(0.31 if i == 1 or i == 6 else 0.06)
			_limb(Vector3.UP * heights[i-1], Vector3.UP * heights[i], girth[i-1], girth[i], sides, tint)
		# The young upright spears emerge between the cut frond bases.
		_limb(Vector3.UP * 9.49, Vector3.UP * 10.06, 0.75, 0.12, sides, Color("b2a264"))
		for j in 6:
			var stalk := _axis(j * 1.0472 + 0.17)
			var origin := Vector3.UP * 9.43
			var bunch := origin + stalk * _r.randf_range(1.08, 1.44) + Vector3.UP * 0.11
			_limb(origin, bunch, 0.061, 0.041, 3, Color("ffca63"))
			var end := bunch + Vector3.DOWN * _r.randf_range(1.3, 1.95) - stalk*0.14
			for tangent in [stalk, stalk.cross(Vector3.UP)]:
				var half_width: Vector3 = tangent * 0.44
				_strip(DATES, end - half_width, end + half_width, bunch + half_width, bunch - half_width,
					(stalk + Vector3.UP).normalized(), Color.WHITE, Color("ffe39d"), 0.41, 0)
	# Three staggered tiers. The oldest fronds hook down, fresh spears reach
	# for the sun, and each folded blade has two independently lit halves.
	# Keep every other frond at distance, with the same angle and length.
	_r.seed = 3011
	var rings := 2 if distant else (3 if lean else 5)
	for i in 27:
		var age := float(i) / 26
		var radial := _axis(2.39996 * i + _r.randf_range(-0.08, 0.08))
		var side := radial.cross(Vector3.UP)
		var fall := 4.85 - 8.85 * age + _r.randf_range(-0.37, 0.37)
		var reach := (1.1 + 4.8 * sin(age * PI * 0.87)) * _r.randf_range(0.84, 1.13)
		if distant and i % 2:
			continue
		var width := 0.79 + 0.58 * sin(age * PI)
		var lift := 0.82 + 1.34 * sin(age * PI)
		var hue := Color("fffeb9").lerp(Color("a3c9ba"), age)
		if age >= 0.84:
			hue = hue.lerp(Color("ef9a58"), 0.76)
		var foot := Vector3.UP * (9.91 - age * 0.86)
		for j in rings:
			var t0 := float(j) / rings
			var t1 := float(j+1) / rings
			var root := foot + radial * (reach * t0) + Vector3.UP * (fall * t0 + lift * 4*t0*(1-t0))
			var tip := foot + radial * (reach * t1) + Vector3.UP * (fall * t1 + lift * 4*t1*(1-t1))
			var n := side.cross(tip - root).normalized()
			var tint := hue.darkened(0.5 * (1.0 - t0))
			var bright := hue.darkened(0.5 * (1.0 - t1))
			if distant:
				var wing := side * width * 1.27
				_strip(FROND, root - wing, root + wing, tip + wing, tip - wing, n,
					tint, bright, 0, 0, Rect2(0, 1-t1, 1, t1-t0))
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


func _crown(distant: bool, salt: bool) -> void:
	# Umbrella thorn and saltcedar have different silhouettes and habitat.
	var bark := Color("968774") if not salt else Color("b7a594")
	var fork := Vector3(0.27, 1.76 if not salt else 0.39, 0.09)
	_limb(Vector3(0, -0.8, 0), fork, 0.43, 0.24, 5 if distant else 8, bark)
	var limbs := 6 if distant else 9
	for i in limbs:
		var radial := _axis(i * 2.4)
		var elbow := fork + radial * _r.randf_range(0.58, 1.65) + Vector3.UP * 1.23
		var top := fork + radial * _r.randf_range(1.55, 3.83) + Vector3.UP * _r.randf_range(2.6, 3.31)
		if salt:
			top = fork + radial * _r.randf_range(0.38, 1.67) + Vector3.UP * _r.randf_range(0.99, 2.61)
		if distant:
			_limb(fork, top, 0.18, 0.07, 3, bark)
		else:
			_limb(fork, elbow, 0.19, 0.105, 5, bark)
			_limb(elbow, top, 0.106, 0.047, 4, bark)
		for j in (2 if distant else 5):
			var v := _axis(j * 2.4 + i * 2.4)
			var side := v.cross(Vector3.UP)
			var span := _r.randf_range(1.50, 2.17) if salt else _r.randf_range(2.05, 3.26)
			if distant:
				span *= 1.27
			var branch := top - Vector3.UP * (1.1 if salt else 0.96)
			var top_edge := branch + v * span * _r.randf_range(0.19, 0.92) + Vector3.UP * _r.randf_range(1.52, 3.25)
			var light := Color("beddaa") if salt else Color("edfec2")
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
		_strip(rect, foot-edge, foot+edge, tip+edge, tip-edge, (Vector3.UP + outward * 0.6).normalized(),
			Color("88734a"), Color.WHITE, 0, 0.46)


func _scree() -> void:
	# A handful of flaked limestone pebbles. Sample the ochre base of the
	# bark cell for grain instead of paying for another surface.
	for k in 4:
		var center := _axis(k * 2.4) * (0.4 * k)
		var r := _r.randf_range(0.13, 0.58)
		var crest := _axis(k * 1.8) * 0.18
		var points: Array[Vector3] = []
		var cap: Array[Vector3] = []
		for i in 6:
			var radial := _axis(i * PI / 3) * _r.randf_range(0.68, 1.1)
			points.append(center + (radial + Vector3.DOWN * 0.39) * r)
			cap.append(center + (crest + radial * 0.53 + Vector3.UP * _r.randf_range(0.28, 0.5)) * r)
		for i in 6:
			var j := (i+1) % 6
			var n := (cap[i]-points[i]).cross(points[j]-points[i]).normalized()
			_strip(SCARS, points[i], points[j], cap[j], cap[i], n, Color("c2baa5"),
				Color.WHITE, 0, 0, Rect2(0.1, 0.61, 0.07, 0.08))
			if i > 0 and i < 5:
				var up := (cap[j]-cap[0]).cross(cap[i]-cap[0]).normalized()
				_point(cap[0], up, SCARS, 0.11, 0.62, Color.WHITE, 0)
				_point(cap[i], up, SCARS, 0.17, 0.69, Color.WHITE, 0)
				_point(cap[j], up, SCARS, 0.14, 0.58, Color.WHITE, 0)

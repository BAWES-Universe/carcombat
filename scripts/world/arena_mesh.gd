extends RefCounted
class_name ArenaMesh

## Procedural meshes for the arena (issue #2 and set dressing). Everything is one ArrayMesh per
## shape, cached, so a container is still ONE draw call however many ribs it has.
## Winding: Godot treats clockwise as front-facing, so quads are emitted a,c,b / a,d,c.

static var _cache := {}


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		n = hint
	if n.dot(hint) < 0.0:
		var t := b
		b = d
		d = t
		n = -n
	n = n.normalized()
	st.set_normal(n)
	st.set_uv(Vector2(a.x + a.z, a.y)); st.add_vertex(a)
	st.set_uv(Vector2(c.x + c.z, c.y)); st.add_vertex(c)
	st.set_uv(Vector2(b.x + b.z, b.y)); st.add_vertex(b)
	st.set_uv(Vector2(a.x + a.z, a.y)); st.add_vertex(a)
	st.set_uv(Vector2(d.x + d.z, d.y)); st.add_vertex(d)
	st.set_uv(Vector2(c.x + c.z, c.y)); st.add_vertex(c)


static func _box(st: SurfaceTool, c: Vector3, s: Vector3) -> void:
	var h := s * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3: return c + Vector3(h.x * x, h.y * y, h.z * z)
	_quad(st, p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(1, -1, 1), Vector3.RIGHT)
	_quad(st, p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(-1, -1, 1), Vector3.LEFT)
	_quad(st, p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1), Vector3.UP)
	_quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), Vector3.DOWN)
	_quad(st, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), Vector3.BACK)
	_quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), Vector3.FORWARD)


## Shipping container with real trapezoid corrugation: `ribs` per long face, ribbed far end,
## door end with lock rods, corner posts and rails. ~1k tris, one surface.
static func container(size: Vector3, ribs: int = 12) -> ArrayMesh:
	var key := "c%s%d" % [str(size), ribs]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var dep := 0.06
	var post := 0.14
	var y0 := -hy + 0.13
	var y1 := hy - 0.11
	# long faces, corrugated along Z
	for side in [-1.0, 1.0]:
		var pts: Array = []
		var z0 := -hz + post
		var period := (size.z - 2.0 * post) / float(ribs)
		for r in ribs:
			var a := z0 + r * period
			pts.append(Vector2(a, 0.0))
			pts.append(Vector2(a + period * 0.18, dep))
			pts.append(Vector2(a + period * 0.55, dep))
			pts.append(Vector2(a + period * 0.73, 0.0))
		pts.append(Vector2(hz - post, 0.0))
		for i in pts.size() - 1:
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[i + 1]
			var x0: float = side * (hx - dep + p0.y)
			var x1: float = side * (hx - dep + p1.y)
			var mid := Vector3(side, 0.0, 0.0)
			_quad(st, Vector3(x0, y0, p0.x), Vector3(x1, y0, p1.x), Vector3(x1, y1, p1.x), Vector3(x0, y1, p0.x), mid)
	# far end (-Z): vertical corrugation along X
	var epts: Array = []
	var ex0 := -hx + post
	var eribs := 5
	var eper := (size.x - 2.0 * post) / float(eribs)
	for r in eribs:
		var a := ex0 + r * eper
		epts.append(Vector2(a, 0.0)); epts.append(Vector2(a + eper * 0.2, dep))
		epts.append(Vector2(a + eper * 0.55, dep)); epts.append(Vector2(a + eper * 0.75, 0.0))
	epts.append(Vector2(hx - post, 0.0))
	for i in epts.size() - 1:
		var q0: Vector2 = epts[i]
		var q1: Vector2 = epts[i + 1]
		var z0e: float = -(hz - dep + q0.y)
		var z1e: float = -(hz - dep + q1.y)
		_quad(st, Vector3(q0.x, y0, z0e), Vector3(q1.x, y0, z1e), Vector3(q1.x, y1, z1e), Vector3(q0.x, y1, z0e), Vector3.FORWARD)
	# door end (+Z): two flat leaves + 4 lock rods + hinges
	_quad(st, Vector3(-hx + post, y0, hz - 0.03), Vector3(hx - post, y0, hz - 0.03),
		Vector3(hx - post, y1, hz - 0.03), Vector3(-hx + post, y1, hz - 0.03), Vector3.BACK)
	for rx in [-0.75, -0.35, 0.35, 0.75]:
		_box(st, Vector3(rx * hx, 0.0, hz), Vector3(0.05, size.y - 0.3, 0.05))
		_box(st, Vector3(rx * hx + 0.06, -0.15, hz + 0.02), Vector3(0.10, 0.12, 0.04))
	_box(st, Vector3(0.0, 0.0, hz - 0.01), Vector3(0.03, size.y - 0.25, 0.06))
	# roof (slightly dished) + floor
	_box(st, Vector3(0.0, hy - 0.06, 0.0), Vector3(size.x - 0.1, 0.06, size.z - 0.1))
	_box(st, Vector3(0.0, -hy + 0.06, 0.0), Vector3(size.x - 0.05, 0.1, size.z - 0.05))
	# corner posts + top/bottom rails
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(st, Vector3(sx * (hx - post * 0.5), 0.0, sz * (hz - post * 0.5)), Vector3(post, size.y, post))
			# corner castings
			_box(st, Vector3(sx * (hx - 0.09), sz * 0.0 + hy - 0.07, sz * (hz - 0.09)), Vector3(0.19, 0.15, 0.19))
		_box(st, Vector3(sx * (hx - 0.07), hy - 0.06, 0.0), Vector3(0.14, 0.13, size.z))
		_box(st, Vector3(sx * (hx - 0.07), -hy + 0.07, 0.0), Vector3(0.14, 0.15, size.z))
	for sz in [-1.0, 1.0]:
		_box(st, Vector3(0.0, hy - 0.06, sz * (hz - 0.07)), Vector3(size.x, 0.13, 0.14))
		_box(st, Vector3(0.0, -hy + 0.08, sz * (hz - 0.07)), Vector3(size.x, 0.17, 0.14))
	st.generate_tangents()
	var m := st.commit()
	_cache[key] = m
	return m


## Jersey (New Jersey) concrete barrier profile extruded along Z, base on y=0.
static func jersey(length: float = 2.2) -> ArrayMesh:
	var key := "j%.2f" % length
	if _cache.has(key):
		return _cache[key]
	var prof: Array = [Vector2(0.31, 0.0), Vector2(0.31, 0.08), Vector2(0.20, 0.33), Vector2(0.09, 0.82),
		Vector2(-0.09, 0.82), Vector2(-0.20, 0.33), Vector2(-0.31, 0.08), Vector2(-0.31, 0.0)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hz := length * 0.5
	for i in prof.size() - 1:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[i + 1]
		var mid := (a + b) * 0.5
		var hint := Vector3(mid.x, mid.y - 0.3, 0.0).normalized()
		_quad(st, Vector3(a.x, a.y, -hz), Vector3(b.x, b.y, -hz), Vector3(b.x, b.y, hz), Vector3(a.x, a.y, hz), hint)
	for sz in [-1.0, 1.0]:
		for i in range(1, prof.size() - 2):
			var a2: Vector2 = prof[0]
			var b2: Vector2 = prof[i]
			var c2: Vector2 = prof[i + 1]
			_quad(st, Vector3(a2.x, a2.y, sz * hz), Vector3(b2.x, b2.y, sz * hz), Vector3(c2.x, c2.y, sz * hz),
				Vector3(c2.x, c2.y, sz * hz), Vector3(0, 0, sz))
	st.generate_tangents()
	var m := st.commit()
	_cache[key] = m
	return m


## Solid wedge that fills the space under a ramp slab (visual only). Low end at +Z.
static func wedge(width: float, length: float, rise: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := width * 0.5
	var hl := length * 0.5
	var lo0 := Vector3(-hw, 0.0, hl)
	var lo1 := Vector3(hw, 0.0, hl)
	var b0 := Vector3(-hw, 0.0, -hl)
	var b1 := Vector3(hw, 0.0, -hl)
	var t0 := Vector3(-hw, rise, -hl)
	var t1 := Vector3(hw, rise, -hl)
	_quad(st, lo0, lo1, t1, t0, Vector3(0, 1, 1).normalized())
	_quad(st, b0, b1, t1, t0, Vector3.FORWARD)
	_quad(st, lo0, b0, t0, t0, Vector3.LEFT)
	_quad(st, lo1, b1, t1, t1, Vector3.RIGHT)
	st.generate_tangents()
	return st.commit()

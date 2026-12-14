extends MultiMeshInstance3D

## Skid marks (issue #6): a fixed pool of MAX_QUADS flat quads in ONE MultiMesh, recycled as a
## ring buffer, so the mark count can never grow (no new nodes, one draw call). Marks are laid
## while the handbrake is held above ~30 km/h or the car is drifting, and fade over FADE_SECONDS.
## Colour follows the surface: dark rubber on concrete, darker sand ruts on sand.

const MAX_QUADS := 200
const FADE_SECONDS := 15.0
const MIN_SEG := 0.35
const WIDTH := 0.26
const MIN_KMH := 30.0

var car
var emitted_total := 0
var _ages := PackedFloat32Array()
var _active := 0
var _colors: Array[Color] = []
var _next := 0
var _last: Array = [null, null]


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.orientation = PlaneMesh.FACE_Y
	mm.mesh = q
	mm.instance_count = MAX_QUADS
	mm.visible_instance_count = 0
	multimesh = mm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _edge_texture()
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = -1
	material_override = mat
	_ages.resize(MAX_QUADS)
	_colors.resize(MAX_QUADS)


func _edge_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 32
	t.height = 4
	return t


func active_count() -> int:
	return _active


func _physics_process(delta: float) -> void:
	if car == null:
		return
	var marking: bool = car.grounded_wheels > 0 and (
		(car.handbrake and car.speed_kmh > MIN_KMH) or car.drifting)
	var rays: Array = car._wheels
	for side in 2:
		var ray: RayCast3D = rays[2 + side] if rays.size() > 2 + side else null
		if not marking or ray == null or not ray.is_colliding():
			_last[side] = null
			continue
		var p: Vector3 = ray.get_collision_point()
		var n: Vector3 = ray.get_collision_normal()
		if _last[side] == null:
			_last[side] = p
			continue
		var prev: Vector3 = _last[side]
		if prev.distance_to(p) < MIN_SEG:
			continue
		var c = ray.get_collider()
		var sand: bool = c != null and String(c.name) == "Ground"
		_emit(prev, p, n, Color(0.20, 0.14, 0.08, 0.55) if sand else Color(0.03, 0.03, 0.03, 0.75))
		_last[side] = p
	_fade(delta)


func _emit(a: Vector3, b: Vector3, n: Vector3, col: Color) -> void:
	var dir := b - a
	var length := dir.length()
	if length > 3.0:
		return  # teleport / respawn: don't draw a streak across the arena
	var z := dir / length
	var y := n.normalized()
	var x := y.cross(z).normalized()
	z = x.cross(y)
	var basis := Basis(x * WIDTH, y, z * (length + 0.05))
	var i := _next
	_next = (_next + 1) % MAX_QUADS
	multimesh.set_instance_transform(i, Transform3D(basis, (a + b) * 0.5 + y * 0.025))
	_ages[i] = 0.0
	_colors[i] = col
	multimesh.set_instance_color(i, col)
	_active = mini(_active + 1, MAX_QUADS)
	emitted_total += 1
	if multimesh.visible_instance_count < MAX_QUADS:
		multimesh.visible_instance_count += 1


func _fade(delta: float) -> void:
	# Only live quads are contiguous behind the cursor. The oldest
	# leave first. An idle field of 32 skips 6,400 checks every tick.
	for offset in _active:
		var i := posmod(_next - 1 - offset, MAX_QUADS)
		_ages[i] += delta
		if _ages[i] >= FADE_SECONDS:
			_active -= 1
		var c: Color = _colors[i]
		var k := clampf(1.0 - _ages[i] / FADE_SECONDS, 0.0, 1.0)
		multimesh.set_instance_color(i, Color(c.r, c.g, c.b, c.a * k))
	if _active == 0 and multimesh.visible_instance_count > 0:
		_next = 0
		multimesh.visible_instance_count = 0

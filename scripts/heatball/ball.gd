extends RigidBody3D
class_name HeatBall

## A light, solid ball. The solver handles the impulse, spin and bank shots. Keep low
## bumper contacts playable by limiting the loft on ground shots, never steering the shot.
signal struck(car: CarController, speed: float)

const RADIUS := 2.15
const MAX_SPEED := 54.0
const NEUTRAL := Color("ffbe22")
var last_touch: CarController
var remote_motion := false   ## A frozen network replica still carries a trail.
var _core := StandardMaterial3D.new()
var _ring: MeshInstance3D
var _light := OmniLight3D.new()
var _trail := CPUParticles3D.new()
var _touch_cd := 0.0


func _ready() -> void:
	mass = 94
	can_sleep = false
	continuous_cd = true
	gravity_scale = 1.85
	linear_damp = 0.17
	angular_damp = 0.45
	collision_layer = 4  # suspension rays and camera see through the ball
	collision_mask = 1
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = 0.71
	physics_material_override.friction = 0.36
	var shape := SphereShape3D.new()
	shape.radius = RADIUS
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)
	max_contacts_reported = 8
	contact_monitor = true
	body_entered.connect(_contact)
	_build_shell()
	_build_trail()
	_light.omni_range = 9.0
	_light.light_energy = 2.8
	add_child(_light)
	_tint(NEUTRAL)


func reset(p: Vector3) -> void:
	freeze = true
	transform = Transform3D(Basis.IDENTITY, p)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	last_touch = null
	_touch_cd = 0.0
	_tint(NEUTRAL)
	_trail.emitting = false
	_trail.restart()


func _contact(body: Node) -> void:
	if freeze or not body is CarController:
		return
	if body == last_touch and _touch_cd > 0:
		return
	last_touch = body
	_touch_cd = 0.15
	var speed := linear_velocity.length()
	if global_position.y < RADIUS + 0.6 and body.grounded_wheels >= 2 and linear_velocity.y > 0:
		linear_velocity.y = minf(linear_velocity.y, 4.0 + speed * 0.16)
	linear_velocity = linear_velocity.limit_length(MAX_SPEED)
	_tint(FurnaceBay.COLORS[body.get_meta("team")])
	struck.emit(body, linear_velocity.length())


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	_touch_cd -= state.step
	state.linear_velocity = state.linear_velocity.limit_length(MAX_SPEED)


func _process(_delta: float) -> void:
	_ring.global_position = Vector3(global_position.x, 0.08, global_position.z)
	_ring.scale = Vector3.ONE * (1.0 + global_position.y * 0.016)
	_trail.emitting = remote_motion or (not freeze and linear_velocity.length_squared() > 324.0)


func _tint(color: Color) -> void:
	_core.albedo_color = color
	_core.emission = color
	_light.light_color = color
	_trail.color = color


func _build_trail() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = RADIUS
	torus.outer_radius = RADIUS + 0.13
	torus.rings = 40
	torus.ring_segments = 5
	_ring = MeshInstance3D.new()
	_ring.top_level = true
	_ring.mesh = torus
	_ring.material_override = _core
	add_child(_ring)
	var mesh := SphereMesh.new()
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	_trail.mesh = mesh
	_trail.local_coords = false
	_trail.amount = 40
	_trail.lifetime = 0.25
	_trail.preprocess = _trail.lifetime
	_trail.gravity = Vector3.ZERO
	_trail.spread = 180
	_trail.initial_velocity_min = 1.0
	_trail.initial_velocity_max = 6.0
	_trail.scale_amount_curve = Curve.new()
	_trail.scale_amount_curve.add_point(Vector2(0, 1))
	_trail.scale_amount_curve.add_point(Vector2(1, 0))
	_trail.emitting = false
	add_child(_trail)


## Truncate an icosahedron at each third. Raised, bevelled ceramic hex plates and dark
## pentagonal vents sit over a luminous pressure vessel. Three materials, no imported mesh.
func _build_shell() -> void:
	_core.emission_enabled = true
	_core.emission_energy_multiplier = 2.7
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS * 0.924
	sphere.height = sphere.radius * 2
	sphere.material = _core
	var core := MeshInstance3D.new()
	core.mesh = sphere
	add_child(core)
	var verts: Array[Vector3] = []
	var phi := 1.618034
	for a in [-1, 1]:
		for b in [-phi, phi]:
			verts.append_array([Vector3(0, a, b), Vector3(b, 0, a), Vector3(a, b, 0)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		var v := verts[i]
		var pent := []
		for j in verts.size():
			var u := verts[j]
			if not is_equal_approx(v.distance_to(u), 2.0):
				continue
			pent.append(v.lerp(u, 1.0 / 3))
			if j < i:
				continue
			for k in range(j + 1, verts.size()):
				var w := verts[k]
				if is_equal_approx(w.distance_to(u), 2.0) and is_equal_approx(w.distance_to(v), 2.0):
					_plate(st, [v * 2 + u, u * 2 + v, u * 2 + w, w * 2 + u, w * 2 + v, v * 2 + w], false)
		_plate(st, pent, true)
	var panels := MeshInstance3D.new()
	panels.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.34
	mat.metallic = 0.23
	panels.material_override = mat
	add_child(panels)


func _plate(st: SurfaceTool, points: Array, vent: bool) -> void:
	var n := Vector3.ZERO
	for p in points:
		n += p
	n = n.normalized()
	var ref: Vector3 = (points[0] as Vector3).slide(n)
	var angle := func(p: Vector3): return ref.signed_angle_to(p.slide(n), n)
	points.sort_custom(func(a, b): return angle.call(a) < angle.call(b))
	for i in points.size():
		var a: Vector3 = points[i].normalized().lerp(n, 0.045).normalized() * RADIUS
		var b: Vector3 = points[i - 1].normalized().lerp(n, 0.045).normalized() * RADIUS
		var c := n * RADIUS
		var aa := a.lerp(c, 0.14).normalized() * RADIUS * 1.01
		var bb := b.lerp(c, 0.14).normalized() * RADIUS * 1.01
		st.set_color(Color("293350"))
		ArenaMesh._quad(st, a, b, bb, aa, n)
		st.set_color(Color("101629") if vent else Color("fff4cf"))
		ArenaMesh._quad(st, aa, bb, bb.lerp(c, 0.58) if vent else c, aa.lerp(c, 0.58) if vent else c, n)

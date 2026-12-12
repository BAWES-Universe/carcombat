extends MultiMeshInstance3D

## The weave lifts off the pad and streams to the receiving car. One short-lived
## instanced draw, no lights, physics bodies or match RNG. Shared by all cameras.
const COUNT := 18
const DURATION := 0.44
var receiver: Node3D
var age := 0.0


func start(car: Node3D, origin: Vector3, tint: Color) -> void:
	receiver = car
	global_position = origin
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shard := PrismMesh.new()
	shard.size = Vector3(0.11, 0.15, 0.53)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission = tint
	mat.emission_energy_multiplier = 1.8
	shard.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = shard
	multimesh.instance_count = COUNT
	for i in COUNT:
		multimesh.set_instance_color(i, tint.lightened(0.88 if i % 3 == 0 else 0.2))
	_process(0.0)


func _process(dt: float) -> void:
	age += dt
	if age >= DURATION or not is_instance_valid(receiver):
		queue_free()
		return
	var near := to_local(receiver.global_position + Vector3.UP * 0.6)
	var phase := age / DURATION
	for i in COUNT:
		var t := clampf(phase * 1.25 - 0.12 * (i % 3), 0, 1)
		var angle := TAU * i / COUNT + t * 1.3
		var offset := Vector3(cos(angle), 0, sin(angle)) * (2.1 + sin(t * PI))
		var v := offset.lerp(near, t * t)
		v.y += 0.19 + sin(t * PI) * (1.0 + (i % 4) * 0.39)
		var direction := (near - v).normalized()
		if direction == Vector3.ZERO:
			direction = Vector3.UP
		var b := Basis.looking_at(direction, Vector3.FORWARD if absf(direction.y) > 0.98 else Vector3.UP)
		var size := maxf(0.001, sin(t * PI))
		multimesh.set_instance_transform(i, Transform3D(b.scaled_local(Vector3(size, size, size * (1.0 + near.length() * 0.12))), v))

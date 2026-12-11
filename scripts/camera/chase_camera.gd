extends Camera3D

## Smoothed chase camera with speed-based FOV. Attach to a Camera3D and set `target`.

@export var target: Node3D
@export var distance := 6.6
@export var height := 2.8
@export var look_ahead := 7.0
@export var look_height := 1.0
@export var pos_lerp := 7.0
@export var fov_base := 68.0
@export var fov_per_ms := 0.22
@export var shake_decay := 4.0
## Camera collision: keep a clear line from just above the car to the camera so it never ends up
## inside a container. Static world only (moving cars / debris are ignored).
@export var collide := true
@export var collide_margin := 0.35

var shake := 0.0
var _look := Vector3.ZERO
var _noise := FastNoiseLite.new()
var _pull := 1.0   ## fraction of the full boom length currently in use

func _ready() -> void:
	top_level = true
	fov = fov_base
	near = 0.1
	far = 400.0
	_noise.frequency = 0.9
	if target:
		_look = target.global_position

func _physics_process(delta: float) -> void:
	if target == null:
		return

	var body := target as RigidBody3D
	var speed := 0.0
	if body:
		speed = body.linear_velocity.length()

	var t := target.global_transform
	var desired := t.origin + t.basis.z * distance + Vector3.UP * height
	var follow := 1.0 - exp(-pos_lerp * delta)
	global_position = global_position.lerp(desired, follow)
	if collide:
		_resolve_collision(t.origin + Vector3.UP * 1.3, delta)

	var look_target := t.origin + Vector3.UP * look_height - t.basis.z * look_ahead
	_look = _look.lerp(look_target, 1.0 - exp(-pos_lerp * 1.4 * delta))

	if shake > 0.001:
		var n := Vector3(
			_noise.get_noise_2d(shake * 100.0, 0.0),
			_noise.get_noise_2d(0.0, shake * 100.0),
			_noise.get_noise_2d(shake * 50.0, shake * 50.0)
		)
		global_position += n * shake * 0.6
		shake = maxf(shake - shake_decay * delta, 0.0)

	look_at(_look, Vector3.UP)
	fov = lerpf(fov, fov_base + speed * fov_per_ms, 1.0 - exp(-3.0 * delta))

func _resolve_collision(pivot: Vector3, delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var to_cam := global_position - pivot
	var full := to_cam.length()
	if full < 0.5:
		return
	var dir := to_cam / full
	var exclude: Array[RID] = []
	if target is CollisionObject3D:
		exclude.append((target as CollisionObject3D).get_rid())
	var allowed := full
	for _i in 4:
		var q := PhysicsRayQueryParameters3D.create(pivot, pivot + dir * (full + collide_margin), 1)
		q.exclude = exclude
		var h := space.intersect_ray(q)
		if h.is_empty():
			break
		if h.collider is RigidBody3D:   # other cars, debris: look through them
			exclude.append(h.rid)
			continue
		allowed = maxf(pivot.distance_to(h.position) - collide_margin, 0.8)
		break
	var want := allowed / full
	# Snap in immediately (never show the inside of a wall), ease back out.
	_pull = want if want < _pull else lerpf(_pull, want, 1.0 - exp(-3.0 * delta))
	global_position = pivot + dir * full * _pull


func add_shake(amount: float) -> void:
	shake = minf(shake + amount, 1.5)

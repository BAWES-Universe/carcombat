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

var shake := 0.0
var _look := Vector3.ZERO
var _noise := FastNoiseLite.new()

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

func add_shake(amount: float) -> void:
	shake = minf(shake + amount, 1.5)

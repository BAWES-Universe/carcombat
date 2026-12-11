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

## Kill-cam (#18): when the player dies, frame the blast and the killer instead of following the wreck.
const KC_MAX_S := 3.0          ## hard cap; the respawn normally ends it first
const KC_FOV := 56.0
var kc_active := false
var _kc_t := 0.0
var _kc_center := Vector3.ZERO
var _kc_killer: Node3D = null
var _kc_base := 0.0            ## bearing (radians) of the camera around the blast, killer-opposite side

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

	if kc_active:
		_kill_cam_step(delta)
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


## Start the death shot: orbit the blast from the far side so the fireball sits in front of the
## killer. `killer` may be null (fell out of the world / self-inflicted): then it just orbits.
func start_kill_cam(center: Vector3, killer: Node3D = null) -> void:
	kc_active = true
	_kc_t = 0.0
	_kc_center = center
	_kc_killer = killer if (killer != null and is_instance_valid(killer)) else null
	var away := Vector3(global_position.x - center.x, 0.0, global_position.z - center.z)
	if _kc_killer:
		var k := _kc_killer.global_position
		var d := Vector3(center.x - k.x, 0.0, center.z - k.z)
		if d.length() > 3.0:
			away = d
	if away.length() < 0.1:
		away = Vector3.BACK
	_kc_base = atan2(away.z, away.x)


## Back to the chase shot. `snap` cuts straight behind the (respawned) car instead of flying there.
func end_kill_cam(snap := true) -> void:
	if not kc_active:
		return
	kc_active = false
	_kc_killer = null
	if snap and target:
		var t := target.global_transform
		global_position = t.origin + t.basis.z * distance + Vector3.UP * height
		_look = t.origin + Vector3.UP * look_height - t.basis.z * look_ahead
		_pull = 1.0
		look_at(_look, Vector3.UP)


func _kill_cam_step(delta: float) -> void:
	_kc_t += delta
	if _kc_t > KC_MAX_S:
		end_kill_cam(true)
		return
	var k := clampf(_kc_t / 2.0, 0.0, 1.0)
	# Slow sweep round the wreck, pulling out as it burns.
	var ang := _kc_base + lerpf(0.75, -0.25, k)
	var radius := lerpf(10.5, 15.0, k)
	var h := lerpf(3.2, 5.5, k)
	var want := _kc_center + Vector3(cos(ang) * radius, h, sin(ang) * radius)
	global_position = global_position.lerp(want, 1.0 - exp(-5.0 * delta))
	if collide:
		_resolve_collision(_kc_center + Vector3.UP * 1.3, delta)
	# Look at the blast, leaning toward the killer so both are in frame.
	var focus := _kc_center + Vector3.UP * 1.8
	if _kc_killer and is_instance_valid(_kc_killer):
		focus = focus.lerp(_kc_killer.global_position + Vector3.UP * 1.0, 0.3)
	_look = _look.lerp(focus, 1.0 - exp(-8.0 * delta))
	if shake > 0.001:
		global_position += Vector3(_noise.get_noise_2d(shake * 100.0, 0.0), _noise.get_noise_2d(0.0, shake * 100.0),
			_noise.get_noise_2d(shake * 50.0, shake * 50.0)) * shake * 0.6
		shake = maxf(shake - shake_decay * delta, 0.0)
	look_at(_look, Vector3.UP)
	fov = lerpf(fov, KC_FOV, 1.0 - exp(-3.0 * delta))

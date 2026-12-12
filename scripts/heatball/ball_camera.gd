extends "res://scripts/camera/chase_camera.gd"
class_name BallCamera

## Independent ball/chase toggle per seat. Orbit around the driver (never lerp through
## the car when the ball crosses over it), and borrow chase cam's wall retraction.
var ball: HeatBall
var controls: SeatInput
var split := false
var _toggle_was := false
var _pitch := 0.0
var _yaw := 0.0


func snap() -> void:
	center_mouse()
	_wake.clear()
	var f := -target.global_basis.z
	_yaw = atan2(-f.x, -f.z)
	_pull = 1.0
	_pitch = 0
	_follow(0.0)


func _physics_process(delta: float) -> void:
	var toggle := controls.cam_button()
	if toggle and not _toggle_was:
		center_mouse()
		target_cam = not target_cam
	_toggle_was = toggle
	_follow(delta)


func _follow(delta: float) -> void:
	var p := target.global_position
	var d := ball.global_position - p
	var flat := Vector2(d.x, d.z).length()
	var f := -target.global_basis.z
	if target_cam:
		if flat > 2.0:
			f = d
		else:
			f = Vector3.ZERO
	if Vector2(f.x, f.z).length() > 0.25:
		_yaw = lerp_angle(_yaw, atan2(-f.x, -f.z), 1.0 - exp(-10.0 * delta))
	var aim := atan2(d.y - 1.0, flat + 9.0) if target_cam else 0.0
	_pitch = lerpf(_pitch, clampf(aim, -0.22, 0.82), 1.0 - exp(-6.0 * delta))
	var dir := Vector3.FORWARD.rotated(Vector3.UP, _yaw)
	var speed: float = target.linear_velocity.length()
	var pivot := p + Vector3.UP * 1.1
	global_position = pivot - dir * ((9.0 if split else 7.7) + speed * 0.035)
	global_position.y += maxf(0.45, 2.45 - 5.0 * _pitch)
	global_position.y = maxf(global_position.y, 1.0)
	_apply_orbit(pivot, speed, delta)
	_resolve_collision(pivot, delta)
	var focus := pivot + dir * maxf(_pull * 5.8, 1.0) + Vector3.UP * (_pitch * 7.0)
	focus.y -= 0.65 if split else 0.85
	if shake > 0:
		focus.x += _noise.get_noise_2d(0, shake * 70) * shake
		focus.y += _noise.get_noise_2d(shake * 70, 0) * shake
		shake = maxf(0.0, shake - 3.0 * delta)
	look_at(_orbit * focus, Vector3.UP)
	var extra := _wake.advance(self, target as CarController, delta)
	var gain := 0.0 if UserSettings.reduced_motion else minf(9.0, speed * 0.16)
	fov = (53.0 if split else 70.0) + gain + extra * (0.50 if split else 0.76)

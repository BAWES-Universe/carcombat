extends RefCounted

## Each locally simulated body has an independent server correction stream.
## Nothing in this class is shared between identities, even on one screen.
var link: NetSession
var person: Combatant
var camera: Camera3D
var speed_level := -1
var sent := 0
var snaps := 0
var _pose := Transform3D.IDENTITY
var _spawn_seq := -1
var _corr_seq := -1
var _reanchor := false
var _out_time := -1.0


func _init(session: NetSession, driver: Combatant) -> void:
	link = session
	person = driver
	person.spawn_provider = spawn_pose


func spawn_pose(_who) -> Transform3D:
	return _pose


func forget_pose() -> void:
	_reanchor = true


func sync_pose(row, survival: bool) -> bool:
	var spawned: bool = row.spawn_seq != _spawn_seq
	var corrected: bool = _reanchor or (row.correction_seq != _corr_seq and _corr_seq >= 0)
	if survival and not person.alive:
		return false   # A delayed correction must never revive a Dust Crown elimination.
	_spawn_seq = row.spawn_seq
	_corr_seq = row.correction_seq
	_reanchor = false
	if not (spawned or corrected):
		return false
	snaps += 1
	var p := Vector3(row.x, row.y, row.z)
	var q := Quaternion(row.qx, row.qy, row.qz, row.qw).normalized()
	_pose = Transform3D(Basis(q), p)
	if spawned and not person.alive:
		person.respawn()
	person.car.global_transform = _pose
	person.car.linear_velocity = Vector3.ZERO if spawned else Vector3(row.vx, row.vy, row.vz)
	person.car.angular_velocity = Vector3.ZERO
	if spawned and camera and camera.has_method("snap_to_target"):
		camera.snap_to_target()
	return true


func apply_speed() -> void:
	var car := person.car as CarController
	if not car.has_meta("base_max_speed"):
		car.set_meta("base_max_speed", car.max_speed)
	var stats := OnlineLobby.stats(str(person.get_meta("net_car", "balanced")))
	car.max_speed = float(car.get_meta("base_max_speed")) * float(stats.speed) * (1.0 + 0.05 * maxi(speed_level, 0))


func update_speed() -> void:
	if not link.mp_id:
		return
	var up = link.upgrades()
	var level: int = int(up.speed) if up else 0
	if level != speed_level:
		speed_level = level
		apply_speed()


## A teleport through the boundary would be rejected by the server. Report
## the KO and only use the old clamp fallback if the server doesn't answer.
func check_boundary(delta: float) -> bool:
	var p: Vector3 = person.car.global_position
	var out := p.y < ArenaBounds.kill_y or Vector2(p.x, p.z).length() > ArenaBounds.radius + 6.0
	if not out or not person.alive:
		_out_time = -1.0
	elif _out_time < 0.0:
		_out_time = 0.0
		link.report_self_destruct()
		person.car.input_enabled = false
		return true
	else:
		_out_time += delta
		if _out_time > 2.0:
			ArenaBounds.clamp_body(person.car)
			person.car.input_enabled = true
			_out_time = -1.0
	return false

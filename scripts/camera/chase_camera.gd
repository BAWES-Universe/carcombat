extends Camera3D

## Smoothed chase camera with speed-based FOV. Attach to a Camera3D and set `target`.

@export var target: Node3D
## Rocket League-style chase cam (#34). RL pro defaults: FOV 110 (horizontal), distance 270 uu,
## height 100 uu, angle -3, stiffness 0.35-0.45, swivel 4-6. Scaled to our 4.45 m car.
@export var distance := 7.8
@export var height := 2.7
@export var look_ahead := 7.0
@export var look_height := 1.0
@export var angle_deg := -3.0        ## extra downward tilt of the view (RL "angle")
@export var pos_lerp := 7.0
@export var stiffness := 0.4         ## RL: lower = the camera falls back further at speed
@export var heading_rate := 7.0      ## 1/s: how fast the camera swings round behind the car
@export var swivel_speed := 4.4      ## rad/s at full stick, before player sensitivity
@export var fov_base := 74.0         ## vertical FOV; 74 = ~106 deg horizontal at 16:9 (RL 110)
@export var fov_per_ms := 0.12
@export var fov_max := 86.0
@export var shake_decay := 4.0
## Target cam (RL ball cam analogue): keeps the nearest enemy in front of the camera.
@export var target_cam_range := 140.0
## The camera stays with its owner even when spectating a different car.
var seat_controls: LocalCarInput
var controls_enabled := false
## Only this seat's open chart can borrow free look for placing a pin.
var map_focus: Control
const STICK_DEADZONE := 0.18
var _rear := false
var _boom := Vector3.INF
var target_cam := false
var target_enemy: Node3D = null
var _heading := Vector3.FORWARD
var _mouse_yaw := 0.0
var _mouse_pitch := 0.0
var _mouse_hold := 0.0
var _orbit := Transform3D.IDENTITY
## Camera collision: keep a clear line from just above the car to the camera so it never ends up
## inside a container. Static world only (moving cars / debris are ignored).
@export var collide := true
@export var collide_margin := 0.35

var _wake := preload("res://scripts/camera/speed_wake.gd").new()
var _speed_fov := 0.0
var _call_in := 0.0
var _call_delay := 0.0
var _call_out := 0.0
var _call_target := 0
var _call_style := ""
var _call_encore := false
var _sweep := Vector3.ZERO
var _bank := 0.0
var shake := 0.0
var _hold_until := 0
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


# A broadcast cut owns a camera, never the survivor's input. The unmodified
# driving FOV, chase arm and target mode are restored when the owner returns.
var watching := false
var wide_view := false
var _crane := 0.0
var _wide_mix := 0.0
var _kc_from := 0.0
var _watched_tag: Label3D


# A bot's floating plate would sit right over its roof from above. Keep
# that plate visible to the other player unless both follow the same bot.
# The default world layer is 1. Layers 17 and 18 are seat-local exclusions.
func _subject_plate(subject: Node3D) -> void:
	var seat := seat_controls.seat if seat_controls else 0
	var own := 1 << (16 + seat)
	var other := 1 << (17 - seat)
	if is_instance_valid(_watched_tag):
		_watched_tag.layers = other if _watched_tag.layers == 0 else 1
	var combat := subject.get_node_or_null("Combat") as Combatant if subject else null
	_watched_tag = combat._tag if combat else null
	set_cull_mask_value(17 + seat, not is_instance_valid(_watched_tag))
	if is_instance_valid(_watched_tag):
		_watched_tag.layers = 0 if _watched_tag.layers == other else own


func _exit_tree() -> void:
	if is_instance_valid(_watched_tag):
		_subject_plate(null)


func watch_car(subject: Node3D) -> void:
	end_kill_cam(false)
	watching = true
	target = subject
	_subject_plate(subject)
	_hold_until = 0
	shake = 0.0
	snap_to_target()
	_crane = 0.0
	_wide_mix = float(wide_view)
	_watch_step(0.0)


func return_to_driver(driver: Node3D) -> void:
	if watching:
		_subject_plate(null)
	watching = false
	wide_view = false
	_crane = 0.0
	kc_active = false
	_kc_killer = null
	target = driver
	_speed_fov = fov_base
	fov = fov_base
	snap_to_target()


func _watch_step(delta: float) -> void:
	# Keep the subject on the lower third, even when a bot reverses,
	# teleports between distant spawns or rolls across a ridge. Ease yaw,
	# never the arm's endpoints, which would swing through the chassis.
	var forward := -target.global_basis.z
	forward.y = 0.0
	if forward.length_squared() > 0.1:
		var yaw := _heading.signed_angle_to(forward, Vector3.UP)
		_heading = _heading.rotated(Vector3.UP, yaw * (1.0 - exp(-4.3 * delta))).normalized()
	_rear = false
	if delta > 0.0 and controls_enabled and seat_controls and not is_instance_valid(map_focus):
		_rear = seat_controls.pressed("cam_rear")
		if seat_controls.tapped("cam_target"):
			wide_view = not wide_view
			center_mouse()
		elif seat_controls.tapped("cam_center"):
			center_mouse()
		elif not _rear:
			_stick_look(seat_controls.look_vector(), delta)
	_wide_mix = lerpf(_wide_mix, float(wide_view), 1.0 if UserSettings.reduced_motion else 1.0 - exp(-5.0 * delta))
	var pivot := target.global_position + Vector3.UP * 1.05
	global_position = pivot - _heading * lerpf(14.5, 21.5, _wide_mix) + Vector3.UP * lerpf(5.2, 13.0, _wide_mix)
	_apply_orbit(pivot, 0.0, delta)
	_broadcast_collision(pivot, delta)
	look_at(pivot, Vector3.UP)
	rotate_object_local(Vector3.RIGHT, deg_to_rad(5.0))
	fov = lerpf(58.0, 62.0, _wide_mix)


# If the usual boom would retract into the driver, try looking over the
# obstruction. A tunnel ceiling can still force a short shot. Retain the
# longer clear boom in that case. The extra ray is only needed near cover.
func _broadcast_collision(pivot: Vector3, delta: float, driving := false) -> void:
	if not collide:
		return
	var arm := global_position - pivot
	var length := arm.length()
	if length < 0.5 or Vector2(arm.x, arm.z).length_squared() < 0.001:
		return
	var flat := Vector3(arm.x, 0, arm.z).normalized()
	var elevation := asin(clampf(arm.y / length, -1.0, 1.0))
	var previous := _pull
	_pull = 1.0
	_resolve_collision(pivot, delta)
	var obstructed := _pull < (0.43 if driving else 0.63)
	if driving and not obstructed and _crane <= 0.0 and _pull > previous:
		_pull = lerpf(previous, _pull, 1.0 - exp(-3.0 * delta))
		global_position = pivot + arm * _pull
	if not obstructed and _crane <= 0.0:
		return
	# Always probe the normal boom first. Easing down until the ray hits
	# the very same wall again would cause a repeated, distracting bounce.
	var clipped := global_position
	var normal_pull := _pull
	var high := deg_to_rad(69.0) if obstructed else move_toward(_crane, 0.0, 1.3 * delta)
	if high <= elevation:
		_crane = 0.0
		return
	global_position = pivot + (flat * cos(high) + Vector3.UP * sin(high)) * length
	_pull = 1.0
	_resolve_collision(pivot, delta)
	if global_position.distance_to(pivot) + 0.01 >= clipped.distance_to(pivot):
		_crane = high
	else:
		global_position = clipped
		_pull = normal_pull
		_crane = 0.0


# Pan around the wreck without crossing its centre on a head-on KO.
# Limit the killer's influence so a long-range hit cannot pull the wreck
# or the surrounding battle out of the shot.
func _split_kill_step(delta: float) -> void:
	var eased := smoothstep(0.0, 1.1, _kc_t)
	var angle := _kc_from if UserSettings.reduced_motion else lerp_angle(_kc_from, _kc_base + 0.3, eased)
	var origin := _kc_center + Vector3.UP * 1.3
	var radius := 15.0 if UserSettings.reduced_motion else lerpf(12.0, 16.5, eased)
	global_position = origin + Vector3(cos(angle) * radius, 0.43 * radius, sin(angle) * radius)
	_broadcast_collision(origin, delta)
	var focus := origin
	if is_instance_valid(_kc_killer):
		focus += (_kc_killer.global_position - _kc_center).limit_length(13.0) * 0.26
	look_at(focus, Vector3.UP)
	fov = 59.0


func _ready() -> void:
	top_level = true
	add_child(_wake)
	_speed_fov = fov_base
	fov = fov_base
	near = 0.1
	far = 400.0
	if MapRegistry.current and MapRegistry.current.id in ["wafra", "jal"]:
		far = 850.0 if PostFX.quality() == "performance" else 1200.0
		if MapRegistry.current.id == "jal":
			far = 1100.0 if PostFX.quality() == "performance" else 1700.0
	_noise.frequency = 0.9
	if target:
		_look = target.global_position
		var f := -target.global_transform.basis.z
		if Vector2(f.x, f.z).length() > 0.2:
			_heading = Vector3(f.x, 0.0, f.z).normalized()

## Local hitstop (online): freeze the view for `secs` of real time without touching the sim.
func hold(secs: float) -> void:
	_hold_until = Time.get_ticks_msec() + int(secs * 1000.0)


## Free look rotates the whole smoothed rig around the driver. Never change
## vehicle heading, aim, lock selection or the other seat's controller state.
func mouse_look(pixels: Vector2) -> void:
	if is_instance_valid(map_focus):
		map_focus.pan_pointer(pixels)
		return
	if kc_active or _rear or pixels.is_zero_approx():
		return
	var motion := pixels * deg_to_rad(0.12) * UserSettings.mouse_sensitivity
	_orbit_motion(motion, UserSettings.mouse_invert_y, 0.85)


## Use the same orbit for all devices. Keep the full 360° sweep on pad,
## with a circular deadzone, fine centre control and a fast outer sweep.
func _stick_look(stick: Vector2, delta: float) -> void:
	var amount := stick.length()
	if amount <= STICK_DEADZONE:
		return
	var travel := (minf(1.0, amount) - STICK_DEADZONE) / (1.0 - STICK_DEADZONE)
	var response := travel * lerpf(0.35, 1.0, travel)
	var motion := stick / amount * response * swivel_speed * UserSettings.stick_sensitivity * delta
	motion.y *= 0.42
	_orbit_motion(motion, UserSettings.stick_invert_y, 0.45)


func _orbit_motion(motion: Vector2, inverted: bool, delay: float) -> void:
	_mouse_yaw = wrapf(_mouse_yaw - motion.x, -PI, PI)
	_mouse_pitch = clampf(_mouse_pitch + (-motion.y if inverted else motion.y),
		deg_to_rad(-14.0), deg_to_rad(45.0))
	_mouse_hold = delay


func _view_input(controls: LocalCarInput, delta: float) -> void:
	_rear = false
	if not controls_enabled or not controls:
		return
	_rear = controls.pressed("cam_rear")
	var toggle := controls.tapped("cam_target")
	if toggle:
		target_cam = not target_cam
	if controls.tapped("cam_center") or toggle:
		center_mouse()
	elif not _rear and not is_instance_valid(map_focus):
		_stick_look(controls.look_vector(), delta)


func center_mouse() -> void:
	_mouse_yaw = 0.0
	_mouse_pitch = 0.0
	_mouse_hold = 0.0


## Rotate before the boom raycast so a quick 180 never cuts through a wall.
## Hold still to scout. Once moving, ease back to the selected chase/track view.
func _apply_orbit(pivot: Vector3, speed: float, delta: float) -> void:
	_orbit = Transform3D.IDENTITY
	if not _rear and _mouse_yaw == 0.0 and _mouse_pitch == 0.0:
		return
	if not _rear:
		_mouse_hold -= delta
	if not _rear and _mouse_hold <= 0.0 and speed > 2.0:
		var retain := exp(-4.5 * delta)
		_mouse_yaw *= retain
		_mouse_pitch *= retain
		if absf(_mouse_yaw) + absf(_mouse_pitch) < 0.001:
			center_mouse()
			return
	var forward := pivot - global_position
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		return
	var turn: Basis
	if _rear:
		# A glance is always behind the car, even when tracking the ball
		# or another driver. Preserve the scout angle for the release.
		var back := target.global_basis.z
		back.y = 0.0
		var angle := forward.signed_angle_to(back, Vector3.UP) if back.length() > 0.2 else PI
		turn = Basis(Vector3.UP, angle)
	else:
		var right := forward.cross(Vector3.UP).normalized()
		turn = Basis(Vector3.UP, _mouse_yaw) * Basis(right, -_mouse_pitch)
	_orbit = Transform3D(turn, pivot - turn * pivot)
	global_position = _orbit * global_position


func _physics_process(delta: float) -> void:
	if Time.get_ticks_msec() < _hold_until:
		return
	if target == null:
		_wake.clear()
		return

	if watching:
		_watch_step(delta)
		return

	if kc_active:
		_kill_cam_step(delta)
		return

	# Never feed wall retraction, shake or free look back into the spring.
	if _boom.is_finite():
		global_position = _boom
	var body := target as RigidBody3D
	var speed := 0.0
	if body:
		speed = body.linear_velocity.length()
	_view_input(seat_controls, delta)
	target_enemy = _nearest_enemy() if target_cam else null

	var t := target.global_transform
	# Heading is yaw-only: flips, air rolls and wall rides never roll or pitch the camera.
	var flat := Vector3(-t.basis.z.x, 0.0, -t.basis.z.z)
	if body and body.get("airborne") and speed > 6.0:
		var vflat := Vector3(body.linear_velocity.x, 0.0, body.linear_velocity.z)
		if vflat.length() > 6.0 and flat.length() < 0.5:
			flat = vflat
	# Track with the same angular spring as chase. A linear blend between
	# opposite camera positions passes right through the driver's seat.
	var rise := 0.0
	if target_enemy:
		var offset := target_enemy.global_position - t.origin
		flat = Vector3(offset.x, 0, offset.z)
		rise = clampf(offset.y * look_ahead / maxf(flat.length(), 1.0), -2.0, 3.0)
	if flat.length() > 0.2:
		# Planar steering has a known axis. A 3D slerp loses precision near a 180° turn.
		var yaw := _heading.signed_angle_to(flat, Vector3.UP)
		_heading = _heading.rotated(Vector3.UP, yaw * (1.0 - exp(-heading_rate * delta))).normalized()

	var dist := distance * (1.0 + (1.0 - stiffness) * clampf(speed / 60.0, 0.0, 1.0) * 0.35)
	var desired := t.origin - _heading * dist + Vector3.UP * (height + (0.6 if target_enemy else 0.0))
	var look_target := t.origin + Vector3.UP * (look_height + rise) + _heading * look_ahead
	look_target += Vector3.UP * (tan(deg_to_rad(angle_deg)) * look_ahead)
	# Feed the car's velocity forward so the lag is only from acceleration and turning: at 220 km/h
	# a plain lerp trailed ~9 m and the car shrank to a dot mid-aerial.
	if body:
		global_position += body.linear_velocity * delta
		_look += body.linear_velocity * delta
	var follow := 1.0 - exp(-pos_lerp * delta)
	global_position = global_position.lerp(desired, follow)
	_boom = global_position
	var split: bool = seat_controls is SeatInput and seat_controls.split
	var strength := 0.56 if split else 1.0
	var lens := _focus_offset(delta)
	if _sweep != Vector3.ZERO:
		global_position += (_heading.cross(Vector3.UP) * _sweep.x + Vector3.UP * _sweep.y + _heading * _sweep.z) * strength
	var pivot := t.origin + Vector3.UP * 1.3
	_apply_orbit(pivot, speed, delta)
	if collide:
		if split:
			# A low wall against the boot used to put a split camera
			# inside the car. Carry the view above it until the lane clears.
			_broadcast_collision(pivot, delta, true)
		else:
			_resolve_collision(pivot, delta)

	_look = _look.lerp(look_target, 1.0 - exp(-pos_lerp * 1.4 * delta))

	if shake > 0.001:
		var n := Vector3(
			_noise.get_noise_2d(shake * 100.0, 0.0),
			_noise.get_noise_2d(0.0, shake * 100.0),
			_noise.get_noise_2d(shake * 50.0, shake * 50.0)
		)
		global_position += n * shake * 0.6
		shake = maxf(shake - shake_decay * delta, 0.0)

	var aim := _orbit * _look
	if split and _crane > 0.0:
		aim = aim.lerp(pivot, smoothstep(0.22, 1.15, _crane) * 0.90)
	look_at(aim, Vector3.UP)
	if _bank:
		rotate_object_local(Vector3.BACK, _bank * strength)
	# A short lift for each shot, local to this seat. The camera spring
	# and the physical aim direction are unaffected.
	var gun := target.get_node_or_null("Combat") as Combatant
	if gun and gun.alive and not UserSettings.reduced_motion and not _rear:
		var pulse := clampf(gun.get_mg_cooldown() * gun.mg_rate, 0.0, 1.0)
		rotate_object_local(Vector3.RIGHT, 0.0029 * pulse * pulse)
	var extra := _wake.advance(self, target as CarController, delta)
	var gain := 0.0 if UserSettings.reduced_motion else speed * fov_per_ms
	_speed_fov = lerpf(_speed_fov, minf(fov_base + gain, fov_max), 1.0 - exp(-3.0 * delta))
	var base_fov := minf(fov_max, _speed_fov + extra * (0.7 if split else 1.0))
	fov = minf(base_fov + lens * strength, fov_max + 3.0)


## The car and the camera spring run at the regular rate. Move the lens on a
## separate arm, after the spring and before collision. Input can cut the shot.
const RELEASE := 2.88


func signature_focus(delay: float, style := "hero") -> void:
	if not target or kc_active or UserSettings.reduced_motion:
		return
	_call_target = target.get_instance_id()
	_call_in = delay
	_call_delay = delay
	_call_style = style
	_call_encore = false
	_call_out = 0.0 if delay > 0 else RELEASE
	if delay <= 0:
		add_shake(0.42)


## A confirmed finish or a multi-car hit unlocks the crane move. Never
## restart a shot after an input cut, death, or while the viewer changes.
func signature_encore() -> void:
	if _call_target and _call_out > RELEASE - 0.5:
		_call_encore = true


func clear_signature_focus() -> void:
	_call_target = 0
	_call_encore = false
	_sweep = Vector3.ZERO
	_bank = 0


func _focus_offset(delta: float) -> float:
	_sweep = Vector3.ZERO
	_bank = 0.0
	if _call_target == 0:
		return 0.0
	if UserSettings.reduced_motion or not is_instance_valid(target) or _call_target != target.get_instance_id() \
			or _rear or target_cam or _mouse_hold > 0 or _mouse_yaw != 0.0 or _mouse_pitch != 0.0 or is_instance_valid(map_focus):
		clear_signature_focus()
		return 0.0

	# X is a lateral slide, Y is a crane, Z pushes the dolly forward.
	var inward := _call_style == "toxic"
	var sign_x := -1.0 if inward or _call_style == "police" else 1.0
	if _call_in > 0:
		_call_in = maxf(0, _call_in - delta)
		var t := 1.0 - _call_in / _call_delay
		var close := smoothstep(0.0, 0.68, t) * (1.0 - smoothstep(0.76, 1.0, t))
		_sweep = Vector3(0.91 * sign_x, -0.68, 2.13) * close
		_bank = deg_to_rad(-1.48) * sign_x * close
		return -8.0 * close
	if _call_out > 0:
		_call_out = maxf(0.0, _call_out - delta)
		var age := RELEASE - _call_out
		var boom := smoothstep(0.0, 0.145, age) * (1.0 - smoothstep(0.18, 1.04, age))
		var hold := smoothstep(0.0, 0.32, age) * (1.0 - smoothstep(0.53, 2.15, age))
		var snap := 1.0 - smoothstep(0.0, 0.16, age)
		var pan := 1.32 * sign_x * hold
		if _call_style == "raider":  # low behind the running boards
			_sweep = Vector3(pan, -0.72 * hold, -1.64 * boom)
			_bank = deg_to_rad(-1.8) * hold
			return 6.0 * snap + 7.4 * boom
		if _call_style == "scrap":  # close over the left shoulder
			_sweep = Vector3(-pan, 0.88 * hold, 1.25 * hold)
			return 4.0 * snap - 6.0 * hold
		# Rise with the shamal and the ice. Black Rain draws the lens back
		# towards the car in time with the last of the returning cables.
		var height_gain := 2.6 if _call_style == "desert" else 1.85
		_sweep = Vector3(-pan, height_gain * hold, -1.81 * boom + (1.5 * hold if inward else 0.0))
		_bank = deg_to_rad(1.6) * sign_x * boom
		var lens := 5.3 * snap + 6.2 * boom - (5.0 * hold if inward else 0.0)
		if _call_encore:
			# As the cast opens out and fragments fall, travel over the
			# opposite shoulder. Keep looking ahead, never at a dead rival.
			var arc := smoothstep(0.5, 1.52, age) * (1.0 - smoothstep(1.57, RELEASE, age))
			_sweep += Vector3(2.18 * sign_x, 2.35, -1.08) * arc
			_bank -= deg_to_rad(1.20) * arc * sign_x
			lens -= 5.3 * arc
		return lens
	clear_signature_focus()
	return 0.0


## Project the normal chase sight from before the orbit. Free look must not
## suggest that the car can shoot sideways. Lock brackets track their own target.
func sight_point(neutral: Vector2) -> Vector2:
	if _rear:
		return Vector2.INF
	if (target_cam or _sweep != Vector3.ZERO) and target:
		var bore := target.global_position - target.global_basis.z * 48.0
		return Vector2.INF if is_position_behind(bore) else unproject_position(bore)
	if _orbit == Transform3D.IDENTITY:
		return neutral
	var anchor := _orbit.inverse() * project_position(neutral, 48.0)
	return Vector2.INF if is_position_behind(anchor) else unproject_position(anchor)


func _nearest_enemy() -> Node3D:
	var best: Node3D = null
	var best_d := target_cam_range
	var viewer := target.get_node_or_null("Combat")
	for n in get_tree().get_nodes_in_group("car"):
		if n == target or not (n is Node3D) or not n.is_visible_in_tree():
			continue
		if n.get("input_enabled") == false:
			continue   # wrecked / frozen
		if Combatant.allied(viewer, n.get_node_or_null("Combat")):
			continue
		var d: float = (n as Node3D).global_position.distance_to(target.global_position)
		# Resist swapping back and forth when two rivals are neck and neck.
		if d >= target_cam_range:
			continue
		var score := d * (0.80 if n == target_enemy else 1.0)
		if score < best_d:
			best_d = score
			best = n
	return best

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
	if not UserSettings.reduced_motion:
		shake = minf(shake + amount, 1.5)


## Start the death shot: orbit the blast from the far side so the fireball sits in front of the
## killer. `killer` may be null (fell out of the world / self-inflicted): then it just orbits.
func start_kill_cam(center: Vector3, killer: Node3D = null) -> void:
	clear_signature_focus()
	center_mouse()
	_rear = false
	_boom = Vector3.INF
	_look = _orbit * _look
	_orbit = Transform3D.IDENTITY
	kc_active = true
	_wake.clear()
	_kc_t = 0.0
	_kc_center = center
	_kc_killer = killer if (killer != null and is_instance_valid(killer)) else null
	var away := Vector3(global_position.x - center.x, 0.0, global_position.z - center.z)
	_kc_from = atan2(away.z, away.x)
	_crane = 0.0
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
	_speed_fov = fov
	_kc_killer = null
	if snap:
		snap_to_target()


## A broadcast cut between survivors must not fly through the arena.
func snap_to_target() -> void:
	_crane = 0.0
	clear_signature_focus()
	center_mouse()
	_rear = false
	target_enemy = null
	_boom = Vector3.INF
	_orbit = Transform3D.IDENTITY
	_wake.clear()
	if target:
		var t := target.global_transform
		var f := Vector3(-t.basis.z.x, 0.0, -t.basis.z.z)
		if f.length() > 0.2:
			_heading = f.normalized()
		global_position = t.origin + t.basis.z * distance + Vector3.UP * height
		_look = t.origin + Vector3.UP * look_height - t.basis.z * look_ahead
		_pull = 1.0
		look_at(_look, Vector3.UP)


func _kill_cam_step(delta: float) -> void:
	_kc_t += delta
	if _kc_t > KC_MAX_S:
		end_kill_cam(true)
		return
	if seat_controls is SeatInput and seat_controls.split:
		_split_kill_step(delta)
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

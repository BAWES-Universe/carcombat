extends RigidBody3D
class_name CarController

## Arcade raycast-suspension car. Forward is -Z.
## All handling tunables live here; tune by editing numbers, never by hand in an editor.

@export_group("Engine")
@export var max_speed := 44.0          ## m/s drive cap without boost (~158 km/h; RL 1410 uu/s x3.12)
@export var accel_force := 32500.0     ## N at the wheels from rest (RL-shaped curve: tapers to 10% at the cap)
@export var reverse_force := 12000.0
@export var brake_force := 32000.0
@export var drag_coeff := 0.3

@export_group("Steering")
@export var turn_rate := 9.0           ## 1/s: how fast the yaw rate reaches the RL curvature target
@export var grip_rate := 12.0          ## lateral slip cancellation (1/s) — higher = car actually turns
@export var drift_grip_mult := 0.30
@export var handbrake_grip_mult := 0.12
@export var drift_slip_threshold := 4.5
@export var drift_min_speed := 7.0     ## m/s

@export_group("Suspension")
@export var rest_length := 0.30   ## short travel keeps the body low, not hovering
@export var stiffness := 46000.0
@export var damping := 3900.0
@export var wheel_radius := 0.38

@export_group("Heat")
@export var heat_max := 100.0
@export var heat_drift_rate := 26.0
@export var heat_speed_rate := 0.0   ## passive speed heat is deliberately off: Heat is earned, not idled
@export var heat_air_rate := 20.0
@export var heat_decay := 11.0
@export var heat_hit_gain := 2.5     ## Heat per machine-gun hit landed (fighting must pay, #8)
@export var heat_hold_time := 1.2    ## s that combat-earned Heat is held before it starts to decay
@export var heat_cap_bleed := 6.0    ## extra Heat/s bled while sitting at the cap (anti-hoarding)

@export_group("Nitro")
@export var nitro_force := 24000.0   ## N forward while boosting (RL 992 uu/s^2, trimmed)
@export var nitro_heat_cost := 33.3  ## Heat/s drained while boosting (RL 33.3 boost/s)
@export var nitro_speed_mult := 1.4  ## boost cap = max_speed * this (RL 2300/1410 = 1.63; trimmed so rockets still catch)

## Rocket League-style movement (jump, dodge, air control, sticky wheels, recovery). Null = defaults.
@export var handling: HandlingProfile

var throttle := 0.0
var steer := 0.0
var handbrake := false     ## powerslide on the ground, free air roll in the air
var nitro := false
var jump := false          ## held state; presses are edge-detected
var pitch_in := 0.0        ## stick forward/back: +1 = nose down / forward dodge
var _carried_forward := false  ## keyboard throttle carried through takeoff, available for a flip
var roll_in := 0.0         ## directional air roll: +1 = roll left
## False while wrecked / frozen by the round: every input (keys and override) reads as zero.
var input_enabled := true
var nitro_active := false
var _heat_hold := 0.0

## Deterministic input for tests / screenshots / bots. Optional keys: "jump", "pitch", "roll".
## Bots never send them, so bots stay on ground handling (plus the landing assist).
var use_override := false
var override_in := {"throttle": 0.0, "steer": 0.0, "handbrake": false, "nitro": false}
## Where this car's input comes from (CarInput). Null = LocalCarInput, created on first read.
var input_source: CarInput = null
var _override_source: CarInput = null

var heat := 0.0
var speed_scale := 1.0  ## In-match salvage, separate from saved tuning and roster.
var speed_kmh := 0.0
var drifting := false
var slip := 0.0
var airborne := false
var last_engine_force := 0.0
var dbg_force := Vector3.ZERO
var dbg_phys_count := 0
var grounded_wheels := 0
var forward_speed := 0.0
var supersonic := false

## Movement state (read by tests, HUD, audio, and later the netcode snapshot).
var jumped := false          ## left the ground by jumping (not by a ramp)
var has_flip := false        ## second jump / dodge still available
var dodging := false
var flip_cancelled := false
var jumps_done := 0          ## 1 = jump, 2 = double jump or dodge (this airtime)
var recoveries := 0          ## one-tap turtle recoveries performed
var _jump_prev := false
var _jump_hold_t := -1.0     ## >= 0 while the first-jump hold bonus is active
var _flip_timer := 0.0       ## second-jump window, counts down after the hold ends
var _since_jump := 99.0
var _sticky_off := 0.0
var _dodge_t := 0.0
var _dodge_spin_local := Vector3.ZERO
var _dodge_fwd := 0.0
var _recover_t := 0.0
var _ground_n := Vector3.UP
var _gravity := 9.8

var _wheels: Array[RayCast3D] = []
var _wheel_meshes: Array[MeshInstance3D] = []
var _wheel_mount_y := -0.08
var _wheel_dist: Array[float] = []
var _fx
var tuning
var _flip_time := 0.0
var _air_time := 0.0

func _ready() -> void:
	add_to_group("car")
	_load_tuning()
	if handling == null:
		handling = HandlingProfile.new()
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
	if not use_override:
		ensure_actions()
	mass = 1250.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, -0.28, 0.0)
	# Damping must REPLACE the project default, not stack with it: combined damp silently
	# ate ~15%/s of velocity and capped top speed at 112 km/h instead of 165.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.02
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.8

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.95, 0.85, 4.45)
	shape.shape = box
	shape.position = Vector3(0.0, 0.18, 0.0)
	add_child(shape)

	_build_body_mesh()

	var mounts := [
		Vector3(-0.86, -0.08, -1.38),
		Vector3(0.86, -0.08, -1.38),
		Vector3(-0.90, -0.08, 1.42),
		Vector3(0.90, -0.08, 1.42),
	]
	var names := ["fl", "fr", "rl", "rr"]
	for i in mounts.size():
		var ray := RayCast3D.new()
		ray.name = "WheelCast_" + names[i]
		ray.position = mounts[i]
		ray.target_position = Vector3(0.0, -(rest_length + wheel_radius), 0.0)
		ray.collision_mask = 1
		ray.enabled = true
		add_child(ray)
		_wheels.append(ray)
		_wheel_dist.append(rest_length + wheel_radius)

func _physics_process(delta: float) -> void:
	dbg_phys_count += 1
	dbg_force = Vector3.ZERO
	_read_input()
	_clamp_speed()
	var hp := handling

	var basis := global_transform.basis
	var fwd := -basis.z
	var right := basis.x
	var up := basis.y
	var v := linear_velocity
	var v_fwd := v.dot(fwd)
	var v_lat := v.dot(right)

	speed_kmh = v.length() * 3.6
	forward_speed = v_fwd
	slip = absf(v_lat)

	_apply_suspension(up)
	airborne = grounded_wheels == 0
	nitro_active = false
	# Our own air damping (RL numbers) replaces the body's while flying.
	angular_damp = 0.8 if grounded_wheels > 0 else 0.0

	_since_jump += delta
	_sticky_off = maxf(_sticky_off - delta, 0.0)
	_recover_t = maxf(_recover_t - delta, 0.0)
	# Wheels back on something: jump and flip re-arm (not on the frames right after a jump,
	# while the suspension rays are still touching the ground the car is leaving).
	if grounded_wheels >= 2 and _since_jump > 0.25 and not dodging:
		jumped = false
		has_flip = false
		jumps_done = 0
		_jump_hold_t = -1.0
		flip_cancelled = false
	elif grounded_wheels == 0 and not jumped and jumps_done == 0:
		has_flip = true   # drove off a ramp: RL keeps one jump/dodge in hand until landing

	if grounded_wheels > 0:
		_apply_drive(fwd, v_fwd)
		_apply_grip(right, v_lat)
		if grounded_wheels >= 2:
			_apply_steering(up, v_fwd)
		_apply_nitro(fwd, v_fwd)
		if throttle < -0.01 and v_fwd > 1.0:
			apply_central_force(-fwd * brake_force * absf(throttle))
		elif throttle > 0.01 and v_fwd < -1.0:
			apply_central_force(fwd * brake_force * throttle)
		elif absf(throttle) <= 0.01 and absf(v_fwd) > 0.05:
			var coast := minf(hp.coast_decel, absf(v_fwd) / delta)
			apply_central_force(-fwd * signf(v_fwd) * coast * mass)
		if _sticky_off <= 0.0:
			var stick := hp.sticky_accel
			if _ground_n.dot(Vector3.UP) < cos(deg_to_rad(hp.wall_angle_deg)):
				stick += hp.wall_stick_accel
			apply_central_force(-_ground_n * stick * mass)
	else:
		apply_central_force(Vector3.DOWN * _gravity * (hp.air_gravity_mult - 1.0) * mass)
		_apply_air(delta, basis, fwd)

	_update_jump(delta, up, fwd, right)
	_land_assist(delta, up)

	# aerodynamic drag
	if v.length() > 0.1:
		dbg_force += -v.normalized() * drag_coeff * v.length_squared()
		apply_central_force(-v.normalized() * drag_coeff * v.length_squared())

	supersonic = v.length() > max_speed * speed_scale * nitro_speed_mult * 0.95
	_update_heat(delta)
	_update_recovery(delta)
	_update_wheel_visuals()
	if _fx:
		_fx.update({"drifting": drifting, "slip": slip, "speed_kmh": speed_kmh})


## Named actions, added only when missing so project.godot / the settings rebinding (#25, #27)
## always win. Keyboard + gamepad, Rocket League's default pad layout where it does not clash with
## the weapons. Layout and reasoning: docs/handling-research.md ("Controls").
static func ensure_actions() -> void:
	var defs := {
		# action: [keys..., ["joy_btn", index] | ["joy_axis", axis, sign]]
		"drive_forward": [KEY_W, KEY_UP, ["joy_axis", JOY_AXIS_TRIGGER_RIGHT, 1.0]],
		"drive_back": [KEY_S, KEY_DOWN, ["joy_axis", JOY_AXIS_TRIGGER_LEFT, 1.0]],
		"steer_left": [KEY_A, KEY_LEFT, ["joy_axis", JOY_AXIS_LEFT_X, -1.0]],
		"steer_right": [KEY_D, KEY_RIGHT, ["joy_axis", JOY_AXIS_LEFT_X, 1.0]],
		"air_pitch_down": [KEY_W, KEY_UP, ["joy_axis", JOY_AXIS_LEFT_Y, -1.0]],
		# The stick still works even while assisted takeoff filters a held key.
		"stick_pitch_down": [["joy_axis", JOY_AXIS_LEFT_Y, -1.0]],
		"air_pitch_up": [KEY_S, KEY_DOWN, ["joy_axis", JOY_AXIS_LEFT_Y, 1.0]],
		"jump": [KEY_SPACE, ["joy_btn", JOY_BUTTON_A]],
		"boost": [KEY_SHIFT, ["joy_btn", JOY_BUTTON_B]],
		"powerslide": [KEY_CTRL, ["joy_btn", JOY_BUTTON_X]],
		"air_roll_left": [KEY_Z],
		"air_roll_right": [KEY_X],
		"cam_target": [KEY_C, ["joy_btn", JOY_BUTTON_RIGHT_STICK]],
		"cam_look_left": [["joy_axis", JOY_AXIS_RIGHT_X, -1.0]],
		"cam_look_right": [["joy_axis", JOY_AXIS_RIGHT_X, 1.0]],
	}
	for action in defs:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action, 0.2)
		for d in defs[action]:
			if d is int:
				var ev := InputEventKey.new()
				ev.physical_keycode = d
				InputMap.action_add_event(action, ev)
			elif d[0] == "joy_btn":
				var jb := InputEventJoypadButton.new()
				# InputMap serves solo. The active controller may have any
				# SDL device ID, especially after disconnecting and returning.
				jb.device = -1
				jb.button_index = d[1]
				InputMap.action_add_event(action, jb)
			else:
				var ja := InputEventJoypadMotion.new()
				ja.device = -1
				ja.axis = d[1]
				ja.axis_value = d[2]
				InputMap.action_add_event(action, ja)


func _read_input() -> void:
	if not input_enabled:
		_carried_forward = false
		throttle = 0.0
		steer = 0.0
		handbrake = false
		nitro = false
		jump = false
		pitch_in = 0.0
		roll_in = 0.0
		return
	var f: Dictionary = active_input().drive(self)
	throttle = f.get("throttle", 0.0)
	steer = f.get("steer", 0.0)
	handbrake = f.get("handbrake", false)
	nitro = f.get("nitro", false)
	jump = f.get("jump", false)
	pitch_in = f.get("pitch", 0.0)
	_carried_forward = f.get("carried_forward", false)
	roll_in = f.get("roll", 0.0)


## The CarInput this car reads this tick: the override (AI / tests) when `use_override` is on,
## else `input_source` (LocalCarInput unless the game set a RemoteCarInput).
func active_input() -> CarInput:
	if use_override:
		if _override_source == null:
			_override_source = OverrideCarInput.new()
		return _override_source
	if input_source == null:
		input_source = LocalCarInput.new()
	return input_source


## RL ground steering: the car follows a speed-dependent curvature (tight at low speed, wide at the
## top end) as a yaw-rate target, reached in a few ticks. No torque fight with the grip model.
func _apply_steering(up: Vector3, v_fwd: float) -> void:
	var hp := handling
	var yaw := angular_velocity.dot(up)
	var target := 0.0
	var rate := hp.straighten_rate
	if absf(steer) > 0.01:
		target = steer * curvature(absf(v_fwd)) * hp.steer_curvature_scale * v_fwd
		if handbrake:
			target *= hp.powerslide_yaw_mult
		target = clampf(target, -hp.steer_rate_max, hp.steer_rate_max)
		rate = turn_rate
	elif handbrake or drifting:
		return   # let a slide carry its own rotation
	var new_yaw := yaw + (target - yaw) * (1.0 - exp(-rate * get_physics_process_delta_time()))
	angular_velocity += up * (new_yaw - yaw)


## RL turning curvature (1/m in our units) for a forward speed in m/s: RLBot wiki / samuelpmish's
## piecewise fit, evaluated at the RL-equivalent speed and scaled to our car size.
func curvature(speed: float) -> float:
	var s := handling.length_scale
	var v := speed / s * 100.0          # uu/s
	var c := 0.0
	if v < 500.0:
		c = 0.0069 - 5.84e-6 * v
	elif v < 1000.0:
		c = 0.00561 - 3.26e-6 * v
	elif v < 1500.0:
		c = 0.0043 - 1.95e-6 * v
	elif v < 1750.0:
		c = 0.003025 - 1.1e-6 * v
	elif v < 2500.0:
		c = 0.0018 - 4e-7 * v
	return c * 100.0 / s


func _apply_nitro(fwd: Vector3, v_fwd: float) -> void:
	# Heat as mobility (#8): a held boost that burns Heat and may exceed the normal top speed.
	nitro_active = nitro and heat > 0.5
	if not nitro_active:
		return
	apply_central_force(fwd * nitro_force)


## RL caps total car speed at 2300 uu/s rather than fading the boost, so boosting at the cap still
## steers the velocity (that's what makes aerials climb). Clamped at the start of each tick.
func _clamp_speed() -> void:
	var cap := max_speed * speed_scale * nitro_speed_mult
	var sp := linear_velocity.length()
	if sp > cap:
		linear_velocity *= cap / sp


func _apply_air(delta: float, basis: Basis, fwd: Vector3) -> void:
	var hp := handling
	# Boost and (a little) throttle work in the air, along the nose: that is what makes aerials.
	nitro_active = nitro and heat > 0.5
	if nitro_active:
		apply_central_force(fwd * nitro_force * hp.air_boost_mult)
	if absf(throttle) > 0.01:
		apply_central_force(fwd * hp.air_throttle_accel * throttle * mass)
	if dodging or _recover_t > 0.0:
		return
	# RL aerial control: tau = T*u + D*w in the car frame; pitch/yaw damping off at full input,
	# roll damping always on; spin capped at 5.5 rad/s.
	var w := basis.transposed() * angular_velocity
	var u_pitch := -pitch_in
	var u_yaw := steer
	var u_roll := clampf(roll_in, -1.0, 1.0)
	if handbrake:          # free air roll: the steer axis rolls instead of yaws
		u_roll = clampf(u_roll + steer, -1.0, 1.0)
		u_yaw = 0.0
	w.x += (hp.air_pitch_accel * u_pitch - hp.air_pitch_damp * (1.0 - absf(u_pitch)) * w.x) * delta
	w.y += (hp.air_yaw_accel * u_yaw - hp.air_yaw_damp * (1.0 - absf(u_yaw)) * w.y) * delta
	w.z += (hp.air_roll_accel * u_roll - hp.air_roll_damp * w.z) * delta
	if w.length() > hp.air_max_spin:
		w = w.normalized() * hp.air_max_spin
	angular_velocity = basis * w


func _update_jump(delta: float, up: Vector3, fwd: Vector3, right: Vector3) -> void:
	var hp := handling
	var pressed := jump and not _jump_prev
	_jump_prev = jump

	# First-jump hold bonus (min 3 RL ticks, max 0.2 s), then the second-jump window opens.
	if _jump_hold_t >= 0.0:
		_jump_hold_t += delta
		if (jump or _jump_hold_t < 0.025) and _jump_hold_t <= hp.jump_hold_max:
			linear_velocity += up * hp.jump_hold_accel * delta
		else:
			_jump_hold_t = -1.0
			_flip_timer = hp.second_jump_window
	elif jumped and _flip_timer > 0.0:
		_flip_timer -= delta
		if _flip_timer <= 0.0:
			has_flip = false

	if dodging:
		_dodge_t += delta
		if pitch_in * _dodge_fwd < -0.5 and absf(_dodge_spin_local.x) > 0.0:
			flip_cancelled = true          # stick pulled against the flip: stop the pitch (half-flip)
			_dodge_spin_local.x = 0.0
		angular_velocity = global_transform.basis * _dodge_spin_local
		var vy := linear_velocity.y
		if _dodge_t > hp.dodge_zcancel_start and (vy < 0.0 or _dodge_t < hp.dodge_zcancel_start + 0.067):
			linear_velocity.y = vy * pow(hp.dodge_zcancel_tick120, 120.0 * delta)
		if _dodge_t >= hp.dodge_time or grounded_wheels >= 3:
			dodging = false

	if not pressed:
		return
	if _turtled():
		_recover()
		return
	if grounded_wheels > 0 and not jumped:
		active_input().on_takeoff()
		linear_velocity += up * hp.jump_impulse
		jumped = true
		has_flip = true
		jumps_done = 1
		_jump_hold_t = 0.0
		_since_jump = 0.0
		_sticky_off = hp.sticky_off_after_jump
		return
	if grounded_wheels == 0 and has_flip and not dodging:
		has_flip = false
		jumps_done = 2
		_since_jump = 0.0
		var stick := Vector2(steer, pitch_in)
		# The second tap still flips forward on held throttle. An explicit direction
		# wins, so A/D dodges sideways and re-pressing forward enables diagonals.
		if _carried_forward and stick.length() < hp.dodge_deadzone:
			stick = Vector2(0.0, 1.0)
		if stick.length() >= hp.dodge_deadzone:
			_start_dodge(stick, fwd, right)
		else:
			linear_velocity += up * hp.double_jump_impulse


func _start_dodge(stick: Vector2, fwd: Vector3, right: Vector3) -> void:
	var hp := handling
	var n := stick.normalized()
	var flat_f := Vector3(fwd.x, 0.0, fwd.z)
	var flat_r := Vector3(right.x, 0.0, right.z)
	if flat_f.length() < 0.1:
		flat_f = -flat_r.cross(Vector3.UP)
	flat_f = flat_f.normalized()
	flat_r = flat_r.normalized() if flat_r.length() > 0.1 else flat_f.cross(Vector3.UP)
	var dir := (flat_f * n.y - flat_r * n.x).normalized()   # steer +1 = left
	var power := hp.dodge_impulse * (hp.dodge_back_mult if n.y < -0.5 else 1.0)
	linear_velocity += dir * power
	_dodge_fwd = signf(n.y) if absf(n.y) > 0.2 else 0.0
	# Forward stick = nose down (negative about +X); left stick = roll left (positive about +Z).
	_dodge_spin_local = Vector3(-n.y, 0.0, n.x) * hp.dodge_spin
	dodging = true
	flip_cancelled = false
	_dodge_t = 0.0


## Car is on its roof or side, slow, resting on something: a jump press flips it back.
func _turtled() -> bool:
	if global_transform.basis.y.dot(Vector3.UP) > 0.35 or grounded_wheels >= 2 or speed_kmh > 18.0:
		return false
	return _ground_below(2.4) != Vector3.ZERO


func _recover() -> void:
	var hp := handling
	var up := global_transform.basis.y
	var axis := up.cross(Vector3.UP)
	if axis.length() < 0.2:
		axis = -global_transform.basis.z      # flat on the roof: barrel-roll about the nose
	linear_velocity = Vector3(linear_velocity.x * 0.5, hp.recover_lift, linear_velocity.z * 0.5)
	angular_velocity = axis.normalized() * hp.recover_spin
	_recover_t = 0.45
	recoveries += 1
	_flip_time = 0.0
	jumped = true
	has_flip = false
	_since_jump = 0.0


## Normal of the surface within `reach` m below the car centre (world down), or ZERO.
func _ground_below(reach: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var from := global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * reach, 1)
	q.exclude = [get_rid()]
	var h := space.intersect_ray(q)
	if h.is_empty():
		return Vector3.ZERO
	return h.normal


## Landing assist: near the ground and not mid-flip, ease the car's up axis onto the surface normal
## so landings from a sloppy angle end on the wheels (RL cars land "magnetically").
func _land_assist(delta: float, up: Vector3) -> void:
	var hp := handling
	if dodging or _recover_t > 0.0 or grounded_wheels >= 3:
		return
	var n := _ground_n if grounded_wheels > 0 else _ground_below(hp.land_assist_range + 0.6)
	if n == Vector3.ZERO or linear_velocity.y > 2.5:
		return
	var tilt := up.angle_to(n)
	if tilt < deg_to_rad(2.0) or tilt > deg_to_rad(hp.land_assist_max_deg):
		return
	var strength := 1.0
	if absf(pitch_in) > 0.3 or absf(roll_in) > 0.3 or (handbrake and absf(steer) > 0.3):
		strength = 0.3   # the player is steering the car in the air: assist only a little
	var axis := up.cross(n).normalized()
	var w := angular_velocity
	var spin_n := n * w.dot(n)
	var want := axis * tilt * hp.land_assist_rate * strength
	angular_velocity = spin_n + (w - spin_n).lerp(want, 1.0 - exp(-10.0 * delta))


## Combat-earned Heat (machine-gun hits). Held briefly so it can be spent, then decays as usual.
func add_heat(amount: float) -> void:
	heat = clampf(heat + amount, 0.0, heat_max)
	if amount > 0.0:
		_heat_hold = heat_hold_time


func spend_heat(amount: float) -> bool:
	if heat < amount:
		return false
	heat -= amount
	return true


func _apply_suspension(up: Vector3) -> void:
	grounded_wheels = 0
	var ray_len := rest_length + wheel_radius
	var n_sum := Vector3.ZERO
	for i in _wheels.size():
		var ray := _wheels[i]
		ray.force_raycast_update()
		if not ray.is_colliding():
			_wheel_dist[i] = ray_len
			continue
		grounded_wheels += 1
		n_sum += ray.get_collision_normal()
		var mount := ray.global_position
		var contact := ray.get_collision_point()
		var dist := mount.distance_to(contact)
		_wheel_dist[i] = clampf(dist, wheel_radius, ray_len)
		var compression := clampf(ray_len - dist, 0.0, ray_len)
		var mount_vel := linear_velocity + angular_velocity.cross(mount - global_position)
		var vel_up := mount_vel.dot(up)
		var spring_force := stiffness * compression - damping * vel_up
		spring_force = maxf(spring_force, 0.0)
		apply_force(up * spring_force, mount - global_position)
	_ground_n = n_sum.normalized() if grounded_wheels > 0 else Vector3.UP


## RL throttle curve: full push from rest, tapering to 10% just under the cap, zero at the cap.
func _apply_drive(fwd: Vector3, v_fwd: float) -> void:
	if throttle > 0.01:
		var r := maxf(v_fwd, 0.0) / (max_speed * speed_scale)
		var headroom := 0.0 if r >= 1.0 else clampf(1.0 - 0.9 * r, 0.0, 1.0)
		last_engine_force = accel_force * throttle * headroom
		dbg_force += fwd * last_engine_force
		apply_central_force(fwd * last_engine_force)
	elif throttle < -0.01 and v_fwd < 1.0:
		var headroom := clampf(1.0 - absf(v_fwd) / (max_speed * 0.45), 0.0, 1.0)
		apply_central_force(fwd * reverse_force * throttle * headroom)


func _apply_grip(right: Vector3, v_lat: float) -> void:
	var rate := grip_rate
	if handbrake:
		rate *= handbrake_grip_mult
	elif drifting:
		rate *= drift_grip_mult
	apply_central_force(-right * v_lat * mass * rate)


func _update_heat(delta: float) -> void:
	var gain := 0.0
	drifting = grounded_wheels > 0 and absf(forward_speed) > drift_min_speed and slip > drift_slip_threshold
	# Heat is only earned while the player is actually doing something: coasting out of a
	# slide must not pay, otherwise the meter rewards letting the car spin unattended.
	var driving_hard := handbrake or absf(steer) > 0.15
	if drifting and driving_hard:
		gain += heat_drift_rate * clampf(slip / 10.0, 0.3, 2.0)
	if heat_speed_rate > 0.0 and speed_kmh > 70.0:
		gain += heat_speed_rate * clampf((speed_kmh - 70.0) / 60.0, 0.0, 1.0)
	# Air Heat is for launches (ramps, blasts), not for hopping: a jump-born airtime pays nothing.
	if airborne and _air_time > 0.35 and not jumped:
		gain += heat_air_rate
	if nitro_active:
		heat = maxf(heat - nitro_heat_cost * delta, 0.0)
	if gain > 0.0:
		heat = minf(heat + gain * delta, heat_max)
	elif _heat_hold > 0.0:
		_heat_hold -= delta
	elif not nitro_active:
		heat = maxf(heat - heat_decay * delta, 0.0)
	if heat >= heat_max - 0.01 and heat_cap_bleed > 0.0:
		heat = maxf(heat - heat_cap_bleed * delta, 0.0)


func _update_recovery(delta: float) -> void:
	if airborne:
		_air_time += delta
	else:
		_air_time = 0.0

	var flipped := global_transform.basis.y.dot(Vector3.UP) < 0.2
	# Also "beached": no wheel on anything and barely moving (leaning on a wall, perched on a
	# wreck). Without this a car resting nose-up against the arena wall stays stuck forever.
	var beached := grounded_wheels == 0 and speed_kmh < 3.0 and _air_time > 2.0
	if (flipped and speed_kmh < 18.0) or beached:
		_flip_time += delta
	else:
		_flip_time = 0.0
	var limit := handling.auto_recover_s if use_override else handling.player_auto_recover_s
	if _flip_time > limit:
		_flip_time = 0.0
		var yaw := global_transform.basis.get_euler().y
		global_position += Vector3.UP * 1.4
		global_transform.basis = Basis(Vector3.UP, yaw)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO


func _load_tuning() -> void:
	var path := "res://config/car_tuning.tres"
	var res = null
	if ResourceLoader.exists(path):
		res = load(path)
	if res == null:
		res = load("res://scripts/tuning/car_tuning.gd").new()
	apply_tuning(res)
	tuning = res


func apply_tuning(t) -> void:
	# Live application: the dev overlay writes into the resource and calls this.
	if t == null:
		return
	for prop in ["max_speed", "accel_force", "reverse_force", "brake_force", "drag_coeff",
			"turn_rate", "grip_rate", "drift_grip_mult", "handbrake_grip_mult",
			"drift_slip_threshold", "drift_min_speed", "rest_length", "stiffness", "damping",
			"wheel_radius", "heat_max", "heat_drift_rate", "heat_speed_rate", "heat_air_rate",
			"heat_decay", "heat_hit_gain", "heat_hold_time", "heat_cap_bleed",
			"nitro_force", "nitro_heat_cost", "nitro_speed_mult"]:
		var v = t.get(prop)
		if v != null:
			set(prop, v)
	for ray in _wheels:
		ray.target_position = Vector3(0.0, -(rest_length + wheel_radius), 0.0)


func _build_body_mesh() -> void:
	# Hero model + audio (visual/audio only; collider, mass and handling are untouched).
	# Falls back to the primitive blockout below when the model files are missing.
	if CarVisual.is_available():
		var vis := CarVisual.new()
		vis.name = "Visual"
		vis.car = self
		add_child(vis)
		_add_fx_and_audio()
		return

	var rust := StandardMaterial3D.new()
	if ResourceLoader.exists("res://assets/textures/rust_iron/diffuse.jpg"):
		rust.albedo_texture = load("res://assets/textures/rust_iron/diffuse.jpg")
		rust.roughness_texture = load("res://assets/textures/rust_iron/rough.jpg")
		rust.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		rust.normal_enabled = true
		rust.normal_texture = load("res://assets/textures/rust_iron/normal.jpg")
		rust.normal_scale = 0.6
		rust.uv1_triplanar = true
		rust.uv1_scale = Vector3(0.45, 0.45, 0.45)
	rust.albedo_color = Color(0.66, 0.24, 0.14)
	rust.roughness = 0.62
	rust.metallic = 0.35

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.10, 0.10, 0.11)
	dark.roughness = 0.85

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.04, 0.05, 0.06)
	glass.roughness = 0.35
	glass.metallic = 0.15

	var body := MeshInstance3D.new()
	var body_mesh := BoxMesh.new()
	body_mesh.size = Vector3(1.9, 0.62, 4.3)
	body.mesh = body_mesh
	body.material_override = rust
	body.position = Vector3(0.0, 0.12, 0.0)
	add_child(body)

	var cabin := MeshInstance3D.new()
	var cabin_mesh := BoxMesh.new()
	cabin_mesh.size = Vector3(1.62, 0.52, 1.9)
	cabin.mesh = cabin_mesh
	cabin.material_override = glass
	cabin.position = Vector3(0.0, 0.68, 0.35)
	add_child(cabin)

	for px in [-1, 1]:
		var arch := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.22, 0.5, 1.1)
		arch.mesh = am
		arch.material_override = dark
		arch.position = Vector3(1.06 * px, 0.0, -1.38)
		add_child(arch)
		var arch2 := MeshInstance3D.new()
		var am2 := BoxMesh.new()
		am2.size = Vector3(0.22, 0.5, 1.1)
		arch2.mesh = am2
		arch2.material_override = dark
		arch2.position = Vector3(1.08 * px, 0.0, 1.42)
		add_child(arch2)

	var bumper_f := MeshInstance3D.new()
	var bfm := BoxMesh.new()
	bfm.size = Vector3(2.0, 0.3, 0.4)
	bumper_f.mesh = bfm
	bumper_f.material_override = dark
	bumper_f.position = Vector3(0.0, -0.05, -2.2)
	add_child(bumper_f)

	var spoiler := MeshInstance3D.new()
	var spm := BoxMesh.new()
	spm.size = Vector3(1.7, 0.1, 0.45)
	spoiler.mesh = spm
	spoiler.material_override = dark
	spoiler.position = Vector3(0.0, 0.62, 2.05)
	add_child(spoiler)

	var gun := MeshInstance3D.new()
	var gun_mesh := BoxMesh.new()
	gun_mesh.size = Vector3(0.28, 0.22, 1.15)
	gun.mesh = gun_mesh
	gun.material_override = dark
	gun.position = Vector3(0.0, 0.56, -1.7)
	add_child(gun)

	var positions := [
		Vector3(-0.95, -0.16, -1.38),
		Vector3(0.95, -0.16, -1.38),
		Vector3(-0.98, -0.16, 1.42),
		Vector3(0.98, -0.16, 1.42),
	]
	for p in positions:
		var wheel := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = wheel_radius
		cyl.bottom_radius = wheel_radius
		cyl.height = 0.30
		cyl.radial_segments = 16
		wheel.mesh = cyl
		wheel.material_override = dark
		wheel.position = p
		wheel.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		add_child(wheel)
		_wheel_meshes.append(wheel)

	_add_fx_and_audio()


func _add_fx_and_audio() -> void:
	_fx = load("res://scripts/fx/tire_fx.gd").new()
	_fx.name = "TireFX"
	_fx.build([
		Vector3(-0.98, 0.12, 1.45),
		Vector3(0.98, 0.12, 1.45),
	])
	add_child(_fx)
	var skids = load("res://scripts/fx/skid_marks.gd").new()
	skids.name = "SkidMarks"
	skids.car = self
	add_child(skids)
	var audio = load("res://scripts/audio/car_audio.gd").new()
	audio.name = "CarAudio"
	audio.car = self
	add_child(audio)


func _update_wheel_visuals() -> void:
	# Put each wheel where the suspension ray actually touches, so the car sits on its tyres
	# instead of hovering above the sand (the floating-car bug).
	for i in _wheel_meshes.size():
		if i >= _wheel_dist.size():
			break
		var wheel := _wheel_meshes[i]
		var offset := _wheel_dist[i] - wheel_radius
		wheel.position.y = _wheel_mount_y - offset
		if i < 2:
			wheel.rotation_degrees.y = -steer * 22.0

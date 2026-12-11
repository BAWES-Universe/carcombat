extends RigidBody3D
class_name CarController

## Arcade raycast-suspension car. Forward is -Z.
## All handling tunables live here; tune by editing numbers, never by hand in an editor.

@export_group("Engine")
@export var max_speed := 46.0          ## m/s (top speed, ~165 km/h)
@export var accel_force := 23500.0     ## N at the wheels
@export var reverse_force := 9000.0
@export var brake_force := 26000.0
@export var drag_coeff := 0.85

@export_group("Steering")
@export var turn_rate := 4.3           ## yaw torque multiplier (arcade: ~45 deg/s at 60 km/h)
@export var grip_rate := 7.0           ## lateral slip cancellation (1/s) — higher = car actually turns
@export var drift_grip_mult := 0.30
@export var handbrake_grip_mult := 0.10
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
@export var nitro_force := 15000.0   ## N forward while boosting
@export var nitro_heat_cost := 30.0  ## Heat/s drained while boosting
@export var nitro_speed_mult := 1.3  ## boost may push top speed to max_speed * this

var throttle := 0.0
var steer := 0.0
var handbrake := false
var nitro := false
## False while wrecked / frozen by the round: every input (keys and override) reads as zero.
var input_enabled := true
var nitro_active := false
var _heat_hold := 0.0

## Deterministic input for tests / screenshots.
var use_override := false
var override_in := {"throttle": 0.0, "steer": 0.0, "handbrake": false, "nitro": false}

var heat := 0.0
var speed_kmh := 0.0
var drifting := false
var slip := 0.0
var airborne := false
var last_engine_force := 0.0
var dbg_force := Vector3.ZERO
var dbg_phys_count := 0
var grounded_wheels := 0
var forward_speed := 0.0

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

	if grounded_wheels > 0:
		_apply_drive(fwd, v_fwd)
		_apply_grip(right, v_lat)
		_apply_steering(up, v_fwd)
		_apply_nitro(fwd, v_fwd)
		if throttle < -0.01 and v_fwd > 1.0:
			apply_central_force(-fwd * brake_force * absf(throttle))

	# aerodynamic drag
	if v.length() > 0.1:
		dbg_force += -v.normalized() * drag_coeff * v.length_squared()
		apply_central_force(-v.normalized() * drag_coeff * v.length_squared())

	_update_heat(delta)
	_update_recovery(delta)
	_update_wheel_visuals()
	if _fx:
		_fx.update({"drifting": drifting, "slip": slip, "speed_kmh": speed_kmh})


func _read_input() -> void:
	if not input_enabled:
		throttle = 0.0
		steer = 0.0
		handbrake = false
		nitro = false
		return
	if use_override:
		throttle = override_in.get("throttle", 0.0)
		steer = override_in.get("steer", 0.0)
		handbrake = override_in.get("handbrake", false)
		nitro = override_in.get("nitro", false)
		return

	throttle = 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		throttle += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		throttle -= 1.0

	steer = 0.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		steer += 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		steer -= 1.0

	handbrake = Input.is_physical_key_pressed(KEY_SPACE)
	nitro = Input.is_physical_key_pressed(KEY_SHIFT)


func _apply_nitro(fwd: Vector3, v_fwd: float) -> void:
	# Heat as mobility (#8): a held boost that burns Heat and may exceed the normal top speed.
	nitro_active = nitro and heat > 0.5
	if not nitro_active:
		return
	var headroom := clampf(1.0 - maxf(v_fwd, 0.0) / (max_speed * nitro_speed_mult), 0.0, 1.0)
	apply_central_force(fwd * nitro_force * headroom)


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
	for i in _wheels.size():
		var ray := _wheels[i]
		ray.force_raycast_update()
		if not ray.is_colliding():
			_wheel_dist[i] = ray_len
			continue
		grounded_wheels += 1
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


func _apply_drive(fwd: Vector3, v_fwd: float) -> void:
	if throttle > 0.01:
		var headroom := clampf(1.0 - maxf(v_fwd, 0.0) / max_speed, 0.0, 1.0)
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


func _apply_steering(up: Vector3, v_fwd: float) -> void:
	if absf(steer) < 0.01:
		return
	var speed_factor := clampf(absf(v_fwd) / 4.0, 0.0, 1.0)
	# Taper steering authority at the top end so 140 km/h is stable, not twitchy,
	# while low speed stays sharp — "heavy steering" was mostly this curve.
	speed_factor *= lerpf(1.0, 0.55, clampf(speed_kmh / 160.0, 0.0, 1.0))
	var direction := 1.0 if v_fwd >= 0.0 else -1.0
	var torque := steer * turn_rate * mass * speed_factor * direction
	apply_torque(up * torque)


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
	if airborne and _air_time > 0.35:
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
	if _flip_time > 1.5:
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

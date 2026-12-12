extends RefCounted

## Shared by the live and replicated special ordnance. No collisions or timers
## for damage here. Hazard surfaces project the actual in-game radii.
const FX := preload("res://scripts/fx/combat_fx.gd")
const FROST := preload("res://scripts/fx/flash_freeze.gd")
const OIL := preload("res://scripts/shaders/oil_pool.gdshader")
const SCAN := preload("res://scripts/shaders/mine_sweep.gdshader")
const EMBER := Color("ff5e0d")
const WARNING := Color("ff3041")


static func _lamp(parent: Node3D, color: Color, energy: float, reach: float, height := 0.0) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.position.y = height
	light.shadow_enabled = false
	parent.add_child(light)
	return light


static func _disc(parent: Node3D, shader: Shader, radius: float) -> ShaderMaterial:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * radius * 2.0
	var mat := ShaderMaterial.new()
	mat.shader = shader
	plane.material = mat
	var patch := MeshInstance3D.new()
	patch.name = "HazardRadius"
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.mesh = plane
	patch.position.y = 0.057
	parent.add_child(patch)
	return mat


static func _drum(parent: Node3D, at: Vector3, radius: float, height: float, glow := Color.BLACK) -> MeshInstance3D:
	var drum := CylinderMesh.new()
	drum.top_radius = radius * 0.89
	drum.bottom_radius = radius
	drum.radial_segments = 12
	drum.rings = 1
	drum.height = height
	var node := MeshInstance3D.new()
	node.mesh = drum
	node.position = at
	if glow == Color.BLACK:
		var steel := StandardMaterial3D.new()
		steel.albedo_color = Color("372f32")
		steel.metallic = 0.6
		steel.roughness = 0.35
		node.material_override = steel
	else:
		node.material_override = FX.glow_mat(glow, 2.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func canister(parent: Node3D) -> void:
	_drum(parent, Vector3.ZERO, 0.245, 0.88).rotation.x = PI * 0.5
	for z in [-0.25, 0.25, 0.44]:
		_drum(parent, Vector3.BACK * z, 0.266, 0.123, EMBER).rotation.x = PI * 0.5
	var t := FX.trail("fire")
	t.amount = 16
	t.lifetime = 0.38
	t.preprocess = t.lifetime
	t.emission_box_extents = Vector3(0.14, 0.14, 0.14)
	parent.add_child(t)
	_lamp(parent, EMBER, 2.0, 6.0)


static func mine(parent: Node3D, trigger: float) -> ShaderMaterial:
	_drum(parent, Vector3.UP * 0.11, 0.55, 0.22)
	_drum(parent, Vector3.UP * 0.22, 0.46, 0.05, WARNING)
	_drum(parent, Vector3.UP * 0.27, 0.36, 0.05)
	_lamp(parent, WARNING, 1.2, 3.5, 0.5)
	return _disc(parent, SCAN, trigger)


static func beacon(parent: Node3D) -> MeshInstance3D:
	return _drum(parent, Vector3.UP * 0.35, 0.19, 0.175, Color("ff9880"))


static func ice_bolt(parent: Node3D) -> void:
	parent.add_child(FROST.lance())
	_lamp(parent, FROST.COLD, 3.0, 8.0)
	FX.burst(parent, parent.global_position, {"amount": 28, "lifetime": 0.2, "one_shot": false,
		"explosiveness": 0.0, "vel_min": 1.8, "vel_max": 4.5, "radius": 0.17, "size": 1.17,
		"scale_curve": FX._curve([[0.0, 1.0], [0.38, 0.62], [1.0, 0.13]]),
		"ramp": FX._ramp([[0.0, Color.WHITE], [0.16, Color(0.02, 0.91, 1.0, 0.85)],
			[1.0, Color(0.12, 0.32, 1.0, 0.0)]])})


static func oil_pool(parent: Node3D, radius: float) -> ShaderMaterial:
	# Two emitters instead of seven. A halo of flame licks around the rim
	# while taller tongues rise from the hot centre.
	for outer in [false, true]:
		var flame := FX.trail("fire")
		flame.amount = 64 if outer else 42
		flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		flame.emission_ring_axis = Vector3.UP
		flame.emission_ring_inner_radius = radius * (0.62 if outer else 0.01)
		flame.emission_ring_radius = radius * (0.92 if outer else 0.66)
		flame.emission_ring_height = 0.08
		flame.initial_velocity_max = 2.1 if outer else 4.4
		flame.position.y = 0.08
		parent.add_child(flame)
	FX.burst(parent, parent.global_position, {"amount": 32, "lifetime": 1.43,
		"one_shot": false, "explosiveness": 0.0, "radius": radius * 0.6,
		"vel_min": 1.5, "vel_max": 4.1, "stretch": 0.16, "width": 0.04, "spread": 52.0,
		"gravity": Vector3(2.2, 1.8, 0.0), "ramp": FX._ramp([[0.0, Color(1, 0.87, 0.32)],
			[0.42, Color(1, 0.43, 0.1)], [1.0, Color(1, 0.17, 0.05, 0)]])})
	_lamp(parent, Color("ff7121"), 3.0, 11.0, 1.5).name = "PoolLight"
	var mat := _disc(parent, OIL, radius)
	mat.set_shader_parameter("noise_field", FX.cloud_mat().get_shader_parameter("turbulence"))
	return mat


## Fire clings to the wing for a fraction of a second as a car leaves a pool.
## No continued damage. Existing wake bursts die in world space.
static func burn_wake(car: Node3D) -> void:
	if car.has_node("BurnWake"):
		return
	var fire := FX.trail("fire")
	fire.name = "BurnWake"
	fire.amount = 12
	fire.lifetime = 0.41
	fire.preprocess = fire.lifetime
	fire.position.y = 0.32
	fire.emission_box_extents = Vector3(0.93, 0.18, 1.8)
	car.add_child(fire)
	var delay := fire.create_tween()
	delay.tween_interval(0.29)
	delay.tween_property(fire, "emitting", false, 0.0)
	delay.tween_interval(fire.lifetime)
	delay.tween_callback(fire.queue_free)

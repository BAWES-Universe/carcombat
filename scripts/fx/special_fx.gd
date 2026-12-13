extends RefCounted

## Shared by the live and replicated special ordnance. No collisions or timers
## for damage here. Hazard surfaces project the actual in-game radii.
const FX := preload("res://scripts/fx/combat_fx.gd")
const FROST := preload("res://scripts/fx/flash_freeze.gd")
const FIRE := preload("res://scripts/fx/fire_front.gd")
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
	var light := _lamp(parent, Color("ff851d"), 3.6, 7.0)
	var flicker := light.create_tween().set_loops()
	flicker.tween_property(light, "light_energy", 2.2, 0.07)
	flicker.tween_property(light, "light_energy", 3.9, 0.13)
	flicker.tween_property(light, "light_energy", 2.8, 0.05)
	flicker.tween_property(light, "light_energy", 3.6, 0.09)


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
	FX.burst(parent, parent.global_position, {"amount": 16, "lifetime": 0.16, "one_shot": false,
		"explosiveness": 0.0, "vel_min": 1.8, "vel_max": 4.5, "radius": 0.21, "size": 0.41,
		"scale_curve": FX._curve([[0.0, 1.0], [0.38, 0.62], [1.0, 0.13]]),
		"ramp": FX._ramp([[0.0, Color.WHITE], [0.16, Color(0.02, 0.91, 1.0, 0.85)],
			[1.0, Color(0.12, 0.32, 1.0, 0.0)]])})


## An initial flash at the actual collision, even if the floor is far below.
## Lift the fire off the driver's sightline as the flame front spreads out.
static func fire_burst(parent: Node, point: Vector3) -> void:
	var event := Node3D.new()
	parent.add_child(event)
	event.add_to_group("blast_fx")
	FX._free_after(event, 1.7)
	var active := parent.get_tree().get_node_count_in_group("blast_fx")
	var full := active <= 4 and UserSettings.quality != "performance" and not "--quality=performance" in OS.get_cmdline_user_args()
	var centre := point + Vector3.UP * 0.3
	FX._flash(event, centre, EMBER, 5.5, 0.13)
	FX.burst(event, centre, {"cloud": 1, "amount": 9 if full else 5, "lifetime": 1.18,
		"size": 2.65, "vel_min": 5.0, "vel_max": 9.5, "radius": 0.42, "damping": 5.6, "spread": 68.0,
		"gravity": Vector3(1.1, 6.0, 0), "scale_min": 0.85, "scale_max": 1.28,
		"scale_curve": FX._curve([[0.0, 0.53], [0.17, 1.16], [1.0, 1.5]]),
		"ramp": FX._ramp([[0.0, EMBER], [0.18, EMBER], [0.52, Color(EMBER, 0.42)], [1.0, Color(EMBER, 0)]])})
	# Hot fuel fans out ballistically, longer streaks breaking into short embers.
	FX.burst(event, centre, {"amount": 41 if full else 19, "lifetime": 1.3, "stretch": 0.85, "width": 0.082,
		"vel_min": 7.0, "vel_max": 15.0, "radius": 0.53, "damping": 4.3, "spread": 82.0,
		"gravity": Vector3(0, -19, 0), "scale_min": 0.65, "scale_max": 1.28,
		"scale_curve": FX._curve([[0.0, 0.45], [0.16, 1.0], [0.42, 0.35], [1.0, 0.16]]),
		"ramp": FX._ramp([[0.0, Color(1, 1, 0.76)], [0.4, Color(1, 0.66, 0.07)],
			[0.84, EMBER], [1.0, Color(1, 0.1, 0.0, 0)]])})
	if active <= 5:
		FX.flash_light(event, centre + Vector3.UP, Color("ff8b1b"), 12.0, 12.5, 0.65)
	# Preserve the ordinary 0.8-scale explosion's debris bodies and motion.
	FX._debris(parent, point, 3, 0.8)


static func oil_pool(parent: Node3D, radius: float) -> ShaderMaterial:
	var noise_field := FX.cloud_mat().get_shader_parameter("turbulence") as Texture2D
	var flame := FIRE.new()
	flame.ignite(noise_field, parent.life, radius)
	parent.add_child(flame)
	_lamp(parent, Color("ff7121"), 3.0, 11.0, 1.5).name = "PoolLight"
	var mat := _disc(parent, OIL, radius)
	mat.set_shader_parameter("noise_field", noise_field)
	return mat


## Visual only. A damage event lights one effect per car, with a short
## cooling tail once the driver escapes or the server stops reporting hits.
static func burn_wake(car: Node3D) -> void:
	var fire := car.get_node_or_null("BurnWake") as FIRE
	if fire:
		fire.rekindle()
		return
	fire = FIRE.new()
	fire.ignite(FX.cloud_mat().get_shader_parameter("turbulence"), 0.0)
	car.add_child(fire)

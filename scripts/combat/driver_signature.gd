extends RefCounted

## Offline garage loadouts only. Hits against an enemy's actual armor charge one
## gold slot in the usual carousel. A signature cannot pay for its next use.
const FX := preload("res://scripts/fx/combat_fx.gd")
const THRESHOLD := 65.0
const RANGES := {"hero": 16.0, "desert": 20.0, "police": 17.0, "toxic": 18.0}
var variant: String
var charge := 0.0


func _init(car_id: String) -> void:
	variant = car_id


func add_hit(info: Dictionary) -> bool:
	if charge >= THRESHOLD or info.get("weapon") == "special":
		return false
	var dealt := float(info.get("amount", 0))
	# Overkill should only pay for the armor the target had left.
	if info.has("victim"):
		dealt += minf(0, info.victim.health)
	charge = clampf(charge + maxf(0, dealt), 0.0, THRESHOLD)
	return charge >= THRESHOLD


func targets(driver) -> Array:
	var victims := []
	var radius: float = RANGES.get(variant, 0.0)
	if radius <= 0.0:
		return victims
	for other in driver.get_tree().get_nodes_in_group("combatant"):
		if other == driver or not other.alive or other.shield > 0 or Combatant.allied(driver, other):
			continue
		if driver.car.global_position.distance_squared_to(other.car.global_position) <= radius * radius:
			if driver.has_line_of_sight(other):
				victims.append(other)
	return victims


func can_use(driver) -> bool:
	if variant == "raider":
		return driver.car.heat < driver.car.heat_max * 0.6
	if variant == "scrap":
		return driver.health <= driver.max_health - 20
	return not targets(driver).is_empty()


func activate(driver) -> bool:
	if MatchAuthority.current().is_networked() or not driver.alive or charge < THRESHOLD:
		return false
	var car: RigidBody3D = driver.car
	var origin := car.global_position
	var ink: Color = CarRoster.info(variant).accent
	match variant:
		"raider":
			car.add_heat(car.heat_max)
			driver.shield = maxf(driver.shield, 2.0)
			_guard(car, ink, 2.0)
		"scrap":
			driver.heal(30.0)
			driver.shield = maxf(driver.shield, 1.0)
			_guard(car, ink, 1.0)
		_:
			var rivals := targets(driver)
			if rivals.is_empty():
				return false   # Obstacles block the pulse. Keep the charge.
			var drained := 0.0
			var streamed := 0
			for target in rivals:
				var at: Vector3 = target.car.global_position
				var out := (at - origin).normalized()
				var force := 14500.0 if variant == "desert" else 4000.0
				var damage: float = {"hero": 34.0, "desert": 14.0, "police": 8.0, "toxic": 19.0}[variant]
				var before: float = target.health
				target.take_hit({"attacker": driver, "amount": damage, "weapon": "special",
					"point": at, "normal": -out, "central": true, "impulse": (out + Vector3.UP * 0.34) * force})
				var loss := maxf(0.0, before - maxf(0.0, target.health))
				drained += loss
				if variant == "police" and target.alive and loss > 0.0:
					SpecialWeapons.of(target).apply_freeze(1.15)
				if streamed < 4:
					_impact(car.get_parent(), origin, at, ink)
					streamed += 1
			if variant == "toxic":
				driver.heal(minf(drained, 25))
	charge = 0.0
	_pulse(car, ink)
	return true


## Project a hex lattice around the body for the lifetime of a guard.
func _guard(car: RigidBody3D, ink: Color, duration: float) -> void:
	var shell := MeshInstance3D.new()
	var surface := SphereMesh.new()
	surface.radius = 1.0
	surface.height = 2.0
	surface.radial_segments = 24
	surface.rings = 12
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/driver_guard.gdshader")
	mat.set_shader_parameter("tint", ink)
	surface.material = mat
	shell.mesh = surface
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.scale = Vector3(1.14, 0.41, 2.24)
	shell.position.y = 0.2
	car.add_child(shell)
	var tw := shell.create_tween()
	tw.tween_property(shell, "scale", Vector3(1.85, 1.4, 3.3), 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_interval(duration - 0.45)
	tw.tween_method(func(weight): mat.set_shader_parameter("strength", weight), 1.0, 0.0, 0.28)
	tw.tween_callback(shell.queue_free)
	for side in [-1.0, 1.0]:
		if variant == "scrap":
			FX.sparks(car, car.to_global(Vector3(1.1 * side, 0.12, 0.5)), Vector3.UP, ink)
		else:
			# Ghost Run fires twin sprays from the rear fenders.
			FX.burst(car, car.to_global(Vector3(0.88 * side, 0.35, 1.8)), {"amount": 12,
				"direction": Vector3.BACK, "spread": 12.0, "lifetime": 0.52,
				"stretch": 1.45, "width": 0.046, "radius": 0.3, "vel_min": 4.0, "vel_max": 11.0,
				"ramp": FX._ramp([[0.0, Color.WHITE], [0.26, ink], [1.0, Color(ink, 0.0)]])})


## Stolen armor flies back to Noor. Bader's arc jumps the other way.
func _impact(world: Node, from: Vector3, to: Vector3, ink: Color) -> void:
	if variant == "hero":
		FX.burst(world, to, {"amount": 7, "cloud": 1, "size": 2.5, "lifetime": 0.7,
			"direction": Vector3.UP, "spread": 72, "gravity": Vector3.UP * 5.0, "vel_max": 5.0})
	elif variant == "police" or variant == "toxic":
		var siphon := variant == "toxic"
		var path := from - to if siphon else to - from
		_arc(world, to if siphon else from, from if siphon else to, ink, siphon)
		var speed := path.length() / 0.32
		FX.burst(world, to if siphon else from, {"amount": 15, "stretch": 0.48 if siphon else 1.45,
			"width": 0.078, "spread": 4.5, "lifetime": 0.36, "explosiveness": 0.7,
			"direction": path.normalized(), "damping": 0, "radius": 0.6,
			"vel_min": speed * 0.9, "vel_max": speed * 1.2,
			"ramp": FX._ramp([[0.0, ink], [0.68, ink], [1.0, Color(ink, 0.0)]])})
	elif variant == "desert":
		FX.burst(world, to, {"amount": 11, "cloud": 0, "size": 2.3, "lifetime": 0.84,
			"direction": (to - from).normalized(), "spread": 38, "vel_min": 5, "vel_max": 17,
			"gravity": Vector3.UP * 4.0, "ramp": FX._ramp([[0.0, ink], [1.0, Color(0.65, 0.4, 0.16, 0)]])})
	FX.sparks(world, to, Vector3.UP, ink)


func _pulse(car: RigidBody3D, ink: Color) -> void:
	var at := car.global_position
	var world := car.get_parent()
	var radius: float = RANGES.get(variant, 4.0)
	var blast := Node3D.new()
	world.add_child(blast)
	blast.global_position = at
	if variant == "desert":
		FX._shockwave(blast, at, 2.0)
	elif variant == "hero":
		var ignition := FX.burst(blast, at, {"amount": 24, "cloud": 1, "size": 2.62, "lifetime": 0.69,
			"radius": 1.75, "direction": Vector3.RIGHT, "spread": 180,
			"gravity": Vector3.ZERO, "vel_min": 18, "vel_max": 30, "damping": 17})
		ignition.rotation.x = PI * 0.5
		ignition.particle_flag_disable_z = true
	_wave(blast, radius, ink)
	FX.flash_light(blast, at + Vector3.UP, ink, 7.5, 12.0, 0.55)
	FX.burst(blast, at, {"amount": 28, "lifetime": 0.68, "vel_min": 6.0,
		"vel_max": 14.0, "radius": 1.75, "stretch": 0.57, "width": 0.055,
		"spread": 85.0, "ramp": FX._ramp([[0.0,Color.WHITE],[0.2,ink],[1.0,Color(ink,0.0)]]), "gravity": Vector3.DOWN * 9.0})
	FX._free_after(blast, 1.3)
	AudioDirector.play_sfx("sig_" + variant, at, 0.0)


## Crossed strips show both the driver's and the rival's view. The siphon winds
## back like a cable. Whiteout leaps out along two jagged electrical paths.
func _arc(world: Node, start: Vector3, finish: Vector3, tint: Color, siphon: bool) -> void:
	var path := finish - start
	if path.length_squared() < 0.25:
		return
	var side := path.normalized().cross(Vector3.UP)
	if side.length_squared() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var normal := side.cross(path.normalized())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var scale := minf(path.length() / 8.0, 1.0)
	# A private seed keeps the visual pass independent of match RNG.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(finish)
	for strand in [-1.0, 1.0]:
		var prev := Vector3.ZERO
		for i in range(1, 21):
			var t := 0.05 * i
			var bend := sin(PI * t) * scale
			var twist := side * cos(t * TAU) + normal * sin(t * TAU)
			if not siphon:
				twist = side * rng.randf_range(-1, 1) + normal * rng.randf_range(-1, 1)
			var at: Vector3 = path * t + bend * (normal * 1.48 + twist * (0.64 * strand))
			for axis in [side, normal]:
				var w: Vector3 = axis * (0.11 if siphon else 0.16)
				for uv in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN]:
					st.set_uv(Vector2(t - (1.0 - uv.x) * 0.05, uv.y))
					st.add_vertex(prev.lerp(at, uv.x) + w * (2.0 * uv.y - 1.0))
			prev = at
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/charge_arc.gdshader")
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("siphon", siphon)
	var arc := MeshInstance3D.new()
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arc.mesh = st.commit()
	arc.material_override = mat
	world.add_child(arc)
	arc.global_position = start + Vector3.UP * 0.31
	var tw := arc.create_tween()
	tw.tween_method(func(phase): mat.set_shader_parameter("phase", phase), 0.0, 1.0, 0.37)
	tw.tween_callback(arc.queue_free)


func _wave(parent: Node3D, radius: float, ink: Color) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/sadu_wave.gdshader")
	mat.set_shader_parameter("tint", ink)
	mat.set_shader_parameter("count", radius * 3.0)
	var ring := CylinderMesh.new()
	ring.cap_top = false
	ring.cap_bottom = false
	ring.radial_segments = 72
	ring.rings = 1
	ring.top_radius = 0.93
	ring.bottom_radius = 1.0
	ring.height = 1.14
	ring.material = mat
	var front := MeshInstance3D.new()
	front.mesh = ring
	front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(front)
	front.position.y = 0.23
	var tw := front.create_tween().set_parallel()
	tw.tween_property(front, "scale", Vector3(radius, 0.58, radius), 0.48).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(phase): mat.set_shader_parameter("phase", phase), 0.0, 1.0, 0.54)
	tw.chain().tween_callback(front.queue_free)

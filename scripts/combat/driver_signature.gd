extends RefCounted

## One charge per life at a time. Only the offline authority simulates a
## pulse here. Networked play uses the same staging and contact effects
## with the verdicts sent by the match server.
const FX := preload("res://scripts/fx/combat_fx.gd")
const SHOW := preload("res://scripts/ui/signature_show.gd")
const TELEGRAPH := 0.65
const POWER_CHARGE := 25.0
const DAMAGE := {"hero": 34.0, "desert": 14.0, "police": 8.0, "toxic": 19.0}
const THRESHOLD := 65.0
const RANGES := {"hero": 16.0, "desert": 20.0, "police": 17.0, "toxic": 18.0}
var variant: String
var charge := 0.0
var windup := 0.0
var origin := Vector3.ZERO
var _arcs := 0
var _started := -1


func _init(car_id: String) -> void:
	variant = car_id


func add_hit(info: Dictionary) -> bool:
	if charge >= THRESHOLD or str(info.get("weapon", "")).to_lower() == "special":
		return false
	var dealt := float(info.get("amount", 0))
	# Overkill should only pay for the armor the target had left.
	if info.has("victim"):
		dealt += minf(0, info.victim.health)
	charge = clampf(charge + maxf(0, dealt), 0.0, THRESHOLD)
	return charge >= THRESHOLD


func targets(driver, center: Vector3) -> Array:
	var victims := []
	var radius: float = RANGES.get(variant, 0.0)
	if radius <= 0.0:
		return victims
	for other in driver.get_tree().get_nodes_in_group("combatant"):
		if other == driver or not other.alive or other.shield > 0 or Combatant.allied(driver, other):
			continue
		var at: Vector3 = other.car.global_position
		if center.distance_squared_to(at) > radius * radius:
			continue
		# Resolve at the painted danger zone even if the caster has boosted away.
		var ray := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.7, at + Vector3.UP * 0.5, 1)
		ray.exclude = [driver.car.get_rid(), other.car.get_rid()]
		if driver.car.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			victims.append(other)
	return victims


func can_use(driver) -> bool:
	return _eligible(driver, targets(driver, driver.car.global_position))


func _eligible(driver, exposed: Array) -> bool:
	if variant == "raider":
		# Players may spend the shield at full Heat. Bots wait for a useful refill.
		return driver.is_player or driver.car.heat < driver.car.heat_max * 0.6
	if variant == "scrap":
		return driver.health <= driver.max_health - 20
	var center: Vector3 = driver.car.global_position
	for foe in exposed:
		if driver.is_player:
			return true
		# AI should set the trap on a crossing line, not on a car
		# already accelerating out of reach.
		var predicted: Vector3 = foe.car.global_position + foe.car.linear_velocity * TELEGRAPH
		if predicted.distance_to(center) <= RANGES[variant]:
			return true
	return false


func activate(driver) -> bool:
	if MatchAuthority.current().is_networked() or not driver.alive or driver.ceasefire or driver.stunned > 0.0:
		return false
	if charge < THRESHOLD or windup > 0.0:
		return false
	var exposed := targets(driver, driver.car.global_position)
	if not _eligible(driver, exposed):
		return false
	charge = 0.0
	windup = TELEGRAPH if variant in RANGES else 0.0
	_started = Engine.get_physics_frames()
	announce(driver, driver.car.global_position, windup)
	if windup > 0.0:
		for foe in exposed:
			var brain := foe.car.get_node_or_null("Brain") as BotDriver
			if brain:
				brain.warn_pulse(origin, windup)
		return true
	if variant == "raider":
		driver.car.add_heat(driver.car.heat_max)
		driver.shield = maxf(driver.shield, 2.0)
	else:
		driver.heal(30.0)
		driver.shield = maxf(driver.shield, 1.0)
	payoff(driver)
	return true


## The physical clock pauses with the match. A wreck or a round reset
## cancels its windup. No tween or HUD callback ever deals damage.
func advance(driver, delta: float) -> void:
	if windup <= 0.0 or _started == Engine.get_physics_frames():
		return
	if not driver.alive or driver.ceasefire or MatchAuthority.current().is_networked():
		windup = 0.0
		return
	windup = maxf(0.0, windup - delta)
	if windup > 0.00001:
		return
	windup = 0.0
	payoff(driver)
	var drained := 0.0
	for victim in targets(driver, origin):
		var at: Vector3 = victim.car.global_position
		var before: float = victim.health
		victim.take_hit({"attacker": driver, "amount": DAMAGE[variant], "weapon": "special",
			"point": at, "normal": (origin - at).normalized(), "central": true, "impulse": impulse(at)})
		var loss := maxf(0.0, before - maxf(0.0, victim.health))
		drained += loss
		if variant == "police" and victim.alive and loss > 0.0:
			SpecialWeapons.of(victim).apply_freeze(1.15)
		contact(driver, victim, loss)
	if variant == "toxic":
		driver.heal(minf(drained, 25))


func impulse(at: Vector3) -> Vector3:
	var force := 14500.0 if variant == "desert" else 4000.0
	return ((at - origin).normalized() + Vector3.UP * 0.34) * force


func announce(driver, where: Vector3, seconds: float) -> void:
	origin = where
	_arcs = 0
	SHOW.cue(driver, variant, origin, RANGES.get(variant, 0.0), seconds)


func payoff(driver) -> void:
	SHOW.resolve(driver, variant, origin, RANGES.get(variant, 0.0))
	if variant in ["raider", "scrap"] and SHOW.nearby(driver, origin):
		_guard(driver.car, CarRoster.info(variant).accent, 2.0 if variant == "raider" else 1.0)


func contact(driver, victim: Combatant, amount: float) -> void:
	SHOW.contact(driver, victim, amount)
	var at := victim.car.global_position
	if _arcs < 4 and SHOW.nearby(driver, origin):
		_arcs += 1
		_impact(driver.car.get_parent(), origin, at, CarRoster.info(variant).accent)


## A full charge pulls the pad's woven pattern up the car. The contracting
## gold ring reads as a catch, distinct from the outgoing danger perimeter.
## Nearby drivers get a tell, even when the charge came from a distant hit.
func received(driver: Combatant) -> void:
	var car := driver.car
	if UserSettings.reduced_motion or DisplayServer.get_name() == "headless" or not SHOW.nearby(driver, car.global_position):
		return
	var lace := MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2(5.5, 7.6)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/pickup_ring.gdshader")
	var gold := Color("ffcf56")
	mat.set_shader_parameter("tint", gold)
	disc.material = mat
	lace.mesh = disc
	lace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lace.position.y = -0.29
	car.add_child(lace)
	var rise := lace.create_tween().set_parallel()
	rise.tween_property(lace, "position:y", 1.18, 0.56)
	rise.tween_property(lace, "scale", Vector3(0.04, 1.0, 0.04), 0.56).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	rise.chain().tween_callback(lace.queue_free)
	var tint: Color = CarRoster.info(variant).accent
	FX.burst(car, car.global_position, {"amount": 21, "lifetime": 0.55, "radius": 1.68,
		"spread": 8.0, "stretch": 0.36, "width": 0.045, "vel_min": 1.7, "vel_max": 4.0,
		"ramp": FX._ramp([[0.0, gold], [0.45, Color.WHITE], [0.72, tint], [1.0, Color(tint, 0.0)]])})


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
			"direction": Vector3.UP, "spread": 72, "gravity": Vector3.UP * 5.0, "vel_max": 5.0,
			"ramp": FX._ramp([[0, Color("ff5724")], [1, Color(1, 0.24, 0.06, 0)]])})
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

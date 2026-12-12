extends RefCounted

## Offline garage loadouts only. Hits against an enemy's actual armor charge one
## gold slot in the usual carousel. A signature cannot pay for its next use.
const FX := preload("res://scripts/fx/combat_fx.gd")
const THRESHOLD := 65.0
const RANGES := {"hero": 16.0, "desert": 20.0, "police": 17.0, "toxic": 18.0}
const SOUNDS := {"hero": "power_launch", "desert": "power_launch", "police": "freeze_fire",
	"toxic": "napalm_launch", "raider": "boost", "scrap": "pickup_power"}
var variant: String
var charge := 0.0
var _hint_until := 0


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
				_hint_until = Time.get_ticks_msec() + 1200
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
	_hint_until = 0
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
	shell.scale = Vector3(1.85, 1.4, 3.3)
	shell.position.y = 0.2
	car.add_child(shell)
	var tw := shell.create_tween()
	tw.tween_interval(duration - 0.28)
	tw.tween_method(func(weight): mat.set_shader_parameter("strength", weight), 1.0, 0.0, 0.28)
	tw.tween_callback(shell.queue_free)
	if variant == "scrap":
		for side in [-1, 1]:
			FX.sparks(car, car.to_global(Vector3(1.1 * side, 0.12, 0.5)), Vector3.UP, ink)


## Stolen armor flies back to Noor. Bader's arc jumps the other way.
func _impact(world: Node, from: Vector3, to: Vector3, ink: Color) -> void:
	if variant == "hero":
		FX.burst(world, to, {"amount": 7, "cloud": 1, "size": 2.5, "lifetime": 0.7,
			"direction": Vector3.UP, "spread": 72, "gravity": Vector3.UP * 5.0, "vel_max": 5.0})
	elif variant == "police" or variant == "toxic":
		var siphon := variant == "toxic"
		var path := from - to if siphon else to - from
		var speed := path.length() / 0.32
		FX.burst(world, to if siphon else from, {"amount": 15, "stretch": 0.48 if siphon else 1.45,
			"width": 0.078, "spread": 4.5, "lifetime": 0.36, "explosiveness": 0.7,
			"direction": path.normalized(), "damping": 0, "radius": 0.6,
			"vel_min": speed * 0.9, "vel_max": speed * 1.2,
			"ramp": FX._ramp([[0.0, ink], [0.68, ink], [1.0, Color(ink, 0.0)]])})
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
	var mat := FX.glow_mat(ink, 1.25)
	var ring := TorusMesh.new()
	ring.rings = 48
	ring.ring_segments = 5
	ring.inner_radius = 0.96
	ring.outer_radius = 1.0
	ring.material = mat
	for i in 3:
		var front := MeshInstance3D.new()
		front.mesh = ring
		front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		blast.add_child(front)
		front.rotation.z = (i - 1) * 0.035
		front.position.y = 0.05 + i * 0.22
		var tw := front.create_tween()
		tw.tween_property(front, "scale", Vector3(radius, 0.25, radius), 0.28 + i * 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_callback(front.queue_free)
	FX.flash_light(blast, at + Vector3.UP, ink, 7.5, 12.0, 0.55)
	FX.burst(blast, at, {"amount": 28, "lifetime": 0.68, "vel_min": 6.0,
		"vel_max": 14.0, "radius": 1.75, "stretch": 0.57, "width": 0.055,
		"spread": 85.0, "ramp": FX._ramp([[0.0,Color.WHITE],[0.2,ink],[1.0,Color(ink,0.0)]]), "gravity": Vector3.DOWN * 9.0})
	FX._free_after(blast, 1.3)
	AudioDirector.play_sfx(SOUNDS[variant], at, -3.0)


func draw(ci: CanvasItem, center: Vector2, selected: bool) -> void:
	var info := CarRoster.info(variant)
	var ready := charge >= THRESHOLD
	var tint: Color = UITheme.GOLD if ready else info.accent
	var start := center - Vector2(252, 119)
	UITheme.plate(ci, Rect2(start, Vector2(226, 32)), Color("08131efa"), 6)
	var status := "READY" if ready else "%d%%" % floori(100.0 * charge / THRESHOLD)
	if ready and not selected:
		status = "CYCLE"
	elif ready and Time.get_ticks_msec() < _hint_until:
		status = "GET CLOSE"
		tint = UITheme.HOT
	HudIcons.draw_emblem(ci, info.emblem, start + Vector2(18, 14), 13, tint)
	UITheme.type(ci, start + Vector2(36, 20), info.signature, 16, UITheme.IVORY, true)
	UITheme.type(ci, start + Vector2(153, 20), status, 14, tint)
	ci.draw_rect(Rect2(start + Vector2(7, 27), Vector2(211, 3)), Color(tint, 0.2))
	ci.draw_rect(Rect2(start + Vector2(7, 27), Vector2(211.0 * charge / THRESHOLD, 3)), tint)

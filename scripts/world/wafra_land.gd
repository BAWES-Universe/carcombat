extends RefCounted
## The CPU samples both the visual terrain and the collider on an 8 m
## lattice. Coordinates, road widths and farm boundaries are in world metres.
const STOPS := preload("res://scripts/world/frontier_stops.gd")
const CELL := 8.0
const HALF := 1088.0
const DEPTH := 9.0
# Reflect each point into four quadrants, starting in diagonally opposite
# pairs. Even short grids span the frontier. These points sit on terrain vertices.
const GRID := [
	Vector2(96, 928), Vector2(928, 96), Vector2(344, 344), Vector2(640, 680),
	Vector2(144, 696), Vector2(696, 152), Vector2(368, 840), Vector2(872, 384)
]


static func wadi(z: float) -> float:
	return 224.0 + sin(z * PI / 240.0) * 34.0 * smoothstep(14, 95, absf(fposmod(z + 240, 480) - 240))


static func drop(p: Vector2) -> Vector2:
	var approach := Vector2(72 * signf(p.x), 0) if absf(p.x) > absf(p.y) else Vector2(0, 72 * signf(p.y))
	return p - approach


static func height(x: float, z: float) -> float:
	return STOPS.grade("wafra", x, z, _start_bank(x, z), _start_bank)


static func _start_bank(x: float, z: float) -> float:
	var ground := _ground(x, z)
	# Grade a shared shoulder around each pair of grid slots. Leave the
	# channel and ring road clear even where the wash bends towards the grid.
	var p := Vector2(absf(x), absf(z))
	if p.length_squared() > 412 * 412 and p.length_squared() < 1010 * 1010:
		for seat: Vector2 in GRID:
			if p.distance_squared_to(seat) > 110 * 110:
				continue
			var center := seat + Vector2(12, 0)
			var distance := p.distance_to(center)
			var weight := 1.0 - smoothstep(19, 44, distance)
			if distance >= 44:
				center = drop(seat)
				weight = 1.0 - smoothstep(6, 27, p.distance_to(center))
			if weight > 0:
				weight *= smoothstep(18, 36, absf(p.x - wadi(z))) * smoothstep(16, 39, absf(p.length() - 792))
				return lerpf(ground, _ground(center.x * signf(x), center.y * signf(z)), weight)
	return ground


static func _ground(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	if r > 1060:
		return 0.0
	var d := absf(absf(x) - wadi(z))
	var dx := minf(absf(x), absf(absf(x) - 480))
	var dz := minf(absf(z), absf(absf(z) - 480))
	# The two wadis are fast all the way under the bridges. Vary the width
	# and bank height, leaving a hard-packed bed and alternating sand bars.
	var reach := smoothstep(36, 172, dz)
	var bar := sin(x * 0.017 - z * 0.023)
	var wash := reach * (0.63 + 0.37 * bar)
	var bed := -DEPTH - 4.6 * wash
	var bank := smoothstep(18, 64, d)
	var lip := smoothstep(18, 36, d) * 0.54 + smoothstep(44, 72, d) * 0.46
	var channel := lerpf(bank, lip, wash)
	# Windward slopes run for 100 m or more. The steeper lee faces roll
	# back into a trough, leaving a second, lower route between the crests.
	var swell := sin(0.011 * x + 0.007 * z)
	var wind := cos(0.028 * z + 0.013 * x + 0.75 * swell)
	var ripples := sin(0.048 * x + 0.023 * z)
	var dunes := 10.5 + 5.3 * bar + 4.9 * wind + 2.1 * ripples
	var escarpment := smoothstep(465, 773, maxf(absf(x), absf(z)))
	var crest := smoothstep(-0.19, 0.75, wind + 0.24 * ripples)
	dunes += escarpment * (9.2 + 5.0 * swell + 9.0 * crest)
	dunes += (1.0 - escarpment) * (3.5 + 3.0 * swell + 4.8 * crest)
	var earth := smoothstep(16, 114, minf(dx, dz))
	earth *= smoothstep(112, 183, maxf(dx, dz))
	earth *= smoothstep(16, 112, absf(r - 792))
	var hill := earth * dunes
	# A cut in the western wadi lets drivers leap across the sunken road
	# towards Sadu Camp, or cut into the wash from the shorter south side.
	if x < -32 and x > -200 and absf(z + 120) < 64:
		var takeoff := clampf((-x - 64) / 72.0, 0, 1)
		var approach := 11.0 * takeoff * takeoff * (1.0 - smoothstep(136, 168, -x))
		hill = lerpf(hill, approach, 1.0 - smoothstep(13, 64, absf(z + 120)))
	# Glass Farms: hit the long east-facing slip face at speed to jump
	# the hollow. A wide, gently descending apron catches the landing.
	if x > 504 and x < 752:
		var line := absf(z - 240)
		if line < 86:
			var run := clampf((x - 536) / 64.0, 0, 1)
			var launch := 13.0 * run * run * (1.0 - smoothstep(600, 643, x))
			launch += 7.8 * smoothstep(629, 676, x) * (1.0 - smoothstep(676, 738, x))
			hill = lerpf(hill, launch, (1.0 - smoothstep(18, 86, line)) * (1.0 - smoothstep(722, 752, x)))
	return lerpf(bed, hill, channel) * (1.0 - smoothstep(974, 1042, r))


static func surface() -> ShaderMaterial:
	return preload("res://scripts/world/frontier_material.gd").create(false)


static func build(parent: Node3D) -> void:
	preload("res://scripts/world/frontier_surface.gd").build("wafra", parent, HALF, CELL, 34 if PostFX.light_terrain() else 68, height, surface, _horizon)


static func _horizon(parent: Node3D, material: Material) -> void:
	preload("res://scripts/world/frontier_horizon.gd").build(parent, material, HALF, false)

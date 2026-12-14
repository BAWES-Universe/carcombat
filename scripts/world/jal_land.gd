extends RefCounted
## Jal Al-Zor. The high shelf runs east-west above Kuwait Bay. From each
## interchange, a blind pass, a long haul up the dip slope and a fast drop
## off the scarp all lead back down to the highway.
const STOPS := preload("res://scripts/world/frontier_stops.gd")
const HALF := 1440.0
const CELL := 8.0


static func height(x: float, z: float) -> float:
	return STOPS.grade("jal", x, z, _ground(x, z), _ground)


static func _ground(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	if r >= 1392:
		# The coast falls away beyond the guardrail.
		return -30.0 * smoothstep(1404, 1438, r) * smoothstep(450, 810, z)
	var ax := absf(x)
	var az := absf(z)
	var axis := minf(ax, az)
	var cut := absf(ax - az) * 0.707107
	var ring := absf(r - 832)
	var lane := minf(axis, cut)
	var shelf := 26.0 * smoothstep(165, 465, -z)
	var basin := -12.0 * smoothstep(168, 328, z) * (1.0 - smoothstep(377, 486, z))
	var base := (shelf + basin) * (1.0 - smoothstep(1248, 1380, r))
	if lane < 22 or ring < 22 or r < 136:
		return base
	var town := minf(Vector2(ax - 592, az - 592).length(), Vector2(axis, maxf(ax, az) - 832).length())
	var apron := smoothstep(110, 188, town)
	# Distance from the watershed between adjacent highways. Keep the ridge
	# line broad enough to drift, with no longitudinal corrugations at starts.
	var across := axis * 0.92387953 - maxf(ax, az) * 0.38268343
	var shoulder := smoothstep(26, 132, absf(across))
	var wave := sin(x * 0.016 - z * 0.011) + 0.64 * sin(z * 0.034 + x * 0.021)
	var ribs := cos(z * 0.063 - x * 0.038) + 0.5 * sin(x * 0.101 + z * 0.076)
	var erosion := 24.0 * wave + 8.0 * ribs
	# Longitudinal grade is nearly linear. Ease it at either end to keep
	# traction across the crest. Erosion cuts deeper between approach lanes.
	var crown := 42.0 + 36.0 * smoothstep(380, -510, z) + 9.0 * sin(z * 0.005 + x * 0.003)
	if r > 832:
		crown += 18.0 * smoothstep(440, 1020, ax) + 10.0 * smoothstep(760, 1320, -z)
	# Soft noses blend into the central crossroads and the ring highway.
	var advance := r + erosion * shoulder
	var retreat := erosion * shoulder * smoothstep(22, 117, ring)
	var rise := _grade(advance - 144, 286) * _grade(ring - 22 - retreat, 186 if r < 832 else 242)
	rise *= 1.0 - smoothstep(1254, 1380, r + shoulder * erosion)
	# Escarpments face the bay. A low talus slope, broken benches and a
	# hard cap stand over the road, cut through at intervals by side washes.
	var cliff := axis if ax > az else cut
	var reach := cut if ax > az else axis
	if z > 0:
		cliff = cut if ax > az else axis
		reach = axis if ax > az else cut
	var scar := maxf(0.0, cliff - 24.0) - erosion * shoulder
	var terraces := 0.23 * smoothstep(0, 62, scar) + 0.31 * smoothstep(31, 52, scar)
	terraces += 0.13 * smoothstep(52, 86, scar) + 0.33 * smoothstep(81, 98, scar)
	var wash := smoothstep(0.47, 1.0, sin(0.017 * r + sin(x * 0.005)))
	var slope := smoothstep(22, 138 + shoulder * (58 + erosion), reach)
	var bench := lerpf(terraces, smoothstep(22, 214, cliff), wash * shoulder)
	var profile := lerpf(1.0, bench * slope, smoothstep(8, 72, absf(across)))
	# Tributary canyons cut obliquely into the broadest shelves. Their floors
	# follow the slope of the shelf, spilling onto the lower road shoulders.
	var draw := absf(sin(x * 0.007 + z * 0.005 + 0.53 * sin(z * 0.016 - x * 0.004)))
	var ravine := (1.0 - smoothstep(0.07, 0.52, draw)) * smoothstep(21, 116, absf(across))
	var incision := 0.63 * smoothstep(-0.85, 0.28, cos(x * 0.003 + z * 0.005))
	var rock := profile * smoothstep(22, 65, lane) * rise * apron * (1.0 - incision * ravine)
	var grit := (wave + ribs * 0.64) * (0.42 + shoulder * 1.55)
	return clampf(lerpf(base, crown + grit, rock), -14, 104)


static func _grade(distance: float, run: float) -> float:
	var u := clampf(distance / run, 0, 1)
	return u * 0.7 + smoothstep(0, 1, u) * 0.3


static func at(p: Vector2) -> Vector3:
	return Vector3(p.x, height(p.x, p.y), p.y)


static func build(parent: Node3D) -> void:
	preload("res://scripts/world/frontier_surface.gd").build("jal", parent, HALF, CELL, 40 if PostFX.light_terrain() else 60, height, surface, _horizon)


static func surface() -> ShaderMaterial:
	return preload("res://scripts/world/frontier_material.gd").create(true)


static func _horizon(parent: Node3D, material: Material) -> void:
	preload("res://scripts/world/frontier_horizon.gd").build(parent, material, HALF, true)
	var sea := MeshInstance3D.new()
	var ocean := PlaneMesh.new()
	ocean.size = Vector2(8000, 4200)
	sea.mesh = ocean
	sea.position = Vector3(0, -13.5, 2770)
	sea.material_override = preload("res://scripts/world/coastal_kit.gd").water(false)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(sea)

extends RefCounted
## North-up plans in world metres. The chart, moving radar and both couch
## seats sample a single texture. Nothing here runs in the frame loop.
## Static silhouettes come from the level's actual collision shapes. Roads
## follow the play surfaces (which are mostly painted by world shaders).
const LAND := preload("res://scripts/world/wafra_land.gd")
const JAL := preload("res://scripts/world/jal_land.gd")
const CACHE := &"arena_atlas"
const ROUTES := {
	"shuwaikh": ["Hoist"],
	"souq": ["SpiceGate"],
	"mutla": ["ServiceGate"],
	"safat": ["WestBaggage", "EastBaggage"]
}
const PAPER := "#0b1a26"
const GROUND := "#213947"
const EDGE := "#83a9ba"
const ROAD := "#486674"
const LANE := "#8aa6b4"
const UPPER := "#3e7580"
const RAIL := "#7ec5c9"
const RAMP := "#efbf70"
const ROOF := "url(#steel)"
const YARD := "#2d4755"

var _ink := PackedStringArray()
var _names: Array[Dictionary] = []
var _radius := 1.0


static func for_game(game) -> Dictionary:
	if game.has_meta(CACHE):
		return game.get_meta(CACHE)
	var def: MapDef = game.map if game.map != null else MapRegistry.active()
	var world: Node = game.main.get_node_or_null(def.world_node_name) if game.main else null
	var painter := new()
	var bitmap := painter.render(def, world)
	bitmap.generate_mipmaps()
	var routes: Array[Destructible] = []
	if world:
		for path in ROUTES.get(def.id, []):
			var gate := world.get_node_or_null(path) as Destructible
			if gate:
				routes.append(gate)
	var atlas := {
		"texture": ImageTexture.create_from_image(bitmap),
		"bounds": def.bounds_radius,
		"landmarks": painter._names,
		"routes": routes,
	}
	game.set_meta(CACHE, atlas)
	return atlas


func render(def: MapDef, world: Node) -> Image:
	_radius = def.bounds_radius
	var large := def.id in ["wafra", "jal"]
	var pixels := 1024 if large else 640
	var hill := _ground(world) if world and (large or def.id == "mutla") else null
	var terrain := _relief(hill, pixels, def.id == "jal") if large and hill else null
	_ink.clear()
	_names.clear()
	_ink.append('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%s %s %s %s">' % [
		pixels, pixels, -_radius, -_radius, 2 * _radius, 2 * _radius])
	if not terrain:
		_ink.append('<rect x="-2000" y="-2000" width="4000" height="4000" fill="%s"/>' % PAPER)
	_ink.append('<defs>
		<radialGradient id="sand">
			<stop stop-color="#2b4350"/>
			<stop offset="0.72" stop-color="#213947"/>
			<stop offset="1" stop-color="#152938"/>
		</radialGradient>
		<linearGradient id="steel" x1="0" y1="0" x2="0.2" y2="1">
			<stop stop-color="#92a8b4"/><stop offset="1" stop-color="#637d8d"/>
		</linearGradient>
	</defs>')
	if def.id == "furnace":
		_pitch()
	else:
		if not terrain:
			_circle(Vector2.ZERO, _radius, "url(#sand)")
		if hill:
			_ridges(hill, def.id)
		_survey(def)
		for site in def.zones_of_type("poi"):
			var c := Vector2(site.pos.x, site.pos.z)
			_names.append({"name": site.name, "pos": c, "radius": site.radius})
			_circle(c, site.radius * 0.64, "none", "#80bfae", 3)
		if world:
			_structures(world, def.id == "jal")
		_tunnels(def.id)
		if large:
			_circle(Vector2.ZERO, _radius * 1.09, "none", PAPER, _radius * 0.2)
		_circle(Vector2.ZERO, _radius * 0.99, "none", EDGE, _radius * 0.012)
		if def.id == "jal":
			# The Bay is outside the guardrail along the southern rim.
			_path("M-1234 631 A1386 1386 0 0 0 1234 631", "none", "#54bfd1", 16)
			_path("M-1234 678 A1408 1408 0 0 0 1234 678", "none", "#265b73", 8)
	_ink.append('</svg>')
	var bitmap := Image.new()
	if bitmap.load_svg_from_string("".join(_ink)) != OK:
		# Custom templates can compile out the SVG module. Retain a clean
		# backing plate and the independently projected names and symbols.
		if terrain:
			return terrain
		bitmap = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		bitmap.fill(Color(GROUND))
	elif terrain:
		terrain.blend_rect(bitmap, Rect2i(Vector2i.ZERO, bitmap.get_size()), Vector2i.ZERO)
		return terrain
	return bitmap


func _mark(title: String, x: float, z: float) -> void:
	_names.append({"name": title, "pos": Vector2(x, z)})


func _circle(p: Vector2, r: float, fill: String, edge := "none", width := 1.0) -> void:
	_ink.append('<circle cx="%s" cy="%s" r="%s" fill="%s" stroke="%s" stroke-width="%s"/>' % [
		p.x, p.y, r, fill, edge, width])


func _path(d: String, fill: String, edge := "none", width := 1.0, dash := "") -> void:
	var extra := ' stroke-dasharray="%s"' % dash if dash else ""
	_ink.append('<path d="%s" fill="%s" stroke="%s" stroke-width="%s" stroke-linejoin="round"%s/>' % [
		d, fill, edge, width, extra])


func _point(p: Vector2) -> String:
	return "%.2f %.2f" % [p.x, p.y]


func _quad(c: Vector2, side: Vector2, along: Vector2) -> String:
	return "M%s L%s %s %s Z" % [
		_point(c - side - along), _point(c + side - along),
		_point(c + side + along), _point(c - side + along)]


func _street(d: String, width: float, dash := "3 3") -> void:
	_path(d, "none", "#162a36", width * 1.17)
	_path(d, "none", "#5d8290" if _radius > 500 else ROAD, width)
	_path(d, "none", LANE, width * (0.13 if _radius > 500 else 0.07), dash)


func _ring(r: float, width: float) -> void:
	_circle(Vector2.ZERO, r, "none", "#162a36", width * 1.18)
	_circle(Vector2.ZERO, r, "none", "#5d8290" if _radius > 500 else ROAD, width)
	_circle(Vector2.ZERO, r, "none", LANE, width * 0.07)


func _chevrons(c: Vector2, up: Vector2, spread: float) -> void:
	var v := up * spread
	var w := v.orthogonal()
	for i in [-0.6, 0.6]:
		var tip: Vector2 = c + v * (i + 0.32)
		_path("M%s L%s %s" % [_point(tip - w - v * 0.67), _point(tip), _point(tip + w - v * 0.67)],
			"none", RAMP, spread * 0.44)


func _overpass(x: float, length: float, span: float) -> void:
	_path(_quad(Vector2(x, 0), Vector2(span, 0), Vector2(0, length)), UPPER, RAIL, 0.75)
	for side: int in [-1, 1]:
		_chevrons(Vector2(x, side * (length - 9)), Vector2.UP * side, span * 0.69)


func _ground(world: Node) -> CollisionShape3D:
	var ground := world.get_node_or_null("Ground")
	if not ground or not ground.get_child_count():
		return null
	var node := ground.get_child(0) as CollisionShape3D
	return node if node and node.shape is HeightMapShape3D else null


## Bake shaded relief at the collision grid's native resolution, once per
## match. Light from the NW picks out which side of a ridge faces the road.
## Heights come straight from the gameplay samples, including the salt flats.
func _relief(node: CollisionShape3D, pixels: int, jal: bool) -> Image:
	var map := node.shape as HeightMapShape3D
	var n := map.map_width
	var heights := map.map_data
	var step := node.scale.x
	var grid := Image.create(n, n, false, Image.FORMAT_RGBA8)
	grid.fill(Color(PAPER))
	var middle := (n - 1) / 2
	var low := Color("3e636f") if jal else Color("132531")
	var sand := Color("273e49") if jal else Color("1f3a44")
	var terrace := Color("685747") if jal else Color("37534d")
	var crest := Color("b78b5f") if jal else Color("847550")
	var summit := 98.0 if jal else 40.0
	for z in range(1, n - 1):
		var dy := (z - middle) * step
		if absf(dy) > _radius:
			continue
		var span := mini(middle - 1, ceili(sqrt(_radius * _radius - dy * dy) / step))
		for x in range(middle - span, middle + span + 1):
			var i := z * n + x
			var h := heights[i] * step
			var slope := (heights[i + 1] - heights[i - 1] + heights[i + n] - heights[i - n]) * 0.5
			var ink := sand.lerp(low, smoothstep(0, 12, -h))
			if h > 0:
				ink = sand.lerp(terrace, smoothstep(0, summit * 0.25, h))
				ink = ink.lerp(crest, smoothstep(summit * 0.32, summit, h))
			ink *= 1.0 + clampf(slope * 0.70, -0.48, 0.53)
			ink.a = 1.0
			grid.set_pixel(x, z, ink)
	# Keep the sample at the centre of the odd grid on the world origin.
	var extent := 2 * ceili(n * step * pixels / (4.0 * _radius))
	grid.resize(extent, extent, Image.INTERPOLATE_BILINEAR)
	var border := (extent - pixels) / 2
	return grid.get_region(Rect2i(border, border, pixels, pixels))


## Trace relief contours on the same grid. Mutla uses filled bands.
func _ridges(node: CollisionShape3D, id: String) -> void:
	var map := node.shape as HeightMapShape3D
	var heights := map.map_data
	var stride := 2 if id == "mutla" else 3
	var pitch := node.scale.x * stride
	var side := ceili(float(map.map_width) / stride)
	var offset := Vector2.ONE * (float(map.map_width - 1) / stride + 1) * 0.5
	var band := BitMap.new()
	var levels := [2, 4] if id == "mutla" else ([10, 25, 45, 65, 85] if id == "jal" else [6, 16, 28, 39])
	for level: int in levels:
		band.create(Vector2i(side, side))
		var threshold := level / node.scale.y
		for z in side:
			var row := z * stride * map.map_width
			for x in side:
				if heights[row + x * stride] > threshold:
					band.set_bit(x, z, true)
		var areas := PackedStringArray()
		for area in band.opaque_to_polygons(Rect2i(0, 0, side, side), 0.75):
			if area.size() < 5:
				continue
			# Join edge midpoints with a quadratic through each sample.
			# This softens the grid staircase without inventing a peak.
			var last := (area[-1] - offset) * pitch
			var outline := PackedStringArray()
			for p in area:
				var corner := (p - offset) * pitch
				outline.append(_point((last + corner) * 0.5) + " Q" + _point(corner))
				last = corner
			var close := _point((last + (area[0] - offset) * pitch) * 0.5)
			areas.append("M" + " ".join(outline) + " " + close + " Z")
		if areas and id == "mutla":
			_path("".join(areas), "#314753" if level == 2 else "#3a505b", "#465b64", pitch * 0.16)
		elif areas:
			var pen := "#a18263" if id == "jal" else "#56746d"
			_path("".join(areas), "none", "#d8b17e" if level >= 45 else pen, 2.0)


func _survey(def: MapDef) -> void:
	match def.id:
		"wafra":
			_frontier(def)
		"jal":
			_escarpment(def)
		"junkyard":
			_ring(74, 10)
			_ring(33, 9)
			_path("M0 -93 V93 M-93 0 H93", "none", ROAD, 9)
			_mark("CROWN", 0, 0)
			_mark("KICKER", 0, -40)
			_mark("STACKS", -52, 36)
			_mark("RUNOFF", 54, 55)
		"canyon":
			_ring(68, 8)
			_path("M-86 0 H86 M0 -86 V86", "none", ROAD, 8)
			for sign_i: int in [-1, 1]:
				var mesa := Vector2(39, 39) * sign_i
				for r in [24, 20, 16]:
					_circle(mesa, r, "none", ROAD, 0.65)
			_mark("SPINE", 0, 0)
			_mark("TANK FARM", 27, -64)
			_mark("MESA", 39, 39)
			_mark("PIPELINE", -68, 18)
		"flare_field":
			_circle(Vector2.ZERO, 62, "none", YARD, 9)
			_path("M-80 0 H80 M0 -80 V80", "none", YARD, 8)
			for r in [80, 86, 91]:
				_circle(Vector2.ZERO, r, "none", ROAD, 0.75)
			for i in 4:
				var hill := Vector2.from_angle((i + 0.5) * PI / 2) * 52
				_circle(hill, 13, YARD, ROAD, 0.65)
				_circle(hill, 8, "none", ROAD, 0.65)
				_circle(hill, 4, ROAD)
				_circle(hill * (11.0 / 52.0), 4.9, "#594737", "#c8955d", 0.75)
			_overpass(53, 45, 5.4)
			_mark("MANIFOLD", 0, 0)
			_mark("STACK", -66, 0)
			_mark("VIADUCT", 53, 0)
		"corniche":
			# The Gulf starts beyond the south edge of the seawall.
			_path("M-94 0 A94 94 0 0 0 94 0 H110 A110 110 0 0 1 -110 0 Z", "#123347")
			_path("M-99 0 A99 99 0 0 0 99 0", "none", "#195069", 4)
			_path("M-105 0 A105 105 0 0 0 105 0", "none", "#1c4358", 1.5)
			_ring(72, 6)
			# Match the eight-point inlay and brass bands in the paving.
			_circle(Vector2.ZERO, 23, YARD, "#9b8967", 1)
			_path("M0 -21 L6 -15 H15 V-6 L21 0 15 6 V15 H6 L0 21 -6 15 H-15 V6 L-21 0 -15 -6 V-15 H-6 Z",
				"#26535f", "#9b8967", 0.8)
			_circle(Vector2(0, -38), 6, ROAD, EDGE, 1)
			_mark("SOUQ", 0, -74)
			_mark("SEA TOWER", 0, -38)
			_mark("DHOW", 0, 60)
			_mark("PLAZA", 0, 0)
		"desal":
			_circle(Vector2.ZERO, 79, "none", ROAD, 1.4)
			for i in 4:
				_circle(Vector2.from_angle((i + 0.5) * PI / 2) * 60, 10.6, YARD, LANE, 0.6)
			_path("M0 -79 V79", "none", ROAD, 6.4)
			# Rounded ends match chan_dist() in Desal Works.
			for r: int in [18, 13, 8]:
				var d := "M-58 %d H58 a%d %d 0 0 0 0 %d H-58 a%d %d 0 0 0 0 %d Z"
				_path(d % [r, r, r, -2 * r, r, r, 2 * r], "#166883" if r == 8 else "#14516a", "#468da1", 0.55)
			for z in [-26, 26]:
				_circle(Vector2(0, z), 3.2, "#805b38", RAMP, 1)
			_overpass(9, 39.5, 4.8)
			_mark("BRINE", -38, 0)
			_mark("INTAKE", 9, 0)
			_mark("SURGE", 0, -26)
			_mark("TANKS", 42, 42)
		"shuwaikh":
			_ring(87, 13)
			_street("M-56 -67 V67 M47 -74 V74 M-96 0 H96", 13)
			_mark("BOND", -47, 0)
			_mark("HOIST", 0, 12)
			_mark("REEFERS", 47, 0)
		"souq":
			_path("M-48 -43 H48 V43 H-48 Z", YARD, "#897b61", 0.7)
			_path("M-94 0 H94 M0 -94 V94 M-54 -69 V69 M54 -69 V69", "none", ROAD, 12)
			_path("M-13 -94 V94 M13 -94 V94", "none", "#897b61", 0.6)
			_mark("SPICES", -29, 0)
			_mark("PEARL", 15, 0)
			_mark("HIGH TABLE", 0, -27)
			_mark("SADU", 29, 51)
		"mutla":
			_ring(88, 8)
			_path("M-73 -64 H73 M-73 64 H73 M-36 -87 V87 M28 -87 V87", "none", ROAD, 10)
			_street("M0 -106 V106", 19)
			_street("M-104 0 H104", 19)
			_chevrons(Vector2(-75, 0), Vector2.RIGHT, 5)
			_chevrons(Vector2(75, 0), Vector2.LEFT, 5)
			_mark("ROUTE 80", -38, 0)
			_mark("SERVICE", 28, 13)
			_mark("THE CUT", 0, -39)
		"safat":
			_ring(150, 14)
			_street("M-150 11 H150 M-107 -105 H107 M-39 -105 V11 M39 -105 V11", 13)
			_street("M0 -179 V179", 31, "9 6")
			for z in [-159, 142]:
				for x in range(-12, 13, 4):
					_path("M%d %d v17" % [x, z], "none", EDGE, 1.8)
			_mark("ARRIVALS", 0, -59)
			_mark("CONTROL", 98, -59)
			_mark("HANGAR", -83, 62)
			_mark("FLIGHT 965", 84, 60)
			_mark("RUNWAY", 0, 122)


## A dashed line under a cyan deck traces a ground-level crossing.
func _tunnels(id: String) -> void:
	if id == "jal":
		# Both spans run north-south. East-west traffic stays below.
		var cuts := "M-24 0 H24 M-24 832 H24"
		_path(cuts, "none", PAPER, 8.0)
		_path(cuts, "none", "#bbd5d9", 3.5, "7 6")
		return
	var crossings := {
		"corniche": "M-35 -74 H35 M-12 -83 V-65 M12 -83 V-65",
		"desal": "M1 0 H17",
		"flare_field": "M44 0 H62",
		"shuwaikh": "M-69 0 H69 M-40 -28 V28",
		"souq": "M-47 0 H47 M-45 -22 H45 M-45 22 H45 M0 -37 V10",
		"mutla": "M0 -18 V18 M28 -18 V18",
		"safat": "M0 -83 V-35 M-39 -83 V-35 M39 -83 V-35 M-104 62 H-62"
	}
	if crossings.has(id):
		_path(crossings[id], "none", PAPER, 2.4, "2.6 2")
		_path(crossings[id], "none", "#bbd5d9", 1.0, "2.6 2")


func _pitch() -> void:
	# Trimmed boards and goal recesses match FurnaceBay. The half colours are
	# tied to the ends, not the current player, even on the second screen.
	_path("M-38 -47 L-26 -59 H26 L38 -47 V47 L26 59 H-26 L-38 47 Z", GROUND, EDGE, 1)
	for sign_i: int in [-1, 1]:
		var stripe := "#805345" if sign_i < 0 else "#245973"
		var line := "#ff955f" if sign_i < 0 else "#52cbe5"
		_path(_quad(Vector2(0, 63.5 * sign_i), Vector2(14, 0), Vector2(0, 4.5)), stripe, line, 1)
		_path(_quad(Vector2(0, 47.5 * sign_i), Vector2(22, 0), Vector2(0, 8.5)), stripe, line, 0.75)
		_path("M-35 0 V%d L-25 %d H25 L35 %d V0" % [46 * sign_i, 56 * sign_i, 46 * sign_i], "none", line, 0.9)
		for z in [50, 53]:
			_path("M-6 %s l6 %s 6 %s" % [(z - 3) * sign_i, 3 * sign_i, -3 * sign_i], "none", line, 0.65)
	_path("M-35 0 H35", "none", EDGE, 0.7)
	_circle(Vector2.ZERO, 13, "none", EDGE, 0.7)
	_mark("CYAN GOAL", 0, 59)
	_mark("ORANGE GOAL", 0, -59)


func _escarpment(def: MapDef) -> void:
	# The eight towns and the central interchange have level aprons.
	for zone in def.zones_of_type("district"):
		var c := Vector2(zone.pos.x, zone.pos.z)
		_mark(zone.name, c.x, c.y)
		_circle(c, zone.radius, YARD, "#607481", 3)
	# Twin gravel tracks cross the cardinal highways and the perimeter
	# road. Warm dashed centres make them distinct at full-map scale.
	var edge := _radius / sqrt(2.0)
	var trails := "M%s L%s M%s L%s" % [
		_point(Vector2(-edge, -edge)), _point(Vector2(edge, edge)),
		_point(Vector2(-edge, edge)), _point(Vector2(edge, -edge))]
	_path(trails, "none", "#302f31", 25)
	_path(trails, "none", "#806957", 18)
	_path(trails, "none", "#d1ac77", 3.5, "18 16")
	_ring(832, 22)
	_street("M-%s 0 H%s M0 -%s V%s" % [_radius, _radius, _radius, _radius], 22, "14 14")


func _frontier(def: MapDef) -> void:
	# Sample the very same dry channels which deform the terrain. Dry beds
	# have dark banks. A light cyan rail signals a bridge above the bed.
	for side: int in [-1, 1]:
		var coords := PackedStringArray()
		for z in range(-1008, 1009, 16):
			coords.append(_point(Vector2(side * LAND.wadi(z), z)))
		var wadi := "M" + " ".join(coords)
		_path(wadi, "none", "#39515a", 52)
		_path(wadi, "none", "#142632", 46)

		for z: int in [-356, 356]:
			var pivot := Vector2(side * 640, z)
			_circle(pivot, 63, "#27544f", "#456e65", 4)
			for r in [17, 32, 47]:
				_circle(pivot, r, "none", "#386960", 5)
	for zone in def.zones_of_type("district"):
		var c := Vector2(zone.pos.x, zone.pos.z)
		_mark(zone.name, c.x, c.y)
		_path(_quad(c, Vector2(103, 0), Vector2(0, 103)), YARD, ROAD, 3)
		for i: int in [-1, 1]:
			for j: int in [-1, 1]:
				var acre := c + Vector2(i, j) * 61
				if sin(acre.x / 152.79) * sin(acre.y / 152.79) > 0:
					_path(_quad(acre, Vector2(39, 0), Vector2(0, 39)), "#27544f")
	_ring(792, 24)
	_street("M-923 -480 H923 M-1040 0 H1040 M-923 480 H923 M-480 -923 V923 M0 -1040 V1040 M480 -923 V923", 22, "14 14")
	for side: int in [-1, 1]:
		for z: int in [-480, 0, 480]:
			var p := Vector2(224 * side, z)
			_path(_quad(p, Vector2(64, 0), Vector2(0, 10)), UPPER, RAIL, 4)
			_path("M%s v36" % _point(p - Vector2(0, 18)), "none", PAPER, 3, "6 5")


func _structures(world: Node, jal: bool) -> void:
	var stone := PackedStringArray()
	var palms := PackedStringArray()
	var decks := PackedStringArray()
	var walls := PackedStringArray()
	var ramps: Array[CollisionShape3D] = []
	var frontier := _radius > 500
	for node: CollisionShape3D in world.find_children("*", "CollisionShape3D", true, false):
		var body := node.get_parent()
		# Gates, the Shuwaikh hoist and other destructibles change during
		# play. Do not stamp a permanent obstacle over an opening shortcut.
		if not body is StaticBody3D or body.has_meta("destructible") or node.disabled:
			continue
		if body.name in [&"Ground", &"ArenaBounds", &"Canopy", &"CanopyPier"]:
			continue
		var shape := node.shape
		var tf := node.global_transform
		var c := Vector2(tf.origin.x, tf.origin.z)
		if c.length_squared() >= _radius * _radius:
			continue
		if shape is BoxShape3D:
			var size: Vector3 = shape.size
			# Classify a town wall or canopy above the local ground so
			# high farmyards don't turn into overpasses on the chart.
			var y := tf.origin.y
			if frontier:
				y -= JAL.height(c.x, c.y) if jal else LAND.height(c.x, c.y)
			# Slanted slabs have a matching wedge, handled below.
			if absf(tf.basis.y.y) < 0.99 or y + size.y * 0.5 <= 0.01:
				continue
			# Overhead canopies and parapets would bury travel lanes at
			# chart scale. The bridges already have bright edge rails.
			if (y > 12 and size.y < 1.5) or (frontier and size.y < 1.1 and size.x * size.z < 20):
				continue
			if size.x * size.z < 0.6 or size.x > _radius * 2 or size.z > _radius * 2:
				continue
			var a := Vector2(tf.basis.x.x, tf.basis.x.z) * (size.x * 0.5)
			var b := Vector2(tf.basis.z.x, tf.basis.z.z) * (size.z * 0.5)
			var d := _quad(c, a, b)
			if (size.y < 1.5 and y >= 4) or body.name in [&"CrownDeck", &"SpineDeck"]:
				decks.append(d)
			elif y - size.y * 0.5 < 3:
				walls.append(d)
		elif shape is CylinderShape3D:
			if jal and shape.radius > 3:
				# Natural limestone cover, distinct from the buildings.
				_circle(c, shape.radius, "#352f30", "#9a8267", 2.3)
				_circle(c - Vector2.ONE * shape.radius * 0.18, shape.radius * 0.62, "#886c51")
			elif shape.radius >= 1.0:
				_circle(c, shape.radius, ROOF, PAPER, 1.0)
				_circle(c, shape.radius * 0.72, "none", "#b6c8ce", 0.65)
			elif frontier:
				# At this scale the crown is a better locator than a subpixel trunk.
				palms.append("M%s l5 5 -5 5 -5 -5 Z" % _point(c - Vector2(0, 5)))
		elif shape is ConvexPolygonShape3D:
			if body.name == &"Outcrops":
				stone.append(_footprint(tf, shape.points))
			elif shape.points.size() == 6:
				ramps.append(node)
			else:
				# Freighter 965 has detailed convex hulls for the wings,
				# engine nacelles, nose and tail. Preserve its silhouette.
				walls.append(_footprint(tf, shape.points))
	if stone:
		_path("".join(stone), "#45382d", "#c39b73", 1.9)
	if palms:
		_path("".join(palms), "#458774")
	var pen := clampf(_radius * 0.0075, 0.7, 3.0)
	if (walls or decks) and not frontier:
		_ink.append('<g transform="translate(%s %s)">' % [pen * 0.95, pen * 1.95])
		_path("".join(decks) + "".join(walls), "#122331", "#122331", pen * 2.5)
		_ink.append('</g>')
	if decks:
		_path("".join(decks), UPPER, RAIL, pen)
	if walls:
		var d := "".join(walls)
		if frontier:
			_path(d, ROOF, "#91acb4", 1.6)
		else:
			_path(d, PAPER, PAPER, pen * 2.5)
			_path(d, ROOF, "#a1b6c1", pen * 0.65)
	for ramp in ramps:
		_draw_ramp(ramp)


func _footprint(tf: Transform3D, points: PackedVector3Array) -> String:
	var vertices := PackedVector2Array()
	for p in points:
		var global := tf * p
		vertices.append(Vector2(global.x, global.z))
	var hull := PackedStringArray()
	for vertex in Geometry2D.convex_hull(vertices):
		hull.append(_point(vertex))
	return "M" + " ".join(hull) + "Z"


func _draw_ramp(node: CollisionShape3D) -> void:
	var tf := node.global_transform
	var points: PackedVector3Array = node.shape.points
	var top := -INF
	for p in points:
		top = maxf(top, (tf * p).y)
	var lip := PackedVector2Array()
	for p in points:
		var v := tf * p
		if is_equal_approx(v.y, top):
			lip.append(Vector2(v.x, v.z))
	if lip.size() != 2:
		return
	var c := Vector2(tf.origin.x, tf.origin.z)
	var uphill := ((lip[0] + lip[1]) * 0.5 - c).normalized()
	var span := lip[0].distance_to(lip[1])
	_path(_footprint(tf, points), "#594f40", "#c79959", span * 0.065)
	_chevrons(c, uphill, span * 0.31)

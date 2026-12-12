extends RefCounted

## Al Jahra reclamation works. All coordinates in this builder are visual only.
## Station frames face inwards (+Z towards the playable ring). Even the moving
## magnet and its load stay behind the barrier, with no physics or net state.
const STEEL := Color("3c4246")
const IRON := Color("1e242b")
const OXIDE := Color("993c22")
const SAFETY := Color("f4a327")
const CHALK := Color("d7cab3")
const GLASS := Color("293944")
const LAMP := Color("ffca777f")
const ARC := Color("afeaff7f")
const TAIL := Color("ff3b147f")
const SCRAP := [
	Color("5c6157"),
	Color("b6391e"),
	Color("313b42"),
	Color("9ea398"),
	Color("7e452b"),
	Color("648899"),
	Color("b97e38"),
	Color("577061")
]
const SIGNS := preload("res://assets/fonts/black_ops_one.ttf")
const STENCIL := preload("res://assets/fonts/kenney_future_narrow.ttf")
const SLAT := Basis(Vector3.RIGHT, PI * 0.5)

var _yard: Node3D
var _rng := RandomNumberGenerator.new()
var _frame := Transform3D.IDENTITY
var _mesh := {}
var _batches := {}
var _steel := ShaderMaterial.new()
var _stacks_top: Array[Vector3] = []
var _performance := false


func build(parent: Node3D) -> void:
	_yard = Node3D.new()
	_yard.name = "ReclamationWorks"
	parent.add_child(_yard)
	_performance = PostFX.quality() == "performance"
	_rng.seed = 7201982
	_steel.shader = preload("res://scripts/shaders/yard_metal.gdshader")
	_steel.set_shader_parameter("patina", preload("res://assets/textures/concrete/diffuse.jpg"))
	var tube := CylinderMesh.new()
	tube.radial_segments = 10
	tube.rings = 1
	tube.height = 1
	_mesh = {"Steel": BoxMesh.new(), "Pipe": tube, "Hulls": _hull(), "Scrub": _scrub_mesh()}
	# Different silhouettes on each compass bearing keep a location legible at speed.
	_frame = _station(0, 100)
	_marquee()
	_frame = _station(331, 119)
	_crane(1)
	_frame = _station(145, 125)
	_crane(-1)
	_frame = _station(38, 123)
	_water_tower()
	_frame = _station(223, 152)
	_water_tower()
	for spec in [
		[18, 139, 6, "BREAKERS", Color("8b3830")],
		[66, 121, 4, "WELDING", Color("486375")],
		[106, 140, 8, "PARTS", Color("78442c")],
		[177, 122, 5, "SALVAGE", Color("786859")],
		[252, 132, 5, "REPAIRS", Color("476369")],
		[310, 124, 5, "PANEL SHOP", Color("954435")]
	]:
		_frame = _station(spec[0], spec[1])
		_workshop(spec[2], spec[3], spec[4])
	# Industrial skyline beyond the salvage lots.
	for angle in [60, 209, 282, 340]:
		_frame = _station(angle, 177)
		_mill()
	for angle in [14, 49, 84, 123, 157, 198, 230, 271, 297, 331]:
		_frame = _station(angle, _rng.randf_range(103, 108))
		_stacks()
	_exhaust()
	_floodlights()
	_power_lines()
	_frame = Transform3D.IDENTITY
	_details(parent)
	_flush()


func _station(degrees: float, distance: float) -> Transform3D:
	var turn := Basis(Vector3.UP, -deg_to_rad(degrees))
	return Transform3D(turn, turn * Vector3.FORWARD * distance)


# MultiMesh cells bound draw calls and allow the frustum to reject whole lots.
func _put(shape: String, pos: Vector3, scale: Vector3, c: Color, turn := Basis.IDENTITY) -> void:
	var xf := _frame * Transform3D(turn.scaled_local(scale), pos)
	var p := xf.origin
	var cell := floori(atan2(p.x, p.z) * 4.0 / PI) if _yard.name == "ReclamationWorks" else 0
	var key := shape + str(cell)
	if not _batches.has(key):
		_batches[key] = {"mesh": _mesh[shape], "items": []}
	_batches[key].items.append([xf, c])


func _flush() -> void:
	for key in _batches:
		var batch: Dictionary = _batches[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = batch.mesh
		mm.use_colors = true
		mm.instance_count = batch.items.size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, batch.items[i][0])
			mm.set_instance_color(i, batch.items[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.name = key
		mi.multimesh = mm
		if mm.mesh != _mesh.Scrub:
			mi.material_override = _steel
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_yard.add_child(mi)
	_batches.clear()


func _box(p: Vector3, size: Vector3, c: Color, turn := Basis.IDENTITY) -> void:
	_put("Steel", p, size, c, turn)


func _pipe(p: Vector3, diameter: float, height: float, c: Color, turn := Basis.IDENTITY) -> void:
	_put("Pipe", p, Vector3(diameter, height, diameter), c, turn)


func _beam(a: Vector3, b: Vector3, t: float, c: Color) -> void:
	var d := b - a
	var up := Vector3.RIGHT if absf(d.normalized().y) > 0.99 else Vector3.UP
	_box((a + b) * 0.5, Vector3(t, t, d.length()), c, Basis.looking_at(d, up))


func _type(msg: String, p: Vector3, height: float, color: Color, narrow := false) -> void:
	var text := Label3D.new()
	text.font = STENCIL if narrow else SIGNS
	text.text = msg
	text.pixel_size = height / 120.
	text.font_size = 144
	text.modulate = color
	text.outline_size = 0
	text.double_sided = false
	text.shaded = false
	text.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	text.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	text.transform = _frame * Transform3D(Basis.IDENTITY, p)
	_yard.add_child(text)


func _marquee() -> void:
	for s in [-1, 1]:
		var x: float = s * 13
		for z in [0, -2]:
			_box(Vector3(x, 6.5, z), Vector3(.65, 13, .65), OXIDE)
			_beam(Vector3(x, 2, z), Vector3(x - s * 5, 7, z), .42, SAFETY)
		for i in 6:
			_beam(Vector3(x, i * 2, -2 * (i % 2)), Vector3(x, i * 2 + 2, -2 + 2 * (i % 2)), .23, STEEL)
		_box(Vector3(x, 13.25, 0), Vector3(.35, .55, .35), TAIL)
		_box(Vector3(x, 10, .45), Vector3(1.5, 6, .44), SAFETY)
		for y in 4:
			_box(Vector3(x, 8 + 1.35 * y, .71), Vector3(1.65, .61, .07), IRON, Basis(Vector3.BACK, s * .48))
	_box(Vector3(0, 10, 0), Vector3(26, 6, .8), IRON)
	for y in [7, 13]:
		_box(Vector3(0, y, .28), Vector3(28.5, .55, .5), OXIDE)
		_box(Vector3(0, y, .58), Vector3(27, .15, .12), LAMP)
	for i in 11:
		var x := i * 2.4 - 12
		_beam(Vector3(x, 13, .2), Vector3(x, 13.46, 1.3), .12, IRON)
		_box(Vector3(x, 13.4, 1.3), Vector3(.88, .16, .4), ARC)
	_type("JUNKYARD HEAT", Vector3(0, 10, .46), 2.42, Color("ffbb3d"))


func _crane(s: int) -> void:
	# A lattice pedestal, counterweighted machinery house, triangulated boom,
	# backstay, paired lines, suspended lifting magnet, and an entire car shell.
	_pipe(Vector3(0, 1, 0), 12, 2, STEEL)
	for x in [-1, 1]:
		for z in [-1, 1]:
			var foot := Vector3(x * 4, 0, z * 4)
			var top := Vector3(x * 3, 15, z * 3)
			_beam(foot, top, .73, SAFETY)
			for i in 4:
				var a := foot.lerp(top, i * .25)
				var b := foot.lerp(top, (i + 1) * .25)
				_beam(a, b * Vector3(-1, 1, 1), .34, OXIDE)
				_beam(a, b * Vector3(1, 1, -1), .34, STEEL)
	_box(Vector3(0, 15, 0), Vector3(11, 1.2, 10), IRON)
	_pipe(Vector3(0, 16, 0), 8, 1.4, SAFETY)
	_box(Vector3(-s * 4, 19, 0), Vector3(13, 4.5, 8), Color(SAFETY, .1))
	_box(Vector3(-s * 10, 19, 0), Vector3(4, 5, 8.2), STEEL)
	for i in 8:
		_box(Vector3(-s * (i * .48 + 2), 19, 4.05), Vector3(.3, 2.6, .18), IRON)
	_box(Vector3(s * 2, 19, 4), Vector3(4.2, 5, 4), SAFETY)
	_box(Vector3(s * 2, 19.7, 6.05), Vector3(3.8, 2.7, .1), GLASS)
	_box(Vector3(s * 2, 21.72, 4), Vector3(5.1, .3, 5.1), IRON)
	_box(Vector3(s * 2, 21.4, 6.34), Vector3(3.1, .18, .2), ARC)
	for offset in [-1.72, 0, 1.72]:
		_box(Vector3(s * 2 + offset, 19.7, 6.18), Vector3(.14, 3.1, .1), STEEL)
	var foot := Vector3(s * 2, 19, 0)
	var tip := Vector3(s * 36, 38, 0)
	for z in [-1, 1]:
		var side: Vector3 = Vector3.BACK * z * 1.45
		var link := Vector3(-s * 3, 33, z * 1.5)
		_beam(link, Vector3(-s * 9, 21, z * 2.5), .45, IRON)
		_beam(link, foot + side, .45, SAFETY)
		_beam(link, tip + side, .16, IRON)
		for rail in [side, side + Vector3.UP * 3.1]:
			_beam(foot + rail, tip + rail, .4, SAFETY)
		for i in 15:
			var a := foot.lerp(tip, i / 15.)
			var b := foot.lerp(tip, (i + 1) / 15.)
			_beam(a + side + Vector3.UP * (i % 2) * 3.1, b + side + Vector3.UP * (1 - i % 2) * 3.1, .27, SAFETY)
			_beam(a + side, b - side, .23, OXIDE)
	_box(tip + Vector3.UP * 1.55, Vector3(3, 3.5, 3.6), SAFETY)
	_pipe(tip + Vector3.UP * 1.5, 2.1, 4, STEEL, SLAT)
	_box(tip + Vector3.UP * 3.6, Vector3(.5, .55, .5), TAIL)
	var parked := _batches
	_batches = {}
	var fixed := _yard
	var station := _frame
	_yard = Node3D.new()
	_yard.name = "Hoist"
	_yard.transform = station * Transform3D(Basis.IDENTITY, tip)
	fixed.add_child(_yard)
	_frame = Transform3D.IDENTITY
	for z in [-1, 1]:
		_beam(Vector3(0, 0, z * 1.3), Vector3(0, -16, z * .4), .13, IRON)
	_pipe(Vector3(0, -16, 0), 1.35, 1, OXIDE)
	for i in 3:
		var p := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 3) * 1.3
		_beam(Vector3(0, -16, 0), Vector3(0, -18.5, 0) + p, .14, STEEL)
	_pipe(Vector3(0, -18.8, 0), 3.3, .89, IRON)
	_pipe(Vector3(0, -18.75, 0), 3.36, .28, SAFETY)
	_put("Hulls", Vector3(0, -21.3, 0), Vector3.ONE * 1.6, OXIDE, Basis(Vector3.BACK, .29))
	_flush()
	_batches = parked
	var period := _rng.randf_range(3.7, 5.4)
	if _yard.is_inside_tree():
		var swing := _yard.create_tween().set_loops().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
		swing.tween_property(_yard, "rotation:z", .088, period)
		swing.tween_property(_yard, "rotation:z", -.088, period)
	_yard = fixed
	_frame = station


func _workshop(bays: int, msg: String, paint: Color) -> void:
	var w := bays * 7.0
	var h := _rng.randf_range(9.2, 13.9)
	_box(Vector3(0, h * .5, 0), Vector3(w, h, 23), Color(paint, .1))
	# Clerestory, roof overhangs and corrugated shallow pitched roof.
	for side in [-1, 1]:
		_box(Vector3(0, h + 1, side * 6.25), Vector3(w + 1.8, .39, 13), STEEL, Basis(Vector3.RIGHT, side * .158))
		_box(Vector3(side * (w * .5 + .1), h * .47, 0), Vector3(.26, 1.24, 22.9), CHALK)
	_box(Vector3(0, h + 2.5, 0), Vector3(w - 5, 2.2, 5), IRON)
	_box(Vector3(0, h + 2.8, 2.53), Vector3(w - 6, 1.17, .16), GLASS)
	_box(Vector3(0, h + 3.7, 0), Vector3(w - 3, .4, 5.8), STEEL)
	for i in range(bays * 3 - 3):
		var px := 4.5 - w * .5 + i * 2.33
		_box(Vector3(px, h + 2.8, 2.66), Vector3(1.96, 1.02, .17), LAMP if _rng.randf() > .51 else STEEL)
	for i in bays:
		var x := 3.5 - w * .5 + i * 7.0
		_box(Vector3(x, 3.3, 11.65), Vector3(6.2, 6.6, .34), IRON)
		var gap := _rng.randf_range(.3, 4.2)
		_box(Vector3(x, 3.35 + gap * .5, 11.86), Vector3(5.8, 6.7 - gap, .24), Color(Color("778489"), .1))
		_box(Vector3(x, gap, 12.04), Vector3(5.8, .2, .2), SAFETY)
		for y in range(1, 6):
			if y > gap:
				_box(Vector3(x, y, 12.01), Vector3(5.84, .063, .084), STEEL)
		_box(Vector3(x - 3.5, h * .5, 11.9), Vector3(.44, h, .75), STEEL)
		_box(Vector3(x - 3.5, 1.5, 11.9), Vector3(.52, 3, .82), SAFETY)
		_box(Vector3(x, 7.35, 12.5), Vector3(6.8, .26, 2.8), CHALK)
		_box(Vector3(x, 7.12, 13.11), Vector3(3.8, .22, .45), ARC)
		_box(Vector3(x, h - .96, 11.6), Vector3(6, .87, .26), GLASS)
		for k in 4:
			var pixel := LAMP if _rng.randf() < .26 else Color("809098")
			_box(Vector3(x + 1.43 * (k - 1.5), h - .96, 11.8), Vector3(1.26, .67, .2), pixel)
	# Freestanding side office with an observation deck and rooftop ventilation.
	var ox := -w * .5 - 4
	_box(Vector3(ox, 5.5, 8), Vector3(8.4, 11, 9.8), Color(CHALK, .1))
	_box(Vector3(ox, 9, 8), Vector3(8.6, 2.05, 10.2), GLASS)
	for i in 7:
		_box(Vector3(ox + 1.33 * (i - 3), 9, 13.13), Vector3(.16, 2.1, .2), IRON)
	for height in [7.85, 10.89]:
		_box(Vector3(ox, height, 8.4), Vector3(9.65, .48, 11.6), OXIDE)
	_box(Vector3(ox, 12, 7.0), Vector3(4, 2, 5), STEEL)
	_pipe(Vector3(ox + 3, 14, 11), .17, 7, IRON)
	_box(Vector3(ox + 3, 17.5, 11), Vector3(.23, .42, .23), TAIL)
	_box(Vector3(0, h + 2, 11.7), Vector3(24, 3.8, .5), IRON)
	_box(Vector3(0, h + 3.95, 11.7), Vector3(24.6, .26, .7), SAFETY)
	_type(msg, Vector3(0, h + 2, 12.03), 2.3, CHALK)


func _water_tower() -> void:
	for k in 6:
		var a := k * TAU / 6.0
		var p := Vector3.BACK.rotated(Vector3.UP, a)
		var q := Vector3.BACK.rotated(Vector3.UP, a + TAU / 6.0)
		_beam(p * 5.0, p * 4 + Vector3.UP * 21, .51, STEEL)
		for j in 3:
			var f := 5. - j / 3.0
			var end := Vector3.UP * (j + 1) * 7
			_beam(p * f + Vector3.UP * j * 7, q * (f - .33) + end, .23, OXIDE)
			_beam(q * f + Vector3.UP * j * 7, p * (f - .33) + end, .23, OXIDE)
	_pipe(Vector3.UP * 10.5, 2.1, 21, STEEL)
	_pipe(Vector3.UP * 21, 13.6, .8, IRON)
	_pipe(Vector3.UP * 25, 12, 8, Color(CHALK, .1))
	_pipe(Vector3.UP * 25, 12.12, 4.2, OXIDE)
	_type("07", Vector3(0, 25, 6.13), 3.2, CHALK)
	for y in [21.7, 27.2, 29.1]:
		_pipe(Vector3.UP * y, 12.3, .23, STEEL)
	_pipe(Vector3.UP * 29.5, 10, .68, STEEL)
	_pipe(Vector3.UP * 30.1, 8, .78, STEEL)
	_pipe(Vector3.UP * 31.65, 1, 3.1, IRON)
	_pipe(Vector3.UP * 33.5, .84, .68, TAIL)


func _mill() -> void:
	for i in 5:
		var x := (i - 2.0) * 10
		var h := _rng.randf_range(12, 27)
		_pipe(Vector3(x, h * .5, 0), 9, h, Color(Color("746755"), .1))
		_pipe(Vector3(x, h, 0), 9.6, .43, IRON)
		_pipe(Vector3(x, h - 2.2, 0), 9.16, 1.4, OXIDE)
		_box(Vector3(x, h * .5, 4.7), Vector3(.84, h, .45), STEEL)
	_box(Vector3(0, 4, 7.1), Vector3(52, 8, 3), STEEL)
	for x in [-7, 4]:
		var h := _rng.randf_range(31, 49)
		_pipe(Vector3(x, h * .5, -9.2), 4, h, IRON)
		for k in 5:
			_pipe(Vector3(x, h - k * 3.1, -9.2), 4.07, 3.09, OXIDE if k % 2 == 0 else CHALK)
		_pipe(Vector3(x, h + 1.6, -9.2), 4.5, .33, STEEL)
		_pipe(Vector3(x, h + 2.3, -9.2), .5, 1.1, TAIL)
		_stacks_top.append(_frame * Vector3(x, h + 1.6, -9.2))


func _exhaust() -> void:
	if _performance:
		return
	var batch := MultiMesh.new()
	batch.mesh = QuadMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.instance_count = _stacks_top.size() * 14
	for i in batch.instance_count:
		var pos := _stacks_top[i / 14]
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
		batch.set_instance_custom_data(i, Color((i % 14) / 14., fmod(i * .724, 1.), 0, 0))
	batch.custom_aabb = AABB(Vector3(-240, 22, -240), Vector3(480, 75, 480))
	var smoke := MultiMeshInstance3D.new()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scripts/shaders/yard_exhaust.gdshader")
	mat.set_shader_parameter("noise_field", preload("res://assets/textures/concrete/diffuse.jpg"))
	smoke.material_override = mat
	smoke.multimesh = batch
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_yard.add_child(smoke)


func _floodlights() -> void:
	# The day shift. Tilt the emitting banks and their steel cradles together,
	# sharing the facade batches instead of six full-range spotlights.
	for i in 6:
		_frame = _station(12 + i * 60, ArenaBounds.RADIUS + 2)
		_pipe(Vector3(0, 8, 0), .52, 16, STEEL)
		_pipe(Vector3(0, 3, 0), .84, 6, SAFETY)
		_box(Vector3(0, 15.2, 0), Vector3(5, .21, 1.9), IRON)
		for side in [-1, 1]:
			_beam(Vector3(0, 13, 0), Vector3(2 * side, 15.2, 0), .21, STEEL)
			_box(Vector3(side * 2.2, 16, 0), Vector3(.21, 2, .38), SAFETY)
		_frame *= Transform3D(Basis(Vector3.RIGHT, .32), Vector3(0, 16.55, 0))
		_box(Vector3.ZERO, Vector3(4.1, 2.21, .5), IRON)
		for side in [-1, 1]:
			for bank in 4:
				_box(Vector3((bank - 1.5) * .97, side * .48, .34), Vector3(.84, .79, .21), ARC)


func _power_lines() -> void:
	var poles := 14
	for i in poles:
		var pole := _station(360.0 * i / poles + 9, 113)
		var next := _station(360.0 * (i + 1) / poles + 9, 113)
		_frame = pole
		_pipe(Vector3(0, 8.25, 0), .44, 16.5, OXIDE)
		_box(Vector3(0, 15.65, 0), Vector3(.32, .3, 4.0), IRON)
		_pipe(Vector3(.7, 13, 0), 1.2, 2.4, STEEL)
		for z in [-1, 1]:
			_pipe(Vector3(0, 16.06, z * 1.7), .19, .68, CHALK)
		_frame = Transform3D.IDENTITY
		for s in [-1, 1]:
			var anchor := Vector3(0, 16.34, s * 1.7)
			var a := pole * anchor
			for k in range(1, 9):
				var t := k / 8.
				var b: Vector3 = (pole * anchor).lerp(next * anchor, t) - Vector3.UP * sin(t * PI) * (3.4 + s * .37)
				_beam(a, b, .084, IRON)
				a = b


# A crumpled two-door body. The windows, vents and trim are vertex-painted
# into the same shared mesh as the shell. No glTF or separate car scene per prop.
func _hull() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [
		Vector2(-2.25, .63),
		Vector2(-1.47, .71),
		Vector2(-.77, 1.36),
		Vector2(.78, 1.27),
		Vector2(1.34, .8),
		Vector2(2.34, .68)
	]
	for s in [-1, 1]:
		var side: Vector3 = Vector3.BACK * s
		for i in 5:
			var a: Vector2 = profile[i]
			var b: Vector2 = profile[i + 1]
			var z1 := 1.0 - maxf(a.y - .72, 0) * .37
			var z2 := 1.0 - maxf(b.y - .72, 0) * .37
			st.set_color(Color.WHITE)
			ArenaMesh._quad(
				st, Vector3(a.x, 0, s), Vector3(a.x, a.y, s * z1), Vector3(b.x, b.y, s * z2), Vector3(b.x, 0, s), side
			)
			if s == 1:
				st.set_color(Color("293640") if i == 1 or i == 3 else Color.WHITE)
				ArenaMesh._quad(
					st,
					Vector3(a.x, a.y, z1),
					Vector3(a.x, a.y, -z1),
					Vector3(b.x, b.y, -z2),
					Vector3(b.x, b.y, z2),
					Vector3.UP
				)
		st.set_color(Color("1e2c30"))
		ArenaMesh._quad(
			st,
			Vector3(-1.33, .74, s * 1.03),
			Vector3(-.74, 1.26, s * .86),
			Vector3(.76, 1.18, s * .88),
			Vector3(1.23, .77, s * 1.03),
			side
		)
		# The silhouette survives without trim, hub caps or window posts.
		if not _performance:
			st.set_color(Color.WHITE)
			ArenaMesh._box(st, Vector3(.28, .98, s * .96), Vector3(.1, .55, .16))
			ArenaMesh._box(st, Vector3(-.42, .46, s), Vector3(3.72, .072, .07))
		st.set_color(Color("393c3f"))
		ArenaMesh._box(st, Vector3(s * 2.22, .32, 0), Vector3(.28, .64, 2))
		for x in [-1.48, 1.5]:
			st.set_color(Color("202125"))
			for i in 8:
				var a := Vector3(x, .21, 1.05 * s)
				var b := a + Vector3.UP.rotated(Vector3.BACK, i * TAU / 8.) * .42
				var c := a + Vector3.UP.rotated(Vector3.BACK, (i + 1) * TAU / 8.) * .42
				st.set_normal(side)
				st.add_vertex(a)
				st.add_vertex(b if s < 0 else c)
				st.add_vertex(c if s < 0 else b)
			if not _performance:
				st.set_color(Color("899597"))
				ArenaMesh._box(st, Vector3(x, .21, 1.07 * s), Vector3(.24, .24, .09))
	st.set_color(IRON)
	ArenaMesh._box(st, Vector3(0, 0, 0), Vector3(4.5, .17, 1.92))
	return st.commit()


func _stacks() -> void:
	for col in 7:
		var count := _rng.randi_range(2, 8)
		var height := .21
		for row in count:
			var spin := _rng.randf_range(-.38, .38)
			var crush := _rng.randf_range(.58, .98)
			var pose := Basis(Vector3.UP, spin) * Basis(Vector3.BACK, _rng.randf_range(-.10, .10))
			var pos := Vector3((col - 3) * 5.2, height, _rng.randf_range(-.39, .39))
			_put("Hulls", pos, Vector3(1, crush, 1), SCRAP[_rng.randi() % SCRAP.size()], pose)
			height += 1.22 * crush
		_box(Vector3((col - 3) * 5.2, height * .5, -3.1), Vector3(5.1, height, 4.4), Color(STEEL, .1))


# A few handmade ribbon leaves per plant with baked ambient occlusion at the base.
func _scrub_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 16:
		var a := i * 2.39
		var reach := _rng.randf_range(.2, 1.0)
		if _performance and i % 2:
			continue
		var d := Vector3.BACK.rotated(Vector3.UP, a)
		var side := Vector3.RIGHT.rotated(Vector3.UP, a) * .07
		var foot := d * reach * .24 - Vector3.UP * .08
		var tip := d * reach * .7 + Vector3.UP * (1.22 - reach) + Vector3.RIGHT * .34
		var mid := foot.lerp(tip, .54) + Vector3.UP * .21
		st.set_normal((Vector3.UP + d).normalized())
		st.set_color(Color("644225"))
		st.add_vertex(foot)
		st.set_color(Color("d1ae50"))
		st.add_vertex(mid - side)
		st.add_vertex(mid + side)
		st.add_vertex(mid + side)
		st.add_vertex(mid - side)
		st.set_color(Color("ffde90"))
		st.add_vertex(tip)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = .95
	st.set_material(mat)
	return st.commit()


# Keep the Crown recognizable from all four approaches. Beacon cages and
# hatch marks stop at the existing deck edges, outside the four ramp lanes.
func _crown() -> void:
	var edge := Junkyard.CROWN_HALF
	for i in 4:
		_frame = Transform3D(Basis(Vector3.UP, i * PI * .5), Vector3.UP * Junkyard.CROWN_H)
		var foot := Vector3(edge - .4, 0, edge - .4)
		_pipe(foot + Vector3.UP * .4, .53, .8, STEEL)
		_pipe(foot + Vector3.UP * 1.9, .25, 2.5, IRON)
		_pipe(foot + Vector3.UP * .77, .58, .2, SAFETY)
		_pipe(foot + Vector3.UP * 3.25, .57, .69, Color("ff7b187f"))
		for y in [2.94, 3.22, 3.57]:
			_pipe(foot + Vector3.UP * y, .64, .083, STEEL)
		for s in [-1, 1]:
			var x: float = s * (edge - 1.68)
			_box(Vector3(x, -1.24, edge + .12), Vector3(3.22, 2.45, .15), Color(STEEL, .1))
			_box(Vector3(x, -.45, edge + .23), Vector3(2.72, .24, .14), LAMP)
			for k in 4:
				_box(Vector3(x + .84 * (k - 1.5), -1.58, edge + .21), Vector3(.22, 1.97, .22), IRON)
			_box(Vector3(s * 4.14, .012, 5.77), Vector3(.14, .024, 4.03), CHALK)
		_box(Vector3(0, .01, 3.8), Vector3(6.42, .02, .14), CHALK)
		_box(Vector3(0, .01, 3.52), Vector3(4.72, .02, .18), SAFETY)
	_frame = Transform3D.IDENTITY


func _details(parent: Node3D) -> void:
	_crown()
	for i in 65:
		var pos := Vector3.BACK.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(99.3, 102.7)
		_grass(pos, 9, 1.1)
	for group in ["ContainerIslands", "InnerCover"]:
		var n := 0
		for body in parent.get_node(group).get_children():
			if body.position.y < 1:
				continue
			_frame = body.transform
			var side := -1 if n % 2 else 1
			for sign_x in [-1, 1]:
				_box(Vector3(sign_x * 1.231, .54, -.8), Vector3(.06, .7, 3.28), Color(IRON, .1))
				for i in 6:
					_box(
						Vector3(sign_x * 1.274, .54, .46 - i * .50),
						Vector3(.033, .73, .30),
						CHALK if i != 0 else SAFETY,
						Basis(Vector3.RIGHT, -.54 * side)
					)
			if body.position.y < 2:
				_grass(Vector3(-1.52, -1.29, -1.5 * side), 6, .52)
				_grass(Vector3(1.45, -1.29, 2.67 * side), 4, .43)
			n += 1
	_frame = Transform3D.IDENTITY
	# Chevrons follow the exact transforms of the seven existing launch slabs.
	for group in ["Ramps", "Crown"]:
		for body in parent.get_node(group).get_children():
			if body.rotation.x <= .01 or body.get_child_count() < 2:
				continue
			var slab := body.get_child(0) as MeshInstance3D
			if not slab or not slab.mesh is BoxMesh:
				continue
			_frame = body.transform
			var size: Vector3 = slab.mesh.size
			for s in [-1, 1]:
				var x: float = s * (size.x * .5 - .38)
				_box(Vector3(x, .24, 0), Vector3(.54, .06, size.z), STEEL)
				_box(Vector3(x, .272, 0), Vector3(.12, .035, size.z), LAMP)
				for j in 3:
					var az := -size.z * .23 + 1.84 * j
					var a := Vector3(s * .04, .27, az)
					var b := Vector3(s * 2.1, .27, az + 1)
					var direction := b - a
					_box((a + b) * .5, Vector3(.51, .035, direction.length()), SAFETY, Basis.looking_at(direction))
	_frame = Transform3D.IDENTITY


func _grass(p: Vector3, count: int, h: float) -> void:
	for i in count:
		var pos := p + Vector3(_rng.randf_range(-1.1, 1.1), 0, _rng.randf_range(-1.0, 1.0))
		var scale := Vector3.ONE * h * _rng.randf_range(.44, 1.24)
		var c := Color("8e955b") if _rng.randf() > .55 else CHALK
		_put("Scrub", pos, scale, c, Basis(Vector3.UP, _rng.randf_range(-.4, .4)))

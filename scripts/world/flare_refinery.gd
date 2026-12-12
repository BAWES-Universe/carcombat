extends "res://scripts/world/oilworks.gd"

## A working oil refinery at last light. All silhouettes are outside the bank,
## with high-contrast catwalks, burner stacks and pumpjacks visible over the crest.
const GUNMETAL := Color("282837")
const OXIDE := Color("a14b36")
const ENAMEL := Color("a7a497")
const COLD := Color("ace3ff")
var rng := RandomNumberGenerator.new()


func build(parent: Node3D, seed_value: int) -> void:
	rng.seed = seed_value + 728
	var skyline := Node3D.new()
	skyline.name = "Refinery"
	parent.add_child(skyline)
	# Four separated process islands with tank farms and long pipe racks in between.
	for district in 4:
		var centre := 44.0 + district * 90.0
		for i in 7:
			var angle := centre + (i - 3) * 7.0
			var radial := rng.randf_range(166.0, 200.0)
			frame = Transform3D(Basis(Vector3.UP, -deg_to_rad(angle)), ArenaKit.at(angle, radial))
			_fractionator(rng.randf_range(28, 57), rng.randf_range(1.65, 3.4), i % 3 == 1)
			if i % 3 != 1:
				_cracker(rng.randi_range(4, 8), i % 2 == 0)
			else:
				_chimney(skyline, rng.randf_range(62, 84), i == 1)
		for i in 5:
			var angle := centre + 24.0 + i * 8.2
			frame = Transform3D(Basis(Vector3.UP, -deg_to_rad(angle)), ArenaKit.at(angle, 141.0))
			_tank(8.0, rng.randf_range(15, 24))
		for i in 8:
			var angle := centre + i * 11.25
			var old := ArenaKit.at(angle, 118.0, 15.0)
			var next := ArenaKit.at(angle + 11.25, 118.0, 15.0)
			frame = Transform3D.IDENTITY
			beam(old, next, 1.0, GUNMETAL, 1.3)
			beam(old + Vector3.UP * 1.4, next + Vector3.UP * 1.4, 0.58, OXIDE)
			beam(old - Vector3.UP * 16, old + Vector3.UP * 2, 0.85, STEEL)
			box(old + Vector3.UP * 2.05, Vector3(0.72, 0.48, 0.72), LIGHT, true)
		flush(skyline)
	# Heavy nodding donkeys on the lip of the arena, with a clear silhouette.
	for angle in [18.0, 91.0, 160.0, 199.0, 268.0, 342.0]:
		_pump(skyline, angle)
	# Pole lines lead the eye from beyond the berm to the tall structures.
	for sign_x in [-1, 1]:
		var prev := Vector3.ZERO
		for i in 7:
			var angle := (0.0 if sign_x > 0 else 180.0) - 48 + i * 16
			var head := ArenaKit.at(angle, 122, 29)
			beam(head - Vector3.UP * 26, head + Vector3.UP, 0.36, GUNMETAL)
			box(head, Vector3(6.3, 0.25, 0.36), GUNMETAL)
			for j in [-1, 1]:
				var off := Vector3(2.8 * j, 0.25, 0)
				box(head + off, Vector3(0.42, 0.55, 0.42), ENAMEL)
				if i == 0:
					continue
				var last := prev + off
				for k in range(1, 7):
					var t := float(k) / 6.0
					var q := prev.lerp(head, t) + off - Vector3.UP * 2.6 * sin(PI * t)
					beam(last, q, 0.088, GUNMETAL)
					last = q
			prev = head
	flush(skyline)


func _fractionator(h: float, r: float, insulated: bool) -> void:
	var metal := ENAMEL if insulated else STEEL
	stack(Vector3.ZERO, r, h, metal)
	stack(Vector3.UP * h, r * 0.78, 0.54, metal)
	var stages := int(h / 6.3)
	for i in stages:
		var y := h - 1.3 - i * 6.3
		stack(Vector3.UP * y, r + 0.58, 0.45, GUNMETAL)
		stack(Vector3.UP * (y + 1.1), r + 0.62, 0.15, GOLD)
		box(Vector3(-r - 0.56, y, 0), Vector3(0.41, 0.38, 1.65), COLD if insulated else LIGHT, true)
	var leg := Vector3(-r - 0.95, 0, r * 0.34)
	stack(leg, 0.27, h + 2.2, OXIDE)
	beam(leg + Vector3.UP * (h + 2.2), Vector3.UP * (h + 2.2), 0.55, OXIDE)
	stack(Vector3.UP * h, 0.31, 2.2, OXIDE)
	box(Vector3(0, h + 2.66, 0), Vector3.ONE * 0.78, SIGNAL, true)


func _cracker(stages: int, cool: bool) -> void:
	var height := stages * 4.0
	var bulb := LIGHT if not cool else COLD
	box(Vector3(4, height * 0.5, 10), Vector3(6, height, 8), STEEL)
	for x in [-2.0, 8.0]:
		for z in [3.0, 16.0]:
			box(Vector3(x, height * 0.5, z), Vector3(0.54, height, 0.54), GUNMETAL)
	for i in stages:
		var y := (i + 1) * 4.0
		box(Vector3(3.0, y, 9.5), Vector3(11.8, 0.38, 14.5), GUNMETAL)
		box(Vector3(-2.8, y + 1.1, 9.5), Vector3(0.15, 0.16, 14.5), OXIDE)
		beam(Vector3(-2.25, y - 4, 3 if i % 2 == 0 else 16), Vector3(-2.25, y, 16 if i % 2 == 0 else 3), 0.23, OXIDE)
		for j in 4:
			if rng.randf() > 0.26:
				box(Vector3(0.97, y - 1.3, 5.5 + 2.6 * j), Vector3(0.5, 0.72, 1.9), bulb, true)
		if i % 2 == 0:
			box(Vector3(-2.75, y - 0.35, 9.5), Vector3(0.3, 0.16, 10.2), LIGHT, true)


func _chimney(parent: Node3D, h: float, burn: bool) -> void:
	var pos := Vector3(3, 0, 10)
	stack(pos, 1.5, h, STEEL)
	for i in 5:
		stack(pos + Vector3.UP * (h - 5 - i * 5), 1.56, 4.96, OXIDE if i % 2 else ENAMEL)
	stack(pos + Vector3.UP * (h - 1.2), 2.0, 0.8, GUNMETAL)
	var top := pos + Vector3.UP * h
	if burn:
		flame(parent, frame * top, 6.4, 18.0)
	else:
		box(top, Vector3(1.6, 1.1, 1.6), SIGNAL, true)


func _tank(r: float, h: float) -> void:
	stack(Vector3.ZERO, r, h, ENAMEL)
	for y in [h * 0.54, h * 0.71]:
		stack(Vector3.UP * y, r + 0.08, 0.93, OXIDE)
	stack(Vector3.UP * h, r + 0.34, 0.43, GUNMETAL)
	stack(Vector3.UP * (h + 0.4), r * 0.75, 0.8, STEEL)
	for s in [-1, 1]:
		box(Vector3(-r - 0.24, h * 0.5, 0.56 * s), Vector3(0.22, h + 2.1, 0.22), GOLD)
	box(Vector3(-r - 0.48, h + 1.0, 0), Vector3(0.45, 0.52, 1.46), LIGHT, true)


func _pump(parent: Node3D, angle: float) -> void:
	frame = Transform3D(Basis(Vector3.UP, PI / 2 - deg_to_rad(angle)), ArenaKit.at(angle, 106, 8.8))
	box(Vector3.ZERO, Vector3(17, 1.4, 6), GUNMETAL)
	var fulcrum := Vector3(0, 10, 0)
	for s in [-1, 1]:
		for z in [-1, 1]:
			beam(Vector3(4.0 * s, 0, z * 2), fulcrum + Vector3(0, 0, z), 0.59, GUNMETAL)
		beam(Vector3(-2, 4, s * 1.6), Vector3(2, 4, s * 1.6), 0.38, GUNMETAL)
	box(Vector3(-6, 2, 0), Vector3(3.5, 4, 4.6), OXIDE)
	box(Vector3(7, 2.75, 0), Vector3(0.42, 5.5, 0.42), GUNMETAL)
	box(Vector3(7, 2.0, 0), Vector3(1.65, 2.0, 1.8), OXIDE)
	var rocker := Node3D.new()
	rocker.transform = frame.translated_local(fulcrum)
	parent.add_child(rocker)
	var swing := preload("res://scripts/world/oilworks.gd").new()
	swing.box(Vector3.ZERO, Vector3(15.6, 1.24, 1.7), GUNMETAL)
	swing.box(Vector3(0, 0.68, 0), Vector3(16, 0.26, 2.3), OXIDE)
	swing.box(Vector3(-6.6, -1.4, 0), Vector3(2.6, 2.8, 2.7), STEEL)
	for j in range(-1, 5):
		var a := deg_to_rad(j * 7.0)
		swing.box(
			Vector3(cos(a) * 7.6, -sin(a) * 7.6, 0), Vector3(1.56, 1.13, 2.24), OXIDE, false, Basis(Vector3.BACK, -a)
		)
	swing.box(Vector3(7.6, -4.1, 0), Vector3(0.3, 7.0, 0.3), ENAMEL)
	swing.box(Vector3(7.6, 1.65, 0), Vector3(1.9, 0.39, 2.4), LIGHT, true)
	swing.flush(rocker)
	var arc := 0.177
	rocker.rotation.z = -arc
	var swing_time := rng.randf_range(2.9, 4.2)
	var tween := rocker.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(rocker, "rotation:z", arc, swing_time)
	tween.tween_property(rocker, "rotation:z", -arc, swing_time)
	frame = Transform3D.IDENTITY


## The complete upper machinery belongs to the intact body, so it disappears
## with a replicated destruction and returns with the existing repair event.
func valve(intact: Node3D, angle: float) -> void:
	frame = Transform3D(Basis(Vector3.UP, -deg_to_rad(angle)), Vector3.ZERO)
	# Twin shutoff wheels with spokes, manifold collars and bolted flanges.
	for y in [1.2, 2.4]:
		for i in 12:
			var a := TAU * i / 12.0
			var b := TAU * (i + 1) / 12.0
			var p := Vector3(cos(a), 0, sin(a))
			var q := Vector3(cos(b), 0, sin(b))
			var hub: Vector3 = Vector3.UP * y
			beam(hub + p * 0.93, hub + q * 0.93, 0.135, OXIDE)
			if i % 3 == 0:
				beam(hub + p * 0.42, hub + p * 0.93, 0.092, OXIDE)
			stack(hub + p * 0.565 - Vector3.UP * 0.27, 0.052, 0.23, ENAMEL)
		stack(Vector3.UP * (y - 0.21), 0.67, 0.14, GUNMETAL)
	stack(Vector3.UP * 0.30, 0.77, 0.30, GUNMETAL)
	stack(Vector3.UP * 3.52, 0.61, 0.20, OXIDE)
	stack(Vector3.UP * 4.04, 0.23, 0.34, GUNMETAL)
	box(Vector3.UP * 4.46, Vector3(0.32, 0.28, 0.32), SIGNAL, true)
	for sign_x in [-1, 1]:
		stack(Vector3(0, 0.33, 0.75 * sign_x), 0.105, 1.59, EMERALD)
		box(Vector3(0, 1.84, 0.39 * sign_x), Vector3(0.2, 0.21, 0.85), EMERALD)
	stack(Vector3(1.3, 0.26, 0), 0.22, 1.58, OXIDE)
	stack(Vector3(1.3, 1.14, 0), 0.31, 0.21, STEEL)
	box(Vector3(1.3, 1.8, 0), Vector3(0.62, 0.59, 0.57), OXIDE)
	for i in 12:
		var a := TAU * i / 12.0
		box(
			Vector3(cos(a) * 1.84, 0.33, sin(a) * 1.84),
			Vector3(0.24, 0.05, 0.48),
			GOLD,
			false,
			Basis(Vector3.UP, -a + 0.41)
		)
	flush(intact, true)


func access_tower(parent: Node3D) -> void:
	# Pipe cage and ladder with safety hoops, service decks and amber work lights.
	for level in 5:
		var y := 3.0 + level * 4.95
		stack(Vector3.UP * y, 1.91, 0.15, STEEL)
		for j in 12:
			var a := TAU * j / 12.0
			var b := TAU * (j + 1) / 12.0
			var d := Vector3(cos(a), 0, sin(a))
			var n := Vector3(cos(b), 0, sin(b))
			var p := Vector3.UP * y + d * 1.83
			beam(p, p + Vector3.UP, 0.064, GOLD)
			beam(p + Vector3.UP, Vector3.UP * (y + 1) + n * 1.83, 0.059, GOLD)
			if j % 3 == 0:
				box(p - Vector3.UP * 0.14, Vector3(0.25, 0.14, 0.75), LIGHT, true, Basis(Vector3.UP, -a))
		for i in 4:
			var side := Basis(Vector3.UP, i * PI * 0.5)
			var s := 1.23
			beam(side * Vector3(-s, y, s), side * Vector3(s, y + 4.95, s), 0.093, GUNMETAL)
			beam(side * Vector3(-s, y, s), side * Vector3(-s, y + 4.95, s), 0.155, OXIDE)
	for i in 2:
		var x := -0.38 + i * 0.76
		stack(Vector3(x, 2.98, 1.58), 0.061, 23.5, GOLD)
	for j in 57:
		box(Vector3(0, 3.1 + j * 0.41, 1.58), Vector3(0.78, 0.059, 0.062), GOLD)
	stack(Vector3.UP * 28.52, 1.24, 0.53, STEEL)
	flush(parent, true)

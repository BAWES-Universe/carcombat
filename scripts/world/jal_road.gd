extends "res://scripts/world/wafra_road.gd"
## Street furniture uses the same vocabulary as Route 306. All lettering,
## road studs, lamps and fencing disappear before the skyline landmarks.
const RIDGE := preload("res://scripts/world/jal_land.gd")
const SIGNS := preload("res://scripts/world/kuwait_signs.gd")


func build(parent: Node3D, districts: Array) -> void:
	rng.seed = 871
	for i in districts.size():
		var d: Array = districts[i]
		var p := RIDGE.at(Vector2(d[1], d[2]))
		if i == 4:
			_net_yard_taper()
		for s: int in [-1, 1]:
			if i in [0, 1, 5, 7]:
				_flag(p + Vector3(17.5 * s, 0, 24), 19)
			for j in range(-4, 5):
				if not j:
					continue
				var q := p + Vector3(s * 14.1, 0, j * 24)
				if i in [3, 7]:
					q = p + Vector3(j * 24, 0, s * 13)
					_lamp(q, Vector3.FORWARD * s)
				elif i in [0, 1, 5]:
					_lamp(q, Vector3.LEFT * s)
				if i in [0, 5]:
					for n in 12:
						box(q + Vector3(0, 0.17, n * 1.68 - 9), Vector3(0.64, 0.35, 1.62), BLACK if n % 2 else CITRUS)
			if i in [0, 5]:
				var marker := p + Vector3(11.2 * s, 8.62, 0)
				box(marker, Vector3(0.46, 3.04, 24), BLUE)
				for j: int in [-1, 1]:
					box(marker + Vector3.UP * 1.43 * j, Vector3(0.48, 0.17, 24), WHITE)
				lettering(parent, "JAL AL-ZOR" if i == 0 else d[0], marker + Vector3.RIGHT * 0.27 * s,
						PI * 0.5 * s, 2.83, WHITE)
				parent.get_child(-1).visibility_range_end = 270
				if i == 5:
					continue
				var sign_pos := p + Vector3(0, 19.7, 44 * s)
				for j: int in [-1, 1]:
					strut(p + Vector3(10.54 * j, 10, 44 * s), sign_pos + Vector3.RIGHT * j * 10.54, 0.47, STEEL)
				box(sign_pos, Vector3(21.8, 5.48, 0.55), WHITE)
				box(sign_pos, Vector3(21.52, 5.18, 0.6), GREEN)
				for j in range(-1, 2):
					var rib := sign_pos + Vector3(0, 1.85 * j, -s * 0.44)
					box(rib, Vector3(21.74, 0.27, 0.29), STEEL)
				var yaw := 0.0 if s > 0 else PI
				var ink := sign_pos + Vector3(0, 1.17, 0.38 * s)
				SIGNS.paint(self, SIGNS.ABDALI if s > 0 else SIGNS.JAHRA, ink, yaw, Vector2(9.8, 2.18), WHITE)
				lettering(parent, "ABDALI" if s > 0 else "JAHRA", ink + Vector3.DOWN * 2.48, yaw, 2.26, WHITE)
				parent.get_child(-1).visibility_range_end = 245
		_flush(parent, 407)
	for arm in 8:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, arm * PI / 4)
		var side := dir.cross(Vector3.UP)
		for j in range(8, 70):
			if j >= 36 and j < 48:
				continue
			for s: int in [-1, 1]:
				var p := dir * j * 20 + side * s * (12.4 if arm % 2 == 0 else 10.2)
				p.y = RIDGE.height(p.x, p.z)
				box(p + Vector3.UP * 0.47, Vector3(0.26, 1.18, 0.2), WHITE)
				box(p + Vector3.UP * 0.91, Vector3(0.28, 0.15, 0.23), CITRUS, Basis.IDENTITY, true)
				if j % 4 == 0 and arm % 2 == 0:
					_lamp(p, side * -s)
		_flush(parent, 281)
	_bay(parent)


func _net_yard_taper() -> void:
	# The sail loft takes a bite out of the inner shoulder. A hatched taper
	# leaves the full outer carriageway visible from either direction.
	var turn := atan2(522.0, 643.5)
	for i in range(-18, 19):
		var bearing := turn + i * 2.1 / 832.0
		var radial := Vector3(cos(bearing), 0, sin(bearing))
		var width := 7.6 * (1.0 - smoothstep(0, 19, absi(i)))
		var rot := Basis(Vector3.UP, -bearing)
		var p := radial * (822.1 + width * 0.5) + Vector3.UP * 0.042
		box(p, Vector3(width + 0.12, 0.06, 2.13), INK, rot)
		box(p + Vector3.UP * 0.035, Vector3(width + 0.12, 0.055, 0.8), CITRUS, rot)
		box(p + radial * (width * 0.5) + Vector3.UP * 0.042, Vector3(0.27, 0.05, 2.14), WHITE, rot)


func _bay(parent: Node3D) -> void:
	# A distant silhouette across the bay connects two playable parts of
	# Kuwait. The spheres are the same mosaic geometry seen on Corniche.
	var pier := Node3D.new()
	pier.position = Vector3(242, -13.5, 1540)
	parent.add_child(pier)
	preload("res://scripts/world/corniche_harbor.gd").new().build(pier)
	for i in 39:
		var x := -706 + 20 * i
		var h := rng.randf_range(32, 79) * (1.81 if i % 6 == 0 else 1.0)
		var pos := Vector3(x, -13.5, 1840 + 49 * sin(2 * i))
		var tint := Color("467694").lerp(STEEL, rng.randf())
		box(pos + Vector3.UP * h * 0.5, Vector3(19, h, 24), tint)
		box(pos + Vector3.UP * h, Vector3(16, 4, 19), CREAM_TONE)
		for j in range(6, int(h), 7):
			box(pos + Vector3.UP * j, Vector3(19.4, 1.0, 24.4), CREAM_TONE)
		if i % 6 == 0:
			pipe(pos + Vector3.UP * h, pos + Vector3.UP * (h + 18), 0.77, WHITE)
	box(Vector3(-331, -12, 1810), Vector3(827, 5, 206), CREAM_TONE)
	# The deck rolls off beyond the playable shoulder, flanked by pylons.
	for i in 17:
		var v := Vector3(0, -0.6, 1420 + 25 * i)
		box(v, Vector3(21, 1.6, 25.06), STEEL)
		for s: int in [-1, 1]:
			pipe(v + Vector3(7 * s, -13, 0), v + Vector3(7 * s, 0, 0), 1.73, WHITE)
			box(v + Vector3(s * 10.45, 0.8, 0), Vector3(0.34, 1.03, 25.08), WHITE)
	finish(parent, false)

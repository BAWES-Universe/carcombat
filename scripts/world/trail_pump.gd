extends "res://scripts/world/trail_mesh.gd"
## Oil-country waystation. The walking beam, horsehead and polish rod articulate
## in the vertex stage. Foundations, tanks and tower define the solid cover.

const WAKE := Color("f6a91b")
const IRON_RED := Color("c9471c")
const PETROL := Color("337078")


func _horsehead() -> void:
	motion = BEAM
	var pivot := Vector3(-10.8, 9.5, 0)
	timber(pivot, Vector3(0.55, 1.21, 13.26), PETROL, IRON)
	for side: int in [-1, 1]:
		timber(pivot + UP * 0.63 * side, Vector3(1.25, 0.18, 13.36), PETROL, IRON)
		# Plates flank a curved shoe concentric with the walking-beam axis.
		var axle := pivot + Vector3(side * 0.64, 0, -5.94)
		for i in 9:
			var a := pivot + Vector3(side * 0.64, 0, -7.55).rotated(Vector3.RIGHT, i * 0.087 - 0.46)
			var b := pivot + Vector3(side * 0.64, 0, -7.55).rotated(Vector3.RIGHT, (i + 1) * 0.087 - 0.46)
			face(axle, a, b, axle, IRON_RED, ENAMEL)
			rail(a, b, 0.13, BONE)
			if side>0:
				face(a, b, b - Vector3(1.28, 0, 0), a - Vector3(1.28, 0, 0), RUST, IRON)
			if i % 3 == 0:
				rail(axle, a, 0.13, COPPER)
		for i in 8:
			var p := Vector3(-10.8 + side * 0.31, 8.94, -5.24 + i * 1.46)
			rail(p, p + Vector3(0, 1.12, 1.43), 0.117, PETROL)
			rail(p, p + UP * 1.12, 0.133, PETROL)
	motion = ROD
	for side: int in [-1, 1]:
		var p := Vector3(-10.8 + side * 0.37, 4.16, -7.59)
		cable(p, p + UP * 5.74, 0.046, DARK)
		# Pitman links behind the guards.
		var link := Vector3(-10.8 + side * 1.78, 4.11, 5.4)
		rail(link, link + UP * 5.44, 0.265, WAKE)
		tube(link, link - Vector3(side * 1.45, 0, 0), 0.35, IRON_RED)
	tube(Vector3(-10.8, 1.09, -7.59), Vector3(-10.8, 4.17, -7.59), 0.108, BONE)
	timber(Vector3(-10.8, 4.16, -7.59), Vector3(1.08, 0.23, 0.27), WAKE, IRON)
	tube(Vector3(-12.8, 9.5, 5.4), Vector3(-8.8, 9.5, 5.4), 0.31, DARK)
	motion = STILL


func _rig() -> void:
	# A-frame and bearing pedestals.
	var center := Vector3(-10.8, 0, 0)
	timber(center + UP * 0.98, Vector3(6.7, 2.24, 17), Color("77624d"), PAINT)
	for side: int in [-1, 1]:
		var bearing := center + Vector3(0.92 * side, 9.5, 0)
		var edge := center + Vector3(3.35 * side, 0.84, 0)
		timber(edge, Vector3(0.085, 0.57, 16.8), WAKE, WARNING)
		for i in 7:
			rail(edge + Vector3(0, 0.71, -8.1 + i * 2.68), edge + Vector3(0, 1.28, -8.1 + i * 2.68), 0.127, SLATE)
		rail(edge + Vector3(0, 1.33, -8.36), edge + Vector3(0, 1.33, 8.36), 0.22, SLATE)
		for end: int in [-1, 1]:
			var foot := center + Vector3(1.74 * side, 2.06, 3.12 * end)
			rail(foot, bearing, 0.43, PETROL)
			for i in 4:
				var a := foot.lerp(bearing, i * 0.25)
				var b := foot.lerp(bearing, (i + 1) * 0.25)
				var other := Vector3(b.x, b.y, -b.z)
				rail(a, other, 0.162, PETROL)
				if end > 0:
					rail(a, Vector3(a.x, a.y, -a.z), 0.23, PETROL)
		var end := center + Vector3(0, 0.84, 8.5 * side)
		timber(end, Vector3(6.7, 0.57, 0.093), WAKE, WARNING)
		rail(end + Vector3(-3.25, 1.31, 0), end + Vector3(3.25, 1.31, 0), 0.21, SLATE)
		var foot := end + Vector3(2.53, -0.88, 0.06 * side)
		for edge_side: int in [-1, 1]:
			var stile := foot + Vector3(edge_side * 0.54, 0, 0)
			rail(stile, stile + UP * 3.16, 0.093, WAKE)
			rail(stile + UP * 3.16, stile + Vector3(0, 3.16, -0.78 * side), 0.093, WAKE)
			rail(stile + Vector3(0, 3.16, -0.78 * side), stile + Vector3(0, 2.12, -0.78 * side), 0.093, WAKE)
		for i in 6:
			var rung := foot + UP * (0.32 + i * 0.35)
			rail(rung - Vector3(0.54, 0, 0), rung + Vector3(0.54, 0, 0), 0.08, DARK)
		for i in 4:
			var post := end + Vector3(-2.68 + i * 1.36, 0.19, 0.073 * side)
			rail(post - UP, post + UP * 1.07, 0.118, SLATE)
		rail(center + Vector3(side * 0.58, 2, 0), bearing, 0.43, SLATE)
		tube(bearing, bearing + Vector3(side * 0.35, 0, 0), 0.59, IRON_RED, -1, 12)
		tube(bearing, bearing + Vector3(side * 0.48, 0, 0), 0.23, BONE)
		# Motor housing, flywheel and circular guards.
		var drum := center + Vector3(1.49 * side, 3.79, 5.45)
		tube(drum, drum + Vector3(0.31 * side, 0, 0), 1.61, IRON_RED, -1, 14)
		tube(drum, drum + Vector3(0.51 * side, 0, 0), 1.28, RUST, -1, 14)
		tube(drum, drum + Vector3(0.62 * side, 0, 0), 0.37, WAKE)
	timber(center + Vector3(0, 3.28, 5.57), Vector3(3.05, 2.56, 4.1), SLATE, IRON)
	for i in 9:
		timber(center + Vector3(0, 2.57 + i * 0.22, 7.64), Vector3(2.39, 0.11, 0.28), PETROL, IRON)
	var rod := center + Vector3(0, 2, -7.59)
	lathe(rod, [0, 0.67, 0.21, 0.64, 0.25, 0.38, 0.83, 0.28, 1.0, 0.21], PETROL)
	_horsehead()


func _flare(p: Vector3) -> void:
	lathe(p, [-0.34, 1.61, 2.01, 1.6, 8.9, 1.17, 17.86, 0.71, 18.51, 0.81], RUST, 14)
	for i in 4:
		var h := 8.9 + 2.27 * i
		tube(p + UP * h, p + UP * (h + 1.14), 1.21 - i * 0.115, BONE, 1.153 - i * 0.115, 14, IRON, false)
	tube(p + UP * 18.1, p + UP * 18.54, 0.94, DARK, -1, 14)
	tube(p + UP * 15.18, p + UP * 15.34, 1.89, SLATE, -1, 14)
	pen = fine
	for i in 14:
		var offset := Vector3.RIGHT.rotated(UP, i * TAU / 14)
		var post := p + offset * 1.83 + UP * 15.31
		rail(post, post + UP * 1.12, 0.076, WAKE)
		rail(post + UP * 1.07, p + offset.rotated(UP, TAU / 14) * 1.83 + UP * 16.38, 0.087, WAKE)
	for side: int in [-1, 1]:
		var ladder := p + Vector3(side * 0.49, 0, 1.76)
		rail(ladder, ladder + UP * 16.47, 0.095, IRON_RED)
	for j in 36:
		var y := 0.5 + j * 0.42
		rail(p + Vector3(-0.53, y, 1.76), p + Vector3(0.53, y, 1.76), 0.068, BONE)
	pen = shell


func build() -> void:
	_rig()
	_flare(Vector3(-15.8, 0, -10))
	cistern(Vector3(11.5, 0, -6.5), 4.18, 7.7, BONE, IRON_RED, 0.46)
	cistern(Vector3(11.5, 0, 6.5), 4.18, 6.4, PETROL, BONE, 0.46)
	for i in 3:
		var x := 9.74 + i * 1.55
		var y := 10.46 - i * 0.66
		var a := Vector3(x, y, -6.5)
		var b := Vector3(x, y, 6.5)
		tube(a, b, 0.22, SLATE)
		for end: int in [-1, 1]:
			var p := Vector3(x, y, 6.5 * end)
			tube(p - UP * 3.89, p, 0.22, SLATE)
			tube(p - UP * 0.58, p - UP * 0.39, 0.32, IRON_RED)
			tube(p + Vector3(0, 0, -0.68 * end), p + Vector3(0, 0, -0.49 * end), 0.32, IRON_RED)

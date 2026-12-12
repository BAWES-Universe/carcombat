extends RefCounted

## Hand-drawn lettering, right to left on a square grid. A stroke is a
## polyline in the sign plane and pairs are the centres of diacritic tiles.
## Batched with the district's other lights. No font or shaping dependency.
const SOUQ := [
	[23, 3, 23, 0, 11, 0, 11, 3, 14, 3, 14, -1, 12, -3, 10, -3],
	[20, 3, 20, 0],
	[17, 3, 17, 0],
	[0, 1, 0, -2, 1, -3, 7, -3, 8, -2, 8, 2, 7, 3, 5, 3, 5, 0, 8, 0],
	[5.3, 5],
	[7.6, 5]
]  # سوق
const SHUWAIKH := [
	[31, 6, 31, 0],
	[28, 6, 28, 0, 12, 0, 12, 3, 15, 3, 15, -1, 13, -3, 11, -3],
	[24, 2.6, 24, 0],
	[21, 2.6, 21, 0],
	[18, 2.6, 18, 0],
	[19.8, 4.5],
	[22.2, 4.5],
	[21, 6.5],
	[9, 3, 9, 0, 1, 0, 0, -1, 0, -2, 1, -3, 6, -3],
	[0, 2.8, 3, 2.8, 5.7, 0],
	[2, 5],
	[7.1, -2],
	[9.4, -2]
]  # الشويخ
const ABDALI := [
	[31, 6, 31, 0],
	[28, 6, 28, 0, 11, 0, 11, 2, 13, 4],
	[25, 0, 20.5, 3.3, 20.5, 4, 25, 4, 25, 3.3, 20.5, 0],
	[17, 3, 17, 0],
	[17, -2],
	[8.5, 6, 8.5, 0, 3, 0, 5, -1, 6, -1, 6, -2, 5, -2.6, 1, -2.6, 0, -1.6, 0, 1],
	[2, -4.6],
	[4.3, -4.6]
]  # العبدلي
const JAHRA := [
	[33, 6, 33, 0],
	[30, 6, 30, 0, 10, 0, 10, -1, 8, -3, 6.5, -3],
	[28, 0, 25, 3, 22, 3],
	[23, -2],
	[13, 0, 13, 2, 17, 4.2, 19, 2, 19, 0],
	[17, 4.2, 17, 0],
	[5, 6, 5, 0],
	[2.4, 3, 0.5, 3, 0.5, 2, 1.6, 1, 2.4, 1, 0, -0.4]
]  # الجهراء


static func paint(kit, strokes: Array, centre: Vector3, yaw: float, size: Vector2, tint: Color) -> void:
	var lo := Vector2.INF
	var hi := -Vector2.INF
	for line in strokes:
		for i in range(0, line.size(), 2):
			var p := Vector2(line[i], line[i + 1])
			lo = lo.min(p)
			hi = hi.max(p)
	var step := size / (hi - lo + Vector2.ONE)
	var width := minf(step.x, step.y) * 1.07
	var rot := Basis(Vector3.UP, yaw)
	for line in strokes:
		var last: Vector3
		for i in range(0, line.size(), 2):
			var uv: Vector2 = (Vector2(line[i], line[i + 1]) - (lo + hi) * 0.5) * step
			var point := centre + rot * Vector3(uv.x, uv.y, 0)
			if line.size() == 2:
				kit.box(point, Vector3(width * 1.2, width * 1.2, 0.025), tint, rot, true)
			elif i > 0:
				var d: Vector3 = (point - last).normalized() * width * 0.46
				kit.strut(last - d, point + d, width, tint, true)
			last = point

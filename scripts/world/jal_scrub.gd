extends "res://scripts/world/wafra_green.gd"
## The bay-facing hollows collect runoff. Most of the northern escarpment
## is wind-stripped steppe with small sheltered stands beside the gravel roads.


func plant(parent: Node3D, districts: Array) -> void:
	_begin_garden(parent, true)
	for i in [0, 2, 4, 5, 7]:
		var d: Array = districts[i]
		for side: int in [-1, 1]:
			for end: int in [-1, 1]:
				var x := 56 if i in [0, 5, 7] else 39
				var z := 56 if i in [0, 5, 7] else 83
				# Gate 80 sits on two diagonals. Put its shade palms on
				# the inside of the entry lanes, away from the flyover.
				var edge := 33 if i == 0 else (6 if i == 5 else 14)
				for j in [-1, 0, 1]:
					var q := Vector2(d[1] + (x - edge) * side, d[2] + z * end + j * 9)
					_plant("palm", q, _rng.randf_range(0.84, 1.45), 1.04)
	for side: int in [-1, 1]:
		for bay in [Vector2(52, 338), Vector2(67, 1032), Vector2(268, 422),
				Vector2(709, 681), Vector2(364, 1124), Vector2(946, 277)]:
			_oasis(bay * Vector2(side, 1), 49, 31)
		# A string of windbreaks along the coast, with sightlines to the sea.
		for i in 11:
			var origin := Vector2.DOWN.rotated((0.11 + i * 0.074) * side) * _rng.randf_range(1302, 1341)
			_oasis(origin, 33, 9)
		for i in 7:
			var q := Vector2(164 + i * 130, -_rng.randf_range(40, 76))
			_oasis(q * Vector2(side, 1), 31, 8)
	_steppe(2940, 1388)
	_ravine()
	if _detail == "low":
		_finish(parent)
		return
	_margins()
	# Bands of saltbush mark the strandline. Between and behind
	# the palms the shore is low enough for a clear view of Kuwait Bay.
	for i in 154:
		var coast := Vector2.DOWN.rotated(-1.1 + i * 0.0143)
		var at := coast * (1345 + sin(i * 0.14) * 31 + _rng.randf_range(-26, 12))
		if _clear(at, 23):
			_drift(at, true)
	_works(districts)
	# Eddies of straw and scrub collect to one side
	# of dune shoulders. Leave the fast crest lines open between them.
	_rng.seed = 596
	for i in 446:
		var q := _offset(1375)
		var cross := q.abs()
		if not _clear(q, 27) or absf(minf(cross.x,cross.y)*0.924 - maxf(cross.x,cross.y)*0.383) < 28:
			continue
		if sin(q.x*0.026 - q.y*0.008) + cos(q.y*0.039) < 0.25:
			continue
		_drift(q, false)
	_finish(parent)


func _ravine() -> void:
	# The quarry's district exclusion swallows two natural catchments.
	# Follow the 0–4 m contour at the foot of each wall. Leave a break
	# straight through the middle for the run towards the ridge.
	_rng.seed = 528
	for root: Vector2 in [
		Vector2(667, -31), Vector2(692, -38), Vector2(707, -45),
		Vector2(716, -55), Vector2(723, -49), Vector2(721, -62),
		Vector2(732, -72), Vector2(725, -78),
		Vector2(733, -87), Vector2(745, -96), Vector2(751, -106),
	]:
		var tall := int(root.x) in [707, 716, 732, 745]
		var size := _rng.randf_range(.64, 1.04)
		_plant("palm" if tall else "acacia", root, size, .69 if tall else .61)
		var scrub := root + _offset(2) + Vector2(3, -1.3)
		_plant("tamarisk", scrub, _rng.randf_range(.36, .67), .46)
		if _detail != "low":
			var saved := _rng.state
			_drift(root + _offset(1.5), false)
			_drift(scrub + _offset(2.2), false)
			_drift(scrub + _offset(4.2), false)
			_rng.state = saved


func _works(districts: Array) -> void:
	# Wind-blown grasses lodge against the service yards. Keep the white
	# salt apron itself clear, with saltcedar on the unpaved side only.
	_rng.seed = 82
	for i in [1, 3, 6, 8]:
		var d: Array = districts[i]
		var center := Vector2(d[1], d[2])
		var radial := center.normalized()
		for side: int in [-1, 1]:
			for along: int in [-1, 1]:
				# Two bands along the approach to the service apron. Dirt
				# and low bushes here, heavy machinery beyond.
				for edge: int in [109, 119, 132, 141, 155]:
					var bank := center + radial * (along * edge)
					var verge := bank + radial.orthogonal() * (side * _rng.randf_range(27, 39))
					var seed_state := _rng.state
					_drift(verge, i == 6)
					_drift(verge + radial * 4, i == 6)
					_rng.state = seed_state
				for x: int in [32, 48, 63, 80, 96]:
					var depth := _rng.randf_range(99, 107)
					var here := center + radial * (along * x) + radial.orthogonal() * (side * depth)
					if absf(here.length() - 832) < 23:
						continue
					if i == 6 and x in [32, 80]:
						_plant("tamarisk", here, 0.78, 0.92)
					var saved := _rng.state
					_drift(here, i == 6)
					_drift(here + radial.orthogonal() * (side * 6), i == 6)
					_rng.state = saved
		if i == 8:
			for x: int in [-39, 39]:
				for z: int in [-83, 83]:
					var foot := center + Vector2(x, z)
					for offset in [Vector2(-13, 0), Vector2(0, 14), Vector2(11, -7)]:
						var q: Vector2 = foot + offset
						if absf(q.length() - 832) > 23 and absf(q.x-q.y) > 32:
							_drift(q, false)

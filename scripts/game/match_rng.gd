extends RefCounted
class_name MatchRng

## Seeded randomness for gameplay decisions (spawn choice, bot behaviour, weapon spread, wreck
## tumbles). GameMode reseeds it at round start from options.seed (or a fresh random seed), so a
## match replays the same with the same seed and inputs, tests can pin a seed, and an online
## match can share the server's `game_match.seed`. Pure cosmetics (light flicker, husk tilt)
## keep the global RNG on purpose.

static var seed_value := 0
static var _rng: RandomNumberGenerator = null


static func _r() -> RandomNumberGenerator:
	if _rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
		seed_value = _rng.seed
	return _rng


## Reseed. Returns the seed used (a random one when `s` is 0).
static func reseed(s: int = 0) -> int:
	_r()
	if s == 0:
		_rng.randomize()
		s = _rng.randi() | 1
	_rng.seed = s
	seed_value = s
	return s


## Uniform float in [0, 1].
static func value() -> float:
	return _r().randf()


static func frange(from: float, to: float) -> float:
	return _r().randf_range(from, to)


## Uniform int in [0, n-1] (0 when n <= 0).
static func index(n: int) -> int:
	if n <= 0:
		return 0
	return _r().randi() % n


## 1.0 or -1.0 with equal odds.
static func sign_coin() -> float:
	return 1.0 if _r().randf() < 0.5 else -1.0


## In-place Fisher-Yates shuffle with the match RNG (Array.shuffle uses the global RNG).
static func shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := _r().randi() % (i + 1)
		var t = arr[i]
		arr[i] = arr[j]
		arr[j] = t

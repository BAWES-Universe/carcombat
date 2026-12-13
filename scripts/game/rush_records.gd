extends RefCounted

## Gate locations use the actual driving surface. Order is also the three-stage tour.
const COURSES := {
	"shuwaikh":
	{
		"start": Vector3(-56, 0, 80),
		"limits": Vector3(24, 33, 48),
		"gates":
		[
			Vector3(-56, 9, 10),
			Vector3(-56, 0, -70),
			Vector3(-4, 0, -83),
			Vector3(47, 0, -68),
			Vector3(47, 9, -2),
			Vector3(47, 0, 70),
			Vector3(79, 0, 40),
			Vector3(74, 0, 0),
			Vector3(15, 0, 0),
			Vector3(-43, 0, 0),
			Vector3(-79, 0, 0)
		]
	},
	"souq":
	{
		"start": Vector3(-29, 0, 74),
		"limits": Vector3(19, 27, 41),
		"gates":
		[
			Vector3(-29, 8, 18),
			Vector3(-29, 8, -25),
			Vector3(-29, 0, -76),
			Vector3(19, 0, -77),
			Vector3(58, 0, -47),
			Vector3(58, 0, -4),
			Vector3(29, 0, 0),
			Vector3(0, 0, 0),
			Vector3(0, 0, 51),
			Vector3(-13, 0, 76)
		]
	},
	"mutla":
	{
		"start": Vector3(0, 0, 78),
		"limits": Vector3(20, 28, 43),
		"gates":
		[
			Vector3(0, 0, 50),
			Vector3(0, -3, 0),
			Vector3(0, 0, -50),
			Vector3(-30, 0, -64),
			Vector3(-61, 2.9, -43),
			Vector3(-53, 7.5, 0),
			Vector3(0, 7.5, 0),
			Vector3(55, 7.5, 0),
			Vector3(65, 3.9, 41),
			Vector3(36, 0, 64),
			Vector3(0, 0, 78)
		]
	}
}
const MEDALS := [Color("8c99a8"), Color("e8894b"), Color("c4dcec"), Color("ffcb47")]
const NAMES := ["FINISH", "BRONZE", "SILVER", "GOLD"]


static func medal(id: String, t: float) -> int:
	if t <= 0:
		return 0
	var v: Vector3 = COURSES[id].limits
	return 3 if t <= v.x else (2 if t <= v.y else (1 if t <= v.z else 0))


# A record contains data only. Coordinates and rotations are sampled at 15 Hz,
# capped at three minutes. The car replay is a visual with no physics body.
const RATE := 15
const MAX_TIME := 180
const VERSION := 1
static var directory := "user://"


static func best_time(id: String) -> float:
	return float(read(id).get("time", 0.0))


static func _file(id: String) -> String:
	return directory.path_join("rush_%d_%s.bin" % [VERSION, id])


static func read(id: String) -> Dictionary:
	if not COURSES.has(id) or not FileAccess.file_exists(_file(id)):
		return {}
	var f := FileAccess.open(_file(id), FileAccess.READ)
	if not f or f.get_length() > 300000:
		return {}
	var data = f.get_var(false)
	if (
		not data is Dictionary
		or not data.get("time") is float
		or not data.get("tape") is PackedVector3Array
		or not data.get("splits") is PackedFloat32Array
	):
		return {}
	if not is_finite(data.time) or data.time <= 0 or data.time > MAX_TIME:
		return {}
	if data.splits.size() != COURSES[id].gates.size() or data.tape.size() < 2 or data.tape.size() % 2 != 0:
		return {}
	for v: Vector3 in data.tape:
		if not v.is_finite():
			return {}
	return data


static func save_best(id: String, time: float, tape: PackedVector3Array, splits: PackedFloat32Array) -> bool:
	if not COURSES.has(id) or not is_finite(time):
		return false
	var best := best_time(id)
	if time > MAX_TIME or time <= 0 or (best > 0 and time >= best):
		return false
	var pending := _file(id) + ".pending"
	var f := FileAccess.open(pending, FileAccess.WRITE)
	if f == null:
		return false
	f.store_var({"time": time, "tape": tape, "splits": splits}, false)
	f.flush()
	var ok := f.get_error() == OK
	f.close()
	if ok and DirAccess.rename_absolute(pending, _file(id)) == OK:
		return true
	DirAccess.remove_absolute(pending)
	return false


static func stamp(seconds: float) -> String:
	var ms := roundi(seconds * 1000.0)
	return "%d:%02d.%03d" % [ms / 60000, (ms / 1000) % 60, ms % 1000]
